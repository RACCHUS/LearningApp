-- ANA-108: the admin reports. Who may read them, small groups withheld, parts
-- that cannot be worked out by subtraction, opted-in people only, and content
-- figures that agree with the coverage matrix.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(67);

-- CI is clean; a long-lived local database may not be.
DELETE FROM analytics.product_events;
DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana108-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a1080000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;

-- 1 admin; 2 guest holding the admin role; 3 learner who never opted in;
-- 11-40 eligible learners, opted in below as each part of the test needs them.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), CASE WHEN n <> 2 THEN 'ana108-' || n || '@example.invalid' END, n = 2,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT generate_series(1, 3) UNION ALL SELECT generate_series(11, 40)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'ana108-' || n || '@example.invalid'
  FROM (SELECT generate_series(1, 3) UNION ALL SELECT generate_series(11, 40)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES
 (pg_temp.person(1), 'admin'), (pg_temp.person(2), 'admin');

CREATE FUNCTION pg_temp.opt_in(a integer, b integer) RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
  SELECT pg_temp.person(n), true, now(), 'pgtap-ana108-v1' FROM generate_series(a, b) AS n
$$;
-- One event each for people a..b.
CREATE FUNCTION pg_temp.events(a integer, b integer, p_name text, p_props jsonb,
  p_ago interval DEFAULT '1 hour', p_lag interval DEFAULT '1 second')
RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
    occurred_at_client, received_at, properties, payload_sha256)
  SELECT pg_temp.person(n), gen_random_uuid(), gen_random_uuid(), p_name,
         now() - p_ago - p_lag, now() - p_ago, p_props, 'synthetic'
    FROM generate_series(a, b) AS n
$$;
-- A report as person n.
CREATE FUNCTION pg_temp.report(n integer, p_report text, p_days integer DEFAULT 7)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true);
  SET LOCAL ROLE authenticated;
  EXECUTE format('SELECT public.get_product_analytics_%I($1)', p_report) INTO v USING p_days;
  RESET ROLE;
  RETURN v;
END $$;
CREATE FUNCTION pg_temp.parts(p jsonb) RETURNS jsonb LANGUAGE sql AS
$$ SELECT jsonb_object_agg(x->>'key', x->'people') FROM jsonb_array_elements(p->'parts') AS x $$;

-- Access ---------------------------------------------------------------------
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.proname IN ('get_product_analytics_usage',
              'get_product_analytics_learning', 'get_product_analytics_operations',
              'get_product_analytics_overview')
              AND has_function_privilege('anon', p.oid, 'EXECUTE')), 0::bigint,
  'Signed-out visitors cannot call any report');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'analytics'::regnamespace
              AND p.proname IN ('small_group_count', 'product_event_breakdown', 'content_coverage')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')), 0::bigint,
  'Browsers cannot call the helpers behind the reports');
SELECT throws_ok(format('SELECT pg_temp.report(%s, %L)', n, r), '42501', NULL,
  format('%s is refused for %s', r, CASE n WHEN 2 THEN 'a guest holding the admin role'
    ELSE 'an ordinary learner' END))
  FROM unnest(ARRAY['overview', 'usage', 'learning', 'operations']) AS r,
       unnest(ARRAY[2, 3]) AS n;
SELECT throws_ok(format('SELECT pg_temp.report(1, %L, 14)', r), '22023', NULL,
  r || ' takes only 1, 7 or 30 days')
  FROM unnest(ARRAY['overview', 'usage', 'learning', 'operations']) AS r;

-- Nothing recorded -----------------------------------------------------------
SELECT is(pg_temp.report(1, 'usage')->>'status', 'not_measured',
  'No events: usage is not measured');
SELECT ok(NOT pg_temp.report(1, 'usage') ?| ARRAY['active_people', 'searches', 'destinations'],
  'and carries no figures');
SELECT is(pg_temp.report(1, 'learning')->>'status', 'not_measured',
  'Nobody opted in: learning is not measured');
SELECT ok(NOT pg_temp.report(1, 'learning') ?| ARRAY['scored_questions', 'study_minutes'],
  'and carries no figures about people');
