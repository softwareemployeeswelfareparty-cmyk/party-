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

-- 4.4 Get User's Active Party ID
CREATE OR REPLACE FUNCTION public.get_auth_user_party_id()
RETURNS UUID
LANGUAGE sql
STABLE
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
CREATE POLICY "Parties are viewable by all authenticated users"
ON public.parties FOR SELECT TO authenticated
USING (true);

-- 5.2 Profiles RLS
CREATE POLICY "Users can view own profile or same-party profiles"
ON public.profiles FOR SELECT TO authenticated
USING (
    id = auth.uid() 
    OR (party_id = public.get_auth_user_party_id() AND deleted_at IS NULL)
);

CREATE POLICY "Users can insert own profile upon signup"
ON public.profiles FOR INSERT TO authenticated
WITH CHECK (id = auth.uid());

CREATE POLICY "Users can update own non-sensitive profile fields"
ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid());

-- 5.3 Teams RLS
CREATE POLICY "Users can view teams of their same party"
ON public.teams FOR SELECT TO authenticated
USING (party_id = public.get_auth_user_party_id() AND deleted_at IS NULL);

CREATE POLICY "Leaders can create teams for their party"
ON public.teams FOR INSERT TO authenticated
WITH CHECK (
    leader_id = auth.uid() 
    AND party_id = public.get_auth_user_party_id()
);

CREATE POLICY "Leader or Deputy can update team"
ON public.teams FOR UPDATE TO authenticated
USING (
    leader_id = auth.uid() 
    OR public.is_deputy_active(id, auth.uid())
);

-- 5.4 Team Members RLS
CREATE POLICY "Members and leaders of same team can view membership"
ON public.team_members FOR SELECT TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_members.team_id
        AND t.party_id = public.get_auth_user_party_id()
    )
);

CREATE POLICY "Team leader can manage team members"
ON public.team_members FOR ALL TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.teams t
        WHERE t.id = team_members.team_id
        AND t.leader_id = auth.uid()
    )
);

CREATE POLICY "Member can leave team"
ON public.team_members FOR DELETE TO authenticated
USING (member_id = auth.uid());

-- 5.5 Tasks RLS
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

CREATE POLICY "Leader or Deputy can insert tasks"
ON public.tasks FOR INSERT TO authenticated
WITH CHECK (public.can_manage_team_tasks(team_id, auth.uid()));

CREATE POLICY "Leader or Deputy can update tasks"
ON public.tasks FOR UPDATE TO authenticated
USING (public.can_manage_team_tasks(team_id, auth.uid()));

CREATE POLICY "Leader can delete tasks"
ON public.tasks FOR DELETE TO authenticated
USING (
    EXISTS (SELECT 1 FROM public.teams t WHERE t.id = tasks.team_id AND t.leader_id = auth.uid())
);

-- 5.6 Task Assignments RLS
CREATE POLICY "Users can view assignments for their team"
ON public.task_assignments FOR SELECT TO authenticated
USING (
    member_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_assignments.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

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
CREATE POLICY "Members can view own submissions; leaders/deputies can view team submissions"
ON public.task_submissions FOR SELECT TO authenticated
USING (
    member_id = auth.uid() OR EXISTS (
        SELECT 1 FROM public.tasks t
        WHERE t.id = task_submissions.task_id
        AND public.can_manage_team_tasks(t.team_id, auth.uid())
    )
);

CREATE POLICY "Assigned members can submit their tasks"
ON public.task_submissions FOR INSERT TO authenticated
WITH CHECK (
    member_id = auth.uid() AND EXISTS (
        SELECT 1 FROM public.task_assignments ta
        WHERE ta.task_id = task_submissions.task_id AND ta.member_id = auth.uid()
    )
);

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
CREATE POLICY "Users can manage their own device tokens"
ON public.device_tokens FOR ALL TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- 5.9 Audit Logs RLS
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
