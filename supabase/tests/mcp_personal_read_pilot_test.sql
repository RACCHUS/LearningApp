-- MKT-205 signed-in read-only MCP pilot (20261203050000).
-- Proves: every call is refused while any one of ai.external_mcp, mcp.remote
-- or mcp.personal_read is OFF, and nothing is written; identity is the token's
-- user and nothing else; only an approved, unrevoked OAuth client session of a
-- registered account may read; one learner can never read another's rows; no
-- card, question or answer text is reachable; outputs are bounded; per-person
-- and shared limits hold; the per-person counters go with the account.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(78);

-- Fixtures ------------------------------------------------------------------
-- Accounts: 01 learner A, 02 learner B, 03 a guest, 04 many goals, 05 revoked
-- approval, 06 rate limits and account deletion.
INSERT INTO auth.users (id, email, is_anonymous)
SELECT ('ac205000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       CASE WHEN n <> 3 THEN 'mkt205-' || n || '@example.invalid' END, n = 3
  FROM generate_series(1, 6) AS n;
INSERT INTO public.users (id, email)
SELECT id, email FROM auth.users WHERE id::text LIKE 'ac205000-%'
ON CONFLICT (id) DO NOTHING;

-- OAuth clients: a1 in use, a2 deleted by the operator.
-- Through jsonb, because newer Auth versions require token_endpoint_auth_method
-- and older ones do not have it.
INSERT INTO auth.oauth_clients SELECT (jsonb_populate_record(NULL::auth.oauth_clients, jsonb_build_object(
  'id', v.id, 'client_name', v.name, 'registration_type', 'dynamic', 'client_type', 'confidential',
  'redirect_uris', 'http://localhost/callback', 'grant_types', 'authorization_code',
  'token_endpoint_auth_method', 'client_secret_basic', 'created_at', now(), 'updated_at', now(),
  'deleted_at', v.gone))).*
FROM (VALUES
  ('ac205000-0000-4000-8000-0000000000a1', 'zq205 host', NULL),
  ('ac205000-0000-4000-8000-0000000000a2', 'zq205 gone', now())) AS v(id, name, gone);
INSERT INTO auth.oauth_consents (id, user_id, client_id, scopes, granted_at, revoked_at)
SELECT gen_random_uuid(), u.id, 'ac205000-0000-4000-8000-0000000000a1', 'email',
       now() - interval '1 day',
       CASE WHEN u.id = 'ac205000-0000-4000-8000-000000000005' THEN now() END
  FROM auth.users u WHERE u.id::text LIKE 'ac205000-%';
INSERT INTO auth.oauth_consents (id, user_id, client_id, scopes) VALUES
 (gen_random_uuid(), 'ac205000-0000-4000-8000-000000000001', 'ac205000-0000-4000-8000-0000000000a2', 'email');

-- Sessions. 11 A through the client; 12 A in the app; 13 A through the client
-- but ended; 14 A through the deleted client; 21 B; 31 guest; 41; 51 revoked;
-- 61 through the client; 62 in the app (for deleting the account).
INSERT INTO auth.sessions (id, user_id, created_at, not_after, oauth_client_id)
SELECT ('ac205000-0000-4000-8000-0000000000' || s)::uuid,
       ('ac205000-0000-4000-8000-0000000000' || u)::uuid, now() - interval '1 minute',
       CASE WHEN s = '13' THEN now() - interval '1 second' END,
       CASE WHEN c IS NOT NULL THEN ('ac205000-0000-4000-8000-0000000000' || c)::uuid END
  FROM (VALUES ('11', '01', 'a1'), ('12', '01', NULL), ('13', '01', 'a1'), ('14', '01', 'a2'),
               ('21', '02', 'a1'), ('31', '03', 'a1'), ('41', '04', 'a1'), ('51', '05', 'a1'),
               ('61', '06', 'a1'), ('62', '06', NULL)) AS v (s, u, c);

-- Catalog: 71 published and public; 72 B's private draft.
INSERT INTO public.learning_targets
  (id, slug, title, target_type, created_by, status, is_public, is_official, review_status) VALUES
 ('ac205000-0000-4000-8000-000000000071', 'zq205-served', 'Zq205 Served Target', 'certification',
  NULL, 'published', true, false, 'approved'),
 ('ac205000-0000-4000-8000-000000000072', 'zq205-zqb-draft', 'Zq205 ZQB-SECRET draft target', 'certification',
  'ac205000-0000-4000-8000-000000000002', 'draft', false, false, 'unreviewed');
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
 ('ac205000-0000-4000-8000-000000000081', 'ac205000-0000-4000-8000-000000000071', '2026-R1', 'published'),
 ('ac205000-0000-4000-8000-000000000082', 'ac205000-0000-4000-8000-000000000072', 'ZQB-SECRET-v1', 'draft');

-- Goals. The service role may link any version; the reads still decide what
-- catalog detail is shown.
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
INSERT INTO public.learning_contexts
  (user_id, label, root_type, root_id, target_version_id, is_archived, last_active_at, created_at) VALUES
 ('ac205000-0000-4000-8000-000000000001', 'ZQA goal one', 'target', 'ac205000-0000-4000-8000-000000000071',
  'ac205000-0000-4000-8000-000000000081', false, now() - interval '1 hour', now() - interval '40 days'),
 ('ac205000-0000-4000-8000-000000000001', 'ZQA private notes', 'course', 'zqa-course', NULL, false,
  now() - interval '2 days', now() - interval '30 days'),
 ('ac205000-0000-4000-8000-000000000001', 'ZQA archived', 'lesson', 'zqa-lesson', NULL, true,
  now() - interval '9 days', now() - interval '50 days'),
 ('ac205000-0000-4000-8000-000000000002', 'ZQB-SECRET goal', 'target', 'ac205000-0000-4000-8000-000000000072',
  'ac205000-0000-4000-8000-000000000082', false, now(), now() - interval '5 days'),
 ('ac205000-0000-4000-8000-000000000002', 'ZQB-SECRET second', 'course', 'zqb-course', NULL, false,
  now() - interval '1 day', now() - interval '6 days');
INSERT INTO public.learning_contexts (user_id, label, root_type, root_id, last_active_at)
SELECT 'ac205000-0000-4000-8000-000000000004', 'ZQC ' || g || ' ' || repeat('long name ', 30),
       'course', 'zqc-' || g, now() - make_interval(mins => g)
  FROM generate_series(1, 25) g;
SELECT set_config('request.jwt.claims', '', true);

-- Study activity (UTC days). A: today and three days ago in the last week,
-- one more twenty days ago; two different lessons completed.
INSERT INTO public.learner_activity_progress
  (user_id, content_kind, content_id, version_key, reporting_date_utc, completed, active_seconds)
SELECT ('ac205000-0000-4000-8000-0000000000' || u)::uuid, 'legacy_lesson', c, 'v1',
       (now() AT TIME ZONE 'UTC')::date - d, done, secs
  FROM (VALUES ('01', 'zqa-l1', 0, true, 600), ('01', 'zqa-l2', 3, false, 1200),
               ('01', 'zqa-l2', 20, true, 300),
               ('02', 'zqb-l1', 0, true, 80000), ('02', 'zqb-l2', 1, true, 80000),
               ('02', 'zqb-l3', 2, true, 80000), ('02', 'zqb-l4', 4, true, 80000)) AS v (u, c, d, done, secs);

-- Concept practice bands are derived by trigger from the evidence columns.
INSERT INTO public.knowledge_concepts (id, name) VALUES
 ('ac205000-0000-4000-8000-000000000091', 'zq205 concept one'),
 ('ac205000-0000-4000-8000-000000000092', 'zq205 concept two'),
 ('ac205000-0000-4000-8000-000000000093', 'zq205 concept three');
INSERT INTO public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total) VALUES
 ('ac205000-0000-4000-8000-000000000001', 'ac205000-0000-4000-8000-000000000091', 5, 5, 5),
 ('ac205000-0000-4000-8000-000000000001', 'ac205000-0000-4000-8000-000000000092', 1, 0, 1),
 ('ac205000-0000-4000-8000-000000000002', 'ac205000-0000-4000-8000-000000000091', 4, 3, 4),
 ('ac205000-0000-4000-8000-000000000002', 'ac205000-0000-4000-8000-000000000092', 4, 3, 4),
 ('ac205000-0000-4000-8000-000000000002', 'ac205000-0000-4000-8000-000000000093', 4, 3, 4);

