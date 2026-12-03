-- ANA-204: the gap report. Who may read it, which goals it names, small groups
-- that cannot be told from none, and agreement with the coverage matrix, the
-- moderators' fill list and the Learning report.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(42);

-- CI is clean; a long-lived local database may not be.
DELETE FROM analytics.product_events;
DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana204-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2040000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;

-- 1 admin; 2 guest holding the admin role; 3 learner; 4 moderator;
-- 11-40 eligible learners, opted in below as each part of the test needs them.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), CASE WHEN n <> 2 THEN 'ana204-' || n || '@example.invalid' END, n = 2,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT generate_series(1, 4) UNION ALL SELECT generate_series(11, 40)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'ana204-' || n || '@example.invalid'
  FROM (SELECT generate_series(1, 4) UNION ALL SELECT generate_series(11, 40)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES
 (pg_temp.person(1), 'admin'), (pg_temp.person(2), 'admin'), (pg_temp.person(4), 'moderator');

CREATE FUNCTION pg_temp.opt_in(a integer, b integer) RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
  SELECT pg_temp.person(n), true, now(), 'pgtap-ana204-v1' FROM generate_series(a, b) AS n
$$;
-- One search each by people a..b.
CREATE FUNCTION pg_temp.search(a integer, b integer, p_place text, p_band text,
  p_ago interval DEFAULT '1 hour')
RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
    occurred_at_client, received_at, properties, payload_sha256)
  SELECT pg_temp.person(n), gen_random_uuid(), gen_random_uuid(), 'resource_search_submitted',
         now() - p_ago - interval '1 second', now() - p_ago,
         jsonb_build_object('source_type', p_place, 'result_band', p_band), 'synthetic'
    FROM generate_series(a, b) AS n
$$;
-- People a..b choose goal g.
CREATE FUNCTION pg_temp.choose(a integer, b integer, g text, p_ago interval DEFAULT '1 hour',
  p_type text DEFAULT 'target')
RETURNS void LANGUAGE sql AS $$
  INSERT INTO public.learning_contexts (user_id, label, root_type, root_id, created_at)
  SELECT pg_temp.person(n), 'Goal', p_type, 'a2040000-0000-4000-8000-0000000000' || g, now() - p_ago
    FROM generate_series(a, b) AS n
$$;
-- The report as person n.
CREATE FUNCTION pg_temp.report(n integer, p_days integer DEFAULT 7)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_gaps(p_days);
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.goal(r jsonb, p_slug text) RETURNS jsonb LANGUAGE sql AS $$
  SELECT x FROM jsonb_array_elements(r->'goals'->'without_curriculum') AS x
   WHERE x->>'slug' = p_slug
$$;

-- Access ---------------------------------------------------------------------
SELECT ok(NOT has_function_privilege('anon', 'public.get_product_analytics_gaps(integer)', 'EXECUTE'),
  'Signed-out visitors cannot call the report');
SELECT ok(NOT has_function_privilege('authenticated', 'analytics.goals_without_curriculum()', 'EXECUTE')
   AND NOT has_function_privilege('authenticated', 'private.coverage_objective_gaps()', 'EXECUTE'),
  'Browsers cannot call the helpers behind it');
SELECT throws_ok(format('SELECT pg_temp.report(%s)', n), '42501', NULL, who || ' is refused')
  FROM (VALUES (2, 'A guest holding the admin role'), (3, 'An ordinary learner'),
               (4, 'A moderator')) AS x(n, who);
SELECT throws_ok('SELECT pg_temp.report(1, 14)', '22023', NULL, 'Only 1, 7 or 30 days');
SELECT throws_ok('SELECT pg_temp.report(1, NULL)', '22023', NULL, 'and a period is needed');

-- Goals ----------------------------------------------------------------------
CREATE TEMP TABLE r0 AS SELECT pg_temp.report(1) AS r;
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public)
SELECT ('a2040000-0000-4000-8000-0000000000' || k)::uuid, 'certification', 'ANA-204 ' || s,
       'ana-204-' || s, st, pub
  FROM (VALUES ('a1', 'nothing', 'published', true), ('a2', 'outline', 'published', true),
               ('a3', 'lessons', 'published', true), ('a4', 'full', 'published', true),
               ('a5', 'private', 'published', false), ('a6', 'draft', 'draft', true),
               ('a7', 'old', 'published', true)) AS x(k, s, st, pub);
