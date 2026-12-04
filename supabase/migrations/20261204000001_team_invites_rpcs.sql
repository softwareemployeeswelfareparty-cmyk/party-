-- ==============================================================================
-- 20261204000001_team_invites_rpcs.sql
-- Fixes Team Creation, Handle/Team-Code Invites & Join Requests, RLS & RPCs
-- ==============================================================================

-- 1. RLS Policies for public.team_invites_requests (RLS was enabled with 0 policies)
DROP POLICY IF EXISTS "Users can view their own team invites and requests" ON public.team_invites_requests;
CREATE POLICY "Users can view their own team invites and requests"
ON public.team_invites_requests FOR SELECT TO authenticated
USING (sender_id = auth.uid() OR recipient_id = auth.uid());

DROP POLICY IF EXISTS "Users can insert team invites or join requests as sender" ON public.team_invites_requests;
CREATE POLICY "Users can insert team invites or join requests as sender"
ON public.team_invites_requests FOR INSERT TO authenticated
WITH CHECK (sender_id = auth.uid());

DROP POLICY IF EXISTS "Recipients and senders can update invite/request status" ON public.team_invites_requests;
CREATE POLICY "Recipients and senders can update invite/request status"
ON public.team_invites_requests FOR UPDATE TO authenticated
USING (recipient_id = auth.uid() OR sender_id = auth.uid());

