-- MKT-205 go-live item 1: outside-client token confinement (20261209020000).
-- Proves: the request guard is installed and every API role can run it; a
-- token that names an OAuth client is refused on table reads, table writes,
-- other functions, the schema root and GraphQL, and passes only on
-- POST /rpc/mcp_personal_call; app sessions, guests, the anonymous key and
-- the service key pass everywhere, as before; the front door refuses a call
-- the guard did not see; the same token reads and writes nothing through
-- storage or realtime policies. No switch is changed.
-- Requests are simulated the way PostgREST, Storage and Realtime make them:
-- the role is switched and the request settings are set. All records are
-- synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(49);

-- Helpers ---------------------------------------------------------------------
-- One Data API request: PostgREST switches to the role, sets these settings
-- and calls the pre-request function. Returns 'passed', or the error.
CREATE FUNCTION pg_temp.request(p_role text, p_claims text, p_method text, p_path text,
                                p_headers text DEFAULT '{}') RETURNS text
LANGUAGE plpgsql AS $$
DECLARE
  v_result text := 'passed';
BEGIN
  PERFORM set_config('request.jwt.claims', p_claims, true);
  PERFORM set_config('request.method', p_method, true);
  PERFORM set_config('request.path', p_path, true);
  PERFORM set_config('request.headers', p_headers, true);
  PERFORM set_config('api_guard.front_door', '', true);
  EXECUTE format('SET LOCAL ROLE %I', p_role);
  BEGIN
    PERFORM api_guard.pre_request();
  EXCEPTION WHEN OTHERS THEN
    v_result := SQLSTATE || ' ' || SQLERRM;
  END;
  RESET ROLE;
  RETURN v_result;
END;
$$;
CREATE FUNCTION pg_temp.claims(p_extra jsonb DEFAULT '{}') RETURNS text LANGUAGE sql AS $$
  SELECT (jsonb_build_object('role', 'authenticated', 'aud', 'authenticated',
            'sub', 'ac207000-0000-4000-8000-000000000001',
            'session_id', 'ac207000-0000-4000-8000-000000000012') || p_extra)::text;
$$;
CREATE FUNCTION pg_temp.client_claims(p_extra jsonb DEFAULT '{}') RETURNS text LANGUAGE sql AS $$
  SELECT pg_temp.claims('{"client_id":"ac207000-0000-4000-8000-0000000000a1",
                          "session_id":"ac207000-0000-4000-8000-000000000011"}'::jsonb || p_extra);
$$;
CREATE TEMP TABLE refusal AS
  SELECT '42501 This access token is limited to the signed-in MCP tools.'::text AS message;
-- Every kind of request the app makes, and the front door.
CREATE TEMP TABLE requests (method text, path text);
INSERT INTO requests VALUES
  ('GET', '/learning_contexts'), ('HEAD', '/learning_contexts'), ('POST', '/learning_contexts'),
  ('PATCH', '/learning_contexts'), ('PUT', '/learning_contexts'), ('DELETE', '/learning_contexts'),
  ('GET', '/rpc/get_site_feature_snapshot'), ('POST', '/rpc/get_site_feature_snapshot'),
  ('POST', '/rpc/delete_my_account'), ('POST', '/rpc/graphql'), ('GET', '/'),
  ('POST', '/rpc/mcp_personal_call');

-- 1. Installed, reachable, nothing switched on -----------------------------------
SELECT is((SELECT string_agg(c, ' ') FROM pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) c
            WHERE s.setrole = 'authenticator'::regrole AND c LIKE 'pgrst.db_pre_request=%'),
  'pgrst.db_pre_request=api_guard.pre_request',
  'The API role has exactly one pre-request function: the guard');
SELECT ok(to_regprocedure('api_guard.pre_request()') IS NOT NULL
          AND (SELECT prorettype = 'void'::regtype AND NOT prosecdef
                 FROM pg_proc WHERE oid = 'api_guard.pre_request()'::regprocedure),
  'The function the setting names exists, returns nothing and runs as the caller');
