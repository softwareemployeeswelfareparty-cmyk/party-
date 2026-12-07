-- ==============================================================================
-- 20261207000001_private_task_updates_audit_fixes.sql
-- Audit Fixes: task_assignments.completed_at, task_assignments.reference_url,
-- strict WITH CHECK RLS, updated RPCs for Monitoring & Link Resolution
-- ==============================================================================

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS reference_url TEXT;

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;

-- Backfill completed_at for existing completed rows
UPDATE public.task_assignments
SET completed_at = COALESCE(updated_at, created_at, NOW())
WHERE status IN ('completed', 'submitted') AND completed_at IS NULL;

-- Tighten task_assignments UPDATE RLS with explicit WITH CHECK
DROP POLICY IF EXISTS "Members can update own assignment progress" ON public.task_assignments;
CREATE POLICY "Members can update own assignment progress"
ON public.task_assignments FOR UPDATE TO authenticated
USING (
    public.is_active_account(auth.uid())
    AND (
        (member_id = auth.uid() AND public.can_access_task(task_id, auth.uid()))
        OR EXISTS (
            SELECT 1 FROM public.tasks t
            WHERE t.id = task_assignments.task_id
              AND public.can_manage_team_tasks(t.team_id, auth.uid())
        )
    )
)
WITH CHECK (
    public.is_active_account(auth.uid())
    AND (
        (member_id = auth.uid() AND public.can_access_task(task_id, auth.uid()))
        OR EXISTS (
            SELECT 1 FROM public.tasks t
            WHERE t.id = task_assignments.task_id
              AND public.can_manage_team_tasks(t.team_id, auth.uid())
        )
    )
);

-- Update resolve_task_by_share_token to return reference_url, progress_notes & completed_at
CREATE OR REPLACE FUNCTION public.resolve_task_by_share_token(p_token TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_task RECORD;
    v_leader RECORD;
    v_is_leader BOOLEAN := FALSE;
    v_attachments JSONB;
    v_assignment RECORD;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_active_account(v_user_id) THEN
        RETURN jsonb_build_object('authorized', FALSE, 'reason', 'access_denied');
    END IF;

    SELECT t.* INTO v_task
    FROM public.tasks t
    WHERE t.share_token = TRIM(p_token)
      AND t.deleted_at IS NULL
    LIMIT 1;

    -- Fallback only if share_token wasn't matched and p_token looks like a UUID
    IF v_task.id IS NULL AND TRIM(p_token) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
        SELECT t.* INTO v_task
        FROM public.tasks t
        WHERE t.id = TRIM(p_token)::uuid
          AND t.deleted_at IS NULL
        LIMIT 1;
    END IF;

    IF v_task.id IS NULL THEN
        RETURN jsonb_build_object('authorized', FALSE, 'reason', 'not_found');
    END IF;

    IF NOT public.can_access_task(v_task.id, v_user_id) THEN
        RETURN jsonb_build_object('authorized', FALSE, 'reason', 'access_denied');
    END IF;

    v_is_leader := public.can_manage_team_tasks(v_task.team_id, v_user_id);

    SELECT p.full_name, p.handle INTO v_leader
    FROM public.teams tm
    JOIN public.profiles p ON p.id = tm.leader_id
    WHERE tm.id = v_task.team_id;

    SELECT * INTO v_assignment
    FROM public.task_assignments
    WHERE task_id = v_task.id AND member_id = v_user_id;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', a.id,
        'file_path', a.file_path,
        'file_name', a.file_name,
        'media_type', a.media_type,
        'mime_type', a.mime_type,
        'uploader_role', a.uploader_role
    )), '[]'::jsonb) INTO v_attachments
    FROM public.task_attachments a
    WHERE a.task_id = v_task.id;

    RETURN jsonb_build_object(
        'authorized', TRUE,
        'is_leader', v_is_leader,
        'task', jsonb_build_object(
            'id', v_task.id,
            'team_id', v_task.team_id,
            'creator_id', v_task.creator_id,
            'task_number', v_task.task_number,
            'title', v_task.title,
            'event_name', v_task.event_name,
            'deadline', v_task.deadline,
            'platforms', v_task.platforms,
            'notes', v_task.notes,
            'priority', v_task.priority,
            'share_token', v_task.share_token,
            'external_link', v_task.external_link,
            'created_at', v_task.created_at,
            'submission_status', COALESCE(v_assignment.status, 'pending'),
            'progress_notes', v_assignment.progress_notes,
            'reference_url', v_assignment.reference_url,
            'completed_at', v_assignment.completed_at,
            'leader_name', COALESCE(v_leader.full_name, 'Team Leader'),
            'leader_handle', COALESCE(v_leader.handle, '')
        ),
        'attachments', v_attachments
    );
