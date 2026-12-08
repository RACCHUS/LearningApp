-- Manager mode, Phase 3: groups and organisations
-- (LEARNINGAPP_MANAGER_MODE_PHASE_3_GROUPS_ORGS_PLAN_V1_0_2026-12-07.md, MM-G1).
--
-- Group tools (switch people.group_tools, default OFF): suggest to everyone in
-- a group, the group view of those suggestions, co-owners and helpers, a
-- parent's one-step approval in a study group, deleting a group.
--
-- Organisations (switch people.organisations, default OFF): a group that holds
-- other groups, with owners and managers (its staff), staff invitations,
-- handing over ownership, and teams with the courses they cover.
--
-- Workplace limits are triggers and hold whatever the switches say, for every
-- Phase 2 path as well: an organisation's groups are adults-only, their
-- helpers are its staff, people share only courses on the team's list (their
-- choice, never "everything"), suggestions there come from that list, and the
-- questions behind a concept are not shown there. Deleting a group or an
-- organisation ends its sharing and never touches anyone's own progress.
--
-- Every function: SECURITY DEFINER, search_path '', private.manager_require_caller()
-- first (people.manager_mode, signed in, not a guest), then its own switch.
-- The only Phase 2 function redefined is public.get_manager_concept_questions.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.group_tools', 'Group tools in People', 'Learning', 'release', false, 'experimental', false,
  'Suggest to everyone in a group, see where group suggestions stand, co-owners and helpers, a parent''s one-step approval in a study group, deleting a group; needs people.manager_mode'),
 ('people.organisations', 'Organisations in People', 'Learning', 'release', false, 'experimental', false,
  'Organisations that hold teams, with staff invitations, ownership hand-over and course lists; workplace limits are enforced whatever this says; needs people.manager_mode')
ON CONFLICT (feature_key) DO NOTHING;

-- Tables ----------------------------------------------------------------------

ALTER TABLE private.manager_organisations ADD COLUMN limits_agreed_at timestamptz;

-- The staff of an organisation. Learners are members of its groups, not of it.
CREATE TABLE private.manager_organisation_members (
  organisation_id uuid NOT NULL REFERENCES private.manager_organisations(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) BETWEEN 1 AND 40),
  role text NOT NULL CHECK (role IN ('owner', 'manager')),
  joined_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (organisation_id, user_id)
);
CREATE INDEX manager_organisation_members_user_idx ON private.manager_organisation_members (user_id);

CREATE TABLE private.manager_organisation_invites (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  code_hash text NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  used_by uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  used_at timestamptz,
  revoked_at timestamptz,
  FOREIGN KEY (organisation_id, created_by)
    REFERENCES private.manager_organisation_members (organisation_id, user_id) ON DELETE CASCADE
);

-- Who did what in an organisation, by account id only.
CREATE TABLE private.manager_organisation_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organisation_id uuid NOT NULL REFERENCES private.manager_organisations(id) ON DELETE CASCADE,
  actor_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  subject_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  group_id uuid,
  event text NOT NULL CHECK (event IN (
    'created', 'joined', 'left', 'removed', 'role_changed', 'handed_over',
    'group_created', 'group_deleted', 'courses_changed', 'helper_added')),
  at timestamptz NOT NULL DEFAULT now()
);

-- The courses an organisation's group covers: the ceiling of what anyone
-- there can share.
CREATE TABLE private.manager_group_courses (
  group_id uuid NOT NULL REFERENCES private.manager_groups(id) ON DELETE CASCADE,
  root_type text NOT NULL CHECK (root_type IN ('target', 'course', 'lesson')),
  root_id uuid NOT NULL,
  PRIMARY KEY (group_id, root_type, root_id)
);

-- One row per "suggest to everyone"; each person's copy is an ordinary
-- manager_assignments row pointing here.
CREATE TABLE private.manager_group_suggestions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL,
  assigned_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_kind text NOT NULL CHECK (item_kind IN ('target', 'course', 'lesson')),
  item_id uuid NOT NULL,
  note text CHECK (note IS NULL OR char_length(note) BETWEEN 1 AND 280),
  due_on date,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  FOREIGN KEY (group_id, assigned_by)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);
CREATE INDEX manager_group_suggestions_group_idx ON private.manager_group_suggestions (group_id, created_at);

ALTER TABLE private.manager_assignments
  ADD COLUMN group_suggestion_id uuid REFERENCES private.manager_group_suggestions(id) ON DELETE CASCADE;
CREATE INDEX manager_assignments_group_suggestion_idx
  ON private.manager_assignments (group_suggestion_id) WHERE group_suggestion_id IS NOT NULL;

