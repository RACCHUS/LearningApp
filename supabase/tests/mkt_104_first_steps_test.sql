-- MKT-104: the week after choosing a first goal, for people who had opted in.
-- Administrators only; small groups are withheld on both sides of a step.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(27);

DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-mkt104-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a1040000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
-- Noon UTC, n days ago.
CREATE FUNCTION pg_temp.noon(n integer) RETURNS timestamptz LANGUAGE sql AS
$$ SELECT (((now() AT TIME ZONE 'UTC')::date - n) + time '12:00') AT TIME ZONE 'UTC' $$;

-- 1 admin, 2 a guest holding the admin role, 11-60 learners.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), CASE WHEN n <> 2 THEN 'mkt104-' || n || '@example.invalid' END, n = 2,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT generate_series(1, 2) UNION ALL SELECT generate_series(11, 60)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'mkt104-' || n || '@example.invalid'
  FROM (SELECT generate_series(1, 2) UNION ALL SELECT generate_series(11, 60)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role)
VALUES (pg_temp.person(1), 'admin'), (pg_temp.person(2), 'admin');

CREATE FUNCTION pg_temp.opt_in(a integer, b integer, p_at timestamptz) RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
  SELECT pg_temp.person(n), true, p_at, 'pgtap-mkt104-v1' FROM generate_series(a, b) AS n
$$;
CREATE FUNCTION pg_temp.goal(a integer, b integer, p_at timestamptz, p_root text DEFAULT 'set-1')
RETURNS void LANGUAGE sql AS $$
  INSERT INTO public.learning_contexts (user_id, label, root_type, root_id, created_at)
  SELECT pg_temp.person(n), 'Synthetic goal', 'studySet', p_root, p_at FROM generate_series(a, b) AS n
$$;
CREATE FUNCTION pg_temp.study(a integer, b integer, p_day integer, p_seconds integer DEFAULT 60,
  p_touched timestamptz DEFAULT now()) RETURNS void LANGUAGE sql AS $$
  INSERT INTO public.learner_activity_progress
    (user_id, content_kind, content_id, version_key, reporting_date_utc, active_seconds, updated_at)
  SELECT pg_temp.person(n), 'legacy_lesson', 'mkt104-' || p_seconds, 'v1',
         (now() AT TIME ZONE 'UTC')::date - p_day, p_seconds, p_touched
    FROM generate_series(a, b) AS n
$$;
CREATE FUNCTION pg_temp.report(p_days integer DEFAULT 7, p_who integer DEFAULT 1)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(p_who)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_first_steps(p_days);
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.people(n integer) RETURNS jsonb LANGUAGE sql AS
$$ SELECT jsonb_build_object('status', 'measured', 'people', n, 'count', n) $$;
CREATE FUNCTION pg_temp.step(r jsonb, k text) RETURNS jsonb LANGUAGE sql AS
$$ SELECT x - 'key' FROM jsonb_array_elements(r->'steps') AS x WHERE x->>'key' = k $$;

-- Who may read it ---------------------------------------------------------------
SELECT ok(NOT has_function_privilege('anon', 'public.get_product_analytics_first_steps(integer)', 'EXECUTE'),
  'Signed-out visitors cannot call the report');
SELECT throws_ok('SELECT pg_temp.report(7, 11)', '42501', 'Administrator authorization required',
  'A learner is refused');
SELECT throws_ok('SELECT pg_temp.report(7, 2)', '42501', 'Administrator authorization required',
  'A guest is refused even with the admin role');
SELECT throws_ok('SELECT pg_temp.report(14)', '22023', 'Unsupported analytics window',
  'Only the three periods are answered');

-- Nobody, then too few ------------------------------------------------------------
SELECT is(pg_temp.report()->>'status', 'not_measured', 'Nobody opted in: not measured, not zero');
SELECT pg_temp.opt_in(11, 14, pg_temp.noon(60));
SELECT is(pg_temp.report()->>'status', 'small_cohort_suppressed', 'Four people opted in: withheld');
SELECT ok(NOT pg_temp.report() ? 'chose_goal', 'and no figure comes with it');
SELECT pg_temp.opt_in(15, 40, pg_temp.noon(60));
SELECT is(pg_temp.report()->'chose_goal', pg_temp.people(0), 'Opted-in people who chose nothing are zero');
SELECT is(pg_temp.report()->'steps', 'null'::jsonb, 'and nobody is followed');

SELECT pg_temp.goal(11, 14, pg_temp.noon(8));
SELECT is(pg_temp.report()->'chose_goal', '{"status":"withheld"}'::jsonb, 'Four people choosing are withheld');
SELECT is(pg_temp.report()->'steps', 'null'::jsonb, 'and so is everything about them');

