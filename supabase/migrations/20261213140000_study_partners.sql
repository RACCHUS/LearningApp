-- Manager mode Phase 8, study partners, server side
-- (LEARNINGAPP_MANAGER_MODE_STUDY_PARTNERS_PLAN_V1_0_2026-12-07.md, SP-1).
-- An adult who asks for a study partner on a goal or course is suggested one
-- other adult who asked for the same one. Both say yes before anything is
-- shown beyond a first name and the course; then each sees how many of the
-- last 7 days the other studied that course, and can send a fixed cheer.
--
-- Rules, all checked on the server on every call:
--   * Behind the switch people.study_partners (default OFF) and, through
--     private.manager_require_caller(), people.manager_mode. Signed-in,
--     non-guest accounts only.
--   * Adults only (stated age, 18 or over), both sides. Anyone else gets
--     {"available": false} from the read and a refusal from every write, and
--     is never suggested. The stated age cannot change while the person has
--     any study-partner row; restating as under 13 deletes them all.
--   * Strictly opt-in per goal or course; at most 3 at a time; one partner per
--     course. No list of who is looking, no count.
--   * No contact details and no messages: a first name of letters only, and
--     four fixed cheers. Nothing returns the other person's account id.
--   * Leaving, declining, stopping and account deletion delete the pairing and
--     its cheers. Only an ids-only "not again" row stays, so the two are never
--     suggested to each other again; it goes with either account.
--   * No analytics, no notifications, no email, no AI: database rows only.
-- Report and block come from Manager mode Phase 4 in SP-2; the switch is not
-- turned on before they are live.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.study_partners', 'Study partners (People in Progress)', 'Learning', 'release', false, 'experimental', false,
  'Adults who ask for a study partner on the same goal or course are suggested to each other; first name, course and days studied only; no messages; needs people.manager_mode')
ON CONFLICT (feature_key) DO NOTHING;

-- Tables ----------------------------------------------------------------------

CREATE TABLE private.partner_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  first_name text NOT NULL CHECK (char_length(first_name) BETWEEN 1 AND 20),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE private.partner_requests (
  user_id uuid NOT NULL REFERENCES private.partner_profiles(user_id) ON DELETE CASCADE,
  root_type text NOT NULL CHECK (root_type IN ('target', 'course')),
  root_id uuid NOT NULL,
  requested_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (user_id, root_type, root_id)
);
CREATE INDEX partner_requests_course_idx ON private.partner_requests (root_type, root_id, requested_at);

CREATE TABLE private.partner_pairings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  root_type text NOT NULL CHECK (root_type IN ('target', 'course')),
  root_id uuid NOT NULL,
  user_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  a_accepted_at timestamptz,
  b_accepted_at timestamptz,
  proposed_at timestamptz NOT NULL DEFAULT now(),
  started_at timestamptz,
  CONSTRAINT partner_pairing_order CHECK (user_a < user_b),
  CONSTRAINT partner_pairing_started CHECK (
    started_at IS NULL OR (a_accepted_at IS NOT NULL AND b_accepted_at IS NOT NULL))
);
CREATE INDEX partner_pairings_a_idx ON private.partner_pairings (user_a, root_type, root_id);
CREATE INDEX partner_pairings_b_idx ON private.partner_pairings (user_b, root_type, root_id);

CREATE TABLE private.partner_cheers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pairing_id uuid NOT NULL REFERENCES private.partner_pairings(id) ON DELETE CASCADE,
  from_user uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('good_luck', 'studied_today', 'well_done', 'keep_going')),
  created_at timestamptz NOT NULL DEFAULT now(),
  seen_at timestamptz
);
CREATE INDEX partner_cheers_pairing_idx ON private.partner_cheers (pairing_id, created_at DESC);

