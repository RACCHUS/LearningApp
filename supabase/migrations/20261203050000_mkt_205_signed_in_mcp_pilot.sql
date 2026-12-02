-- MKT-205: signed-in read-only MCP pilot (marketing plan §6.5 B).
--
-- One front door, public.mcp_personal_call, for the Edge Function
-- `mcp-personal`. A learner who has approved an outside AI assistant through
-- Supabase Auth's OAuth 2.1 server can let it read three small summaries of
-- their own study: their goals, an activity summary and how many reviews are
-- due.
--
-- * Switches: `ai.external_mcp`, `mcp.remote` and `mcp.personal_read` must all
--   be on and release-ready. All three are OFF (the seeded state, unchanged
--   here), so every call is refused before anything is read or written.
-- * Identity: only auth.uid(), from the verified token. No tool takes a user,
--   account, email or row id.
-- * Who may call: a token issued to an OAuth client the person approved, whose
--   session still exists and whose approval has not been revoked. An ordinary
--   app session is refused, and so is a guest (anonymous) account.
-- * Reads: the caller's own rows, selected by the token's user id. These
--   functions run with owner rights, so row-level security does not apply
--   inside them; the user-id filter in each query is the isolation, and
--   supabase/tests/mcp_personal_read_pilot_test.sql proves it across users.
--   No questions, answers, review-card text, exam items, scores or other
--   people's data.
-- * Writes: counters only (calls per window per person, calls and bytes per
--   day per tool). No arguments are stored. The per-person rows go with the
--   account (ON DELETE CASCADE from auth.users).
--
-- Additive only. This migration changes no feature key and installs nothing
-- in Supabase Auth: the OAuth 2.1 server stays disabled until the owner
-- enables it (docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md).

-- 1. Settings, rate windows and the usage meter ------------------------------

CREATE TABLE private.mcp_personal_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  per_user_minute_limit integer NOT NULL DEFAULT 20
    CHECK (per_user_minute_limit BETWEEN 1 AND 600),
  per_user_daily_limit integer NOT NULL DEFAULT 200
    CHECK (per_user_daily_limit BETWEEN 1 AND 100000),
  shared_daily_limit integer NOT NULL DEFAULT 2000
    CHECK (shared_daily_limit BETWEEN 0 AND 1000000),
  -- Result bytes as counted here. The endpoint sends each result twice (as
  -- text and as structured content), so the network cost is about double.
  shared_daily_bytes bigint NOT NULL DEFAULT 20000000
    CHECK (shared_daily_bytes BETWEEN 0 AND 10000000000),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO private.mcp_personal_settings (id) VALUES (true)
ON CONFLICT (id) DO NOTHING;

-- Kept two days. Deleted with the account.
CREATE TABLE private.mcp_personal_rate_windows (
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  window_kind text NOT NULL CHECK (window_kind IN ('minute', 'day')),
  window_start timestamptz NOT NULL,
  calls integer NOT NULL DEFAULT 0 CHECK (calls >= 0),
  PRIMARY KEY (user_id, window_kind, window_start)
);
CREATE INDEX mcp_personal_rate_windows_start_idx
  ON private.mcp_personal_rate_windows (window_start);

-- Totals only: no person, client or argument.
CREATE TABLE private.mcp_personal_usage_daily (
  usage_day date NOT NULL,
  tool text NOT NULL
    CHECK (tool IN ('list_my_goals', 'get_my_progress_summary', 'list_my_due_reviews', 'unknown')),
  outcome text NOT NULL
    CHECK (outcome IN ('ok', 'invalid_arguments', 'unknown_tool', 'rate_limited', 'over_budget',
                       'oauth_client_required', 'session_ended', 'access_revoked',
                       'guest_not_supported', 'internal_error')),
  calls bigint NOT NULL DEFAULT 0 CHECK (calls >= 0),
  bytes_out bigint NOT NULL DEFAULT 0 CHECK (bytes_out >= 0),
  PRIMARY KEY (usage_day, tool, outcome)
);

ALTER TABLE private.mcp_personal_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.mcp_personal_rate_windows ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.mcp_personal_usage_daily ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.mcp_personal_settings, private.mcp_personal_rate_windows,
  private.mcp_personal_usage_daily FROM PUBLIC, anon, authenticated;

