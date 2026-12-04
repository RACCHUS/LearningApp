-- ANA-403: the daily checks. Each starts clean, then is given the one fault it
-- exists for, and must find that one and nothing else.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(38);

-- Only this fixture's people, so that shared local data cannot interfere.
DELETE FROM analytics.product_events;
DELETE FROM analytics.prompt_quality_events;
DELETE FROM analytics.product_consents;
DELETE FROM analytics.product_daily_rollup;
DELETE FROM analytics.daily_checks;
DELETE FROM private.item_response_log;
DELETE FROM public.learner_activity_progress;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana403-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'analytics.product_events';
INSERT INTO analytics.retention_state (id, last_run_at) VALUES (true, now() - interval '20 minutes')
ON CONFLICT (id) DO UPDATE SET last_run_at = excluded.last_run_at;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a4030000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), 'ana403-' || n || '@example.invalid', false,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT 1 UNION ALL SELECT generate_series(11, 15)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'ana403-' || n || '@example.invalid'
  FROM (SELECT 1 UNION ALL SELECT generate_series(11, 15)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(1), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT pg_temp.person(n), true, now() - interval '10 days', 'pgtap-ana403-v1' FROM generate_series(11, 15) AS n;

CREATE FUNCTION pg_temp.ev(n integer, p_ago interval) RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
    occurred_at_client, received_at, properties, payload_sha256)
  VALUES (pg_temp.person(n), gen_random_uuid(), gen_random_uuid(), 'surface_viewed',
          now() - p_ago, now() - p_ago, '{"surface":"learn"}', 'synthetic')
$$;
-- Runs the checks, and names the ones that found something.
CREATE FUNCTION pg_temp.found() RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  PERFORM analytics.run_daily_checks();
  RETURN coalesce((SELECT string_agg(d.check_key || ' ' || d.problems, ', ' ORDER BY d.check_key)
                     FROM analytics.daily_checks AS d
                    WHERE d.problems > 0 AND d.day = (now() AT TIME ZONE 'UTC')::date), 'nothing');
END $$;
CREATE FUNCTION pg_temp.operations() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(1)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_operations(7)->'daily_checks';
  RESET ROLE;
  RETURN v;
END $$;

-- Who can do what ---------------------------------------------------------------
SELECT is((SELECT count(*) FROM pg_proc p, unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r
            WHERE p.pronamespace = 'analytics'::regnamespace
              AND p.proname IN ('run_daily_checks', 'latest_checks', 'study_time_differences')
              AND has_function_privilege(r, p.oid, 'EXECUTE')), 0::bigint,
  'Only the database owner, which the scheduler runs as, can run the checks');
SELECT is((SELECT count(*) FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r
            WHERE has_table_privilege(r, 'analytics.daily_checks', 'SELECT')), 0::bigint,
  'The results are not readable from the app');
SELECT is((SELECT array_agg(r) FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r
            WHERE has_function_privilege(r, 'public.get_analytics_check_status()', 'EXECUTE')),
  ARRAY['service_role'], 'Only the GitHub job can ask for the status');

-- Never run is not fine -----------------------------------------------------------
SELECT is(public.get_analytics_check_status(), '{"status":"not_running","last_run_at":null,"checks":[]}'::jsonb,
  'Before the first run the status is that it does not run');
SELECT is(pg_temp.operations(), public.get_analytics_check_status(), 'and the administrator sees the same');

-- Nothing wrong -------------------------------------------------------------------
SELECT pg_temp.ev(n, '2 hours') FROM generate_series(11, 15) AS n;
SELECT pg_temp.ev(11, '40 days');
SELECT pg_temp.ev(11, '6 days');
SELECT analytics.refresh_product_daily_rollup((now() - interval '41 days')::date, (now() - interval '39 days')::date);
SELECT is(pg_temp.found(), 'nothing', 'Correct data passes every check');
SELECT is((SELECT count(*) FROM analytics.daily_checks), 8::bigint, 'and every check leaves a result');
SELECT is(public.get_analytics_check_status()->>'status', 'ok', 'The status says so');
SELECT is((SELECT events FROM analytics.product_daily_rollup
            WHERE day = ((now() - interval '6 days') AT TIME ZONE 'UTC')::date), 1,
  'The daily totals no longer wait for someone to open the report');
SELECT is(pg_temp.found(), 'nothing', 'A second run on one day replaces the first');
SELECT is((SELECT count(*) FROM analytics.daily_checks), 8::bigint, 'and does not add to it');

-- One fault each --------------------------------------------------------------------
UPDATE analytics.retention_state SET last_run_at = now() - interval '27 hours';
SELECT is(pg_temp.found(), 'clean_up_ran 1', 'A clean-up that stopped is found');
SELECT is(public.get_analytics_check_status()->>'status', 'problem', 'The status says so');
SELECT is((SELECT array_agg(c->>'key') FROM jsonb_array_elements(pg_temp.operations()->'checks') AS c
            WHERE NOT (c->>'ok')::boolean), ARRAY['clean_up_ran'], 'and the administrator sees which');
