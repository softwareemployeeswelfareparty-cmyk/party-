-- ==============================================================================
-- POLITICAL PARTY SOCIAL MEDIA TASK MANAGEMENT PLATFORM
-- Multi-party Architecture with Strict Postgres Row-Level Security (RLS)
-- DPDP Act 2023 Compliant, Anti-Abuse, Deputy Access Control & Audit Logging
-- ==============================================================================

-- 1. EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Enable pg_cron if supported by environment
-- CREATE EXTENSION IF NOT EXISTS "pg_cron";

-- ==============================================================================
-- 2. ENUMS & DOMAINS
-- ==============================================================================
DO $$ BEGIN
    CREATE TYPE user_role AS ENUM ('leader', 'member');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE member_status AS ENUM ('active', 'inactive', 'pending_approval', 'removed');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE task_submission_status AS ENUM ('pending', 'approved', 'rejected', 'pending_reapproval');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE social_platform AS ENUM ('instagram', 'facebook', 'youtube', 'x', 'whatsapp');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE rsvp_status AS ENUM ('coming', 'cant_come', 'pending');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE edit_request_status AS ENUM ('pending', 'approved', 'rejected');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- ==============================================================================
-- 3. TABLES
-- ==============================================================================

-- 3.1 PARTIES TABLE
CREATE TABLE IF NOT EXISTS public.parties (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code TEXT UNIQUE NOT NULL, -- e.g. 'TVK', 'DMK', 'AIADMK', 'BJP', 'INC', 'NTK', 'PMK'
    name_en TEXT NOT NULL,
    name_ta TEXT NOT NULL,
    primary_color TEXT NOT NULL,     -- Hex color e.g. '#800020'
    secondary_color TEXT NOT NULL,   -- Hex color e.g. '#FFD700'
    accent_color TEXT NOT NULL,      -- Hex color
    gradient_start TEXT NOT NULL,
    gradient_end TEXT NOT NULL,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Seed Initial Political Parties in Tamil Nadu
INSERT INTO public.parties (code, name_en, name_ta, primary_color, secondary_color, accent_color, gradient_start, gradient_end)
VALUES 
    ('TVK', 'Tamilaga Vettri Kazhagam', 'தமிழக வெற்றிக் கழகம்', '#800020', '#FFD700', '#C41E3A', '#800020', '#D4AF37'),
    ('DMK', 'Dravida Munnetra Kazhagam', 'திராவிட முன்னேற்றக் கழகம்', '#000000', '#E50914', '#B71C1C', '#000000', '#D32F2F'),
    ('AIADMK', 'All India Anna Dravida Munnetra Kazhagam', 'அனைத்திந்திய அண்ணா திராவிட முன்னேற்றக் கழகம்', '#1B5E20', '#D32F2F', '#000000', '#1B5E20', '#000000'),
    ('BJP', 'Bharatiya Janata Party', 'பாரதிய ஜனதா கட்சி', '#FF9933', '#138808', '#000080', '#FF9933', '#138808'),
    ('INC', 'Indian National Congress', 'இந்திய தேசிய காங்கிரஸ்', '#0055A5', '#1976D2', '#388E3C', '#0055A5', '#388E3C'),
    ('NTK', 'Naam Tamilar Katchi', 'நாம் தமிழர் கட்சி', '#B71C1C', '#FBC02D', '#212121', '#B71C1C', '#FBC02D'),
    ('PMK', 'Pattali Makkal Katchi', 'பாட்டாளி மக்கள் கட்சி', '#FFD700', '#1565C0', '#D32F2F', '#FFD700', '#1565C0')
ON CONFLICT (code) DO UPDATE SET
    name_en = EXCLUDED.name_en,
    name_ta = EXCLUDED.name_ta,
    primary_color = EXCLUDED.primary_color,
    secondary_color = EXCLUDED.secondary_color,
    gradient_start = EXCLUDED.gradient_start,
    gradient_end = EXCLUDED.gradient_end;

-- 3.2 PROFILES TABLE
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    party_id UUID NOT NULL REFERENCES public.parties(id) ON DELETE RESTRICT,
    role user_role NOT NULL DEFAULT 'member',
    handle TEXT NOT NULL,
    full_name TEXT NOT NULL,
    photo_url TEXT,
    district TEXT NOT NULL,
    constituency TEXT NOT NULL,
    ward TEXT NOT NULL,
    party_position TEXT NOT NULL,
    -- Private details (Visible only to team leader & self)
    phone TEXT,
    address TEXT,
    social_links JSONB DEFAULT '{}'::jsonb, -- {"instagram":"", "facebook":"", "youtube":"", "x":""}
    consent_leader_view BOOLEAN NOT NULL DEFAULT TRUE,
    -- DPDP & Public Profile Controls
    show_public_profile BOOLEAN NOT NULL, -- Default true for leader, false for member
    is_verified BOOLEAN NOT NULL DEFAULT FALSE, -- Verified by leader/admin vs "Self-declared"
    preferred_language TEXT NOT NULL DEFAULT 'ta', -- 'ta' or 'en'
    reduce_animations BOOLEAN NOT NULL DEFAULT FALSE,
    large_text_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    quiet_hours_start TIME,
    quiet_hours_end TIME,
    notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    status member_status NOT NULL DEFAULT 'active',
    deleted_at TIMESTAMPTZ, -- Soft delete (30-day restore window)
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Case-insensitive unique handle globally across all parties
CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_handle_lower ON public.profiles(LOWER(handle));
CREATE INDEX IF NOT EXISTS idx_profiles_party ON public.profiles(party_id);
CREATE INDEX IF NOT EXISTS idx_profiles_deleted_at ON public.profiles(deleted_at);

-- 3.3 TEAMS TABLE
CREATE TABLE IF NOT EXISTS public.teams (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    party_id UUID NOT NULL REFERENCES public.parties(id) ON DELETE RESTRICT,
    leader_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    team_name TEXT NOT NULL,
    team_code TEXT UNIQUE NOT NULL, -- 6-8 character code, regenerable
    deputy_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    deputy_active_from TIMESTAMPTZ,
    deputy_active_until TIMESTAMPTZ,
    leaderboard_visible_to_members BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_teams_party ON public.teams(party_id);
CREATE INDEX IF NOT EXISTS idx_teams_leader ON public.teams(leader_id);
CREATE INDEX IF NOT EXISTS idx_teams_code ON public.teams(team_code);

-- 3.4 TEAM GROUPS (Sub-groups like 'Video Team', 'Ward 5')
CREATE TABLE IF NOT EXISTS public.team_groups (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3.5 TEAM MEMBERS TABLE
CREATE TABLE IF NOT EXISTS public.team_members (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    group_id UUID REFERENCES public.team_groups(id) ON DELETE SET NULL,
    status member_status NOT NULL DEFAULT 'active',
    joined_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (team_id, member_id)
);

CREATE INDEX IF NOT EXISTS idx_team_members_member ON public.team_members(member_id);
CREATE INDEX IF NOT EXISTS idx_team_members_team ON public.team_members(team_id);

-- 3.6 TEAM INVITES & JOIN REQUESTS
CREATE TABLE IF NOT EXISTS public.team_invites_requests (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    recipient_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('invite', 'request')), -- 'invite' (leader->member) or 'request' (member->leader)
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected', 'cancelled')),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3.7 TASKS TABLE
CREATE TABLE IF NOT EXISTS public.tasks (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    creator_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    task_number SERIAL,
    title TEXT NOT NULL,
    event_name TEXT,
    deadline TIMESTAMPTZ NOT NULL,
    platforms TEXT[] NOT NULL DEFAULT '{}', -- ARRAY['instagram', 'facebook', 'youtube', 'x', 'whatsapp']
    notes TEXT,
    is_template BOOLEAN NOT NULL DEFAULT FALSE,
    template_name TEXT,
    reminders_config JSONB DEFAULT '[24, 2]'::jsonb, -- hours before deadline e.g. [24, 2]
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_tasks_team ON public.tasks(team_id);
CREATE INDEX IF NOT EXISTS idx_tasks_deadline ON public.tasks(deadline);

-- 3.8 TASK ASSIGNMENTS TABLE
CREATE TABLE IF NOT EXISTS public.task_assignments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id UUID NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (task_id, member_id)
);

CREATE INDEX IF NOT EXISTS idx_task_assignments_member ON public.task_assignments(member_id);
CREATE INDEX IF NOT EXISTS idx_task_assignments_task ON public.task_assignments(task_id);

-- 3.9 TASK SUBMISSIONS TABLE
CREATE TABLE IF NOT EXISTS public.task_submissions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id UUID NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    platform TEXT NOT NULL, -- 'instagram', 'facebook', 'youtube', 'x', 'whatsapp'
    post_link TEXT,         -- Validated URL for social platforms
    is_whatsapp_shared BOOLEAN DEFAULT FALSE,
    status task_submission_status NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    reviewed_by UUID REFERENCES public.profiles(id),
    reviewed_at TIMESTAMPTZ,
    points_awarded INTEGER DEFAULT 0,
    is_on_time BOOLEAN DEFAULT TRUE,
    submitted_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (task_id, member_id, platform)
);

CREATE INDEX IF NOT EXISTS idx_task_submissions_member ON public.task_submissions(member_id);
CREATE INDEX IF NOT EXISTS idx_task_submissions_task ON public.task_submissions(task_id);

-- 3.10 SENSITIVE PROFILE EDIT REQUESTS
CREATE TABLE IF NOT EXISTS public.profile_edit_requests (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    reviewer_id UUID REFERENCES public.profiles(id),
    requested_changes JSONB NOT NULL, -- {"ward": "New Ward", "constituency": "...", "district": "...", "party_position": "...", "handle": "..."}
    status edit_request_status NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    reviewed_at TIMESTAMPTZ
);

-- 3.11 ANNOUNCEMENTS TABLE
CREATE TABLE IF NOT EXISTS public.announcements (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    target_group_id UUID REFERENCES public.team_groups(id) ON DELETE SET NULL,
    target_member_ids UUID[], -- NULL means all team members
    created_at TIMESTAMPTZ DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.announcement_reads (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    announcement_id UUID NOT NULL REFERENCES public.announcements(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    read_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(announcement_id, user_id)
);

-- 3.12 EVENTS TABLE
CREATE TABLE IF NOT EXISTS public.events (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
    creator_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    title TEXT NOT NULL,
    description TEXT,
    event_date TIMESTAMPTZ NOT NULL,
    location TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.event_rsvps (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    event_id UUID NOT NULL REFERENCES public.events(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    rsvp_status rsvp_status NOT NULL DEFAULT 'pending',
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(event_id, user_id)
);

-- 3.13 DEVICE TOKENS TABLE (FCM)
CREATE TABLE IF NOT EXISTS public.device_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    token TEXT NOT NULL UNIQUE,
    platform TEXT NOT NULL DEFAULT 'android',
    last_seen TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_user ON public.device_tokens(user_id);

-- 3.14 AUDIT LOGS TABLE
CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    party_id UUID NOT NULL REFERENCES public.parties(id),
    team_id UUID REFERENCES public.teams(id),
    actor_id UUID NOT NULL REFERENCES public.profiles(id),
    action TEXT NOT NULL, -- 'deputy_task_create', 'deputy_approve', 'member_remove', 'team_code_regenerate', etc.
    target_type TEXT NOT NULL,
    target_id UUID,
    details JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3.15 DPDP PRIVACY PROFILE VIEW LOGS
CREATE TABLE IF NOT EXISTS public.profile_view_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    viewer_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    viewed_profile_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    party_id UUID NOT NULL REFERENCES public.parties(id),
    viewed_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3.16 USER BLOCKS & REPORTS (Anti-abuse)
CREATE TABLE IF NOT EXISTS public.user_blocks (
    blocker_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (blocker_id, blocked_id)
);

CREATE TABLE IF NOT EXISTS public.user_reports (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    reporter_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    reported_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    reason TEXT NOT NULL,
    details TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3.17 POINTS & BADGES
CREATE TABLE IF NOT EXISTS public.badges (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code TEXT UNIQUE NOT NULL, -- 'FIRST_POST', '10_APPROVED', '50_APPROVED', '100_APPROVED', '7_DAY_STREAK', 'TOP_PERFORMER'
    name_en TEXT NOT NULL,
    name_ta TEXT NOT NULL,
    description_en TEXT NOT NULL,
    description_ta TEXT NOT NULL,
    icon_name TEXT NOT NULL
);

INSERT INTO public.badges (code, name_en, name_ta, description_en, description_ta, icon_name)
VALUES
    ('FIRST_POST', 'First Milestone', 'முதல் பதிவு', 'Successfully submitted your first approved post', 'முதல் அங்கீகரிக்கப்பட்ட பதிவை முடித்தமைக்கு', 'rocket_launch'),
    ('10_APPROVED', 'Active Contributor', 'செயல் வீரர் (10)', 'Completed 10 approved posts', '10 பதிவுகளை வெற்றிகரமாக முடித்தமைக்கு', 'verified'),
    ('50_APPROVED', 'Party Champion', 'களப் போராளி (50)', 'Completed 50 approved posts', '50 சமூக ஊடகப் பணிகளை முடித்தமைக்கு', 'military_tech'),
    ('100_APPROVED', 'Centurion Veteran', 'நூற்றாண்டு நாயகன் (100)', 'Completed 100 approved posts', '100 பணிகளை வெற்றிகரமாக முடித்த சாதனையாளர்', 'workspace_premium'),
    ('7_DAY_STREAK', '7-Day Streak', 'தொடர் 7 நாள் சாதனை', 'Active every day for 7 consecutive days', 'தொடர்ந்து 7 நாட்கள் களப்பணி ஆற்றியமைக்கு', 'local_fire_department'),
    ('TOP_PERFORMER', 'Top Performer', 'மாதத்தின் சிறந்த சாதனையாளர்', 'Highest completed tasks in the team this month', 'இந்த மாதத்தில் அணியின் முதன்மை சாதனையாளர்', 'emoji_events')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.user_badges (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    badge_id UUID NOT NULL REFERENCES public.badges(id) ON DELETE CASCADE,
    earned_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, badge_id)
);

CREATE TABLE IF NOT EXISTS public.points_ledger (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    points INTEGER NOT NULL,
    reason TEXT NOT NULL,
    task_id UUID REFERENCES public.tasks(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ==============================================================================
-- 4. HELPER FUNCTIONS & RPCs
-- ==============================================================================

-- 4.1 Check Handle Availability globally (case-insensitive)
CREATE OR REPLACE FUNCTION public.check_handle_available(p_handle TEXT, p_exclude_user_id UUID DEFAULT NULL)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_exists BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.profiles 
        WHERE LOWER(handle) = LOWER(TRIM(p_handle))
        AND (p_exclude_user_id IS NULL OR id <> p_exclude_user_id)
    ) INTO v_exists;
    RETURN NOT v_exists;
END;
$$;

-- 4.2 Deputy Active Check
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

-- 4.3 Check if user can manage task (Leader or Active Deputy)
CREATE OR REPLACE FUNCTION public.can_manage_team_tasks(p_team_id UUID, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_can BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id
        AND (leader_id = p_user_id OR (deputy_id = p_user_id AND (deputy_active_from IS NULL OR NOW() >= deputy_active_from) AND (deputy_active_until IS NULL OR NOW() <= deputy_active_until)))
    ) INTO v_can;
    RETURN v_can;
END;
$$;

-- 4.4 Get User's Active Party ID (SECURITY DEFINER prevents infinite RLS recursion on profiles!)
CREATE OR REPLACE FUNCTION public.get_auth_user_party_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT party_id FROM public.profiles WHERE id = auth.uid();
$$;

-- 4.5 PUBLIC PROFILE RPC (STRICT SAME-PARTY ISOLATION & DPDP COMPLIANCE)
CREATE OR REPLACE FUNCTION public.get_public_profile(p_handle TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_viewer_id UUID := auth.uid();
    v_viewer_party_id UUID;
    v_target RECORD;
    v_is_own_leader BOOLEAN := FALSE;
    v_team_size_count INTEGER := 0;
    v_total_assigned INTEGER := 0;
    v_total_completed INTEGER := 0;
    v_completion_pct NUMERIC := 0;
    v_weekly_completed INTEGER := 0;
    v_monthly_completed INTEGER := 0;
    v_total_points INTEGER := 0;
    v_badges JSONB;
BEGIN
    -- Get viewer party
    SELECT party_id INTO v_viewer_party_id FROM public.profiles WHERE id = v_viewer_id;
    IF v_viewer_party_id IS NULL THEN
        RETURN jsonb_build_object('error', 'not_found');
    END IF;

    -- Look up target profile
    SELECT p.*, pt.name_en AS party_name_en, pt.name_ta AS party_name_ta, pt.code AS party_code
    INTO v_target
    FROM public.profiles p
    JOIN public.parties pt ON pt.id = p.party_id
    WHERE LOWER(p.handle) = LOWER(TRIM(p_handle))
    AND p.deleted_at IS NULL;

    IF v_target.id IS NULL THEN
        RETURN jsonb_build_object('error', 'not_found');
    END IF;

    -- STRICT RULE: Cross-party access blocked. Return not_found.
    IF v_target.party_id <> v_viewer_party_id THEN
        RETURN jsonb_build_object('error', 'not_found');
    END IF;

    -- STRICT RULE: Target must have show_public_profile enabled, UNLESS viewer is viewing their own profile
    IF NOT v_target.show_public_profile AND v_viewer_id <> v_target.id THEN
        RETURN jsonb_build_object('error', 'not_found');
    END IF;

    -- Check if viewer is the target's team leader
    SELECT EXISTS (
        SELECT 1 FROM public.team_members tm
        JOIN public.teams t ON t.id = tm.team_id
        WHERE tm.member_id = v_target.id AND t.leader_id = v_viewer_id
    ) INTO v_is_own_leader;

    -- Log profile view for privacy audit (if viewer is not self)
    IF v_viewer_id <> v_target.id THEN
        INSERT INTO public.profile_view_logs (viewer_id, viewed_profile_id, party_id)
        VALUES (v_viewer_id, v_target.id, v_viewer_party_id);
    END IF;

    -- If target is Leader, calculate team size as COUNT ONLY (never member list)
    IF v_target.role = 'leader' THEN
        SELECT COUNT(*) INTO v_team_size_count
        FROM public.team_members tm
        JOIN public.teams t ON t.id = tm.team_id
        WHERE t.leader_id = v_target.id AND tm.status = 'active';
    END IF;

    -- Calculate Achievements Server-Side
    SELECT COUNT(*) INTO v_total_assigned 
    FROM public.task_assignments ta
    JOIN public.tasks t ON t.id = ta.task_id
    WHERE ta.member_id = v_target.id AND t.deleted_at IS NULL;

    SELECT COUNT(DISTINCT ts.task_id) INTO v_total_completed
    FROM public.task_submissions ts
    JOIN public.tasks t ON t.id = ts.task_id
    WHERE ts.member_id = v_target.id AND ts.status = 'approved' AND t.deleted_at IS NULL;

    IF v_total_assigned > 0 THEN
        v_completion_pct := ROUND((v_total_completed::NUMERIC / v_total_assigned::NUMERIC) * 100, 1);
    ELSE
        v_completion_pct := 0;
    END IF;

    SELECT COUNT(DISTINCT ts.task_id) INTO v_weekly_completed
    FROM public.task_submissions ts
    WHERE ts.member_id = v_target.id AND ts.status = 'approved'
    AND ts.submitted_at >= NOW() - INTERVAL '7 days';

    SELECT COUNT(DISTINCT ts.task_id) INTO v_monthly_completed
    FROM public.task_submissions ts
    WHERE ts.member_id = v_target.id AND ts.status = 'approved'
    AND ts.submitted_at >= NOW() - INTERVAL '30 days';

    SELECT COALESCE(SUM(points), 0) INTO v_total_points
    FROM public.points_ledger
    WHERE user_id = v_target.id;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'code', b.code,
        'name_en', b.name_en,
        'name_ta', b.name_ta,
        'icon', b.icon_name,
        'earned_at', ub.earned_at
    )), '[]'::jsonb) INTO v_badges
    FROM public.user_badges ub
    JOIN public.badges b ON b.id = ub.badge_id
    WHERE ub.user_id = v_target.id;

    -- Construct Sanitized Object
    -- Private fields (phone, address, social_links) ONLY returned if viewer is own leader or self
    RETURN jsonb_build_object(
        'id', v_target.id,
        'handle', v_target.handle,
        'full_name', v_target.full_name,
        'photo_url', v_target.photo_url,
        'role', v_target.role,
        'party_id', v_target.party_id,
        'party_name_en', v_target.party_name_en,
        'party_name_ta', v_target.party_name_ta,
        'party_code', v_target.party_code,
        'party_position', v_target.party_position,
        'district', v_target.district,
        'constituency', v_target.constituency,
        'ward', v_target.ward,
        'is_verified', v_target.is_verified, -- Shows "Verified" vs "Self-declared"
        'member_since', v_target.created_at,
        'team_size', CASE WHEN v_target.role = 'leader' THEN v_team_size_count ELSE NULL END,
        'achievements', jsonb_build_object(
            'tasks_assigned', v_total_assigned,
            'tasks_completed', v_total_completed,
            'completion_pct', v_completion_pct,
            'weekly_completed', v_weekly_completed,
            'monthly_completed', v_monthly_completed,
            'points', v_total_points,
            'badges', v_badges
        ),
        -- Sensitive fields strictly conditioned
        'phone', CASE WHEN (v_is_own_leader OR v_viewer_id = v_target.id) THEN v_target.phone ELSE NULL END,
        'address', CASE WHEN (v_is_own_leader OR v_viewer_id = v_target.id) THEN v_target.address ELSE NULL END,
        'social_links', CASE WHEN (v_is_own_leader OR v_viewer_id = v_target.id) THEN v_target.social_links ELSE '{}'::jsonb END
    );
END;
$$;

-- 4.6 Regenerate Team Code Function (Old stops working immediately)
CREATE OR REPLACE FUNCTION public.regenerate_team_code(p_team_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_new_code TEXT;
    v_is_leader BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.teams
        WHERE id = p_team_id AND leader_id = auth.uid()
    ) INTO v_is_leader;

    IF NOT v_is_leader THEN
        RAISE EXCEPTION 'Only team leader can regenerate team code';
    END IF;

    -- Generate fresh 6-character alphanumeric code
    v_new_code := UPPER(SUBSTRING(MD5(RANDOM()::TEXT || CLOCK_TIMESTAMP()::TEXT) FROM 1 FOR 6));

    UPDATE public.teams
    SET team_code = v_new_code, updated_at = NOW()
    WHERE id = p_team_id;

    -- Audit log
    INSERT INTO public.audit_logs (party_id, team_id, actor_id, action, target_type, target_id, details)
    VALUES (
        (SELECT party_id FROM public.teams WHERE id = p_team_id),
        p_team_id,
        auth.uid(),
        'team_code_regenerate',
        'team',
        p_team_id,
        jsonb_build_object('new_code', v_new_code)
    );

    RETURN v_new_code;
END;
$$;

-- 4.7 Soft Delete and 30-Day Restore
CREATE OR REPLACE FUNCTION public.soft_delete_account()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    UPDATE public.profiles
    SET deleted_at = NOW(), status = 'removed'
    WHERE id = auth.uid();
END;
$$;

CREATE OR REPLACE FUNCTION public.restore_deleted_account()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    UPDATE public.profiles
    SET deleted_at = NULL, status = 'active'
    WHERE id = auth.uid()
    AND deleted_at >= NOW() - INTERVAL '30 days';
END;
$$;

-- ==============================================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ==============================================================================

ALTER TABLE public.parties ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_invites_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profile_edit_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcement_reads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.event_rsvps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_badges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.points_ledger ENABLE ROW LEVEL SECURITY;

-- 5.1 Parties RLS
DROP POLICY IF EXISTS "Parties are viewable by all authenticated users" ON public.parties;
CREATE POLICY "Parties are viewable by all authenticated users"
ON public.parties FOR SELECT TO authenticated
USING (true);

-- 5.2 Profiles RLS
DROP POLICY IF EXISTS "Users can view own profile or same-party profiles" ON public.profiles;
CREATE POLICY "Users can view own profile or same-party profiles"
ON public.profiles FOR SELECT TO authenticated
USING (
    id = auth.uid() 
    OR (party_id = public.get_auth_user_party_id() AND deleted_at IS NULL)
);

DROP POLICY IF EXISTS "Users can insert own profile upon signup" ON public.profiles;
CREATE POLICY "Users can insert own profile upon signup"
ON public.profiles FOR INSERT TO authenticated
WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "Users can update own non-sensitive profile fields" ON public.profiles;
CREATE POLICY "Users can update own non-sensitive profile fields"
ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid());

-- 5.3 Teams RLS
DROP POLICY IF EXISTS "Users can view teams of their same party" ON public.teams;
CREATE POLICY "Users can view teams of their same party"
ON public.teams FOR SELECT TO authenticated
USING (party_id = public.get_auth_user_party_id() AND deleted_at IS NULL);

DROP POLICY IF EXISTS "Leaders can create teams for their party" ON public.teams;
CREATE POLICY "Leaders can create teams for their party"
ON public.teams FOR INSERT TO authenticated
WITH CHECK (
    leader_id = auth.uid() 
    AND party_id = public.get_auth_user_party_id()
);

DROP POLICY IF EXISTS "Leader or Deputy can update team" ON public.teams;
CREATE POLICY "Leader or Deputy can update team"
ON public.teams FOR UPDATE TO authenticated
USING (
    leader_id = auth.uid() 
    OR public.is_deputy_active(id, auth.uid())
);

-- 5.4 Team Members RLS
DROP POLICY IF EXISTS "Members and leaders of same team can view membership" ON public.team_members;
CREATE POLICY "Members and leaders of same team can view membership"
ON public.team_members FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_members.team_id
        AND t.party_id = public.get_auth_user_party_id()
    )
);

DROP POLICY IF EXISTS "Team leader can manage team members" ON public.team_members;
CREATE POLICY "Team leader can manage team members"
ON public.team_members FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_members.team_id
        AND t.leader_id = auth.uid()
    )
);

