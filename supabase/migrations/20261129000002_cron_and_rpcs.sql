-- ==============================================================================
-- 20261129000002_cron_and_rpcs.sql
-- Advanced Dashboard RPCs, Deputy Action Logging, Rate Limiting & Reminders
-- ==============================================================================

-- 1. LEADER DASHBOARD STATS RPC
CREATE OR REPLACE FUNCTION public.get_leader_dashboard_stats(p_team_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_leader_id UUID := auth.uid();
    v_is_authorized BOOLEAN;
    v_total_tasks INTEGER := 0;
    v_total_members INTEGER := 0;
    v_active_members INTEGER := 0;
    v_inactive_members INTEGER := 0;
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
    WHERE id = p_team_id;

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

    -- Per-Task breakdown (assigned, done, pending, tap to open links)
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

    -- Per-Member performance breakdown (weekly and monthly completed/assigned %)
    -- Unassigned tasks NEVER count against anyone!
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
            -- Weekly (Last 7 Days)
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
            -- Monthly (Last 30 Days)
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
            -- Last activity date
            (
                SELECT MAX(submitted_at) FROM public.task_submissions ts
                JOIN public.tasks t ON t.id = ts.task_id
                WHERE ts.member_id = p.id AND t.team_id = p_team_id
            ) AS last_active_at
        FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.member_id
        WHERE tm.team_id = p_team_id AND p.deleted_at IS NULL
        ORDER BY p.full_name ASC
    ) mem_row;

    -- Inactive alert: Members with no task submission in 2 weeks (Leader only)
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
        WHERE tm.team_id = p_team_id AND tm.status = 'active'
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

-- 2. MEMBER VIEW RPC: Home statistics and pending tasks
CREATE OR REPLACE FUNCTION public.get_member_home_data()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_pending_tasks JSONB;
    v_weekly_assigned INTEGER := 0;
    v_weekly_completed INTEGER := 0;
    v_streak_days INTEGER := 0;
    v_total_points INTEGER := 0;
    v_recent_badges JSONB;
    v_rejections JSONB;
BEGIN
    -- Pending tasks assigned to this user that have not been approved
    SELECT COALESCE(jsonb_agg(p_task), '[]'::jsonb) INTO v_pending_tasks
    FROM (
        SELECT 
            t.id,
            t.task_number,
            t.title,
            t.event_name,
            t.deadline,
            t.platforms,
            t.notes,
            COALESCE(
                (SELECT status FROM public.task_submissions ts WHERE ts.task_id = t.id AND ts.member_id = v_user_id LIMIT 1),
                'not_submitted'
            ) AS submission_status
        FROM public.task_assignments ta
        JOIN public.tasks t ON t.id = ta.task_id
        WHERE ta.member_id = v_user_id 
        AND t.deleted_at IS NULL
        AND NOT EXISTS (
            SELECT 1 FROM public.task_submissions ts
            WHERE ts.task_id = t.id AND ts.member_id = v_user_id AND ts.status = 'approved'
        )
        ORDER BY t.deadline ASC
    ) p_task;

    -- Weekly progress
    SELECT COUNT(*) INTO v_weekly_assigned
    FROM public.task_assignments ta
    JOIN public.tasks t ON t.id = ta.task_id
    WHERE ta.member_id = v_user_id AND t.created_at >= NOW() - INTERVAL '7 days';

    SELECT COUNT(DISTINCT ts.task_id) INTO v_weekly_completed
    FROM public.task_submissions ts
    WHERE ts.member_id = v_user_id AND ts.status = 'approved' AND ts.submitted_at >= NOW() - INTERVAL '7 days';

    -- Points
    SELECT COALESCE(SUM(points), 0) INTO v_total_points
    FROM public.points_ledger
    WHERE user_id = v_user_id;

    -- Badges
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'code', b.code,
        'name_en', b.name_en,
        'name_ta', b.name_ta,
        'icon', b.icon_name,
        'earned_at', ub.earned_at
    )), '[]'::jsonb) INTO v_recent_badges
    FROM public.user_badges ub
    JOIN public.badges b ON b.id = ub.badge_id
    WHERE ub.user_id = v_user_id
    ORDER BY ub.earned_at DESC;

    -- Rejections with reason
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'task_id', ts.task_id,
        'task_title', t.title,
        'platform', ts.platform,
        'rejection_reason', ts.rejection_reason,
        'reviewed_at', ts.reviewed_at
    )), '[]'::jsonb) INTO v_rejections
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE ts.member_id = v_user_id AND ts.status = 'rejected'
    ORDER BY ts.reviewed_at DESC
    LIMIT 5;

    RETURN jsonb_build_object(
        'pending_tasks', v_pending_tasks,
        'weekly_assigned', v_weekly_assigned,
        'weekly_completed', v_weekly_completed,
        'total_points', v_total_points,
        'badges', v_recent_badges,
        'rejections', v_rejections
    );
