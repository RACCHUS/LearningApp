-- Manager mode, Phase 2 server side (LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md,
-- MM-1). People who know each other share their learning progress in groups:
-- a family, two friends, a tutor and a student. Organisations are designed in
-- (a group may belong to one) but nothing writes them yet (Phase 3).
--
-- Rules, all checked on the server on every call:
--   * Behind the switch people.manager_mode (default OFF). Signed-in accounts
--     only; guests and signed-out callers are refused.
--   * Tables live in private; the browser has no table access. Every read and
--     write goes through a function below.
--   * Age is stated (birth year and month), not verified. Under 13: refused,
--     nothing stored. Fixed once the person is in a group.
--   * Someone sees another person's progress only when both are in the group,
--     the viewer supports others there (manages), the person learns there and
--     chose to share, and, for anyone under 18, the viewer is their parent or
--     guardian or was approved by one for that group.
--   * A teenager joins a group only through their parent's invitation or when
--     a parent of theirs is already in it, and is removed when no parent of
--     theirs is left in it.
--   * Leaving, removal and account deletion delete every share, approval,
--     assignment and note between that person and the group. The manager keeps
--     nothing.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.manager_mode', 'Manager mode (People in Progress)', 'Learning', 'release', false, 'experimental', false,
  'Groups of people who know each other share learning progress, suggest lessons and leave notes; every read and write is checked on the server'),
 ('people.assignments_in_learn', 'Suggestions from people in Learn', 'Learning', 'release', false, 'experimental', false,
  'Shows a suggestion from someone the learner shares with beside Learn''s next action; a parent''s suggestion leads for under-18s; reads come from people.manager_mode')
ON CONFLICT (feature_key) DO NOTHING;

-- Tables ----------------------------------------------------------------------

CREATE TABLE private.manager_organisations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 80),
  kind text NOT NULL CHECK (kind IN ('school', 'workplace', 'volunteer', 'other')),
  created_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz
);

CREATE TABLE private.manager_groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 60),
  -- together: everyone learns and supports; helping: the creator supports the
  -- people they invite; helped: the people invited support the creator.
  style text NOT NULL CHECK (style IN ('together', 'helping', 'helped')),
  organisation_id uuid REFERENCES private.manager_organisations(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE private.manager_group_members (
  group_id uuid NOT NULL REFERENCES private.manager_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) BETWEEN 1 AND 40),
  is_owner boolean NOT NULL DEFAULT false,
  manages boolean NOT NULL,
  learns boolean NOT NULL,
  joined_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (group_id, user_id),
  CONSTRAINT manager_member_has_a_role CHECK (manages OR learns)
);
CREATE INDEX manager_group_members_user_idx ON private.manager_group_members (user_id);

CREATE TABLE private.manager_shares (
  group_id uuid NOT NULL,
  learner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  scope text NOT NULL CHECK (scope IN ('all', 'courses')),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, learner_id),
  FOREIGN KEY (group_id, learner_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);

CREATE TABLE private.manager_share_courses (
  group_id uuid NOT NULL,
  learner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  root_type text NOT NULL CHECK (root_type IN ('target', 'course', 'lesson')),
  root_id uuid NOT NULL,
  PRIMARY KEY (group_id, learner_id, root_type, root_id),
  FOREIGN KEY (group_id, learner_id)
    REFERENCES private.manager_shares (group_id, learner_id) ON DELETE CASCADE
);

