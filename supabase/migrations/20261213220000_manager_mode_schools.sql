-- Schools, Manager mode Phase 7
-- (LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md, SC-1).
--
-- A school is a Phase 3 organisation of kind 'school'; its classes are groups it
-- holds; its owners and teachers are the organisation's staff ('owner' and
-- 'manager'); a class's courses are Phase 3's group course list.
--
-- Rules, all checked on the server:
--   * Behind the switch people.schools (default OFF), which cannot be turned
--     on, or marked release-ready, until an administrator records a lawyer's
--     review (trigger below). CI refuses a migration that records a review or
--     turns the switch on (tool/verify_feature_registry.py).
--   * Each school also needs its own signed agreement, recorded by an
--     administrator, before it can add teachers, make classes or take students.
--   * Students are registered accounts aged 13 or over. Guests, children's
--     profiles and under-13s are refused.
--   * Teachers see, for the class's courses only, when a student last studied,
--     days studied in the last 7, the class's suggestions and where each
--     stands, and concepts to revisit with the questions behind them. Never
--     answers, scores, readiness, time spent, rankings or exports.
--   * Students never see each other. Nothing reaches a school through a
--     Phase 2, 3 or 4 function: guard triggers refuse every write to a school's
--     rows that these functions did not make, and students have no Phase 2
--     share, so Phase 2 summaries return nothing for them.
--   * Leaving, removing and ending always work, switch on or off. Ending a
--     school's agreement deletes the school and every class; students keep
--     their own progress. A daily job ends lapsed agreements, drops stale
--     requests and deletes classes nobody used for 12 months.
--
-- Phase 2 and 3 functions redefined: the two hooks Phase 3 left for schools
-- (manager_organisation_allows_minors, manager_group_shows_questions) and two
-- Phase 2 helpers, each by one condition: manager_person_reachable (students
-- in a class cannot see each other) and manager_after_member_removed (it no
-- longer drops students aged 13-17 from a class when someone leaves, since the
-- school's agreement, not a parent in the group, covers them there).

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.schools', 'Schools (People in Progress)', 'Learning', 'release', false, 'experimental', false,
  'Schools with teachers and classes for students 13 and over, under a signed agreement per school; cannot be switched on until a lawyer''s review is recorded; needs people.manager_mode')
ON CONFLICT (feature_key) DO NOTHING;

-- Tables ----------------------------------------------------------------------

CREATE TABLE private.school_legal_reviews (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  recorded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reviewer text NOT NULL CHECK (char_length(btrim(reviewer)) BETWEEN 3 AND 200),
  summary text NOT NULL CHECK (char_length(btrim(summary)) BETWEEN 20 AND 4000),
  reference text NOT NULL CHECK (char_length(btrim(reference)) BETWEEN 3 AND 300),
  recorded_at timestamptz NOT NULL DEFAULT now()
);

-- One per school. recorded_at NULL: waiting for the signed agreement. The row
-- outlives the school (organisation_id set null) as the record of the contract;
-- it holds no student data.
CREATE TABLE private.school_agreements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid UNIQUE REFERENCES private.manager_organisations(id) ON DELETE SET NULL,
  school_name text NOT NULL CHECK (char_length(btrim(school_name)) BETWEEN 1 AND 80),
  school_legal_name text NOT NULL CHECK (char_length(btrim(school_legal_name)) BETWEEN 1 AND 160),
  requested_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  requested_at timestamptz NOT NULL DEFAULT now(),
  signatory_name text CHECK (signatory_name IS NULL OR char_length(btrim(signatory_name)) BETWEEN 2 AND 120),
  signatory_title text CHECK (signatory_title IS NULL OR char_length(btrim(signatory_title)) BETWEEN 2 AND 120),
  agreement_version text CHECK (agreement_version IS NULL OR char_length(btrim(agreement_version)) BETWEEN 1 AND 40),
  reference text CHECK (reference IS NULL OR char_length(btrim(reference)) BETWEEN 3 AND 300),
  recorded_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  recorded_at timestamptz,
  ends_on date,
  ended_at timestamptz,
  ended_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  end_reason text CHECK (end_reason IS NULL OR end_reason IN ('owner', 'administrator', 'end_date', 'no_agreement', 'no_staff')),
  CONSTRAINT school_agreement_recorded_whole CHECK (
    recorded_at IS NULL OR (signatory_name IS NOT NULL AND signatory_title IS NOT NULL
                            AND agreement_version IS NOT NULL AND reference IS NOT NULL))
);

