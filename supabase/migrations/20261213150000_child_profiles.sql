-- Children's profiles, Manager mode Phase 5
-- (LEARNINGAPP_CHILD_PROFILES_IMPLEMENTATION_PLAN_V1_0_2026-12-07.md, CP-1).
-- A parent with an account creates a profile for a child under 13. The child
-- learns on a family device with a guest-style sign-in that the parent's
-- one-time code links to the profile. The child has no email or password.
--
-- Rules, all checked on the server:
--   * Behind the switch people.child_profiles (default OFF), which cannot be
--     turned on, or marked release-ready, until an administrator records a
--     legal review (trigger below). CI refuses a migration that records a
--     review or turns the switch on (tool/verify_feature_registry.py).
--   * Only the parent who created a profile can see it, rename it, start it
--     on a device, or delete it.
--   * A child's account stays a guest for ever: no email, phone or Google
--     sign-in can be added. Every check that refuses guests refuses children.
--   * On top of that, a child cannot post to the community, make anything
--     public, contribute, send free text to staff, receive push or reminders,
--     or use the managed AI provider. These hold whether or not the switch is
--     on, so a child stays protected if it is later turned off.
--   * Deleting a profile, or the parent's account, deletes the child's account
--     and everything in it (ANA-007 erasure). Profiles nobody used for 12
--     months are deleted by a daily job.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.child_profiles', 'Child profiles (People in Progress)', 'Learning', 'release', false, 'experimental', false,
  'Parents create profiles for children under 13 who learn on a family device; cannot be switched on until a legal review is recorded')
ON CONFLICT (feature_key) DO NOTHING;

-- Tables ----------------------------------------------------------------------

CREATE TABLE private.child_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  child_id uuid UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) BETWEEN 1 AND 40),
  birth_year smallint NOT NULL CHECK (birth_year BETWEEN 1900 AND 2100),
  birth_month smallint NOT NULL CHECK (birth_month BETWEEN 1 AND 12),
  -- The parent's consent: who (parent_id), when, against which notice.
  consent_version text NOT NULL CHECK (char_length(consent_version) BETWEEN 1 AND 60),
  consented_at timestamptz NOT NULL DEFAULT now(),
  claim_code_hash text UNIQUE CHECK (claim_code_hash ~ '^[0-9a-f]{64}$'),
  claim_expires_at timestamptz,
  claimed_at timestamptz,
  parent_viewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT child_profile_not_parent CHECK (child_id IS DISTINCT FROM parent_id),
  CONSTRAINT child_profile_claim_state CHECK ((child_id IS NULL) = (claimed_at IS NULL))
);
CREATE INDEX child_profiles_parent_idx ON private.child_profiles (parent_id);