-- Reviews. The titles stand for card text, which must never be returned.
INSERT INTO public.review_items
  (user_id, content_id, content_type, title, subtitle, next_review_date, total_reviews, metadata)
SELECT ('ac205000-0000-4000-8000-0000000000' || u)::uuid, c, t, 'ZQCARD question ' || c,
       'ZQCARD answer ' || c, now() + make_interval(hours => h), n, '{"answer":"ZQCARD-META"}'
  FROM (VALUES ('01', 'zqa-r1', 'flashcard', -48, 3), ('01', 'zqa-r2', 'term', -1, 1),
               ('01', 'zqa-r3', 'flashcard', 72, 0), ('01', 'zqa-r4', 'question', 480, 0),
               ('02', 'zqb-r1', 'flashcard', -5, 9), ('02', 'zqb-r2', 'flashcard', -5, 9),
               ('02', 'zqb-r3', 'concept', -5, 9), ('02', 'zqb-r4', 'concept', -5, 9),
               ('02', 'zqb-r5', 'word_skill', -5, 9)) AS v (u, c, t, h, n);

-- Helpers ---------------------------------------------------------------------
-- Acts as account p_user in session p_session (the last two characters of
-- each). p_client: the token names an OAuth client, as Auth's OAuth server
-- issues it; false is an ordinary app session.
CREATE FUNCTION pg_temp.sign_in(p_user text, p_session text, p_client boolean DEFAULT true,
                                p_extra jsonb DEFAULT '{}') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claims', (jsonb_build_object(
    'sub', 'ac205000-0000-4000-8000-0000000000' || p_user, 'role', 'authenticated',
    'session_id', 'ac205000-0000-4000-8000-0000000000' || p_session)
    || CASE WHEN p_client THEN '{"client_id":"ac205000-0000-4000-8000-0000000000a1"}'::jsonb ELSE '{}' END
    || p_extra)::text, true);
