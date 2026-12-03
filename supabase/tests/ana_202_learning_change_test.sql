-- ANA-202: the answer log keeps real first answers, people can export them, and
-- the Learning report compares like with like. Who counts, which answers pair
-- up, and when a figure is withheld.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(42);

SELECT is((SELECT approved_policy_version FROM analytics.product_release_gate WHERE id = 1),
  'basic-2026-12-04', 'The notice that names first answers is the approved one');

-- CI is clean; a long-lived local database may not be.
DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana202-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2020000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
CREATE FUNCTION pg_temp.id(k text) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2020000-0000-4000-8000-0000000000' || k)::uuid $$;

-- 1 admin; 3 and 4 learners who never opted in; 11-39 opted in.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), 'ana202-' || n || '@example.invalid', false,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (VALUES (1), (3), (4)) AS a(n) UNION ALL
SELECT pg_temp.person(n), 'ana202-' || n || '@example.invalid', false,
       '{"product_analytics_eligible":true}'::jsonb FROM generate_series(11, 39) AS n;
INSERT INTO public.users (id, email)
SELECT id, email FROM auth.users WHERE email LIKE 'ana202-%' ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(1), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT pg_temp.person(n), true, now(), 'pgtap-ana202-v1' FROM generate_series(11, 39) AS n;

-- One goal. The old version (retired) and the live one hold the same question 1.
-- Live objective 1 has two lessons, objective 2 has one.
CREATE TEMP TABLE c0 AS SELECT analytics.content_coverage() AS c;
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public)
VALUES (pg_temp.id('a1'), 'certification', 'ANA-202 goal', 'ana-202-goal', 'published', true);
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
  (pg_temp.id('b0'), pg_temp.id('a1'), 'v0', 'draft'), (pg_temp.id('b1'), pg_temp.id('a1'), 'v1', 'draft');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type) VALUES
  (pg_temp.id('c0'), pg_temp.id('b0'), 'Old objective', '1', 'objective'),
  (pg_temp.id('c1'), pg_temp.id('b1'), 'Objective 1', '1', 'objective'),
  (pg_temp.id('c2'), pg_temp.id('b1'), 'Objective 2', '2', 'objective');
INSERT INTO public.lessons (id, title, user_id, visibility)
SELECT pg_temp.id('d' || n), 'ANA-202 lesson ' || n, pg_temp.person(1), 'public' FROM generate_series(1, 3) AS n;
INSERT INTO public.curriculum_node_lessons (curriculum_node_id, lesson_id) VALUES
  (pg_temp.id('c1'), pg_temp.id('d1')), (pg_temp.id('c1'), pg_temp.id('d2')),
  (pg_temp.id('c2'), pg_temp.id('d3'));
INSERT INTO public.knowledge_concepts (id, slug, name) VALUES
  (pg_temp.id('f0'), 'ana202-old', 'Old'), (pg_temp.id('f1'), 'ana202-one', 'One'),
  (pg_temp.id('f2'), 'ana202-two', 'Two');
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
  (pg_temp.id('c0'), pg_temp.id('f0')), (pg_temp.id('c1'), pg_temp.id('f1')),
  (pg_temp.id('c2'), pg_temp.id('f2'));
CREATE FUNCTION pg_temp.checks(p_version uuid, p_slug text, a integer, b integer) RETURNS void
LANGUAGE sql AS $$
  SELECT public.ingest_held_out_items(p_version, (
    SELECT jsonb_agg(jsonb_build_object(
      'key', 'ana202-' || g, 'interaction_type', 'numeric_entry',
      'prompt', 'Evaluate 20 + ' || g || ' (ana202)',
      'scoring_spec', jsonb_build_object('correct_value', 20 + g, 'tolerance', 0),
      'explanation', 'Add.', 'concept_slugs', jsonb_build_array(p_slug),
      'review', jsonb_build_object(
        'author_ref', 'ai-drafted-by-claude', 'ai_drafted', true,
        'reviewer_kind', 'ai', 'reviewer_model', 'fictional-model',
        'reviewer_ref', 'ai-review:independent-model', 'reviewer_qualification', 'AI review checklist v1',
        'reviewed_on', '2026-12-01', 'review_status', 'approved', 'rights_review_status', 'approved')))
    FROM generate_series(a, b) g));
