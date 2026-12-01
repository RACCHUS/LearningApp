-- ANA-107: UTC daily rollup, late-arrival correction, retention hand-off,
-- learning outcomes for consented learners only, small-cohort suppression.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(24);

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana107-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

-- 1 admin, 6 consented eligible learners (…11-16), 1 learner who did not
-- consent (…17), 1 anonymous guest with an admin role (…18).
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT ('a1070000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'ana107-' || n || '@example.invalid', n = 18,
       CASE WHEN n BETWEEN 11 AND 17 THEN '{"product_analytics_eligible":true}'::jsonb
            ELSE '{}'::jsonb END
  FROM unnest(ARRAY[1, 11, 12, 13, 14, 15, 16, 17, 18]) AS n
ON CONFLICT (id) DO UPDATE SET is_anonymous = excluded.is_anonymous,
  raw_app_meta_data = excluded.raw_app_meta_data;
INSERT INTO public.moderation_roles (id, user_id, role) VALUES
 ('a1070000-0000-4000-8000-000000000101', 'a1070000-0000-4000-8000-000000000001', 'admin'),
 ('a1070000-0000-4000-8000-000000000118', 'a1070000-0000-4000-8000-000000000018', 'admin')
ON CONFLICT (id) DO NOTHING;
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT ('a1070000-0000-4000-8000-0000000000' || n)::uuid, true, now(), 'pgtap-ana107-v1'
  FROM generate_series(11, 16) AS n
ON CONFLICT (user_id) DO UPDATE SET consented = true, policy_version = 'pgtap-ana107-v1';

CREATE TEMP TABLE ana107_days AS SELECT
  (now() AT TIME ZONE 'UTC')::date - 3 AS d_main,
  (now() AT TIME ZONE 'UTC')::date - 2 AS d_small,
  (now() AT TIME ZONE 'UTC')::date - 95 AS d_old;

-- Baselines (CI is clean; a long-lived local database may not be).
SELECT analytics.refresh_product_daily_rollup(d_main, d_small) FROM ana107_days;
CREATE TEMP TABLE ana107_base AS
SELECT r.* FROM analytics.product_daily_rollup r, ana107_days d WHERE r.day = d.d_main;

-- Privileges -------------------------------------------------------------
SELECT ok(NOT has_table_privilege('authenticated', 'analytics.product_daily_rollup', 'SELECT'),
  'Browsers cannot read the rollup table');
SELECT ok(NOT has_function_privilege('authenticated',
  'analytics.refresh_product_daily_rollup(date,date,boolean)', 'EXECUTE'),
  'Browsers cannot run a refresh');
SELECT ok(NOT has_function_privilege('anon', 'public.get_product_analytics_daily(integer)', 'EXECUTE'),
  'Signed-out visitors cannot read the daily series');

-- Fixture events: day d_main, 6 users, 2 events each, one session each;
-- one late arrival (received 2 h after it occurred) and one client clock
-- ahead of the server. Day d_small: 2 users.
INSERT INTO analytics.product_events
  (user_id, event_id, session_id, event_name, occurred_at_client, received_at,
   properties, payload_sha256)
SELECT u, gen_random_uuid(), s, e.name,
       d.d_main + time '12:00' + e.off,
       d.d_main + time '12:00' + e.off + e.lag,
       e.props, 'synthetic'
  FROM ana107_days d,
       (SELECT ('a1070000-0000-4000-8000-0000000000' || n)::uuid AS u,
               ('a1070000-0000-4000-8000-0000000002' || n)::uuid AS s
          FROM generate_series(11, 16) AS n) AS users,
       (VALUES ('app_session_started', interval '0', interval '1 second', '{"surface":"learn"}'::jsonb),
               ('surface_viewed', interval '1 minute', interval '1 second', '{"surface":"library"}'::jsonb))
         AS e(name, off, lag, props);
UPDATE analytics.product_events SET received_at = occurred_at_client + interval '2 hours'
 WHERE user_id = 'a1070000-0000-4000-8000-000000000011' AND event_name = 'surface_viewed';
UPDATE analytics.product_events SET received_at = occurred_at_client - interval '30 seconds'
 WHERE user_id = 'a1070000-0000-4000-8000-000000000012' AND event_name = 'surface_viewed';
INSERT INTO analytics.product_events
  (user_id, event_id, session_id, event_name, occurred_at_client, received_at,
   properties, payload_sha256)
SELECT ('a1070000-0000-4000-8000-0000000000' || n)::uuid, gen_random_uuid(),
       gen_random_uuid(), 'app_session_started', d.d_small + time '09:00',
       d.d_small + time '09:00', '{"surface":"learn"}', 'synthetic'
  FROM ana107_days d, generate_series(11, 12) AS n;

-- Learning outcomes on d_main: 5 consented learners plus 1 who did not
-- consent (must not count).
INSERT INTO public.learner_activity_progress
  (user_id, content_kind, content_id, version_key, reporting_date_utc, completed, active_seconds)
SELECT ('a1070000-0000-4000-8000-0000000000' || n)::uuid, 'bundled_asset_lesson',
       'ana107_lesson', 'unversioned', d.d_main, n <= 13, 600
  FROM ana107_days d, generate_series(11, 15) AS n
UNION ALL
SELECT 'a1070000-0000-4000-8000-000000000017', 'bundled_asset_lesson', 'ana107_lesson',
       'unversioned', d.d_main, true, 9999
  FROM ana107_days d;

-- Access ---------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a1070000-0000-4000-8000-000000000011', true);
SELECT throws_ok($$ SELECT public.get_product_analytics_daily(30) $$, '42501', NULL,
  'A learner cannot read the admin series');
SELECT set_config('request.jwt.claim.sub', 'a1070000-0000-4000-8000-000000000018', true);
SELECT throws_ok($$ SELECT public.get_product_analytics_daily(30) $$, '42501', NULL,
  'An anonymous guest is denied even with an admin role');
SELECT set_config('request.jwt.claim.sub', 'a1070000-0000-4000-8000-000000000001', true);
SELECT throws_ok($$ SELECT public.get_product_analytics_daily(14) $$, '22023', NULL,
  'Only 7, 30 or 90-day windows');

-- Admin read refreshes the late-arrival window ------------------------------
CREATE TEMP TABLE ana107_r1 AS SELECT public.get_product_analytics_daily(30) AS r;
RESET ROLE;
CREATE TEMP TABLE ana107_main AS
SELECT x.* FROM ana107_r1, ana107_days d,
  jsonb_to_recordset(r->'days') AS x(day date, status text, final boolean,
    active_users int, sessions int, events int, event_counts jsonb, surface_views jsonb,
    late_events int, clock_ahead_events int, learners_studying int,
    lesson_days_completed int, active_study_minutes int)
 WHERE x.day = d.d_main;

SELECT is((SELECT status FROM ana107_main), 'measured', 'Six active users is reported');
SELECT is((SELECT active_users FROM ana107_main) - coalesce((SELECT active_users FROM ana107_base), 0), 6,
  'Active users counts each user once');
SELECT is((SELECT sessions FROM ana107_main) - coalesce((SELECT sessions FROM ana107_base), 0), 6,
  'Sessions counted by distinct session id');
SELECT is((SELECT events FROM ana107_main) - coalesce((SELECT events FROM ana107_base), 0), 12,
  'Every accepted event counted on the day it occurred');
SELECT is((SELECT late_events FROM ana107_main) - coalesce((SELECT late_events FROM ana107_base), 0), 1,
  'Late arrival counted as a data-quality signal');
SELECT is((SELECT clock_ahead_events FROM ana107_main) - coalesce((SELECT clock_ahead_events FROM ana107_base), 0), 1,
  'Client clock ahead of the server counted');
SELECT ok((SELECT (surface_views->>'library')::int >= 6 FROM ana107_main),
  'Surface views broken down by surface');
SELECT is((SELECT final FROM ana107_main), false, 'Days inside the late window are not final');
SELECT is((SELECT learners_studying FROM ana107_main) - coalesce((SELECT learners_studying FROM ana107_base), 0), 5,
  'Learning outcomes include consented learners only');
SELECT is((SELECT lesson_days_completed FROM ana107_main) - coalesce((SELECT lesson_days_completed FROM ana107_base), 0), 3,
  'Completed lesson-days come from the canonical projection');

SELECT is((SELECT x->>'status' FROM ana107_r1, ana107_days d, jsonb_array_elements(r->'days') x
            WHERE (x->>'day')::date = d.d_small), 'small_cohort_suppressed',
  'A day with fewer than 5 users is withheld');
SELECT ok((SELECT x->'active_users' = 'null'::jsonb FROM ana107_r1, ana107_days d, jsonb_array_elements(r->'days') x
            WHERE (x->>'day')::date = d.d_small), 'Withheld days expose no counts');
SELECT is((SELECT r->>'coverage' FROM ana107_r1), 'opted_in_eligible_accounts_only',
  'Coverage label states who is counted');

-- A late batch for d_main arrives later: the next read corrects the day.
INSERT INTO analytics.product_events
  (user_id, event_id, session_id, event_name, occurred_at_client, received_at,
   properties, payload_sha256)
SELECT 'a1070000-0000-4000-8000-000000000013', gen_random_uuid(),
       'a1070000-0000-4000-8000-000000000213', 'lesson_engaged',
       d.d_main + time '18:00', now(), '{}', 'synthetic'
  FROM ana107_days d;
UPDATE analytics.product_daily_rollup SET computed_at = now() - interval '2 hours'
 WHERE day = (SELECT d_main FROM ana107_days);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a1070000-0000-4000-8000-000000000001', true);
CREATE TEMP TABLE ana107_r2 AS SELECT public.get_product_analytics_daily(7) AS r;
RESET ROLE;
SELECT is((SELECT (x->>'events')::int FROM ana107_r2, ana107_days d, jsonb_array_elements(r->'days') x
            WHERE (x->>'day')::date = d.d_main) - (SELECT events FROM ana107_main), 1,
  'A late arrival corrects its day on the next read');

-- Retention: the purge rolls a day up before deleting its raw events.
INSERT INTO analytics.product_events
  (user_id, event_id, session_id, event_name, occurred_at_client, received_at,
   properties, payload_sha256)
SELECT ('a1070000-0000-4000-8000-0000000000' || n)::uuid, gen_random_uuid(), gen_random_uuid(),
       'app_session_started', d.d_old + time '10:00', d.d_old + time '10:05',
       '{"surface":"learn"}', 'synthetic'
  FROM ana107_days d, generate_series(11, 16) AS n;
SELECT ok(analytics.purge_expired_product_events() >= 6, 'Expired raw events are purged');
SELECT is((SELECT count(*) FROM analytics.product_events e, ana107_days d
            WHERE (e.occurred_at_client AT TIME ZONE 'UTC')::date = d.d_old), 0::bigint,
  'No raw events remain for the expired day');
SELECT ok((SELECT events >= 6 AND active_users >= 6 AND raw_complete
             FROM analytics.product_daily_rollup r, ana107_days d WHERE r.day = d.d_old),
  'The expired day survives as a complete rollup');
SELECT analytics.refresh_product_daily_rollup(d_old, d_old) FROM ana107_days;
SELECT ok((SELECT events >= 6 FROM analytics.product_daily_rollup r, ana107_days d WHERE r.day = d.d_old),
  'A later refresh keeps the counts of a day past raw retention');

SELECT * FROM finish();
ROLLBACK;
