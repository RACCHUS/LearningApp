-- ANA-201: official links shown, opened, and what people did here afterwards.
-- Each stage has its own denominator, small groups are withheld, and only what
-- happened in LearningApp within seven days counts as coming back.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(31);

DELETE FROM analytics.product_events;
DELETE FROM analytics.product_consents;
UPDATE analytics.product_release_gate
   SET approved_policy_version = 'pgtap-ana201-v1', policy_approved_at = now(),
       reviewed_by = 'synthetic-test-owner', collection_enabled = true
 WHERE id = 1;

CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2010000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
-- Person n's app run r.
CREATE FUNCTION pg_temp.run(n integer, r integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a2010000-0000-4000-8' || lpad(r::text, 3, '0') || '-0000000000' || lpad(n::text, 2, '0'))::uuid $$;

-- 1 admin; 11-40 learners who opted in.
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), 'ana201-' || n || '@example.invalid', false,
       CASE WHEN n >= 11 THEN '{"product_analytics_eligible":true}'::jsonb ELSE '{}'::jsonb END
  FROM (SELECT 1 UNION ALL SELECT generate_series(11, 40)) AS x(n);
INSERT INTO public.users (id, email)
SELECT pg_temp.person(n), 'ana201-' || n || '@example.invalid'
  FROM (SELECT 1 UNION ALL SELECT generate_series(11, 40)) AS x(n)
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(1), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT pg_temp.person(n), true, now(), 'pgtap-ana201-v1' FROM generate_series(11, 40) AS n;

-- One event each for people a..b, p_ago ago, in their app run p_run.
CREATE FUNCTION pg_temp.ev(a integer, b integer, p_name text, p_props jsonb,
  p_ago interval, p_run integer DEFAULT 1)
RETURNS void LANGUAGE sql AS $$
  INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
    occurred_at_client, received_at, properties, payload_sha256)
  SELECT pg_temp.person(n), gen_random_uuid(), pg_temp.run(n, p_run), p_name,
         now() - p_ago, now() - p_ago, p_props, 'synthetic'
    FROM generate_series(a, b) AS n
$$;
CREATE FUNCTION pg_temp.link(p_id text, p_kind text) RETURNS jsonb LANGUAGE sql AS
$$ SELECT jsonb_build_object('resource_id', p_id, 'provider_category', p_kind) $$;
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

SELECT is((SELECT count(*) FROM pg_proc p, unnest(ARRAY['anon', 'authenticated']) AS r
            WHERE p.pronamespace = 'analytics'::regnamespace
              AND p.proname IN ('official_link_sources', 'official_link_journey')
              AND has_function_privilege(r, p.oid, 'EXECUTE')), 0::bigint,
  'Browsers cannot call the helpers behind the report');
SELECT ok(NOT has_function_privilege('anon', 'public.get_product_analytics_usage(integer)', 'EXECUTE'),
  'Signed-out visitors still cannot call the report');

-- Where the links come from ---------------------------------------------------
SELECT is((SELECT array_agg(x->>'key' ORDER BY o)
             FROM jsonb_array_elements(pg_temp.report()->'link_sources') WITH ORDINALITY AS s(x, o)),
  ARRAY['issuer', 'regulator', 'preparation', 'exam_reference'],
  'Every kind of link is listed, even before anyone is measured');
SELECT ok(NOT pg_temp.report() ? 'link_journey', 'No events: the report carries no journey');

CREATE TEMP TABLE before AS SELECT analytics.official_link_sources() AS s;
INSERT INTO public.catalog_intake_candidates
  (source_namespace, source_key, destination_type, title, issuer_name, issuer_url,
   source_url, jurisdiction, review_status, publication_status, source_rights, verified_at)
VALUES ('ana201_fixture', 'license-1', 'professional_license', 'Example License',
  'Example Board', 'https://example.org/board', 'https://example.org/board', 'US-FL',
  'approved', 'published', 'approved_for_display', '2001-02-03Z');
INSERT INTO public.catalog_verified_destinations
  (source_namespace, source_key, destination_type, title, issuer_name, jurisdiction,
   official_url, verification_note, verified_at)
VALUES ('ana201_fixture', 'license-1', 'professional_license', 'Example License',
  'Example Board', 'US-FL', 'https://example.org/board',
  'The board name and official link were verified for this disposable fixture only.', '2001-02-03Z');
INSERT INTO public.catalog_destination_resources
  (source_namespace, source_key, resource_key, title, resource_kind, resource_url,
   source_publisher, review_note, verified_at)