$$;
SELECT pg_temp.checks(pg_temp.id('b0'), 'ana202-old', 1, 1);
SELECT pg_temp.checks(pg_temp.id('b0'), 'ana202-old', 21, 21);
SELECT pg_temp.checks(pg_temp.id('b1'), 'ana202-one', 1, 7);
SELECT pg_temp.checks(pg_temp.id('b1'), 'ana202-two', 8, 9);
CREATE TEMP TABLE q AS
  SELECT CASE WHEN r.target_version_id = pg_temp.id('b0') AND r.item_key = 'ana202-1' THEN 0
              ELSE replace(r.item_key, 'ana202-', '')::int END AS n,
         r.assessment_item_id AS id
    FROM private.held_out_item_reviews r
   WHERE r.target_version_id IN (pg_temp.id('b0'), pg_temp.id('b1'));
-- 1-4, 8 and 9 carry the same labels; 5 is harder; 6 and 7 are not labelled.
UPDATE public.assessment_items i
   SET difficulty = CASE WHEN q.n = 5 THEN 'advanced' ELSE 'beginner' END,
       cognitive_level = CASE WHEN q.n IN (6, 7) THEN NULL ELSE 'recall' END
  FROM q WHERE q.id = i.id;
UPDATE public.target_versions SET status = 'review_ready' WHERE id = pg_temp.id('b0');
UPDATE public.target_versions SET status = 'published' WHERE id = pg_temp.id('b0');
UPDATE public.target_versions SET status = 'retired' WHERE id = pg_temp.id('b0');
UPDATE public.target_versions SET status = 'review_ready' WHERE id = pg_temp.id('b1');
UPDATE public.target_versions SET status = 'published' WHERE id = pg_temp.id('b1');

-- The answer log -------------------------------------------------------------
CREATE FUNCTION pg_temp.grade(n integer, p_q integer, p_response jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE v jsonb; v_item uuid := (SELECT id FROM q WHERE q.n = p_q);
BEGIN
  PERFORM set_config('request.jwt.claims', CASE WHEN n IS NULL THEN '' ELSE
    json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text END, true);
  PERFORM set_config('request.jwt.claim.sub', coalesce(pg_temp.person(n)::text, ''), true);
  IF n IS NULL THEN SET LOCAL ROLE anon; ELSE SET LOCAL ROLE authenticated; END IF;
  v := public.grade_and_record_assessment_items(
    jsonb_build_array(jsonb_build_object('item_id', v_item, 'response', p_response)));
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.kept(n integer) RETURNS integer[] LANGUAGE sql AS $$
  SELECT ARRAY[(SELECT count(*)::int FROM private.item_response_log WHERE user_id = pg_temp.person(n)),
               (SELECT count(*)::int FROM private.item_answers_shown WHERE user_id = pg_temp.person(n))] $$;
SELECT is(pg_temp.grade(11, 1, 'false')->0->'scoring_spec'->'correct_value', '21'::jsonb,
  'A question left unanswered still shows its answer');
SELECT is(pg_temp.kept(11), ARRAY[0, 1], 'but is not logged as a wrong first answer');
SELECT is(pg_temp.grade(11, 1, '"21"')->0->>'is_correct', 'true', 'Answering it later is graded');
SELECT is(pg_temp.kept(11), ARRAY[0, 1], 'and is not a first answer: the answer had been shown');
SELECT pg_temp.grade(11, 2, '"0"');
SELECT pg_temp.grade(11, 2, 'false');
SELECT is(pg_temp.kept(11), ARRAY[1, 1], 'A question answered first stays a first answer');
SELECT is((SELECT score FROM private.item_response_log WHERE user_id = pg_temp.person(11)), 0::numeric,
  'A wrong answer is logged as wrong');
SELECT pg_temp.grade(3, 1, 'false'), pg_temp.grade(3, 2, '"22"');
SELECT is(pg_temp.kept(3), ARRAY[0, 0], 'Nothing is kept about a person who did not opt in');
SELECT pg_temp.grade(NULL, 1, 'false');
SELECT is((SELECT count(*)::int FROM private.item_answers_shown s JOIN q ON q.id = s.item_id), 1,
  'nor about a signed-out visitor');
SELECT ok(NOT has_table_privilege('authenticated', 'private.item_answers_shown', 'select, insert, update, delete')
      AND NOT has_table_privilege('anon', 'private.item_answers_shown', 'select, insert, update, delete'),
  'Nobody but the server can read or write it');

-- Export ---------------------------------------------------------------------
CREATE FUNCTION pg_temp.export(n integer) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claims', CASE WHEN n IS NULL THEN '' ELSE
    json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text END, true);
  PERFORM set_config('request.jwt.claim.sub', coalesce(pg_temp.person(n)::text, ''), true);
  SET LOCAL ROLE authenticated;
  v := public.export_my_scored_answers();
  RESET ROLE;
  RETURN v;
