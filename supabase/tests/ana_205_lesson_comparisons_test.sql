-- ANA-205: who gets which version of a lesson, what is measured, and when a
-- result may be seen. All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(72);

-- The switch was turned on by 20261213040000, and that alone starts nothing ------
SELECT ok((SELECT enabled AND release_ready FROM private.site_feature_controls
            WHERE feature_key = 'learning.lesson_comparisons'), 'The switch is on');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit AS a
             JOIN private.site_feature_controls AS c USING (feature_key)
            WHERE a.feature_key = 'learning.lesson_comparisons' AND a.new_revision = c.revision
              AND a.reason LIKE '%migration 20261213040000%'), 1::bigint,
  'Turning it on was recorded once');
SELECT is((SELECT count(*) FROM private.lesson_comparisons WHERE started_at IS NOT NULL), 0::bigint,
  'No comparison was started by a migration');

-- CI is clean; a long-lived local database may not be.
DELETE FROM analytics.product_consents;
DELETE FROM private.lesson_comparisons;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana205-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2050000-0000-4000-8000-000000000' || lpad(n::text, 3, '0'))::uuid $$;
CREATE FUNCTION pg_temp.id(k text) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2050000-0000-4000-8000-0000000000' || k)::uuid $$;

-- 1 admin; 2 a guest; 3 never asked; 4 no longer eligible; 5 withdrew;
-- 6 agreed to an earlier notice; 101-300 opted in.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), 'ana205-' || n || '@example.invalid', false, '{"product_analytics_eligible":true}'
  FROM (SELECT generate_series(1, 6) UNION ALL SELECT generate_series(101, 300)) AS x(n);
INSERT INTO public.users (id, email)
SELECT id, email FROM auth.users WHERE email LIKE 'ana205-%' ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(1), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT pg_temp.person(n), true, now() - interval '100 days', 'pgtap-ana205-v1'
  FROM generate_series(101, 300) AS n;
-- Each of these agreed once, and may still not be in a comparison: a guest account,
-- someone who is no longer eligible, someone who withdrew, someone who agreed to an
-- earlier notice.
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version) VALUES
  (pg_temp.person(2), true, now(), 'pgtap-ana205-v1'),
  (pg_temp.person(4), true, now(), 'pgtap-ana205-v1'),
  (pg_temp.person(5), false, now(), 'pgtap-ana205-v1'),
  (pg_temp.person(6), true, now(), 'pgtap-ana205-v1');
ALTER TABLE analytics.product_consents DISABLE TRIGGER trg_check_product_consent_release;
UPDATE analytics.product_consents SET policy_version = 'pgtap-ana205-v0' WHERE user_id = pg_temp.person(6);
ALTER TABLE analytics.product_consents ENABLE TRIGGER trg_check_product_consent_release;
UPDATE auth.users SET is_anonymous = true, email = NULL WHERE id = pg_temp.person(2);
UPDATE auth.users SET raw_app_meta_data = '{}' WHERE id = pg_temp.person(4);

INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  (pg_temp.id('a1'), 'ANA-205 lesson', pg_temp.person(1), 'public'),
  (pg_temp.id('a2'), 'ANA-205 other lesson', pg_temp.person(1), 'public'),
  (pg_temp.id('a3'), 'ANA-205 private lesson', pg_temp.person(1), 'private');
INSERT INTO public.lesson_blocks (id, lesson_id, sort_order, block_type, content) VALUES
  (pg_temp.id('b1'), pg_temp.id('a1'), 1, 'markdown', '{"text":"Explanation"}'),
  (pg_temp.id('b2'), pg_temp.id('a1'), 2, 'example', '{"title":"Worked example"}'),
  (pg_temp.id('b3'), pg_temp.id('a2'), 1, 'markdown', '{"text":"Elsewhere"}'),
  (pg_temp.id('b4'), pg_temp.id('a3'), 1, 'markdown', '{"text":"Private"}');
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
SELECT pg_temp.id(k), pg_temp.id('a1'), 'numeric_entry', 'Question ' || k, '{}',
       '{"correct_value":1,"tolerance":0}', pg_temp.person(1)
  FROM (VALUES ('c1'), ('c2'), ('c3')) AS q(k);

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claims', CASE WHEN n IS NULL THEN '' ELSE
    json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text END, true);
  PERFORM set_config('request.jwt.claim.sub', coalesce(pg_temp.person(n)::text, ''), true);