-- Marks a group as a class of a school.
CREATE TABLE private.school_classes (
  group_id uuid PRIMARY KEY REFERENCES private.manager_groups(id) ON DELETE CASCADE,
  organisation_id uuid NOT NULL REFERENCES private.manager_organisations(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_active_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX school_classes_org_idx ON private.school_classes (organisation_id);

-- Teacher codes (one use, 7 days) and class codes (many students, 30 days).
CREATE TABLE private.school_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organisation_id uuid NOT NULL REFERENCES private.manager_organisations(id) ON DELETE CASCADE,
  group_id uuid REFERENCES private.school_classes(group_id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('teacher', 'student')),
  code_hash text NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  used_by uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  used_at timestamptz,
  revoked_at timestamptz,
  CONSTRAINT school_code_kind_shape CHECK ((kind = 'teacher') = (group_id IS NULL))
);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['school_legal_reviews', 'school_agreements', 'school_classes', 'school_codes'] LOOP
    EXECUTE format('ALTER TABLE private.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE private.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END $$;

-- Helpers (not callable by clients) -------------------------------------------

-- The signed-in caller with a registered account that is not a child's profile.
-- Needs no switch, so leaving and ending always work.
CREATE FUNCTION private.school_caller()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users AS u
                                    WHERE u.id = v_user AND u.is_anonymous IS FALSE)
     OR private.is_child_profile(v_user) THEN
    RAISE EXCEPTION 'account_required' USING ERRCODE = '42501';
  END IF;
  RETURN v_user;
END;
$$;

CREATE FUNCTION private.schools_review_recorded()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT EXISTS (SELECT 1 FROM private.school_legal_reviews) $$;

CREATE FUNCTION private.schools_on()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.site_feature_enabled('people.schools')
     AND private.site_feature_enabled('people.manager_mode')
     AND private.schools_review_recorded()
$$;

-- Refuses unless the switch is on and a legal review is recorded.
CREATE FUNCTION private.schools_require_on()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.schools_on() THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE FUNCTION private.school_is_school(p_org uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_organisations AS o
                  WHERE o.id = p_org AND o.kind = 'school')
$$;

-- The school a group belongs to, or NULL.
CREATE FUNCTION private.school_of_group(p_group uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT o.id FROM private.manager_groups AS g
    JOIN private.manager_organisations AS o ON o.id = g.organisation_id AND o.kind = 'school'
   WHERE g.id = p_group
$$;

-- A school whose signed agreement is recorded and has not ended.
CREATE FUNCTION private.school_agreement_active(p_org uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.school_agreements AS a
                  WHERE a.organisation_id = p_org AND a.recorded_at IS NOT NULL
                    AND a.ended_at IS NULL
                    AND (a.ends_on IS NULL OR a.ends_on >= (now() AT TIME ZONE 'UTC')::date))
     AND private.school_is_school(p_org)
$$;

CREATE FUNCTION private.school_usable(p_org uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT p_org IS NOT NULL AND private.schools_on() AND private.school_agreement_active(p_org) $$;

CREATE FUNCTION private.school_require_usable(p_org uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.schools_require_on();
  IF NOT private.school_agreement_active(p_org) THEN
    RAISE EXCEPTION 'school_not_active' USING ERRCODE = 'P0001';
  END IF;
END;
$$;

-- Phase 7 functions mark their own writes for the guard triggers below. The
-- mark is local to the transaction and cleared before each function returns.
CREATE FUNCTION private.school_mark(p_on boolean)
RETURNS void
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT pg_catalog.set_config('app.school_write', CASE WHEN p_on THEN 'on' ELSE '' END, true) $$;

CREATE FUNCTION private.school_writing()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT coalesce(pg_catalog.current_setting('app.school_write', true), '') = 'on' $$;

-- A teacher of this class: school staff who helps in it.
CREATE FUNCTION private.school_teaches(p_class uuid, p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                   JOIN private.school_classes AS c ON c.group_id = m.group_id
                  WHERE m.group_id = p_class AND m.user_id = p_user AND m.manages
                    AND private.manager_org_role(c.organisation_id, p_user) IS NOT NULL)
$$;

-- A teacher of this class or the school's owner.
CREATE FUNCTION private.school_may_view_class(p_class uuid, p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.school_teaches(p_class, p_user)
      OR EXISTS (SELECT 1 FROM private.school_classes AS c
                  WHERE c.group_id = p_class
                    AND private.manager_org_role(c.organisation_id, p_user) IS NOT DISTINCT FROM 'owner')
$$;

-- A student of this class (learns, not staff).
CREATE FUNCTION private.school_student_of(p_class uuid, p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                   JOIN private.school_classes AS c ON c.group_id = m.group_id
                  WHERE m.group_id = p_class AND m.user_id = p_user AND m.learns AND NOT m.manages
                    AND private.manager_org_role(c.organisation_id, p_user) IS NULL)
$$;

-- Concepts and content (lesson and node ids) a class's courses cover.
CREATE FUNCTION private.school_scope_concepts(p_class uuid)
RETURNS TABLE (concept_id uuid)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT lc.concept_id
    FROM private.manager_group_courses AS gc
    JOIN public.course_lessons AS cl ON gc.root_type = 'course' AND cl.course_id = gc.root_id
    JOIN public.lesson_concepts AS lc ON lc.lesson_id = cl.lesson_id
   WHERE gc.group_id = p_class
  UNION
  SELECT lc.concept_id
    FROM private.manager_group_courses AS gc
    JOIN public.lesson_concepts AS lc ON gc.root_type = 'lesson' AND lc.lesson_id = gc.root_id
   WHERE gc.group_id = p_class
  UNION
  SELECT cnc.concept_id
    FROM private.manager_group_courses AS gc
    JOIN public.target_versions AS tv ON gc.root_type = 'target' AND tv.target_id = gc.root_id
                                     AND tv.status = 'published'
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
    JOIN public.curriculum_node_concepts AS cnc ON cnc.curriculum_node_id = cn.id
   WHERE gc.group_id = p_class
$$;

CREATE FUNCTION private.school_scope_content(p_class uuid)
RETURNS TABLE (content_id text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT cl.lesson_id::text
    FROM private.manager_group_courses AS gc
    JOIN public.course_lessons AS cl ON gc.root_type = 'course' AND cl.course_id = gc.root_id
   WHERE gc.group_id = p_class
  UNION
  SELECT gc.root_id::text
    FROM private.manager_group_courses AS gc
   WHERE gc.group_id = p_class AND gc.root_type = 'lesson'
  UNION
  SELECT cn.id::text
    FROM private.manager_group_courses AS gc
    JOIN public.target_versions AS tv ON gc.root_type = 'target' AND tv.target_id = gc.root_id
                                     AND tv.status = 'published'
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
   WHERE gc.group_id = p_class
  UNION
  SELECT l.id::text
    FROM private.manager_group_courses AS gc
    JOIN public.target_versions AS tv ON gc.root_type = 'target' AND tv.target_id = gc.root_id
                                     AND tv.status = 'published'
    JOIN public.lessons AS l ON l.origin_target_version_id = tv.id
   WHERE gc.group_id = p_class
$$;

-- When a student last studied the class's courses, and on how many of the
-- last 7 days.
CREATE FUNCTION private.school_student_activity(p_class uuid, p_student uuid)
RETURNS TABLE (last_studied_at timestamptz, days_last_7 integer)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH activity AS (
    SELECT e.occurred_at AS at, (e.occurred_at AT TIME ZONE 'UTC')::date AS day
      FROM public.learning_events AS e
     WHERE e.user_id = p_student AND e.event_type = 'concept_evidence'
       AND e.metadata->>'concept_id' IN (SELECT c.concept_id::text FROM private.school_scope_concepts(p_class) AS c)
    UNION ALL
    SELECT p.updated_at, p.reporting_date_utc
      FROM public.learner_activity_progress AS p
     WHERE p.user_id = p_student
       AND p.content_id IN (SELECT c.content_id FROM private.school_scope_content(p_class) AS c)
  )
  SELECT max(a.at),
         coalesce(count(DISTINCT a.day) FILTER (WHERE a.day > (now() AT TIME ZONE 'UTC')::date - 7), 0)::integer
    FROM activity AS a
$$;

CREATE FUNCTION private.school_find_code(p_code text)
RETURNS private.school_codes
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT c.* FROM private.school_codes AS c
   WHERE p_code IS NOT NULL AND char_length(p_code) BETWEEN 16 AND 64
     AND c.code_hash = private.manager_code_hash(p_code)
     AND c.used_at IS NULL AND c.revoked_at IS NULL AND c.expires_at > now()
$$;

CREATE FUNCTION private.school_teachers_json(p_class uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'user_id', m.user_id, 'display_name', m.display_name)
           ORDER BY pg_catalog.lower(m.display_name), m.user_id), '[]'::jsonb)
    FROM private.manager_group_members AS m
   WHERE m.group_id = p_class AND private.school_teaches(p_class, m.user_id)
$$;

-- Deletes a school and every class in it, keeping the agreement record.
CREATE FUNCTION private.school_end(p_org uuid, p_by uuid, p_reason text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  UPDATE private.school_agreements AS a
     SET ended_at = coalesce(a.ended_at, now()), ended_by = coalesce(a.ended_by, p_by),
         end_reason = coalesce(a.end_reason, p_reason)
   WHERE a.organisation_id = p_org;
  DELETE FROM private.manager_organisations AS o WHERE o.id = p_org AND o.kind = 'school';
END;
$$;

-- The hooks Phase 3 left for schools ---------------------------------------------

-- Students aged 13-17 may be in a class of a school that is in use.
CREATE OR REPLACE FUNCTION private.manager_organisation_allows_minors(p_org uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT private.school_is_school(p_org) AND private.school_usable(p_org)
$$;

-- Questions behind a concept: shown outside organisations, and in a class of a
-- school in use (to its teachers, through Phase 7's functions only).
CREATE OR REPLACE FUNCTION private.manager_group_shows_questions(p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT NOT EXISTS (SELECT 1 FROM private.manager_groups AS g
                      WHERE g.id = p_group AND g.organisation_id IS NOT NULL)
      OR private.school_usable(private.school_of_group(p_group))
$$;

-- Phase 2 helpers, each changed by one condition -----------------------------------

-- In a class: a person is known to themselves; the school's staff are known to
-- everyone in it; students are known to staff only while the school is in use.
-- Elsewhere unchanged.
CREATE OR REPLACE FUNCTION private.manager_person_reachable(p_viewer uuid, p_person uuid, p_group uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH s AS (SELECT private.school_of_group(p_group) AS org)
  SELECT CASE
    WHEN (SELECT org FROM s) IS NOT NULL THEN
         p_viewer = p_person
      OR private.manager_org_role((SELECT org FROM s), p_person) IS NOT NULL
      OR (private.manager_org_role((SELECT org FROM s), p_viewer) IS NOT NULL
          AND private.school_usable((SELECT org FROM s)))
    ELSE
         p_viewer = p_person
      OR private.manager_age_band(p_person) <> 'teen'
      OR private.manager_is_guardian(p_viewer, p_person)
      OR EXISTS (SELECT 1 FROM private.manager_minor_approvals AS a
                  WHERE a.group_id = p_group AND a.minor_id = p_person
                    AND a.viewer_id = p_viewer
                    AND private.manager_is_guardian(a.approved_by, p_person))
  END
$$;

-- As Phase 2, except that a class keeps its students aged 13-17 when someone
-- leaves: the school's agreement, not a parent in the group, covers them.
CREATE OR REPLACE FUNCTION private.manager_after_member_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.manager_groups AS g WHERE g.id = OLD.group_id) THEN
    RETURN NULL;
  END IF;
  IF private.school_of_group(OLD.group_id) IS NULL THEN
    DELETE FROM private.manager_group_members AS m
     WHERE m.group_id = OLD.group_id
       AND private.manager_age_band(m.user_id) = 'teen'
       AND NOT private.manager_guardian_in_group(m.user_id, OLD.group_id);
  END IF;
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

-- Guards: nothing reaches a school except through these functions -------------------

-- Refuses a direct write to a school's rows that a Phase 7 function did not
-- make. Writes from inside other triggers (clean-up after a removal, such as
-- Phase 3 handing a school to another owner) pass: pg_trigger_depth() > 1.
CREATE FUNCTION private.school_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_org uuid;
BEGIN
  IF pg_catalog.pg_trigger_depth() > 1 OR private.school_writing() THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME = 'manager_groups' THEN
    v_org := CASE WHEN private.school_is_school(NEW.organisation_id) THEN NEW.organisation_id END;
  ELSIF TG_TABLE_NAME IN ('manager_organisation_members', 'manager_organisation_invites') THEN
    v_org := CASE WHEN private.school_is_school(NEW.organisation_id) THEN NEW.organisation_id END;
  ELSE
    v_org := private.school_of_group(NEW.group_id);
  END IF;
  IF v_org IS NOT NULL THEN
    RAISE EXCEPTION 'school_only' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

-- Never in a class: Phase 2 shares and invitations, a parent's approvals, and
-- Phase 4 replies.
CREATE FUNCTION private.school_guard_never()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF private.school_of_group(NEW.group_id) IS NOT NULL THEN
    RAISE EXCEPTION 'not_in_school_classes' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['manager_groups', 'manager_group_courses', 'manager_organisation_members',
    'manager_organisation_invites', 'manager_group_members'] LOOP
    EXECUTE format('CREATE TRIGGER school_guard BEFORE INSERT OR UPDATE ON private.%I '
                   'FOR EACH ROW EXECUTE FUNCTION private.school_guard()', t);
  END LOOP;
  -- New suggestions and notes only: a student marking one done or seen, and
  -- Phase 4's block clearing a note, still work.
  FOREACH t IN ARRAY ARRAY['manager_assignments', 'manager_notes', 'manager_group_suggestions'] LOOP
    EXECUTE format('CREATE TRIGGER school_guard BEFORE INSERT ON private.%I '
                   'FOR EACH ROW EXECUTE FUNCTION private.school_guard()', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['manager_shares', 'manager_share_courses', 'manager_invites',
    'manager_minor_approvals', 'manager_note_replies'] LOOP
    EXECUTE format('CREATE TRIGGER school_guard_never BEFORE INSERT OR UPDATE ON private.%I '
                   'FOR EACH ROW EXECUTE FUNCTION private.school_guard_never()', t);
  END LOOP;
END $$;

-- Legal review latch -------------------------------------------------------------

CREATE FUNCTION private.schools_latch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.feature_key = 'people.schools' AND (NEW.enabled OR NEW.release_ready)
     AND NOT private.schools_review_recorded() THEN
    RAISE EXCEPTION 'legal_review_required' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER schools_latch
  BEFORE INSERT OR UPDATE ON private.site_feature_controls
  FOR EACH ROW EXECUTE FUNCTION private.schools_latch();

-- An administrator records the lawyer's review; that marks the switch
-- release-ready so the owner can then turn it on in Admin, Features.
CREATE FUNCTION public.record_schools_legal_review(
  p_reviewer text, p_summary text, p_reference text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_before private.site_feature_controls;
  v_id bigint;
BEGIN
  IF v_user IS NULL OR NOT private.is_admin()
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u WHERE u.id = v_user AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE = '42501';
  END IF;
  IF p_reviewer IS NULL OR char_length(btrim(p_reviewer)) NOT BETWEEN 3 AND 200
     OR p_summary IS NULL OR char_length(btrim(p_summary)) NOT BETWEEN 20 AND 4000
     OR p_reference IS NULL OR char_length(btrim(p_reference)) NOT BETWEEN 3 AND 300 THEN
    RAISE EXCEPTION 'review_details_required' USING ERRCODE = '22023';
  END IF;
  INSERT INTO private.school_legal_reviews (recorded_by, reviewer, summary, reference)
  VALUES (v_user, btrim(p_reviewer), btrim(p_summary), btrim(p_reference))
  RETURNING id INTO v_id;

  SELECT * INTO v_before FROM private.site_feature_controls AS f
   WHERE f.feature_key = 'people.schools' FOR UPDATE;
  IF FOUND AND NOT v_before.release_ready THEN
    UPDATE private.site_feature_controls AS f
       SET release_ready = true, revision = v_before.revision + 1,
           updated_at = now(), updated_by = v_user
     WHERE f.feature_key = 'people.schools';
    INSERT INTO private.site_feature_change_audit (
      feature_key, actor_id, prior_enabled, next_enabled,
      prior_maturity, next_maturity, previous_revision, new_revision, reason)
    VALUES ('people.schools', v_user, v_before.enabled, v_before.enabled,
            v_before.maturity, v_before.maturity, v_before.revision, v_before.revision + 1,
            'Legal review recorded: ' || pg_catalog.left(btrim(p_reviewer), 150));
  END IF;
  RETURN pg_catalog.jsonb_build_object('review_id', v_id, 'release_ready', true);
END;
$$;

-- Administrator: the review, and every school request and agreement.
CREATE FUNCTION public.get_school_requests()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL OR NOT private.is_admin()
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u WHERE u.id = v_user AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'review', (SELECT pg_catalog.jsonb_build_object('reviewer', r.reviewer, 'reference', r.reference,
                                                    'recorded_at', r.recorded_at)
                 FROM private.school_legal_reviews AS r ORDER BY r.recorded_at DESC LIMIT 1),
    'switch_on', private.schools_on(),
    'schools', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', a.id, 'organisation_id', a.organisation_id,
        'school_name', a.school_name, 'school_legal_name', a.school_legal_name,
        'requested_by_name', (SELECT m.display_name FROM private.manager_organisation_members AS m
                               WHERE m.organisation_id = a.organisation_id AND m.user_id = a.requested_by),
        'requested_at', a.requested_at,
        'status', CASE WHEN a.ended_at IS NOT NULL OR a.organisation_id IS NULL THEN 'ended'
                       WHEN a.recorded_at IS NULL THEN 'waiting' ELSE 'active' END,
        'signatory_name', a.signatory_name, 'signatory_title', a.signatory_title,
        'agreement_version', a.agreement_version, 'reference', a.reference,
        'recorded_at', a.recorded_at, 'ends_on', a.ends_on, 'ended_at', a.ended_at,
        'end_reason', a.end_reason,
        'class_count', (SELECT count(*) FROM private.school_classes AS c
                         WHERE c.organisation_id = a.organisation_id))
        ORDER BY (a.ended_at IS NOT NULL OR a.organisation_id IS NULL), a.requested_at DESC)
        FROM private.school_agreements AS a), '[]'::jsonb));
END;
$$;

-- Administrator: the school's signed agreement, after the legal review.
CREATE FUNCTION public.record_school_agreement(
  p_agreement uuid, p_signatory_name text, p_signatory_title text,
  p_agreement_version text, p_reference text, p_ends_on date DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL OR NOT private.is_admin()
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u WHERE u.id = v_user AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'administrator_required' USING ERRCODE = '42501';
  END IF;
  IF NOT private.schools_review_recorded() THEN
    RAISE EXCEPTION 'legal_review_required' USING ERRCODE = '42501';
  END IF;
  IF char_length(btrim(coalesce(p_signatory_name, ''))) NOT BETWEEN 2 AND 120
     OR char_length(btrim(coalesce(p_signatory_title, ''))) NOT BETWEEN 2 AND 120
     OR char_length(btrim(coalesce(p_agreement_version, ''))) NOT BETWEEN 1 AND 40
     OR char_length(btrim(coalesce(p_reference, ''))) NOT BETWEEN 3 AND 300
     OR (p_ends_on IS NOT NULL AND p_ends_on <= (now() AT TIME ZONE 'UTC')::date) THEN
    RAISE EXCEPTION 'agreement_details_required' USING ERRCODE = '22023';
  END IF;
  UPDATE private.school_agreements AS a
     SET signatory_name = btrim(p_signatory_name), signatory_title = btrim(p_signatory_title),
         agreement_version = btrim(p_agreement_version), reference = btrim(p_reference),
         ends_on = p_ends_on, recorded_by = v_user, recorded_at = now()
   WHERE a.id = p_agreement AND a.organisation_id IS NOT NULL AND a.ended_at IS NULL
     AND a.recorded_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_waiting' USING ERRCODE = 'P0001';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'active');
END;
$$;

-- Schools ----------------------------------------------------------------------

-- A registered adult asks to set up a school. Nothing works until an
-- administrator records the school's signed agreement.
CREATE FUNCTION public.request_school(
  p_name text, p_legal_name text, p_display_name text, p_has_authority boolean
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_band text;
  v_org uuid;
  v_agreement uuid;
BEGIN
  PERFORM private.schools_require_on();
  v_band := private.manager_age_band(v_user);
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
  END IF;
  IF char_length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 80
     OR char_length(btrim(coalesce(p_legal_name, ''))) NOT BETWEEN 1 AND 160
     OR char_length(btrim(coalesce(p_display_name, ''))) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_school' USING ERRCODE = '22023';
  END IF;
  IF NOT coalesce(p_has_authority, false) THEN
    RAISE EXCEPTION 'authority_needed' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.school_agreements AS a
       WHERE a.requested_by = v_user AND a.recorded_at IS NULL AND a.ended_at IS NULL
         AND a.organisation_id IS NOT NULL) >= 3
     OR (SELECT count(*) FROM private.manager_organisation_members AS o WHERE o.user_id = v_user) >= 10 THEN
    RAISE EXCEPTION 'too_many_schools' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.school_mark(true);
  INSERT INTO private.manager_organisations (name, kind, limits_agreed_at)
  VALUES (btrim(p_name), 'school', now()) RETURNING id INTO v_org;
  INSERT INTO private.manager_organisation_members (organisation_id, user_id, display_name, role)
  VALUES (v_org, v_user, btrim(p_display_name), 'owner');
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (v_org, v_user, v_user, 'created');
  INSERT INTO private.school_agreements (organisation_id, school_name, school_legal_name, requested_by)
  VALUES (v_org, btrim(p_name), btrim(p_legal_name), v_user) RETURNING id INTO v_agreement;
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('organisation_id', v_org, 'status', 'waiting');
END;
$$;

-- Everything People shows about schools. Needs no switch, so people can always
-- see their classes, leave them, and end a school.
CREATE FUNCTION public.get_my_schools()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  RETURN pg_catalog.jsonb_build_object(
    'enabled', private.schools_on(),
    'age', private.manager_age_band(v_user),
    'schools', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', o.id, 'name', o.name, 'my_role', me.role, 'my_display_name', me.display_name,
        'status', CASE WHEN private.school_agreement_active(o.id) THEN 'active'
                       WHEN a.recorded_at IS NULL THEN 'waiting' ELSE 'ended' END,
        'usable', private.school_usable(o.id),
        'staff', CASE WHEN me.role = 'owner' THEN coalesce((
            SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
              'user_id', s.user_id, 'display_name', s.display_name, 'role', s.role,
              'is_me', s.user_id = v_user)
              ORDER BY s.joined_at, s.user_id)
              FROM private.manager_organisation_members AS s WHERE s.organisation_id = o.id), '[]'::jsonb)
          ELSE '[]'::jsonb END,
        'open_teacher_codes', CASE WHEN me.role = 'owner' THEN coalesce((
            SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
              'id', c.id, 'expires_at', c.expires_at) ORDER BY c.created_at)
              FROM private.school_codes AS c
             WHERE c.organisation_id = o.id AND c.kind = 'teacher' AND c.used_at IS NULL
               AND c.revoked_at IS NULL AND c.expires_at > now()), '[]'::jsonb)
          ELSE '[]'::jsonb END,
        'classes', coalesce((
          SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'id', g.id, 'name', g.name,
            'i_teach', private.school_teaches(g.id, v_user),
            'courses', private.manager_group_courses_json(g.id),
            'teachers', private.school_teachers_json(g.id),
            'student_count', (SELECT count(*) FROM private.manager_group_members AS m
                               WHERE m.group_id = g.id AND private.school_student_of(g.id, m.user_id)))
            ORDER BY pg_catalog.lower(g.name), g.id)
            FROM private.school_classes AS sc
            JOIN private.manager_groups AS g ON g.id = sc.group_id
           WHERE sc.organisation_id = o.id
             AND (me.role = 'owner' OR private.school_teaches(g.id, v_user))), '[]'::jsonb))
        ORDER BY me.joined_at, o.id)
        FROM private.manager_organisation_members AS me
        JOIN private.manager_organisations AS o ON o.id = me.organisation_id AND o.kind = 'school'
        LEFT JOIN private.school_agreements AS a ON a.organisation_id = o.id
       WHERE me.user_id = v_user), '[]'::jsonb),
    'classes', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', g.id, 'name', g.name, 'school_name', o.name,
        'my_display_name', me.display_name,
        'teachers', private.school_teachers_json(g.id),
        'courses', private.manager_group_courses_json(g.id))
        ORDER BY me.joined_at, g.id)
        FROM private.manager_group_members AS me
        JOIN private.school_classes AS sc ON sc.group_id = me.group_id
        JOIN private.manager_groups AS g ON g.id = sc.group_id
        JOIN private.manager_organisations AS o ON o.id = sc.organisation_id
       WHERE me.user_id = v_user AND private.school_student_of(g.id, v_user)), '[]'::jsonb));