-- If one of these is ever revoked, every API request from that role fails.
SELECT ok(has_schema_privilege(r, 'api_guard', 'USAGE')
          AND has_function_privilege(r, 'api_guard.pre_request()', 'EXECUTE')
          AND has_function_privilege(r, 'api_guard.outside_client_token()', 'EXECUTE'),
  r || ' can run the guard')
  FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r;
SELECT is((SELECT count(*)::int FROM pg_class c WHERE c.relnamespace = 'api_guard'::regnamespace)
        + (SELECT count(*)::int FROM pg_proc p WHERE p.pronamespace = 'api_guard'::regnamespace
              AND p.proname NOT IN ('pre_request', 'outside_client_token')), 0,
  'The guard schema holds the two functions and nothing else');
-- The guard lets one path through. Another function of the same name, in
-- any schema the API serves, would be reachable by an outside client too.
SELECT is((SELECT string_agg(p.oid::regprocedure::text, ' ') FROM pg_proc p WHERE p.proname = 'mcp_personal_call'),
  'mcp_personal_call(text,jsonb)', 'Exactly one function has the front door''s name');
SELECT is((SELECT string_agg(feature_key || '=' || (enabled OR release_ready), ' ' ORDER BY feature_key)
             FROM private.site_feature_controls
            WHERE feature_key IN ('ai.external_mcp', 'mcp.remote', 'mcp.personal_read')),
  'ai.external_mcp=false mcp.personal_read=false mcp.remote=false',
  'The three MCP switches are still OFF and not release-ready');

-- 2. Ordinary callers pass everywhere ----------------------------------------------
SELECT is((SELECT count(*)::int FROM requests q
            WHERE pg_temp.request('anon', '{"role":"anon"}', q.method, q.path) <> 'passed'), 0,
  'The anonymous key passes on every kind of request');
SELECT is(pg_temp.request('anon', '', 'GET', '/learning_targets'), 'passed',
  'A request with no claims at all passes');
SELECT is((SELECT count(*)::int FROM requests q
            WHERE pg_temp.request('authenticated', pg_temp.claims(), q.method, q.path) <> 'passed'), 0,
  'An app session passes on every kind of request');
SELECT is((SELECT count(*)::int FROM requests q
            WHERE pg_temp.request('authenticated', pg_temp.claims('{"is_anonymous":true}'),
                                  q.method, q.path) <> 'passed'), 0,
  'A guest session passes on every kind of request');
SELECT is((SELECT count(*)::int FROM requests q
            WHERE pg_temp.request('service_role', '{"role":"service_role"}', q.method, q.path) <> 'passed'), 0,
  'The service key passes on every kind of request');
SELECT is(pg_temp.request('authenticated', pg_temp.claims('{"client_id":null}'), 'GET', '/learning_contexts'),
  'passed', 'A null client_id is an app session');
SELECT is(pg_temp.request('authenticated', pg_temp.claims('{"client_id":""}'), 'PATCH', '/learning_contexts'),
  'passed', 'An empty client_id is an app session');
-- user_metadata is the person's own text: it must not be able to trip the guard.
SELECT is(pg_temp.request('authenticated',
            pg_temp.claims('{"user_metadata":{"client_id":"x"},"app_metadata":{"client_id":"y"},
                             "email":"client_id@example.invalid"}'), 'POST', '/learning_contexts'),
  'passed', 'A client_id inside metadata, or the words in an email, do not make a session an outside client');

-- 3. An outside client's token is refused ------------------------------------------
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), 'GET', '/learning_contexts'),
  (SELECT message FROM refusal), 'Refused: a table read');
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), m, '/learning_contexts'),
  (SELECT message FROM refusal), 'Refused: a table write (' || m || ')')
  FROM unnest(ARRAY['POST', 'PATCH', 'PUT', 'DELETE']) m;
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', p),
  (SELECT message FROM refusal), 'Refused: another function (' || p || ')')
  FROM unnest(ARRAY['/rpc/get_site_feature_snapshot', '/rpc/delete_my_account', '/rpc/graphql']) p;