END $$;
CREATE FUNCTION pg_temp.open(n integer, p_lesson text DEFAULT 'a1') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM pg_temp.act_as(n);
  SET LOCAL ROLE authenticated;
  v := public.open_lesson_version(pg_temp.id(p_lesson));
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.admin(p_sql text) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM pg_temp.act_as(1);
  SET LOCAL ROLE authenticated;
  EXECUTE p_sql INTO v;
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.version_of(n integer) RETURNS text LANGUAGE sql AS
$$ SELECT version FROM analytics.lesson_comparison_people WHERE user_id = pg_temp.person(n) $$;
CREATE FUNCTION pg_temp.add(p_slug text, p_blocks text, p_lesson text DEFAULT 'a1') RETURNS uuid
LANGUAGE sql AS $$
  SELECT private.add_lesson_comparison(p_slug, pg_temp.id(p_lesson),
    'Does the example help more when it comes first?', 'The worked example comes before the explanation',
    p_blocks::jsonb, ARRAY[pg_temp.id('c1'), pg_temp.id('c2')], 14, 25, 'pgtap reviewer')
$$;

-- Writing a comparison ----------------------------------------------------------
SELECT throws_ok($$ SELECT pg_temp.add('ana205-private', '[{"block_type":"markdown","content":{}}]', 'a3') $$,
  '22023', NULL, 'A private lesson cannot be compared');
SELECT throws_ok(format($$ SELECT pg_temp.add('ana205-same', '[{"id":"%s"},{"id":"%s"}]') $$,
  pg_temp.id('b1'), pg_temp.id('b2')), '22023', NULL, 'The other version must differ');
SELECT throws_ok($$ SELECT pg_temp.add('ana205-empty', '[]') $$, '22023', NULL, 'The other version must have text');
SELECT throws_ok(format($$ SELECT pg_temp.add('ana205-foreign', '[{"id":"%s"}]') $$, pg_temp.id('b3')),
  '22023', NULL, 'A block of another lesson cannot be used');
SELECT throws_ok($$ SELECT pg_temp.add('ana205-type', '[{"block_type":"script","content":{}}]') $$,
  '23514', NULL, 'Blocks follow the rules of lessons');
SELECT throws_ok($$ SELECT private.add_lesson_comparison('ana205-q', pg_temp.id('a1'), 'A long enough question?',
  'A long enough difference', '[{"block_type":"markdown","content":{}}]', ARRAY[gen_random_uuid()], 14, 25, 'reviewer') $$,
  '22023', NULL, 'The questions must exist');
SELECT throws_ok($$ SELECT private.add_lesson_comparison('ana205-n', pg_temp.id('a1'), 'A long enough question?',
  'A long enough difference', '[{"block_type":"markdown","content":{}}]', ARRAY[pg_temp.id('c1')], 14, 19, 'reviewer') $$,
  '23514', NULL, 'Fewer than 20 people in a group cannot be planned');
SELECT lives_ok(format($$ SELECT pg_temp.add('ana205-order', '[{"id":"%s"},{"id":"%s"}]') $$,
  pg_temp.id('b2'), pg_temp.id('b1')), 'A comparison can be the same blocks in another order');
SELECT is((SELECT array_agg(b.id ORDER BY b.sort_order) FROM private.lesson_comparison_blocks b),
  ARRAY[pg_temp.id('b2'), pg_temp.id('b1')], 'The other version has that order');
CREATE TEMP TABLE x AS SELECT id FROM private.lesson_comparisons WHERE slug = 'ana205-order';
GRANT SELECT ON x TO authenticated;

-- Nobody gets a version before both switches are on and it has started -----------
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'learning.lesson_comparisons';
SELECT is(pg_temp.open(101), NULL, 'Nothing is given out while the switch is off');
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('learning.lesson_comparisons', 'analytics.product_events');
SELECT is(pg_temp.open(101), NULL, 'Nothing is given out before it starts');
SELECT is(pg_temp.admin('SELECT public.get_lesson_comparisons()') #>> '{comparisons,0,report,status}',
  'not_started', 'The report says that it has not started');

-- Only an administrator starts, stops and reads ------------------------------------
SELECT pg_temp.act_as(101);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.start_lesson_comparison((SELECT id FROM x))', '42501', NULL, 'A learner cannot start one');
SELECT throws_ok('SELECT public.stop_lesson_comparison((SELECT id FROM x))', '42501', NULL, 'A learner cannot stop one');
SELECT throws_ok('SELECT public.get_lesson_comparisons()', '42501', NULL, 'A learner cannot read them');
SELECT throws_ok('SELECT * FROM private.lesson_comparison_blocks', '42501', NULL, 'The other version cannot be read directly');
SELECT throws_ok('SELECT * FROM analytics.lesson_comparison_people', '42501', NULL, 'Who got what cannot be read directly');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon', 'public.open_lesson_version(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_lesson_comparisons()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.start_lesson_comparison(uuid,integer)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.export_my_lesson_versions()', 'EXECUTE'),
  'Visitors who are not signed in can call none of it');