END $$;
SELECT is((SELECT jsonb_build_array(e->'first_answers'->0->'question_id', e->'first_answers'->0->'score',
                    jsonb_array_length(e->'first_answers'), e->'answers_shown'->0->'question_id',
                    jsonb_array_length(e->'answers_shown'))
             FROM pg_temp.export(11) AS e),
  (SELECT jsonb_build_array((SELECT id FROM q WHERE n = 2), 0, 1, (SELECT id FROM q WHERE n = 1), 1)),
  'The export holds the person''s own first answer and shown answer');
SELECT is(pg_temp.export(12), '{"first_answers":[],"answers_shown":[]}'::jsonb, 'and nobody else''s');
SELECT throws_ok($$ SELECT pg_temp.export(NULL) $$, '42501', NULL, 'It needs a signed-in person');
SELECT ok(NOT has_function_privilege('anon', 'public.export_my_scored_answers()', 'execute'),
  'A signed-out visitor cannot call it');
UPDATE analytics.product_consents SET consented = false WHERE user_id = pg_temp.person(11);
SELECT is(pg_temp.kept(11), ARRAY[0, 0], 'Withdrawing deletes both');
UPDATE analytics.product_consents SET consented = true WHERE user_id = pg_temp.person(11);

-- Before and after -------------------------------------------------------------
CREATE FUNCTION pg_temp.mark(a integer, b integer, p_lesson integer, p_ago interval,
  p_type text DEFAULT 'lesson_completed') RETURNS void LANGUAGE sql AS $$
  INSERT INTO private.learner_progress_events (user_id, idempotency_key, payload_sha256, event_type,
    content_kind, content_id, version_key, occurred_at, reporting_date_utc)
  SELECT pg_temp.person(n), gen_random_uuid()::text, repeat('a', 64), p_type, 'legacy_lesson',
         pg_temp.id('d' || p_lesson)::text, 'v', now() - p_ago, (now() - p_ago)::date
    FROM generate_series(a, b) AS n $$;
CREATE FUNCTION pg_temp.answer(a integer, b integer, p_q integer, p_score numeric, p_ago interval)
RETURNS void LANGUAGE sql AS $$
  INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
  SELECT q.id, pg_temp.person(g), p_score, now() - p_ago FROM generate_series(a, b) AS g, q WHERE q.n = p_q $$;
CREATE FUNCTION pg_temp.change() RETURNS jsonb LANGUAGE sql AS
$$ SELECT analytics.learning_change(now()) $$;

SELECT is(pg_temp.change()->'after'->'compared', '{"status":"measured","people":0,"count":0}'::jsonb,
  'Nobody has finished anything: a real zero');
SELECT is(pg_temp.change()->'after'->'averages', 'null'::jsonb, 'and no average');

-- People 11-30 finished objective 1 thirty days ago (lesson 1 a day earlier).
SELECT pg_temp.mark(11, 30, 1, '31 days'), pg_temp.mark(11, 30, 2, '30 days');
-- Four people have a pair: wrong before they finished the second lesson, right
-- in the week after.
SELECT pg_temp.answer(11, 14, 1, 0, '30 days 12 hours'), pg_temp.answer(11, 14, 2, 1, '29 days');
SELECT is(pg_temp.change()->'after'->'compared', '{"status":"withheld"}'::jsonb, 'Four people are withheld');
SELECT is(pg_temp.change()->'after'->'directions', 'null'::jsonb, 'and so is how they did');
SELECT is(pg_temp.change()->'finished', '{"status":"measured","people":20,"count":20}'::jsonb,
  'Twenty finished an objective; sixteen of them have no pair');