ALTER TABLE private.manager_events DROP CONSTRAINT manager_events_event_check;
ALTER TABLE private.manager_events ADD CONSTRAINT manager_events_event_check CHECK (event IN (
  'group_created', 'joined', 'left', 'removed', 'share_started', 'share_changed',
  'share_stopped', 'guardian_confirmed', 'minor_approved', 'minor_approval_withdrawn',
  'roles_changed', 'minor_approved_all'));

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['manager_organisation_members', 'manager_organisation_invites',
    'manager_organisation_events', 'manager_group_courses', 'manager_group_suggestions'] LOOP
    EXECUTE format('ALTER TABLE private.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE private.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END $$;

-- Helpers (not callable by clients) -------------------------------------------

CREATE FUNCTION private.people_require_group_tools()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('people.group_tools') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE FUNCTION private.people_require_organisations()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('people.organisations') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- What an organisation's kind allows. Phase 7 (schools) replaces these two
-- rather than the triggers that use them.
CREATE FUNCTION private.manager_organisation_allows_minors(p_org uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_org IS NULL AND false
$$;

CREATE FUNCTION private.manager_group_shows_questions(p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT NOT EXISTS (SELECT 1 FROM private.manager_groups AS g
                      WHERE g.id = p_group AND g.organisation_id IS NOT NULL)
$$;

CREATE FUNCTION private.manager_group_org(p_group uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT g.organisation_id FROM private.manager_groups AS g WHERE g.id = p_group
$$;

-- 'owner', 'manager' or NULL.
CREATE FUNCTION private.manager_org_role(p_org uuid, p_user uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT o.role FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = p_org AND o.user_id = p_user
$$;

-- Whether an item is on a group's course list, or is a lesson inside a course
-- or goal on it.
CREATE FUNCTION private.manager_item_in_group_courses(p_group uuid, p_kind text, p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_group_courses AS gc
                  WHERE gc.group_id = p_group AND gc.root_type = p_kind AND gc.root_id = p_id)
      OR (p_kind = 'lesson' AND EXISTS (
            SELECT 1 FROM private.manager_group_courses AS gc
              JOIN public.course_lessons AS cl ON gc.root_type = 'course' AND cl.course_id = gc.root_id
             WHERE gc.group_id = p_group AND cl.lesson_id = p_id))
      OR (p_kind = 'lesson' AND EXISTS (
            SELECT 1 FROM private.manager_group_courses AS gc
              JOIN public.target_versions AS tv ON gc.root_type = 'target' AND tv.target_id = gc.root_id
                                               AND tv.status = 'published'
              JOIN public.lessons AS l ON l.origin_target_version_id = tv.id
             WHERE gc.group_id = p_group AND l.id = p_id))
$$;

CREATE FUNCTION private.manager_group_courses_json(p_group uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'root_type', gc.root_type, 'root_id', gc.root_id,
           'title', private.manager_item_title(gc.root_type, gc.root_id))
           ORDER BY private.manager_item_title(gc.root_type, gc.root_id), gc.root_id), '[]'::jsonb)
    FROM private.manager_group_courses AS gc WHERE gc.group_id = p_group
$$;

-- Replaces a group's course list: 1 to 20 published goals, courses or lessons,
-- as [{"root_type", "root_id"}]. Courses taken off leave every share there
-- (trigger below); courses added are shared only when each person chooses.
CREATE FUNCTION private.manager_write_group_courses(p_group uuid, p_courses jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_item jsonb;
  v_kinds text[] := ARRAY[]::text[];
  v_ids uuid[] := ARRAY[]::uuid[];
  v_kind text;
  v_id uuid;
BEGIN
  IF p_courses IS NULL OR pg_catalog.jsonb_typeof(p_courses) <> 'array'
     OR pg_catalog.jsonb_array_length(p_courses) NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'choose_one_to_twenty_courses' USING ERRCODE = '22023';
  END IF;
  FOR v_item IN SELECT * FROM pg_catalog.jsonb_array_elements(p_courses) LOOP
    v_kind := v_item->>'root_type';
    BEGIN
      v_id := (v_item->>'root_id')::uuid;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION 'invalid_course' USING ERRCODE = '22023';
    END;
    IF v_kind IS NULL OR v_kind NOT IN ('target', 'course', 'lesson') OR v_id IS NULL
       OR NOT private.manager_item_public(v_kind, v_id) THEN
      RAISE EXCEPTION 'invalid_course' USING ERRCODE = '22023';
    END IF;
    v_kinds := v_kinds || v_kind;
    v_ids := v_ids || v_id;
  END LOOP;
  DELETE FROM private.manager_group_courses AS gc
   WHERE gc.group_id = p_group
     AND NOT EXISTS (SELECT 1 FROM unnest(v_kinds, v_ids) AS x(k, i)
                      WHERE x.k = gc.root_type AND x.i = gc.root_id);
  INSERT INTO private.manager_group_courses (group_id, root_type, root_id)
  SELECT DISTINCT p_group, x.k, x.i FROM unnest(v_kinds, v_ids) AS x(k, i)
  ON CONFLICT DO NOTHING;
  RETURN (SELECT count(*)::integer FROM private.manager_group_courses AS gc WHERE gc.group_id = p_group);
END;
$$;

CREATE FUNCTION private.manager_new_code()
RETURNS text
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT pg_catalog.translate(pg_catalog.encode(extensions.gen_random_bytes(18), 'base64'), '+/', '-_')
$$;

CREATE FUNCTION private.manager_code_hash(p_code text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT pg_catalog.encode(extensions.digest(btrim(p_code), 'sha256'), 'hex')
$$;

-- The usable staff invitation behind a code, or nothing.
CREATE FUNCTION private.manager_find_org_invite(p_code text)
RETURNS private.manager_organisation_invites
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT i.* FROM private.manager_organisation_invites AS i
   WHERE p_code IS NOT NULL AND char_length(p_code) BETWEEN 16 AND 64
     AND i.code_hash = private.manager_code_hash(p_code)
     AND i.used_at IS NULL AND i.revoked_at IS NULL AND i.expires_at > now()
$$;

-- Workplace limits (triggers; hold whatever the switches say) -----------------

-- An organisation's group: adults only (unless its kind allows minors), and
-- only its staff may help there.
CREATE FUNCTION private.manager_org_member_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_org uuid := private.manager_group_org(NEW.group_id);
BEGIN
  IF v_org IS NULL THEN
    RETURN NEW;
  END IF;
  IF private.manager_age_band(NEW.user_id) <> 'adult'
     AND NOT private.manager_organisation_allows_minors(v_org) THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF NEW.manages AND private.manager_org_role(v_org, NEW.user_id) IS NULL THEN
    RAISE EXCEPTION 'staff_only' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER manager_org_member_guard
  BEFORE INSERT OR UPDATE OF manages ON private.manager_group_members
  FOR EACH ROW EXECUTE FUNCTION private.manager_org_member_guard();

-- An organisation's group: people share chosen courses, never "everything".
CREATE FUNCTION private.manager_org_share_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.scope <> 'courses' AND private.manager_group_org(NEW.group_id) IS NOT NULL THEN
    RAISE EXCEPTION 'courses_only' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER manager_org_share_guard
  BEFORE INSERT OR UPDATE ON private.manager_shares
  FOR EACH ROW EXECUTE FUNCTION private.manager_org_share_guard();

-- ... and only courses on the group's list.
CREATE FUNCTION private.manager_org_share_course_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF private.manager_group_org(NEW.group_id) IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM private.manager_group_courses AS gc
                      WHERE gc.group_id = NEW.group_id AND gc.root_type = NEW.root_type
                        AND gc.root_id = NEW.root_id) THEN
    RAISE EXCEPTION 'course_not_in_group' USING ERRCODE = '22023';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER manager_org_share_course_guard
  BEFORE INSERT OR UPDATE ON private.manager_share_courses
  FOR EACH ROW EXECUTE FUNCTION private.manager_org_share_course_guard();

-- Suggestions in an organisation's group come from its course list.
CREATE FUNCTION private.manager_org_assignment_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF private.manager_group_org(NEW.group_id) IS NOT NULL
     AND NOT private.manager_item_in_group_courses(NEW.group_id, NEW.item_kind, NEW.item_id) THEN
    RAISE EXCEPTION 'course_not_in_group' USING ERRCODE = '22023';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER manager_org_assignment_guard
  BEFORE INSERT ON private.manager_assignments
  FOR EACH ROW EXECUTE FUNCTION private.manager_org_assignment_guard();

-- A course taken off a group's list leaves every share there at once.
CREATE FUNCTION private.manager_group_course_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM private.manager_share_courses AS sc
   WHERE sc.group_id = OLD.group_id AND sc.root_type = OLD.root_type AND sc.root_id = OLD.root_id;
  RETURN NULL;
END;
$$;
CREATE TRIGGER manager_group_course_removed
  AFTER DELETE ON private.manager_group_courses
  FOR EACH ROW EXECUTE FUNCTION private.manager_group_course_removed();

-- Deleting an organisation deletes its groups (the Phase 2 foreign key would
-- only detach them, which would lift the limits).
CREATE FUNCTION private.manager_organisation_before_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM private.manager_groups AS g WHERE g.organisation_id = OLD.id;
  RETURN OLD;
END;
$$;
CREATE TRIGGER manager_organisation_before_delete
  BEFORE DELETE ON private.manager_organisations
  FOR EACH ROW EXECUTE FUNCTION private.manager_organisation_before_delete();

-- When someone leaves the staff (or their account goes): they leave the
-- organisation's groups, ownership passes to the longest-standing manager,
-- and an organisation with no staff left is deleted with its groups.
CREATE FUNCTION private.manager_organisation_after_member_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_organisations AS o WHERE o.id = OLD.organisation_id) THEN
    RETURN NULL;
  END IF;
  DELETE FROM private.manager_group_members AS m
   USING private.manager_groups AS g
   WHERE g.id = m.group_id AND g.organisation_id = OLD.organisation_id AND m.user_id = OLD.user_id;
  IF NOT EXISTS (SELECT 1 FROM private.manager_organisation_members AS o
                  WHERE o.organisation_id = OLD.organisation_id) THEN
    DELETE FROM private.manager_organisations AS o WHERE o.id = OLD.organisation_id;
    RETURN NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.manager_organisation_members AS o
                  WHERE o.organisation_id = OLD.organisation_id AND o.role = 'owner') THEN
    UPDATE private.manager_organisation_members AS o SET role = 'owner'
     WHERE (o.organisation_id, o.user_id) = (
       SELECT x.organisation_id, x.user_id FROM private.manager_organisation_members AS x
        WHERE x.organisation_id = OLD.organisation_id
        ORDER BY x.joined_at, x.user_id LIMIT 1);
  END IF;
  RETURN NULL;
END;
$$;
CREATE TRIGGER manager_organisation_after_member_removed
  AFTER DELETE ON private.manager_organisation_members
  FOR EACH ROW EXECUTE FUNCTION private.manager_organisation_after_member_removed();

-- In an organisation's group, ownership stays with its staff: after Phase 2's
-- trigger passes it on, a learner who is not staff gives it to the
-- longest-standing staff helper there.
CREATE FUNCTION private.manager_org_group_after_member_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_org uuid := private.manager_group_org(OLD.group_id);
BEGIN
  IF v_org IS NULL THEN
    RETURN NULL;
  END IF;
  UPDATE private.manager_group_members AS m SET is_owner = false
   WHERE m.group_id = OLD.group_id AND m.is_owner
     AND private.manager_org_role(v_org, m.user_id) IS NULL;
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = OLD.group_id AND m.is_owner) THEN
    UPDATE private.manager_group_members AS m SET is_owner = true
     WHERE (m.group_id, m.user_id) = (
       SELECT x.group_id, x.user_id FROM private.manager_group_members AS x
        WHERE x.group_id = OLD.group_id AND x.manages
          AND private.manager_org_role(v_org, x.user_id) IS NOT NULL
        ORDER BY x.joined_at, x.user_id LIMIT 1);
  END IF;
  RETURN NULL;
END;
$$;
CREATE TRIGGER manager_org_group_after_member_removed
  AFTER DELETE ON private.manager_group_members
  FOR EACH ROW EXECUTE FUNCTION private.manager_org_group_after_member_removed();

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'private.people_require_group_tools()',
    'private.people_require_organisations()',
    'private.manager_organisation_allows_minors(uuid)',
    'private.manager_group_shows_questions(uuid)',
    'private.manager_group_org(uuid)',
    'private.manager_org_role(uuid, uuid)',
    'private.manager_item_in_group_courses(uuid, text, uuid)',
    'private.manager_group_courses_json(uuid)',
    'private.manager_write_group_courses(uuid, jsonb)',
    'private.manager_new_code()',
    'private.manager_code_hash(text)',
    'private.manager_find_org_invite(text)',
    'private.manager_org_member_guard()',
    'private.manager_org_share_guard()',
    'private.manager_org_share_course_guard()',
    'private.manager_org_assignment_guard()',
    'private.manager_group_course_removed()',
    'private.manager_organisation_before_delete()',
    'private.manager_organisation_after_member_removed()',
    'private.manager_org_group_after_member_removed()'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated, service_role', f);
  END LOOP;
END $$;

-- Phase 2, redefined: no questions behind a concept in an organisation's group
-- (summaries and missed concepts only, doc §2.7). Otherwise unchanged.
CREATE OR REPLACE FUNCTION public.get_manager_concept_questions(p_group uuid, p_learner uuid, p_concept uuid)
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
  IF NOT private.manager_group_shows_questions(p_group) THEN
    RETURN '[]'::jsonb;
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

-- Group tools (people.group_tools) ---------------------------------------------

-- One suggestion to every person in the group whose progress the caller can
-- see. Each copy is an ordinary suggestion for that person.
CREATE FUNCTION public.suggest_to_manager_group(
  p_group uuid, p_item_kind text, p_item_id uuid, p_note text DEFAULT NULL, p_due_on date DEFAULT NULL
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
  v_count integer;
BEGIN
  PERFORM private.people_require_group_tools();
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user AND m.manages) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF p_item_kind IS NULL OR p_item_kind NOT IN ('target', 'course', 'lesson')
     OR NOT private.manager_item_public(p_item_kind, p_item_id) THEN
    RAISE EXCEPTION 'item_not_available' USING ERRCODE = '22023';
  END IF;
  IF private.manager_group_org(p_group) IS NOT NULL
     AND NOT private.manager_item_in_group_courses(p_group, p_item_kind, p_item_id) THEN
    RAISE EXCEPTION 'course_not_in_group' USING ERRCODE = '22023';
  END IF;
  IF char_length(coalesce(v_note, '')) > 280
     OR (p_due_on IS NOT NULL AND (p_due_on < (now() AT TIME ZONE 'UTC')::date - 1
                                   OR p_due_on > (now() AT TIME ZONE 'UTC')::date + 366)) THEN
    RAISE EXCEPTION 'invalid_assignment' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_suggestions AS s
       WHERE s.group_id = p_group AND s.assigned_by = v_user) >= 20 THEN
    RAISE EXCEPTION 'too_many_suggestions' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_group_suggestions (group_id, assigned_by, item_kind, item_id, note, due_on)
  VALUES (p_group, v_user, p_item_kind, p_item_id, v_note, p_due_on)
  RETURNING id INTO v_id;
  INSERT INTO private.manager_assignments
    (group_id, learner_id, assigned_by, item_kind, item_id, note, due_on, group_suggestion_id)
  SELECT p_group, m.user_id, v_user, p_item_kind, p_item_id, v_note, p_due_on, v_id
    FROM private.manager_group_members AS m
   WHERE m.group_id = p_group AND m.user_id <> v_user
     AND private.manager_can_see(v_user, m.user_id, p_group)
     AND NOT private.people_blocked_between(v_user, m.user_id)
     AND (SELECT count(*) FROM private.manager_assignments AS a
           WHERE a.group_id = p_group AND a.learner_id = m.user_id AND a.done_at IS NULL) < 50;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count = 0 THEN
    RAISE EXCEPTION 'nobody_to_suggest' USING ERRCODE = 'P0001';
  END IF;
  RETURN pg_catalog.jsonb_build_object('suggestion_id', v_id, 'sent_to', v_count);
