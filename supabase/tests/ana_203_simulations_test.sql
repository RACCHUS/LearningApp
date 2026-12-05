-- ANA-203: simulations started and how they ended. Only fixed values can be
-- stored, small groups are withheld, and nothing here reaches mastery.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(27);

DELETE FROM analytics.product_events;
DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana203-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2030000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;

-- 1 admin; 2 a guest; 11-40 learners who opted in.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), CASE WHEN n <> 2 THEN 'ana203-' || n || '@example.invalid' END, n = 2,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT generate_series(1, 2) UNION ALL SELECT generate_series(11, 40)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'ana203-' || n || '@example.invalid'
  FROM (SELECT 1 UNION ALL SELECT generate_series(11, 40)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(1), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT pg_temp.person(n), true, now(), 'pgtap-ana203-v1' FROM generate_series(11, 40) AS n;

-- What the app sends for person n, through the real function.
CREATE FUNCTION pg_temp.send(n integer, p_name text, p_props jsonb) RETURNS text LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.record_product_events(ARRAY[jsonb_build_object(
    'event_id', gen_random_uuid(), 'session_id', gen_random_uuid(), 'event_name', p_name,
    'schema_version', 1, 'occurred_at_client', now(), 'properties', p_props)]);
  RESET ROLE;
  RETURN v->'results'->0->>'status';
EXCEPTION WHEN OTHERS THEN
  RESET ROLE;
  RETURN SQLSTATE;
END $$;
CREATE FUNCTION pg_temp.report(p_days integer DEFAULT 7) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(1)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_usage(p_days);
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.counted(p_people integer, p_count integer) RETURNS jsonb LANGUAGE sql AS
$$ SELECT jsonb_build_object('status', 'measured', 'people', p_people, 'count', p_count) $$;

-- What may be stored ------------------------------------------------------------
CREATE TEMP TABLE evidence AS
SELECT (SELECT count(*) FROM public.learning_events) AS a,
       (SELECT count(*) FROM public.user_concept_state) AS b,
       (SELECT count(*) FROM private.item_response_log) AS c,
       (SELECT count(*) FROM private.learner_progress_events) AS d;
SELECT is(pg_temp.send(11, 'simulation_started', '{"simulation_id":"networking-basics"}'),
  'accepted', 'A start is stored');
SELECT is(pg_temp.send(11, 'simulation_ended', '{"simulation_id":"networking-basics","outcome":"completed"}'),
  'accepted', 'An ending is stored');
SELECT is(pg_temp.send(11, 'simulation_started', '{}'), '22023', 'A start without its simulation is refused');
SELECT is(pg_temp.send(11, 'simulation_ended', '{"simulation_id":"networking-basics"}'),
  '22023', 'An ending without its outcome is refused');
SELECT is(pg_temp.send(11, 'simulation_ended', '{"simulation_id":"networking-basics","outcome":"passed"}'),
  '22023', 'A result is not an outcome');
SELECT is(pg_temp.send(11, 'simulation_ended', '{"simulation_id":"networking-basics","outcome":"completed","score":"1"}'),
  '22023', 'A score is refused');
SELECT is(pg_temp.send(11, 'simulation_started', '{"simulation_id":"my own words"}'),
  '22023', 'Typed words are refused');
SELECT is(pg_temp.send(11, 'simulation_started', '{"simulation_id":"networking-basics","outcome":"completed"}'),
  '22023', 'A start carries no outcome');
SELECT is(pg_temp.send(2, 'simulation_started', '{"simulation_id":"networking-basics"}'),
  '42501', 'A guest is refused');
SELECT is((SELECT count(*) FROM analytics.product_events), 2::bigint, 'Nothing refused was kept');
SELECT is((SELECT ROW(e.*)::text FROM evidence AS e),
  (SELECT ROW((SELECT count(*) FROM public.learning_events),
              (SELECT count(*) FROM public.user_concept_state),
              (SELECT count(*) FROM private.item_response_log),
              (SELECT count(*) FROM private.learner_progress_events))::text),
  'Finishing a simulation writes no learning evidence and no progress');

-- The report --------------------------------------------------------------------
DELETE FROM analytics.product_events;
CREATE FUNCTION pg_temp.ev(a integer, b integer, p_sim text, p_outcome text,
  p_ago interval DEFAULT '1 hour')
RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
    occurred_at_client, received_at, properties, payload_sha256)
  SELECT pg_temp.person(n), gen_random_uuid(), gen_random_uuid(),
         CASE WHEN p_outcome IS NULL THEN 'simulation_started' ELSE 'simulation_ended' END,
         now() - p_ago, now() - p_ago,
         jsonb_strip_nulls(jsonb_build_object('simulation_id', p_sim, 'outcome', p_outcome)), 'synthetic'
    FROM generate_series(a, b) AS n