INSERT INTO public.target_versions (id, target_id, version_code, status)
SELECT ('a2040000-0000-4000-8000-0000000000b' || n)::uuid,
       ('a2040000-0000-4000-8000-0000000000a' || n)::uuid, 'v1', 'published'
  FROM generate_series(1, 6) AS n;
-- Goal 7 lost its objectives: they are in a retired version only.
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
  ('a2040000-0000-4000-8000-0000000000b7', 'a2040000-0000-4000-8000-0000000000a7', 'v1', 'retired'),
  ('a2040000-0000-4000-8000-0000000000b8', 'a2040000-0000-4000-8000-0000000000a7', 'v2', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type)
SELECT ('a2040000-0000-4000-8000-0000000000c' || n)::uuid,
       ('a2040000-0000-4000-8000-0000000000b' || v)::uuid, 'Node ' || n, n::text, t
  FROM (VALUES (1, 2, 'domain'), (2, 3, 'unit'), (3, 4, 'objective'), (4, 4, 'objective'),
               (5, 5, 'objective'), (6, 7, 'objective'), (7, 4, 'domain')) AS x(n, v, t);
INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  ('a2040000-0000-4000-8000-0000000000d1', 'ANA-204 lesson', pg_temp.person(1), 'public');
INSERT INTO public.curriculum_node_lessons (curriculum_node_id, lesson_id) VALUES
  ('a2040000-0000-4000-8000-0000000000c2', 'a2040000-0000-4000-8000-0000000000d1'),
  ('a2040000-0000-4000-8000-0000000000c3', 'a2040000-0000-4000-8000-0000000000d1');
INSERT INTO public.lesson_blocks (lesson_id, block_type, content, sort_order) VALUES
  ('a2040000-0000-4000-8000-0000000000d1', 'markdown', '{"text":"Teaching"}', 1);
-- A graded question in the lesson is practice, and is not an independent check.
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
VALUES ('a2040000-0000-4000-8000-0000000000e0', 'a2040000-0000-4000-8000-0000000000d1',
  'single_choice', 'Practice', '{"options":["A","B"]}', '{"correct_index":0}', pg_temp.person(1));

CREATE TEMP TABLE r1 AS SELECT pg_temp.report(1) AS r;
SELECT is((SELECT pg_temp.goal(r, 'ana-204-nothing') FROM r1),
  '{"slug":"ana-204-nothing","title":"ANA-204 nothing","has":"nothing","people":null}'::jsonb,
  'A public goal with no curriculum is named');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-outline')->>'has' FROM r1), 'outline',
  'An outline without lessons is told apart');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-lessons')->>'has' FROM r1), 'lessons',
  'So are lessons without objectives');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-old')->>'has' FROM r1), 'nothing',
  'Objectives of a retired version do not count');
SELECT is((SELECT count(*)::int FROM r1, unnest(ARRAY['full', 'private', 'draft']) AS s
            WHERE pg_temp.goal(r, 'ana-204-' || s) IS NOT NULL), 0,
  'A goal with objectives, a private goal and a draft are not listed');
SELECT is((SELECT (r1.r->'goals'->>'public')::int - (r0.r->'goals'->>'public')::int FROM r0, r1), 5,
  'Five of the seven new goals are public and published');
SELECT is((SELECT jsonb_array_length(r->'goals'->'without_curriculum') FROM r1),
  (SELECT (c->>'goals')::int - (c->>'goals_with_curriculum')::int
     FROM analytics.content_coverage() AS c),
  'The list is exactly the goals the Learning report counts as having no curriculum');

-- Objectives -----------------------------------------------------------------
SELECT is((SELECT (r1.r->'objectives'->>'total')::int - (r0.r->'objectives'->>'total')::int FROM r0, r1), 2,
  'Two new public objectives');
SELECT is((SELECT (r1.r->'objectives'->>'incomplete')::int - (r0.r->'objectives'->>'incomplete')::int
             FROM r0, r1), 2, 'and both lack something');
SELECT is((SELECT jsonb_object_agg(k, (r1.r->'objectives'->'missing'->>k)::int
                                    - (r0.r->'objectives'->'missing'->>k)::int)
             FROM r0, r1, unnest(ARRAY['teach', 'example', 'practice', 'check']) AS k),
  '{"teach":1,"example":2,"practice":1,"check":2}'::jsonb,
  'Each missing part is counted once per objective, and private goals are left out');
SELECT is((SELECT (r->'objectives'->>'total')::int FROM r1),
  (SELECT (c->>'objectives')::int FROM analytics.content_coverage() AS c),
  'The same objectives as in the Learning report');