CREATE TABLE private.manager_age_statements (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  birth_year smallint NOT NULL CHECK (birth_year BETWEEN 1900 AND 2100),
  birth_month smallint NOT NULL CHECK (birth_month BETWEEN 1 AND 12),
  stated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE private.manager_guardians (
  guardian_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  minor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  confirmed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (guardian_id, minor_id),
  CONSTRAINT manager_guardian_not_self CHECK (guardian_id <> minor_id)
);
CREATE INDEX manager_guardians_minor_idx ON private.manager_guardians (minor_id);

CREATE TABLE private.manager_minor_approvals (
  group_id uuid NOT NULL,
  minor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  viewer_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  approved_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, minor_id, viewer_id),
  FOREIGN KEY (group_id, minor_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE,
  FOREIGN KEY (group_id, viewer_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);

CREATE TABLE private.manager_invites (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  code_hash text NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
  offers_manages boolean NOT NULL,
  offers_learns boolean NOT NULL,
  from_guardian boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  used_by uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  used_at timestamptz,
  revoked_at timestamptz,
  CONSTRAINT manager_invite_offers_a_role CHECK (offers_manages OR offers_learns),
  CONSTRAINT manager_invite_guardian_needs_learner CHECK (NOT from_guardian OR offers_learns),
  FOREIGN KEY (group_id, created_by)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);

CREATE TABLE private.manager_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL,
  learner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  assigned_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_kind text NOT NULL CHECK (item_kind IN ('target', 'course', 'lesson')),
  item_id uuid NOT NULL,
  note text CHECK (note IS NULL OR char_length(note) BETWEEN 1 AND 280),
  due_on date,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  done_at timestamptz,
  CONSTRAINT manager_assignment_not_self CHECK (learner_id <> assigned_by),
  FOREIGN KEY (group_id, learner_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE,
  FOREIGN KEY (group_id, assigned_by)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);
CREATE INDEX manager_assignments_learner_idx ON private.manager_assignments (learner_id, created_at);

CREATE TABLE private.manager_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL,
  learner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  assignment_id uuid REFERENCES private.manager_assignments(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 500),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  seen_at timestamptz,
  CONSTRAINT manager_note_not_self CHECK (learner_id <> author_id),
  FOREIGN KEY (group_id, learner_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE,
  FOREIGN KEY (group_id, author_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);
CREATE INDEX manager_notes_learner_idx ON private.manager_notes (learner_id, created_at DESC);

-- Who did what, by account id only. Deleted with the account or the group.
CREATE TABLE private.manager_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  group_id uuid REFERENCES private.manager_groups(id) ON DELETE CASCADE,
  actor_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  subject_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  event text NOT NULL CHECK (event IN (
    'group_created', 'joined', 'left', 'removed', 'share_started', 'share_changed',
    'share_stopped', 'guardian_confirmed', 'minor_approved', 'minor_approval_withdrawn')),
  at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['manager_organisations', 'manager_groups', 'manager_group_members',
    'manager_shares', 'manager_share_courses', 'manager_age_statements', 'manager_guardians',
    'manager_minor_approvals', 'manager_invites', 'manager_assignments', 'manager_notes',
    'manager_events'] LOOP
    EXECUTE format('ALTER TABLE private.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE private.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END $$;

-- Helpers (not callable by clients) -------------------------------------------

-- The signed-in, non-guest caller, while the switch is on.
CREATE FUNCTION private.manager_require_caller()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF NOT private.site_feature_enabled('people.manager_mode') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users AS u
                                    WHERE u.id = v_user AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'account_required' USING ERRCODE = '42501';
  END IF;
  RETURN v_user;
END;
$$;

-- 'adult', 'teen', 'too_young' or 'unknown', from a stated year and month.
CREATE FUNCTION private.manager_age_band_of(p_year integer, p_month integer)
RETURNS text
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_year IS NULL OR p_month IS NULL THEN 'unknown'
    WHEN m >= 216 THEN 'adult'
    WHEN m >= 156 THEN 'teen'
    ELSE 'too_young'
  END
  FROM (SELECT (pg_catalog.date_part('year', now() AT TIME ZONE 'UTC')::integer * 12
               + pg_catalog.date_part('month', now() AT TIME ZONE 'UTC')::integer)
             - (p_year * 12 + p_month) AS m) AS x
$$;

CREATE FUNCTION private.manager_age_band(p_user uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce((SELECT private.manager_age_band_of(s.birth_year, s.birth_month)
                     FROM private.manager_age_statements AS s WHERE s.user_id = p_user),
                  'unknown')
$$;

-- A parent or guardian link that still applies: both said so, the guardian is
-- an adult and the other person is still under 18.
CREATE FUNCTION private.manager_is_guardian(p_guardian uuid, p_minor uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_guardians AS g
                  WHERE g.guardian_id = p_guardian AND g.minor_id = p_minor)
     AND private.manager_age_band(p_guardian) = 'adult'
     AND private.manager_age_band(p_minor) = 'teen'
$$;

-- Whether p_viewer may know about p_person in p_group at all: anyone may know
-- about an adult member; a teenager is known only to themselves, their
-- guardians and the members a guardian approved for them in that group.
CREATE FUNCTION private.manager_person_reachable(p_viewer uuid, p_person uuid, p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_viewer = p_person
      OR private.manager_age_band(p_person) <> 'teen'
      OR private.manager_is_guardian(p_viewer, p_person)
      OR EXISTS (SELECT 1 FROM private.manager_minor_approvals AS a
                  WHERE a.group_id = p_group AND a.minor_id = p_person
                    AND a.viewer_id = p_viewer
                    AND private.manager_is_guardian(a.approved_by, p_person))
$$;

-- The central check: may p_viewer see (and support) p_learner's progress in p_group?
CREATE FUNCTION private.manager_can_see(p_viewer uuid, p_learner uuid, p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_viewer IS NOT NULL AND p_learner IS NOT NULL AND p_group IS NOT NULL
     AND p_viewer <> p_learner
     AND EXISTS (SELECT 1 FROM private.manager_group_members AS v
                  WHERE v.group_id = p_group AND v.user_id = p_viewer AND v.manages)
     AND EXISTS (SELECT 1 FROM private.manager_group_members AS l
                  WHERE l.group_id = p_group AND l.user_id = p_learner AND l.learns)
     AND EXISTS (SELECT 1 FROM private.manager_shares AS s
                  WHERE s.group_id = p_group AND s.learner_id = p_learner)
     AND private.manager_person_reachable(p_viewer, p_learner, p_group)
$$;

-- True when a teenager has a parent or guardian among the group's members.
CREATE FUNCTION private.manager_guardian_in_group(p_minor uuid, p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id <> p_minor
                    AND private.manager_is_guardian(m.user_id, p_minor))
$$;

-- Concepts a 'courses' share covers.
CREATE FUNCTION private.manager_scope_concepts(p_group uuid, p_learner uuid)
RETURNS TABLE (concept_id uuid)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT lc.concept_id
    FROM private.manager_share_courses AS sc
    JOIN public.course_lessons AS cl ON sc.root_type = 'course' AND cl.course_id = sc.root_id
    JOIN public.lesson_concepts AS lc ON lc.lesson_id = cl.lesson_id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
  UNION
  SELECT lc.concept_id
    FROM private.manager_share_courses AS sc
    JOIN public.lesson_concepts AS lc ON sc.root_type = 'lesson' AND lc.lesson_id = sc.root_id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
  UNION
  SELECT cnc.concept_id
    FROM private.manager_share_courses AS sc
    JOIN public.target_versions AS tv ON sc.root_type = 'target' AND tv.target_id = sc.root_id
                                     AND tv.status = 'published'
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
    JOIN public.curriculum_node_concepts AS cnc ON cnc.curriculum_node_id = cn.id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
$$;

-- Lessons and curriculum nodes a 'courses' share covers, as the text ids that
-- learner_activity_progress.content_id uses.
CREATE FUNCTION private.manager_scope_content(p_group uuid, p_learner uuid)
RETURNS TABLE (content_id text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT cl.lesson_id::text
    FROM private.manager_share_courses AS sc
    JOIN public.course_lessons AS cl ON sc.root_type = 'course' AND cl.course_id = sc.root_id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
  UNION
  SELECT sc.root_id::text
    FROM private.manager_share_courses AS sc
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner AND sc.root_type = 'lesson'
  UNION
  SELECT cn.id::text
    FROM private.manager_share_courses AS sc
    JOIN public.target_versions AS tv ON sc.root_type = 'target' AND tv.target_id = sc.root_id
                                     AND tv.status = 'published'
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
  UNION
  SELECT l.id::text
    FROM private.manager_share_courses AS sc
    JOIN public.target_versions AS tv ON sc.root_type = 'target' AND tv.target_id = sc.root_id
                                     AND tv.status = 'published'
    JOIN public.lessons AS l ON l.origin_target_version_id = tv.id
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner
$$;

-- Whether a goal, course or lesson is published for everyone, so that anyone
-- it is suggested to can open it.
CREATE FUNCTION private.manager_item_public(p_kind text, p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE p_kind
    WHEN 'target' THEN EXISTS (
      SELECT 1 FROM public.learning_targets AS t
       WHERE t.id = p_id AND t.status = 'published' AND t.is_public
         AND (t.is_official OR t.review_status = 'approved'))
    WHEN 'course' THEN EXISTS (
      SELECT 1 FROM public.courses AS c
       WHERE c.id = p_id AND c.is_public AND c.status = 'published')
    WHEN 'lesson' THEN EXISTS (
      SELECT 1 FROM public.lessons AS l
       WHERE l.id = p_id
         AND ((l.origin_target_version_id IS NULL AND l.visibility = 'public')
           OR EXISTS (SELECT 1 FROM public.target_versions AS tv
                        JOIN public.learning_targets AS lt ON lt.id = tv.target_id
                       WHERE tv.id = l.origin_target_version_id
                         AND tv.status = 'published' AND lt.status = 'published'
                         AND lt.is_public)))
    ELSE false
  END
$$;

CREATE FUNCTION private.manager_item_title(p_kind text, p_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE p_kind
    WHEN 'target' THEN (SELECT t.title FROM public.learning_targets AS t WHERE t.id = p_id)
    WHEN 'course' THEN (SELECT c.title FROM public.courses AS c WHERE c.id = p_id)
    WHEN 'lesson' THEN (SELECT l.title FROM public.lessons AS l WHERE l.id = p_id)
  END
$$;

-- Whether an assignment's item lies inside what the learner shares in the group.
CREATE FUNCTION private.manager_item_in_scope(p_group uuid, p_learner uuid, p_kind text, p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_shares AS s
                  WHERE s.group_id = p_group AND s.learner_id = p_learner AND s.scope = 'all')
      OR EXISTS (SELECT 1 FROM private.manager_share_courses AS sc
                  WHERE sc.group_id = p_group AND sc.learner_id = p_learner
                    AND sc.root_type = p_kind AND sc.root_id = p_id)
      OR (p_kind = 'lesson' AND EXISTS (
            SELECT 1 FROM private.manager_scope_content(p_group, p_learner) AS c
             WHERE c.content_id = p_id::text))
$$;

-- 'done', 'started' or 'not_started'.
CREATE FUNCTION private.manager_assignment_status(p_learner uuid, p_kind text, p_id uuid, p_done_at timestamptz)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_done_at IS NOT NULL THEN 'done'
    WHEN p_kind = 'lesson' AND EXISTS (
      SELECT 1 FROM public.learner_activity_progress AS p
       WHERE p.user_id = p_learner AND p.content_id = p_id::text AND p.completed) THEN 'done'
    WHEN EXISTS (SELECT 1 FROM public.learning_contexts AS c
                  WHERE c.user_id = p_learner AND c.root_type = p_kind AND c.root_id = p_id::text)
      OR (p_kind = 'lesson' AND EXISTS (
            SELECT 1 FROM public.learner_activity_progress AS p
             WHERE p.user_id = p_learner AND p.content_id = p_id::text)) THEN 'started'
    ELSE 'not_started'
  END
$$;

-- Validates a share's course list: an array of {"root_type", "root_id"}.
CREATE FUNCTION private.manager_write_share(p_group uuid, p_learner uuid, p_scope text, p_courses jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_item jsonb;
  v_kind text;
  v_id uuid;
  v_existed boolean;
BEGIN
  IF p_scope NOT IN ('all', 'courses') THEN
    RAISE EXCEPTION 'invalid_scope' USING ERRCODE = '22023';
  END IF;
  IF p_scope = 'courses' AND (p_courses IS NULL OR pg_catalog.jsonb_typeof(p_courses) <> 'array'
      OR pg_catalog.jsonb_array_length(p_courses) NOT BETWEEN 1 AND 20) THEN
    RAISE EXCEPTION 'choose_one_to_twenty_courses' USING ERRCODE = '22023';
  END IF;
  v_existed := EXISTS (SELECT 1 FROM private.manager_shares AS s
                        WHERE s.group_id = p_group AND s.learner_id = p_learner);
  INSERT INTO private.manager_shares (group_id, learner_id, scope, updated_at)
  VALUES (p_group, p_learner, p_scope, now())
  ON CONFLICT (group_id, learner_id) DO UPDATE SET scope = EXCLUDED.scope, updated_at = now();
  DELETE FROM private.manager_share_courses AS sc
   WHERE sc.group_id = p_group AND sc.learner_id = p_learner;
  IF p_scope = 'courses' THEN
    FOR v_item IN SELECT * FROM pg_catalog.jsonb_array_elements(p_courses) LOOP
      v_kind := v_item->>'root_type';
      BEGIN
        v_id := (v_item->>'root_id')::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'invalid_course' USING ERRCODE = '22023';
      END;
      IF v_kind NOT IN ('target', 'course', 'lesson') OR v_id IS NULL
         OR private.manager_item_title(v_kind, v_id) IS NULL THEN
        RAISE EXCEPTION 'invalid_course' USING ERRCODE = '22023';
      END IF;
      INSERT INTO private.manager_share_courses (group_id, learner_id, root_type, root_id)
      VALUES (p_group, p_learner, v_kind, v_id) ON CONFLICT DO NOTHING;
    END LOOP;
  END IF;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, p_learner, p_learner,
          CASE WHEN v_existed THEN 'share_changed' ELSE 'share_started' END);
  RETURN p_scope;
END;
$$;

-- After a membership ends: drop teenagers left without a parent in the group,
-- hand ownership on, and delete a group with no adult left.
CREATE FUNCTION private.manager_after_member_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_groups AS g WHERE g.id = OLD.group_id) THEN
    RETURN NULL;
  END IF;
  DELETE FROM private.manager_group_members AS m
   WHERE m.group_id = OLD.group_id
     AND private.manager_age_band(m.user_id) = 'teen'
     AND NOT private.manager_guardian_in_group(m.user_id, OLD.group_id);
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = OLD.group_id
                    AND private.manager_age_band(m.user_id) = 'adult') THEN
    DELETE FROM private.manager_groups AS g WHERE g.id = OLD.group_id;
    RETURN NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = OLD.group_id AND m.is_owner) THEN
    UPDATE private.manager_group_members AS m SET is_owner = true
     WHERE (m.group_id, m.user_id) = (
       SELECT x.group_id, x.user_id FROM private.manager_group_members AS x
        WHERE x.group_id = OLD.group_id AND private.manager_age_band(x.user_id) = 'adult'
        ORDER BY x.joined_at, x.user_id LIMIT 1);
  END IF;
  RETURN NULL;
END;
$$;
CREATE TRIGGER manager_after_member_removed
  AFTER DELETE ON private.manager_group_members
  FOR EACH ROW EXECUTE FUNCTION private.manager_after_member_removed();

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'private.manager_require_caller()',
    'private.manager_age_band_of(integer, integer)',
    'private.manager_age_band(uuid)',
    'private.manager_is_guardian(uuid, uuid)',
    'private.manager_person_reachable(uuid, uuid, uuid)',
    'private.manager_can_see(uuid, uuid, uuid)',
    'private.manager_guardian_in_group(uuid, uuid)',
    'private.manager_scope_concepts(uuid, uuid)',
    'private.manager_scope_content(uuid, uuid)',
    'private.manager_item_public(text, uuid)',
    'private.manager_item_title(text, uuid)',
    'private.manager_item_in_scope(uuid, uuid, text, uuid)',
    'private.manager_assignment_status(uuid, text, uuid, timestamptz)',
    'private.manager_write_share(uuid, uuid, text, jsonb)',
    'private.manager_after_member_removed()'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated, service_role', f);
  END LOOP;
END $$;

-- Account and groups ----------------------------------------------------------

-- Store or correct the stated birth year and month. Under 13 stores nothing.
CREATE FUNCTION public.state_my_birth_month(p_year integer, p_month integer)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text;
  v_old private.manager_age_statements%ROWTYPE;
BEGIN
  IF p_year IS NULL OR p_month IS NULL OR p_month NOT BETWEEN 1 AND 12
     OR p_year < 1900
     OR p_year * 12 + p_month > pg_catalog.date_part('year', now() AT TIME ZONE 'UTC')::integer * 12
                              + pg_catalog.date_part('month', now() AT TIME ZONE 'UTC')::integer THEN
    RAISE EXCEPTION 'invalid_birth_month' USING ERRCODE = '22023';
  END IF;
  v_band := private.manager_age_band_of(p_year, p_month);
  SELECT * INTO v_old FROM private.manager_age_statements AS s WHERE s.user_id = v_user;
  IF v_old.user_id IS NOT NULL
     AND (v_old.birth_year, v_old.birth_month) IS DISTINCT FROM (p_year::smallint, p_month::smallint)
     AND EXISTS (SELECT 1 FROM private.manager_group_members AS m WHERE m.user_id = v_user) THEN
    RAISE EXCEPTION 'age_fixed_in_group' USING ERRCODE = 'P0001';
  END IF;
  IF v_band = 'too_young' THEN
    DELETE FROM private.manager_age_statements AS s WHERE s.user_id = v_user;
    RETURN pg_catalog.jsonb_build_object('status', 'too_young');
  END IF;
  INSERT INTO private.manager_age_statements (user_id, birth_year, birth_month, stated_at)
  VALUES (v_user, p_year, p_month, now())
  ON CONFLICT (user_id) DO UPDATE
    SET birth_year = EXCLUDED.birth_year, birth_month = EXCLUDED.birth_month, stated_at = now();
  RETURN pg_catalog.jsonb_build_object('status', v_band);
END;
$$;

CREATE FUNCTION public.create_manager_group(p_name text, p_style text, p_display_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text := private.manager_age_band(v_user);
  v_group uuid;
BEGIN
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF p_style IS NULL OR p_style NOT IN ('together', 'helping', 'helped')
     OR char_length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 60
     OR char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_group' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = v_user) >= 20 THEN
    RAISE EXCEPTION 'too_many_groups' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_groups (name, style) VALUES (btrim(p_name), p_style)
  RETURNING id INTO v_group;
  INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns)
  VALUES (v_group, v_user, btrim(p_display_name), true,
          p_style IN ('together', 'helping'), p_style IN ('together', 'helped'));
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (v_group, v_user, v_user, 'group_created');
  RETURN pg_catalog.jsonb_build_object('group_id', v_group);
END;
$$;

-- Everything People shows the caller. Members the caller may not know about
-- (teenagers they are not approved for) are left out.
CREATE FUNCTION public.get_my_people()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text := private.manager_age_band(v_user);
BEGIN
  RETURN pg_catalog.jsonb_build_object(
    'age', v_band,
    'groups', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', g.id,
        'name', g.name,
        'style', g.style,
        'my_display_name', me.display_name,
        'i_own', me.is_owner,
        'i_manage', me.manages,
        'i_learn', me.learns,
        'guardian_here', v_band = 'teen' AND private.manager_guardian_in_group(v_user, g.id),
        'my_share', (SELECT pg_catalog.jsonb_build_object(
            'scope', s.scope,
            'courses', coalesce((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                'root_type', sc.root_type, 'root_id', sc.root_id,
                'title', private.manager_item_title(sc.root_type, sc.root_id))
                ORDER BY sc.root_type, sc.root_id)
              FROM private.manager_share_courses AS sc
             WHERE sc.group_id = g.id AND sc.learner_id = v_user), '[]'::jsonb))
          FROM private.manager_shares AS s WHERE s.group_id = g.id AND s.learner_id = v_user),
        'members', coalesce((
          SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'user_id', m.user_id,
            'display_name', m.display_name,
            'is_me', m.user_id = v_user,
            'is_owner', m.is_owner,
            'manages', m.manages,
            'learns', m.learns,
            'is_teen', private.manager_age_band(m.user_id) = 'teen',
            'is_my_guardian', private.manager_is_guardian(m.user_id, v_user),
            'is_my_teen', private.manager_is_guardian(v_user, m.user_id),
            'i_see_them', private.manager_can_see(v_user, m.user_id, g.id),
            'they_see_me', private.manager_can_see(m.user_id, v_user, g.id))
            ORDER BY m.joined_at, m.user_id)
            FROM private.manager_group_members AS m
           WHERE m.group_id = g.id
             AND private.manager_person_reachable(v_user, m.user_id, g.id)), '[]'::jsonb),
        'teen_approvals', coalesce((
          SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'minor_id', t.user_id, 'minor_name', t.display_name,
            'member_id', o.user_id, 'member_name', o.display_name,
            'approved', EXISTS (SELECT 1 FROM private.manager_minor_approvals AS a
                                 WHERE a.group_id = g.id AND a.minor_id = t.user_id
                                   AND a.viewer_id = o.user_id
                                   AND private.manager_is_guardian(a.approved_by, t.user_id)))
            ORDER BY t.joined_at, o.joined_at)
            FROM private.manager_group_members AS t
            JOIN private.manager_group_members AS o
              ON o.group_id = t.group_id AND o.user_id <> t.user_id
           WHERE t.group_id = g.id
             AND private.manager_is_guardian(v_user, t.user_id)
             AND NOT private.manager_is_guardian(o.user_id, t.user_id)), '[]'::jsonb),
        'open_invites', coalesce((
          SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'id', i.id, 'offers_manages', i.offers_manages, 'offers_learns', i.offers_learns,
            'from_guardian', i.from_guardian, 'created_at', i.created_at, 'expires_at', i.expires_at)
            ORDER BY i.created_at)
            FROM private.manager_invites AS i
           WHERE i.group_id = g.id AND i.used_at IS NULL AND i.revoked_at IS NULL
             AND i.expires_at > now() AND (i.created_by = v_user OR me.is_owner)), '[]'::jsonb))
        ORDER BY me.joined_at, g.id)
        FROM private.manager_group_members AS me
        JOIN private.manager_groups AS g ON g.id = me.group_id
       WHERE me.user_id = v_user), '[]'::jsonb),
    'notes', coalesce((
      SELECT pg_catalog.jsonb_agg(x.note ORDER BY x.created_at DESC)
        FROM (SELECT n.created_at, pg_catalog.jsonb_build_object(
                'id', n.id, 'group_id', n.group_id, 'from_name', a.display_name,
                'assignment_id', n.assignment_id, 'body', n.body,
                'created_at', n.created_at, 'seen_at', n.seen_at) AS note
                FROM private.manager_notes AS n
                JOIN private.manager_group_members AS a
                  ON a.group_id = n.group_id AND a.user_id = n.author_id
               WHERE n.learner_id = v_user
               ORDER BY n.created_at DESC LIMIT 50) AS x), '[]'::jsonb));