-- 2. The three reads -----------------------------------------------------------

-- Every query below filters on p_user, which the front door sets from
-- auth.uid() and nothing else. No argument can name another person or a row.

-- Tool: list_my_goals {include_archived?, limit?}. At most 20 goals.
-- A goal's own name is the learner's text. The catalog fields appear only for
-- a goal that follows a published, public catalog target.
CREATE FUNCTION private.mcp_personal_list_goals(p_user uuid, p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  c_invalid constant jsonb := jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  v_archived boolean := false;
  v_limit integer := 10;
  v_rows jsonb;
  v_found integer;
BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_args) k
              WHERE k NOT IN ('include_archived', 'limit')) THEN
    RETURN c_invalid;
  END IF;
  IF p_args ? 'include_archived' THEN
    IF jsonb_typeof(p_args->'include_archived') <> 'boolean' THEN RETURN c_invalid; END IF;
    v_archived := (p_args->>'include_archived')::boolean;
  END IF;
  IF p_args ? 'limit' THEN
    IF jsonb_typeof(p_args->'limit') <> 'number'
       OR (p_args->>'limit') !~ '^[0-9]{1,2}$'
       OR (p_args->>'limit')::integer NOT BETWEEN 1 AND 20 THEN
      RETURN c_invalid;
    END IF;
    v_limit := (p_args->>'limit')::integer;
  END IF;

  WITH mine AS (
    SELECT lc.label, lc.root_type, lc.is_archived, lc.last_active_at, lc.created_at,
           lc.sort_order, lc.id, cat.slug, cat.title, cat.version_code
      FROM public.learning_contexts lc
      LEFT JOIN LATERAL (
        SELECT lt.slug, lt.title, tv.version_code
          FROM public.target_versions tv
          JOIN public.learning_targets lt ON lt.id = tv.target_id
         WHERE tv.id = lc.target_version_id
           AND tv.status = 'published'
           AND lt.status = 'published'
           AND lt.is_public
           AND (lt.is_official OR lt.review_status = 'approved')
      ) cat ON true
     WHERE lc.user_id = p_user
       AND (v_archived OR NOT lc.is_archived)
     ORDER BY lc.is_archived, lc.last_active_at DESC NULLS LAST, lc.created_at DESC, lc.id
     LIMIT v_limit + 1
  ), numbered AS (
    SELECT m.*, row_number() OVER (
             ORDER BY m.is_archived, m.last_active_at DESC NULLS LAST, m.created_at DESC, m.id) AS n
      FROM mine m
  )
  SELECT count(*),
         coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'name', left(g.label, 120),
           'kind', g.root_type,
           'archived', g.is_archived,
           'started_on', to_char(g.created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
           'last_active_on', to_char(g.last_active_at AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
           'catalog_slug', g.slug,
           'catalog_title', left(g.title, 200),
           'catalog_version', left(g.version_code, 80)
         )) ORDER BY g.n) FILTER (WHERE g.n <= v_limit), '[]'::jsonb)
    INTO v_found, v_rows
    FROM numbered g;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_build_object(
    'goals', v_rows,
    'returned', least(v_found, v_limit),
    'more_available', v_found > v_limit));
END;
$$;

-- Tool: get_my_progress_summary {}. Counts only: study activity, how many
-- concepts sit in each practice band, and review totals. Nothing here is a
-- readiness score, a grade or an exam result.
CREATE FUNCTION private.mcp_personal_progress_summary(p_user uuid, p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'UTC')::date;
  v_activity jsonb;
  v_concepts jsonb;
  v_reviews jsonb;
  v_goals integer;