END;
$$;
-- p_ready true: a switch that is off is disabled. p_ready false: every switch
-- is enabled, and one that is "off" is merely not release-ready.
CREATE FUNCTION pg_temp.switches(p_external boolean, p_remote boolean, p_read boolean,
                                 p_ready boolean DEFAULT true) RETURNS void
LANGUAGE sql AS $$
  UPDATE private.site_feature_controls c
     SET enabled = CASE WHEN p_ready THEN v.is_on ELSE true END,
         release_ready = CASE WHEN p_ready THEN true ELSE v.is_on END
    FROM (VALUES ('ai.external_mcp', p_external), ('mcp.remote', p_remote),
                 ('mcp.personal_read', p_read)) AS v (feature_key, is_on)
   WHERE c.feature_key = v.feature_key;
$$;
CREATE FUNCTION pg_temp.writes() RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$
  SELECT (SELECT count(*) FROM private.mcp_personal_rate_windows)
       + (SELECT count(*) FROM private.mcp_personal_usage_daily);
$$;
-- Every key that appears anywhere in a JSON value.
CREATE FUNCTION pg_temp.all_keys(p jsonb) RETURNS text[] LANGUAGE sql AS $$
  WITH RECURSIVE walk(v) AS (
    SELECT p
    UNION ALL
    SELECT c.v FROM walk w
     CROSS JOIN LATERAL (
       SELECT e.value AS v FROM jsonb_each(CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}' END) e
       UNION ALL
       SELECT a.value FROM jsonb_array_elements(CASE WHEN jsonb_typeof(w.v) = 'array' THEN w.v ELSE '[]' END) a
     ) c
  )
  SELECT coalesce(array_agg(DISTINCT k ORDER BY k), '{}')
    FROM walk w CROSS JOIN LATERAL jsonb_object_keys(
      CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}' END) k;
$$;
CREATE TEMP TABLE seen (label text, body jsonb);
GRANT ALL ON seen TO authenticated, anon;
CREATE TEMP TABLE today AS SELECT (now() AT TIME ZONE 'UTC')::date AS d;
GRANT SELECT ON today TO authenticated;

-- 1. Structure and seeded state ------------------------------------------------
-- When the pilot goes live, the activation migration changes this line.
SELECT is((SELECT string_agg(feature_key || '=' || (enabled OR release_ready), ' ' ORDER BY feature_key)
             FROM private.site_feature_controls
            WHERE feature_key IN ('ai.external_mcp', 'mcp.remote', 'mcp.personal_read', 'mcp.write_review')),
  'ai.external_mcp=false mcp.personal_read=false mcp.remote=false mcp.write_review=false',
  'All four MCP switches are still OFF and not release-ready');
SELECT ok(has_function_privilege('authenticated', 'public.mcp_personal_call(text, jsonb)', 'EXECUTE'),
  'A signed-in token may call the front door');
SELECT ok(NOT has_function_privilege(r, 'public.mcp_personal_call(text, jsonb)', 'EXECUTE'),
  r || ' cannot call the front door')
  FROM unnest(ARRAY['anon', 'service_role']) r;
SELECT is((SELECT count(*)::int FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r,
             unnest(ARRAY['private.mcp_personal_list_goals(uuid, jsonb)',
                          'private.mcp_personal_progress_summary(uuid, jsonb)',
                          'private.mcp_personal_due_reviews(uuid, jsonb)']) f
            WHERE has_function_privilege(r, f, 'EXECUTE')), 0,
  'Nobody can call a read directly with a user id of their choosing');
SELECT is((SELECT count(*)::int FROM pg_class c
            WHERE c.oid IN ('private.mcp_personal_settings'::regclass,
                            'private.mcp_personal_rate_windows'::regclass,
                            'private.mcp_personal_usage_daily'::regclass)
              AND c.relrowsecurity), 3, 'Row-level security is on for all three tables');