SELECT is(pg_temp.report(1, 'operations')->'pipeline', '{"status":"not_measured"}'::jsonb,
  'No events: the pipeline is not measured');
SELECT is(pg_temp.report(1, 'operations')->'accounts'->'opted_in',
  '{"status":"measured","people":0,"count":0}'::jsonb, 'Nobody opted in is a real zero');
SELECT ok(jsonb_array_length(pg_temp.report(1, r)->'not_measured') >= 3
    AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.report(1, r)->'not_measured') x
                     WHERE coalesce(x->>'measure', '') = '' OR coalesce(x->>'reason', '') = ''),
  r || ' names what it cannot measure, with a reason')
  FROM unnest(ARRAY['usage', 'learning', 'operations']) AS r;

-- Four people ----------------------------------------------------------------
SELECT pg_temp.opt_in(11, 14);
SELECT pg_temp.events(11, 14, 'surface_viewed', '{"surface":"learn"}');
SELECT is(pg_temp.report(1, 'usage')->>'status', 'small_cohort_suppressed',
  'Four active people: usage is withheld');
SELECT ok(NOT pg_temp.report(1, 'usage') ?| ARRAY['active_people', 'searches', 'destinations'],
  'and carries no figures');
SELECT is(pg_temp.report(1, 'learning')->>'status', 'small_cohort_suppressed',
  'Four opted-in people: learning is withheld');
SELECT is(pg_temp.report(1, 'operations')->'pipeline', '{"status":"small_cohort_suppressed"}'::jsonb,
  'Four active people: the pipeline shows no counts and no last event');
SELECT is(pg_temp.report(1, 'operations')->'accounts'->'opted_in', '{"status":"withheld"}'::jsonb,
  'Fewer than five opted in is withheld');

-- Seven people ---------------------------------------------------------------
SELECT pg_temp.opt_in(15, 17);
SELECT pg_temp.events(15, 17, 'surface_viewed', '{"surface":"learn"}');
SELECT pg_temp.events(11, 16, 'surface_viewed', '{"surface":"library"}');
SELECT pg_temp.events(11, 16, 'surface_viewed', '{"surface":"library"}');
SELECT pg_temp.events(11, 15, 'resource_search_submitted', '{"source_type":"library","result_band":"none"}');
SELECT pg_temp.events(11, 15, 'resource_search_submitted', '{"source_type":"library","result_band":"few"}');
SELECT pg_temp.events(16, 17, 'resource_search_submitted', '{"source_type":"library","result_band":"many"}');
SELECT pg_temp.events(11, 13, 'external_resource_clicked', '{"resource_id":"x:1","provider_category":"issuer"}');
SELECT pg_temp.events(11, 15, 'lesson_engaged', '{"resource_id":"l1","mode":"open"}');
SELECT pg_temp.events(11, 17, 'lesson_engaged', '{"resource_id":"l1","mode":"open"}', '10 days');
CREATE TEMP TABLE u7 AS SELECT pg_temp.report(1, 'usage') AS r;

SELECT is((SELECT (r->>'active_people')::int FROM u7), 7, 'Seven active people are reported');
SELECT is((SELECT pg_temp.parts(r->'destinations') FROM u7),
  '{"learn":7,"library":6,"progress":0}'::jsonb,
  'Each destination counts people, and nobody on Progress is a real zero');
SELECT is((SELECT (r->'destinations'->'parts'->1->>'count')::int FROM u7), 12,
  'and how often it was opened');
SELECT is((SELECT r->'searches'->'total' FROM u7),
  '{"status":"measured","people":7,"count":12}'::jsonb, 'All searches are counted');
SELECT is((SELECT r->'searches'->'parts' FROM u7), 'null'::jsonb,
  'One result band has two people, so no band is shown: the rest would give it away');
SELECT is((SELECT r->'no_result_share' FROM u7), 'null'::jsonb,
  'No share without every band');
SELECT is((SELECT r->'official_links' FROM u7),
  '{"total":{"status":"withheld"},"parts":null}'::jsonb,
  'Links opened by three people are withheld, total included');