BEGIN
  IF p_args <> '{}'::jsonb THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  END IF;

  SELECT jsonb_strip_nulls(jsonb_build_object(
           'active_days_last_7',
             count(DISTINCT a.reporting_date_utc) FILTER (WHERE a.reporting_date_utc > v_today - 7),
           'active_days_last_30',
             count(DISTINCT a.reporting_date_utc) FILTER (WHERE a.reporting_date_utc > v_today - 30),
           'active_minutes_last_7',
             coalesce(sum(a.active_seconds) FILTER (WHERE a.reporting_date_utc > v_today - 7), 0) / 60,
           'active_minutes_last_30',
             coalesce(sum(a.active_seconds) FILTER (WHERE a.reporting_date_utc > v_today - 30), 0) / 60,
           'lessons_completed',
             count(DISTINCT (a.content_kind, a.content_id)) FILTER (WHERE a.completed),
           'last_active_on', to_char(max(a.reporting_date_utc), 'YYYY-MM-DD')))
    INTO v_activity
    FROM public.learner_activity_progress a
   WHERE a.user_id = p_user;

  SELECT jsonb_build_object(
           'tracked', count(*),
           'needs_reinforcement', count(*) FILTER (WHERE s.retrieval_band = 'needs_reinforcement'),
           'developing', count(*) FILTER (WHERE s.retrieval_band = 'developing'),
           'well_retained', count(*) FILTER (WHERE s.retrieval_band = 'well_retained'),
           'well_established', count(*) FILTER (WHERE s.retrieval_band = 'well_established'),
           'unassessed', count(*) FILTER (WHERE s.retrieval_band = 'unassessed'))
    INTO v_concepts
    FROM public.user_concept_state s
   WHERE s.user_id = p_user;

  SELECT jsonb_build_object(
           'scheduled', count(*),
           'due_now', count(*) FILTER (WHERE r.next_review_date <= now()),
           'completed_reviews', coalesce(sum(r.total_reviews), 0))
    INTO v_reviews
    FROM public.review_items r
   WHERE r.user_id = p_user;

  SELECT count(*) INTO v_goals
    FROM public.learning_contexts lc
   WHERE lc.user_id = p_user AND NOT lc.is_archived;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_build_object(
    'active_goals', v_goals,
    'activity', v_activity,
    'concepts', v_concepts,
    'reviews', v_reviews));
END;
$$;

-- Tool: list_my_due_reviews {within_days?}. Counts by kind of review item and
-- the dates they fall due. Never the text of a card, question or answer.
CREATE FUNCTION private.mcp_personal_due_reviews(p_user uuid, p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  c_invalid constant jsonb := jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  v_now timestamptz := now();
  v_days integer := 7;
  v_by_kind jsonb;
  v_due integer;
  v_upcoming integer;
  v_oldest timestamptz;
  v_next timestamptz;
BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_args) k WHERE k <> 'within_days') THEN
    RETURN c_invalid;
  END IF;
  IF p_args ? 'within_days' THEN
    IF jsonb_typeof(p_args->'within_days') <> 'number'
       OR (p_args->>'within_days') !~ '^[0-9]{1,2}$'
       OR (p_args->>'within_days')::integer NOT BETWEEN 0 AND 30 THEN
      RETURN c_invalid;
    END IF;
    v_days := (p_args->>'within_days')::integer;
  END IF;

  WITH mine AS (
    SELECT r.content_type, r.next_review_date,
           r.next_review_date <= v_now AS due,
           r.next_review_date > v_now
             AND r.next_review_date <= v_now + make_interval(days => v_days) AS upcoming
      FROM public.review_items r
     WHERE r.user_id = p_user
  ), kinds AS (
    SELECT m.content_type,
           count(*) FILTER (WHERE m.due) AS due_now,
           count(*) FILTER (WHERE m.upcoming) AS upcoming
      FROM mine m
     GROUP BY m.content_type
    HAVING count(*) FILTER (WHERE m.due OR m.upcoming) > 0
  )
  SELECT (SELECT count(*) FROM mine m WHERE m.due),
         (SELECT count(*) FROM mine m WHERE m.upcoming),
         (SELECT min(m.next_review_date) FROM mine m WHERE m.due),
         (SELECT min(m.next_review_date) FROM mine m WHERE NOT m.due),
         (SELECT coalesce(jsonb_agg(jsonb_build_object(
                   'kind', k.content_type, 'due_now', k.due_now, 'upcoming', k.upcoming)
                   ORDER BY k.content_type), '[]'::jsonb)
            FROM kinds k)
    INTO v_due, v_upcoming, v_oldest, v_next, v_by_kind;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_strip_nulls(jsonb_build_object(
    'due_now', v_due,
    'upcoming', v_upcoming,
    'within_days', v_days,
    'by_kind', v_by_kind,
    'oldest_due_on', to_char(v_oldest AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
    'next_due_on', to_char(v_next AT TIME ZONE 'UTC', 'YYYY-MM-DD'))));
END;
$$;