DELETE FROM analytics.retention_state;
SELECT is(pg_temp.found(), 'clean_up_ran 1', 'as is one that never ran');
INSERT INTO analytics.retention_state (id, last_run_at) VALUES (true, now());

SELECT pg_temp.ev(12, '92 days');
SELECT analytics.refresh_product_daily_rollup((now() - interval '93 days')::date, (now() - interval '91 days')::date, true);
SELECT is(pg_temp.found(), 'nothing_too_old 1', 'An event that should be gone is found');
DELETE FROM analytics.product_events WHERE received_at < now() - interval '91 days';
SELECT is(pg_temp.found(), 'nothing', 'Deleting events does not make the stored totals wrong');

UPDATE analytics.product_daily_rollup SET events = 0, active_users = 0, sessions = 0, event_counts = '{}'
 WHERE day = ((now() - interval '40 days') AT TIME ZONE 'UTC')::date;
SELECT is(pg_temp.found(), 'totals_match 1', 'A stored day below the events behind it is found');
DELETE FROM analytics.product_daily_rollup WHERE day = ((now() - interval '40 days') AT TIME ZONE 'UTC')::date;
SELECT is(pg_temp.found(), 'totals_match 1', 'as is a day that was never stored');
SELECT analytics.refresh_product_daily_rollup((now() - interval '41 days')::date, (now() - interval '39 days')::date);

UPDATE analytics.product_daily_rollup SET active_users = 9
 WHERE day = ((now() - interval '40 days') AT TIME ZONE 'UTC')::date;
SELECT is(pg_temp.found(), 'totals_possible 1', 'More people than events is found');
UPDATE analytics.product_daily_rollup SET active_users = 1, event_counts = '{"surface_viewed": 2}'
 WHERE day = ((now() - interval '40 days') AT TIME ZONE 'UTC')::date;
SELECT is(pg_temp.found(), 'totals_possible 1', 'as are parts that do not make the total');
UPDATE analytics.product_daily_rollup SET event_counts = '{"surface_viewed": 1}', learners_studying = 1, active_study_seconds = 90000
 WHERE day = ((now() - interval '40 days') AT TIME ZONE 'UTC')::date;
SELECT is(pg_temp.found(), 'totals_possible 1', 'and a day with more than 24 hours of study for each person');
SELECT analytics.refresh_product_daily_rollup((now() - interval '41 days')::date, (now() - interval '39 days')::date);

-- Who is counted ----------------------------------------------------------------------
-- Taking the mark away deletes the records at once. The check is for the day
-- that does not work, so the fault is made without the trigger.
CREATE FUNCTION pg_temp.eligible(n integer, p_mark jsonb) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  SET LOCAL session_replication_role = replica;
  UPDATE auth.users SET raw_app_meta_data = p_mark WHERE id = pg_temp.person(n);
  SET LOCAL session_replication_role = origin;
END $$;
SELECT pg_temp.eligible(12, '{}');
SELECT is(pg_temp.found(), 'only_opted_in 1', 'Records of an account that is not eligible are found');
SELECT pg_temp.eligible(12, '{"product_analytics_eligible":true}');
ALTER TABLE analytics.product_consents DISABLE TRIGGER USER;
UPDATE analytics.product_consents SET policy_version = 'an-older-notice' WHERE user_id = pg_temp.person(13);
SELECT is(pg_temp.found(), 'only_opted_in 1', 'as are those of someone who agreed to another notice');
UPDATE analytics.product_consents SET policy_version = 'pgtap-ana403-v1', consented = false WHERE user_id = pg_temp.person(13);
SELECT is(pg_temp.found(), 'only_opted_in 1', 'or who opted out');
UPDATE analytics.product_consents SET consented = true WHERE user_id = pg_temp.person(13);
ALTER TABLE analytics.product_consents ENABLE TRIGGER USER;
INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  ('a4030000-0000-4000-8000-0000000000d1', 'ANA-403 lesson', pg_temp.person(1), 'public'),
  ('a4030000-0000-4000-8000-0000000000d2', 'ANA-403 earlier lesson', pg_temp.person(1), 'public');
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
VALUES ('a4030000-0000-4000-8000-0000000000e1', 'a4030000-0000-4000-8000-0000000000d1',
  'single_choice', 'Synthetic', '{"options":["A","B"]}', '{"correct_index":0}', pg_temp.person(1));