SELECT ok(NOT has_function_privilege('authenticated',
  'private.add_lesson_comparison(text,uuid,text,text,jsonb,uuid[],integer,integer,text)', 'EXECUTE')
  AND NOT has_function_privilege('service_role',
  'private.add_lesson_comparison(text,uuid,text,text,jsonb,uuid[],integer,integer,text)', 'EXECUTE'),
  'Only a migration writes one');
SELECT throws_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.start_lesson_comparison((SELECT id FROM x), 181)::text)') $$,
  '22023', NULL, 'It runs for 180 days at most');
SELECT lives_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.start_lesson_comparison((SELECT id FROM x))::text)') $$,
  'An administrator starts it');
SELECT throws_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.start_lesson_comparison((SELECT id FROM x))::text)') $$,
  '22023', NULL, 'It starts once');
SELECT pg_temp.add('ana205-second', '[{"block_type":"markdown","content":{"text":"New"}}]');
SELECT throws_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.start_lesson_comparison(
  (SELECT id FROM private.lesson_comparisons WHERE slug = ''ana205-second''))::text)') $$,
  NULL, NULL, 'Two comparisons of one lesson cannot run together');

UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'learning.lesson_comparisons';
SELECT is(pg_temp.open(101), NULL, 'A running comparison gives nothing out while its switch is off');
UPDATE private.site_feature_controls SET enabled = (feature_key <> 'analytics.product_events')
 WHERE feature_key IN ('learning.lesson_comparisons', 'analytics.product_events');
SELECT is(pg_temp.open(101), NULL, 'Nor while analytics is off');
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'analytics.product_events';

-- Who is in it ---------------------------------------------------------------------
SELECT throws_ok($$ SELECT pg_temp.open(NULL) $$, '42501', NULL, 'It needs an account');
SELECT is(pg_temp.open(2), NULL, 'A guest gets the published lesson');
SELECT is(pg_temp.open(3), NULL, 'Someone who did not opt in gets the published lesson');
SELECT is(pg_temp.open(4), NULL, 'Someone who is not eligible gets the published lesson');
SELECT is(pg_temp.open(5), NULL, 'Someone who withdrew gets the published lesson');
SELECT is(pg_temp.open(6), NULL, 'Someone who agreed to an earlier notice gets the published lesson');
SELECT is(pg_temp.open(101, 'a2'), NULL, 'Other lessons are not affected');
SELECT is((SELECT count(*) FROM analytics.lesson_comparison_people), 0::bigint, 'None of them was recorded');

INSERT INTO private.learner_progress_events (user_id, idempotency_key, payload_sha256, event_type,
  content_kind, content_id, version_key, occurred_at, reporting_date_utc)
VALUES (pg_temp.person(102), 'ana205-102', repeat('a', 64), 'lesson_completed', 'legacy_lesson',
        pg_temp.id('a1')::text, 'v1', now() - interval '1 day', current_date - 1);
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
VALUES (pg_temp.id('c1'), pg_temp.person(103), 1, now() - interval '1 day');
SELECT is(pg_temp.open(102), NULL, 'Someone who already studied the lesson is left out');
SELECT is(pg_temp.open(103), NULL, 'Someone who already answered one of the questions is left out');

SELECT ok(pg_temp.open(101)->>'version' IN ('published', 'other'), 'The first person who opens it gets a version');
SELECT is((SELECT count(DISTINCT pg_temp.open(101)->>'version') FROM generate_series(1, 10)), 1::bigint,
  'And keeps it');
SELECT is((SELECT count(*) FROM analytics.lesson_comparison_people), 1::bigint, 'One person, one row');
DO $$ BEGIN PERFORM pg_temp.open(n) FROM generate_series(104, 203) AS n; END $$;
SELECT ok((SELECT count(*) BETWEEN 25 AND 76 FROM analytics.lesson_comparison_people WHERE version = 'other'),
  'About half get each version');
SELECT is((SELECT count(*) FROM generate_series(104, 203) AS n
            WHERE pg_temp.version_of(n) = 'other'
              AND (SELECT array_agg(b->>'id') FROM jsonb_array_elements(pg_temp.open(n)->'blocks') AS b)
                  IS DISTINCT FROM ARRAY[pg_temp.id('b2')::text, pg_temp.id('b1')::text]), 0::bigint,
  'The other version comes with its blocks, in order');