SELECT is((SELECT r->'lessons_opened' FROM u7),
  '{"status":"measured","people":5,"count":5}'::jsonb, 'Events before the window are left out');
SELECT is((pg_temp.report(1, 'usage', 30)->'lessons_opened'->>'count')::int, 12,
  'and counted in a longer window');
SELECT is((SELECT r->'gap_lessons_opened' FROM u7),
  '{"status":"measured","people":0,"count":0}'::jsonb, 'A thing nobody did is zero, not unknown');
SELECT is(pg_temp.report(1, 'overview')->'external_clicks', 'null'::jsonb,
  'The overview withholds the same three people''s links');
SELECT is((pg_temp.report(1, 'overview')->>'event_count')::int, 39,
  'and still counts every event in the window');

-- Enough people for a share -----------------------------------------------
SELECT pg_temp.opt_in(18, 40);
SELECT pg_temp.events(17, 31, 'resource_search_submitted', '{"source_type":"library_goal","result_band":"many"}');
CREATE TEMP TABLE u20 AS SELECT pg_temp.report(1, 'usage') AS r;
SELECT is((SELECT pg_temp.parts(r->'searches') FROM u20), '{"none":5,"few":5,"many":16}'::jsonb,
  'Every band now rests on five people or more, so all are shown');
SELECT is((SELECT (r->>'no_result_share')::numeric FROM u20), 0.185::numeric,
  'Searches that found nothing, of all searches (5 of 27)');
DELETE FROM analytics.product_events
 WHERE event_name = 'resource_search_submitted' AND user_id >= pg_temp.person(29);
SELECT is(pg_temp.report(1, 'usage')->'no_result_share', 'null'::jsonb,
  'Under twenty searchers: counts, but no share');

-- Learning -------------------------------------------------------------------
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public) VALUES
  ('a1080000-0000-4000-8000-0000000000a1', 'certification', 'ANA-108 public goal', 'ana-108-public', 'published', true),
  ('a1080000-0000-4000-8000-0000000000a2', 'certification', 'ANA-108 private goal', 'ana-108-private', 'draft', false),
  ('a1080000-0000-4000-8000-0000000000a3', 'certification', 'ANA-108 empty goal', 'ana-108-empty', 'published', true);
CREATE TEMP TABLE c0 AS SELECT analytics.content_coverage() AS c;
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
  ('a1080000-0000-4000-8000-0000000000b1', 'a1080000-0000-4000-8000-0000000000a1', 'v1', 'published'),
  ('a1080000-0000-4000-8000-0000000000b2', 'a1080000-0000-4000-8000-0000000000a2', 'v1', 'published'),
  ('a1080000-0000-4000-8000-0000000000b3', 'a1080000-0000-4000-8000-0000000000a3', 'v1', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type) VALUES
  ('a1080000-0000-4000-8000-0000000000c1', 'a1080000-0000-4000-8000-0000000000b1', 'Taught', '1', 'objective'),
  ('a1080000-0000-4000-8000-0000000000c2', 'a1080000-0000-4000-8000-0000000000b1', 'Not taught', '2', 'objective'),
  ('a1080000-0000-4000-8000-0000000000c3', 'a1080000-0000-4000-8000-0000000000b2', 'Hidden', '1', 'objective');
INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  ('a1080000-0000-4000-8000-0000000000d1', 'ANA-108 lesson', pg_temp.person(1), 'public');
INSERT INTO public.curriculum_node_lessons (curriculum_node_id, lesson_id) VALUES
  ('a1080000-0000-4000-8000-0000000000c1', 'a1080000-0000-4000-8000-0000000000d1'),
  ('a1080000-0000-4000-8000-0000000000c3', 'a1080000-0000-4000-8000-0000000000d1');
INSERT INTO private.target_version_freshness (target_version_id, volatility_class, review_by)
VALUES ('a1080000-0000-4000-8000-0000000000b1', 'V2', current_date - 3);