-- Two people who are not suggested to each other again. Ids only.
CREATE TABLE private.partner_not_again (
  user_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ended_by uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (reason IN ('declined', 'left', 'stopped', 'lapsed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_a, user_b),
  CONSTRAINT partner_not_again_order CHECK (user_a < user_b)
);
CREATE INDEX partner_not_again_b_idx ON private.partner_not_again (user_b);
CREATE INDEX partner_not_again_ended_by_idx ON private.partner_not_again (ended_by, created_at);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['partner_profiles', 'partner_requests', 'partner_pairings',
    'partner_cheers', 'partner_not_again'] LOOP
    EXECUTE format('ALTER TABLE private.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE private.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END $$;

-- Helpers (not callable by clients) -------------------------------------------

-- An account that may take part: signed up (not a guest) and a stated adult.
CREATE FUNCTION private.partner_eligible(p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_user IS NOT NULL
     AND EXISTS (SELECT 1 FROM auth.users AS u WHERE u.id = p_user AND u.is_anonymous IS FALSE)
     AND private.manager_age_band(p_user) = 'adult'
$$;

-- Called right after private.manager_require_caller() (which checks
-- people.manager_mode, a session and a non-guest account): refuses while
-- people.study_partners is off and, when p_adult_only, for anyone who may not
-- take part. The read passes false and answers {"available": false} instead.
CREATE FUNCTION private.partner_check(p_user uuid, p_adult_only boolean)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('people.study_partners') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  IF p_adult_only AND NOT private.partner_eligible(p_user) THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- A first name with no way to carry contact details: no digits, no symbols,
-- no punctuation except a space, hyphen or apostrophe inside the name; no
-- full-width forms, symbol blocks or mathematical letters that imitate them.
CREATE FUNCTION private.partner_name_ok(p_name text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT p_name IS NOT NULL
     AND char_length(p_name) BETWEEN 1 AND 20
     AND p_name !~ '[\u0001-\u001F!-&(-,.-@[-`{-¿×÷٠-٩۰-۹०-९ -⯿　-〿︀-￿]'
     AND p_name !~ '[\U0001D400-\U0001D7FF\U0001F000-\U0001FFFF]'
     AND p_name !~ '^[ ''-]|[ ''-]$|[ ''-]{2}'
     AND char_length(p_name) - char_length(replace(p_name, ' ', '')) <= 1
$$;

-- The pairing (suggested or started) a person is in on one goal or course.
CREATE FUNCTION private.partner_pairing_of(p_user uuid, p_type text, p_root uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.id FROM private.partner_pairings AS p
   WHERE p.root_type = p_type AND p.root_id = p_root
     AND (p.user_a = p_user OR p.user_b = p_user)
     AND (p.started_at IS NOT NULL OR p.proposed_at > now() - interval '7 days')
   ORDER BY p.proposed_at LIMIT 1
$$;

-- The other person in a pairing that p_user is in, or NULL.
CREATE FUNCTION private.partner_other(p_pairing uuid, p_user uuid)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE WHEN p.user_a = p_user THEN p.user_b ELSE p.user_a END
    FROM private.partner_pairings AS p
   WHERE p.id = p_pairing AND p_user IN (p.user_a, p.user_b)
$$;

CREATE FUNCTION private.partner_remember_not_again(p_x uuid, p_y uuid, p_by uuid, p_reason text)
RETURNS void
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
  INSERT INTO private.partner_not_again (user_a, user_b, ended_by, reason)
  VALUES (least(p_x, p_y), greatest(p_x, p_y), p_by, p_reason)
  ON CONFLICT (user_a, user_b) DO NOTHING
$$;

-- Suggestions nobody finished saying yes to within 7 days lapse.
CREATE FUNCTION private.partner_clear_lapsed()
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE r record;
BEGIN
  FOR r IN DELETE FROM private.partner_pairings AS p
            WHERE p.started_at IS NULL AND p.proposed_at <= now() - interval '7 days'
            RETURNING p.user_a, p.user_b LOOP
    PERFORM private.partner_remember_not_again(r.user_a, r.user_b, NULL, 'lapsed');
  END LOOP;
END;
$$;

-- Concepts and progress ids that belong to one goal or course (as Phase 2's
-- manager_scope_concepts and manager_scope_content, for one item).
CREATE FUNCTION private.partner_course_concepts(p_type text, p_root uuid)
RETURNS TABLE (concept_id uuid)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT lc.concept_id
    FROM public.course_lessons AS cl
    JOIN public.lesson_concepts AS lc ON lc.lesson_id = cl.lesson_id
   WHERE p_type = 'course' AND cl.course_id = p_root
  UNION
  SELECT cnc.concept_id
    FROM public.target_versions AS tv
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
    JOIN public.curriculum_node_concepts AS cnc ON cnc.curriculum_node_id = cn.id
   WHERE p_type = 'target' AND tv.target_id = p_root AND tv.status = 'published'
$$;

CREATE FUNCTION private.partner_course_content(p_type text, p_root uuid)
RETURNS TABLE (content_id text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT cl.lesson_id::text FROM public.course_lessons AS cl
   WHERE p_type = 'course' AND cl.course_id = p_root
  UNION
  SELECT cn.id::text
    FROM public.target_versions AS tv
    JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
   WHERE p_type = 'target' AND tv.target_id = p_root AND tv.status = 'published'
  UNION
  SELECT l.id::text
    FROM public.target_versions AS tv
    JOIN public.lessons AS l ON l.origin_target_version_id = tv.id
   WHERE p_type = 'target' AND tv.target_id = p_root AND tv.status = 'published'
$$;

-- How many of the last 7 days (UTC) p_user studied one goal or course.
CREATE FUNCTION private.partner_days_last_7(p_user uuid, p_type text, p_root uuid)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT count(DISTINCT a.day)::integer
    FROM (
      SELECT (e.occurred_at AT TIME ZONE 'UTC')::date AS day
        FROM public.learning_events AS e
       WHERE e.user_id = p_user
         AND e.event_type = 'concept_evidence'
         AND e.occurred_at > now() - interval '8 days'
         AND e.metadata->>'concept_id' IN (
               SELECT c.concept_id::text FROM private.partner_course_concepts(p_type, p_root) AS c)
      UNION ALL
      SELECT p.reporting_date_utc
        FROM public.learner_activity_progress AS p
       WHERE p.user_id = p_user
         AND p.content_id IN (SELECT c.content_id FROM private.partner_course_content(p_type, p_root) AS c)
    ) AS a
   WHERE a.day > (now() AT TIME ZONE 'UTC')::date - 7
$$;

-- Suggest a partner for p_user's request on one goal or course, if anyone
-- fits. Returns the pairing or NULL. One lock per course, so two people asking
-- at once cannot both take the same person.
CREATE FUNCTION private.partner_try_match(p_user uuid, p_type text, p_root uuid)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_other uuid;
  v_pairing uuid;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('study_partner:' || p_type || ':' || p_root::text, 0));
  PERFORM private.partner_clear_lapsed();
  v_pairing := private.partner_pairing_of(p_user, p_type, p_root);
  IF v_pairing IS NOT NULL THEN
    RETURN v_pairing;
  END IF;
  SELECT r.user_id INTO v_other
    FROM private.partner_requests AS r
    JOIN private.partner_profiles AS pr ON pr.user_id = r.user_id
   WHERE r.root_type = p_type AND r.root_id = p_root
     AND r.user_id <> p_user
     AND pr.last_seen_at > now() - interval '14 days'
     AND private.partner_eligible(r.user_id)
     AND private.partner_pairing_of(r.user_id, p_type, p_root) IS NULL
     AND NOT EXISTS (SELECT 1 FROM private.partner_not_again AS n
                      WHERE n.user_a = least(p_user, r.user_id)
                        AND n.user_b = greatest(p_user, r.user_id))
   ORDER BY r.requested_at, r.user_id
   LIMIT 1;
  IF v_other IS NULL THEN
    RETURN NULL;
  END IF;
  INSERT INTO private.partner_pairings (root_type, root_id, user_a, user_b)
  VALUES (p_type, p_root, least(p_user, v_other), greatest(p_user, v_other))
  RETURNING id INTO v_pairing;
  RETURN v_pairing;
END;
$$;

-- The stated age is fixed while the person has any study-partner row, and
-- restating as under 13 (which deletes the statement) removes them all.
CREATE FUNCTION private.partner_age_statement_guard()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF (OLD.birth_year, OLD.birth_month) IS DISTINCT FROM (NEW.birth_year, NEW.birth_month)
       AND (EXISTS (SELECT 1 FROM private.partner_profiles AS p WHERE p.user_id = NEW.user_id)
         OR EXISTS (SELECT 1 FROM private.partner_pairings AS p
                     WHERE NEW.user_id IN (p.user_a, p.user_b))) THEN
      RAISE EXCEPTION 'age_fixed_with_partners' USING ERRCODE = 'P0001';
    END IF;
    RETURN NEW;
  END IF;
  DELETE FROM private.partner_pairings AS p WHERE OLD.user_id IN (p.user_a, p.user_b);
  DELETE FROM private.partner_profiles AS p WHERE p.user_id = OLD.user_id;
  DELETE FROM private.partner_not_again AS n WHERE OLD.user_id IN (n.user_a, n.user_b);
  RETURN OLD;
END;
$$;

CREATE TRIGGER partner_age_statement_update_guard
  BEFORE UPDATE ON private.manager_age_statements
  FOR EACH ROW EXECUTE FUNCTION private.partner_age_statement_guard();
CREATE TRIGGER partner_age_statement_delete_cleanup
  AFTER DELETE ON private.manager_age_statements
  FOR EACH ROW EXECUTE FUNCTION private.partner_age_statement_guard();

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'private.partner_eligible(uuid)',
    'private.partner_check(uuid, boolean)',
    'private.partner_name_ok(text)',
    'private.partner_pairing_of(uuid, text, uuid)',
    'private.partner_other(uuid, uuid)',
    'private.partner_remember_not_again(uuid, uuid, uuid, text)',
    'private.partner_clear_lapsed()',
    'private.partner_course_concepts(text, uuid)',
    'private.partner_course_content(text, uuid)',
    'private.partner_days_last_7(uuid, text, uuid)',
    'private.partner_try_match(uuid, text, uuid)',
    'private.partner_age_statement_guard()'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated, service_role', f);
  END LOOP;
END $$;

-- Functions the app calls -----------------------------------------------------

-- Everything Study partners shows the caller. For anyone who may not take
-- part, only {"available": false}.
CREATE FUNCTION public.get_my_study_partners()
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.partner_check(v_user, false);
  IF NOT private.partner_eligible(v_user) THEN
    RETURN pg_catalog.jsonb_build_object('available', false);
  END IF;
  UPDATE private.partner_profiles AS p SET last_seen_at = now() WHERE p.user_id = v_user;
  RETURN pg_catalog.jsonb_build_object(
    'available', true,
    'first_name', (SELECT p.first_name FROM private.partner_profiles AS p WHERE p.user_id = v_user),
    'max_requests', 3,
    'requests', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'root_type', r.root_type,
        'root_id', r.root_id,
        'title', private.manager_item_title(r.root_type, r.root_id),
        'requested_at', r.requested_at,
        'state', CASE WHEN x.id IS NULL THEN 'looking'
                      WHEN x.started_at IS NULL THEN 'suggested'
                      ELSE 'partnered' END,
        'pairing', CASE WHEN x.id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
          'id', x.id,
          'partner_name', (SELECT o.first_name FROM private.partner_profiles AS o WHERE o.user_id = x.other),
          'proposed_at', x.proposed_at,
          'started_at', x.started_at,
          'i_said_yes', x.mine IS NOT NULL,
          'they_said_yes', x.theirs IS NOT NULL,
          'days_last_7', CASE WHEN x.started_at IS NULL THEN NULL
                              ELSE private.partner_days_last_7(x.other, r.root_type, r.root_id) END,
          'cheers_sent_today', CASE WHEN x.started_at IS NULL THEN 0 ELSE (
              SELECT count(*) FROM private.partner_cheers AS c
               WHERE c.pairing_id = x.id AND c.from_user = v_user
                 AND c.created_at > now() - interval '1 day') END,
          'cheers', CASE WHEN x.started_at IS NULL THEN '[]'::jsonb ELSE coalesce((
              SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                'id', c.id, 'kind', c.kind, 'created_at', c.created_at, 'seen', c.seen_at IS NOT NULL)
                ORDER BY c.created_at DESC)
                FROM private.partner_cheers AS c
               WHERE c.pairing_id = x.id AND c.from_user = x.other
                 AND c.created_at > now() - interval '14 days'), '[]'::jsonb) END) END)
        ORDER BY r.requested_at)
        FROM private.partner_requests AS r
        LEFT JOIN LATERAL (
          SELECT p.id, p.started_at, p.proposed_at,
                 CASE WHEN p.user_a = v_user THEN p.user_b ELSE p.user_a END AS other,
                 CASE WHEN p.user_a = v_user THEN p.a_accepted_at ELSE p.b_accepted_at END AS mine,
                 CASE WHEN p.user_a = v_user THEN p.b_accepted_at ELSE p.a_accepted_at END AS theirs
            FROM private.partner_pairings AS p
           WHERE p.id = private.partner_pairing_of(v_user, r.root_type, r.root_id)
             AND private.partner_eligible(CASE WHEN p.user_a = v_user THEN p.user_b ELSE p.user_a END)
        ) AS x ON true
       WHERE r.user_id = v_user), '[]'::jsonb));