END;
$$;

CREATE FUNCTION public.withdraw_manager_group_suggestion(p_suggestion uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_group_tools();
  DELETE FROM private.manager_group_suggestions AS s
   WHERE s.id = p_suggestion AND s.assigned_by = v_user;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'withdrawn');
END;
$$;

-- The group view: each group suggestion here and where it stands for each
-- person the caller can still see. Name order; no totals, no ranking.
CREATE FUNCTION public.get_manager_group_suggestions(p_group uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_group_tools();
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user AND m.manages) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', s.id, 'item_kind', s.item_kind, 'item_id', s.item_id,
      'title', private.manager_item_title(s.item_kind, s.item_id),
      'note', s.note, 'due_on', s.due_on, 'created_at', s.created_at,
      'from_name', f.display_name, 'mine', s.assigned_by = v_user,
      'people', coalesce((
        SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'user_id', a.learner_id, 'display_name', l.display_name,
          'status', CASE WHEN private.manager_item_in_scope(p_group, a.learner_id, a.item_kind, a.item_id)
                         THEN private.manager_assignment_status(a.learner_id, a.item_kind, a.item_id, a.done_at)
                         ELSE 'not_shared' END)
          ORDER BY pg_catalog.lower(l.display_name), a.learner_id)
          FROM private.manager_assignments AS a
          JOIN private.manager_group_members AS l
            ON l.group_id = a.group_id AND l.user_id = a.learner_id
         WHERE a.group_suggestion_id = s.id
           AND private.manager_can_see(v_user, a.learner_id, p_group)), '[]'::jsonb))
      ORDER BY s.created_at DESC)
      FROM private.manager_group_suggestions AS s
      JOIN private.manager_group_members AS f
        ON f.group_id = s.group_id AND f.user_id = s.assigned_by
     WHERE s.group_id = p_group), '[]'::jsonb);