END;
$$;

-- The owner's one-use code for a teacher to join the school.
CREATE FUNCTION public.create_school_teacher_code(p_organisation uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_code text := private.manager_new_code();
  v_expires timestamptz := now() + interval '7 days';
BEGIN
  IF private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner'
     OR NOT private.school_is_school(p_organisation) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(p_organisation);
  IF (SELECT count(*) FROM private.school_codes AS c
       WHERE c.organisation_id = p_organisation AND c.kind = 'teacher' AND c.used_at IS NULL
         AND c.revoked_at IS NULL AND c.expires_at > now()) >= 10
     OR (SELECT count(*) FROM private.manager_organisation_members AS o
          WHERE o.organisation_id = p_organisation) >= 60 THEN
    RAISE EXCEPTION 'too_many_codes' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.school_codes (organisation_id, kind, code_hash, created_by, expires_at)
  VALUES (p_organisation, 'teacher', private.manager_code_hash(v_code), v_user, v_expires);
  RETURN pg_catalog.jsonb_build_object('code', v_code, 'expires_at', v_expires);
END;
$$;

-- A teacher's code for students to join one class; many students, 30 days.
CREATE FUNCTION public.create_school_class_code(p_class uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
  v_code text := private.manager_new_code();
  v_expires timestamptz := now() + interval '30 days';
BEGIN
  IF v_org IS NULL OR NOT private.school_teaches(p_class, v_user) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  IF (SELECT count(*) FROM private.school_codes AS c
       WHERE c.group_id = p_class AND c.revoked_at IS NULL AND c.expires_at > now()) >= 5 THEN
    RAISE EXCEPTION 'too_many_codes' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.school_codes (organisation_id, group_id, kind, code_hash, created_by, expires_at)
  VALUES (v_org, p_class, 'student', private.manager_code_hash(v_code), v_user, v_expires);
  UPDATE private.school_classes AS c SET last_active_at = now() WHERE c.group_id = p_class;
  RETURN pg_catalog.jsonb_build_object('code', v_code, 'expires_at', v_expires);
END;
$$;

-- Revoking a code always works: its creator, a teacher of its class, or the owner.
CREATE FUNCTION public.revoke_school_code(p_code uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  UPDATE private.school_codes AS c SET revoked_at = now()
   WHERE c.id = p_code AND c.revoked_at IS NULL
     AND (c.created_by = v_user
          OR private.manager_org_role(c.organisation_id, v_user) IS NOT DISTINCT FROM 'owner'
          OR (c.group_id IS NOT NULL AND private.school_teaches(c.group_id, v_user)));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'revoked');
END;
$$;

-- For the join screen: what a code is for and what joining means.
CREATE FUNCTION public.preview_school_code(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_code private.school_codes;
BEGIN
  PERFORM private.schools_require_on();
  v_code := private.school_find_code(p_code);
  IF v_code.id IS NULL OR NOT private.school_agreement_active(v_code.organisation_id) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'invalid');
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'status', 'ok', 'kind', v_code.kind,
    'school_name', (SELECT o.name FROM private.manager_organisations AS o WHERE o.id = v_code.organisation_id),
    'class_name', (SELECT g.name FROM private.manager_groups AS g WHERE g.id = v_code.group_id),
    'teachers', CASE WHEN v_code.group_id IS NULL THEN '[]'::jsonb
                     ELSE private.school_teachers_json(v_code.group_id) END,
    'courses', CASE WHEN v_code.group_id IS NULL THEN '[]'::jsonb
                    ELSE private.manager_group_courses_json(v_code.group_id) END,
    'age', private.manager_age_band(v_user),
    'already_in', CASE WHEN v_code.group_id IS NULL
                       THEN private.manager_org_role(v_code.organisation_id, v_user) IS NOT NULL
                       ELSE EXISTS (SELECT 1 FROM private.manager_group_members AS m
                                     WHERE m.group_id = v_code.group_id AND m.user_id = v_user) END);
END;
$$;

-- Joining with a code: a teacher joins the school's staff; a student aged 13
-- or over joins the class. Joining a class is the student's consent to the
-- class summary in plan section 6; leaving ends it.
CREATE FUNCTION public.join_school(p_code text, p_display_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_code private.school_codes;
  v_band text := private.manager_age_band(v_user);
  v_name text := btrim(coalesce(p_display_name, ''));
BEGIN
  PERFORM private.schools_require_on();
  v_code := private.school_find_code(p_code);
  IF v_code.id IS NULL OR NOT private.school_agreement_active(v_code.organisation_id) THEN
    RAISE EXCEPTION 'invalid_code' USING ERRCODE = 'P0001';
  END IF;
  IF char_length(v_name) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'invalid_name' USING ERRCODE = '22023';
  END IF;
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  END IF;
  IF v_band = 'too_young' THEN
    RAISE EXCEPTION 'too_young' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.school_mark(true);
  IF v_code.kind = 'teacher' THEN
    IF v_band <> 'adult' THEN
      RAISE EXCEPTION 'adults_only' USING ERRCODE = 'P0001';
    END IF;
    IF private.manager_org_role(v_code.organisation_id, v_user) IS NOT NULL THEN
      RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
    END IF;
    IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
                 JOIN private.school_classes AS c ON c.group_id = m.group_id
                WHERE c.organisation_id = v_code.organisation_id AND m.user_id = v_user) THEN
      RAISE EXCEPTION 'student_here' USING ERRCODE = 'P0001';
    END IF;
    UPDATE private.school_codes AS c SET used_by = v_user, used_at = now() WHERE c.id = v_code.id;
    INSERT INTO private.manager_organisation_members (organisation_id, user_id, display_name, role)
    VALUES (v_code.organisation_id, v_user, v_name, 'manager');
    INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
    VALUES (v_code.organisation_id, v_user, v_user, 'joined');
  ELSE
    IF private.manager_org_role(v_code.organisation_id, v_user) IS NOT NULL THEN
      RAISE EXCEPTION 'staff_here' USING ERRCODE = 'P0001';
    END IF;
    IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
                WHERE m.group_id = v_code.group_id AND m.user_id = v_user) THEN
      RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
    END IF;
    IF (SELECT count(*) FROM private.manager_group_members AS m
         WHERE m.group_id = v_code.group_id AND m.learns) >= 40 THEN
      RAISE EXCEPTION 'class_full' USING ERRCODE = 'P0001';
    END IF;
    IF (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = v_user) >= 20 THEN
      RAISE EXCEPTION 'too_many_groups' USING ERRCODE = 'P0001';
    END IF;
    INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
    VALUES (v_code.group_id, v_user, v_name, false, true);
    INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
    VALUES (v_code.group_id, v_user, v_user, 'joined');
    UPDATE private.school_classes AS c SET last_active_at = now() WHERE c.group_id = v_code.group_id;
  END IF;
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('status', 'joined', 'kind', v_code.kind,
                                       'organisation_id', v_code.organisation_id,
                                       'class_id', v_code.group_id);