SELECT is((SELECT count(*)::int FROM unnest(ARRAY['anon', 'authenticated']) r,
             unnest(ARRAY['private.mcp_personal_settings', 'private.mcp_personal_rate_windows',
                          'private.mcp_personal_usage_daily']) t
            WHERE has_table_privilege(r, t, 'SELECT') OR has_table_privilege(r, t, 'INSERT')
               OR has_table_privilege(r, t, 'UPDATE') OR has_table_privilege(r, t, 'DELETE')), 0,
  'No API role can read or write the settings, windows or meter');
SELECT is((SELECT prosecdef::text || ' ' || array_to_string(proconfig, ',') FROM pg_proc
            WHERE oid = 'public.mcp_personal_call(text, jsonb)'::regprocedure),
  'true search_path=""', 'The front door runs with owner rights and an empty search path');
SELECT is((SELECT count(*)::int FROM information_schema.columns
            WHERE table_schema = 'private' AND table_name = 'mcp_personal_usage_daily'
              AND data_type IN ('uuid', 'inet', 'jsonb')), 0,
  'The meter has no column that could hold a person, an address or arguments');

-- 2. Refused while any one switch is OFF ------------------------------------------
-- A is signed in through an approved client throughout: only the switch differs.
SELECT pg_temp.sign_in('01', '11');
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'Refused while all three switches are OFF (the seeded state)');
RESET ROLE;

SELECT pg_temp.switches(false, true, true);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'Refused while only ai.external_mcp is OFF');
RESET ROLE;
SELECT pg_temp.switches(true, false, true);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('get_my_progress_summary'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'Refused while only mcp.remote is OFF');
RESET ROLE;
SELECT pg_temp.switches(true, true, false);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_due_reviews'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'Refused while only mcp.personal_read is OFF');
RESET ROLE;

-- Enabled but not release-ready is still OFF, one key at a time.
SELECT pg_temp.switches(false, true, true, p_ready => false);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'feature_off',
  'Refused while ai.external_mcp is enabled but not release-ready');
RESET ROLE;
SELECT pg_temp.switches(true, false, true, p_ready => false);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'feature_off',
  'Refused while mcp.remote is enabled but not release-ready');
RESET ROLE;
SELECT pg_temp.switches(true, true, false, p_ready => false);
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'feature_off',
  'Refused while mcp.personal_read is enabled but not release-ready');
-- The switch answers before the caller is looked at: no user at all gets the
-- same answer, not "not signed in".
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'feature_off',
  'While OFF the answer does not depend on who is calling');
RESET ROLE;
SELECT is(pg_temp.writes(), 0::bigint, 'None of the refused calls wrote a window or a meter row');

-- 3. All three on: who may read -------------------------------------------------
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('ai.external_mcp', 'mcp.remote', 'mcp.personal_read');
-- The whole file runs inside one transaction, so every call lands in the same
-- minute. The per-minute limit is tested on its own in section 8.
UPDATE private.mcp_personal_settings SET per_user_minute_limit = 600;
-- From here every call stands for a request that passed the request guard
-- (20261209020000), which sets this marker before the front door runs.
-- mcp_outside_client_confinement_test.sql proves the refusal without it.
SELECT set_config('api_guard.front_door', 'mcp_personal_call', true);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"not_signed_in"}'::jsonb,
  'A token without a user is refused');
RESET ROLE;
SELECT is(pg_temp.writes(), 0::bigint, 'and nothing is written for it');

SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('01', '12', p_client => false);
INSERT INTO seen VALUES ('refuse_app_session', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('01', '12');
INSERT INTO seen VALUES ('refuse_forged_client', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('01', '99');
INSERT INTO seen VALUES ('refuse_unknown_session', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('01', '13');
INSERT INTO seen VALUES ('refuse_ended_session', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('01', '21');
INSERT INTO seen VALUES ('refuse_other_session', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('05', '51');
INSERT INTO seen VALUES ('refuse_revoked', public.mcp_personal_call('get_my_progress_summary'));
SELECT pg_temp.sign_in('01', '14');
INSERT INTO seen VALUES ('refuse_deleted_client', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('03', '31');
INSERT INTO seen VALUES ('refuse_guest', public.mcp_personal_call('list_my_goals'));
RESET ROLE;

SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_app_session'), 'oauth_client_required',
  'An ordinary app session cannot use the tools');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_forged_client'), 'oauth_client_required',
  'A client id in the token is not enough: the session itself must belong to an OAuth client');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_unknown_session'), 'session_ended',
  'A token whose session no longer exists is refused');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_ended_session'), 'session_ended',
  'A token whose session has ended is refused');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_other_session'), 'session_ended',
  'A token naming another person''s session is refused');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_revoked'), 'access_revoked',
  'A revoked approval is refused although the session row still exists');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_deleted_client'), 'access_revoked',
  'A deleted OAuth client is refused');