END;
$$;

-- Co-owners and helpers. An owner changes another member's (or their own)
-- helping and co-owner roles; the learner side stays the learner's choice.
CREATE FUNCTION public.set_manager_member_roles(
  p_group uuid, p_member uuid, p_helps boolean DEFAULT NULL, p_co_owner boolean DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_member private.manager_group_members%ROWTYPE;
  v_helps boolean;
  v_owner boolean;
  v_org uuid;
BEGIN
  PERFORM private.people_require_group_tools();
  SELECT * INTO v_member FROM private.manager_group_members AS m
   WHERE m.group_id = p_group AND m.user_id = p_member;
  IF NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                  WHERE m.group_id = p_group AND m.user_id = v_user AND m.is_owner)
     OR v_member.user_id IS NULL
     OR NOT private.manager_person_reachable(v_user, p_member, p_group) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  v_helps := coalesce(p_helps, v_member.manages);
  v_owner := coalesce(p_co_owner, v_member.is_owner);
  v_org := private.manager_group_org(p_group);
  IF ((v_helps AND NOT v_member.manages) OR (v_owner AND NOT v_member.is_owner))
     AND private.manager_age_band(p_member) <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF v_org IS NOT NULL AND (v_helps OR v_owner)
     AND private.manager_org_role(v_org, p_member) IS NULL THEN
    RAISE EXCEPTION 'staff_only' USING ERRCODE = 'P0001';
  END IF;
  IF NOT v_helps AND NOT v_member.learns THEN
    RAISE EXCEPTION 'needs_a_role' USING ERRCODE = 'P0001';
  END IF;
  IF NOT v_helps AND v_member.manages AND EXISTS (
       SELECT 1 FROM private.manager_group_members AS t
        WHERE t.group_id = p_group AND private.manager_is_guardian(p_member, t.user_id)) THEN
    RAISE EXCEPTION 'guardian_link' USING ERRCODE = 'P0001';
  END IF;
  IF NOT v_owner AND v_member.is_owner AND NOT EXISTS (
       SELECT 1 FROM private.manager_group_members AS m
        WHERE m.group_id = p_group AND m.is_owner AND m.user_id <> p_member) THEN
    RAISE EXCEPTION 'last_owner' USING ERRCODE = 'P0001';
  END IF;
  UPDATE private.manager_group_members AS m SET manages = v_helps, is_owner = v_owner
   WHERE m.group_id = p_group AND m.user_id = p_member;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, p_member, 'roles_changed');
  RETURN pg_catalog.jsonb_build_object('helps', v_helps, 'co_owner', v_owner);