END;
$$;

CREATE FUNCTION public.leave_manager_group(p_group uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user) THEN
    RAISE EXCEPTION 'not_a_member' USING ERRCODE = '42501';
  END IF;
  IF private.manager_age_band(v_user) = 'teen' AND private.manager_guardian_in_group(v_user, p_group) THEN
    RAISE EXCEPTION 'ask_parent' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, v_user, 'left');
  DELETE FROM private.manager_group_members AS m
   WHERE m.group_id = p_group AND m.user_id = v_user;
  RETURN pg_catalog.jsonb_build_object('status', 'left');
END;
$$;

CREATE FUNCTION public.remove_manager_group_member(p_group uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user AND m.is_owner)
     OR p_member IS NULL OR p_member = v_user
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = p_member)
     OR NOT private.manager_person_reachable(v_user, p_member, p_group) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, p_member, 'removed');
  DELETE FROM private.manager_group_members AS m
   WHERE m.group_id = p_group AND m.user_id = p_member;
  RETURN pg_catalog.jsonb_build_object('status', 'removed');
END;
$$;

-- Invitations and sharing -----------------------------------------------------

CREATE FUNCTION public.create_manager_invite(
  p_group uuid, p_offers_manages boolean, p_offers_learns boolean, p_from_guardian boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_code text;
  v_id uuid;
  v_expires timestamptz := now() + interval '7 days';
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user
                    AND (m.is_owner OR m.manages)) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF private.manager_age_band(v_user) <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF NOT (coalesce(p_offers_manages, false) OR coalesce(p_offers_learns, false))
     OR (coalesce(p_from_guardian, false) AND NOT coalesce(p_offers_learns, false)) THEN
    RAISE EXCEPTION 'invalid_invite' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_invites AS i
       WHERE i.group_id = p_group AND i.used_at IS NULL AND i.revoked_at IS NULL
         AND i.expires_at > now()) >= 20
     OR (SELECT count(*) FROM private.manager_group_members AS m WHERE m.group_id = p_group) >= 30 THEN
    RAISE EXCEPTION 'group_full' USING ERRCODE = 'P0001';
  END IF;
  v_code := pg_catalog.translate(
    pg_catalog.encode(extensions.gen_random_bytes(18), 'base64'), '+/', '-_');
  INSERT INTO private.manager_invites
    (group_id, created_by, code_hash, offers_manages, offers_learns, from_guardian, expires_at)
  VALUES (p_group, v_user,
          pg_catalog.encode(extensions.digest(v_code, 'sha256'), 'hex'),
          coalesce(p_offers_manages, false), coalesce(p_offers_learns, false),
          coalesce(p_from_guardian, false), v_expires)
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('invite_id', v_id, 'code', v_code, 'expires_at', v_expires);
END;
$$;