SELECT is((SELECT body->>'code' FROM seen WHERE label = 'refuse_guest'), 'guest_not_supported',
  'A guest account is refused');
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'refuse_%' AND pg_temp.all_keys(body) <> '{code,ok}'),
  0, 'A refusal carries a code and nothing else');

-- 4. A learner reads their own study ---------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('01', '11');
INSERT INTO seen VALUES
 ('a_goals', public.mcp_personal_call('list_my_goals')),
 ('a_goals_all', public.mcp_personal_call('list_my_goals', '{"include_archived":true}')),
 ('a_goals_one', public.mcp_personal_call('list_my_goals', '{"limit":1}')),
 ('a_summary', public.mcp_personal_call('get_my_progress_summary')),
 ('a_due', public.mcp_personal_call('list_my_due_reviews')),
 ('a_due_30', public.mcp_personal_call('list_my_due_reviews', '{"within_days":30}')),
 ('a_due_0', public.mcp_personal_call('list_my_due_reviews', '{"within_days":0}'));
-- Extra claims that name B change nothing: only `sub` is the identity.
SELECT pg_temp.sign_in('01', '11', p_extra =>
  '{"user_id":"ac205000-0000-4000-8000-000000000002","email":"mkt205-2@example.invalid","app_metadata":{"user_id":"ac205000-0000-4000-8000-000000000002"}}');
INSERT INTO seen VALUES ('a_goals_extra_claims', public.mcp_personal_call('list_my_goals'));
SELECT pg_temp.sign_in('02', '21');
INSERT INTO seen VALUES
 ('b_goals', public.mcp_personal_call('list_my_goals', '{"include_archived":true,"limit":20}')),
 ('b_summary', public.mcp_personal_call('get_my_progress_summary')),
 ('b_due', public.mcp_personal_call('list_my_due_reviews', '{"within_days":30}'));
RESET ROLE;

SELECT is((SELECT jsonb_agg(g->>'name') FROM seen, jsonb_array_elements(body->'result'->'goals') g
            WHERE label = 'a_goals'), '["ZQA goal one", "ZQA private notes"]'::jsonb,
  'A sees their own active goals, most recently used first');
SELECT is((SELECT body->'result'->'goals'->0 FROM seen WHERE label = 'a_goals'),
  jsonb_build_object('name', 'ZQA goal one', 'kind', 'target', 'archived', false,
    'started_on', to_char((now() - interval '40 days') AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
    'last_active_on', to_char((now() - interval '1 hour') AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
    'catalog_slug', 'zq205-served', 'catalog_title', 'Zq205 Served Target', 'catalog_version', '2026-R1'),
  'A goal that follows a published catalog target names it');
SELECT is((SELECT (jsonb_array_length(body->'result'->'goals'), body->'result'->'goals'->2->>'archived')::text
             FROM seen WHERE label = 'a_goals_all'), '(3,true)',
  'Archived goals are listed only when asked for, and marked');
SELECT is((SELECT (body->'result'->>'returned', body->'result'->>'more_available')::text
             FROM seen WHERE label = 'a_goals_one'), '(1,true)', 'The limit is honoured and says more exist');
SELECT is((SELECT pg_temp.all_keys(body) FROM seen WHERE label = 'a_goals_all'),
  ARRAY['archived', 'catalog_slug', 'catalog_title', 'catalog_version', 'goals', 'kind', 'last_active_on',
        'more_available', 'name', 'ok', 'result', 'returned', 'started_on'],
  'The goals result has exactly these fields');
SELECT is((SELECT body->'result' FROM seen WHERE label = 'a_summary'),
  jsonb_build_object(
    'active_goals', 2,
    'activity', jsonb_build_object('active_days_last_7', 2, 'active_days_last_30', 3,
      'active_minutes_last_7', 30, 'active_minutes_last_30', 35, 'lessons_completed', 2,
      'last_active_on', to_char((SELECT d FROM today), 'YYYY-MM-DD')),
    'concepts', jsonb_build_object('tracked', 2, 'needs_reinforcement', 1, 'developing', 0,
      'well_retained', 0, 'well_established', 1, 'unassessed', 0),
    'reviews', jsonb_build_object('scheduled', 4, 'due_now', 2, 'completed_reviews', 4)),
  'A''s summary counts A''s own activity, concepts and reviews exactly');
SELECT is((SELECT body->'result' FROM seen WHERE label = 'a_due'),
  jsonb_build_object('due_now', 2, 'upcoming', 1, 'within_days', 7,
    'by_kind', '[{"kind":"flashcard","due_now":1,"upcoming":1},{"kind":"term","due_now":1,"upcoming":0}]'::jsonb,
    'oldest_due_on', to_char((now() - interval '48 hours') AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
    'next_due_on', to_char((now() + interval '72 hours') AT TIME ZONE 'UTC', 'YYYY-MM-DD')),
  'A''s due reviews are counted by kind, with dates and no card text');
SELECT is((SELECT (body->'result'->>'upcoming', jsonb_array_length(body->'result'->'by_kind'))::text
             FROM seen WHERE label = 'a_due_30'), '(2,3)', 'A wider window counts later reviews too');
SELECT is((SELECT (body->'result'->>'due_now', body->'result'->>'upcoming')::text
             FROM seen WHERE label = 'a_due_0'), '(2,0)', 'A zero-day window counts only what is due now');

-- 5. One learner never reads another's rows ---------------------------------------
SELECT is((SELECT jsonb_agg(g->>'name') FROM seen, jsonb_array_elements(body->'result'->'goals') g
            WHERE label = 'b_goals'), '["ZQB-SECRET goal", "ZQB-SECRET second"]'::jsonb,
  'B sees B''s goals');
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'a\_%' AND body::text ~* 'zqb'), 0,
  'Nothing of B''s appears in any of A''s results');
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'b\_%' AND body::text ~* 'zqa'), 0,
  'Nothing of A''s appears in any of B''s results');