SELECT is((SELECT (r->'objectives'->>'total')::int - (r->'objectives'->'missing'->>'check')::int FROM r1),
  (SELECT (c->>'objectives_with_checks')::int FROM analytics.content_coverage() AS c),
  'and the same ones with enough checks');

-- Six independent checks, held by concept and not by lesson, are enough.
INSERT INTO public.knowledge_concepts (id, slug, name) VALUES
  ('a2040000-0000-4000-8000-0000000000f1', 'ana204-six', 'ANA-204 six');
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public) VALUES
  ('a2040000-0000-4000-8000-0000000000a8', 'certification', 'ANA-204 checked', 'ana-204-checked', 'published', true);
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
  ('a2040000-0000-4000-8000-0000000000b9', 'a2040000-0000-4000-8000-0000000000a8', 'v1', 'draft');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type) VALUES
  ('a2040000-0000-4000-8000-0000000000c8', 'a2040000-0000-4000-8000-0000000000b9', 'Node 8', '8', 'objective');
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
  ('a2040000-0000-4000-8000-0000000000c8', 'a2040000-0000-4000-8000-0000000000f1');
SELECT ok(public.ingest_held_out_items('a2040000-0000-4000-8000-0000000000b9', (
  SELECT jsonb_agg(jsonb_build_object(
    'key', 'ana204-' || g, 'interaction_type', 'numeric_entry',
    'prompt', 'Evaluate 9 + ' || g || ' (ana204)',
    'scoring_spec', jsonb_build_object('correct_value', 9 + g, 'tolerance', 0),
    'explanation', 'Add.', 'concept_slugs', '["ana204-six"]'::jsonb,
    'review', jsonb_build_object(
      'author_ref', 'ai-drafted-by-claude', 'ai_drafted', true,
      'reviewer_kind', 'ai', 'reviewer_model', 'fictional-model',
      'reviewer_ref', 'ai-review:independent-model', 'reviewer_qualification', 'AI review checklist v1',
      'reviewed_on', '2026-11-25', 'review_status', 'approved', 'rights_review_status', 'approved')))
  FROM generate_series(1, 6) g)) IS NOT NULL, 'Fixture: six independent checks');
UPDATE public.target_versions SET status = 'review_ready' WHERE id = 'a2040000-0000-4000-8000-0000000000b9';
UPDATE public.target_versions SET status = 'published' WHERE id = 'a2040000-0000-4000-8000-0000000000b9';
SELECT is((SELECT jsonb_object_agg(k, (n.r->'objectives'->'missing'->>k)::int
                                    - (r1.r->'objectives'->'missing'->>k)::int)
             FROM r1, (SELECT pg_temp.report(1) AS r) AS n,
                  unnest(ARRAY['teach', 'example', 'practice', 'check']) AS k),
  '{"teach":1,"example":1,"practice":1,"check":0}'::jsonb,
  'An objective with six independent checks and no lesson lacks everything but checks');

-- The moderators' fill list says the same.
CREATE FUNCTION pg_temp.fill() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(4)::text, true);
  SET LOCAL ROLE authenticated;
  v := public.get_coverage_fill_list(500);
  RESET ROLE;
  RETURN v;
END $$;
SELECT is((SELECT jsonb_object_agg(x->>'title', x->'missing') FROM jsonb_array_elements(pg_temp.fill()) AS x
            WHERE x->>'target_slug' IN ('ana-204-full', 'ana-204-checked')),
  '{"Node 3":["example","check"],"Node 4":["teach","example","practice","check"],
    "Node 8":["teach","example","practice"]}'::jsonb,
  'The fill list names the same missing parts');

-- Requests -------------------------------------------------------------------
INSERT INTO public.content_wanted_needs (title, status) VALUES
  ('ANA-204 open one', 'open'), ('ANA-204 open two', 'open'),
  ('ANA-204 waiting', 'proposed'), ('ANA-204 finished', 'closed');
SELECT is((SELECT jsonb_build_object(
      'open', (pg_temp.report(1)->'requests'->>'open')::int - (r->'requests'->>'open')::int,
      'to_review', (pg_temp.report(1)->'requests'->>'to_review')::int - (r->'requests'->>'to_review')::int)
    FROM r0), '{"open":2,"to_review":1}'::jsonb, 'Open and waiting requests are counted apart');

-- Nobody opted in ---------------------------------------------------------------
SELECT pg_temp.choose(11, 17, 'a1');
SELECT is((SELECT r->'goals'->>'choice_status' FROM r1), 'not_measured',
  'Nobody opted in: choices are not measured');