-- The usable invitation behind a code, or nothing.
CREATE FUNCTION private.manager_find_invite(p_code text)
RETURNS private.manager_invites
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT i.* FROM private.manager_invites AS i
   WHERE p_code IS NOT NULL AND char_length(p_code) BETWEEN 16 AND 64
     AND i.code_hash = pg_catalog.encode(extensions.digest(btrim(p_code), 'sha256'), 'hex')
     AND i.used_at IS NULL AND i.revoked_at IS NULL AND i.expires_at > now()
$$;
REVOKE ALL ON FUNCTION private.manager_find_invite(text) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.preview_manager_invite(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_invite private.manager_invites;
  v_band text := private.manager_age_band(v_user);
BEGIN
  v_invite := private.manager_find_invite(p_code);
  IF v_invite.id IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'invalid');
  END IF;
  IF v_invite.created_by = v_user THEN
    RETURN pg_catalog.jsonb_build_object('status', 'own_invite');
  END IF;
  IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
              WHERE m.group_id = v_invite.group_id AND m.user_id = v_user) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_member', 'group_id', v_invite.group_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'status', 'ok',
    'group_name', (SELECT g.name FROM private.manager_groups AS g WHERE g.id = v_invite.group_id),
    'style', (SELECT g.style FROM private.manager_groups AS g WHERE g.id = v_invite.group_id),
    'inviter_name', (SELECT m.display_name FROM private.manager_group_members AS m
                      WHERE m.group_id = v_invite.group_id AND m.user_id = v_invite.created_by),
    'offers_manages', v_invite.offers_manages,
    'offers_learns', v_invite.offers_learns,
    'from_guardian', v_invite.from_guardian AND v_band = 'teen',
    'age', v_band,
    'needs', CASE
      WHEN v_band = 'unknown' THEN 'age'
      WHEN v_band = 'teen' AND NOT v_invite.from_guardian
           AND NOT private.manager_guardian_in_group(v_user, v_invite.group_id) THEN 'parent'
      ELSE NULL END);