-- Also allow leaders to insert team_members & audit logs via SECURITY DEFINER RPCs
-- and fix get_leader_dashboard_stats to exclude 'removed' members
CREATE OR REPLACE FUNCTION public.get_leader_dashboard_stats(p_team_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_leader_id UUID := auth.uid();
    v_is_authorized BOOLEAN;
    v_total_members INTEGER := 0;
    v_pending_submissions INTEGER := 0;
    v_approved_submissions INTEGER := 0;
    v_task_list JSONB;
    v_member_stats JSONB;
    v_inactive_alert_list JSONB;
BEGIN
    -- Verify authority: leader or deputy
    SELECT (leader_id = v_leader_id OR public.is_deputy_active(p_team_id, v_leader_id))
    INTO v_is_authorized
    FROM public.teams
    WHERE id = p_team_id AND deleted_at IS NULL;

    IF NOT COALESCE(v_is_authorized, FALSE) THEN
        RAISE EXCEPTION 'Unauthorized to view team dashboard stats';
    END IF;

    -- Member counts
    SELECT COUNT(*) INTO v_total_members FROM public.team_members WHERE team_id = p_team_id AND status = 'active';
    
    -- Submissions counts
    SELECT COUNT(*) INTO v_pending_submissions
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE t.team_id = p_team_id AND ts.status = 'pending' AND t.deleted_at IS NULL;

    SELECT COUNT(*) INTO v_approved_submissions
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE t.team_id = p_team_id AND ts.status = 'approved' AND t.deleted_at IS NULL;

    -- Per-Task breakdown
    SELECT COALESCE(jsonb_agg(task_row), '[]'::jsonb) INTO v_task_list
    FROM (
        SELECT 
            t.id,
            t.task_number,
            t.title,
            t.event_name,
            t.deadline,
            t.platforms,
            t.created_at,
            (SELECT COUNT(*) FROM public.task_assignments ta WHERE ta.task_id = t.id) AS assigned_count,
            (SELECT COUNT(DISTINCT ts.member_id) FROM public.task_submissions ts WHERE ts.task_id = t.id AND ts.status = 'approved') AS done_count,
            (
                SELECT COUNT(*) FROM public.task_assignments ta 
                WHERE ta.task_id = t.id 
                AND ta.member_id NOT IN (
                    SELECT member_id FROM public.task_submissions WHERE task_id = t.id AND status = 'approved'
                )
            ) AS pending_count
        FROM public.tasks t
        WHERE t.team_id = p_team_id AND t.deleted_at IS NULL AND t.is_template = FALSE
        ORDER BY t.created_at DESC
        LIMIT 30
    ) task_row;

    -- Per-Member performance breakdown (excluding removed members)
    SELECT COALESCE(jsonb_agg(mem_row), '[]'::jsonb) INTO v_member_stats
    FROM (
        SELECT 
            p.id,
            p.full_name,
            p.handle,
            p.photo_url,
            p.party_position,
            p.ward,
            tm.status AS member_status,
            COALESCE((
                SELECT COUNT(*) FROM public.task_assignments ta
                JOIN public.tasks t ON t.id = ta.task_id
                WHERE ta.member_id = p.id AND t.team_id = p_team_id AND t.created_at >= NOW() - INTERVAL '7 days'
            ), 0) AS weekly_assigned,
            COALESCE((
                SELECT COUNT(DISTINCT ts.task_id) FROM public.task_submissions ts
                JOIN public.tasks t ON t.id = ts.task_id
                WHERE ts.member_id = p.id AND t.team_id = p_team_id AND ts.status = 'approved' AND ts.submitted_at >= NOW() - INTERVAL '7 days'
            ), 0) AS weekly_completed,
            COALESCE((
                SELECT COUNT(*) FROM public.task_assignments ta
                JOIN public.tasks t ON t.id = ta.task_id
                WHERE ta.member_id = p.id AND t.team_id = p_team_id AND t.created_at >= NOW() - INTERVAL '30 days'
            ), 0) AS monthly_assigned,
            COALESCE((
                SELECT COUNT(DISTINCT ts.task_id) FROM public.task_submissions ts
                JOIN public.tasks t ON t.id = ts.task_id
                WHERE ts.member_id = p.id AND t.team_id = p_team_id AND ts.status = 'approved' AND ts.submitted_at >= NOW() - INTERVAL '30 days'
            ), 0) AS monthly_completed,
            (
                SELECT MAX(submitted_at) FROM public.task_submissions ts
                JOIN public.tasks t ON t.id = ts.task_id
                WHERE ts.member_id = p.id AND t.team_id = p_team_id
            ) AS last_active_at
        FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.member_id
        WHERE tm.team_id = p_team_id AND tm.status <> 'removed' AND p.deleted_at IS NULL
        ORDER BY p.full_name ASC
    ) mem_row;

    -- Inactive alert: Members with no task submission in 2 weeks
    SELECT COALESCE(jsonb_agg(inact_row), '[]'::jsonb) INTO v_inactive_alert_list
    FROM (
        SELECT 
            p.id,
            p.full_name,
            p.handle,
            p.photo_url,
            p.party_position,
            COALESCE(MAX(ts.submitted_at), tm.joined_at) AS last_interaction
        FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.member_id
        LEFT JOIN public.task_submissions ts ON ts.member_id = p.id
        WHERE tm.team_id = p_team_id AND tm.status = 'active' AND p.deleted_at IS NULL
        GROUP BY p.id, p.full_name, p.handle, p.photo_url, p.party_position, tm.joined_at
        HAVING COALESCE(MAX(ts.submitted_at), tm.joined_at) < NOW() - INTERVAL '14 days'
    ) inact_row;

    RETURN jsonb_build_object(
        'total_members', v_total_members,
        'pending_submissions', v_pending_submissions,
        'approved_submissions', v_approved_submissions,
        'tasks', v_task_list,
        'members', v_member_stats,
        'inactive_alerts', v_inactive_alert_list
    );
END;
$$;

-- 2. Auto-create or fetch Leader's Team
CREATE OR REPLACE FUNCTION public.ensure_leader_team()
RETURNS public.teams
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_profile RECORD;
    v_team public.teams;
    v_code TEXT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    -- Check if user already leads an active team
    SELECT * INTO v_team
    FROM public.teams
    WHERE leader_id = v_user_id AND deleted_at IS NULL
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_team.id IS NOT NULL THEN
        RETURN v_team;
    END IF;

    -- Check if user is an active deputy on a team
    SELECT * INTO v_team
    FROM public.teams
    WHERE public.is_deputy_active(id, v_user_id) AND deleted_at IS NULL
    LIMIT 1;

    IF v_team.id IS NOT NULL THEN
        RETURN v_team;
    END IF;

    -- Load profile
    SELECT * INTO v_profile FROM public.profiles WHERE id = v_user_id AND deleted_at IS NULL;
    IF v_profile.id IS NULL THEN
        RAISE EXCEPTION 'Profile not found';
    END IF;

    IF v_profile.role <> 'leader' THEN
        RAISE EXCEPTION 'Only leaders can create a team';
    END IF;

    -- Generate unique 6-character team code
    LOOP
        v_code := UPPER(SUBSTRING(MD5(RANDOM()::TEXT || CLOCK_TIMESTAMP()::TEXT) FROM 1 FOR 6));
        EXIT WHEN NOT EXISTS (SELECT 1 FROM public.teams WHERE team_code = v_code);
    END LOOP;

    INSERT INTO public.teams (party_id, leader_id, team_name, team_code)
    VALUES (
        v_profile.party_id,
        v_user_id,
        COALESCE(NULLIF(TRIM(v_profile.full_name), ''), '@' || v_profile.handle) || ' அணி',
        v_code
    )
    RETURNING * INTO v_team;

    RETURN v_team;
END;
$$;

-- 3. Leader/Deputy sends Invite by Target @handle (Same Party Only)
CREATE OR REPLACE FUNCTION public.send_team_invite(
    p_team_id UUID,
    p_target_handle TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_sender_id UUID := auth.uid();
    v_clean_handle TEXT := LOWER(TRIM(REPLACE(COALESCE(p_target_handle, ''), '@', '')));
    v_team RECORD;
    v_target RECORD;
    v_req_id UUID;
    v_recent_count INTEGER;
BEGIN
    IF v_clean_handle = '' THEN
        RAISE EXCEPTION 'பயனர் ஹேண்டில் (@handle) உள்ளிடவும்.';
    END IF;

    SELECT * INTO v_team FROM public.teams WHERE id = p_team_id AND deleted_at IS NULL;
    IF v_team.id IS NULL THEN
        RAISE EXCEPTION 'அணி கிடைக்கவில்லை (Team not found).';
    END IF;

    IF NOT (v_team.leader_id = v_sender_id OR public.is_deputy_active(p_team_id, v_sender_id)) THEN
        RAISE EXCEPTION 'அணித் தலைவர் அல்லது துணைத் தலைவர் மட்டுமே அழைப்பு அனுப்ப முடியும்.';
    END IF;

    -- Rate limit: max 20 invites per hour
    SELECT COUNT(*) INTO v_recent_count
    FROM public.team_invites_requests
    WHERE sender_id = v_sender_id AND created_at >= NOW() - INTERVAL '1 hour';

    IF v_recent_count >= 20 THEN
        RAISE EXCEPTION 'அதிக அழைப்புகள் அனுப்பப்பட்டுவிட்டன. ஒரு மணி நேரம் கழித்து முயற்சிக்கவும்.';
    END IF;

    SELECT * INTO v_target
    FROM public.profiles
    WHERE LOWER(handle) = v_clean_handle AND deleted_at IS NULL;

    IF v_target.id IS NULL THEN
        RAISE EXCEPTION '@% என்ற பயனர் காணப்படவில்லை (Handle not found).', v_clean_handle;
    END IF;

    IF v_target.id = v_sender_id THEN
        RAISE EXCEPTION 'உங்களையே நீங்கள் அழைக்க முடியாது.';
    END IF;

    -- Strict Same-Party Isolation
    IF v_target.party_id <> v_team.party_id THEN
        RAISE EXCEPTION 'வேறு கட்சியைச் சார்ந்த உறுப்பினருக்கு அழைப்பு அனுப்ப இயலாது (Cross-party invite blocked).';
    END IF;

    -- Block check
    IF EXISTS (
        SELECT 1 FROM public.user_blocks
        WHERE (blocker_id = v_sender_id AND blocked_id = v_target.id)
           OR (blocker_id = v_target.id AND blocked_id = v_sender_id)
    ) THEN
        RAISE EXCEPTION 'இந்தப் பயனருக்கு அழைப்பு அனுப்ப இயலாது.';
    END IF;

    -- Check if already an active member
    IF EXISTS (
        SELECT 1 FROM public.team_members
        WHERE team_id = p_team_id AND member_id = v_target.id AND status = 'active'
    ) THEN
        RAISE EXCEPTION '@% ஏற்கனவே உங்கள் அணியில் உள்ளார்.', v_target.handle;
    END IF;

    -- Check if a pending invite/request already exists
    IF EXISTS (
        SELECT 1 FROM public.team_invites_requests
        WHERE team_id = p_team_id
          AND status = 'pending'
          AND ((sender_id = v_sender_id AND recipient_id = v_target.id)
            OR (sender_id = v_target.id AND recipient_id = v_team.leader_id))
    ) THEN
        RAISE EXCEPTION '@%-க்கு ஏற்கனவே ஒரு நிலுவையில் உள்ள கோரிக்கை உள்ளது.', v_target.handle;
    END IF;

    INSERT INTO public.team_invites_requests (team_id, sender_id, recipient_id, type, status)
    VALUES (p_team_id, v_sender_id, v_target.id, 'invite', 'pending')
    RETURNING id INTO v_req_id;

    RETURN jsonb_build_object(
        'request_id', v_req_id,
        'recipient_id', v_target.id,
        'recipient_handle', v_target.handle,
        'recipient_name', v_target.full_name,
        'team_name', v_team.team_name
    );
END;
$$;

-- 4. Member Requests to Join Team via Leader's @handle OR Team Code (Same Party Only)
CREATE OR REPLACE FUNCTION public.request_join_team(
    p_target TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_raw TEXT := TRIM(COALESCE(p_target, ''));
    v_clean_handle TEXT := LOWER(REPLACE(v_raw, '@', ''));
    v_requester RECORD;
    v_team RECORD;
    v_leader RECORD;
    v_req_id UUID;
    v_recent_count INTEGER;
BEGIN
    IF v_raw = '' THEN
        RAISE EXCEPTION 'தலைவரின் @handle அல்லது அணிக் குறியீட்டை (Team Code) உள்ளிடவும்.';
    END IF;

    SELECT * INTO v_requester FROM public.profiles WHERE id = v_user_id AND deleted_at IS NULL;
    IF v_requester.id IS NULL THEN
        RAISE EXCEPTION 'Profile not found';
    END IF;

    -- Rate limit
    SELECT COUNT(*) INTO v_recent_count
    FROM public.team_invites_requests
    WHERE sender_id = v_user_id AND created_at >= NOW() - INTERVAL '1 hour';

    IF v_recent_count >= 20 THEN
        RAISE EXCEPTION 'அதிக கோரிக்கைகள் அனுப்பப்பட்டுவிட்டன. சிறிது நேரம் கழித்து முயற்சிக்கவும்.';
    END IF;

    -- 1. Try matching exact Team Code first
    SELECT * INTO v_team
    FROM public.teams
    WHERE UPPER(team_code) = UPPER(v_raw) AND deleted_at IS NULL
    LIMIT 1;

    -- 2. If not matched by Team Code, look up Leader by @handle
    IF v_team.id IS NULL THEN
        SELECT * INTO v_leader
        FROM public.profiles
        WHERE LOWER(handle) = v_clean_handle AND role = 'leader' AND deleted_at IS NULL
        LIMIT 1;

        IF v_leader.id IS NOT NULL THEN
            SELECT * INTO v_team
            FROM public.teams
            WHERE leader_id = v_leader.id AND deleted_at IS NULL
            ORDER BY created_at ASC
            LIMIT 1;
        END IF;
    ELSE
        SELECT * INTO v_leader FROM public.profiles WHERE id = v_team.leader_id;
    END IF;

    IF v_team.id IS NULL THEN
        RAISE EXCEPTION 'அணி அல்லது தலைவர் (@%) காணப்படவில்லை. சரியான @handle அல்லது Team Code உள்ளிடவும்.', v_clean_handle;
    END IF;

    IF v_team.leader_id = v_user_id THEN
        RAISE EXCEPTION 'நீங்களே இந்த அணியின் தலைவராக உள்ளீர்கள்.';
    END IF;

    -- Strict Same-Party Check
    IF v_team.party_id <> v_requester.party_id THEN
        RAISE EXCEPTION 'வேறு கட்சியின் அணியில் சேர இயலாது (Cross-party join blocked).';
    END IF;

    -- Block check
    IF EXISTS (
        SELECT 1 FROM public.user_blocks
        WHERE (blocker_id = v_user_id AND blocked_id = v_team.leader_id)
           OR (blocker_id = v_team.leader_id AND blocked_id = v_user_id)
    ) THEN
        RAISE EXCEPTION 'இந்த அணிக்கு கோரிக்கை அனுப்ப இயலாது.';
    END IF;

    -- Already a member?
    IF EXISTS (
        SELECT 1 FROM public.team_members
        WHERE team_id = v_team.id AND member_id = v_user_id AND status = 'active'
    ) THEN
        RAISE EXCEPTION 'நீங்கள் ஏற்கனவே இந்த அணியில் உறுப்பினராக உள்ளீர்கள்.';
    END IF;

    -- Already pending?
    IF EXISTS (
        SELECT 1 FROM public.team_invites_requests
        WHERE team_id = v_team.id AND status = 'pending'
          AND ((sender_id = v_user_id AND recipient_id = v_team.leader_id)
            OR (recipient_id = v_user_id))
    ) THEN
        RAISE EXCEPTION 'இந்த அணிக்கு ஏற்கனவே நிலுவையில் உள்ள கோரிக்கை உள்ளது.';
    END IF;

    INSERT INTO public.team_invites_requests (team_id, sender_id, recipient_id, type, status)
    VALUES (v_team.id, v_user_id, v_team.leader_id, 'request', 'pending')
    RETURNING id INTO v_req_id;

    RETURN jsonb_build_object(
        'request_id', v_req_id,
        'team_id', v_team.id,
        'team_name', v_team.team_name,
        'leader_handle', COALESCE(v_leader.handle, ''),
        'leader_name', COALESCE(v_leader.full_name, '')
    );
END;
$$;

-- 5. Accept, Reject, or Cancel an Invite/Request (Server-side atomic add to team_members)
CREATE OR REPLACE FUNCTION public.respond_team_invite_request(
    p_request_id UUID,
    p_action TEXT -- 'accepted', 'rejected', 'cancelled'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_req RECORD;
    v_team RECORD;
    v_member_id UUID;
BEGIN
    IF p_action NOT IN ('accepted', 'rejected', 'cancelled') THEN
        RAISE EXCEPTION 'Invalid action: %', p_action;
    END IF;

    SELECT * INTO v_req FROM public.team_invites_requests WHERE id = p_request_id;
    IF v_req.id IS NULL THEN
        RAISE EXCEPTION 'கோரிக்கை கிடைக்கவில்லை.';
    END IF;

    IF v_req.status <> 'pending' THEN
        RAISE EXCEPTION 'இந்தக் கோரிக்கை ஏற்கனவே % செய்யப்பட்டுவிட்டது.', v_req.status;
    END IF;

    SELECT * INTO v_team FROM public.teams WHERE id = v_req.team_id AND deleted_at IS NULL;
    IF v_team.id IS NULL THEN
        RAISE EXCEPTION 'அணி கிடைக்கவில்லை.';
    END IF;

    IF p_action = 'cancelled' THEN
        IF v_req.sender_id <> v_user_id THEN
            RAISE EXCEPTION 'அனுப்பியவர் மட்டுமே ரத்து செய்ய முடியும்.';
        END IF;
    ELSE
        -- Accept/Reject must be by recipient (or active deputy for join requests)
        IF NOT (
            v_req.recipient_id = v_user_id
            OR (v_req.type = 'request' AND (v_team.leader_id = v_user_id OR public.is_deputy_active(v_team.id, v_user_id)))
        ) THEN
            RAISE EXCEPTION 'இக்கோரிக்கையை ஏற்கவோ நிராகரிக்கவோ உங்களுக்கு அனுமதி இல்லை.';
        END IF;
    END IF;

    UPDATE public.team_invites_requests
    SET status = p_action, updated_at = NOW()
    WHERE id = p_request_id;

    IF p_action = 'accepted' THEN
        v_member_id := CASE WHEN v_req.type = 'invite' THEN v_req.recipient_id ELSE v_req.sender_id END;

        -- Double-check same party permanently
        IF (SELECT party_id FROM public.profiles WHERE id = v_member_id) <> v_team.party_id THEN
            RAISE EXCEPTION 'Cross-party membership blocked.';
        END IF;

        INSERT INTO public.team_members (team_id, member_id, status, joined_at, updated_at)
        VALUES (v_req.team_id, v_member_id, 'active', NOW(), NOW())
        ON CONFLICT (team_id, member_id) DO UPDATE SET
            status = 'active',
            updated_at = NOW();
    END IF;

    RETURN jsonb_build_object(
        'success', TRUE,
        'status', p_action,
        'team_id', v_req.team_id
    );
END;
$$;

-- 6. List Pending Incoming & Outgoing Invites/Requests for Current User
CREATE OR REPLACE FUNCTION public.get_my_team_invites_requests()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_incoming JSONB;
    v_outgoing JSONB;
BEGIN
    SELECT COALESCE(jsonb_agg(row_data ORDER BY created_at DESC), '[]'::jsonb) INTO v_incoming
    FROM (
        SELECT
            r.id,
            r.team_id,
            t.team_name,
            t.team_code,
            r.type,
            r.status,
            r.created_at,
            sp.id AS sender_id,
            sp.full_name AS sender_name,
            sp.handle AS sender_handle,
            sp.party_position AS sender_position
        FROM public.team_invites_requests r
        JOIN public.teams t ON t.id = r.team_id
        JOIN public.profiles sp ON sp.id = r.sender_id
        WHERE r.status = 'pending'
          AND t.deleted_at IS NULL
          AND (
              r.recipient_id = v_user_id
              OR (r.type = 'request' AND (t.leader_id = v_user_id OR public.is_deputy_active(t.id, v_user_id)))
          )
    ) row_data;

    SELECT COALESCE(jsonb_agg(row_data ORDER BY created_at DESC), '[]'::jsonb) INTO v_outgoing
    FROM (
        SELECT
            r.id,
            r.team_id,
            t.team_name,
            t.team_code,
            r.type,
            r.status,
            r.created_at,
            rp.id AS recipient_id,
            rp.full_name AS recipient_name,
            rp.handle AS recipient_handle,
            rp.party_position AS recipient_position
        FROM public.team_invites_requests r
        JOIN public.teams t ON t.id = r.team_id
        JOIN public.profiles rp ON rp.id = r.recipient_id
        WHERE r.status = 'pending'
          AND t.deleted_at IS NULL
          AND r.sender_id = v_user_id
    ) row_data;

    RETURN jsonb_build_object(
        'incoming', v_incoming,
        'outgoing', v_outgoing
    );
END;
$$;

-- 7. Fetch Current Active Team for a Member (or null)
CREATE OR REPLACE FUNCTION public.get_member_current_team()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_res JSONB;
BEGIN
    SELECT jsonb_build_object(
        'team_id', t.id,
        'team_name', t.team_name,
        'team_code', t.team_code,
        'leader_id', t.leader_id,
        'leader_name', lp.full_name,
        'leader_handle', lp.handle,
        'joined_at', tm.joined_at
    ) INTO v_res
    FROM public.team_members tm
    JOIN public.teams t ON t.id = tm.team_id
    JOIN public.profiles lp ON lp.id = t.leader_id
    WHERE tm.member_id = v_user_id
      AND tm.status = 'active'
      AND t.deleted_at IS NULL
    ORDER BY tm.joined_at DESC
    LIMIT 1;

    RETURN v_res;
END;
$$;

GRANT EXECUTE ON FUNCTION public.ensure_leader_team() TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_team_invite(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_join_team(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.respond_team_invite_request(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_team_invites_requests() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_member_current_team() TO authenticated;