-- Who is followed -------------------------------------------------------------------
SELECT pg_temp.goal(15, 22, pg_temp.noon(8));
SELECT is(pg_temp.report()->'chose_goal', pg_temp.people(12), 'Twelve people chose their first goal eight days ago');
-- 41-46 opted in after choosing; 23-27 chose six days ago; 28-32 fifteen days ago;
-- 33-37 chose a second goal eight days ago, the first long before; 59-60 opted out.
SELECT pg_temp.opt_in(41, 46, pg_temp.noon(7));
SELECT pg_temp.goal(41, 46, pg_temp.noon(8));
SELECT pg_temp.goal(23, 27, pg_temp.noon(6));
SELECT pg_temp.goal(28, 32, pg_temp.noon(15));
SELECT pg_temp.goal(33, 37, pg_temp.noon(50));
SELECT pg_temp.goal(33, 37, pg_temp.noon(8), 'set-2');
INSERT INTO analytics.product_consents (user_id, consented, changed_at)
SELECT pg_temp.person(n), false, pg_temp.noon(60) FROM generate_series(59, 60) AS n;
SELECT pg_temp.goal(59, 60, pg_temp.noon(8));
SELECT is(pg_temp.report()->'chose_goal', pg_temp.people(12),
  'Opting in later or out, choosing too recently or too long ago, and a second goal do not count');
SELECT is(pg_temp.report(30)->'chose_goal', pg_temp.people(17), 'A longer period reaches further back');
SELECT is(ARRAY[pg_temp.report()->>'first_day', pg_temp.report()->>'last_day'],
  ARRAY[(pg_temp.noon(13) AT TIME ZONE 'UTC')::date::text, (pg_temp.noon(7) AT TIME ZONE 'UTC')::date::text],
  'Seven whole days of choosing, the last of them seven days ago');

-- What they did -----------------------------------------------------------------------
SELECT pg_temp.study(11, 15, 8);                                        -- the same day, afterwards
SELECT pg_temp.study(16, 20, 8, 30, pg_temp.noon(8) - interval '1 hour'); -- the same day, before choosing
SELECT pg_temp.study(16, 20, 1);                                        -- the eighth day
SELECT pg_temp.study(16, 20, 5, 0);                                     -- opened, no time, not finished
SELECT is(pg_temp.step(pg_temp.report(), 'studied'), pg_temp.people(5),
  'Study counts after choosing and within seven days only');
SELECT is(pg_temp.step(pg_temp.report(), 'another_day'), pg_temp.people(0), 'The day of choosing is not another day');

INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  ('a1040000-0000-4000-8000-0000000000d1', 'MKT-104 lesson', pg_temp.person(1), 'public');
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
VALUES ('a1040000-0000-4000-8000-0000000000e1', 'a1040000-0000-4000-8000-0000000000d1',
  'single_choice', 'Synthetic', '{"options":["A","B"]}', '{"correct_index":0}', pg_temp.person(1));
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
SELECT 'a1040000-0000-4000-8000-0000000000e1', pg_temp.person(n), 0, pg_temp.noon(CASE WHEN n <= 17 THEN 2 ELSE 1 END)
  FROM generate_series(11, 22) AS n;
SELECT is(pg_temp.step(pg_temp.report(), 'answered'), pg_temp.people(7),
  'A scored answer counts on the seventh day and not on the eighth, right or wrong');
SELECT is(pg_temp.step(pg_temp.report(), 'another_day'), pg_temp.people(7), 'An answer on a later day is coming back');
SELECT is(pg_temp.step(pg_temp.report(), 'started'), pg_temp.people(7), 'Someone who studied and answered is one person');
SELECT is(pg_temp.report()->'started_share', 'null'::jsonb, 'No share under twenty people');

-- Small groups on either side --------------------------------------------------------
DELETE FROM private.item_response_log WHERE user_id > pg_temp.person(14);
SELECT is(pg_temp.step(pg_temp.report(), 'answered'), '{"status":"withheld"}'::jsonb, 'Four who answered are withheld');
INSERT INTO public.clep_simulation_attempts
  (user_id, target_id, target_version_id, status, issued_item_ids, total_questions,
   issued_at, expires_at, submitted_at)
SELECT pg_temp.person(n), v.target_id, v.id, 'completed', '{}', 1,
       pg_temp.noon(5), pg_temp.noon(4), CASE WHEN n <= 17 THEN pg_temp.noon(5) END
  FROM generate_series(15, 19) AS n,
       (SELECT t.id, t.target_id FROM public.target_versions AS t ORDER BY t.id LIMIT 1) AS v;
SELECT is(pg_temp.step(pg_temp.report(), 'answered'), pg_temp.people(7),
  'A timed exam handed in counts as answered; one never handed in does not');
SELECT pg_temp.study(16, 19, 6);
SELECT is(pg_temp.step(pg_temp.report(), 'studied'), '{"status":"withheld"}'::jsonb,
  'Nine of twelve studied: the three who did not are withheld too');

SELECT pg_temp.opt_in(47, 58, pg_temp.noon(60));
SELECT pg_temp.goal(47, 58, pg_temp.noon(9));
SELECT is((pg_temp.report()->>'started_share')::numeric, 0.375::numeric, 'Nine of twenty-four started');
SELECT pg_temp.study(47, 57, 6);
SELECT is(pg_temp.report()->'started_share', 'null'::jsonb, 'No share when it would give a withheld group away');
SELECT ok(pg_temp.report()::text !~ 'a1040000|Synthetic|set-1|score', 'The report names no person, goal or score');

SELECT * FROM finish();
ROLLBACK;
