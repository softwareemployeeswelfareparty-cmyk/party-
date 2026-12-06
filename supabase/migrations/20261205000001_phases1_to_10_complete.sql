-- ==============================================================================
-- 20261205000001_phases1_to_10_complete.sql
-- Phases 1-10: Unique Handles + Rename, Friend/Team Connections + Realtime,
-- Task Attachments & Storage Security, Opaque Task Share Tokens, Granular
-- Progress Tracking, Notifications, and True Permanent Account Deletion Support
-- ==============================================================================

-- 1. SCHEMA EXTENSIONS ON EXISTING TABLES
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS account_status TEXT NOT NULL DEFAULT 'active'
    CHECK (account_status IN ('active', 'deleting', 'suspended'));

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS deletion_requested_at TIMESTAMPTZ;

ALTER TABLE public.teams
    ADD COLUMN IF NOT EXISTS is_archived BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.teams
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ;

ALTER TABLE public.tasks
    ADD COLUMN IF NOT EXISTS priority TEXT NOT NULL DEFAULT 'medium'
    CHECK (priority IN ('low', 'medium', 'high', 'urgent'));

ALTER TABLE public.tasks
    ADD COLUMN IF NOT EXISTS share_token TEXT UNIQUE DEFAULT ENCODE(gen_random_bytes(16), 'hex');

ALTER TABLE public.tasks
    ADD COLUMN IF NOT EXISTS external_link TEXT;

UPDATE public.tasks
SET share_token = ENCODE(gen_random_bytes(16), 'hex')
WHERE share_token IS NULL;

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'in_progress', 'submitted', 'completed', 'rejected', 'reassignment_required'));

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS requires_reassignment BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS progress_notes TEXT;

ALTER TABLE public.task_assignments
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

-- Sync existing completed assignments cleanly
UPDATE public.task_assignments
SET status = 'completed'
WHERE is_completed = TRUE AND status = 'pending';

-- 2. REFERENTIAL INTEGRITY ADJUSTMENTS FOR PERMANENT ACCOUNT DELETION (Phase 10G)
-- Allow shared team records (tasks, announcements, events, audit logs, archived teams,
-- and unassigned reassignment placeholders) to remain intact when a user permanently deletes
-- their account without cascading deletion onto other users' data.