END;
$$;

CREATE FUNCTION public.accept_manager_invite(
  p_code text, p_display_name text, p_share_scope text DEFAULT 'none',
  p_courses jsonb DEFAULT NULL, p_confirm_guardian boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text := private.manager_age_band(v_user);
  v_invite private.manager_invites;
  v_scope text := coalesce(p_share_scope, 'none');
BEGIN
  v_invite := private.manager_find_invite(p_code);
  IF v_invite.id IS NULL THEN
    RAISE EXCEPTION 'invalid_invite' USING ERRCODE = 'P0001';
  END IF;
  PERFORM 1 FROM private.manager_invites AS i WHERE i.id = v_invite.id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM private.manager_invites AS i
              WHERE i.id = v_invite.id AND (i.used_at IS NOT NULL OR i.revoked_at IS NOT NULL)) THEN
    RAISE EXCEPTION 'invalid_invite' USING ERRCODE = 'P0001';
  END IF;
  IF v_invite.created_by = v_user THEN
    RAISE EXCEPTION 'own_invite' USING ERRCODE = 'P0001';
  END IF;
  IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
              WHERE m.group_id = v_invite.group_id AND m.user_id = v_user) THEN
    RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
  END IF;
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band NOT IN ('adult', 'teen') THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40
     OR v_scope NOT IN ('none', 'all', 'courses')
     OR (v_scope <> 'none' AND NOT v_invite.offers_learns) THEN
    RAISE EXCEPTION 'invalid_answer' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_members AS m WHERE m.group_id = v_invite.group_id) >= 30
     OR (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = v_user) >= 20 THEN
    RAISE EXCEPTION 'group_full' USING ERRCODE = 'P0001';
  END IF;

  IF v_band = 'teen' THEN
    IF v_invite.from_guardian AND coalesce(p_confirm_guardian, false)
       AND private.manager_age_band(v_invite.created_by) = 'adult' THEN
      INSERT INTO private.manager_guardians (guardian_id, minor_id)
      VALUES (v_invite.created_by, v_user) ON CONFLICT DO NOTHING;
      INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
      VALUES (v_invite.group_id, v_user, v_invite.created_by, 'guardian_confirmed');
    END IF;
    IF NOT private.manager_guardian_in_group(v_user, v_invite.group_id) THEN
      RAISE EXCEPTION 'needs_parent' USING ERRCODE = 'P0001';
    END IF;
    -- A teenager in their parent's group shares everything with it.
    IF v_invite.offers_learns AND v_scope <> 'all' THEN
      RAISE EXCEPTION 'share_with_parent' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
  VALUES (v_invite.group_id, v_user, btrim(p_display_name),
          v_invite.offers_manages, v_invite.offers_learns);
  UPDATE private.manager_invites AS i SET used_by = v_user, used_at = now() WHERE i.id = v_invite.id;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (v_invite.group_id, v_user, v_user, 'joined');
  IF v_scope <> 'none' THEN
    PERFORM private.manager_write_share(v_invite.group_id, v_user, v_scope, p_courses);
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'joined', 'group_id', v_invite.group_id);
END;
$$;