$$;
SELECT is((SELECT count(*) FROM pg_proc p, unnest(ARRAY['anon', 'authenticated']) AS r
            WHERE p.pronamespace = 'analytics'::regnamespace
              AND p.proname IN ('simulation_runs', 'product_event_breakdown')
              AND has_function_privilege(r, p.oid, 'EXECUTE')), 0::bigint,
  'Browsers cannot call the helpers behind the report');
SELECT is((SELECT count(*) FROM pg_proc p WHERE p.pronamespace = 'analytics'::regnamespace
            AND p.proname = 'product_event_breakdown'), 1::bigint, 'There is one breakdown helper');
SELECT ok(NOT pg_temp.report() ? 'simulations', 'No events: the report has no simulations');

SELECT pg_temp.ev(11, 18, 'networking-basics', NULL);
SELECT pg_temp.ev(11, 15, 'networking-basics', NULL);
SELECT pg_temp.ev(11, 16, 'networking-basics', 'completed');
SELECT pg_temp.ev(11, 15, 'networking-basics', 'left');
SELECT pg_temp.ev(11, 40, 'networking-basics', NULL, '10 days');
CREATE TEMP TABLE s AS SELECT pg_temp.report()->'simulations' AS r;
SELECT is((SELECT r->'started'->'total' FROM s), pg_temp.counted(8, 13), 'Each start counts, in the period');
SELECT is((SELECT r->'started'->'parts'->1 FROM s), pg_temp.counted(0, 0) || '{"key":"atm-withdrawal"}',
  'A simulation nobody started is zero');
SELECT is((SELECT r->'ended'->'total' FROM s), pg_temp.counted(6, 11), 'Endings count');
SELECT is((SELECT r->'ended'->'parts'->0 FROM s), pg_temp.counted(6, 6) || '{"key":"completed"}', 'by how they ended');
SELECT is((SELECT r->'completed'->'parts'->0 FROM s), pg_temp.counted(6, 6) || '{"key":"networking-basics"}',
  'and the completed ones by simulation, without the ones people left');
SELECT is((SELECT r->'completed_share' FROM s), 'null'::jsonb, 'No share under twenty people');
SELECT is(pg_temp.report(30)->'simulations'->'started'->'total', pg_temp.counted(30, 43),
  'A longer period counts more');
SELECT is((pg_temp.report(30)->'simulations'->>'completed_share')::numeric, 0.140::numeric,
  'Thirty people: 6 of 43 starts were completed');

SELECT pg_temp.ev(11, 13, 'atm-withdrawal', 'completed');
SELECT is(pg_temp.report(30)->'simulations'->'completed'->'parts', 'null'::jsonb,
  'Three people completed one simulation, so no simulation is shown');
SELECT is(pg_temp.report(30)->'simulations'->'completed'->'total', pg_temp.counted(6, 9), 'and the total still is');
DELETE FROM analytics.product_events WHERE event_name = 'simulation_ended' AND user_id <> pg_temp.person(11);
SELECT is(pg_temp.report(30)->'simulations'->'completed_share', 'null'::jsonb,
  'One person''s completions are withheld, and so is the share');
SELECT is(pg_temp.report(30)->'simulations'->'ended', '{"total":{"status":"withheld"},"parts":null}'::jsonb,
  'and how they ended');
SELECT ok(pg_temp.report(30)::text !~ 'a2030000', 'The report names no person');

SELECT * FROM finish();
ROLLBACK;