END;
$$;

-- The owner hands the school to a teacher and becomes a teacher.
CREATE FUNCTION public.hand_over_school(p_organisation uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  IF NOT private.school_is_school(p_organisation)
     OR private.manager_org_role(p_organisation, v_user) IS DISTINCT FROM 'owner'
     OR private.manager_org_role(p_organisation, p_member) IS DISTINCT FROM 'manager'
     OR private.manager_age_band(p_member) <> 'adult' THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_mark(true);
  UPDATE private.manager_organisation_members AS o SET role = 'owner'
   WHERE o.organisation_id = p_organisation AND o.user_id = p_member;
  UPDATE private.manager_organisation_members AS o SET role = 'manager'
   WHERE o.organisation_id = p_organisation AND o.user_id = v_user;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, p_member, 'handed_over');
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('status', 'handed_over');
END;
$$;

-- The owner removes a teacher, or a teacher leaves. Always works. A school left
-- without staff is deleted with its classes (Phase 3's trigger), and its
-- agreement is marked ended.
CREATE FUNCTION public.remove_school_staff(p_organisation uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  IF NOT private.school_is_school(p_organisation)
     OR private.manager_org_role(p_organisation, p_member) IS NULL
     OR NOT (p_member = v_user
             OR private.manager_org_role(p_organisation, v_user) IS NOT DISTINCT FROM 'owner') THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.manager_organisation_members AS o
                  WHERE o.organisation_id = p_organisation AND o.user_id <> p_member) THEN
    PERFORM private.school_end(p_organisation, v_user, 'no_staff');
    RETURN pg_catalog.jsonb_build_object('status', 'school_ended');
  END IF;
  DELETE FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = p_organisation AND o.user_id = p_member;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, event)
  VALUES (p_organisation, v_user, p_member, CASE WHEN p_member = v_user THEN 'left' ELSE 'removed' END);
  RETURN pg_catalog.jsonb_build_object('status', 'removed');