-- 2.1 teams.leader_id nullable + ON DELETE SET NULL
ALTER TABLE public.teams ALTER COLUMN leader_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.teams'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass AND conkey = ARRAY[
          (SELECT attnum FROM pg_attribute WHERE attrelid = 'public.teams'::regclass AND attname = 'leader_id')
      ];
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.teams DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.teams
        ADD CONSTRAINT teams_leader_id_fkey FOREIGN KEY (leader_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.2 tasks.creator_id nullable + ON DELETE SET NULL
ALTER TABLE public.tasks ALTER COLUMN creator_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.tasks'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass;
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.tasks DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.tasks
        ADD CONSTRAINT tasks_creator_id_fkey FOREIGN KEY (creator_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.3 task_assignments.member_id nullable + ON DELETE SET NULL (for reassignment_required tasks)
ALTER TABLE public.task_assignments ALTER COLUMN member_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.task_assignments'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass;
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.task_assignments DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.task_assignments
        ADD CONSTRAINT task_assignments_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- Replace strict (task_id, member_id) unique constraint with partial unique index so NULL member_id reassignment rows are allowed
ALTER TABLE public.task_assignments DROP CONSTRAINT IF EXISTS task_assignments_task_id_member_id_key;
CREATE UNIQUE INDEX IF NOT EXISTS idx_task_assignments_task_member_unique
ON public.task_assignments(task_id, member_id)
WHERE member_id IS NOT NULL;

-- 2.4 task_submissions.reviewed_by ON DELETE SET NULL
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.task_submissions'::regclass AND contype = 'f'
      AND conkey = ARRAY[
          (SELECT attnum FROM pg_attribute WHERE attrelid = 'public.task_submissions'::regclass AND attname = 'reviewed_by')
      ];
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.task_submissions DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.task_submissions
        ADD CONSTRAINT task_submissions_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.5 announcements.sender_id nullable + ON DELETE SET NULL
ALTER TABLE public.announcements ALTER COLUMN sender_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.announcements'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass;
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.announcements DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.announcements
        ADD CONSTRAINT announcements_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.6 events.creator_id nullable + ON DELETE SET NULL
ALTER TABLE public.events ALTER COLUMN creator_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.events'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass;
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.events DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.events
        ADD CONSTRAINT events_creator_id_fkey FOREIGN KEY (creator_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.7 audit_logs.actor_id nullable + ON DELETE SET NULL
ALTER TABLE public.audit_logs ALTER COLUMN actor_id DROP NOT NULL;
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.audit_logs'::regclass AND contype = 'f'
      AND confrelid = 'public.profiles'::regclass;
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.audit_logs DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.audit_logs
        ADD CONSTRAINT audit_logs_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 2.8 profile_edit_requests.reviewer_id ON DELETE SET NULL
DO $$ DECLARE v_con TEXT; BEGIN
    SELECT conname INTO v_con FROM pg_constraint
    WHERE conrelid = 'public.profile_edit_requests'::regclass AND contype = 'f'
      AND conkey = ARRAY[
          (SELECT attnum FROM pg_attribute WHERE attrelid = 'public.profile_edit_requests'::regclass AND attname = 'reviewer_id')
      ];
    IF v_con IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.profile_edit_requests DROP CONSTRAINT %I', v_con);
    END IF;
    ALTER TABLE public.profile_edit_requests
        ADD CONSTRAINT profile_edit_requests_reviewer_id_fkey FOREIGN KEY (reviewer_id) REFERENCES public.profiles(id) ON DELETE SET NULL;
END $$;

-- 3. NEW TABLES FOR PHASE 4, 7, 8 & 10

-- 3.1 TASK ATTACHMENTS TABLE (Images & Videos linked to task + uploader)
CREATE TABLE IF NOT EXISTS public.task_attachments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id UUID NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
    uploader_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
    uploader_role TEXT NOT NULL DEFAULT 'member' CHECK (uploader_role IN ('leader', 'member')),
    file_path TEXT NOT NULL UNIQUE,
    file_name TEXT NOT NULL,
    media_type TEXT NOT NULL CHECK (media_type IN ('image', 'video')),
    mime_type TEXT NOT NULL,
    file_size_bytes BIGINT NOT NULL,
    sha256_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_task_attachments_task ON public.task_attachments(task_id);
CREATE INDEX IF NOT EXISTS idx_task_attachments_uploader ON public.task_attachments(uploader_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_task_attachments_dedup
ON public.task_attachments(task_id, uploader_id, sha256_hash)
WHERE uploader_id IS NOT NULL;

-- 3.2 IN-APP NOTIFICATIONS TABLE (Realtime + Audit)
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    team_id UUID REFERENCES public.teams(id) ON DELETE CASCADE,
    type TEXT NOT NULL,
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    deep_link TEXT,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user ON public.notifications(user_id, created_at DESC);

-- 3.3 PERMANENT ACCOUNT DELETION JOBS (Idempotent status tracking; PII cleared on completion)
CREATE TABLE IF NOT EXISTS public.account_deletion_jobs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL UNIQUE,
    status TEXT NOT NULL DEFAULT 'initiated'
        CHECK (status IN ('initiated', 'revoked', 'notified', 'storage_cleaned', 'db_cleaned', 'auth_deleted', 'completed', 'failed')),
    step_details JSONB NOT NULL DEFAULT '{}'::jsonb,
    error_message TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. STORAGE BUCKET & SECURE RLS POLICIES (Phase 7)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'task-media',
    'task-media',
    false,
    52428800, -- 50 MB max per file
    ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/quicktime', 'video/webm']
)
ON CONFLICT (id) DO UPDATE SET
    public = false,
    file_size_limit = 52428800;

-- 5. ACTIVE ACCOUNT & SECURITY HELPER FUNCTIONS (Phase 10F)

CREATE OR REPLACE FUNCTION public.is_active_account(p_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = p_user_id
          AND deleted_at IS NULL
          AND account_status = 'active'
          AND status <> 'removed'
    );
$$;

-- Update can_manage_team_tasks to require active account + unarchived active team
CREATE OR REPLACE FUNCTION public.can_manage_team_tasks(p_team_id UUID, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
AS $$
DECLARE
    v_can BOOLEAN;
BEGIN
    IF NOT public.is_active_account(p_user_id) THEN
        RETURN FALSE;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id
          AND deleted_at IS NULL
          AND is_archived = FALSE
          AND (
              leader_id = p_user_id
              OR (
                  deputy_id = p_user_id
                  AND (deputy_active_from IS NULL OR NOW() >= deputy_active_from)
                  AND (deputy_active_until IS NULL OR NOW() <= deputy_active_until)
              )
          )
    ) INTO v_can;
    RETURN COALESCE(v_can, FALSE);
END;
$$;

-- Check if a user can access a specific task (Active Leader/Deputy OR Assigned Active Member)
CREATE OR REPLACE FUNCTION public.can_access_task(p_task_id UUID, p_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
AS $$
DECLARE
    v_team_id UUID;
BEGIN
    IF NOT public.is_active_account(p_user_id) THEN
        RETURN FALSE;
    END IF;

    SELECT team_id INTO v_team_id
    FROM public.tasks
    WHERE id = p_task_id AND deleted_at IS NULL;

    IF v_team_id IS NULL THEN
        RETURN FALSE;
    END IF;

    IF public.can_manage_team_tasks(v_team_id, p_user_id) THEN
        RETURN TRUE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.task_assignments ta
        JOIN public.team_members tm ON tm.team_id = v_team_id AND tm.member_id = p_user_id
        WHERE ta.task_id = p_task_id
          AND ta.member_id = p_user_id
          AND tm.status = 'active'
    );
END;
$$;

-- 6. RLS POLICIES FOR NEW & UPDATED TABLES (Phase 8 & 10F)

ALTER TABLE public.task_attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.account_deletion_jobs ENABLE ROW LEVEL SECURITY;

-- 6.1 task_attachments RLS
DROP POLICY IF EXISTS "Authorized task users can view attachments" ON public.task_attachments;
CREATE POLICY "Authorized task users can view attachments"
ON public.task_attachments FOR SELECT TO authenticated
USING (public.can_access_task(task_id, auth.uid()));

DROP POLICY IF EXISTS "Authorized task users can upload attachments" ON public.task_attachments;
CREATE POLICY "Authorized task users can upload attachments"
ON public.task_attachments FOR INSERT TO authenticated
WITH CHECK (
    uploader_id = auth.uid()
    AND public.can_access_task(task_id, auth.uid())
);

DROP POLICY IF EXISTS "Uploaders or leaders can delete attachments" ON public.task_attachments;
CREATE POLICY "Uploaders or leaders can delete attachments"
ON public.task_attachments FOR DELETE TO authenticated
USING (
    uploader_id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_attachments.task_id
          AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

-- 6.2 notifications RLS
DROP POLICY IF EXISTS "Active users can view own notifications" ON public.notifications;
CREATE POLICY "Active users can view own notifications"
ON public.notifications FOR SELECT TO authenticated
USING (user_id = auth.uid() AND public.is_active_account(auth.uid()));

DROP POLICY IF EXISTS "Active users can mark own notifications read" ON public.notifications;
CREATE POLICY "Active users can mark own notifications read"
ON public.notifications FOR UPDATE TO authenticated
USING (user_id = auth.uid() AND public.is_active_account(auth.uid()));

-- 6.3 account_deletion_jobs RLS (users can read their own deletion job status)
DROP POLICY IF EXISTS "Users can view own deletion job status" ON public.account_deletion_jobs;
CREATE POLICY "Users can view own deletion job status"
ON public.account_deletion_jobs FOR SELECT TO authenticated
USING (user_id = auth.uid());

-- 6.4 Enforce active account on tasks & task_assignments & task_submissions
DROP POLICY IF EXISTS "Users can view tasks assigned to them or tasks in their team if leader/deputy" ON public.tasks;
CREATE POLICY "Users can view tasks assigned to them or tasks in their team if leader/deputy"
ON public.tasks FOR SELECT TO authenticated
USING (
    public.is_active_account(auth.uid())
    AND deleted_at IS NULL
    AND public.can_access_task(id, auth.uid())
);

DROP POLICY IF EXISTS "Users can view assignments for their team" ON public.task_assignments;
CREATE POLICY "Users can view assignments for their team"
ON public.task_assignments FOR SELECT TO authenticated
USING (
    public.is_active_account(auth.uid())
    AND (
        member_id = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.tasks t
            WHERE t.id = task_assignments.task_id
              AND public.can_manage_team_tasks(t.team_id, auth.uid())
        )
    )
);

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
);

DROP POLICY IF EXISTS "Assigned members can submit their tasks" ON public.task_submissions;
CREATE POLICY "Assigned members can submit their tasks"
ON public.task_submissions FOR INSERT TO authenticated
WITH CHECK (
    public.is_active_account(auth.uid())
    AND member_id = auth.uid()
    AND public.can_access_task(task_id, auth.uid())
);

DROP POLICY IF EXISTS "Members can edit pending submissions; leaders/deputies can approve/reject" ON public.task_submissions;
CREATE POLICY "Members can edit pending submissions; leaders/deputies can approve/reject"
ON public.task_submissions FOR UPDATE TO authenticated
USING (
    public.is_active_account(auth.uid())
    AND (
        (member_id = auth.uid() AND status IN ('pending', 'rejected', 'pending_reapproval') AND public.can_access_task(task_id, auth.uid()))
        OR EXISTS (
            SELECT 1 FROM public.tasks t
            WHERE t.id = task_submissions.task_id
              AND public.can_manage_team_tasks(t.team_id, auth.uid())
        )
    )
);

-- 6.5 Storage RLS on storage.objects for task-media bucket (path format: <task_id>/<uploader_id>/<filename>)
DROP POLICY IF EXISTS "Task media authorized read" ON storage.objects;
CREATE POLICY "Task media authorized read"
ON storage.objects FOR SELECT TO authenticated
USING (
    bucket_id = 'task-media'
    AND public.is_active_account(auth.uid())
    AND public.can_access_task(((storage.foldername(name))[1])::uuid, auth.uid())
);

DROP POLICY IF EXISTS "Task media authorized upload" ON storage.objects;
CREATE POLICY "Task media authorized upload"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
    bucket_id = 'task-media'
    AND public.is_active_account(auth.uid())
    AND (storage.foldername(name))[2] = auth.uid()::text
    AND public.can_access_task(((storage.foldername(name))[1])::uuid, auth.uid())
);

DROP POLICY IF EXISTS "Task media owner delete" ON storage.objects;
CREATE POLICY "Task media owner delete"
ON storage.objects FOR DELETE TO authenticated
USING (
    bucket_id = 'task-media'
    AND (storage.foldername(name))[2] = auth.uid()::text
);

-- 7. PHASE 1: RENAME HANDLE RPC
CREATE OR REPLACE FUNCTION public.rename_my_handle(p_new_handle TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_clean TEXT := LOWER(TRIM(REPLACE(COALESCE(p_new_handle, ''), '@', '')));
BEGIN
    IF NOT public.is_active_account(v_user_id) THEN
        RAISE EXCEPTION 'Account is not active.';
    END IF;

    IF v_clean = '' OR LENGTH(v_clean) < 3 OR LENGTH(v_clean) > 30 THEN
        RAISE EXCEPTION 'ஹேண்டில் 3 முதல் 30 எழுத்துக்களுக்குள் இருக்க வேண்டும்.';
    END IF;

    IF v_clean !~ '^[a-z0-9_]+$' THEN
        RAISE EXCEPTION 'ஹேண்டிலில் ஆங்கில எழுத்துக்கள், எண்கள் மற்றும் _ மட்டுமே இருக்கலாம்.';
    END IF;

    IF NOT public.check_handle_available(v_clean, v_user_id) THEN
        RAISE EXCEPTION '@% ஏற்கனவே பயன்பாட்டில் உள்ளது (Handle already exists).', v_clean;
    END IF;

    UPDATE public.profiles
    SET handle = v_clean, updated_at = NOW()
    WHERE id = v_user_id;

    RETURN v_clean;
END;
$$;

-- 8. PHASE 5: SECURE TASK LINK RESOLUTION BY OPAQUE SHARE TOKEN
CREATE OR REPLACE FUNCTION public.resolve_task_by_share_token(p_token TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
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
    WHERE (t.share_token = TRIM(p_token) OR t.id::text = TRIM(p_token))
      AND t.deleted_at IS NULL
    LIMIT 1;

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
            'leader_name', COALESCE(v_leader.full_name, 'Team Leader'),
            'leader_handle', COALESCE(v_leader.handle, '')
        ),
        'attachments', v_attachments
    );
END;
$$;

-- 9. PHASE 4 & 6: MEMBER TASKS GROUPED + REALTIME PROGRESS UPDATE + LEADER PROGRESS VIEW
CREATE OR REPLACE FUNCTION public.get_member_tasks_grouped()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_tasks JSONB;
BEGIN
    IF NOT public.is_active_account(v_user_id) THEN
        RETURN jsonb_build_object('tasks', '[]'::jsonb);
    END IF;

    SELECT COALESCE(jsonb_agg(row_data ORDER BY deadline ASC), '[]'::jsonb) INTO v_tasks
    FROM (
        SELECT
            t.id,
            t.team_id,
            t.creator_id,
            t.task_number,
            t.title,
            t.event_name,
            t.deadline,
            t.platforms,
            t.notes,
            t.priority,
            t.share_token,
            t.external_link,
            t.created_at,
            ta.created_at AS assigned_at,
            ta.status AS assignment_status,
            ta.progress_notes,
            ta.updated_at AS progress_updated_at,
            lp.full_name AS leader_name,
            lp.handle AS leader_handle,
            COALESCE((
                SELECT jsonb_agg(jsonb_build_object(
                    'id', a.id,
                    'file_path', a.file_path,
                    'file_name', a.file_name,
                    'media_type', a.media_type,
                    'mime_type', a.mime_type,
                    'uploader_role', a.uploader_role
                ))
                FROM public.task_attachments a
                WHERE a.task_id = t.id
            ), '[]'::jsonb) AS attachments,
            COALESCE((
                SELECT status::text FROM public.task_submissions ts
                WHERE ts.task_id = t.id AND ts.member_id = v_user_id
                ORDER BY ts.submitted_at DESC LIMIT 1
            ), ta.status) AS submission_status
        FROM public.task_assignments ta
        JOIN public.tasks t ON t.id = ta.task_id
        JOIN public.teams tm ON tm.id = t.team_id
        JOIN public.team_members mem ON mem.team_id = t.team_id AND mem.member_id = v_user_id AND mem.status = 'active'
        LEFT JOIN public.profiles lp ON lp.id = tm.leader_id
        WHERE ta.member_id = v_user_id
          AND t.deleted_at IS NULL
          AND tm.deleted_at IS NULL
    ) row_data;

    RETURN jsonb_build_object('tasks', v_tasks);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_member_task_progress(
    p_task_id UUID,
    p_status TEXT,
    p_notes TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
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
        is_completed = (p_status IN ('submitted', 'completed')),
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

CREATE OR REPLACE FUNCTION public.get_leader_task_progress(p_task_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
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
        'updated_at', ta.updated_at
    ) ORDER BY ta.requires_reassignment DESC, ta.updated_at DESC), '[]'::jsonb) INTO v_assignments
    FROM public.task_assignments ta
    LEFT JOIN public.profiles p ON p.id = ta.member_id
    WHERE ta.task_id = p_task_id;

    RETURN jsonb_build_object('assignments', v_assignments);