SELECT pg_temp.answer(15, 25, 1, 0, '40 days'), pg_temp.answer(15, 25, 2, 1, '29 days');
SELECT is(pg_temp.change()->'after',
  '{"compared":{"status":"measured","people":15,"count":15},"averages":null,
    "directions":{"higher":15,"same":0,"lower":0}}'::jsonb,
  'Fifteen people: counts, but no average');
-- Five more did worse.
SELECT pg_temp.answer(26, 30, 1, 1, '40 days'), pg_temp.answer(26, 30, 2, 0, '29 days');
CREATE TEMP TABLE base AS SELECT pg_temp.change() AS r;
SELECT is((SELECT r->'after'->'averages' FROM base),
  '{"first":0.25,"second":0.75,"change":0.5,"low":0.083,"high":0.917}'::jsonb,
  'Twenty people: the averages and the range around the change');
SELECT is((SELECT r->'after'->'directions' FROM base), '{"higher":15,"same":0,"lower":5}'::jsonb,
  'how many did better, the same and worse');

-- What must change nothing.
SELECT pg_temp.answer(11, 20, 5, 1, '40 days');
SELECT is(pg_temp.change(), (SELECT r FROM base), 'A harder question is not compared with an easier one');
SELECT pg_temp.answer(11, 20, 6, 1, '40 days'), pg_temp.answer(11, 20, 7, 0, '29 days');
SELECT is(pg_temp.change(), (SELECT r FROM base), 'Questions without a thinking level are not compared');
SELECT pg_temp.mark(3, 3, 1, '31 days'), pg_temp.mark(3, 3, 2, '30 days'),
       pg_temp.answer(3, 3, 1, 0, '40 days'), pg_temp.answer(3, 3, 2, 1, '29 days');
SELECT is(pg_temp.change(), (SELECT r FROM base), 'A person who did not opt in is not counted');
SELECT pg_temp.mark(31, 31, 1, '31 days'),
       pg_temp.answer(31, 32, 1, 0, '40 days'), pg_temp.answer(31, 32, 2, 1, '29 days'),
       pg_temp.mark(32, 32, 1, '31 days'), pg_temp.mark(32, 32, 2, '30 days'),
       pg_temp.mark(32, 32, 2, '28 days', 'lesson_uncompleted');
SELECT is(pg_temp.change(), (SELECT r FROM base),
  'One of two lessons, or a lesson marked complete and taken back, is not finishing');
SELECT pg_temp.mark(33, 33, 1, '201 days'), pg_temp.mark(33, 33, 2, '200 days'),
       pg_temp.answer(33, 33, 1, 0, '210 days'), pg_temp.answer(33, 33, 2, 1, '199 days');
SELECT is(pg_temp.change(), (SELECT r FROM base), 'Finished more than 180 days ago is left out');

-- The same question again, in another version of the goal.
-- Person 39 only answered afterwards.
SELECT pg_temp.mark(n, n, 1, '31 days'), pg_temp.mark(n, n, 2, '30 days')
  FROM (VALUES (34), (35), (36), (37), (39)) AS x(n);
SELECT pg_temp.answer(34, 35, 0, 0, '50 days'), pg_temp.answer(34, 37, 4, 0, '40 days'),
       pg_temp.answer(34, 36, 1, 1, '29 days'), pg_temp.answer(39, 39, 2, 1, '29 days');
INSERT INTO private.item_answers_shown (item_id, user_id, shown_at)
SELECT q.id, pg_temp.person(36), now() - interval '50 days' FROM q WHERE q.n = 0;
SELECT is(pg_temp.change()->'after', (SELECT r->'after' FROM base),
  'A question already answered or shown in an older version is not new evidence, and one side is no pair');