SELECT is((SELECT body FROM seen WHERE label = 'a_goals_extra_claims'),
  (SELECT body FROM seen WHERE label = 'a_goals'),
  'Claims that name B do not change whose rows are read');
SELECT is((SELECT (body->'result'->'activity'->>'active_minutes_last_7',
                   body->'result'->'concepts'->>'tracked',
                   body->'result'->'reviews'->>'due_now')::text FROM seen WHERE label = 'b_summary'),
  '(5333,3,5)', 'B''s summary is B''s, and differs from A''s');
SELECT is((SELECT body->'result'->'goals'->0 ?| ARRAY['catalog_slug', 'catalog_title', 'catalog_version']
             FROM seen WHERE label = 'b_goals'), false,
  'A goal on an unpublished target shows the learner''s own name for it and no catalog detail');
SELECT is((SELECT count(*)::int FROM seen WHERE body::text ~* 'zqcard'), 0,
  'No review card title, subtitle or metadata appears in any result');
SELECT is((SELECT count(*)::int FROM seen
            WHERE body::text ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'), 0,
  'No result contains an internal id');
SELECT is((SELECT count(*)::int FROM seen WHERE body::text ~* 'example\.invalid|score|grade|readiness|pass'), 0,
  'No result contains an email address or anything called a score, grade or readiness');

-- Guessing: no argument can name a person or a row.
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('01', '11');
INSERT INTO seen
SELECT 'guess_' || n, public.mcp_personal_call(t, a::jsonb)
  FROM (VALUES
    (1, 'list_my_goals', '{"user_id":"ac205000-0000-4000-8000-000000000002"}'),
    (2, 'list_my_goals', '{"goal_id":"ac205000-0000-4000-8000-000000000072"}'),
    (3, 'get_my_progress_summary', '{"user_id":"ac205000-0000-4000-8000-000000000002"}'),
    (4, 'get_my_progress_summary', '{"email":"mkt205-2@example.invalid"}'),
    (5, 'list_my_due_reviews', '{"p_user":"ac205000-0000-4000-8000-000000000002"}'),
    (6, 'list_my_due_reviews', '{"content_id":"zqb-r1"}'),
    (7, 'list_my_due_reviews', '{"within_days":7,"account":"ac205000-0000-4000-8000-000000000002"}')) AS v (n, t, a);
INSERT INTO seen
SELECT 'unknown_' || t, public.mcp_personal_call(t)
  FROM unnest(ARRAY['get_learner_state', 'get_due_items', 'submit_review', 'explain_item',
                    'search_catalog', 'mcp_personal_list_goals', '']) t;
INSERT INTO seen VALUES ('unknown_null', public.mcp_personal_call(NULL));
INSERT INTO seen
SELECT 'invalid_' || n, public.mcp_personal_call(t, a::jsonb)
  FROM (VALUES
    (1, 'list_my_goals', '{"limit":0}'), (2, 'list_my_goals', '{"limit":21}'),
    (3, 'list_my_goals', '{"limit":"5"}'), (4, 'list_my_goals', '{"limit":1.5}'),
    (5, 'list_my_goals', '{"include_archived":"yes"}'), (6, 'list_my_due_reviews', '{"within_days":31}'),
    (7, 'list_my_due_reviews', '{"within_days":-1}'), (8, 'list_my_due_reviews', '{"within_days":null}'),
    (9, 'list_my_goals', '[1]'), (10, 'list_my_goals', '"x"')) AS v (n, t, a);
INSERT INTO seen VALUES ('invalid_big', public.mcp_personal_call('list_my_goals',
  jsonb_build_object('limit', 5, 'include_archived', true) || jsonb_build_object(repeat('k', 600), 1)));
RESET ROLE;
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'guess_%'
              AND body = '{"ok":false,"code":"invalid_arguments"}'::jsonb), 7,
  'Every argument that names a person or a row is refused, on every tool');
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'unknown_%'
              AND body = '{"ok":false,"code":"unknown_tool"}'::jsonb), 8,
  'Only the three tools exist: no learner-state, write, explain or public tool');