END;
$$;

-- A parent lets every other current member of the group (not the teenager's
-- other parents, not anyone blocked) see their teenager, or withdraws all of
-- those approvals. Later joiners still need the parent's yes.
CREATE FUNCTION public.approve_manager_group_for_minor(p_group uuid, p_minor uuid, p_approve boolean)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_names jsonb;
BEGIN
  PERFORM private.people_require_group_tools();
  IF p_approve IS NULL OR p_minor IS NULL
     OR NOT private.manager_is_guardian(v_user, p_minor)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = v_user)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = p_minor) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF p_approve THEN
    INSERT INTO private.manager_minor_approvals (group_id, minor_id, viewer_id, approved_by)
    SELECT p_group, p_minor, m.user_id, v_user
      FROM private.manager_group_members AS m
     WHERE m.group_id = p_group AND m.user_id <> p_minor
       AND NOT private.manager_is_guardian(m.user_id, p_minor)
       AND NOT private.people_blocked_between(m.user_id, p_minor)
    ON CONFLICT (group_id, minor_id, viewer_id)
      DO UPDATE SET approved_by = EXCLUDED.approved_by, approved_at = now();
    v_names := coalesce((
      SELECT pg_catalog.jsonb_agg(m.display_name ORDER BY m.joined_at, m.user_id)
        FROM private.manager_minor_approvals AS a
        JOIN private.manager_group_members AS m ON m.group_id = a.group_id AND m.user_id = a.viewer_id
       WHERE a.group_id = p_group AND a.minor_id = p_minor), '[]'::jsonb);
  ELSE
    DELETE FROM private.manager_minor_approvals AS a
     WHERE a.group_id = p_group AND a.minor_id = p_minor;
    v_names := '[]'::jsonb;
  END IF;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, p_minor,
          CASE WHEN p_approve THEN 'minor_approved_all' ELSE 'minor_approval_withdrawn' END);
  RETURN pg_catalog.jsonb_build_object('approved', p_approve, 'names', v_names);
END;
$$;

-- Deletes a group: its memberships, sharing, suggestions and notes. Nobody's
-- own progress is touched. A group owner (group tools on) or an owner of the
-- group's organisation (organisations on).
CREATE FUNCTION public.delete_manager_group(p_group uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_tools boolean := private.site_feature_enabled('people.group_tools');
  v_orgs boolean := private.site_feature_enabled('people.organisations');
  v_org uuid := private.manager_group_org(p_group);
BEGIN
  IF NOT v_tools AND NOT v_orgs THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  IF NOT ((v_tools AND EXISTS (SELECT 1 FROM private.manager_group_members AS m
                                WHERE m.group_id = p_group AND m.user_id = v_user AND m.is_owner))
          OR (v_orgs AND v_org IS NOT NULL AND private.manager_org_role(v_org, v_user) IS NOT DISTINCT FROM 'owner')) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF v_org IS NOT NULL THEN
    INSERT INTO private.manager_organisation_events (organisation_id, actor_id, group_id, event)
    VALUES (v_org, v_user, p_group, 'group_deleted');
  END IF;
  DELETE FROM private.manager_groups AS g WHERE g.id = p_group;
  RETURN pg_catalog.jsonb_build_object('status', 'deleted');
END;
$$;

-- What People adds to each of the caller's groups: its organisation and
-- course list, and what the caller may do there.
CREATE FUNCTION public.get_my_group_details()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_tools boolean := private.site_feature_enabled('people.group_tools');
  v_orgs boolean := private.site_feature_enabled('people.organisations');
BEGIN
  IF NOT v_tools AND NOT v_orgs THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'group_id', g.id,
      'study_group', g.style = 'together',
      'organisation', CASE WHEN o.id IS NULL THEN NULL
                           ELSE pg_catalog.jsonb_build_object('id', o.id, 'name', o.name, 'kind', o.kind) END,
      'courses', CASE WHEN o.id IS NULL THEN '[]'::jsonb ELSE private.manager_group_courses_json(g.id) END,
      'i_org_owner', o.id IS NOT NULL AND private.manager_org_role(o.id, v_user) IS NOT DISTINCT FROM 'owner',
      'i_org_staff', o.id IS NOT NULL AND private.manager_org_role(o.id, v_user) IS NOT NULL,
      'can_delete', (v_tools AND me.is_owner)
                    OR (v_orgs AND o.id IS NOT NULL AND private.manager_org_role(o.id, v_user) IS NOT DISTINCT FROM 'owner'))
      ORDER BY me.joined_at, g.id)
      FROM private.manager_group_members AS me
      JOIN private.manager_groups AS g ON g.id = me.group_id
      LEFT JOIN private.manager_organisations AS o ON o.id = g.organisation_id
     WHERE me.user_id = v_user), '[]'::jsonb);