DROP POLICY IF EXISTS "Member can leave team" ON public.team_members;
CREATE POLICY "Member can leave team"
ON public.team_members FOR DELETE TO authenticated
USING (member_id = auth.uid());

-- 5.5 Tasks RLS
DROP POLICY IF EXISTS "Users can view tasks assigned to them or tasks in their team if leader/deputy" ON public.tasks;
CREATE POLICY "Users can view tasks assigned to them or tasks in their team if leader/deputy"
ON public.tasks FOR SELECT TO authenticated
USING (
    deleted_at IS NULL AND (
        public.can_manage_team_tasks(team_id, auth.uid())
        OR EXISTS (
            SELECT 1 FROM public.task_assignments ta
            WHERE ta.task_id = tasks.id AND ta.member_id = auth.uid()
        )
    )
);

DROP POLICY IF EXISTS "Leader or Deputy can insert tasks" ON public.tasks;
CREATE POLICY "Leader or Deputy can insert tasks"
ON public.tasks FOR INSERT TO authenticated
WITH CHECK (public.can_manage_team_tasks(team_id, auth.uid()));

DROP POLICY IF EXISTS "Leader or Deputy can update tasks" ON public.tasks;
CREATE POLICY "Leader or Deputy can update tasks"
ON public.tasks FOR UPDATE TO authenticated
USING (public.can_manage_team_tasks(team_id, auth.uid()));