END;
$$;

-- The owner, or an administrator, ends the school's agreement: the school and
-- every class in it are deleted. Students keep their own progress.
CREATE FUNCTION public.end_school_agreement(p_organisation uuid, p_confirm text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_admin boolean := private.is_admin();
BEGIN
  IF NOT private.school_is_school(p_organisation)
     OR NOT (v_admin OR private.manager_org_role(p_organisation, v_user) IS NOT DISTINCT FROM 'owner') THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF btrim(coalesce(p_confirm, '')) <> 'END' THEN
    RAISE EXCEPTION 'confirmation_required' USING ERRCODE = '22023';
  END IF;
  PERFORM private.school_end(p_organisation, v_user,
    CASE WHEN private.manager_org_role(p_organisation, v_user) IS NOT DISTINCT FROM 'owner'
         THEN 'owner' ELSE 'administrator' END);
  RETURN pg_catalog.jsonb_build_object('status', 'ended');
END;
$$;

-- Classes -----------------------------------------------------------------------

CREATE FUNCTION public.create_school_class(p_organisation uuid, p_name text, p_courses jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_group uuid;
  v_name text;
BEGIN
  SELECT o.display_name INTO v_name FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = p_organisation AND o.user_id = v_user;
  IF v_name IS NULL OR NOT private.school_is_school(p_organisation) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(p_organisation);
  IF char_length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 60 THEN
    RAISE EXCEPTION 'invalid_class' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.school_classes AS c WHERE c.organisation_id = p_organisation) >= 50
     OR (SELECT count(*) FROM private.manager_group_members AS m WHERE m.user_id = v_user) >= 20 THEN
    RAISE EXCEPTION 'too_many_classes' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.school_mark(true);
  INSERT INTO private.manager_groups (name, style, organisation_id)
  VALUES (btrim(p_name), 'helping', p_organisation) RETURNING id INTO v_group;
  INSERT INTO private.school_classes (group_id, organisation_id) VALUES (v_group, p_organisation);
  PERFORM private.manager_write_group_courses(v_group, p_courses);
  INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns)
  VALUES (v_group, v_user, v_name, true, true, false);
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  VALUES (v_group, v_user, v_user, 'group_created');
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, group_id, event)
  VALUES (p_organisation, v_user, v_user, v_group, 'group_created');
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('class_id', v_group);
END;
$$;

