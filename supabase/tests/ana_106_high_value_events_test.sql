-- ANA-106: product events take fixed values only, official links must be in
-- the catalog, and opting in names the notice that was shown.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(46);

SELECT is((SELECT approved_policy_version FROM analytics.product_release_gate WHERE id = 1),
  'kinds-2026-12-05', 'The approved notice is the one the app shows');

INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data) VALUES
  ('a1060000-0000-4000-8000-000000000001', 'ana106@example.invalid', false,
   '{"product_analytics_eligible":true}');

INSERT INTO public.catalog_intake_candidates
  (source_namespace, source_key, destination_type, title, issuer_name, issuer_url,
   source_url, jurisdiction, review_status, publication_status, source_rights, verified_at)
VALUES ('ana106_fixture', 'license-1', 'professional_license', 'Example License',
  'Example Board', 'https://example.org/board', 'https://example.org/board', 'US-FL',
  'approved', 'published', 'approved_for_display', now());
INSERT INTO public.catalog_verified_destinations
  (source_namespace, source_key, destination_type, title, issuer_name, jurisdiction,
   official_url, verification_note, verified_at)
VALUES ('ana106_fixture', 'license-1', 'professional_license', 'Example License',
  'Example Board', 'US-FL', 'https://example.org/board',
  'The board name and official link were verified for this disposable fixture only.', now());

INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public) VALUES
  ('a1060000-0000-4000-8000-0000000000a1', 'licensure_exam', 'ANA-106 fixture exam',
   'ana-106-fixture-exam', 'published', true);
INSERT INTO public.target_versions (id, target_id, version_code, status, metadata) VALUES
  ('a1060000-0000-4000-8000-0000000000a2', 'a1060000-0000-4000-8000-0000000000a1',
   'ana106', 'published',
   '{"exam_preparation":{"schema_version":1,"exam_parts":[
     {"key":"part_one","display_name":"Part one","curriculum_root_node_id":"a1060000-0000-4000-8000-0000000000b1"},
     {"key":"part_two","display_name":"Part two","curriculum_root_node_id":"a1060000-0000-4000-8000-0000000000b2"}]}}');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title, sort_order) VALUES
  ('a1060000-0000-4000-8000-0000000000b1', 'a1060000-0000-4000-8000-0000000000a2', 'domain', 'Part one', 1),
  ('a1060000-0000-4000-8000-0000000000b2', 'a1060000-0000-4000-8000-0000000000a2', 'domain', 'Part two', 2);
INSERT INTO public.content_source_releases (id, publisher, title, version, source_url) VALUES
  ('a1060000-0000-4000-8000-0000000000a3', 'Fixture Authority', 'Synthetic release', 'ana106',
   'https://example.org/references.pdf');
INSERT INTO public.exam_reference_manifest_revisions
  (id, target_version_id, exam_part_key, revision, effective_from, source_release_id,
   official_source_url, source_checked_at, author_ref, reviewer_ref, reviewed_at,
   review_status, publication_status, reference_entries)
VALUES
  ('a1060000-0000-4000-8000-0000000000a4', 'a1060000-0000-4000-8000-0000000000a2',
   'part_one', 1, '2027-01-01', 'a1060000-0000-4000-8000-0000000000a3',
   'https://example.org/references.pdf', now() - interval '1 day', 'fixture-author',
   'independent-reviewer', now(), 'approved', 'published',
   '[{"key":"book_one","edition":"synthetic","source_page":"1"}]'::jsonb),
  ('a1060000-0000-4000-8000-0000000000a5', 'a1060000-0000-4000-8000-0000000000a2',
   'part_two', 1, '2027-01-01', 'a1060000-0000-4000-8000-0000000000a3',
   'https://example.org/references.pdf', now() - interval '1 day', 'fixture-author',
   NULL, NULL, 'pending', 'draft',
   '[{"key":"book_one","edition":"synthetic","source_page":"1"}]'::jsonb);

-- Sends one event as the fixture learner and returns its status.
CREATE FUNCTION pg_temp.send(p_name text, p_props jsonb) RETURNS text
LANGUAGE sql AS $$
  SELECT public.record_product_events(ARRAY[jsonb_build_object(
    'event_id', gen_random_uuid(), 'session_id', gen_random_uuid(),
    'event_name', p_name, 'schema_version', 1,
    'occurred_at_client', now()::text, 'properties', p_props)])
    -> 'results' -> 0 ->> 'status';
$$;

SELECT set_config('request.jwt.claim.sub', 'a1060000-0000-4000-8000-000000000001', true);

-- The notice shown must be the approved one ----------------------------------
SELECT hasnt_function('public', 'set_product_analytics_consent', ARRAY['boolean'],
  'The consent call that named no notice is gone');
SELECT ok(has_function_privilege('authenticated',
  'public.set_product_analytics_consent(boolean, text)', 'EXECUTE'),
  'Signed-in people can make the choice');
SELECT ok(NOT has_function_privilege('anon',
  'public.set_product_analytics_consent(boolean, text)', 'EXECUTE'),
  'Signed-out callers cannot');
SELECT ok(NOT has_function_privilege('authenticated',
  'analytics.product_event_value_allowed(text, text, text)', 'EXECUTE'),
  'The value list is internal');
SELECT throws_ok($$ SELECT public.set_product_analytics_consent(true) $$, '42501', NULL,
  'An app that names no notice cannot opt anyone in');