END;
$$;

-- Update get_member_tasks_grouped to include reference_url and completed_at
CREATE OR REPLACE FUNCTION public.get_member_tasks_grouped()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_tasks JSONB;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_active_account(v_user_id) THEN
        RETURN jsonb_build_object('tasks', '[]'::jsonb);
    END IF;

    SELECT COALESCE(jsonb_agg(row_data ORDER BY (row_data->>'deadline') ASC), '[]'::jsonb)
    INTO v_tasks
    FROM (
        SELECT jsonb_build_object(
            'id', t.id,
            'team_id', t.team_id,
            'creator_id', t.creator_id,
            'task_number', t.task_number,
            'title', t.title,
            'event_name', t.event_name,
            'deadline', t.deadline,
            'platforms', t.platforms,
            'notes', t.notes,
            'priority', t.priority,
            'share_token', t.share_token,
            'external_link', t.external_link,
            'created_at', t.created_at,
            'assigned_at', ta.created_at,
            'assignment_status', ta.status,
            'progress_notes', ta.progress_notes,
            'reference_url', ta.reference_url,
            'completed_at', ta.completed_at,
            'leader_name', lp.full_name,
            'leader_handle', lp.handle,
            'attachments', (
                SELECT COALESCE(jsonb_agg(jsonb_build_object(
                    'id', a.id,
                    'file_path', a.file_path,
                    'file_name', a.file_name,
                    'media_type', a.media_type,
                    'mime_type', a.mime_type,
                    'uploader_role', a.uploader_role
                )), '[]'::jsonb)
                FROM public.task_attachments a
                WHERE a.task_id = t.id
            )
        ) AS row_data
        FROM public.task_assignments ta
        JOIN public.tasks t ON t.id = ta.task_id
        JOIN public.teams tm ON tm.id = t.team_id
        JOIN public.team_members mem ON mem.team_id = tm.id AND mem.member_id = v_user_id AND mem.status = 'active'
        LEFT JOIN public.profiles lp ON lp.id = tm.leader_id
        WHERE ta.member_id = v_user_id
          AND t.deleted_at IS NULL
          AND tm.deleted_at IS NULL
    ) row_data;

    RETURN jsonb_build_object('tasks', v_tasks);
END;
$$;

-- Update update_member_task_progress to support optional p_reference_url and track completed_at
DROP FUNCTION IF EXISTS public.update_member_task_progress(UUID, TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.update_member_task_progress(
    p_task_id UUID,
    p_status TEXT,
    p_notes TEXT DEFAULT NULL,
    p_reference_url TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_task RECORD;
    v_leader_id UUID;
    v_member_handle TEXT;
BEGIN
    IF p_status NOT IN ('pending', 'in_progress', 'submitted', 'completed') THEN
        RAISE EXCEPTION 'Invalid progress status: %', p_status;
    END IF;

    IF NOT public.can_access_task(p_task_id, v_user_id) THEN
        RAISE EXCEPTION 'Access denied for this task';
    END IF;

    SELECT * INTO v_task FROM public.tasks WHERE id = p_task_id;
    SELECT leader_id INTO v_leader_id FROM public.teams WHERE id = v_task.team_id;
    SELECT handle INTO v_member_handle FROM public.profiles WHERE id = v_user_id;

    UPDATE public.task_assignments
    SET status = p_status,
        progress_notes = COALESCE(NULLIF(TRIM(p_notes), ''), progress_notes),
        reference_url = COALESCE(NULLIF(TRIM(p_reference_url), ''), reference_url),
        is_completed = (p_status IN ('submitted', 'completed')),
        completed_at = CASE
            WHEN p_status IN ('submitted', 'completed') THEN COALESCE(completed_at, NOW())
            ELSE NULL
        END,
        updated_at = NOW()
    WHERE task_id = p_task_id AND member_id = v_user_id;

    -- Notify Team Leader in real time
    IF v_leader_id IS NOT NULL AND v_leader_id <> v_user_id THEN
        INSERT INTO public.notifications (user_id, team_id, type, title, body, deep_link)
        VALUES (
            v_leader_id,
            v_task.team_id,
            'task_progress',
            'பணி நிலை புதுப்பிப்பு: ' || v_task.title,
            '@' || COALESCE(v_member_handle, 'member') || ' நிலையை "' || p_status || '" என மாற்றியுள்ளார்.',
            'tvktracker://task/' || COALESCE(v_task.share_token, v_task.id::text)
        );
    END IF;
END;
$$;

-- Update get_leader_task_progress to include completed_at & reference_url
CREATE OR REPLACE FUNCTION public.get_leader_task_progress(p_task_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_task RECORD;
    v_assignments JSONB;
BEGIN
    SELECT * INTO v_task FROM public.tasks WHERE id = p_task_id AND deleted_at IS NULL;
    IF v_task.id IS NULL OR NOT public.can_manage_team_tasks(v_task.team_id, v_user_id) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'assignment_id', ta.id,
        'member_id', ta.member_id,
        'member_name', p.full_name,
        'member_handle', p.handle,
        'status', ta.status,
        'requires_reassignment', ta.requires_reassignment,
        'progress_notes', ta.progress_notes,
        'reference_url', ta.reference_url,
        'completed_at', ta.completed_at,
        'updated_at', ta.updated_at
    ) ORDER BY ta.requires_reassignment DESC, ta.updated_at DESC), '[]'::jsonb) INTO v_assignments
    FROM public.task_assignments ta
    LEFT JOIN public.profiles p ON p.id = ta.member_id
    WHERE ta.task_id = p_task_id;

    RETURN jsonb_build_object('assignments', v_assignments);