CREATE FUNCTION public.set_school_class_courses(p_class uuid, p_courses jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
  v_count integer;
BEGIN
  IF v_org IS NULL OR NOT private.school_teaches(p_class, v_user) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  PERFORM private.school_mark(true);
  v_count := private.manager_write_group_courses(p_class, p_courses);
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, group_id, event)
  VALUES (v_org, v_user, p_class, 'courses_changed');
  UPDATE private.school_classes AS c SET last_active_at = now() WHERE c.group_id = p_class;
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('courses', v_count);
END;
$$;

-- A teacher of the class, or the owner, adds another of the school's staff as a
-- teacher of the class (up to 5).
CREATE FUNCTION public.add_school_class_teacher(p_class uuid, p_member uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
BEGIN
  IF v_org IS NULL OR NOT private.school_may_view_class(p_class, v_user)
     OR private.manager_org_role(v_org, p_member) IS NULL THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  IF EXISTS (SELECT 1 FROM private.manager_group_members AS m
              WHERE m.group_id = p_class AND m.user_id = p_member) THEN
    RAISE EXCEPTION 'already_member' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.manager_group_members AS m
       WHERE m.group_id = p_class AND m.manages) >= 5 THEN
    RAISE EXCEPTION 'class_full' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.school_mark(true);
  INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns)
  SELECT p_class, p_member, o.display_name,
         NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                      WHERE m.group_id = p_class AND m.is_owner), true, false
    FROM private.manager_organisation_members AS o
   WHERE o.organisation_id = v_org AND o.user_id = p_member;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, subject_id, group_id, event)
  VALUES (v_org, v_user, p_member, p_class, 'helper_added');
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('status', 'added');
END;
$$;

-- Deleting a class always works: a teacher of it or the owner.
CREATE FUNCTION public.delete_school_class(p_class uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
BEGIN
  IF v_org IS NULL OR NOT private.school_may_view_class(p_class, v_user) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  DELETE FROM private.manager_groups AS g WHERE g.id = p_class;
  INSERT INTO private.manager_organisation_events (organisation_id, actor_id, group_id, event)
  VALUES (v_org, v_user, p_class, 'group_deleted');
  RETURN pg_catalog.jsonb_build_object('status', 'deleted');
END;
$$;

-- A student leaves a class. Always works. Their class rows go; their own
-- progress stays.
CREATE FUNCTION public.leave_school_class(p_class uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  IF NOT private.school_student_of(p_class, v_user) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  DELETE FROM private.manager_group_members AS m WHERE m.group_id = p_class AND m.user_id = v_user;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  SELECT p_class, v_user, v_user, 'left'
   WHERE EXISTS (SELECT 1 FROM private.manager_groups AS g WHERE g.id = p_class);
  RETURN pg_catalog.jsonb_build_object('status', 'left');
END;
$$;

-- A teacher of the class, or the owner, removes a student. Always works.
CREATE FUNCTION public.remove_school_student(p_class uuid, p_student uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
BEGIN
  IF NOT private.school_may_view_class(p_class, v_user)
     OR NOT private.school_student_of(p_class, p_student) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  DELETE FROM private.manager_group_members AS m WHERE m.group_id = p_class AND m.user_id = p_student;
  INSERT INTO private.manager_events (group_id, actor_id, subject_id, event)
  SELECT p_class, v_user, p_student, 'removed'
   WHERE EXISTS (SELECT 1 FROM private.manager_groups AS g WHERE g.id = p_class);
  RETURN pg_catalog.jsonb_build_object('status', 'removed');
END;
$$;

-- The class list for a teacher of it (or the owner): students in name order
-- with when they last studied the class's courses and how many of the class's
-- suggestions they have done. No scores, no ranking.
CREATE FUNCTION public.get_school_class(p_class uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
BEGIN
  IF v_org IS NULL OR NOT private.school_may_view_class(p_class, v_user) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  RETURN pg_catalog.jsonb_build_object(
    'id', p_class,
    'name', (SELECT g.name FROM private.manager_groups AS g WHERE g.id = p_class),
    'school_id', v_org,
    'school_name', (SELECT o.name FROM private.manager_organisations AS o WHERE o.id = v_org),
    'i_teach', private.school_teaches(p_class, v_user),
    'courses', private.manager_group_courses_json(p_class),
    'teachers', private.school_teachers_json(p_class),
    'other_staff', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'user_id', s.user_id, 'display_name', s.display_name) ORDER BY pg_catalog.lower(s.display_name))
        FROM private.manager_organisation_members AS s
       WHERE s.organisation_id = v_org
         AND NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                          WHERE m.group_id = p_class AND m.user_id = s.user_id)), '[]'::jsonb),
    'open_codes', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', c.id, 'expires_at', c.expires_at)
             ORDER BY c.created_at)
        FROM private.school_codes AS c
       WHERE c.group_id = p_class AND c.revoked_at IS NULL AND c.expires_at > now()), '[]'::jsonb),
    'students', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'user_id', m.user_id, 'display_name', m.display_name,
        'last_studied_at', act.last_studied_at,
        'suggestions_done', (SELECT count(*) FROM private.manager_assignments AS a
                              WHERE a.group_id = p_class AND a.learner_id = m.user_id
                                AND private.manager_assignment_status(m.user_id, a.item_kind, a.item_id, a.done_at) = 'done'),
        'suggestions', (SELECT count(*) FROM private.manager_assignments AS a
                         WHERE a.group_id = p_class AND a.learner_id = m.user_id))
        ORDER BY pg_catalog.lower(m.display_name), m.user_id)
        FROM private.manager_group_members AS m
        CROSS JOIN LATERAL private.school_student_activity(p_class, m.user_id) AS act
       WHERE m.group_id = p_class AND private.school_student_of(p_class, m.user_id)), '[]'::jsonb));