CREATE FUNCTION public.revoke_manager_invite(p_invite uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  UPDATE private.manager_invites AS i SET revoked_at = now()
   WHERE i.id = p_invite AND i.revoked_at IS NULL AND i.used_at IS NULL
     AND (i.created_by = v_user OR EXISTS (
           SELECT 1 FROM private.manager_group_members AS m
            WHERE m.group_id = i.group_id AND m.user_id = v_user AND m.is_owner));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'revoked');
END;
$$;

-- Start, change or stop ('none') sharing my progress with one group.
CREATE FUNCTION public.set_my_manager_share(p_group uuid, p_scope text, p_courses jsonb DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user AND m.learns) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  -- A teenager in a group with their parent keeps sharing everything there.
  IF private.manager_age_band(v_user) = 'teen' AND private.manager_guardian_in_group(v_user, p_group)
     AND coalesce(p_scope, '') <> 'all' THEN
    RAISE EXCEPTION 'ask_parent' USING ERRCODE = 'P0001';
  END IF;
  IF p_scope = 'none' THEN
    DELETE FROM private.manager_shares AS s WHERE s.group_id = p_group AND s.learner_id = v_user;
    IF FOUND THEN
      INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
      VALUES (p_group, v_user, v_user, 'share_stopped');
    END IF;
    RETURN pg_catalog.jsonb_build_object('scope', 'none');
  END IF;
  RETURN pg_catalog.jsonb_build_object('scope', private.manager_write_share(p_group, v_user, p_scope, p_courses));
END;
$$;

-- A parent or guardian approves (or withdraws approval for) another member of
-- the group to see and support their teenager there.
CREATE FUNCTION public.approve_manager_member_for_minor(
  p_group uuid, p_minor uuid, p_member uuid, p_approve boolean
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  IF p_approve IS NULL OR p_member IS NULL OR p_minor IS NULL OR p_member = p_minor
     OR NOT private.manager_is_guardian(v_user, p_minor)
     OR private.manager_is_guardian(p_member, p_minor)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = v_user)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = p_minor)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = p_member) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF p_approve THEN
    INSERT INTO private.manager_minor_approvals (group_id, minor_id, viewer_id, approved_by)
    VALUES (p_group, p_minor, p_member, v_user)
    ON CONFLICT (group_id, minor_id, viewer_id)
      DO UPDATE SET approved_by = EXCLUDED.approved_by, approved_at = now();
  ELSE
    DELETE FROM private.manager_minor_approvals AS a
     WHERE a.group_id = p_group AND a.minor_id = p_minor AND a.viewer_id = p_member;
  END IF;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, p_minor,
          CASE WHEN p_approve THEN 'minor_approved' ELSE 'minor_approval_withdrawn' END);
  RETURN pg_catalog.jsonb_build_object('approved', p_approve);
END;
$$;

-- Manager summary ---------------------------------------------------------------