SELECT is((SELECT count(*)::int FROM (VALUES
            ('GET', '/'), ('HEAD', '/learning_contexts'), ('GET', '/rpc/mcp_personal_call'),
            ('HEAD', '/rpc/mcp_personal_call'), ('PUT', '/rpc/mcp_personal_call'),
            ('POST', '/rpc/mcp_personal_call/'), ('POST', '/rpc/mcp_personal_call_v2'),
            ('POST', 'rpc/mcp_personal_call'), ('POST', '/RPC/MCP_PERSONAL_CALL'),
            ('POST', '/rest/v1/rpc/mcp_personal_call'), ('POST', '/mcp_personal_call'),
            ('POST', ''), ('', '/rpc/mcp_personal_call')) AS v (method, path)
            WHERE pg_temp.request('authenticated', pg_temp.client_claims(), v.method, v.path)
                  IS DISTINCT FROM (SELECT message FROM refusal)), 0,
  'Refused: the schema root, other methods on the front door, and every near-miss of its path');
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', '/rpc/mcp_personal_call',
                          '{"content-profile":"graphql_public"}'),
  (SELECT message FROM refusal), 'Refused: the front door''s path in another schema');
-- Anything in client_id other than null or empty is an outside client.
SELECT is((SELECT count(*)::int FROM unnest(ARRAY['7', 'true', 'false', '{}', '[]', '" "']) v
            WHERE pg_temp.request('authenticated', pg_temp.claims(jsonb_build_object('client_id', v::jsonb)),
                                  'GET', '/learning_contexts')
                  IS DISTINCT FROM (SELECT message FROM refusal)), 0,
  'Refused: a client_id of any other type or value');
-- The claim decides, not the role the token carries.
SELECT is((SELECT count(*)::int FROM (VALUES ('anon'), ('service_role')) AS v (r)
            WHERE pg_temp.request(v.r, pg_temp.client_claims(jsonb_build_object('role', v.r)),
                                  'GET', '/learning_contexts')
                  IS DISTINCT FROM (SELECT message FROM refusal)), 0,
  'Refused: whatever role the token names');

-- 4. The same token reaches the front door -----------------------------------------
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', '/rpc/mcp_personal_call'),
  'passed', 'An outside client''s token passes on POST /rpc/mcp_personal_call');
SELECT is(current_setting('api_guard.front_door', true), 'mcp_personal_call',
  'and the guard marks the request for the front door');
SELECT is(pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', '/rpc/mcp_personal_call',
                          '{"content-profile":"public","user-agent":"zq"}'),
  'passed', 'It passes with the public schema named too');
SELECT is(pg_temp.request('authenticated', pg_temp.claims(), 'POST', '/rpc/get_site_feature_snapshot')
          || '/' || current_setting('api_guard.front_door', true), 'passed/',
  'No other request is marked');

-- 5. The front door refuses a call the guard did not see ------------------------------
INSERT INTO auth.users (id, email, is_anonymous) VALUES
 ('ac207000-0000-4000-8000-000000000001', 'mkt207-1@example.invalid', false);
INSERT INTO public.users (id, email) VALUES
 ('ac207000-0000-4000-8000-000000000001', 'mkt207-1@example.invalid')
ON CONFLICT (id) DO NOTHING;
-- Through jsonb, because newer Auth versions require token_endpoint_auth_method
-- and older ones do not have it.
INSERT INTO auth.oauth_clients SELECT (jsonb_populate_record(NULL::auth.oauth_clients, jsonb_build_object(
  'id', v.id, 'client_name', v.name, 'registration_type', 'dynamic', 'client_type', 'confidential',
  'redirect_uris', 'http://localhost/callback', 'grant_types', 'authorization_code',
  'token_endpoint_auth_method', 'client_secret_basic', 'created_at', now(), 'updated_at', now()))).*
FROM (VALUES
  ('ac207000-0000-4000-8000-0000000000a1', 'zq207 host')) AS v(id, name);
INSERT INTO auth.oauth_consents (id, user_id, client_id, scopes) VALUES
 (gen_random_uuid(), 'ac207000-0000-4000-8000-000000000001', 'ac207000-0000-4000-8000-0000000000a1', 'email');