END;
$$;

-- 10. PHASE 10C & 10D: TASK REASSIGNMENT & AUTHORIZED LEADERSHIP TRANSFER

CREATE OR REPLACE FUNCTION public.reassign_task_assignment(
    p_assignment_id UUID,
    p_new_member_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_assign RECORD;
    v_task RECORD;
    v_is_member_active BOOLEAN;
BEGIN
    SELECT * INTO v_assign FROM public.task_assignments WHERE id = p_assignment_id;
    IF v_assign.id IS NULL THEN
        RAISE EXCEPTION 'Assignment not found';
    END IF;

    SELECT * INTO v_task FROM public.tasks WHERE id = v_assign.task_id AND deleted_at IS NULL;
    IF NOT public.can_manage_team_tasks(v_task.team_id, v_user_id) THEN
        RAISE EXCEPTION 'Only team leader or deputy can reassign tasks';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.member_id
        WHERE tm.team_id = v_task.team_id
          AND tm.member_id = p_new_member_id
          AND tm.status = 'active'
          AND p.deleted_at IS NULL
          AND p.account_status = 'active'
    ) INTO v_is_member_active;

    IF NOT v_is_member_active THEN
        RAISE EXCEPTION 'Selected user is not an active member of this team';
    END IF;

    -- Check if new member is already assigned to this task
    IF EXISTS (
        SELECT 1 FROM public.task_assignments
        WHERE task_id = v_assign.task_id AND member_id = p_new_member_id AND id <> p_assignment_id
    ) THEN
        -- Remove redundant reassignment placeholder
        DELETE FROM public.task_assignments WHERE id = p_assignment_id;
    ELSE
        UPDATE public.task_assignments
        SET member_id = p_new_member_id,
            status = 'pending',
            requires_reassignment = FALSE,
            progress_notes = NULL,
            updated_at = NOW()
        WHERE id = p_assignment_id;
    END IF;

    INSERT INTO public.notifications (user_id, team_id, type, title, body, deep_link)
    VALUES (
        p_new_member_id,
        v_task.team_id,
        'task_assigned',
        'புதிய பணி ஒதுக்கீடு: ' || v_task.title,
        'தலைவர் உங்களுக்கு ஒரு பணியை மறுஒதுக்கீடு செய்துள்ளார்.',
        'tvktracker://task/' || COALESCE(v_task.share_token, v_task.id::text)
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.transfer_team_leadership(
    p_team_id UUID,
    p_new_leader_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_team RECORD;
BEGIN
    SELECT * INTO v_team FROM public.teams WHERE id = p_team_id AND deleted_at IS NULL;
    IF v_team.id IS NULL OR v_team.leader_id <> v_user_id THEN
        RAISE EXCEPTION 'Only the current team leader can transfer ownership';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.team_members tm
        JOIN public.profiles p ON p.id = tm.member_id
        WHERE tm.team_id = p_team_id
          AND tm.member_id = p_new_leader_id
          AND tm.status = 'active'
          AND p.deleted_at IS NULL
          AND p.account_status = 'active'
    ) THEN
        RAISE EXCEPTION 'Target user must be an active member of the team';
    END IF;

    UPDATE public.teams
    SET leader_id = p_new_leader_id,
        deputy_id = CASE WHEN deputy_id = p_new_leader_id THEN NULL ELSE deputy_id END,
        updated_at = NOW()
    WHERE id = p_team_id;

    UPDATE public.profiles
    SET role = 'leader', updated_at = NOW()
    WHERE id = p_new_leader_id;

    DELETE FROM public.team_members
    WHERE team_id = p_team_id AND member_id = p_new_leader_id;

    INSERT INTO public.notifications (user_id, team_id, type, title, body)
    VALUES (
        p_new_leader_id,
        p_team_id,
        'team_ownership',
        'அணித் தலைமை மாற்றம் (Ownership Transferred)',
        v_team.team_name || ' அணியின் தலைமை உங்களுக்கு மாற்றப்பட்டுள்ளது.'
    );
END;
$$;

-- 11. ADD REALTIME NOTIFICATIONS INSIDE INVITE/REQUEST/ACCEPT RPCs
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
    v_sender RECORD;
    v_req_id UUID;
    v_recent_count INTEGER;
BEGIN
    IF NOT public.is_active_account(v_sender_id) THEN
        RAISE EXCEPTION 'உங்கள் கணக்கு செயலில் இல்லை.';
    END IF;

    IF v_clean_handle = '' THEN
        RAISE EXCEPTION 'பயனர் ஹேண்டில் (@handle) உள்ளிடவும்.';
    END IF;

    SELECT * INTO v_team FROM public.teams WHERE id = p_team_id AND deleted_at IS NULL AND is_archived = FALSE;
    IF v_team.id IS NULL THEN
        RAISE EXCEPTION 'அணி கிடைக்கவில்லை (Team not found or archived).';
    END IF;

    IF NOT (v_team.leader_id = v_sender_id OR public.is_deputy_active(p_team_id, v_sender_id)) THEN
        RAISE EXCEPTION 'அணித் தலைவர் அல்லது துணைத் தலைவர் மட்டுமே அழைப்பு அனுப்ப முடியும்.';
    END IF;

    SELECT COUNT(*) INTO v_recent_count
    FROM public.team_invites_requests
    WHERE sender_id = v_sender_id AND created_at >= NOW() - INTERVAL '1 hour';
    IF v_recent_count >= 20 THEN
        RAISE EXCEPTION 'அதிக அழைப்புகள் அனுப்பப்பட்டுவிட்டன. சிறிது நேரம் கழித்து முயற்சிக்கவும்.';
    END IF;

    SELECT * INTO v_target
    FROM public.profiles
    WHERE LOWER(handle) = v_clean_handle
      AND deleted_at IS NULL
      AND account_status = 'active';

    IF v_target.id IS NULL THEN
        RAISE EXCEPTION '@% என்ற பயனர் காணப்படவில்லை (Handle not found).', v_clean_handle;
    END IF;

    IF v_target.id = v_sender_id THEN
        RAISE EXCEPTION 'உங்களையே நீங்கள் அழைக்க முடியாது.';
    END IF;

    IF v_target.party_id <> v_team.party_id THEN
        RAISE EXCEPTION 'வேறு கட்சியைச் சார்ந்த உறுப்பினருக்கு அழைப்பு அனுப்ப இயலாது.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.user_blocks
        WHERE (blocker_id = v_sender_id AND blocked_id = v_target.id)
           OR (blocker_id = v_target.id AND blocked_id = v_sender_id)
    ) THEN
        RAISE EXCEPTION 'இந்தப் பயனருக்கு அழைப்பு அனுப்ப இயலாது.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.team_members
        WHERE team_id = p_team_id AND member_id = v_target.id AND status = 'active'
    ) THEN
        RAISE EXCEPTION '@% ஏற்கனவே உங்கள் அணியில் உள்ளார்.', v_target.handle;
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.team_invites_requests
        WHERE team_id = p_team_id AND status = 'pending'
          AND ((sender_id = v_sender_id AND recipient_id = v_target.id)
            OR (sender_id = v_target.id AND recipient_id = v_team.leader_id))
    ) THEN
        RAISE EXCEPTION '@%-க்கு ஏற்கனவே ஒரு நிலுவையில் உள்ள கோரிக்கை உள்ளது.', v_target.handle;
    END IF;

    INSERT INTO public.team_invites_requests (team_id, sender_id, recipient_id, type, status)
    VALUES (p_team_id, v_sender_id, v_target.id, 'invite', 'pending')
    RETURNING id INTO v_req_id;

    SELECT handle, full_name INTO v_sender FROM public.profiles WHERE id = v_sender_id;

    INSERT INTO public.notifications (user_id, team_id, type, title, body)
    VALUES (
        v_target.id,
        p_team_id,
        'friend_request',
        'புதிய அணி அழைப்பு (Team Invite)',
        COALESCE(v_sender.full_name, '@' || COALESCE(v_sender.handle, '')) || ' உங்களை "' || v_team.team_name || '" அணியில் சேர அழைத்துள்ளார்.'
    );

    RETURN jsonb_build_object(
        'request_id', v_req_id,
        'recipient_id', v_target.id,
        'recipient_handle', v_target.handle,
        'recipient_name', v_target.full_name,
        'team_name', v_team.team_name
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.respond_team_invite_request(
    p_request_id UUID,
    p_action TEXT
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
    v_actor_handle TEXT;
BEGIN
    IF NOT public.is_active_account(v_user_id) THEN
        RAISE EXCEPTION 'Account is not active.';
    END IF;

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

    SELECT * INTO v_team FROM public.teams WHERE id = v_req.team_id AND deleted_at IS NULL AND is_archived = FALSE;
    IF v_team.id IS NULL THEN
        RAISE EXCEPTION 'அணி கிடைக்கவில்லை.';
    END IF;

    IF p_action = 'cancelled' THEN
        IF v_req.sender_id <> v_user_id THEN
            RAISE EXCEPTION 'அனுப்பியவர் மட்டுமே ரத்து செய்ய முடியும்.';
        END IF;
    ELSE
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

    SELECT handle INTO v_actor_handle FROM public.profiles WHERE id = v_user_id;

    IF p_action = 'accepted' THEN
        v_member_id := CASE WHEN v_req.type = 'invite' THEN v_req.recipient_id ELSE v_req.sender_id END;

        IF NOT public.is_active_account(v_member_id) THEN
            RAISE EXCEPTION 'Target account is no longer active.';
        END IF;

        IF (SELECT party_id FROM public.profiles WHERE id = v_member_id) <> v_team.party_id THEN
            RAISE EXCEPTION 'Cross-party membership blocked.';
        END IF;

        INSERT INTO public.team_members (team_id, member_id, status, joined_at, updated_at)
        VALUES (v_req.team_id, v_member_id, 'active', NOW(), NOW())
        ON CONFLICT (team_id, member_id) DO UPDATE SET
            status = 'active',
            updated_at = NOW();

        INSERT INTO public.notifications (user_id, team_id, type, title, body)
        VALUES (
            v_req.sender_id,
            v_req.team_id,
            'friend_accepted',
            'அழைப்பு ஏற்கப்பட்டது (Connection Accepted)',
            '@' || COALESCE(v_actor_handle, 'user') || ' உங்கள் அணி இணைப்பை ஏற்றுக்கொண்டார்.'
        );
    END IF;

    RETURN jsonb_build_object(
        'success', TRUE,
        'status', p_action,
        'team_id', v_req.team_id
    );
END;
$$;

-- 12. ENABLE SUPABASE REALTIME FOR LIVE UPDATES (Phase 2 & 6)
DO $$
DECLARE
    v_tbl TEXT;
BEGIN
    FOREACH v_tbl IN ARRAY ARRAY[
        'team_invites_requests',
        'team_members',
        'tasks',
        'task_assignments',
        'task_submissions',
        'task_attachments',
        'notifications'
    ]
    LOOP
        BEGIN
            EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_tbl);
        EXCEPTION WHEN duplicate_object THEN
            NULL;
        WHEN undefined_object THEN
            NULL;
        END;
    END LOOP;
END $$;

-- 13. FIX RLS RECURSION & SAFE SELF-PROFILE RPC
CREATE OR REPLACE FUNCTION public.get_auth_user_party_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT party_id FROM public.profiles WHERE id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.is_deputy_active(p_team_id UUID, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_active BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id
        AND deputy_id = p_user_id
        AND (deputy_active_from IS NULL OR NOW() >= deputy_active_from)
        AND (deputy_active_until IS NULL OR NOW() <= deputy_active_until)
    ) INTO v_active;
    RETURN v_active;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_profile()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_result JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT to_jsonb(p.*) || jsonb_build_object('party_code', pt.code)
    INTO v_result
    FROM public.profiles p
    LEFT JOIN public.parties pt ON pt.id = p.party_id
    WHERE p.id = v_uid;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_auth_user_party_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_deputy_active(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_profile() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_active_account(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_task(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rename_my_handle(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_task_by_share_token(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_member_tasks_grouped() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_member_task_progress(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_leader_task_progress(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reassign_task_assignment(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transfer_team_leadership(UUID, UUID) TO authenticated;