-- Decision 10: activity, this group's assignments for the person, and the
-- concepts they keep missing. Only within what they share.
CREATE FUNCTION public.get_manager_learner_summary(p_group uuid, p_learner uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_all boolean;
  v_concepts uuid[];
  v_content text[];
  v_last timestamptz;
  v_days integer;
BEGIN
  IF NOT private.manager_can_see(v_user, p_learner, p_group) THEN
    RAISE EXCEPTION 'not_shared' USING ERRCODE = '42501';
  END IF;
  v_all := EXISTS (SELECT 1 FROM private.manager_shares AS s
                    WHERE s.group_id = p_group AND s.learner_id = p_learner AND s.scope = 'all');
  IF NOT v_all THEN
    v_concepts := ARRAY(SELECT c.concept_id FROM private.manager_scope_concepts(p_group, p_learner) AS c);
    v_content := ARRAY(SELECT c.content_id FROM private.manager_scope_content(p_group, p_learner) AS c);
  END IF;

  WITH activity AS (
    SELECT e.occurred_at AS at, (e.occurred_at AT TIME ZONE 'UTC')::date AS day
      FROM public.learning_events AS e
     WHERE e.user_id = p_learner
       AND (v_all OR (e.event_type = 'concept_evidence'
                      AND e.metadata->>'concept_id' = ANY (SELECT x::text FROM unnest(v_concepts) AS x)))
    UNION ALL
    SELECT p.updated_at, p.reporting_date_utc
      FROM public.learner_activity_progress AS p
     WHERE p.user_id = p_learner AND (v_all OR p.content_id = ANY (v_content))
  )
  SELECT max(a.at),
         count(DISTINCT a.day) FILTER (WHERE a.day > (now() AT TIME ZONE 'UTC')::date - 7)
    INTO v_last, v_days
    FROM activity AS a;

  RETURN pg_catalog.jsonb_build_object(
    'display_name', (SELECT m.display_name FROM private.manager_group_members AS m
                      WHERE m.group_id = p_group AND m.user_id = p_learner),
    'scope', CASE WHEN v_all THEN 'all' ELSE 'courses' END,
    'courses', coalesce((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'root_type', sc.root_type, 'root_id', sc.root_id,
        'title', private.manager_item_title(sc.root_type, sc.root_id)))
       FROM private.manager_share_courses AS sc
      WHERE sc.group_id = p_group AND sc.learner_id = p_learner), '[]'::jsonb),
    'activity', pg_catalog.jsonb_build_object('last_studied_at', v_last, 'days_last_7', coalesce(v_days, 0)),
    'assignments', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', a.id, 'item_kind', a.item_kind, 'item_id', a.item_id,
        'title', private.manager_item_title(a.item_kind, a.item_id),
        'note', a.note, 'due_on', a.due_on, 'created_at', a.created_at,
        'from_name', f.display_name, 'mine', a.assigned_by = v_user,
        'status', CASE WHEN private.manager_item_in_scope(p_group, p_learner, a.item_kind, a.item_id)
                       THEN private.manager_assignment_status(p_learner, a.item_kind, a.item_id, a.done_at)
                       ELSE 'not_shared' END)
        ORDER BY a.created_at DESC)
        FROM private.manager_assignments AS a
        JOIN private.manager_group_members AS f
          ON f.group_id = a.group_id AND f.user_id = a.assigned_by
       WHERE a.group_id = p_group AND a.learner_id = p_learner), '[]'::jsonb),
    'missed_concepts', coalesce((
      SELECT pg_catalog.jsonb_agg(x.c ORDER BY x.at DESC NULLS LAST)
        FROM (SELECT s.last_evidence_at AS at, pg_catalog.jsonb_build_object(
                'concept_id', s.concept_id, 'name', k.name, 'last_seen_at', s.last_evidence_at,
                'missed_last_30_days', (
                  SELECT count(*) FROM public.learning_events AS e
                   WHERE e.user_id = p_learner AND e.event_type = 'concept_evidence'
                     AND e.metadata->>'concept_id' = s.concept_id::text
                     AND e.score < 0.5 AND e.occurred_at > now() - interval '30 days')) AS c
                FROM public.user_concept_state AS s
                JOIN public.knowledge_concepts AS k ON k.id = s.concept_id
               WHERE s.user_id = p_learner AND s.retrieval_band = 'needs_reinforcement'
                 AND (v_all OR s.concept_id = ANY (v_concepts))
               ORDER BY s.last_evidence_at DESC NULLS LAST LIMIT 8) AS x), '[]'::jsonb),
    'notes', coalesce((
      SELECT pg_catalog.jsonb_agg(x.n ORDER BY x.created_at DESC)
        FROM (SELECT n.created_at, pg_catalog.jsonb_build_object(
                'id', n.id, 'from_name', a.display_name, 'mine', n.author_id = v_user,
                'body', n.body, 'created_at', n.created_at, 'seen', n.seen_at IS NOT NULL) AS n
                FROM private.manager_notes AS n
                JOIN private.manager_group_members AS a
                  ON a.group_id = n.group_id AND a.user_id = n.author_id
               WHERE n.group_id = p_group AND n.learner_id = p_learner
               ORDER BY n.created_at DESC LIMIT 20) AS x), '[]'::jsonb));
END;
$$;

-- Up to five questions behind one concept that the person recently got wrong:
-- the question text only, never their answer. Exam-bank items and anything the
-- person wrote themselves are left out.
CREATE FUNCTION public.get_manager_concept_questions(p_group uuid, p_learner uuid, p_concept uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  IF NOT private.manager_can_see(v_user, p_learner, p_group) THEN
    RAISE EXCEPTION 'not_shared' USING ERRCODE = '42501';
  END IF;
  IF p_concept IS NULL OR NOT (
       EXISTS (SELECT 1 FROM private.manager_shares AS s
                WHERE s.group_id = p_group AND s.learner_id = p_learner AND s.scope = 'all')
       OR EXISTS (SELECT 1 FROM private.manager_scope_concepts(p_group, p_learner) AS c
                   WHERE c.concept_id = p_concept)) THEN
    RETURN '[]'::jsonb;
  END IF;
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'kind', q.kind, 'prompt', pg_catalog.left(q.prompt, 500), 'missed_at', q.missed_at)
             ORDER BY q.missed_at DESC)
      FROM (SELECT d.kind, d.prompt, d.missed_at FROM (
            SELECT DISTINCT ON (t.kind, t.prompt) t.kind, t.prompt, t.missed_at
              FROM (SELECT coalesce(qu.question_text, fc.front, te.term) AS prompt,
                           CASE WHEN qu.id IS NOT NULL THEN 'question'
                                WHEN fc.id IS NOT NULL THEN 'flashcard'
                                ELSE 'term' END AS kind,
                           e.occurred_at AS missed_at
                      FROM public.learning_events AS e
                      LEFT JOIN public.questions AS qu
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND qu.id::text = e.item_id
                       AND qu.user_id IS DISTINCT FROM p_learner
                      LEFT JOIN public.flashcards AS fc
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND fc.id::text = e.item_id
                       AND fc.user_id IS DISTINCT FROM p_learner
                      LEFT JOIN public.terms AS te
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND te.id::text = e.item_id
                       AND te.user_id IS DISTINCT FROM p_learner
                     WHERE e.user_id = p_learner AND e.event_type = 'concept_evidence'
                       AND e.item_type <> 'assessment_item'
                       AND e.metadata->>'concept_id' = p_concept::text
                       AND e.score < 0.5
                       AND e.occurred_at > now() - interval '90 days') AS t
             WHERE t.prompt IS NOT NULL
             ORDER BY t.kind, t.prompt, t.missed_at DESC) AS d
     ORDER BY d.missed_at DESC
     LIMIT 5) AS q), '[]'::jsonb);