SELECT is((SELECT count(*) FROM generate_series(104, 203) AS n
            WHERE pg_temp.version_of(n) = 'published' AND pg_temp.open(n)->'blocks' <> 'null'), 0::bigint,
  'The published version comes without blocks: the app has them');
SELECT is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys((SELECT pg_temp.open(n)->'blocks'->0
             FROM generate_series(104, 203) AS n WHERE pg_temp.version_of(n) = 'other' LIMIT 1)) AS k),
  ARRAY['block_type','content','created_at','id','lesson_id','metadata','sort_order','updated_at'],
  'A block looks like a block of a lesson');

-- What is kept about a person ---------------------------------------------------------
SELECT pg_temp.act_as(104);
SET LOCAL ROLE authenticated;
SELECT is(public.export_my_lesson_versions() #>> '{0,lesson_id}', pg_temp.id('a1')::text, 'People can export it');
RESET ROLE;
SELECT is(jsonb_array_length((SELECT pg_temp.admin('SELECT public.export_my_lesson_versions()'))), 0,
  'Only their own');
UPDATE analytics.product_consents SET consented = false WHERE user_id = pg_temp.person(104);
SELECT is(pg_temp.version_of(104), NULL, 'Opting out deletes it');
SELECT is(pg_temp.open(104), NULL, 'After opting out the lesson opens as published');
DELETE FROM analytics.product_consents WHERE user_id = pg_temp.person(105);
SELECT is(pg_temp.version_of(105), NULL, 'So does a deleted consent');
DELETE FROM public.users WHERE id = pg_temp.person(106);
DELETE FROM auth.users WHERE id = pg_temp.person(106);
SELECT is((SELECT count(*) FROM analytics.lesson_comparison_people WHERE user_id = pg_temp.person(106)), 0::bigint,
  'Deleting the account deletes it');
SELECT ok(pg_temp.person(107) IN (SELECT analytics.people_with_records()),
  'The daily check looks at these people too');

-- A changed lesson stops it ---------------------------------------------------------------
UPDATE public.lesson_blocks SET content = '{"text":"Edited"}' WHERE id = pg_temp.id('b1');
SELECT is(pg_temp.open(107), NULL, 'After an edit of the lesson everyone gets the published one');
SELECT is(pg_temp.admin('SELECT public.get_lesson_comparisons()') #>> '{comparisons,1,lesson_changed}',
  'true', 'The report says so');
UPDATE public.lesson_blocks SET content = '{"text":"Explanation"}' WHERE id = pg_temp.id('b1');

-- The result --------------------------------------------------------------------------------
DELETE FROM analytics.lesson_comparison_people;
DELETE FROM private.item_response_log;
DELETE FROM private.learner_progress_events WHERE content_id = pg_temp.id('a1')::text;
UPDATE private.lesson_comparisons SET started_at = now() - interval '60 days', ends_at = now() + interval '60 days'
 WHERE id = (SELECT id FROM x);
CREATE FUNCTION pg_temp.result() RETURNS jsonb LANGUAGE sql AS
$$ SELECT analytics.lesson_comparison_result((SELECT id FROM x), now()) $$;
-- 24 and 24 people, 50 to 27 days ago. Published: 12 right, 12 wrong. Other: 18 and 6.
INSERT INTO analytics.lesson_comparison_people (comparison_id, user_id, version, first_opened_at)
SELECT (SELECT id FROM x), pg_temp.person(110 + n), CASE WHEN n % 2 = 0 THEN 'published' ELSE 'other' END,
       now() - interval '50 days' + make_interval(hours => n * 11) FROM generate_series(1, 48) AS n;
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
SELECT pg_temp.id('c1'), pg_temp.person(110 + n),
       CASE WHEN n % 2 = 0 THEN (n % 4 = 0)::int ELSE (n % 8 <> 1)::int END,
       now() - interval '49 days' + make_interval(hours => n * 11) FROM generate_series(1, 48) AS n;
SELECT is(pg_temp.result()->>'status', 'waiting', 'No result before the planned number of people');
SELECT is(pg_temp.result()->'result', 'null'::jsonb, 'And no score at all');
SELECT is(pg_temp.result()->'answered', '{"status":"measured","people":48,"count":48}'::jsonb, 'Only how many there are');

-- One more in each group, who has not had 14 days yet.
INSERT INTO analytics.lesson_comparison_people (comparison_id, user_id, version, first_opened_at) VALUES
  ((SELECT id FROM x), pg_temp.person(160), 'published', now() - interval '13 days'),
  ((SELECT id FROM x), pg_temp.person(161), 'other', now() - interval '13 days');
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at) VALUES
  (pg_temp.id('c1'), pg_temp.person(160), 0, now() - interval '1 day'),
  (pg_temp.id('c1'), pg_temp.person(161), 1, now() - interval '1 day');