END;
$$;

-- One student, for a teacher of the class (or the owner), for the class's
-- courses only: activity, the class's suggestions, concepts to revisit, notes.
CREATE FUNCTION public.get_school_student_summary(p_class uuid, p_student uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
  v_last timestamptz;
  v_days integer;
BEGIN
  IF v_org IS NULL OR NOT private.school_may_view_class(p_class, v_user)
     OR NOT private.school_student_of(p_class, p_student) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  SELECT a.last_studied_at, a.days_last_7 INTO v_last, v_days
    FROM private.school_student_activity(p_class, p_student) AS a;
  RETURN pg_catalog.jsonb_build_object(
    'display_name', (SELECT m.display_name FROM private.manager_group_members AS m
                      WHERE m.group_id = p_class AND m.user_id = p_student),
    'class_name', (SELECT g.name FROM private.manager_groups AS g WHERE g.id = p_class),
    'courses', private.manager_group_courses_json(p_class),
    'activity', pg_catalog.jsonb_build_object('last_studied_at', v_last, 'days_last_7', coalesce(v_days, 0)),
    'suggestions', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', a.id, 'item_kind', a.item_kind, 'item_id', a.item_id,
        'title', private.manager_item_title(a.item_kind, a.item_id),
        'note', a.note, 'due_on', a.due_on, 'created_at', a.created_at,
        'from_name', f.display_name, 'mine', a.assigned_by = v_user,
        'status', private.manager_assignment_status(p_student, a.item_kind, a.item_id, a.done_at))
        ORDER BY a.created_at DESC)
        FROM private.manager_assignments AS a
        JOIN private.manager_group_members AS f ON f.group_id = a.group_id AND f.user_id = a.assigned_by
       WHERE a.group_id = p_class AND a.learner_id = p_student), '[]'::jsonb),
    'missed_concepts', coalesce((
      SELECT pg_catalog.jsonb_agg(x.c ORDER BY x.at DESC NULLS LAST)
        FROM (SELECT s.last_evidence_at AS at, pg_catalog.jsonb_build_object(
                'concept_id', s.concept_id, 'name', k.name, 'last_seen_at', s.last_evidence_at,
                'missed_last_30_days', (
                  SELECT count(*) FROM public.learning_events AS e
                   WHERE e.user_id = p_student AND e.event_type = 'concept_evidence'
                     AND e.metadata->>'concept_id' = s.concept_id::text
                     AND e.score < 0.5 AND e.occurred_at > now() - interval '30 days')) AS c
                FROM public.user_concept_state AS s
                JOIN public.knowledge_concepts AS k ON k.id = s.concept_id
               WHERE s.user_id = p_student AND s.retrieval_band = 'needs_reinforcement'
                 AND s.concept_id IN (SELECT c.concept_id FROM private.school_scope_concepts(p_class) AS c)
               ORDER BY s.last_evidence_at DESC NULLS LAST LIMIT 8) AS x), '[]'::jsonb),
    'shows_questions', private.manager_group_shows_questions(p_class),
    'notes', coalesce((
      SELECT pg_catalog.jsonb_agg(x.n ORDER BY x.created_at DESC)
        FROM (SELECT n.created_at, pg_catalog.jsonb_build_object(
                'id', n.id, 'from_name', a.display_name, 'mine', n.author_id = v_user,
                'body', n.body, 'created_at', n.created_at, 'seen', n.seen_at IS NOT NULL) AS n
                FROM private.manager_notes AS n
                JOIN private.manager_group_members AS a
                  ON a.group_id = n.group_id AND a.user_id = n.author_id
               WHERE n.group_id = p_class AND n.learner_id = p_student
               ORDER BY n.created_at DESC LIMIT 20) AS x), '[]'::jsonb));
END;
$$;