END;
$$;

-- For the join screen, whatever the Phase 3 switches say: whether the group
-- behind an invitation belongs to an organisation, and which courses it covers.
CREATE FUNCTION public.get_manager_invite_limits(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_invite private.manager_invites;
  v_group private.manager_groups%ROWTYPE;
  v_org private.manager_organisations%ROWTYPE;
BEGIN
  v_invite := private.manager_find_invite(p_code);
  IF v_invite.id IS NULL OR v_user IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'invalid');
  END IF;
  SELECT * INTO v_group FROM private.manager_groups AS g WHERE g.id = v_invite.group_id;
  IF v_group.organisation_id IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'ok', 'limited', false,
                                         'study_group', v_group.style = 'together');
  END IF;
  SELECT * INTO v_org FROM private.manager_organisations AS o WHERE o.id = v_group.organisation_id;
  RETURN pg_catalog.jsonb_build_object(
    'status', 'ok', 'limited', true, 'study_group', false,
    'organisation_name', v_org.name, 'organisation_kind', v_org.kind,
    'courses', private.manager_group_courses_json(v_group.id));
END;
$$;

-- Organisations (people.organisations) ----------------------------------------

CREATE FUNCTION public.create_organisation(
  p_name text, p_kind text, p_display_name text, p_agree_limits boolean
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
  v_org uuid;
BEGIN
  PERFORM private.people_require_organisations();
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF p_kind = 'school' THEN
    RAISE EXCEPTION 'schools_later' USING ERRCODE = 'P0001';
  END IF;
  IF p_kind IS NULL OR p_kind NOT IN ('workplace', 'volunteer', 'other')
     OR char_length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 80
     OR char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_organisation' USING ERRCODE = '22023';
  END IF;
  IF NOT coalesce(p_agree_limits, false) THEN
    RAISE EXCEPTION 'agree_limits_needed' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.manager_organisation_members AS o WHERE o.user_id = v_user) >= 10 THEN
    RAISE EXCEPTION 'too_many_organisations' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_organisations (name, kind, limits_agreed_at)
  VALUES (btrim(p_name), p_kind, now()) RETURNING id INTO v_org;
  INSERT INTO private.manager_organisation_members (organisation_id, user_id, display_name, role)
  VALUES (v_org, v_user, btrim(p_display_name), 'owner');
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (v_org, v_user, v_user, 'created');
  RETURN pg_catalog.jsonb_build_object('organisation_id', v_org);
END;
$$;

-- The caller's organisations: staff, teams with their courses and helpers,
-- and (owners) open staff invitations. Nobody's progress.
CREATE FUNCTION public.get_my_organisations()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_organisations();
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', o.id, 'name', o.name, 'kind', o.kind,
      'my_role', me.role, 'my_display_name', me.display_name,
      'staff', (SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                  'user_id', s.user_id, 'display_name', s.display_name, 'role', s.role,
                  'is_me', s.user_id = v_user)
                  ORDER BY s.joined_at, s.user_id)
                  FROM private.manager_organisation_members AS s WHERE s.organisation_id = o.id),
      'groups', coalesce((
        SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'id', g.id, 'name', g.name,
          'courses', private.manager_group_courses_json(g.id),
          'helpers', coalesce((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                         'user_id', h.user_id, 'display_name', h.display_name, 'is_owner', h.is_owner)
                         ORDER BY h.joined_at, h.user_id)
                       FROM private.manager_group_members AS h
                      WHERE h.group_id = g.id AND h.manages), '[]'::jsonb),
          'learner_count', (SELECT count(*) FROM private.manager_group_members AS l
                             WHERE l.group_id = g.id AND l.learns),
          'i_am_in', EXISTS (SELECT 1 FROM private.manager_group_members AS x
                              WHERE x.group_id = g.id AND x.user_id = v_user),
          'i_own', EXISTS (SELECT 1 FROM private.manager_group_members AS x
                            WHERE x.group_id = g.id AND x.user_id = v_user AND x.is_owner))
          ORDER BY g.created_at, g.id)
          FROM private.manager_groups AS g WHERE g.organisation_id = o.id), '[]'::jsonb),
      'open_invites', CASE WHEN me.role = 'owner' THEN coalesce((
        SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'id', i.id, 'created_at', i.created_at, 'expires_at', i.expires_at)
          ORDER BY i.created_at)
          FROM private.manager_organisation_invites AS i
         WHERE i.organisation_id = o.id AND i.used_at IS NULL AND i.revoked_at IS NULL
           AND i.expires_at > now()), '[]'::jsonb) ELSE '[]'::jsonb END)
      ORDER BY me.joined_at, o.id)
      FROM private.manager_organisation_members AS me
      JOIN private.manager_organisations AS o ON o.id = me.organisation_id
     WHERE me.user_id = v_user), '[]'::jsonb);
END;
$$;