-- 11 through the client, 12 in the app.
INSERT INTO auth.sessions (id, user_id, oauth_client_id) VALUES
 ('ac207000-0000-4000-8000-000000000011', 'ac207000-0000-4000-8000-000000000001',
  'ac207000-0000-4000-8000-0000000000a1'),
 ('ac207000-0000-4000-8000-000000000012', 'ac207000-0000-4000-8000-000000000001', NULL);
CREATE FUNCTION pg_temp.writes() RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$
  SELECT (SELECT count(*) FROM private.mcp_personal_rate_windows)
       + (SELECT count(*) FROM private.mcp_personal_usage_daily);
$$;

-- Still OFF: the switch answers first, with or without the guard.
SELECT pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', '/rpc/mcp_personal_call');
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'While the switches are OFF the front door answers feature_off, as before');
RESET ROLE;

-- In this transaction only.
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('ai.external_mcp', 'mcp.remote', 'mcp.personal_read');

SELECT set_config('request.jwt.claims', pg_temp.client_claims(), true);
SELECT set_config('api_guard.front_door', '', true);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"guard_not_active"}'::jsonb,
  'Switches on, approved client, but the guard did not run: refused');
RESET ROLE;
SELECT is(pg_temp.writes(), 0::bigint, 'and nothing was counted or read for it');

SELECT pg_temp.request('authenticated', pg_temp.client_claims(), 'POST', '/rpc/mcp_personal_call');
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'ok', 'true',
  'The same token, through the guard, reaches the tool');
RESET ROLE;

SELECT pg_temp.request('authenticated', pg_temp.claims(), 'POST', '/rpc/mcp_personal_call');
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'oauth_client_required',
  'An app session through the guard is still refused by the front door itself');
RESET ROLE;

-- 6. Storage ---------------------------------------------------------------------------
-- The Storage API runs a request as the token's role with the same claims
-- setting and relies on these tables' policies. Give signed-in users a
-- bucket they may use, then compare an app session with an outside client.
SELECT is((SELECT count(*)::int FROM pg_policies
            WHERE policyname = 'outside_client_refused' AND permissive = 'RESTRICTIVE' AND cmd = 'ALL'
              AND roles @> '{anon,authenticated}'
              AND qual LIKE '%api_guard.outside_client_token()%'
              AND with_check LIKE '%api_guard.outside_client_token()%'
              AND schemaname || '.' || tablename IN ('storage.objects', 'storage.buckets', 'realtime.messages')),
  3, 'Objects, buckets and realtime messages each carry the restrictive policy for every command');
-- Standing guard: a storage or realtime table that gains a permissive policy
-- must carry the refusal too.
SELECT is((SELECT count(*)::int FROM (SELECT DISTINCT schemaname, tablename FROM pg_policies
                                       WHERE schemaname IN ('storage', 'realtime')
                                         AND permissive = 'PERMISSIVE') t
            WHERE NOT EXISTS (SELECT 1 FROM pg_policies p
                               WHERE p.schemaname = t.schemaname AND p.tablename = t.tablename
                                 AND p.policyname = 'outside_client_refused')), 0,
  'No storage or realtime table has a permissive policy without the refusal');

INSERT INTO storage.buckets (id, name, public) VALUES ('zq207-bucket', 'zq207-bucket', false);
INSERT INTO storage.objects (bucket_id, name) VALUES ('zq207-bucket', 'ac207000/notes.txt');
CREATE POLICY zq207_objects ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'zq207-bucket') WITH CHECK (bucket_id = 'zq207-bucket');
CREATE POLICY zq207_buckets ON storage.buckets FOR SELECT TO authenticated USING (id = 'zq207-bucket');

SELECT set_config('request.jwt.claims', pg_temp.claims(), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::int FROM storage.objects WHERE bucket_id = 'zq207-bucket') || '/'
          || (SELECT count(*)::int FROM storage.buckets WHERE id = 'zq207-bucket'), '1/1',
  'An app session sees the object and the bucket its policies allow');
SELECT lives_ok($$INSERT INTO storage.objects (bucket_id, name) VALUES ('zq207-bucket', 'ac207000/app.txt')$$,
  'and can upload');