DROP POLICY IF EXISTS "Leader can delete tasks" ON public.tasks;
CREATE POLICY "Leader can delete tasks"
ON public.tasks FOR DELETE TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.teams t WHERE t.id = tasks.team_id AND t.leader_id = auth.uid())
);

-- 5.6 Task Assignments RLS
DROP POLICY IF EXISTS "Users can view assignments for their team" ON public.task_assignments;
CREATE POLICY "Users can view assignments for their team"
ON public.task_assignments FOR SELECT TO authenticated
USING (
    member_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_assignments.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

DROP POLICY IF EXISTS "Leader or Deputy can assign tasks" ON public.task_assignments;
CREATE POLICY "Leader or Deputy can assign tasks"
ON public.task_assignments FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_assignments.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

-- 5.7 Task Submissions RLS
DROP POLICY IF EXISTS "Members can view own submissions; leaders/deputies can view team submissions" ON public.task_submissions;
CREATE POLICY "Members can view own submissions; leaders/deputies can view team submissions"
ON public.task_submissions FOR SELECT TO authenticated
USING (
    member_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_submissions.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

DROP POLICY IF EXISTS "Assigned members can submit their tasks" ON public.task_submissions;
CREATE POLICY "Assigned members can submit their tasks"
ON public.task_submissions FOR INSERT TO authenticated
WITH CHECK (
    member_id = auth.uid() AND EXISTS (
        SELECT 1 FROM public.task_assignments ta
        WHERE ta.task_id = task_submissions.task_id AND ta.member_id = auth.uid()
    )
);

DROP POLICY IF EXISTS "Members can edit pending submissions; leaders/deputies can approve/reject" ON public.task_submissions;
CREATE POLICY "Members can edit pending submissions; leaders/deputies can approve/reject"
ON public.task_submissions FOR UPDATE TO authenticated
USING (
    (member_id = auth.uid() AND status IN ('pending', 'rejected', 'pending_reapproval'))
    OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_submissions.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

-- 5.8 Device Tokens RLS
DROP POLICY IF EXISTS "Users can manage their own device tokens" ON public.device_tokens;
CREATE POLICY "Users can manage their own device tokens"
ON public.device_tokens FOR ALL TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- 5.9 Audit Logs RLS
DROP POLICY IF EXISTS "Leaders can view audit logs for their team" ON public.audit_logs;
CREATE POLICY "Leaders can view audit logs for their team"
ON public.audit_logs FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = audit_logs.team_id AND t.leader_id = auth.uid()
    )
);

-- ==============================================================================
-- 6. TRIGGERS & BUSINESS LOGIC
-- ==============================================================================

-- 6.1 Enforce One Email = One Party Server-Side Permanently
CREATE OR REPLACE FUNCTION public.check_user_party_permanence()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.party_id IS NOT NULL AND OLD.party_id <> NEW.party_id THEN
        RAISE EXCEPTION 'Party switching is strictly prohibited. One account belongs permanently to one party.';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_user_party_permanence ON public.profiles;
CREATE TRIGGER trg_user_party_permanence
BEFORE UPDATE OF party_id ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION public.check_user_party_permanence();

-- 6.2 Points Calculation and Badge Trigger upon Task Approval
CREATE OR REPLACE FUNCTION public.handle_task_approval()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_deadline TIMESTAMPTZ;
    v_is_on_time BOOLEAN;
    v_points INTEGER := 10; -- Standard approval points
    v_approved_count INTEGER;
BEGIN
    IF NEW.status = 'approved' AND (OLD.status IS NULL OR OLD.status <> 'approved') THEN
        -- Check if submitted on time
        SELECT deadline INTO v_deadline FROM public.tasks WHERE id = NEW.task_id;
        v_is_on_time := (NEW.submitted_at <= v_deadline);
        NEW.is_on_time := v_is_on_time;

        IF v_is_on_time THEN
            v_points := v_points + 5; -- +5 Bonus for on-time submission
        END IF;

        NEW.points_awarded := v_points;

        -- Record points in ledger
        INSERT INTO public.points_ledger (user_id, points, reason, task_id)
        VALUES (NEW.member_id, v_points, CASE WHEN v_is_on_time THEN 'Approved task on time' ELSE 'Approved task' END, NEW.task_id);

        -- Check for badges
        SELECT COUNT(DISTINCT task_id) INTO v_approved_count
        FROM public.task_submissions
        WHERE member_id = NEW.member_id AND status = 'approved';

        -- First post badge
        IF v_approved_count = 1 THEN
            INSERT INTO public.user_badges (user_id, badge_id)
            SELECT NEW.member_id, id FROM public.badges WHERE code = 'FIRST_POST'
            ON CONFLICT DO NOTHING;
        END IF;

        -- 10 Approved badge
        IF v_approved_count >= 10 THEN
            INSERT INTO public.user_badges (user_id, badge_id)
            SELECT NEW.member_id, id FROM public.badges WHERE code = '10_APPROVED'
            ON CONFLICT DO NOTHING;
        END IF;

        -- 50 Approved badge
        IF v_approved_count >= 50 THEN
            INSERT INTO public.user_badges (user_id, badge_id)
            SELECT NEW.member_id, id FROM public.badges WHERE code = '50_APPROVED'
            ON CONFLICT DO NOTHING;
        END IF;

        -- 100 Approved badge
        IF v_approved_count >= 100 THEN
            INSERT INTO public.user_badges (user_id, badge_id)
            SELECT NEW.member_id, id FROM public.badges WHERE code = '100_APPROVED'
            ON CONFLICT DO NOTHING;
        END IF;

        -- Update task assignment completion
        UPDATE public.task_assignments
        SET is_completed = TRUE
        WHERE task_id = NEW.task_id AND member_id = NEW.member_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_task_approval ON public.task_submissions;
CREATE TRIGGER trg_task_approval
BEFORE UPDATE OF status ON public.task_submissions
FOR EACH ROW
EXECUTE FUNCTION public.handle_task_approval();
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