CREATE FUNCTION public.create_organisation_invite(p_organisation uuid)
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
  PERFORM private.people_require_organisations();
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF (SELECT count(*) FROM private.manager_organisation_invites AS i
       WHERE i.organisation_id = p_organisation AND i.used_at IS NULL AND i.revoked_at IS NULL
         AND i.expires_at > now()) >= 20
     OR (SELECT count(*) FROM private.manager_organisation_members AS o
          WHERE o.organisation_id = p_organisation) >= 50 THEN
    RAISE EXCEPTION 'organisation_full' USING ERRCODE = 'P0001';
  END IF;
  v_code := private.manager_new_code();
  INSERT INTO private.manager_organisation_invites (organisation_id, created_by, code_hash, expires_at)
  VALUES (p_organisation, v_user, private.manager_code_hash(v_code), v_expires)
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('invite_id', v_id, 'code', v_code, 'expires_at', v_expires);
END;
$$;

CREATE FUNCTION public.preview_organisation_invite(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text := private.manager_age_band(v_user);
  v_invite private.manager_organisation_invites;
BEGIN
  PERFORM private.people_require_organisations();
  v_invite := private.manager_find_org_invite(p_code);
  IF v_invite.id IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'invalid');
  END IF;
  IF v_invite.created_by = v_user THEN
    RETURN pg_catalog.jsonb_build_object('status', 'own_invite');
  END IF;
  IF private.manager_org_role(v_invite.organisation_id, v_user) IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_member',
                                         'organisation_id', v_invite.organisation_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'status', 'ok',
    'organisation_name', (SELECT o.name FROM private.manager_organisations AS o
                           WHERE o.id = v_invite.organisation_id),
    'organisation_kind', (SELECT o.kind FROM private.manager_organisations AS o
                           WHERE o.id = v_invite.organisation_id),
    'inviter_name', (SELECT m.display_name FROM private.manager_organisation_members AS m
                      WHERE m.organisation_id = v_invite.organisation_id AND m.user_id = v_invite.created_by),
    'age', v_band,
    'needs', CASE WHEN v_band = 'unknown' THEN 'age' WHEN v_band <> 'adult' THEN 'adult' ELSE NULL END);
END;
$$;

CREATE FUNCTION public.accept_organisation_invite(p_code text, p_display_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_band text := private.manager_age_band(v_user);
  v_invite private.manager_organisation_invites;
BEGIN
  PERFORM private.people_require_organisations();
  v_invite := private.manager_find_org_invite(p_code);
  IF v_invite.id IS NULL THEN
    RAISE EXCEPTION 'invalid_invite' USING ERRCODE = 'P0001';
  END IF;
  PERFORM 1 FROM private.manager_organisation_invites AS i WHERE i.id = v_invite.id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM private.manager_organisation_invites AS i
              WHERE i.id = v_invite.id AND (i.used_at IS NOT NULL OR i.revoked_at IS NOT NULL)) THEN
    RAISE EXCEPTION 'invalid_invite' USING ERRCODE = 'P0001';
  END IF;
  IF v_invite.created_by = v_user THEN
    RAISE EXCEPTION 'own_invite' USING ERRCODE = 'P0001';
  END IF;
  IF private.manager_org_role(v_invite.organisation_id, v_user) IS NOT NULL THEN
    RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
  END IF;
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_answer' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_organisation_members AS o
       WHERE o.organisation_id = v_invite.organisation_id) >= 50
     OR (SELECT count(*) FROM private.manager_organisation_members AS o WHERE o.user_id = v_user) >= 10 THEN
    RAISE EXCEPTION 'organisation_full' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_organisation_members (organisation_id, user_id, display_name, role)
  VALUES (v_invite.organisation_id, v_user, btrim(p_display_name), 'manager');
  UPDATE private.manager_organisation_invites AS i SET used_by = v_user, used_at = now()
   WHERE i.id = v_invite.id;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (v_invite.organisation_id, v_user, v_user, 'joined');
  RETURN pg_catalog.jsonb_build_object('status', 'joined', 'organisation_id', v_invite.organisation_id);
END;
$$;

CREATE FUNCTION public.revoke_organisation_invite(p_invite uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_organisations();
  UPDATE private.manager_organisation_invites AS i SET revoked_at = now()
   WHERE i.id = p_invite AND i.revoked_at IS NULL AND i.used_at IS NULL
     AND (i.created_by = v_user OR private.manager_org_role(i.organisation_id, v_user) IS NOT DISTINCT FROM 'owner');
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'revoked');
END;
$$;

CREATE FUNCTION public.set_organisation_member_role(p_organisation uuid, p_member uuid, p_role text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_old text;
BEGIN
  PERFORM private.people_require_organisations();
  v_old := private.manager_org_role(p_organisation, p_member);
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner' OR v_old IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF p_role IS NULL OR p_role NOT IN ('owner', 'manager') THEN
    RAISE EXCEPTION 'invalid_role' USING ERRCODE = '22023';
  END IF;
  IF v_old = 'owner' AND p_role = 'manager' AND NOT EXISTS (
       SELECT 1 FROM private.manager_organisation_members AS o
        WHERE o.organisation_id = p_organisation AND o.role = 'owner' AND o.user_id <> p_member) THEN
    RAISE EXCEPTION 'last_owner' USING ERRCODE = 'P0001';
  END IF;
  UPDATE private.manager_organisation_members AS o SET role = p_role
   WHERE o.organisation_id = p_organisation AND o.user_id = p_member;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, p_member, 'role_changed');
  RETURN pg_catalog.jsonb_build_object('role', p_role);
END;
$$;

-- An owner hands the organisation to another staff member and becomes a
-- manager, in one step.
CREATE FUNCTION public.hand_over_organisation(p_organisation uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_organisations();
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner'
     OR p_member IS NULL OR p_member = v_user
     OR private.manager_org_role(p_organisation, p_member) IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  UPDATE private.manager_organisation_members AS o SET role = 'owner'
   WHERE o.organisation_id = p_organisation AND o.user_id = p_member;
  UPDATE private.manager_organisation_members AS o SET role = 'manager'
   WHERE o.organisation_id = p_organisation AND o.user_id = v_user;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, p_member, 'handed_over');
  RETURN pg_catalog.jsonb_build_object('status', 'handed_over');
END;
$$;