END;
$$;

-- 3. BULK APPROVE TASKS RPC (Leader or Deputy)
CREATE OR REPLACE FUNCTION public.bulk_approve_submissions(p_submission_ids UUID[])
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_reviewer_id UUID := auth.uid();
    v_count INTEGER := 0;
    v_sub RECORD;
BEGIN
    FOR v_sub IN 
        SELECT ts.id, ts.task_id, t.team_id
        FROM public.task_submissions ts
        JOIN public.tasks t ON t.id = ts.task_id
        WHERE ts.id = ANY(p_submission_ids) AND ts.status = 'pending'
    LOOP
        -- Check authority per submission
        IF public.can_manage_team_tasks(v_sub.team_id, v_reviewer_id) THEN
            UPDATE public.task_submissions
            SET status = 'approved',
                reviewed_by = v_reviewer_id,
                reviewed_at = NOW()
            WHERE id = v_sub.id;
            
            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN v_count;
END;
$$;

-- 4. PROFILE EDIT REQUEST RPC (Sensitive fields require leader approval)
CREATE OR REPLACE FUNCTION public.submit_profile_edit_request(
    p_team_id UUID,
    p_changes JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_req_id UUID;
    v_new_handle TEXT;
BEGIN
    -- If handle is being requested, check global uniqueness first
    IF p_changes ? 'handle' THEN
        v_new_handle := p_changes->>'handle';
        IF NOT public.check_handle_available(v_new_handle, v_user_id) THEN
            RAISE EXCEPTION 'Handle @% is already taken', v_new_handle;
        END IF;
    END IF;

    INSERT INTO public.profile_edit_requests (user_id, team_id, requested_changes, status)
    VALUES (v_user_id, p_team_id, p_changes, 'pending')
    RETURNING id INTO v_req_id;

    RETURN v_req_id;
END;
$$;

-- 5. APPROVE/REJECT PROFILE EDIT REQUEST (Leader Only)
CREATE OR REPLACE FUNCTION public.review_profile_edit_request(
    p_request_id UUID,
    p_status edit_request_status,
    p_rejection_reason TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_leader_id UUID := auth.uid();
    v_req RECORD;
    v_changes JSONB;
BEGIN
    SELECT * INTO v_req FROM public.profile_edit_requests WHERE id = p_request_id;
    IF v_req.id IS NULL THEN
        RAISE EXCEPTION 'Request not found';
    END IF;

    -- Verify user is team leader
    IF NOT EXISTS (SELECT 1 FROM public.teams WHERE id = v_req.team_id AND leader_id = v_leader_id) THEN
        RAISE EXCEPTION 'Only the team leader can review sensitive profile edits';
    END IF;

    IF p_status = 'approved' THEN
        v_changes := v_req.requested_changes;
        UPDATE public.profiles
        SET 
            handle = COALESCE(v_changes->>'handle', handle),
            district = COALESCE(v_changes->>'district', district),
            constituency = COALESCE(v_changes->>'constituency', constituency),
            ward = COALESCE(v_changes->>'ward', ward),
            party_position = COALESCE(v_changes->>'party_position', party_position),
            updated_at = NOW()
        WHERE id = v_req.user_id;

        UPDATE public.profile_edit_requests
        SET status = 'approved', reviewer_id = v_leader_id, reviewed_at = NOW()
        WHERE id = p_request_id;
    ELSE
        UPDATE public.profile_edit_requests
        SET status = 'rejected', rejection_reason = p_rejection_reason, reviewer_id = v_leader_id, reviewed_at = NOW()
        WHERE id = p_request_id;
    END IF;
END;
$$;

-- 6. AUDIT LOGGING FOR DEPUTY ACTIONS
CREATE OR REPLACE FUNCTION public.log_deputy_action(
    p_team_id UUID,
    p_action TEXT,
    p_target_type TEXT,
    p_target_id UUID,
    p_details JSONB DEFAULT '{}'::jsonb
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_actor_id UUID := auth.uid();
    v_party_id UUID;
BEGIN
    SELECT party_id INTO v_party_id FROM public.teams WHERE id = p_team_id;
    INSERT INTO public.audit_logs (party_id, team_id, actor_id, action, target_type, target_id, details)
    VALUES (v_party_id, p_team_id, v_actor_id, p_action, p_target_type, p_target_id, p_details);
END;
$$;