END;
$$;

GRANT EXECUTE ON FUNCTION public.resolve_task_by_share_token(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_member_tasks_grouped() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_member_task_progress(UUID, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_leader_task_progress(UUID) TO authenticated;

-- Fix ensure_leader_team to ignore archived teams
CREATE OR REPLACE FUNCTION public.ensure_leader_team()
RETURNS public.teams
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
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

    SELECT * INTO v_team
    FROM public.teams
    WHERE leader_id = v_user_id AND deleted_at IS NULL AND COALESCE(is_archived, FALSE) = FALSE
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_team.id IS NOT NULL THEN
        RETURN v_team;
    END IF;

    SELECT * INTO v_team
    FROM public.teams
    WHERE public.is_deputy_active(id, v_user_id) AND deleted_at IS NULL AND COALESCE(is_archived, FALSE) = FALSE
    LIMIT 1;

    IF v_team.id IS NOT NULL THEN
        RETURN v_team;
    END IF;

    SELECT * INTO v_profile FROM public.profiles WHERE id = v_user_id AND deleted_at IS NULL;
    IF v_profile.id IS NULL THEN
        RAISE EXCEPTION 'Profile not found';
    END IF;

    IF v_profile.role <> 'leader' THEN
        RAISE EXCEPTION 'Only leaders can create a team';
    END IF;

    LOOP
        v_code := UPPER(SUBSTRING(MD5(RANDOM()::TEXT || CLOCK_TIMESTAMP()::TEXT) FROM 1 FOR 6));
        EXIT WHEN NOT EXISTS (SELECT 1 FROM public.teams WHERE team_code = v_code);
    END LOOP;

    INSERT INTO public.teams (party_id, leader_id, team_name, team_code)
    VALUES (
        v_profile.party_id,
        v_user_id,
        COALESCE(NULLIF(TRIM(v_profile.full_name), ''), v_profile.handle) || ' Team',
        v_code
    )
    RETURNING * INTO v_team;

    RETURN v_team;
END;
$$;

-- Tighten & fix tasks INSERT RLS so direct inserts also succeed for active team leaders/deputies
DROP POLICY IF EXISTS "Leader or Deputy can insert tasks" ON public.tasks;
CREATE POLICY "Leader or Deputy can insert tasks"
ON public.tasks FOR INSERT TO authenticated
WITH CHECK (
    public.can_manage_team_tasks(team_id, auth.uid())
    OR EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_id
          AND t.leader_id = auth.uid()
          AND t.deleted_at IS NULL
          AND COALESCE(t.is_archived, FALSE) = FALSE
    )
);

-- Atomic SECURITY DEFINER RPC for Leader/Deputy task creation + assignments + notifications
CREATE OR REPLACE FUNCTION public.create_leader_task(
    p_team_id UUID,
    p_title TEXT,
    p_event_name TEXT DEFAULT NULL,
    p_deadline TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '1 day'),
    p_platforms TEXT[] DEFAULT ARRAY['whatsapp'],
    p_notes TEXT DEFAULT NULL,
    p_priority TEXT DEFAULT 'medium',
    p_external_link TEXT DEFAULT NULL,
    p_assigned_member_ids UUID[] DEFAULT ARRAY[]::UUID[],
    p_save_as_template BOOLEAN DEFAULT FALSE,
    p_template_name TEXT DEFAULT NULL,
    p_reminders_config JSONB DEFAULT '[24, 2]'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_team_id UUID := p_team_id;
    v_team public.teams;
    v_task public.tasks;
    v_mem_id UUID;
    v_share_tok TEXT;
BEGIN
    IF v_user_id IS NULL OR NOT public.is_active_account(v_user_id) THEN
        RAISE EXCEPTION 'Active authenticated account required';
    END IF;

    -- Verify p_team_id or auto-resolve active team led/deputized by current user
    IF v_team_id IS NULL OR NOT public.can_manage_team_tasks(v_team_id, v_user_id) THEN
        SELECT * INTO v_team FROM public.ensure_leader_team();
        v_team_id := v_team.id;
    END IF;

    IF v_team_id IS NULL THEN
        RAISE EXCEPTION 'No active team found for this leader';
    END IF;

    INSERT INTO public.tasks (
        team_id, creator_id, title, event_name, deadline, platforms,
        notes, priority, external_link, is_template, reminders_config
    )
    VALUES (
        v_team_id,
        v_user_id,
        TRIM(p_title),
        NULLIF(TRIM(COALESCE(p_event_name, '')), ''),
        p_deadline,
        COALESCE(p_platforms, ARRAY['whatsapp']),
        NULLIF(TRIM(COALESCE(p_notes, '')), ''),
        COALESCE(NULLIF(TRIM(COALESCE(p_priority, '')), ''), 'medium'),
        NULLIF(TRIM(COALESCE(p_external_link, '')), ''),
        FALSE,
        COALESCE(p_reminders_config, '[24, 2]'::jsonb)
    )
    RETURNING * INTO v_task;

    v_share_tok := COALESCE(v_task.share_token, v_task.id::text);

    IF p_assigned_member_ids IS NOT NULL AND array_length(p_assigned_member_ids, 1) > 0 THEN
        FOREACH v_mem_id IN ARRAY p_assigned_member_ids
        LOOP
            INSERT INTO public.task_assignments (task_id, member_id, status)
            VALUES (v_task.id, v_mem_id, 'pending')
            ON CONFLICT DO NOTHING;

            INSERT INTO public.notifications (user_id, team_id, type, title, body, deep_link)
            VALUES (
                v_mem_id,
                v_team_id,
                'task_assigned',
                'புதிய பணி #' || v_task.task_number || ': ' || v_task.title,
                'காலக்கெடு: ' || TO_CHAR(v_task.deadline AT TIME ZONE 'Asia/Kolkata', 'DD/MM HH24:MI'),
                'tvktracker://task/' || v_share_tok
            );
        END LOOP;
    END IF;

    IF p_save_as_template THEN
        INSERT INTO public.tasks (
            team_id, creator_id, title, event_name, deadline, platforms,
            notes, priority, external_link, is_template, template_name, reminders_config
        )
        VALUES (
            v_team_id,
            v_user_id,
            TRIM(p_title),
            NULLIF(TRIM(COALESCE(p_event_name, '')), ''),
            p_deadline,
            COALESCE(p_platforms, ARRAY['whatsapp']),
            NULLIF(TRIM(COALESCE(p_notes, '')), ''),
            COALESCE(NULLIF(TRIM(COALESCE(p_priority, '')), ''), 'medium'),
            NULLIF(TRIM(COALESCE(p_external_link, '')), ''),
            TRUE,
            COALESCE(NULLIF(TRIM(COALESCE(p_template_name, '')), ''), TRIM(p_title)),
            COALESCE(p_reminders_config, '[24, 2]'::jsonb)
        );
    END IF;

    RETURN to_jsonb(v_task);
END;
$$;

GRANT EXECUTE ON FUNCTION public.create_leader_task(UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT[], TEXT, TEXT, TEXT, UUID[], BOOLEAN, TEXT, JSONB) TO authenticated;