CREATE FUNCTION public.remove_organisation_member(p_organisation uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_organisations();
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner'
     OR p_member IS NULL OR p_member = v_user
     OR private.manager_org_role(p_organisation, p_member) IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, p_member, 'removed');
  DELETE FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = p_organisation AND o.user_id = p_member;
  RETURN pg_catalog.jsonb_build_object('status', 'removed');
END;
$$;

CREATE FUNCTION public.leave_organisation(p_organisation uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_role text;
BEGIN
  PERFORM private.people_require_organisations();
  v_role := private.manager_org_role(p_organisation, v_user);
  IF v_role IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF v_role = 'owner' AND NOT EXISTS (
       SELECT 1 FROM private.manager_organisation_members AS o
        WHERE o.organisation_id = p_organisation AND o.role = 'owner' AND o.user_id <> v_user) THEN
    RAISE EXCEPTION 'hand_over_first' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, v_user, 'left');
  DELETE FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = p_organisation AND o.user_id = v_user;
  RETURN pg_catalog.jsonb_build_object('status', 'left');
END;
$$;

CREATE FUNCTION public.delete_organisation(p_organisation uuid, p_confirm_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_organisations();
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.manager_organisations AS o
                  WHERE o.id = p_organisation
                    AND pg_catalog.lower(btrim(o.name)) = pg_catalog.lower(btrim(coalesce(p_confirm_name, '')))) THEN
    RAISE EXCEPTION 'name_mismatch' USING ERRCODE = '22023';
  END IF;
  DELETE FROM private.manager_organisations AS o WHERE o.id = p_organisation;
  RETURN pg_catalog.jsonb_build_object('status', 'deleted');
END;
$$;

-- A team inside the organisation: a "helping" group whose creator helps and
-- whose invited people learn, sharing only courses on its list.
CREATE FUNCTION public.create_organisation_group(
  p_organisation uuid, p_name text, p_display_name text, p_courses jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_group uuid;
BEGIN
  PERFORM private.people_require_organisations();
  IF private.manager_org_role(p_organisation, v_user) IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF char_length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 60
     OR char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_group' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_groups AS g WHERE g.organisation_id = p_organisation) >= 100 THEN
    RAISE EXCEPTION 'too_many_groups' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = v_user) >= 20 THEN
    RAISE EXCEPTION 'too_many_groups' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_groups (name, style, organisation_id)
  VALUES (btrim(p_name), 'helping', p_organisation) RETURNING id INTO v_group;
  PERFORM private.manager_write_group_courses(v_group, p_courses);
  INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns)
  VALUES (v_group, v_user, btrim(p_display_name), true, true, false);
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (v_group, v_user, v_user, 'group_created');
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, group_id, event)
  VALUES (p_organisation, v_user, v_user, v_group, 'group_created');
  RETURN pg_catalog.jsonb_build_object('group_id', v_group);
END;
$$;

CREATE FUNCTION public.set_organisation_group_courses(p_group uuid, p_courses jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_org uuid;
  v_count integer;
BEGIN
  PERFORM private.people_require_organisations();
  v_org := private.manager_group_org(p_group);
  IF v_org IS NULL OR NOT (
       private.manager_org_role(v_org, v_user) IS NOT DISTINCT FROM 'owner'
       OR (private.manager_org_role(v_org, v_user) IS NOT NULL AND EXISTS (
             SELECT 1 FROM private.manager_group_members AS m
              WHERE m.group_id = p_group AND m.user_id = v_user AND m.is_owner))) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  v_count := private.manager_write_group_courses(p_group, p_courses);
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, group_id, event)
  VALUES (v_org, v_user, p_group, 'courses_changed');
  RETURN pg_catalog.jsonb_build_object('courses', v_count);
END;
$$;

-- An owner adds a staff member to one of the organisation's teams as a helper.
CREATE FUNCTION public.add_organisation_member_to_group(p_group uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_org uuid;
BEGIN
  PERFORM private.people_require_organisations();
  v_org := private.manager_group_org(p_group);
  IF v_org IS NULL OR private.manager_org_role(v_org, v_user) IS DISTINCT FROM 'owner'
     OR private.manager_org_role(v_org, p_member) IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
              WHERE m.group_id = p_group AND m.user_id = p_member) THEN
    RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_members AS m WHERE m.group_id = p_group) >= 30
     OR (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = p_member) >= 20 THEN
    RAISE EXCEPTION 'group_full' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
  SELECT p_group, p_member, o.display_name, true, false
    FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = v_org AND o.user_id = p_member;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (p_group, v_user, p_member, 'joined');
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, group_id, event)
  VALUES (v_org, v_user, p_member, p_group, 'helper_added');
  RETURN pg_catalog.jsonb_build_object('status', 'added');
END;
$$;

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.suggest_to_manager_group(uuid, text, uuid, text, date)',
    'public.withdraw_manager_group_suggestion(uuid)',
    'public.get_manager_group_suggestions(uuid)',
    'public.set_manager_member_roles(uuid, uuid, boolean, boolean)',
    'public.approve_manager_group_for_minor(uuid, uuid, boolean)',
    'public.delete_manager_group(uuid)',
    'public.get_my_group_details()',
    'public.get_manager_invite_limits(text)',
    'public.create_organisation(text, text, text, boolean)',
    'public.get_my_organisations()',
    'public.create_organisation_invite(uuid)',
    'public.preview_organisation_invite(text)',
    'public.accept_organisation_invite(text, text)',
    'public.revoke_organisation_invite(uuid)',
    'public.set_organisation_member_role(uuid, uuid, text)',
    'public.hand_over_organisation(uuid, uuid)',
    'public.remove_organisation_member(uuid, uuid)',
    'public.leave_organisation(uuid)',
    'public.delete_organisation(uuid, text)',
    'public.create_organisation_group(uuid, text, text, jsonb)',
    'public.set_organisation_group_courses(uuid, jsonb)',
    'public.add_organisation_member_to_group(uuid, uuid)'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;