END;
$$;

-- Ask for a study partner on one goal or course, under a first name, and look
-- for one at once.
CREATE FUNCTION public.request_study_partner(p_root_type text, p_root_id uuid, p_first_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_name text := btrim(coalesce(p_first_name, ''));
  v_pairing uuid;
BEGIN
  PERFORM private.partner_check(v_user, true);
  IF NOT private.partner_name_ok(v_name) THEN
    RAISE EXCEPTION 'invalid_first_name' USING ERRCODE = '22023';
  END IF;
  IF p_root_type IS NULL OR p_root_type NOT IN ('target', 'course') OR p_root_id IS NULL
     OR NOT private.manager_item_public(p_root_type, p_root_id) THEN
    RAISE EXCEPTION 'invalid_course' USING ERRCODE = '22023';
  END IF;
  INSERT INTO private.partner_profiles (user_id, first_name, last_seen_at)
  VALUES (v_user, v_name, now())
  ON CONFLICT (user_id) DO UPDATE SET first_name = EXCLUDED.first_name, last_seen_at = now();
  IF NOT EXISTS (SELECT 1 FROM private.partner_requests AS r
                  WHERE r.user_id = v_user AND r.root_type = p_root_type AND r.root_id = p_root_id) THEN
    IF (SELECT count(*) FROM private.partner_requests AS r WHERE r.user_id = v_user) >= 3 THEN
      RAISE EXCEPTION 'too_many_requests' USING ERRCODE = 'P0001';
    END IF;
    INSERT INTO private.partner_requests (user_id, root_type, root_id)
    VALUES (v_user, p_root_type, p_root_id);
  END IF;
  v_pairing := private.partner_try_match(v_user, p_root_type, p_root_id);
  RETURN pg_catalog.jsonb_build_object('suggested', v_pairing IS NOT NULL);
END;
$$;

-- "Look again" for a request that has no partner or suggestion.
CREATE FUNCTION public.find_study_partner(p_root_type text, p_root_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_pairing uuid;
BEGIN
  PERFORM private.partner_check(v_user, true);
  IF NOT EXISTS (SELECT 1 FROM private.partner_requests AS r
                  WHERE r.user_id = v_user AND r.root_type = p_root_type AND r.root_id = p_root_id) THEN
    RAISE EXCEPTION 'no_request' USING ERRCODE = 'P0001';
  END IF;
  UPDATE private.partner_profiles AS p SET last_seen_at = now() WHERE p.user_id = v_user;
  v_pairing := private.partner_try_match(v_user, p_root_type, p_root_id);
  RETURN pg_catalog.jsonb_build_object('suggested', v_pairing IS NOT NULL);
END;
$$;

-- Say yes or no to a suggested partner. Two yeses start the partnership; a no
-- ends the suggestion for good. At most 5 noes in 30 days.
CREATE FUNCTION public.answer_study_partner(p_pairing uuid, p_accept boolean)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_row private.partner_pairings%ROWTYPE;
  v_other uuid;
BEGIN
  PERFORM private.partner_check(v_user, true);
  SELECT * INTO v_row FROM private.partner_pairings AS p
   WHERE p.id = p_pairing AND v_user IN (p.user_a, p.user_b)
     AND p.started_at IS NULL AND p.proposed_at > now() - interval '7 days'
   FOR UPDATE;
  v_other := CASE WHEN v_row.user_a = v_user THEN v_row.user_b ELSE v_row.user_a END;
  IF v_row.id IS NULL OR p_accept IS NULL OR NOT private.partner_eligible(v_other) THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = '42501';
  END IF;
  IF NOT p_accept THEN
    IF (SELECT count(*) FROM private.partner_not_again AS n
         WHERE n.ended_by = v_user AND n.reason = 'declined'
           AND n.created_at > now() - interval '30 days') >= 5 THEN
      RAISE EXCEPTION 'too_many_declines' USING ERRCODE = 'P0001';
    END IF;
    DELETE FROM private.partner_pairings AS p WHERE p.id = v_row.id;
    PERFORM private.partner_remember_not_again(v_user, v_other, v_user, 'declined');
    RETURN pg_catalog.jsonb_build_object('state', 'looking');
  END IF;
  UPDATE private.partner_pairings AS p
     SET a_accepted_at = CASE WHEN p.user_a = v_user THEN coalesce(p.a_accepted_at, now()) ELSE p.a_accepted_at END,
         b_accepted_at = CASE WHEN p.user_b = v_user THEN coalesce(p.b_accepted_at, now()) ELSE p.b_accepted_at END
   WHERE p.id = v_row.id
  RETURNING * INTO v_row;
  IF v_row.a_accepted_at IS NOT NULL AND v_row.b_accepted_at IS NOT NULL THEN
    UPDATE private.partner_pairings AS p SET started_at = now() WHERE p.id = v_row.id;
    RETURN pg_catalog.jsonb_build_object('state', 'partnered');
  END IF;
  RETURN pg_catalog.jsonb_build_object('state', 'suggested');
END;
$$;

-- End a partnership. Nothing about it is kept, and the two are not suggested
-- to each other again.
CREATE FUNCTION public.leave_study_partner(p_pairing uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_other uuid;
BEGIN
  PERFORM private.partner_check(v_user, true);
  v_other := private.partner_other(p_pairing, v_user);
  IF v_other IS NULL OR NOT EXISTS (SELECT 1 FROM private.partner_pairings AS p
                                     WHERE p.id = p_pairing AND p.started_at IS NOT NULL) THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = '42501';
  END IF;
  DELETE FROM private.partner_pairings AS p WHERE p.id = p_pairing;
  PERFORM private.partner_remember_not_again(v_user, v_other, v_user, 'left');
END;
$$;

-- Stop looking on one goal or course: the request goes, and so does any
-- suggestion or partnership on it.
CREATE FUNCTION public.stop_study_partner_request(p_root_type text, p_root_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  r record;
BEGIN
  PERFORM private.partner_check(v_user, true);
  FOR r IN DELETE FROM private.partner_pairings AS p
            WHERE p.root_type = p_root_type AND p.root_id = p_root_id
              AND v_user IN (p.user_a, p.user_b)
            RETURNING p.user_a, p.user_b, p.started_at LOOP
    IF r.started_at IS NOT NULL THEN
      PERFORM private.partner_remember_not_again(r.user_a, r.user_b, v_user, 'stopped');
    END IF;
  END LOOP;
  DELETE FROM private.partner_requests AS q
   WHERE q.user_id = v_user AND q.root_type = p_root_type AND q.root_id = p_root_id;
  DELETE FROM private.partner_profiles AS p
   WHERE p.user_id = v_user
     AND NOT EXISTS (SELECT 1 FROM private.partner_requests AS q WHERE q.user_id = v_user);
END;
$$;

-- One of four fixed cheers to a partner; at most 3 a day from each person.
CREATE FUNCTION public.send_study_partner_cheer(p_pairing uuid, p_kind text)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_other uuid;
BEGIN
  PERFORM private.partner_check(v_user, true);
  v_other := private.partner_other(p_pairing, v_user);
  IF v_other IS NULL OR NOT private.partner_eligible(v_other)
     OR NOT EXISTS (SELECT 1 FROM private.partner_pairings AS p
                     WHERE p.id = p_pairing AND p.started_at IS NOT NULL) THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = '42501';
  END IF;
  IF p_kind IS NULL OR p_kind NOT IN ('good_luck', 'studied_today', 'well_done', 'keep_going') THEN
    RAISE EXCEPTION 'invalid_cheer' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM private.partner_pairings AS p WHERE p.id = p_pairing FOR UPDATE;
  IF (SELECT count(*) FROM private.partner_cheers AS c
       WHERE c.pairing_id = p_pairing AND c.from_user = v_user
         AND c.created_at > now() - interval '1 day') >= 3 THEN
    RAISE EXCEPTION 'too_many_cheers' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.partner_cheers (pairing_id, from_user, kind) VALUES (p_pairing, v_user, p_kind);
END;
$$;

CREATE FUNCTION public.mark_study_partner_cheers_seen(p_ids uuid[])
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.partner_check(v_user, true);
  UPDATE private.partner_cheers AS c
     SET seen_at = coalesce(c.seen_at, now())
    FROM private.partner_pairings AS p
   WHERE c.id = ANY (coalesce(p_ids, '{}'::uuid[]))
     AND p.id = c.pairing_id AND v_user IN (p.user_a, p.user_b)
     AND c.from_user <> v_user;
END;
$$;

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.get_my_study_partners()',
    'public.request_study_partner(text, uuid, text)',
    'public.find_study_partner(text, uuid)',
    'public.answer_study_partner(uuid, boolean)',
    'public.leave_study_partner(uuid)',
    'public.stop_study_partner_request(text, uuid)',
    'public.send_study_partner_cheer(uuid, text)',
    'public.mark_study_partner_cheers_seen(uuid[])'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;