SELECT 'ana201_fixture', 'license-1', 'guide-' || n, 'Example guide ' || n, 'official_study_guide',
       'https://example.org/guide/' || n, 'Example Board',
       'This disposable fixture link was checked for the test only.', '2001-02-03Z'::timestamptz + n * interval '1 day'
  FROM generate_series(1, 2) AS n;
SELECT is((SELECT (analytics.official_link_sources()->0->>'listings')::int - (s->0->>'listings')::int FROM before),
  1, 'A published listing is counted');
SELECT is((analytics.official_link_sources()->0->>'oldest_check')::timestamptz, '2001-02-03Z'::timestamptz,
  'with the date of the oldest check');
SELECT is((SELECT (analytics.official_link_sources()->2->>'listings')::int - (s->2->>'listings')::int FROM before),
  1, 'Two study links of one listing are one listing, as in the events');
UPDATE public.catalog_verified_destinations SET publication_status = 'retired'
 WHERE source_namespace = 'ana201_fixture';
SELECT is(analytics.official_link_sources(), (SELECT s FROM before),
  'A retired listing is not counted, nor are its study links');

-- Shown and opened --------------------------------------------------------------
SELECT pg_temp.ev(11, 17, 'external_resource_shown', pg_temp.link('c:a', 'issuer'), '3 hours');
SELECT pg_temp.ev(11, 17, 'external_resource_shown', pg_temp.link('c:a', 'issuer'), '2 hours', 2);
SELECT pg_temp.ev(11, 15, 'external_resource_shown', pg_temp.link('c:b', 'issuer'), '3 hours');
SELECT pg_temp.ev(11, 15, 'external_resource_clicked', pg_temp.link('c:a', 'issuer'), '1 hour', 2);
SELECT pg_temp.ev(11, 15, 'external_resource_clicked', pg_temp.link('c:a', 'issuer'), '30 minutes', 2);
-- Opened before it was shown, another kind, and a link never shown.
SELECT pg_temp.ev(16, 16, 'external_resource_clicked', pg_temp.link('c:a', 'issuer'), '4 hours');
SELECT pg_temp.ev(17, 17, 'external_resource_clicked', pg_temp.link('c:a', 'preparation'), '1 hour');
SELECT pg_temp.ev(17, 17, 'external_resource_clicked', pg_temp.link('c:z', 'issuer'), '1 hour');
CREATE TEMP TABLE j AS SELECT pg_temp.report()->'link_journey' AS r;
SELECT is((SELECT r->'shown'->'total' FROM j), pg_temp.counted(7, 12),
  'A link shown twice to one person counts once');
SELECT is((SELECT r->'shown'->'parts'->0 FROM j), pg_temp.counted(7, 12) || '{"key":"issuer"}',
  'by kind');
SELECT is((SELECT r->'shown'->'parts'->1 FROM j), pg_temp.counted(0, 0) || '{"key":"regulator"}',
  'and a kind shown to nobody is zero');
SELECT is((SELECT r->'opened'->'total' FROM j), pg_temp.counted(5, 5),
  'Only a link opened after it was shown counts, and only once');
SELECT is((SELECT r->'opened_share' FROM j), 'null'::jsonb, 'No share under twenty people');
SELECT is((SELECT r->'later' FROM j), 'null'::jsonb,
  'Nothing is older than seven days: what happened later is not measured, not zero');

SELECT pg_temp.ev(18, 20, 'external_resource_shown', pg_temp.link('c:r', 'regulator'), '1 hour');
SELECT is(pg_temp.report()->'link_journey'->'shown'->'parts', 'null'::jsonb,
  'One kind rests on three people, so no kind is shown');
SELECT is(pg_temp.report()->'link_journey'->'shown'->'total', pg_temp.counted(10, 15),
  'and the total still is');
SELECT pg_temp.ev(21, 30, 'external_resource_shown', pg_temp.link('c:a', 'issuer'), '1 hour');
SELECT is((pg_temp.report()->'link_journey'->>'opened_share')::numeric, 0.200::numeric,
  'Twenty people: 5 of 25 shown links were opened');
DELETE FROM analytics.product_events
 WHERE event_name = 'external_resource_clicked' AND user_id <> pg_temp.person(11);
SELECT is(pg_temp.report()->'link_journey'->'opened', '{"total":{"status":"withheld"},"parts":null}'::jsonb,
  'Links opened by one person are withheld');
SELECT is(pg_temp.report()->'link_journey'->'opened_share', 'null'::jsonb,
  'and so is the share that would give it away');