END;
$$;

-- Assignments and notes -------------------------------------------------------

CREATE FUNCTION public.create_manager_assignment(
  p_group uuid, p_learner uuid, p_item_kind text, p_item_id uuid,
  p_note text DEFAULT NULL, p_due_on date DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_id uuid;
BEGIN
  IF NOT private.manager_can_see(v_user, p_learner, p_group) THEN
    RAISE EXCEPTION 'not_shared' USING ERRCODE = '42501';
  END IF;
  IF p_item_kind IS NULL OR p_item_kind NOT IN ('target', 'course', 'lesson')
     OR NOT private.manager_item_public(p_item_kind, p_item_id) THEN
    RAISE EXCEPTION 'item_not_available' USING ERRCODE = '22023';
  END IF;
  IF char_length(coalesce(v_note, '')) > 280
     OR (p_due_on IS NOT NULL AND (p_due_on < (now() AT TIME ZONE 'UTC')::date - 1
                                   OR p_due_on > (now() AT TIME ZONE 'UTC')::date + 366)) THEN
    RAISE EXCEPTION 'invalid_assignment' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_assignments AS a
       WHERE a.group_id = p_group AND a.learner_id = p_learner AND a.done_at IS NULL) >= 50 THEN
    RAISE EXCEPTION 'too_many_assignments' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_assignments
    (group_id, learner_id, assigned_by, item_kind, item_id, note, due_on)
  VALUES (p_group, p_learner, v_user, p_item_kind, p_item_id, v_note, p_due_on)
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('assignment_id', v_id);
END;
$$;

CREATE FUNCTION public.withdraw_manager_assignment(p_assignment uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  DELETE FROM private.manager_assignments AS a WHERE a.id = p_assignment AND a.assigned_by = v_user;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'withdrawn');
END;
$$;

CREATE FUNCTION public.mark_my_assignment_done(p_assignment uuid, p_done boolean)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  UPDATE private.manager_assignments AS a
     SET done_at = CASE WHEN coalesce(p_done, false) THEN coalesce(a.done_at, now()) END
   WHERE a.id = p_assignment AND a.learner_id = v_user;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('done', coalesce(p_done, false));
END;
$$;

-- The caller's suggestions: open ones, and ones done in the last 30 days.
-- `leads` is true for a parent's suggestion to their under-18 child.
CREATE FUNCTION public.get_my_assignments()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', a.id, 'group_id', a.group_id, 'group_name', g.name,
      'from_id', a.assigned_by, 'from_name', f.display_name,
      'item_kind', a.item_kind, 'item_id', a.item_id,
      'title', private.manager_item_title(a.item_kind, a.item_id),
      'note', a.note, 'due_on', a.due_on, 'created_at', a.created_at, 'done_at', a.done_at,
      'status', private.manager_assignment_status(v_user, a.item_kind, a.item_id, a.done_at),
      'leads', private.manager_is_guardian(a.assigned_by, v_user))
      ORDER BY a.created_at)
      FROM private.manager_assignments AS a
      JOIN private.manager_groups AS g ON g.id = a.group_id
      JOIN private.manager_group_members AS f ON f.group_id = a.group_id AND f.user_id = a.assigned_by
     WHERE a.learner_id = v_user
       AND (a.done_at IS NULL OR a.done_at > now() - interval '30 days')
       AND private.manager_item_title(a.item_kind, a.item_id) IS NOT NULL), '[]'::jsonb);
END;
$$;

CREATE FUNCTION public.add_manager_note(
  p_group uuid, p_learner uuid, p_body text, p_assignment uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_id uuid;
BEGIN
  IF NOT private.manager_can_see(v_user, p_learner, p_group) THEN
    RAISE EXCEPTION 'not_shared' USING ERRCODE = '42501';
  END IF;
  IF char_length(btrim(coalesce(p_body, ''))) NOT BETWEEN 1 AND 500
     OR (p_assignment IS NOT NULL AND NOT EXISTS (
           SELECT 1 FROM private.manager_assignments AS a
            WHERE a.id = p_assignment AND a.group_id = p_group AND a.learner_id = p_learner)) THEN
    RAISE EXCEPTION 'invalid_note' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_notes AS n
       WHERE n.group_id = p_group AND n.learner_id = p_learner
         AND n.created_at > now() - interval '30 days') >= 100 THEN
    RAISE EXCEPTION 'too_many_notes' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_notes (group_id, learner_id, author_id, assignment_id, body)
  VALUES (p_group, p_learner, v_user, p_assignment, btrim(p_body))
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('note_id', v_id);
END;
$$;

CREATE FUNCTION public.mark_my_manager_notes_seen(p_ids uuid[])
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_count integer;
BEGIN
  UPDATE private.manager_notes AS n SET seen_at = now()
   WHERE n.learner_id = v_user AND n.seen_at IS NULL AND n.id = ANY (coalesce(p_ids, '{}'));
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('seen', v_count);
END;
$$;

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.state_my_birth_month(integer, integer)',
    'public.create_manager_group(text, text, text)',
    'public.get_my_people()',
    'public.leave_manager_group(uuid)',
    'public.remove_manager_group_member(uuid, uuid)',
    'public.create_manager_invite(uuid, boolean, boolean, boolean)',
    'public.preview_manager_invite(text)',
    'public.accept_manager_invite(text, text, text, jsonb, boolean)',
    'public.revoke_manager_invite(uuid)',
    'public.set_my_manager_share(uuid, text, jsonb)',
    'public.approve_manager_member_for_minor(uuid, uuid, uuid, boolean)',
    'public.get_manager_learner_summary(uuid, uuid)',
    'public.get_manager_concept_questions(uuid, uuid, uuid)',
    'public.create_manager_assignment(uuid, uuid, text, uuid, text, date)',
    'public.withdraw_manager_assignment(uuid)',
    'public.mark_my_assignment_done(uuid, boolean)',
    'public.get_my_assignments()',
    'public.add_manager_note(uuid, uuid, text, uuid)',
    'public.mark_my_manager_notes_seen(uuid[])'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;