INSERT INTO public.learning_contexts (user_id, label, root_type, root_id, created_at)
SELECT pg_temp.person(n), 'Goal', CASE WHEN n <= 15 THEN 'lesson' ELSE 'course' END,
       'ana108-' || n, now() - interval '1 hour'
  FROM generate_series(11, 20) AS n
UNION ALL SELECT pg_temp.person(3), 'Not opted in', 'lesson', 'ana108-3', now() - interval '1 hour'
UNION ALL SELECT pg_temp.person(21), 'Older', 'lesson', 'ana108-21', now() - interval '20 days';
INSERT INTO public.learner_activity_progress
  (user_id, content_kind, content_id, version_key, reporting_date_utc, completed, active_seconds)
SELECT pg_temp.person(n), 'bundled_asset_lesson', 'ana108_lesson', 'unversioned',
       (now() AT TIME ZONE 'UTC')::date - d, n <= 15, 90
  FROM generate_series(11, 16) AS n, generate_series(0, 1) AS d
UNION ALL
SELECT pg_temp.person(3), 'bundled_asset_lesson', 'ana108_lesson', 'unversioned',
       (now() AT TIME ZONE 'UTC')::date, true, 9999
UNION ALL
SELECT pg_temp.person(17), 'bundled_asset_lesson', 'ana108_lesson', 'unversioned',
       (now() AT TIME ZONE 'UTC')::date - 7, true, 9999;
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
SELECT ('a1080000-0000-4000-8000-0000000000e' || n)::uuid, 'a1080000-0000-4000-8000-0000000000d1',
       i.interaction_type, 'Synthetic ' || n, i.response_spec, i.scoring_spec, pg_temp.person(1)
  FROM generate_series(1, 2) AS n,
       (SELECT 'single_choice' AS interaction_type,
               '{"options":["A","B"]}'::jsonb AS response_spec,
               '{"correct_index":0}'::jsonb AS scoring_spec) AS i;
INSERT INTO private.item_response_log (item_id, user_id, score, selected, responded_at)
SELECT ('a1080000-0000-4000-8000-0000000000e' || i)::uuid, pg_temp.person(n), 1, '0', now() - interval '2 hours'
  FROM generate_series(1, 2) AS i, (SELECT generate_series(11, 15) UNION ALL SELECT 3) AS x(n);
CREATE TEMP TABLE l AS SELECT pg_temp.report(1, 'learning') AS r;

SELECT is((SELECT (r->>'opted_in_people')::int FROM l), 30, 'Only opted-in people are the group');
SELECT is((SELECT r->'scored_questions' FROM l), '{"status":"measured","people":5,"count":10}'::jsonb,
  'Questions scored by the server');
SELECT is((SELECT r->'timed_exams_finished' FROM l), '{"status":"measured","people":0,"count":0}'::jsonb,
  'No timed exam finished is zero');
SELECT is((SELECT r->'lessons_marked_complete' FROM l), '{"status":"measured","people":5,"count":5}'::jsonb,
  'A lesson a person marked on two days counts once, and others outside the group or window do not');
SELECT is((SELECT r->'study_minutes' FROM l), '{"status":"measured","people":6,"count":18}'::jsonb,
  'Study time of opted-in people inside the window');
SELECT is((SELECT r->'goals_created'->'total' FROM l), '{"status":"measured","people":10,"count":10}'::jsonb,
  'Goals created inside the window by opted-in people');
SELECT is((SELECT pg_temp.parts(r->'goals_created')->'lesson' FROM l), '5'::jsonb,
  'split by type');
INSERT INTO public.learning_contexts (user_id, label, root_type, root_id)
SELECT pg_temp.person(n), 'Goal', 'concept', 'ana108-c' || n FROM generate_series(11, 12) AS n;
SELECT is(pg_temp.report(1, 'learning')->'goals_created',
  '{"total":{"status":"measured","people":10,"count":12},"parts":null}'::jsonb,
  'Two people chose a type: the total stays, no type is shown');
SELECT ok((SELECT NOT r::text ~ 'a1080000|example\.invalid|ana108_lesson|Synthetic' FROM l)
    AND NOT pg_temp.report(1, 'usage')::text ~ 'a1080000|example\.invalid|x:1|l1'
    AND NOT pg_temp.report(1, 'operations')::text ~ 'a1080000|example\.invalid',
  'No report names a person, a lesson, a link or a question');