INSERT INTO private.item_response_log (item_id, user_id, score)
VALUES ('a4030000-0000-4000-8000-0000000000e1', pg_temp.person(1), 1);
SELECT is(pg_temp.found(), 'only_opted_in 1', 'A first answer of someone who never agreed is found');
DELETE FROM private.item_response_log;

-- Study time, through the real function --------------------------------------------------
DO $$
BEGIN
  PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.person(11),
    'role', 'authenticated', 'is_anonymous', false)::text, true);
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(11)::text, true);
  PERFORM private.record_learner_progress_core(ARRAY[
    jsonb_build_object('idempotency_key', 'ana403-a', 'event_type', 'active_study_interval',
      'content_kind', 'legacy_lesson', 'content_id', 'a4030000-0000-4000-8000-0000000000d1',
      'version_key', 'v1', 'occurred_at', now() - interval '60 seconds',
      'interval_start', now() - interval '120 seconds', 'interval_end', now() - interval '60 seconds'),
    jsonb_build_object('idempotency_key', 'ana403-b', 'event_type', 'active_study_interval',
      'content_kind', 'legacy_lesson', 'content_id', 'a4030000-0000-4000-8000-0000000000d1',
      'version_key', 'v1', 'occurred_at', now() - interval '30 seconds',
      'interval_start', now() - interval '90 seconds', 'interval_end', now() - interval '30 seconds'),
    jsonb_build_object('idempotency_key', 'ana403-c', 'event_type', 'lesson_completed',
      'content_kind', 'legacy_lesson', 'content_id', 'a4030000-0000-4000-8000-0000000000d1',
      'version_key', 'v1', 'occurred_at', now())]);
END $$;
SELECT is((SELECT sum(active_seconds) FROM public.learner_activity_progress WHERE user_id = pg_temp.person(11)),
  90::bigint, 'Overlapping study counts once');
SELECT is(pg_temp.found(), 'nothing', 'and the check agrees with the real function');
UPDATE public.learner_activity_progress SET active_seconds = coalesce(active_seconds, 0) + 1 WHERE user_id = pg_temp.person(11);
SELECT ok(pg_temp.found() ~ '^study_time_matches [12]$', 'One second too many is found');
UPDATE public.learner_activity_progress SET updated_at = now() - interval '3 days' WHERE user_id = pg_temp.person(11);
SELECT is(pg_temp.found(), 'nothing', 'Only rows changed in the last two days are compared');
UPDATE public.learner_activity_progress SET updated_at = now(), active_seconds = active_seconds - 1 WHERE user_id = pg_temp.person(11);
UPDATE public.learner_activity_progress SET completed = NOT completed WHERE user_id = pg_temp.person(11);
SELECT ok(pg_temp.found() ~ '^study_time_matches [12]$', 'A completion that was never recorded is found');
-- Carried over from the earlier version of the lesson: 5 minutes of it.
INSERT INTO private.lesson_lineage (old_lesson_id, new_lesson_id) VALUES
  ('a4030000-0000-4000-8000-0000000000d2', 'a4030000-0000-4000-8000-0000000000d1');
INSERT INTO public.learner_activity_progress (user_id, content_kind, content_id, version_key, reporting_date_utc, completed, active_seconds)
SELECT user_id, content_kind, 'a4030000-0000-4000-8000-0000000000d2', version_key, reporting_date_utc, true, 300
  FROM public.learner_activity_progress WHERE user_id = pg_temp.person(11);
SELECT is(pg_temp.found(), 'nothing', 'Progress carried over from an earlier version is not a difference');

-- Silence -----------------------------------------------------------------------------------
DELETE FROM analytics.product_events WHERE received_at >= now() - interval '3 days';
SELECT is(pg_temp.found(), 'events_arriving 1', 'Five people agreed and nothing has arrived for three days');
UPDATE analytics.product_consents SET changed_at = now() WHERE user_id = pg_temp.person(15);
SELECT is(pg_temp.found(), 'nothing', 'With four people, silence is normal');

SELECT analytics.run_daily_checks(1000);
SELECT is((SELECT string_agg(check_key, ',') FROM analytics.daily_checks WHERE problems > 0), 'room_left',
  'A database that is nearly full is found');

-- An old result -----------------------------------------------------------------------------
UPDATE analytics.daily_checks SET checked_at = now() - interval '27 hours';
SELECT is(public.get_analytics_check_status()->>'status', 'not_running',
  'A good result from before yesterday is not a good result');
INSERT INTO analytics.daily_checks (day, check_key, problems)
VALUES ((now() AT TIME ZONE 'UTC')::date - 91, 'clean_up_ran', 0);
SELECT is(pg_temp.found(), 'nothing', 'Results older than 90 days');
SELECT is((SELECT min(day) FROM analytics.daily_checks), (now() AT TIME ZONE 'UTC')::date, 'are deleted');

SELECT * FROM finish();
ROLLBACK;