SELECT is(pg_temp.change()->'finished', '{"status":"measured","people":25,"count":25}'::jsonb,
  'Those five finished, without a pair');
DELETE FROM private.learner_progress_events WHERE user_id = pg_temp.person(37);
SELECT is(pg_temp.change()->'finished', '{"status":"withheld"}'::jsonb,
  'Four people without a pair could be worked out, so the number who finished is withheld');

-- A second objective for one person: they still count once.
SELECT pg_temp.mark(11, 11, 3, '30 days'),
       pg_temp.answer(11, 11, 8, 1, '40 days'), pg_temp.answer(11, 11, 9, 1, '29 days');
SELECT is(pg_temp.change()->'after'->'compared', '{"status":"measured","people":20,"count":21}'::jsonb,
  'One person with two objectives is one person');
SELECT is((SELECT jsonb_build_array(a->'first', a->'second', a->'change')
             FROM (SELECT pg_temp.change()->'after'->'averages' AS a) x),
  '[0.275, 0.750, 0.475]'::jsonb, 'whose objectives are averaged before people are');

-- A week or more later.
SELECT pg_temp.answer(11, 15, 3, 1, '20 days');
SELECT is(pg_temp.change()->'later',
  '{"compared":{"status":"measured","people":5,"count":5},"averages":null,
    "directions":{"higher":0,"same":5,"lower":0}}'::jsonb,
  'Right in the first week and right again later: kept');
SELECT is(pg_temp.change()->'after'->'compared'->'people', '20'::jsonb,
  'A later answer does not count as the week after');
SELECT pg_temp.answer(16, 18, 3, 0, '20 days');
SELECT is(pg_temp.change()->'later'->'directions', 'null'::jsonb,
  'Three people did worse later: no direction is shown');
UPDATE private.learner_progress_events SET occurred_at = occurred_at - interval '70 days'
 WHERE user_id BETWEEN pg_temp.person(11) AND pg_temp.person(18);
UPDATE private.item_response_log SET responded_at = responded_at - interval '70 days'
 WHERE user_id BETWEEN pg_temp.person(11) AND pg_temp.person(18)
   AND item_id NOT IN (SELECT id FROM q WHERE n = 3);
SELECT is(pg_temp.change()->'later'->'compared'->'people', '0'::jsonb,
  'More than 60 days later says little about the lessons, and is left out');

-- Content that could be compared, and the report -----------------------------------
SELECT is((SELECT (analytics.content_coverage()->>'objectives_comparable')::int
                - (c->>'objectives_comparable')::int FROM c0), 2,
  'Both live objectives have two questions with the same labels');
INSERT INTO public.moderation_reports (id, reporter_id, target_type, target_id, reason, description, status)
SELECT pg_temp.id('71'), NULL, 'question', q.id, 'other', '[Item Analytics Auto-Flag] low_discrimination', 'pending'
  FROM q WHERE q.n = 2;
INSERT INTO public.item_analytics (item_id, response_count, flagged_reasons, auto_flagged, moderation_report_id)
SELECT q.id, 30, ARRAY['low_discrimination'], true, pg_temp.id('71') FROM q WHERE q.n = 2;
SELECT is(pg_temp.change()->'after'->'compared', '{"status":"withheld"}'::jsonb,
  'A question reported as unreliable takes its comparisons with it');

CREATE FUNCTION pg_temp.report(n integer) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true);
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_learning(7);
  RESET ROLE;
  RETURN v;
END $$;
SELECT ok((SELECT r->'learning_change' = pg_temp.change() AND NOT r::text ~ 'a2020000|example\.invalid|ANA-202'
             FROM pg_temp.report(1) AS r),
  'The administrator''s report carries it and names nobody and nothing');
SELECT throws_ok($$ SELECT pg_temp.report(11) $$, '42501', NULL, 'A learner is refused');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace,
         (VALUES ('anon'), ('authenticated')) AS r(role)
   WHERE n.nspname = 'analytics'
     AND p.proname IN ('independent_checks', 'learning_change', 'learning_change_part')
     AND has_function_privilege(r.role, p.oid, 'execute')),
  'The functions behind it cannot be called directly');

SELECT * FROM finish();
ROLLBACK;