-- Content --------------------------------------------------------------------
CREATE FUNCTION pg_temp.grew(k text) RETURNS integer LANGUAGE sql AS $$
  SELECT (l.r->'content'->>k)::int - (c0.c->>k)::int FROM l, c0 $$;
SELECT is(ARRAY[pg_temp.grew('goals'), pg_temp.grew('goals_with_curriculum')], ARRAY[2, 1],
  'A private goal is not counted, and a goal with no objectives has no curriculum');
SELECT is(ARRAY[pg_temp.grew('objectives'), pg_temp.grew('objectives_with_lesson'),
                pg_temp.grew('objectives_with_checks')], ARRAY[2, 1, 0],
  'Objectives, those with a lesson, and those with enough independent checks');
SELECT is(ARRAY[pg_temp.grew('lessons'), pg_temp.grew('lessons_with_source')], ARRAY[1, 0],
  'A lesson without a recorded source is seen');
SELECT is(pg_temp.grew('goals_review_overdue'), 1, 'A review date in the past is overdue');
SELECT set_config('request.jwt.claim.sub', pg_temp.person(1)::text, true);
SELECT is(
  (SELECT jsonb_build_object('objectives', count(*),
     'with_lesson', count(*) FILTER (WHERE (o->>'lessons')::int > 0),
     'with_checks', count(*) FILTER (WHERE (o->>'held_out_items')::int >= 6))
     FROM (SELECT DISTINCT t.slug FROM public.learning_targets t
             JOIN public.target_versions v ON v.target_id = t.id AND v.status = 'published'
            WHERE t.is_public AND t.status = 'published') AS s,
          jsonb_array_elements(public.get_coverage_matrix(s.slug)->'objectives') AS o),
  (SELECT jsonb_build_object('objectives', c->'objectives', 'with_lesson', c->'objectives_with_lesson',
     'with_checks', c->'objectives_with_checks') FROM (SELECT analytics.content_coverage() AS c) x),
  'The totals agree with the coverage matrix, goal by goal');

-- Independent checks: six for one objective, five for the other.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public) VALUES
  ('a1080000-0000-4000-8000-0000000000a4', 'certification', 'ANA-108 checked goal', 'ana-108-checked', 'published', true);
INSERT INTO public.target_versions (id, target_id, version_code, status) VALUES
  ('a1080000-0000-4000-8000-0000000000b4', 'a1080000-0000-4000-8000-0000000000a4', 'v1', 'draft');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type) VALUES
  ('a1080000-0000-4000-8000-0000000000c4', 'a1080000-0000-4000-8000-0000000000b4', 'Six checks', '1', 'objective'),
  ('a1080000-0000-4000-8000-0000000000c5', 'a1080000-0000-4000-8000-0000000000b4', 'Five checks', '2', 'objective');
INSERT INTO public.knowledge_concepts (id, slug, name) VALUES
  ('a1080000-0000-4000-8000-0000000000f4', 'ana108-six', 'Six'),
  ('a1080000-0000-4000-8000-0000000000f5', 'ana108-five', 'Five');
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
  ('a1080000-0000-4000-8000-0000000000c4', 'a1080000-0000-4000-8000-0000000000f4'),
  ('a1080000-0000-4000-8000-0000000000c5', 'a1080000-0000-4000-8000-0000000000f5');
SELECT ok(public.ingest_held_out_items('a1080000-0000-4000-8000-0000000000b4', (
  SELECT jsonb_agg(jsonb_build_object(
    'key', 'ana108-' || g, 'interaction_type', 'numeric_entry',
    'prompt', 'Evaluate 9 + ' || g || ' (ana108)',
    'scoring_spec', jsonb_build_object('correct_value', 9 + g, 'tolerance', 0),
    'explanation', 'Add.',
    'concept_slugs', jsonb_build_array(CASE WHEN g <= 6 THEN 'ana108-six' ELSE 'ana108-five' END),
    'review', jsonb_build_object(
      'author_ref', 'ai-drafted-by-claude', 'ai_drafted', true,
      'reviewer_kind', 'ai', 'reviewer_model', 'fictional-model',
      'reviewer_ref', 'ai-review:independent-model', 'reviewer_qualification', 'AI review checklist v1',
      'reviewed_on', '2026-11-25', 'review_status', 'approved', 'rights_review_status', 'approved')))
  FROM generate_series(1, 11) g)) IS NOT NULL, 'Fixture: eleven independent checks');