-- What people did here afterwards -----------------------------------------------
-- Thirty people opened one link ten days ago, some of them twice in that run.
SELECT pg_temp.ev(11, 40, 'external_resource_clicked', pg_temp.link('c:a', 'issuer'), '10 days');
SELECT pg_temp.ev(11, 20, 'external_resource_clicked', pg_temp.link('c:a', 'issuer'), '9 days 23 hours');
-- 11-16 started the app again in time. 17-22 were still in the same run; 23-28
-- came back after eight days; 29-34 had started the app before.
SELECT pg_temp.ev(11, 16, 'app_session_started', '{"surface":"learn"}', '5 days', 2);
SELECT pg_temp.ev(17, 22, 'app_session_started', '{"surface":"learn"}', '9 days');
SELECT pg_temp.ev(23, 28, 'app_session_started', '{"surface":"learn"}', '2 days', 2);
SELECT pg_temp.ev(29, 34, 'app_session_started', '{"surface":"learn"}', '11 days', 2);
-- A lesson counts in the same run too, but not before the link.
SELECT pg_temp.ev(17, 21, 'lesson_engaged', '{"resource_id":"l","mode":"open"}', '9 days');
SELECT pg_temp.ev(22, 22, 'resource_opened',
  '{"resource_id":"o","resource_type":"objective","source_tier":"companion_gap"}', '9 days');
SELECT pg_temp.ev(30, 36, 'lesson_engaged', '{"resource_id":"l","mode":"open"}', '10 days 1 hour');
INSERT INTO public.lessons (id, title, user_id, visibility) VALUES
  ('a2010000-0000-4000-8000-0000000000d1', 'ANA-201 lesson', pg_temp.person(1), 'public');
INSERT INTO public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, user_id)
VALUES ('a2010000-0000-4000-8000-0000000000e1', 'a2010000-0000-4000-8000-0000000000d1',
  'single_choice', 'Synthetic', '{"options":["A","B"]}', '{"correct_index":0}', pg_temp.person(1));
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
SELECT 'a2010000-0000-4000-8000-0000000000e1', pg_temp.person(n), 1,
       now() - CASE WHEN n <= 17 THEN interval '4 days' ELSE interval '1 day' END
  FROM generate_series(11, 25) AS n;
TRUNCATE j;
INSERT INTO j SELECT pg_temp.report()->'link_journey'->'later';
SELECT is((SELECT r->'opened' FROM j), pg_temp.counted(30, 30),
  'Opening one link twice in one app run is one opening');
SELECT is((SELECT r->'returned' FROM j), pg_temp.counted(12, 12),
  'Coming back is a new app start, a lesson or an answer, after the link, within seven days');
SELECT is((SELECT (r->>'returned_share')::numeric FROM j), 0.400::numeric, 'as a share of openings');
SELECT is((SELECT r->'lesson' FROM j), pg_temp.counted(6, 6),
  'A lesson opened after the link counts, from a gap too; one opened before does not');
SELECT is((SELECT r->'answered' FROM j), pg_temp.counted(7, 7),
  'A scored question counts within seven days only');
SELECT is((SELECT (r->>'to')::timestamptz FROM j), now() - interval '7 days',
  'Only links opened at least seven days ago are followed');
SELECT is((SELECT (r->>'from')::timestamptz FROM j), now() - interval '14 days',
  'over a period as long as the one chosen');
SELECT is(pg_temp.report(1)->'link_journey'->'later'->'opened', pg_temp.counted(0, 0),
  'Ten days ago is outside the one-day report');
DELETE FROM private.item_response_log WHERE user_id > pg_temp.person(12);
DELETE FROM analytics.product_events WHERE event_name IN ('lesson_engaged', 'resource_opened');
SELECT is(pg_temp.report()->'link_journey'->'later'->'returned', pg_temp.counted(6, 6),
  'A new app start alone is enough');
DELETE FROM analytics.product_events
 WHERE event_name = 'app_session_started' AND user_id BETWEEN pg_temp.person(13) AND pg_temp.person(16);
SELECT is(pg_temp.report()->'link_journey'->'later'->'returned', '{"status":"withheld"}'::jsonb,
  'Two people coming back are withheld');
SELECT is(pg_temp.report()->'link_journey'->'later'->'returned_share', 'null'::jsonb,
  'and so is the share');
SELECT ok(pg_temp.report()::text !~ 'c:a|a2010000', 'The report names no link and no person');

SELECT * FROM finish();
ROLLBACK;
