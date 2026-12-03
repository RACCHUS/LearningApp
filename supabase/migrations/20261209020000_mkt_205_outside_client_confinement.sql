-- MKT-205 go-live item 1: confine an outside client's access token to the
-- signed-in MCP pilot's front door.
--
-- Supabase Auth's OAuth 2.1 server (disabled in production; this migration
-- does not enable it) issues ordinary `authenticated` tokens that carry a
-- `client_id` claim. It has no custom scopes, and its documentation says
-- scopes do not limit API access. Without this migration, a token a learner
-- approved for an outside AI assistant could call the whole Data API, storage
-- and realtime as that learner.
--
-- What this installs:
--   1. api_guard.pre_request, registered as PostgREST's pre-request function.
--      A request whose token names an OAuth client is refused (HTTP 403)
--      unless it is POST /rpc/mcp_personal_call. Every other request returns
--      at once: no table is read and nothing is written.
--   2. Restrictive policies on the storage and realtime tables, which the
--      pre-request function does not cover (Supabase documents that it only
--      applies to the Data API).
--   3. public.mcp_personal_call refuses to serve unless the pre-request
--      function ran for this request, so the pilot cannot work on an API where
--      the confinement is not active.
--
-- Chosen over a custom access-token hook that changes the token's role:
-- Supabase's hook schema allows only `anon` and `authenticated` as the role,
-- a hook is switched on outside the database (so it can be silently absent),
-- and it runs at every sign-in for every user.
--
-- Additive. Changes no feature key. Tokens without a `client_id` (every app
-- session, every guest, the anonymous key and the service key) are not
-- affected. Record: docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md.

-- 1. The guard -------------------------------------------------------------------

-- Not exposed by the Data API (only `public` and `graphql_public` are).
-- PostgREST calls the pre-request function as the request's own role, so the
-- three API roles need to reach it.
CREATE SCHEMA api_guard;
REVOKE ALL ON SCHEMA api_guard FROM PUBLIC;
GRANT USAGE ON SCHEMA api_guard TO anon, authenticated, service_role;

-- True when the request's verified token was issued to an OAuth client.
-- A missing, null or empty `client_id` is an ordinary session; any other
-- value is an outside client.
CREATE FUNCTION api_guard.outside_client_token()
RETURNS boolean LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT coalesce(
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb -> 'client_id')
      NOT IN ('null'::jsonb, '""'::jsonb),
    false);
$$;

-- Runs before every Data API request, after PostgREST has set the role and
-- the request settings. It reads settings only.
CREATE FUNCTION api_guard.pre_request()
RETURNS void LANGUAGE plpgsql SET search_path = ''
AS $$
DECLARE
  v_front_door boolean;
BEGIN
  v_front_door :=
    coalesce(current_setting('request.method', true), '') = 'POST'
    AND coalesce(current_setting('request.path', true), '') = '/rpc/mcp_personal_call'
    AND coalesce(
      nullif(current_setting('request.headers', true), '')::jsonb ->> 'content-profile',
      'public') = 'public';

  IF v_front_door THEN
    -- Tells public.mcp_personal_call that this function ran for this request.
    PERFORM set_config('api_guard.front_door', 'mcp_personal_call', true);
    RETURN;
  END IF;

  IF api_guard.outside_client_token() THEN
    RAISE EXCEPTION 'This access token is limited to the signed-in MCP tools.'
      USING ERRCODE = '42501',
            HINT = 'Tokens issued to an outside client can only call rpc/mcp_personal_call.';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION api_guard.outside_client_token(), api_guard.pre_request() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api_guard.outside_client_token(), api_guard.pre_request()
  TO anon, authenticated, service_role;

COMMENT ON SCHEMA api_guard IS
  'MKT-205: request guard for the Data API. Not exposed. Holds the pre-request function.';