UPDATE public.target_versions SET status = 'review_ready' WHERE id = 'a1080000-0000-4000-8000-0000000000b4';
UPDATE public.target_versions SET status = 'published' WHERE id = 'a1080000-0000-4000-8000-0000000000b4';
CREATE FUNCTION pg_temp.with_checks() RETURNS integer LANGUAGE sql AS $$
  SELECT (analytics.content_coverage()->>'objectives_with_checks')::int
       - (c->>'objectives_with_checks')::int FROM c0 $$;
SELECT is(pg_temp.with_checks(), 1, 'Six independent checks are enough; five are not');
INSERT INTO public.moderation_reports (id, reporter_id, target_type, target_id, reason, description, status)
SELECT 'a1080000-0000-4000-8000-000000000071', NULL, 'question', r.assessment_item_id, 'other',
       '[Item Analytics Auto-Flag] low_discrimination', 'pending'
  FROM private.held_out_item_reviews r
 WHERE r.target_version_id = 'a1080000-0000-4000-8000-0000000000b4' AND r.item_key = 'ana108-1';
INSERT INTO public.item_analytics (item_id, response_count, flagged_reasons, auto_flagged, moderation_report_id)
SELECT target_id, 30, ARRAY['low_discrimination'], true, id
  FROM public.moderation_reports WHERE id = 'a1080000-0000-4000-8000-000000000071';
SELECT is(pg_temp.with_checks(), 0, 'A check reported as unreliable stops counting');

-- Operations -----------------------------------------------------------------
SELECT pg_temp.events(11, 15, 'feature_error_observed', '{"feature":"library_search","error_category":"server"}',
  '1 hour', '3 hours');
SELECT pg_temp.events(11, 16, 'feature_error_observed', '{"feature":"lesson","error_category":"offline"}',
  '1 hour', '-30 seconds');
CREATE TEMP TABLE o AS SELECT pg_temp.report(1, 'operations') AS r;
SELECT is((SELECT jsonb_build_array(r->'pipeline'->'late_events', r->'pipeline'->'clock_ahead_events') FROM o),
  '[5, 6]'::jsonb, 'Late events and fast clocks are counted');
SELECT is((SELECT pg_temp.parts(r->'pipeline'->'failures_by_feature') FROM o),
  '{"library_search":5,"library_catalog":0,"goal":0,"lesson":6,"progress":0}'::jsonb,
  'Failures by feature');
SELECT is((SELECT pg_temp.parts(r->'pipeline'->'failures_by_cause')->'server' FROM o), '5'::jsonb,
  'and by cause');
SELECT is((SELECT r->'retention'->'overdue' FROM o), 'false'::jsonb, 'Nothing is past 90 days');
SELECT pg_temp.events(11, 11, 'surface_viewed', '{"surface":"learn"}', '91 days');
SELECT is(pg_temp.report(1, 'operations')->'retention'->'overdue', 'true'::jsonb,
  'An event past 90 days shows the clean-up has not run');
SELECT is((SELECT jsonb_build_array(
    (r->'accounts'->>'registered')::int >= 32, (r->'accounts'->>'guests')::int >= 1,
    (r->'accounts'->>'eligible')::int >= 30, (r->'accounts'->'opted_in'->>'people')::int) FROM o),
  '[true, true, true, 30]'::jsonb, 'Guests, registered, eligible and opted-in are separate counts');
SELECT is((SELECT r->'collection'->>'notice_version' FROM o), 'pgtap-ana108-v1',
  'The approved notice is named');

SELECT * FROM finish();
ROLLBACK;