-- Up to five question texts behind a concept the student recently missed, in
-- the class's courses. Never the student's answer; exam-bank items left out.
CREATE FUNCTION public.get_school_student_concept_questions(p_class uuid, p_student uuid, p_concept uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
BEGIN
  IF v_org IS NULL OR NOT private.school_may_view_class(p_class, v_user)
     OR NOT private.school_student_of(p_class, p_student) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  IF NOT private.manager_group_shows_questions(p_class) OR p_concept IS NULL
     OR NOT EXISTS (SELECT 1 FROM private.school_scope_concepts(p_class) AS c WHERE c.concept_id = p_concept) THEN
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
                       AND qu.user_id IS DISTINCT FROM p_student
                      LEFT JOIN public.flashcards AS fc
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND fc.id::text = e.item_id
                       AND fc.user_id IS DISTINCT FROM p_student
                      LEFT JOIN public.terms AS te
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND te.id::text = e.item_id
                       AND te.user_id IS DISTINCT FROM p_student
                     WHERE e.user_id = p_student AND e.event_type = 'concept_evidence'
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

-- A teacher suggests one of the class's courses or lessons to one student, or to
-- every student in the class. Never leads Learn (only a parent's does).
CREATE FUNCTION public.suggest_to_school_class(
  p_class uuid, p_student uuid, p_item_kind text, p_item_id uuid,
  p_note text DEFAULT NULL, p_due_on date DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_suggestion uuid;
  v_count integer;
BEGIN
  IF v_org IS NULL OR NOT private.school_teaches(p_class, v_user)
     OR (p_student IS NOT NULL AND NOT private.school_student_of(p_class, p_student)) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  IF p_item_kind IS NULL OR p_item_kind NOT IN ('target', 'course', 'lesson')
     OR NOT private.manager_item_public(p_item_kind, p_item_id) THEN
    RAISE EXCEPTION 'item_not_available' USING ERRCODE = '22023';
  END IF;
  IF NOT private.manager_item_in_group_courses(p_class, p_item_kind, p_item_id) THEN
    RAISE EXCEPTION 'course_not_in_group' USING ERRCODE = '22023';
  END IF;
  IF char_length(coalesce(v_note, '')) > 280
     OR (p_due_on IS NOT NULL AND (p_due_on < (now() AT TIME ZONE 'UTC')::date - 1
                                   OR p_due_on > (now() AT TIME ZONE 'UTC')::date + 366)) THEN
    RAISE EXCEPTION 'invalid_assignment' USING ERRCODE = '22023';
  END IF;
  PERFORM private.school_mark(true);
  IF p_student IS NULL THEN
    IF (SELECT count(*) FROM private.manager_group_suggestions AS s
         WHERE s.group_id = p_class AND s.assigned_by = v_user) >= 50 THEN
      RAISE EXCEPTION 'too_many_suggestions' USING ERRCODE = 'P0001';
    END IF;
    INSERT INTO private.manager_group_suggestions (group_id, assigned_by, item_kind, item_id, note, due_on)
    VALUES (p_class, v_user, p_item_kind, p_item_id, v_note, p_due_on)
    RETURNING id INTO v_suggestion;
  END IF;
  INSERT INTO private.manager_assignments
    (group_id, learner_id, assigned_by, item_kind, item_id, note, due_on, group_suggestion_id)
  SELECT p_class, m.user_id, v_user, p_item_kind, p_item_id, v_note, p_due_on, v_suggestion
    FROM private.manager_group_members AS m
   WHERE m.group_id = p_class AND private.school_student_of(p_class, m.user_id)
     AND (p_student IS NULL OR m.user_id = p_student)
     AND NOT private.people_blocked_between(v_user, m.user_id)
     AND (SELECT count(*) FROM private.manager_assignments AS a
           WHERE a.group_id = p_class AND a.learner_id = m.user_id AND a.done_at IS NULL) < 50;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count = 0 THEN
    RAISE EXCEPTION 'nobody_to_suggest' USING ERRCODE = 'P0001';
  END IF;
  UPDATE private.school_classes AS c SET last_active_at = now() WHERE c.group_id = p_class;
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('sent_to', v_count);
END;
$$;

-- A teacher's short note to one student.
CREATE FUNCTION public.add_school_note(p_class uuid, p_student uuid, p_body text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.school_caller();
  v_org uuid := private.school_of_group(p_class);
  v_id uuid;
BEGIN
  IF v_org IS NULL OR NOT private.school_teaches(p_class, v_user)
     OR NOT private.school_student_of(p_class, p_student) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.school_require_usable(v_org);
  IF char_length(btrim(coalesce(p_body, ''))) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'invalid_note' USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM private.manager_notes AS n
       WHERE n.group_id = p_class AND n.learner_id = p_student
         AND n.created_at > now() - interval '30 days') >= 100 THEN
    RAISE EXCEPTION 'too_many_notes' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.school_mark(true);
  INSERT INTO private.manager_notes (group_id, learner_id, author_id, body)
  VALUES (p_class, p_student, v_user, btrim(p_body)) RETURNING id INTO v_id;
  UPDATE private.school_classes AS c SET last_active_at = now() WHERE c.group_id = p_class;
  PERFORM private.school_mark(false);
  RETURN pg_catalog.jsonb_build_object('note_id', v_id);
END;
$$;

-- Retention ------------------------------------------------------------------------

-- Daily: end agreements past their end date, drop requests with no agreement
-- after 90 days, and delete classes nobody used for 12 months. Runs whether or
-- not the switch is on; with no schools it does nothing.
CREATE FUNCTION private.run_school_retention()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_org uuid;
  v_count integer := 0;
  v_classes integer;
BEGIN
  FOR v_org IN
    SELECT a.organisation_id FROM private.school_agreements AS a
     WHERE a.organisation_id IS NOT NULL AND a.ended_at IS NULL
       AND a.recorded_at IS NOT NULL AND a.ends_on < (now() AT TIME ZONE 'UTC')::date
  LOOP
    PERFORM private.school_end(v_org, NULL, 'end_date');
    v_count := v_count + 1;
  END LOOP;
  FOR v_org IN
    SELECT a.organisation_id FROM private.school_agreements AS a
     WHERE a.organisation_id IS NOT NULL AND a.ended_at IS NULL
       AND a.recorded_at IS NULL AND a.requested_at < now() - interval '90 days'
  LOOP
    PERFORM private.school_end(v_org, NULL, 'no_agreement');
    v_count := v_count + 1;
  END LOOP;
  WITH stale AS (
    SELECT c.group_id FROM private.school_classes AS c
     WHERE c.last_active_at < now() - interval '12 months'
       AND NOT EXISTS (
         SELECT 1 FROM private.manager_group_members AS m
          CROSS JOIN LATERAL private.school_student_activity(c.group_id, m.user_id) AS act
          WHERE m.group_id = c.group_id AND m.learns
            AND act.last_studied_at > now() - interval '12 months')
  ), gone AS (
    DELETE FROM private.manager_groups AS g USING stale WHERE g.id = stale.group_id RETURNING 1
  )
  SELECT count(*) INTO v_classes FROM gone;
  RETURN v_count + v_classes;
END;
$$;

-- Ending a school through any path (Phase 3's delete_organisation, or its last
-- staff member leaving) marks its agreement ended.
CREATE FUNCTION private.school_before_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.kind = 'school' THEN
    UPDATE private.school_agreements AS a
       SET ended_at = coalesce(a.ended_at, now()), end_reason = coalesce(a.end_reason, 'no_staff')
     WHERE a.organisation_id = OLD.id;
  END IF;
  RETURN OLD;
END;
$$;
CREATE TRIGGER school_before_delete
  BEFORE DELETE ON private.manager_organisations
  FOR EACH ROW EXECUTE FUNCTION private.school_before_delete();

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule('school-retention', '50 5 * * *', 'SELECT private.run_school_retention()');
  ELSE
    RAISE NOTICE 'pg_cron is not enabled: the school clean-up is not scheduled';
  END IF;
END;
$$;

-- Privileges ----------------------------------------------------------------------

REVOKE ALL ON FUNCTION
  private.school_caller(), private.schools_review_recorded(), private.schools_on(),
  private.schools_require_on(), private.school_is_school(uuid), private.school_of_group(uuid),
  private.school_agreement_active(uuid), private.school_usable(uuid), private.school_require_usable(uuid),
  private.school_mark(boolean), private.school_writing(), private.school_teaches(uuid, uuid),
  private.school_may_view_class(uuid, uuid), private.school_student_of(uuid, uuid),
  private.school_scope_concepts(uuid), private.school_scope_content(uuid),
  private.school_student_activity(uuid, uuid), private.school_find_code(text),
  private.school_teachers_json(uuid), private.school_end(uuid, uuid, text),
  private.school_guard(), private.school_guard_never(), private.schools_latch(),
  private.run_school_retention(), private.school_before_delete()
  FROM PUBLIC, anon, authenticated, service_role;

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.record_schools_legal_review(text, text, text)',
    'public.get_school_requests()',
    'public.record_school_agreement(uuid, text, text, text, text, date)',
    'public.request_school(text, text, text, boolean)',
    'public.get_my_schools()',
    'public.create_school_teacher_code(uuid)',
    'public.create_school_class_code(uuid)',
    'public.revoke_school_code(uuid)',
    'public.preview_school_code(text)',
    'public.join_school(text, text)',
    'public.hand_over_school(uuid, uuid)',
    'public.remove_school_staff(uuid, uuid)',
    'public.end_school_agreement(uuid, text)',
    'public.create_school_class(uuid, text, jsonb)',
    'public.set_school_class_courses(uuid, jsonb)',
    'public.add_school_class_teacher(uuid, uuid)',
    'public.delete_school_class(uuid)',
    'public.leave_school_class(uuid)',
    'public.remove_school_student(uuid, uuid)',
    'public.get_school_class(uuid)',
    'public.get_school_student_summary(uuid, uuid)',
    'public.get_school_student_concept_questions(uuid, uuid, uuid)',
    'public.suggest_to_school_class(uuid, uuid, text, uuid, text, date)',
    'public.add_school_note(uuid, uuid, text)'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;