RESET ROLE;

SELECT set_config('request.jwt.claims', pg_temp.client_claims(), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*)::int FROM storage.objects) || '/' || (SELECT count(*)::int FROM storage.buckets),
  '0/0', 'An outside client''s token sees no object and no bucket');
SELECT throws_ok($$INSERT INTO storage.objects (bucket_id, name) VALUES ('zq207-bucket', 'ac207000/client.txt')$$,
  '42501', NULL, 'cannot upload');
WITH changed AS (UPDATE storage.objects SET name = name || '.x' WHERE bucket_id = 'zq207-bucket' RETURNING 1),
     gone AS (DELETE FROM storage.objects WHERE bucket_id = 'zq207-bucket' RETURNING 1)
SELECT is((SELECT count(*)::int FROM changed) + (SELECT count(*)::int FROM gone), 0,
  'and cannot overwrite or delete');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM storage.objects WHERE bucket_id = 'zq207-bucket'), 2,
  'Both objects are still there, unchanged');

-- 7. Realtime ----------------------------------------------------------------------------
-- Private channels are authorised by policies on realtime.messages, checked
-- as the token's role with the same claims setting.
CREATE POLICY zq207_messages ON realtime.messages FOR ALL TO authenticated USING (true) WITH CHECK (true);
-- The table is partitioned by day; the Realtime service creates the
-- partitions. Without one for today the row checks cannot run here.
CREATE TEMP TABLE realtime_ready AS
  SELECT EXISTS (SELECT 1 FROM pg_inherits i
                  WHERE i.inhparent = 'realtime.messages'::regclass
                    AND pg_get_expr((SELECT c.relpartbound FROM pg_class c WHERE c.oid = i.inhrelid), i.inhrelid)
                        LIKE '%' || to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD') || ' 00:00:00%') AS ok;
GRANT SELECT ON realtime_ready TO authenticated;
DO $$
BEGIN
  IF (SELECT ok FROM realtime_ready) THEN
    INSERT INTO realtime.messages (topic, extension, event, private, inserted_at)
    VALUES ('zq207-room', 'broadcast', 'zq', true, now() AT TIME ZONE 'UTC');
  END IF;
END;
$$;

SELECT set_config('request.jwt.claims', pg_temp.claims(), true);
SET LOCAL ROLE authenticated;
SELECT CASE WHEN (SELECT ok FROM realtime_ready)
  THEN is((SELECT count(*)::int FROM realtime.messages WHERE topic = 'zq207-room'), 1,
          'An app session may read a private channel its policy allows')
  ELSE skip('no realtime partition for today') END;
RESET ROLE;
SELECT set_config('request.jwt.claims', pg_temp.client_claims(), true);
SET LOCAL ROLE authenticated;
SELECT CASE WHEN (SELECT ok FROM realtime_ready)
  THEN is((SELECT count(*)::int FROM realtime.messages), 0,
          'An outside client''s token reads no private channel')
  ELSE skip('no realtime partition for today') END;
SELECT CASE WHEN (SELECT ok FROM realtime_ready)
  THEN throws_ok($$INSERT INTO realtime.messages (topic, extension, event, private, inserted_at)
                   VALUES ('zq207-room', 'broadcast', 'zq', true, now() AT TIME ZONE 'UTC')$$,
                 '42501', NULL, 'and cannot send on one')
  ELSE skip('no realtime partition for today') END;
RESET ROLE;
-- Database changes are delivered only for published tables, to subscribers
-- who may read the row. Nothing is published today; a table that is must
-- carry the refusal first.
SELECT is((SELECT count(*)::int FROM pg_publication_tables t
            WHERE t.pubname = 'supabase_realtime'
              AND NOT EXISTS (SELECT 1 FROM pg_policies p
                               WHERE p.schemaname = t.schemaname AND p.tablename = t.tablename
                                 AND p.policyname = 'outside_client_refused'
                                 AND p.permissive = 'RESTRICTIVE')), 0,
  'No table is published to realtime without the refusal');

SELECT * FROM finish();
ROLLBACK;