SELECT is(pg_temp.result()->>'status', 'waiting', 'Everyone has the same time to answer before they count');
UPDATE analytics.lesson_comparison_people SET first_opened_at = now() - interval '14 days'
 WHERE user_id IN (pg_temp.person(160), pg_temp.person(161));
SELECT is(pg_temp.result()->>'status', 'complete', 'Then the result is complete');
SELECT is(pg_temp.result() #> '{result,groups,published}' ->> 'score', '0.480', 'The score of the published version: 12 of 25');
SELECT is(pg_temp.result() #> '{result,groups,other}' ->> 'score', '0.760', 'The score of the other version: 19 of 25');
SELECT is((SELECT array_agg(round((pg_temp.result() #>> ARRAY['result', k])::numeric, 2)) FROM unnest(ARRAY['change','low','high']) AS k),
  ARRAY[0.28, 0.00, 0.56], 'The difference and its range');
SELECT is(pg_temp.result() #> '{result,groups,other,finished_share}', '0.000'::jsonb, 'Nobody finished the lesson');

-- What must not count: later people, later answers, other questions, earlier answers.
INSERT INTO analytics.lesson_comparison_people (comparison_id, user_id, version, first_opened_at)
SELECT (SELECT id FROM x), pg_temp.person(200 + n), CASE WHEN n % 2 = 0 THEN 'published' ELSE 'other' END,
       now() - interval '14 days' FROM generate_series(1, 20) AS n;
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
SELECT pg_temp.id('c1'), pg_temp.person(200 + n), n % 2, now() - interval '1 day' FROM generate_series(1, 20) AS n;
SELECT is((pg_temp.result() #>> '{result,change}'), '0.280', 'People after the planned number do not move the result');
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at) VALUES
  (pg_temp.id('c3'), pg_temp.person(111), 1, now() - interval '49 days'),
  (pg_temp.id('c2'), pg_temp.person(113), 0, now());
SELECT is((pg_temp.result() #>> '{result,change}'), '0.280', 'Other questions and late answers do not count');

-- An end before the planned number.
DELETE FROM analytics.lesson_comparison_people WHERE user_id >= pg_temp.person(160);
UPDATE private.lesson_comparisons SET stopped_at = now() - interval '13 days' WHERE id = (SELECT id FROM x);
SELECT is(pg_temp.result()->>'status', 'waiting', 'After the end the last people still get their days');
UPDATE private.lesson_comparisons SET stopped_at = now() - interval '14 days' WHERE id = (SELECT id FROM x);
SELECT is(pg_temp.result()->>'status', 'fewer_than_planned', 'Then it says that there are fewer than planned');
DELETE FROM analytics.lesson_comparison_people WHERE user_id < pg_temp.person(121);
SELECT is(pg_temp.result()->>'status', 'too_few', 'Under 20 people in a group there is no result');

SELECT throws_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.stop_lesson_comparison((SELECT id FROM x))::text)') $$,
  '22023', 'This comparison is not running', 'It stops once');
SELECT throws_ok($$ SELECT pg_temp.admin('SELECT to_jsonb(public.start_lesson_comparison((SELECT id FROM x))::text)') $$,
  '22023', 'This comparison cannot be started', 'A stopped comparison does not start again');

-- Protection of learners, while it still runs.
UPDATE private.lesson_comparisons SET stopped_at = NULL WHERE id = (SELECT id FROM x);
DELETE FROM analytics.lesson_comparison_people;
INSERT INTO analytics.lesson_comparison_people (comparison_id, user_id, version, first_opened_at)
SELECT (SELECT id FROM x), pg_temp.person(110 + n), CASE WHEN n % 2 = 0 THEN 'published' ELSE 'other' END,
       now() - interval '50 days' + make_interval(hours => n * 11) FROM generate_series(1, 48) AS n;
SELECT is(pg_temp.result()->>'other_clearly_worse', 'false', 'No alarm for a version that is not worse');
UPDATE private.item_response_log SET score = (pg_temp.version_of(right(user_id::text, 3)::int) = 'published')::int
 WHERE pg_temp.version_of(right(user_id::text, 3)::int) IS NOT NULL;
SELECT ok((pg_temp.result()->>'other_clearly_worse')::boolean AND pg_temp.result()->>'status' = 'waiting',
  'A version that is clearly worse is reported before the end');

SELECT * FROM finish();
ROLLBACK;