REVOKE ALL ON FUNCTION private.mcp_personal_list_goals(uuid, jsonb),
  private.mcp_personal_progress_summary(uuid, jsonb),
  private.mcp_personal_due_reviews(uuid, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

-- 3. The front door ------------------------------------------------------------

-- Returns {"ok": true, "result": {...}} or {"ok": false, "code": "..."} with
-- code feature_off | not_signed_in | over_budget | rate_limited
-- (+ retry_after_seconds) | oauth_client_required | session_ended |
-- access_revoked | guest_not_supported | unknown_tool | invalid_arguments |
-- internal_error. It never raises and never returns database error text.
CREATE FUNCTION public.mcp_personal_call(p_tool text, p_arguments jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid;
  v_claims jsonb;
  v_now timestamptz := now();
  v_day date := (v_now AT TIME ZONE 'UTC')::date;
  v_day_start timestamptz := (v_day::timestamp AT TIME ZONE 'UTC');
  v_minute timestamptz := date_trunc('minute', v_now);
  v_settings private.mcp_personal_settings;
  v_calls integer;
  v_shared_calls bigint;
  v_shared_bytes bigint;
  v_tool text := 'unknown';
  v_args jsonb := coalesce(p_arguments, '{}'::jsonb);
  v_client uuid;
  v_guest boolean;
  v_refusal text;
  v_out jsonb;
  v_outcome text;
BEGIN
  -- Gates first: while any of the three is OFF nothing below runs, so nothing
  -- about the caller is read and nothing is written.
  IF NOT (private.site_feature_enabled('ai.external_mcp')
          AND private.site_feature_enabled('mcp.remote')
          AND private.site_feature_enabled('mcp.personal_read')) THEN
    RETURN jsonb_build_object('ok', false, 'code', 'feature_off');
  END IF;

  -- The only identity there is: the verified token's user.
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_signed_in');
  END IF;
  IF p_tool IN ('list_my_goals', 'get_my_progress_summary', 'list_my_due_reviews') THEN
    v_tool := p_tool;
  END IF;

  -- One admission at a time, so concurrent calls cannot overshoot a limit.
  SELECT * INTO v_settings FROM private.mcp_personal_settings WHERE id FOR UPDATE;
  DELETE FROM private.mcp_personal_rate_windows w
   WHERE w.window_start < v_now - interval '2 days';

  SELECT coalesce(sum(u.calls), 0), coalesce(sum(u.bytes_out), 0)
    INTO v_shared_calls, v_shared_bytes
    FROM private.mcp_personal_usage_daily u
   WHERE u.usage_day = v_day
     -- Only admitted calls spend the shared budget, so someone without an
     -- approved client cannot use it up for everyone else.
     AND u.outcome IN ('ok', 'invalid_arguments', 'unknown_tool', 'internal_error');

  IF v_shared_calls >= v_settings.shared_daily_limit
     OR v_shared_bytes >= v_settings.shared_daily_bytes THEN
    v_out := jsonb_build_object('ok', false, 'code', 'over_budget',
      'retry_after_seconds',
      ceil(extract(epoch FROM (v_day_start + interval '1 day' - v_now)))::integer);
  ELSE
    BEGIN
      INSERT INTO private.mcp_personal_rate_windows AS w (user_id, window_kind, window_start, calls)
      VALUES (v_uid, 'minute', v_minute, 1)
      ON CONFLICT (user_id, window_kind, window_start)
        DO UPDATE SET calls = w.calls + 1
      RETURNING w.calls INTO v_calls;
      IF v_calls > v_settings.per_user_minute_limit THEN
        v_out := jsonb_build_object('ok', false, 'code', 'rate_limited',
          'retry_after_seconds',
          greatest(1, ceil(extract(epoch FROM (v_minute + interval '1 minute' - v_now)))::integer));
      ELSE
        INSERT INTO private.mcp_personal_rate_windows AS w (user_id, window_kind, window_start, calls)
        VALUES (v_uid, 'day', v_day_start, 1)
        ON CONFLICT (user_id, window_kind, window_start)
          DO UPDATE SET calls = w.calls + 1
        RETURNING w.calls INTO v_calls;
        IF v_calls > v_settings.per_user_daily_limit THEN
          v_out := jsonb_build_object('ok', false, 'code', 'rate_limited',
            'retry_after_seconds',
            ceil(extract(epoch FROM (v_day_start + interval '1 day' - v_now)))::integer);
        END IF;
      END IF;
    EXCEPTION WHEN foreign_key_violation THEN
      -- The account no longer exists (a token can outlive it by up to an
      -- hour). Nothing is counted and nothing is read.
      RETURN jsonb_build_object('ok', false, 'code', 'session_ended');
    END;
  END IF;

  -- Who may read. Checked against Auth's own tables on every call, so a
  -- revoked approval or an ended session stops the next call even though the
  -- token itself has not expired yet.
  IF v_out IS NULL THEN
    BEGIN
      v_claims := auth.jwt();
      IF coalesce(v_claims->>'client_id', '') = '' THEN
        v_refusal := 'oauth_client_required';
      ELSE
        SELECT s.oauth_client_id INTO v_client
          FROM auth.sessions s
         WHERE s.id::text = v_claims->>'session_id'
           AND s.user_id = v_uid
           AND (s.not_after IS NULL OR s.not_after > v_now);
        IF NOT FOUND THEN
          v_refusal := 'session_ended';
        ELSIF v_client IS NULL THEN
          v_refusal := 'oauth_client_required';
        ELSIF NOT EXISTS (
          SELECT 1
            FROM auth.oauth_consents c
            JOIN auth.oauth_clients k ON k.id = c.client_id
           WHERE c.user_id = v_uid
             AND c.client_id = v_client
             AND c.revoked_at IS NULL
             AND k.deleted_at IS NULL
        ) THEN
          v_refusal := 'access_revoked';
        ELSE
          SELECT u.is_anonymous INTO v_guest FROM auth.users u WHERE u.id = v_uid;
          IF NOT FOUND THEN
            v_refusal := 'session_ended';
          ELSIF v_guest IS DISTINCT FROM false THEN
            v_refusal := 'guest_not_supported';
          END IF;
        END IF;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      -- Unknown means no.
      v_refusal := 'internal_error';
    END;
    IF v_refusal IS NOT NULL THEN
      v_out := jsonb_build_object('ok', false, 'code', v_refusal);
    END IF;
  END IF;

  IF v_out IS NULL THEN
    IF v_tool = 'unknown' THEN
      v_out := jsonb_build_object('ok', false, 'code', 'unknown_tool');
    ELSIF jsonb_typeof(v_args) <> 'object' OR octet_length(v_args::text) > 500 THEN
      v_out := jsonb_build_object('ok', false, 'code', 'invalid_arguments');
    ELSE
      BEGIN
        v_out := CASE v_tool
          WHEN 'list_my_goals' THEN private.mcp_personal_list_goals(v_uid, v_args)
          WHEN 'get_my_progress_summary' THEN private.mcp_personal_progress_summary(v_uid, v_args)
          ELSE private.mcp_personal_due_reviews(v_uid, v_args)
        END;
      EXCEPTION WHEN OTHERS THEN
        -- Nothing about the failure leaves the database.
        v_out := jsonb_build_object('ok', false, 'code', 'internal_error');
      END;
    END IF;
  END IF;

  v_outcome := CASE WHEN (v_out->>'ok')::boolean THEN 'ok' ELSE v_out->>'code' END;
  INSERT INTO private.mcp_personal_usage_daily AS u (usage_day, tool, outcome, calls, bytes_out)
  VALUES (v_day, v_tool, v_outcome, 1, octet_length(v_out::text))
  ON CONFLICT (usage_day, tool, outcome)
    DO UPDATE SET calls = u.calls + 1, bytes_out = u.bytes_out + EXCLUDED.bytes_out;

  RETURN v_out;
END;
$$;

-- Signed-in tokens only. The function itself refuses everything that is not
-- an approved OAuth client's token.
REVOKE ALL ON FUNCTION public.mcp_personal_call(text, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mcp_personal_call(text, jsonb) TO authenticated;

COMMENT ON FUNCTION public.mcp_personal_call(text, jsonb) IS
  'MKT-205 signed-in read-only MCP pilot. Refuses every call unless ai.external_mcp, mcp.remote '
  'and mcp.personal_read are all on; identity is auth.uid() only; requires an approved, unrevoked '
  'OAuth client session; per-person and shared daily limits; reads only the caller''s own rows.';