CREATE TABLE private.child_profile_legal_reviews (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  recorded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reviewer text NOT NULL CHECK (char_length(btrim(reviewer)) BETWEEN 3 AND 200),
  summary text NOT NULL CHECK (char_length(btrim(summary)) BETWEEN 20 AND 4000),
  reference text NOT NULL CHECK (char_length(btrim(reference)) BETWEEN 3 AND 300),
  recorded_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.child_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.child_profile_legal_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.child_profiles FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE private.child_profile_legal_reviews FROM PUBLIC, anon, authenticated;

-- Helpers (not callable by clients) -------------------------------------------

-- True when p_user is a child's account. Phases 4 and 8 call it too.
CREATE FUNCTION private.is_child_profile(p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p_user IS NOT NULL
     AND EXISTS (SELECT 1 FROM private.child_profiles AS c WHERE c.child_id = p_user)
$$;

-- The notice the parent must have read; bump only with the owner's new words.
CREATE FUNCTION private.child_profiles_notice_version()
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$ SELECT 'child-profiles-2026-12-07'::text $$;

CREATE FUNCTION private.child_profiles_review_recorded()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT EXISTS (SELECT 1 FROM private.child_profile_legal_reviews) $$;

-- Refuses unless the switch is on and a legal review is recorded.
CREATE FUNCTION private.child_profiles_require_on()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('people.child_profiles')
     OR NOT private.child_profiles_review_recorded() THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- The signed-in, registered (non-guest) caller who may act as a parent.
CREATE FUNCTION private.child_profiles_require_parent()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u
                     WHERE u.id = v_user AND u.is_anonymous IS FALSE)
     OR private.is_child_profile(v_user) THEN
    RAISE EXCEPTION 'account_required' USING ERRCODE = '42501';
  END IF;
  RETURN v_user;
END;
$$;

-- The caller's own profile row. "Not yours" and "no such profile" are the same
-- error, so ids cannot be probed.
CREATE FUNCTION private.child_profile_of(p_parent uuid, p_profile uuid)
RETURNS private.child_profiles
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row private.child_profiles;
BEGIN
  SELECT * INTO v_row FROM private.child_profiles AS c
   WHERE c.id = p_profile AND c.parent_id = p_parent;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = '42501';
  END IF;
  RETURN v_row;
END;
$$;

-- Months since the stated birth month, or NULL.
CREATE FUNCTION private.child_profile_age_months(p_year integer, p_month integer)
RETURNS integer
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT (pg_catalog.date_part('year', now() AT TIME ZONE 'UTC')::integer * 12
          + pg_catalog.date_part('month', now() AT TIME ZONE 'UTC')::integer)
         - (p_year * 12 + p_month)
$$;

-- When the child last studied, and on how many days in the last 7.
CREATE FUNCTION private.child_profile_activity(p_child uuid)
RETURNS TABLE (last_studied_at timestamptz, days_last_7 integer)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  WITH activity AS (
    SELECT e.occurred_at AS at, (e.occurred_at AT TIME ZONE 'UTC')::date AS day
      FROM public.learning_events AS e WHERE e.user_id = p_child
    UNION ALL
    SELECT p.updated_at, p.reporting_date_utc
      FROM public.learner_activity_progress AS p WHERE p.user_id = p_child
  )
  SELECT max(a.at),
         coalesce(count(DISTINCT a.day) FILTER (WHERE a.day > (now() AT TIME ZONE 'UTC')::date - 7), 0)::integer
    FROM activity AS a
   WHERE p_child IS NOT NULL
$$;

CREATE FUNCTION private.child_profile_new_code()
RETURNS text
LANGUAGE sql
VOLATILE
SET search_path = ''
AS $$
  SELECT pg_catalog.translate(
    pg_catalog.encode(extensions.gen_random_bytes(24), 'base64'), '+/', '-_')
$$;

CREATE FUNCTION private.child_profile_code_hash(p_code text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$ SELECT pg_catalog.encode(extensions.digest(p_code, 'sha256'), 'hex') $$;

-- Parent functions ----------------------------------------------------------------

CREATE FUNCTION public.create_child_profile(
  p_display_name text, p_birth_year integer, p_birth_month integer,
  p_consent boolean, p_notice_version text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid;
  v_band text;
  v_months integer;
  v_code text;
  v_id uuid;
  v_expires timestamptz := now() + interval '30 minutes';
BEGIN
  PERFORM private.child_profiles_require_on();
  v_user := private.child_profiles_require_parent();
  v_band := private.manager_age_band(v_user);
  IF v_band = 'unknown' THEN
    RAISE EXCEPTION 'age_needed' USING ERRCODE = 'P0001';
  ELSIF v_band <> 'adult' THEN
    RAISE EXCEPTION 'adults_only' USING ERRCODE = '42501';
  END IF;
  IF p_display_name IS NULL OR char_length(btrim(p_display_name)) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'bad_name' USING ERRCODE = '22023';
  END IF;
  IF p_birth_year IS NULL OR p_birth_month IS NULL OR p_birth_month NOT BETWEEN 1 AND 12
     OR p_birth_year NOT BETWEEN 1900 AND 2100 THEN
    RAISE EXCEPTION 'bad_birth_month' USING ERRCODE = '22023';
  END IF;
  v_months := private.child_profile_age_months(p_birth_year, p_birth_month);
  IF v_months < 0 THEN
    RAISE EXCEPTION 'bad_birth_month' USING ERRCODE = '22023';
  ELSIF v_months >= 156 THEN
    RAISE EXCEPTION 'too_old' USING ERRCODE = 'P0001';
  END IF;
  IF p_consent IS NOT TRUE OR p_notice_version IS DISTINCT FROM private.child_profiles_notice_version() THEN
    RAISE EXCEPTION 'consent_required' USING ERRCODE = '22023';
  END IF;
  -- One request at a time per parent, so the limit holds.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('child_profiles:' || v_user::text, 0));
  IF (SELECT count(*) FROM private.child_profiles AS c WHERE c.parent_id = v_user) >= 10 THEN
    RAISE EXCEPTION 'too_many' USING ERRCODE = 'P0001';
  END IF;

  v_code := private.child_profile_new_code();
  INSERT INTO private.child_profiles
    (parent_id, display_name, birth_year, birth_month, consent_version, claim_code_hash, claim_expires_at)
  VALUES
    (v_user, btrim(p_display_name), p_birth_year, p_birth_month, p_notice_version,
     private.child_profile_code_hash(v_code), v_expires)
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('profile_id', v_id, 'code', v_code, 'expires_at', v_expires);
END;
$$;

CREATE FUNCTION public.renew_child_profile_code(p_profile uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid;
  v_row private.child_profiles;
  v_code text;
  v_expires timestamptz := now() + interval '30 minutes';
BEGIN
  PERFORM private.child_profiles_require_on();
  v_user := private.child_profiles_require_parent();
  v_row := private.child_profile_of(v_user, p_profile);
  IF v_row.child_id IS NOT NULL THEN
    RAISE EXCEPTION 'already_started' USING ERRCODE = 'P0001';
  END IF;
  v_code := private.child_profile_new_code();
  UPDATE private.child_profiles AS c
     SET claim_code_hash = private.child_profile_code_hash(v_code), claim_expires_at = v_expires
   WHERE c.id = v_row.id;
  RETURN pg_catalog.jsonb_build_object('profile_id', v_row.id, 'code', v_code, 'expires_at', v_expires);
END;
$$;

CREATE FUNCTION public.get_my_child_profiles()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.child_profiles_require_parent();
BEGIN
  RETURN pg_catalog.jsonb_build_object(
    'enabled', private.site_feature_enabled('people.child_profiles')
               AND private.child_profiles_review_recorded(),
    'age_status', private.manager_age_band(v_user),
    'notice_version', private.child_profiles_notice_version(),
    'profiles', coalesce((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'id', c.id, 'display_name', c.display_name, 'child_id', c.child_id,
               'age_years', private.child_profile_age_months(c.birth_year, c.birth_month) / 12,
               'started', c.child_id IS NOT NULL, 'created_at', c.created_at,
               'code_expires_at', c.claim_expires_at,
               'last_studied_at', a.last_studied_at, 'days_last_7', coalesce(a.days_last_7, 0))
               ORDER BY c.created_at)
        FROM private.child_profiles AS c
        LEFT JOIN LATERAL private.child_profile_activity(c.child_id) AS a ON true
       WHERE c.parent_id = v_user), '[]'::jsonb));
END;
$$;

-- Activity, lessons finished and the concepts the child keeps missing. Works
-- with the switch off so a parent can always see what is kept.
CREATE FUNCTION public.get_child_profile_summary(p_profile uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.child_profiles_require_parent();
  v_row private.child_profiles := private.child_profile_of(v_user, p_profile);
  v_child uuid := v_row.child_id;
  v_last timestamptz;
  v_days integer;
BEGIN
  UPDATE private.child_profiles AS c SET parent_viewed_at = now() WHERE c.id = v_row.id;
  SELECT a.last_studied_at, a.days_last_7 INTO v_last, v_days
    FROM private.child_profile_activity(v_child) AS a;
  RETURN pg_catalog.jsonb_build_object(
    'id', v_row.id, 'display_name', v_row.display_name, 'started', v_child IS NOT NULL,
    'age_years', private.child_profile_age_months(v_row.birth_year, v_row.birth_month) / 12,
    'activity', pg_catalog.jsonb_build_object('last_studied_at', v_last, 'days_last_7', coalesce(v_days, 0)),
    'lessons_finished', pg_catalog.jsonb_build_object(
      'total', (SELECT count(DISTINCT p.content_id) FROM public.learner_activity_progress AS p
                 WHERE p.user_id = v_child AND p.completed),
      'last_30_days', (SELECT count(DISTINCT p.content_id) FROM public.learner_activity_progress AS p
                        WHERE p.user_id = v_child AND p.completed
                          AND p.reporting_date_utc > (now() AT TIME ZONE 'UTC')::date - 30)),
    'missed_concepts', coalesce((
      SELECT pg_catalog.jsonb_agg(x.c ORDER BY x.at DESC NULLS LAST)
        FROM (SELECT s.last_evidence_at AS at, pg_catalog.jsonb_build_object(
                'concept_id', s.concept_id, 'name', k.name, 'last_seen_at', s.last_evidence_at,
                'missed_last_30_days', (
                  SELECT count(*) FROM public.learning_events AS e
                   WHERE e.user_id = v_child AND e.event_type = 'concept_evidence'
                     AND e.metadata->>'concept_id' = s.concept_id::text
                     AND e.score < 0.5 AND e.occurred_at > now() - interval '30 days')) AS c
                FROM public.user_concept_state AS s
                JOIN public.knowledge_concepts AS k ON k.id = s.concept_id
               WHERE s.user_id = v_child AND s.retrieval_band = 'needs_reinforcement'
               ORDER BY s.last_evidence_at DESC NULLS LAST LIMIT 8) AS x), '[]'::jsonb));
END;
$$;

-- Up to five questions behind one concept that the child recently got wrong:
-- the question text only, never the child's answer (as Phase 2).
CREATE FUNCTION public.get_child_profile_concept_questions(p_profile uuid, p_concept uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.child_profiles_require_parent();
  v_child uuid := (private.child_profile_of(v_user, p_profile)).child_id;
BEGIN
  IF v_child IS NULL OR p_concept IS NULL THEN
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
                      LEFT JOIN public.flashcards AS fc
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND fc.id::text = e.item_id
                      LEFT JOIN public.terms AS te
                        ON e.item_id ~* '^[0-9a-f-]{36}$' AND te.id::text = e.item_id
                     WHERE e.user_id = v_child AND e.event_type = 'concept_evidence'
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

CREATE FUNCTION public.rename_child_profile(p_profile uuid, p_display_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid;
  v_row private.child_profiles;
BEGIN
  PERFORM private.child_profiles_require_on();
  v_user := private.child_profiles_require_parent();
  v_row := private.child_profile_of(v_user, p_profile);
  IF p_display_name IS NULL OR char_length(btrim(p_display_name)) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'bad_name' USING ERRCODE = '22023';
  END IF;
  UPDATE private.child_profiles AS c SET display_name = btrim(p_display_name) WHERE c.id = v_row.id;
  RETURN pg_catalog.jsonb_build_object('id', v_row.id, 'display_name', btrim(p_display_name));
END;
$$;

-- Deletes the profile and the child's account with everything in it. Works with
-- the switch off: a parent can always delete. Needs a sign-in in the last 15
-- minutes in the session that asks, as delete_my_account does.
CREATE FUNCTION public.delete_child_profile(p_profile uuid, p_confirmation text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
SET statement_timeout = '55s'
AS $$
DECLARE
  v_user uuid := private.child_profiles_require_parent();
  v_row private.child_profiles;
  v_signed_in_at timestamptz;
BEGIN
  IF auth.jwt() ? 'client_id' THEN
    RAISE EXCEPTION 'app_session_required' USING ERRCODE = '42501';
  END IF;
  v_row := private.child_profile_of(v_user, p_profile);
  IF p_confirmation IS DISTINCT FROM 'DELETE' THEN
    RAISE EXCEPTION 'confirmation_required' USING ERRCODE = '22023';
  END IF;
  SELECT s.created_at INTO v_signed_in_at
    FROM auth.sessions AS s
   WHERE s.id::text = auth.jwt() ->> 'session_id'
     AND s.user_id = v_user
     AND (s.not_after IS NULL OR s.not_after > now());
  IF v_signed_in_at IS NULL THEN
    RAISE EXCEPTION 'session_ended' USING ERRCODE = '42501';
  END IF;
  IF v_signed_in_at < now() - interval '15 minutes' THEN
    RAISE EXCEPTION 'recent_sign_in_required' USING ERRCODE = '42501';
  END IF;
  -- The trigger below deletes the child's account with the row.
  DELETE FROM private.child_profiles AS c WHERE c.id = v_row.id;
  RETURN pg_catalog.jsonb_build_object('deleted', true, 'child_id', v_row.child_id);
END;
$$;

-- Child functions -----------------------------------------------------------------

-- Links a fresh guest sign-in on the family device to the profile.
CREATE FUNCTION public.claim_child_profile(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_created timestamptz;
  v_anonymous boolean;
  v_row private.child_profiles;
BEGIN
  PERFORM private.child_profiles_require_on();
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'not_signed_in' USING ERRCODE = '42501';
  END IF;
  SELECT u.created_at, coalesce(u.is_anonymous, false) INTO v_created, v_anonymous
    FROM auth.users AS u WHERE u.id = v_user;
  -- Only a guest made for this purpose: an older guest may hold someone
  -- else's history, and a registered account is a person of their own.
  IF NOT coalesce(v_anonymous, false) OR v_created < now() - interval '15 minutes'
     OR private.is_child_profile(v_user)
     OR EXISTS (SELECT 1 FROM private.child_profiles AS c WHERE c.parent_id = v_user) THEN
    RAISE EXCEPTION 'fresh_guest_required' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_row FROM private.child_profiles AS c
   WHERE p_code IS NOT NULL
     AND c.claim_code_hash = private.child_profile_code_hash(p_code)
     AND c.child_id IS NULL AND c.claim_expires_at > now()
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'invalid_code' USING ERRCODE = '42501';
  END IF;
  UPDATE private.child_profiles AS c
     SET child_id = v_user, claimed_at = now(), claim_code_hash = NULL, claim_expires_at = NULL
   WHERE c.id = v_row.id;
  RETURN pg_catalog.jsonb_build_object('profile_id', v_row.id, 'display_name', v_row.display_name);
END;
$$;

-- For the device: is this sign-in a child's profile? Works with the switch off
-- so the app keeps a child's restrictions.
CREATE FUNCTION public.get_my_child_profile()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(
    (SELECT pg_catalog.jsonb_build_object('is_child', true, 'profile_id', c.id,
                                          'display_name', c.display_name)
       FROM private.child_profiles AS c
      WHERE c.child_id = (SELECT auth.uid())),
    pg_catalog.jsonb_build_object('is_child', false))
$$;

-- Legal review latch -------------------------------------------------------------

-- An administrator records the review; that marks the switch release-ready so
-- the owner can then turn it on in Admin, Features.
CREATE FUNCTION public.record_child_profiles_legal_review(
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
  INSERT INTO private.child_profile_legal_reviews (recorded_by, reviewer, summary, reference)
  VALUES (v_user, btrim(p_reviewer), btrim(p_summary), btrim(p_reference))
  RETURNING id INTO v_id;

  SELECT * INTO v_before FROM private.site_feature_controls AS f
   WHERE f.feature_key = 'people.child_profiles' FOR UPDATE;
  IF FOUND AND NOT v_before.release_ready THEN
    UPDATE private.site_feature_controls AS f
       SET release_ready = true, revision = v_before.revision + 1,
           updated_at = now(), updated_by = v_user
     WHERE f.feature_key = 'people.child_profiles';
    INSERT INTO private.site_feature_change_audit (
      feature_key, actor_id, prior_enabled, next_enabled,
      prior_maturity, next_maturity, previous_revision, new_revision, reason)
    VALUES ('people.child_profiles', v_user, v_before.enabled, v_before.enabled,
            v_before.maturity, v_before.maturity, v_before.revision, v_before.revision + 1,
            'Legal review recorded: ' || pg_catalog.left(btrim(p_reviewer), 150));
  END IF;
  RETURN pg_catalog.jsonb_build_object('review_id', v_id, 'release_ready', true);
END;
$$;

CREATE FUNCTION private.child_profiles_latch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.feature_key = 'people.child_profiles' AND (NEW.enabled OR NEW.release_ready)
     AND NOT private.child_profiles_review_recorded() THEN
    RAISE EXCEPTION 'legal_review_required' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER child_profiles_latch
  BEFORE INSERT OR UPDATE ON private.site_feature_controls
  FOR EACH ROW EXECUTE FUNCTION private.child_profiles_latch();

-- A child's account stays a guest ------------------------------------------------

CREATE FUNCTION private.keep_child_profile_a_guest()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (NEW.is_anonymous IS DISTINCT FROM true
      OR nullif(NEW.email, '') IS NOT NULL OR nullif(NEW.email_change, '') IS NOT NULL
      OR nullif(NEW.phone, '') IS NOT NULL OR nullif(NEW.phone_change, '') IS NOT NULL)
     AND private.is_child_profile(NEW.id) THEN
    RAISE EXCEPTION 'child_profile' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER keep_child_profile_a_guest
  BEFORE UPDATE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.keep_child_profile_a_guest();

CREATE FUNCTION private.refuse_child_profile_identity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF private.is_child_profile(NEW.user_id) THEN
    RAISE EXCEPTION 'child_profile' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER refuse_child_profile_identity
  BEFORE INSERT OR UPDATE ON auth.identities
  FOR EACH ROW EXECUTE FUNCTION private.refuse_child_profile_identity();

-- What a child cannot do even where a guest can ---------------------------------

-- TG_ARGV[0] names the person column. Refuses a row that names a child, or any
-- write by a child's session. Fires for SECURITY DEFINER functions too.
CREATE FUNCTION private.refuse_child_profile_rows()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_person uuid := (pg_catalog.to_jsonb(NEW) ->> TG_ARGV[0])::uuid;
BEGIN
  IF private.is_child_profile(v_person) OR private.is_child_profile((SELECT auth.uid())) THEN
    RAISE EXCEPTION 'child_profile' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

-- TG_ARGV[0] names the owner column. A child's lessons, courses, goals and
-- career paths stay private: not public, not unlisted, not sent for review.
CREATE FUNCTION private.keep_child_content_private()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row jsonb := pg_catalog.to_jsonb(NEW);
BEGIN
  IF (private.is_child_profile((v_row ->> TG_ARGV[0])::uuid)
      OR private.is_child_profile((SELECT auth.uid())))
     AND (coalesce(v_row ->> 'visibility', 'private') <> 'private'
          OR coalesce((v_row ->> 'is_public')::boolean, false)
          OR coalesce(v_row ->> 'review_status', 'unreviewed') <> 'unreviewed') THEN
    RAISE EXCEPTION 'child_profile' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES
      ('community_questions', 'author_id'), ('community_answers', 'author_id'),
      ('community_votes', 'user_id'), ('educator_profiles', 'id'),
      ('educator_follows', 'follower_id'), ('content_contributions', 'contributor_id'),
      ('content_contribution_events', 'actor_id'), ('content_refresh_proposals', 'proposer_id'),
      ('learning_check_disputes', 'reporter_id'), ('content_wanted_needs', 'proposed_by'),
      ('content_wanted_votes', 'user_id'), ('content_wanted_links', 'linked_by'),
      ('external_resource_nominations', 'user_id'), ('push_subscriptions', 'user_id'),
      ('reminders', 'user_id')) AS t(tbl, col)
  LOOP
    EXECUTE format('CREATE TRIGGER refuse_child_profile_rows BEFORE INSERT OR UPDATE ON public.%I '
                   'FOR EACH ROW EXECUTE FUNCTION private.refuse_child_profile_rows(%L)', r.tbl, r.col);
  END LOOP;
  FOR r IN SELECT * FROM (VALUES
      ('lessons', 'user_id'), ('courses', 'user_id'),
      ('learning_targets', 'created_by'), ('career_paths', 'created_by')) AS t(tbl, col)
  LOOP
    EXECUTE format('CREATE TRIGGER keep_child_content_private BEFORE INSERT OR UPDATE ON public.%I '
                   'FOR EACH ROW EXECUTE FUNCTION private.keep_child_content_private(%L)', r.tbl, r.col);
  END LOOP;
END $$;

-- Nothing a child types reaches the managed AI provider. Same function as
-- 20261120010000, with the child check after the sign-in check.
CREATE OR REPLACE FUNCTION public.ai_managed_admit(p_user uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_settings private.ai_managed_settings;
  v_day date := private.ai_managed_day();
  v_shared integer;
  v_mine integer;
BEGIN
  IF p_user IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_signed_in');
  END IF;
  IF private.is_child_profile(p_user) THEN
    RETURN jsonb_build_object('ok', false, 'code', 'child_profile');
  END IF;
  IF NOT private.site_feature_enabled('ai.managed') THEN
    RETURN jsonb_build_object('ok', false, 'code', 'off');
  END IF;

  SELECT * INTO v_settings FROM private.ai_managed_settings WHERE id FOR UPDATE;
  IF v_settings.paused_until IS NOT NULL AND v_settings.paused_until > now() THEN
    RETURN jsonb_build_object('ok', false, 'code', 'paused',
                              'resumes_at', v_settings.paused_until);
  END IF;

  INSERT INTO private.ai_managed_daily AS d (usage_day, requests)
  VALUES (v_day, 0) ON CONFLICT (usage_day) DO NOTHING;
  SELECT d.requests INTO v_shared FROM private.ai_managed_daily d
  WHERE d.usage_day = v_day FOR UPDATE;
  IF v_shared >= v_settings.shared_daily_limit THEN
    UPDATE private.ai_managed_settings
    SET paused_until = private.ai_managed_next_reset(), pause_reason = 'shared_limit',
        updated_at = now()
    WHERE id;
    RETURN jsonb_build_object('ok', false, 'code', 'paused',
                              'resumes_at', private.ai_managed_next_reset());
  END IF;

  INSERT INTO private.ai_managed_usage AS u (user_id, usage_day, requests)
  VALUES (p_user, v_day, 0) ON CONFLICT (user_id, usage_day) DO NOTHING;
  SELECT u.requests INTO v_mine FROM private.ai_managed_usage u
  WHERE u.user_id = p_user AND u.usage_day = v_day FOR UPDATE;
  IF v_mine >= v_settings.per_user_daily_limit THEN
    RETURN jsonb_build_object('ok', false, 'code', 'user_limit',
                              'resumes_at', private.ai_managed_next_reset());
  END IF;

  UPDATE private.ai_managed_daily SET requests = requests + 1 WHERE usage_day = v_day;
  UPDATE private.ai_managed_usage SET requests = requests + 1
  WHERE user_id = p_user AND usage_day = v_day;
  RETURN jsonb_build_object(
    'ok', true,
    'remaining_today', v_settings.per_user_daily_limit - v_mine - 1
  );
END;
$$;

-- Erasure and retention -----------------------------------------------------------

-- Removing a profile row (delete_child_profile, the parent's account deleted, or
-- the retention job) deletes the child's account with it.
CREATE FUNCTION private.child_profile_after_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.child_id IS NOT NULL THEN
    DELETE FROM auth.users AS u WHERE u.id = OLD.child_id;
    PERFORM private.purge_account_auth_traces(OLD.child_id);
  END IF;
  RETURN NULL;
END;
$$;
CREATE TRIGGER child_profile_after_delete
  AFTER DELETE ON private.child_profiles
  FOR EACH ROW EXECUTE FUNCTION private.child_profile_after_delete();

-- Daily: profiles nobody used for 12 months, and codes that expired a day ago.
-- Runs whether or not the switch is on; with no profiles it does nothing.
CREATE FUNCTION private.run_child_profile_retention()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_count integer;
BEGIN
  WITH due AS (
    SELECT c.id
      FROM private.child_profiles AS c
     WHERE (c.child_id IS NULL AND coalesce(c.claim_expires_at, c.created_at) < now() - interval '1 day')
        OR (c.child_id IS NOT NULL
            AND greatest(c.created_at, c.claimed_at, c.parent_viewed_at,
                         (SELECT a.last_studied_at FROM private.child_profile_activity(c.child_id) AS a),
                         (SELECT max(coalesce(s.refreshed_at::timestamptz, s.updated_at))
                            FROM auth.sessions AS s WHERE s.user_id = c.child_id))
                < now() - interval '12 months')
  ), gone AS (
    DELETE FROM private.child_profiles AS c USING due WHERE c.id = due.id RETURNING 1
  )
  SELECT count(*) INTO v_count FROM gone;
  RETURN v_count;
END;
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule('child-profile-retention', '40 5 * * *',
                          'SELECT private.run_child_profile_retention()');
  ELSE
    RAISE NOTICE 'pg_cron is not enabled: the child profile clean-up is not scheduled';
  END IF;
END;
$$;

-- Privileges ----------------------------------------------------------------------

REVOKE ALL ON FUNCTION
  private.is_child_profile(uuid), private.child_profiles_notice_version(),
  private.child_profiles_review_recorded(), private.child_profiles_require_on(),
  private.child_profiles_require_parent(), private.child_profile_of(uuid, uuid),
  private.child_profile_age_months(integer, integer), private.child_profile_activity(uuid),
  private.child_profile_new_code(), private.child_profile_code_hash(text),
  private.child_profiles_latch(), private.keep_child_profile_a_guest(),
  private.refuse_child_profile_identity(), private.refuse_child_profile_rows(),
  private.keep_child_content_private(), private.child_profile_after_delete(),
  private.run_child_profile_retention()
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION
  public.create_child_profile(text, integer, integer, boolean, text),
  public.renew_child_profile_code(uuid), public.get_my_child_profiles(),
  public.get_child_profile_summary(uuid), public.get_child_profile_concept_questions(uuid, uuid),
  public.rename_child_profile(uuid, text), public.delete_child_profile(uuid, text),
  public.claim_child_profile(text), public.get_my_child_profile(),
  public.record_child_profiles_legal_review(text, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION
  public.create_child_profile(text, integer, integer, boolean, text),
  public.renew_child_profile_code(uuid), public.get_my_child_profiles(),
  public.get_child_profile_summary(uuid), public.get_child_profile_concept_questions(uuid, uuid),
  public.rename_child_profile(uuid, text), public.delete_child_profile(uuid, text),
  public.claim_child_profile(text), public.get_my_child_profile(),
  public.record_child_profiles_legal_review(text, text, text)
  TO authenticated;
