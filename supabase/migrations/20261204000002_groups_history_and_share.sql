-- ==============================================================================
-- 20261204000002_groups_history_and_share.sql
-- Adds Team Groups RLS & RPCs, Group ID in Leader Stats, and Handle Connection History
-- ==============================================================================

-- 1. RLS Policies for public.team_groups
DROP POLICY IF EXISTS "Team members and leaders can view team groups" ON public.team_groups;
CREATE POLICY "Team members and leaders can view team groups"
ON public.team_groups FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_groups.team_id
          AND t.party_id = public.get_auth_user_party_id()
          AND t.deleted_at IS NULL
    )
);

DROP POLICY IF EXISTS "Team leader can manage team groups" ON public.team_groups;
CREATE POLICY "Team leader can manage team groups"
ON public.team_groups FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_groups.team_id
          AND t.leader_id = auth.uid()
          AND t.deleted_at IS NULL
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_groups.team_id
          AND t.leader_id = auth.uid()
          AND t.deleted_at IS NULL
    )
);

-- 2. Update get_leader_dashboard_stats to include group_id and team groups list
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
    v_groups_list JSONB;
BEGIN
    SELECT (leader_id = v_leader_id OR public.is_deputy_active(p_team_id, v_leader_id))
    INTO v_is_authorized
    FROM public.teams
    WHERE id = p_team_id AND deleted_at IS NULL;

    IF NOT COALESCE(v_is_authorized, FALSE) THEN
        RAISE EXCEPTION 'Unauthorized to view team dashboard stats';
    END IF;

    SELECT COUNT(*) INTO v_total_members
    FROM public.team_members
    WHERE team_id = p_team_id AND status = 'active';

    SELECT COUNT(*) INTO v_pending_submissions
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE t.team_id = p_team_id AND ts.status = 'pending' AND t.deleted_at IS NULL;

    SELECT COUNT(*) INTO v_approved_submissions
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE t.team_id = p_team_id AND ts.status = 'approved' AND t.deleted_at IS NULL;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', tg.id,
        'team_id', tg.team_id,
        'name', tg.name,
        'created_at', tg.created_at,
        'member_count', (
            SELECT COUNT(*) FROM public.team_members tm
            WHERE tm.team_id = p_team_id AND tm.group_id = tg.id AND tm.status <> 'removed'
        )
    ) ORDER BY tg.name ASC), '[]'::jsonb) INTO v_groups_list
    FROM public.team_groups tg
    WHERE tg.team_id = p_team_id;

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

    SELECT COALESCE(jsonb_agg(mem_row), '[]'::jsonb) INTO v_member_stats
    FROM (
        SELECT
            p.id,
            tm.team_id,
            tm.member_id,
            tm.group_id,
            p.full_name,
            p.handle,
            p.photo_url,
            p.party_position,
            p.ward,
            tm.status AS member_status,
            tm.joined_at,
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
        'groups', v_groups_list,
        'tasks', v_task_list,
        'members', v_member_stats,
        'inactive_alerts', v_inactive_alert_list
    );
END;
$$;

-- 3. Create Team Group (Sub-team like 'Ward 5', 'Video Team')
CREATE OR REPLACE FUNCTION public.create_team_group(
    p_team_id UUID,
    p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_clean TEXT := TRIM(COALESCE(p_name, ''));
    v_group RECORD;
BEGIN
    IF v_clean = '' THEN
        RAISE EXCEPTION 'குழுவின் பெயரை உள்ளிடவும்.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id AND leader_id = v_user_id AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'அணித் தலைவர் மட்டுமே புதிய குழு உருவாக்க முடியும்.';
    END IF;

    INSERT INTO public.team_groups (team_id, name)
    VALUES (p_team_id, v_clean)
    RETURNING * INTO v_group;

    RETURN jsonb_build_object(
        'id', v_group.id,
        'team_id', v_group.team_id,
        'name', v_group.name,
        'created_at', v_group.created_at,
        'member_count', 0
    );
END;
$$;

-- 4. Assign / Move Team Member into a Sub-group
CREATE OR REPLACE FUNCTION public.assign_member_group(
    p_team_id UUID,
    p_member_id UUID,
    p_group_id UUID DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id AND leader_id = v_user_id AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'அணித் தலைவர் மட்டுமே குழு ஒதுக்கீடு செய்ய முடியும்.';
    END IF;

    UPDATE public.team_members
    SET group_id = p_group_id, updated_at = NOW()
    WHERE team_id = p_team_id AND member_id = p_member_id;
END;
$$;

-- 5. Full Handle Connection History (Accepted, Pending, Rejected, Cancelled)
CREATE OR REPLACE FUNCTION public.get_handle_connection_history()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_history JSONB;
    v_accepted_count INTEGER := 0;
    v_pending_count INTEGER := 0;
    v_total_count INTEGER := 0;
BEGIN
    SELECT COALESCE(jsonb_agg(item ORDER BY updated_at DESC), '[]'::jsonb) INTO v_history
    FROM (
        SELECT
            r.id,
            r.team_id,
            t.team_name,
            t.team_code,
            r.type,
            r.status,
            r.created_at,
            r.updated_at,
            CASE WHEN r.sender_id = v_user_id THEN 'outgoing' ELSE 'incoming' END AS direction,
            CASE WHEN r.sender_id = v_user_id THEN rp.full_name ELSE sp.full_name END AS other_name,
            CASE WHEN r.sender_id = v_user_id THEN rp.handle ELSE sp.handle END AS other_handle,
            CASE WHEN r.sender_id = v_user_id THEN rp.role::TEXT ELSE sp.role::TEXT END AS other_role,
            CASE WHEN r.sender_id = v_user_id THEN rp.party_position ELSE sp.party_position END AS other_position
        FROM public.team_invites_requests r
        JOIN public.teams t ON t.id = r.team_id
        JOIN public.profiles sp ON sp.id = r.sender_id
        JOIN public.profiles rp ON rp.id = r.recipient_id
        WHERE r.sender_id = v_user_id
           OR r.recipient_id = v_user_id
           OR t.leader_id = v_user_id
        LIMIT 100
    ) item;

    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status = 'accepted'),
        COUNT(*) FILTER (WHERE status = 'pending')
    INTO v_total_count, v_accepted_count, v_pending_count
    FROM public.team_invites_requests r
    JOIN public.teams t ON t.id = r.team_id
    WHERE r.sender_id = v_user_id
       OR r.recipient_id = v_user_id
       OR t.leader_id = v_user_id;

    RETURN jsonb_build_object(
        'total_events', v_total_count,
        'accepted_count', v_accepted_count,
        'pending_count', v_pending_count,
        'history', v_history
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.create_team_group(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_member_group(UUID, UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_handle_connection_history() TO authenticated;