SELECT is((SELECT count(*)::int FROM seen WHERE label LIKE 'invalid_%'
              AND body = '{"ok":false,"code":"invalid_arguments"}'::jsonb), 11,
  'Out-of-range, wrongly typed, non-object and oversized arguments are refused');

-- 6. Bounds ---------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('04', '41');
INSERT INTO seen VALUES
 ('c_default', public.mcp_personal_call('list_my_goals')),
 ('c_max', public.mcp_personal_call('list_my_goals', '{"limit":20,"include_archived":true}'));
RESET ROLE;
SELECT is((SELECT (body->'result'->>'returned', body->'result'->>'more_available')::text
             FROM seen WHERE label = 'c_default'), '(10,true)', 'Ten goals by default');
SELECT is((SELECT (jsonb_array_length(body->'result'->'goals'), body->'result'->>'more_available')::text
             FROM seen WHERE label = 'c_max'), '(20,true)', 'Never more than twenty goals');
SELECT is((SELECT max(length(g->>'name')) FROM seen, jsonb_array_elements(body->'result'->'goals') g
            WHERE label = 'c_max'), 120, 'A goal name is cut at 120 characters');
SELECT ok((SELECT max(octet_length(body::text)) FROM seen) < 8000,
  'The largest result is under 8,000 bytes');

-- 7. The meter and the windows hold counters only -----------------------------------
SELECT is((SELECT sum(calls)::int FROM private.mcp_personal_usage_daily WHERE outcome = 'ok'),
  (SELECT count(*)::int FROM seen WHERE (body->>'ok')::boolean), 'Every answered call is metered once');
SELECT is((SELECT string_agg(outcome || '=' || calls, ' ' ORDER BY outcome)
             FROM (SELECT outcome, sum(calls) AS calls FROM private.mcp_personal_usage_daily
                    WHERE outcome NOT IN ('ok') GROUP BY outcome) m),
  'access_revoked=2 guest_not_supported=1 invalid_arguments=18 oauth_client_required=2 session_ended=3 unknown_tool=8',
  'Refusals are metered by reason');
SELECT is((SELECT count(*)::int FROM private.mcp_personal_usage_daily WHERE bytes_out <= 0), 0,
  'The meter records result bytes');
SELECT is((SELECT count(*)::int FROM private.mcp_personal_rate_windows
            WHERE user_id = 'ac205000-0000-4000-8000-000000000001'), 2,
  'One minute window and one day window per person');
SELECT is((SELECT count(DISTINCT user_id)::int FROM private.mcp_personal_rate_windows), 5,
  'Each caller is counted separately');

-- 8. Limits -----------------------------------------------------------------------
UPDATE private.mcp_personal_settings SET per_user_minute_limit = 5;
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('06', '61');
INSERT INTO seen SELECT 'limit_' || g, public.mcp_personal_call('list_my_due_reviews')
  FROM generate_series(1, 7) g;
SELECT pg_temp.sign_in('02', '21');
INSERT INTO seen VALUES ('limit_other', public.mcp_personal_call('list_my_due_reviews'));
RESET ROLE;
SELECT is((SELECT count(*)::int FROM seen WHERE label IN ('limit_1', 'limit_2', 'limit_3', 'limit_4', 'limit_5')
              AND (body->>'ok')::boolean), 5, 'Calls up to the per-minute limit are answered');
SELECT is((SELECT count(*)::int FROM seen WHERE label IN ('limit_6', 'limit_7')
              AND body->>'code' = 'rate_limited'
              AND (body->>'retry_after_seconds')::int BETWEEN 1 AND 60
              AND pg_temp.all_keys(body) = '{code,ok,retry_after_seconds}'), 2,
  'Calls over the per-minute limit are refused with a wait and no data');
SELECT ok((SELECT (body->>'ok')::boolean FROM seen WHERE label = 'limit_other'),
  'One person reaching their limit does not limit another');