COMMENT ON FUNCTION api_guard.pre_request() IS
  'PostgREST pre-request function (pgrst.db_pre_request on role authenticator). Refuses any '
  'request whose token carries an OAuth client_id unless it is POST /rpc/mcp_personal_call. '
  'Dropping or renaming it without resetting the role setting breaks every API request.';
COMMENT ON FUNCTION api_guard.outside_client_token() IS
  'True when the request token was issued to an OAuth client (non-empty client_id claim).';

-- 2. Register it -----------------------------------------------------------------

-- Never replace a pre-request function someone else installed.
DO $$
DECLARE
  v_existing text;
BEGIN
  SELECT string_agg(c, ', ') INTO v_existing
    FROM pg_catalog.pg_db_role_setting s
    CROSS JOIN LATERAL unnest(s.setconfig) AS c
   WHERE s.setrole = 'authenticator'::regrole
     AND c LIKE 'pgrst.db_pre_request=%'
     AND c <> 'pgrst.db_pre_request=api_guard.pre_request';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'authenticator already has %; refusing to replace it', v_existing;
  END IF;
END;
$$;

ALTER ROLE authenticator SET pgrst.db_pre_request = 'api_guard.pre_request';
NOTIFY pgrst, 'reload config';

-- 3. Storage and realtime --------------------------------------------------------

-- Both services run a user's request as that user's role with the token's
-- claims set, and decide access with row-level security on these tables. A
-- restrictive policy is ANDed with every permissive one, present or future.
DO $$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'storage.objects', 'storage.buckets', 'storage.s3_multipart_uploads',
    'storage.s3_multipart_uploads_parts', 'storage.prefixes', 'storage.buckets_analytics',
    'realtime.messages'
  ] LOOP
    -- The set of storage tables differs between storage versions.
    IF to_regclass(v_table) IS NULL THEN
      IF v_table IN ('storage.objects', 'storage.buckets', 'realtime.messages') THEN
        RAISE EXCEPTION 'expected table % is missing', v_table;
      END IF;
      CONTINUE;
    END IF;
    EXECUTE format(
      'CREATE POLICY outside_client_refused ON %s AS RESTRICTIVE FOR ALL TO anon, authenticated '
      'USING (NOT (SELECT api_guard.outside_client_token())) '
      'WITH CHECK (NOT (SELECT api_guard.outside_client_token()))',
      v_table);
  END LOOP;
END;
$$;

-- 4. The front door requires the guard --------------------------------------------

-- Same function as 20261203050000 with one added check, marked below: after
-- the switches and before anything about the caller is read, it requires the
-- marker api_guard.pre_request sets. An API that does not run the guard
-- (setting removed, in-database configuration disabled) cannot serve the
-- pilot. A caller cannot set the marker through the Data API.
--
-- Returns {"ok": true, "result": {...}} or {"ok": false, "code": "..."} with
-- code feature_off | guard_not_active | not_signed_in | over_budget |
-- rate_limited (+ retry_after_seconds) | oauth_client_required |
-- session_ended | access_revoked | guest_not_supported | unknown_tool |
-- invalid_arguments | internal_error. It never raises and never returns
-- database error text.
CREATE OR REPLACE FUNCTION public.mcp_personal_call(p_tool text, p_arguments jsonb DEFAULT '{}'::jsonb)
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

  -- Added in 20261209020000: the request guard must have run for this request.
  IF current_setting('api_guard.front_door', true) IS DISTINCT FROM 'mcp_personal_call' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'guard_not_active');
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

REVOKE ALL ON FUNCTION public.mcp_personal_call(text, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mcp_personal_call(text, jsonb) TO authenticated;

COMMENT ON FUNCTION public.mcp_personal_call(text, jsonb) IS
  'MKT-205 signed-in read-only MCP pilot. Refuses every call unless ai.external_mcp, mcp.remote '
  'and mcp.personal_read are all on and the request guard api_guard.pre_request ran; identity is '
  'auth.uid() only; requires an approved, unrevoked OAuth client session; per-person and shared '
  'daily limits; reads only the caller''s own rows.';