SELECT is(pg_temp.goal(pg_temp.report(1), 'ana-204-nothing')->'people', 'null'::jsonb,
  'and people who did not opt in are never counted');
SELECT is((SELECT r->'searches' FROM r1), '{"status":"not_measured","places":null}'::jsonb,
  'No search: not measured, not zero');

-- Small groups ------------------------------------------------------------------
SELECT pg_temp.opt_in(11, 14);
SELECT pg_temp.search(11, 14, 'library', 'none');
SELECT is(pg_temp.report(1)->'goals'->>'choice_status', 'small_cohort_suppressed',
  'Four opted in: choices are withheld');
SELECT is(pg_temp.report(1)->'searches', '{"status":"small_cohort_suppressed","places":null}'::jsonb,
  'Four searchers: no count');
SELECT pg_temp.opt_in(15, 40);
SELECT pg_temp.choose(18, 20, 'a2');
SELECT pg_temp.choose(21, 25, 'a3', '10 days');
SELECT pg_temp.choose(26, 30, 'a7', '1 hour', 'course');
CREATE TEMP TABLE r2 AS SELECT pg_temp.report(1) AS r;
SELECT is((SELECT r->'goals'->>'choice_status' FROM r2), 'measured', 'Thirty opted in: measured');
SELECT is((SELECT (pg_temp.goal(r, 'ana-204-nothing')->>'people')::int FROM r2), 7,
  'Seven people chose this goal');
SELECT is((SELECT jsonb_path_query_array(pg_temp.report(1, 30), '$.goals.without_curriculum[0 to 1].slug')),
  '["ana-204-nothing","ana-204-lessons"]'::jsonb, 'and the goals most people chose come first');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-outline')->'people' FROM r2), 'null'::jsonb,
  'A goal three people chose reads like one nobody chose');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-lessons')->'people' FROM r2), 'null'::jsonb,
  'Choices before the period are left out');
SELECT is((pg_temp.goal(pg_temp.report(1, 30), 'ana-204-lessons')->>'people')::int, 5,
  'and counted in a longer one');
SELECT is((SELECT pg_temp.goal(r, 'ana-204-old')->'people' FROM r2), 'null'::jsonb,
  'Another kind of goal with the same id is not this goal');

-- Searches ----------------------------------------------------------------------
SELECT pg_temp.search(15, 16, 'library', 'none');
SELECT pg_temp.search(11, 30, 'library', 'many');
SELECT pg_temp.search(31, 32, 'library_goal', 'few');
SELECT is(pg_temp.report(1)->'searches', '{"status":"measured","places":null}'::jsonb,
  'One small part hides the whole split');
SELECT pg_temp.search(33, 40, 'library_goal', 'few');
SELECT is(pg_temp.report(1)->'searches'->'places', '[
  {"place":"library","searches":{"status":"measured","people":20,"count":26},
   "found_nothing":{"status":"measured","people":6,"count":6},"share":0.231},
  {"place":"library_goal","searches":{"status":"measured","people":10,"count":10},
   "found_nothing":{"status":"measured","people":0,"count":0},"share":null}]'::jsonb,
  'Each place: searches, those that found nothing, and a share from twenty people up');
SELECT pg_temp.search(11, 40, 'library', 'none', '8 days');
SELECT is((pg_temp.report(1)->'searches'->'places'->0->'found_nothing'->>'count')::int, 6,
  'Searches before the period are left out');
SELECT is((pg_temp.report(1, 30)->'searches'->'places'->0->'found_nothing'->>'count')::int, 36,
  'and counted in a longer one');

-- What it never returns -------------------------------------------------------------
SELECT ok(pg_temp.report(1)::text !~ 'a2040000-0000-4000-8000',
  'No person, goal or lesson id is returned');
SELECT is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(pg_temp.report(1)) AS k),
  ARRAY['as_of', 'goals', 'min_people', 'min_people_for_share', 'not_measured', 'objectives',
        'requests', 'searches', 'window_days', 'window_start'], 'and nothing beyond the report');
SELECT ok(NOT EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.report(1)->'not_measured') x
                       WHERE coalesce(x->>'measure', '') = '' OR coalesce(x->>'reason', '') = '')
   AND jsonb_array_length(pg_temp.report(1)->'not_measured') = 2,
  'What it cannot say is named, with a reason');

SELECT * FROM finish();
ROLLBACK;