UPDATE private.mcp_personal_settings SET per_user_minute_limit = 600;
UPDATE private.mcp_personal_rate_windows SET calls = 200
 WHERE user_id = 'ac205000-0000-4000-8000-000000000006' AND window_kind = 'day';
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('06', '61');
INSERT INTO seen VALUES ('limit_day', public.mcp_personal_call('list_my_goals'));
RESET ROLE;
SELECT ok((SELECT body->>'code' = 'rate_limited' AND (body->>'retry_after_seconds')::int BETWEEN 1 AND 86400
             FROM seen WHERE label = 'limit_day'), 'The per-person daily limit refuses until the next UTC day');

UPDATE private.mcp_personal_settings SET shared_daily_limit =
  (SELECT sum(calls) FROM private.mcp_personal_usage_daily
    WHERE outcome IN ('ok', 'invalid_arguments', 'unknown_tool', 'internal_error'));
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('02', '21');
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'over_budget',
  'The shared daily ceiling refuses everyone');
RESET ROLE;
UPDATE private.mcp_personal_settings SET shared_daily_limit = 1000000, shared_daily_bytes = 1;
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'over_budget',
  'The shared daily byte ceiling refuses too');
RESET ROLE;
UPDATE private.mcp_personal_settings SET shared_daily_bytes = 20000000;

-- 9. Housekeeping -------------------------------------------------------------------
INSERT INTO private.mcp_personal_rate_windows (user_id, window_kind, window_start, calls)
VALUES ('ac205000-0000-4000-8000-000000000002', 'day', now() - interval '3 days', 1);
SET LOCAL ROLE authenticated;
SELECT ok((public.mcp_personal_call('list_my_goals')->>'ok')::boolean, 'A later call still works');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.mcp_personal_rate_windows
            WHERE window_start < now() - interval '2 days'), 0, 'Windows older than two days are removed');

-- 10. A failure leaks nothing ---------------------------------------------------------
CREATE OR REPLACE FUNCTION private.mcp_personal_list_goals(p_user uuid, p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
  RAISE EXCEPTION 'ZQSECRET relation public.learning_contexts user %', p_user;
END $$;
SET LOCAL ROLE authenticated;
SELECT is(public.mcp_personal_call('list_my_goals'), '{"ok":false,"code":"internal_error"}'::jsonb,
  'An internal failure returns a fixed code and no database text');
RESET ROLE;

-- 11. Deleting the account removes its counters -----------------------------------------
-- Through the self-service path (ANA-007), which needs an ordinary app session.
SELECT ok((SELECT count(*) FROM private.mcp_personal_rate_windows
            WHERE user_id = 'ac205000-0000-4000-8000-000000000006') >= 2,
  'The account about to be deleted has rate windows');
CREATE TEMP TABLE meter_before AS
  SELECT coalesce(sum(calls), 0) AS calls FROM private.mcp_personal_usage_daily;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'account.self_service_deletion';
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('06', '61');
SELECT throws_ok($$ SELECT public.delete_my_account('DELETE') $$, '42501', 'app_session_required',
  'A token issued to an outside client cannot delete the account');
SELECT pg_temp.sign_in('06', '62', p_client => false);
SELECT lives_ok($$ SELECT public.delete_my_account('DELETE') $$, 'The person deletes their account in the app');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.mcp_personal_rate_windows
            WHERE user_id = 'ac205000-0000-4000-8000-000000000006'), 0,
  'Their rate windows are gone with the account');
SELECT is((SELECT coalesce(sum(calls), 0) FROM private.mcp_personal_usage_daily),
  (SELECT calls FROM meter_before), 'The meter is unchanged: it never held anything about a person');
SELECT is((SELECT count(*)::int FROM pg_constraint c
            WHERE c.conrelid = 'private.mcp_personal_rate_windows'::regclass AND c.contype = 'f'
              AND c.confrelid = 'auth.users'::regclass AND c.confdeltype = 'c'), 1,
  'The only per-person table is tied to the account with ON DELETE CASCADE');
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('06', '61');
SELECT is(public.mcp_personal_call('list_my_goals')->>'code', 'session_ended',
  'A token that outlives its account reads nothing');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.mcp_personal_rate_windows
            WHERE user_id = 'ac205000-0000-4000-8000-000000000006'), 0,
  'and cannot create a counter for an account that no longer exists');

-- 12. Kill switch -------------------------------------------------------------------
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'mcp.personal_read';
DROP TABLE meter_before;
CREATE TEMP TABLE meter_before AS
  SELECT coalesce(sum(calls), 0) AS calls FROM private.mcp_personal_usage_daily;
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('01', '11');
SELECT is(public.mcp_personal_call('get_my_progress_summary'), '{"ok":false,"code":"feature_off"}'::jsonb,
  'Switching mcp.personal_read OFF refuses the very next call');
RESET ROLE;
SELECT is((SELECT coalesce(sum(calls), 0) FROM private.mcp_personal_usage_daily),
  (SELECT calls FROM meter_before), 'and that call is not even counted');

SELECT * FROM finish();
ROLLBACK;