SELECT throws_ok($$ SELECT public.set_product_analytics_consent(true, 'basic-2026-12-03') $$,
  '42501', NULL, 'An app that shows the earlier notice cannot opt anyone in');
SELECT is((SELECT count(*)::integer FROM analytics.product_consents
            WHERE user_id = 'a1060000-0000-4000-8000-000000000001'), 0,
  'A refused opt-in stores nothing');
SELECT is(public.set_product_analytics_consent(true, 'kinds-2026-12-05') ->> 'consented', 'true',
  'The approved notice can be agreed to');
SELECT is((SELECT policy_version FROM analytics.product_consents
            WHERE user_id = 'a1060000-0000-4000-8000-000000000001'), 'kinds-2026-12-05',
  'The consent records which notice was agreed to');

-- What the app sends is accepted ---------------------------------------------
SELECT is(pg_temp.send(e.name, e.props), 'accepted', 'Accepted: ' || e.name || ' ' || e.props::text)
FROM (VALUES
  ('app_session_started', '{"surface":"learn"}'::jsonb),
  ('surface_viewed', '{"surface":"progress"}'),
  ('lesson_engaged', '{"resource_id":"lesson_1","mode":"open"}'),
  ('resource_opened',
   '{"resource_id":"a1060000-0000-4000-8000-0000000000a1","resource_type":"objective","source_tier":"companion_gap"}'),
  ('resource_search_submitted', '{"source_type":"library","result_band":"none"}'),
  ('resource_search_submitted', '{"source_type":"library_goal","result_band":"many"}'),
  ('external_resource_shown',
   '{"resource_id":"ana106_fixture:license-1","provider_category":"issuer"}'),
  ('external_resource_shown',
   '{"resource_id":"a1060000-0000-4000-8000-0000000000a4","provider_category":"exam_reference"}'),
  ('external_resource_clicked',
   '{"resource_id":"ana106_fixture:license-1","provider_category":"issuer"}'),
  ('external_resource_clicked',
   '{"resource_id":"a1060000-0000-4000-8000-0000000000a4","provider_category":"exam_reference"}'),
  ('feature_error_observed', '{"error_category":"offline","feature":"library_search"}')
) AS e(name, props);

-- Anything else is refused ---------------------------------------------------
SELECT throws_ok(format('SELECT pg_temp.send(%L, %L)', e.name, e.props), '22023', NULL,
  'Refused: ' || e.why)
FROM (VALUES
  ('resource_search_submitted', '{"source_type":"library","result_band":"pregnancy"}',
   'a typed word as a search result band'),
  ('resource_search_submitted', '{"source_type":"pregnancy","result_band":"none"}',
   'a typed word as a search source'),
  ('resource_search_submitted', '{"source_type":"library","query_category":"exam"}',
   'the old search category'),
  ('resource_search_submitted', '{"source_type":"library"}', 'a search without a result'),
  ('resource_search_submitted', '{}', 'an empty search'),
  ('external_resource_shown',
   '{"resource_id":"my-own-link","provider_category":"issuer"}', 'showing a link that is not in the catalog'),
  ('external_resource_shown',
   '{"resource_id":"ana106_fixture:license-1"}', 'showing a link without its kind'),
  ('external_resource_shown',
   '{"resource_id":"ana106_fixture:license-1","provider_category":"video"}',
   'showing a kind of link that is not listed'),
  ('external_resource_clicked',
   '{"resource_id":"my-own-link","provider_category":"issuer"}', 'a link that is not in the catalog'),
  ('external_resource_clicked',
   '{"resource_id":"ana106_fixture:license-1","provider_category":"exam_reference"}',
   'a catalog entry of the wrong kind'),
  ('external_resource_clicked',
   '{"resource_id":"a1060000-0000-4000-8000-0000000000a5","provider_category":"exam_reference"}',
   'an unpublished reference list'),
  ('external_resource_clicked', '{"provider_category":"issuer"}', 'a link without an id'),
  ('external_resource_clicked',
   '{"resource_id":"ana106_fixture:license-1","provider_category":"issuer","referral_id":"x"}',
   'a referral id'),
  ('feature_error_observed', '{"error_category":"PostgrestException","feature":"lesson"}',
   'an error name that is not a category'),
  ('feature_error_observed', '{"error_category":"offline","feature":"my_diary"}',
   'a feature that is not listed'),
  ('feature_error_observed', '{"error_category":"offline"}', 'a failure without a feature'),
  ('goal_selected', '{"goal_type":"exam"}', 'a goal event, which the server already knows'),
  ('goal_selected', '{}', 'an empty goal event'),
  ('surface_viewed', '{"surface":"my_secret_page"}', 'a screen that is not listed'),
  ('lesson_engaged', '{"resource_id":"lesson_1","mode":"my_notes"}', 'a lesson mode that is not listed'),
  ('lesson_engaged', '{"resource_id":"https://example.org/a b","mode":"open"}', 'a URL as a lesson id'),
  ('resource_opened', '{"resource_id":"x","resource_type":"diary","source_tier":"companion_gap"}',
   'a resource type that is not listed'),
  ('unknown_event', '{}', 'an event that is not listed')
) AS e(name, props, why);

SELECT is((SELECT count(*)::integer FROM analytics.product_events
            WHERE user_id = 'a1060000-0000-4000-8000-000000000001'), 11,
  'Only the accepted events were stored');
SELECT is(public.set_product_analytics_consent(false) ->> 'consented', 'false',
  'Opting out names no notice and works');

SELECT * FROM finish();
ROLLBACK;
