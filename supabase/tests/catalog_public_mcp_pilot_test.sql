-- MKT-105 public read-only MCP pilot (20261203010000).
-- Proves: every call is refused while mcp.remote is OFF and nothing is
-- written; only published, reviewed, source-backed targets are served; no
-- private, draft or protected field is reachable through any tool; outputs
-- are bounded; per-caller and shared limits hold; only counters are stored.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(61);

-- Fixtures ------------------------------------------------------------------
INSERT INTO auth.users (id, email) VALUES
 ('ac050000-0000-4000-8000-000000000001', 'mcp-owner@example.invalid');
INSERT INTO public.users (id) VALUES ('ac050000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

-- …11 served. …12 private draft whose version is "published". …13 published
-- but has no recorded source. …14 public but still pending review. …15 has
-- only a draft version. …16 has a source that is not a web address.
-- …17 is served through a version-level source.
INSERT INTO public.learning_targets
  (id, slug, title, description, target_type, provider_name, created_by,
   status, is_public, is_official, review_status) VALUES
 ('ac050000-0000-4000-8000-000000000011', 'zqmcp-served', 'Zqmcp Served Target',
  'Public summary', 'certification', 'Zqmcp Issuer', NULL, 'published', true, false, 'approved'),
 ('ac050000-0000-4000-8000-000000000012', 'zqmcp-private-draft', 'Zqmcp ZQSECRET private draft',
  'ZQSECRET', 'certification', NULL, 'ac050000-0000-4000-8000-000000000001',
  'draft', false, false, 'unreviewed'),
 ('ac050000-0000-4000-8000-000000000013', 'zqmcp-unsourced', 'Zqmcp ZQSECRET unsourced',
  'ZQSECRET', 'certification', NULL, NULL, 'published', true, false, 'approved'),
 ('ac050000-0000-4000-8000-000000000014', 'zqmcp-pending', 'Zqmcp ZQSECRET pending review',
  'ZQSECRET', 'certification', NULL, 'ac050000-0000-4000-8000-000000000001',
  'published', true, false, 'pending'),
 ('ac050000-0000-4000-8000-000000000015', 'zqmcp-draft-version', 'Zqmcp ZQSECRET draft version',
  'ZQSECRET', 'certification', NULL, NULL, 'published', true, false, 'approved'),
 ('ac050000-0000-4000-8000-000000000016', 'zqmcp-bad-source', 'Zqmcp ZQSECRET bad source',
  'ZQSECRET', 'certification', NULL, NULL, 'published', true, false, 'approved'),
 ('ac050000-0000-4000-8000-000000000017', 'zqmcp-version-source', 'Zqmcp Version Source Target',
  NULL, 'career', NULL, NULL, 'published', true, true, 'approved');

INSERT INTO public.target_versions
  (id, target_id, version_code, title, status, source_url, source_title,
   source_retrieved_at, metadata, created_at) VALUES
 ('ac050000-0000-4000-8000-000000000021', 'ac050000-0000-4000-8000-000000000011', '2026-R1',
  'Served v1', 'published', NULL, NULL, NULL,
  '{"passing_score":"ZQSECRET-META","bank":"ZQSECRET-BANK"}', now() - interval '2 days'),
 ('ac050000-0000-4000-8000-000000000022', 'ac050000-0000-4000-8000-000000000012', 'v1',
  'Private v1', 'published', 'https://example.invalid/private', NULL, NULL, '{}', now()),
 ('ac050000-0000-4000-8000-000000000023', 'ac050000-0000-4000-8000-000000000013', 'v1',
  'Unsourced v1', 'published', NULL, NULL, NULL, '{}', now()),
 ('ac050000-0000-4000-8000-000000000024', 'ac050000-0000-4000-8000-000000000014', 'v1',
  'Pending v1', 'published', 'https://example.invalid/pending', NULL, NULL, '{}', now()),
 ('ac050000-0000-4000-8000-000000000025', 'ac050000-0000-4000-8000-000000000015', 'v1',
  'Draft v1', 'draft', 'https://example.invalid/draft', NULL, NULL, '{}', now()),
 ('ac050000-0000-4000-8000-000000000026', 'ac050000-0000-4000-8000-000000000016', 'v1',
  'Bad source v1', 'published', 'javascript:alert(1)', NULL, NULL, '{}', now()),
 ('ac050000-0000-4000-8000-000000000027', 'ac050000-0000-4000-8000-000000000017', 'v1',
  'Version source v1', 'published', 'https://example.invalid/blueprint', 'Zqmcp Blueprint',
  '2026-11-30 12:00+00', '{}', now()),
 -- A newer, unreleased version of the served target.
 ('ac050000-0000-4000-8000-000000000028', 'ac050000-0000-4000-8000-000000000011', '2027-DRAFT',
  'ZQSECRET unreleased', 'draft', 'https://example.invalid/unreleased', NULL, NULL, '{}', now());

INSERT INTO public.curriculum_nodes
  (id, target_version_id, parent_id, node_type, code, title, description, sort_order, weight, metadata) VALUES
 ('ac050000-0000-4000-8000-000000000031', 'ac050000-0000-4000-8000-000000000021', NULL,
  'domain', 'D1', 'Zqmcp domain', 'ZQSECRET-NODEDESC', 1, 0.25, '{"k":"ZQSECRET-NODEMETA"}'),
 ('ac050000-0000-4000-8000-000000000032', 'ac050000-0000-4000-8000-000000000021',
  'ac050000-0000-4000-8000-000000000031', 'objective', 'O1', rpad('Zqmcp objective ', 400, 'x'),
  NULL, 1, NULL, '{}'),
 ('ac050000-0000-4000-8000-000000000033', 'ac050000-0000-4000-8000-000000000022', NULL,
  'domain', 'D1', 'ZQSECRET private domain', NULL, 1, NULL, '{}'),
 ('ac050000-0000-4000-8000-000000000034', 'ac050000-0000-4000-8000-000000000028', NULL,
  'domain', 'D1', 'ZQSECRET unreleased domain', NULL, 1, NULL, '{}');

INSERT INTO public.content_source_releases (id, publisher, title, version, source_url, license, retrieved_at, metadata) VALUES
 ('ac050000-0000-4000-8000-000000000041', 'Zqmcp Publisher', 'Zqmcp Exam Guide', '2026-11',
  'https://example.invalid/guide', 'Reference link only', '2026-11-20 00:00+00', '{"k":"ZQSECRET-RELMETA"}'),
 ('ac050000-0000-4000-8000-000000000042', 'ZQSECRET item bank publisher', 'ZQSECRET bank', '1',
  'https://example.invalid/bank', NULL, now(), '{}'),
 ('ac050000-0000-4000-8000-000000000043', 'ZQSECRET not a web source', 'ZQSECRET file', '1',
  'file:///etc/passwd', NULL, now(), '{}');

-- A protected check item of the served target, with its answer key.
INSERT INTO public.assessment_items
  (id, origin_target_version_id, interaction_type, prompt, response_spec, scoring_spec, explanation) VALUES
 ('ac050000-0000-4000-8000-000000000051', 'ac050000-0000-4000-8000-000000000021', 'single_choice',
  'ZQSECRET-PROMPT', '{"options":["ZQSECRET-A","ZQSECRET-B"]}', '{"correct_index":1}', 'ZQSECRET-RATIONALE');

INSERT INTO public.content_source_mappings
  (source_release_id, entity_type, entity_id, relationship, citation_location, notes, metadata) VALUES
 ('ac050000-0000-4000-8000-000000000041', 'target_version', 'ac050000-0000-4000-8000-000000000021',
  'official_blueprint', 'Root blueprint', 'ZQSECRET-NOTES', '{"k":"ZQSECRET-MAPMETA"}'),
 ('ac050000-0000-4000-8000-000000000041', 'curriculum_node', 'ac050000-0000-4000-8000-000000000031',
  'official_blueprint', 'Zqmcp Guide, Domain 1', 'ZQSECRET-NOTES', '{}'),
 ('ac050000-0000-4000-8000-000000000042', 'assessment_item', 'ac050000-0000-4000-8000-000000000051',
  'derived_from', 'ZQSECRET item citation', NULL, '{}'),
 ('ac050000-0000-4000-8000-000000000041', 'target_version', 'ac050000-0000-4000-8000-000000000022',
  'official_blueprint', 'ZQSECRET private mapping', NULL, '{}'),
 ('ac050000-0000-4000-8000-000000000043', 'target_version', 'ac050000-0000-4000-8000-000000000026',
  'official_blueprint', 'ZQSECRET bad mapping', NULL, '{}'),
 ('ac050000-0000-4000-8000-000000000043', 'target_version', 'ac050000-0000-4000-8000-000000000021',
  'reference_citation', 'ZQSECRET non-web source on the served target', NULL, '{}');

-- Helpers. Callers are 64 hex characters, as the Edge Function sends them.
CREATE FUNCTION pg_temp.caller(p text) RETURNS text LANGUAGE sql IMMUTABLE AS
$$ SELECT encode(sha256(convert_to(p, 'UTF8')), 'hex') $$;
CREATE FUNCTION pg_temp.call(p_tool text, p_args jsonb DEFAULT '{}', p_who text DEFAULT 'a')
RETURNS jsonb LANGUAGE sql AS
$$ SELECT public.mcp_public_call(pg_temp.caller(p_who), p_tool, p_args) $$;
-- Every key that appears anywhere in a JSON value.
CREATE FUNCTION pg_temp.all_keys(p jsonb) RETURNS text[] LANGUAGE sql AS $$
  WITH RECURSIVE walk(v) AS (
    SELECT p
    UNION ALL
    SELECT c.v FROM walk w
     CROSS JOIN LATERAL (
       SELECT e.value AS v FROM jsonb_each(CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}' END) e
       UNION ALL
       SELECT a.value FROM jsonb_array_elements(CASE WHEN jsonb_typeof(w.v) = 'array' THEN w.v ELSE '[]' END) a
     ) c
  )
  SELECT coalesce(array_agg(DISTINCT k ORDER BY k), '{}')
    FROM walk w CROSS JOIN LATERAL jsonb_object_keys(
      CASE WHEN jsonb_typeof(w.v) = 'object' THEN w.v ELSE '{}' END) k;
$$;
CREATE TEMP TABLE seen (label text, body jsonb);
GRANT ALL ON seen TO anon;

-- 1. Structure and seeded state ------------------------------------------------
SELECT is((SELECT (enabled, release_ready)::text FROM private.site_feature_controls
            WHERE feature_key = 'mcp.remote'), '(f,f)',
  'mcp.remote is still OFF and not release-ready');
SELECT ok(has_function_privilege('anon', 'public.mcp_public_call(text,text,jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'public.mcp_public_call(text,text,jsonb)', 'EXECUTE'),
  'Only the anonymous role (the Edge Function) and service_role may call the front door');
SELECT ok(NOT has_function_privilege('anon', 'private.mcp_public_search_catalog(jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'private.mcp_public_get_target_outline(jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'private.mcp_public_get_target_sources(jsonb)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'private.mcp_public_targets()', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'private.mcp_public_targets()', 'EXECUTE'),
  'The tool functions are reachable only through the gated front door');
SELECT ok(NOT has_table_privilege('anon', 'private.mcp_public_settings', 'SELECT,UPDATE')
      AND NOT has_table_privilege('authenticated', 'private.mcp_public_settings', 'SELECT,UPDATE')
      AND NOT has_table_privilege('anon', 'private.mcp_public_rate_windows', 'SELECT')
      AND NOT has_table_privilege('anon', 'private.mcp_public_usage_daily', 'SELECT'),
  'Browser roles cannot read or change limits, windows or the meter');
SELECT is((SELECT count(*)::int FROM pg_class
            WHERE relnamespace = 'private'::regnamespace AND relrowsecurity
              AND relname IN ('mcp_public_settings', 'mcp_public_rate_windows', 'mcp_public_usage_daily')),
  3, 'Row-level security is on for all three tables');

-- 2. Refused while OFF, and nothing written -------------------------------------
CREATE TEMP TABLE salt_before AS SELECT caller_salt, updated_at FROM private.mcp_public_settings;
SET LOCAL ROLE anon;
SELECT is(pg_temp.call('search_catalog', '{"query":"zqmcp"}'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'OFF: search_catalog is refused');
SELECT is(pg_temp.call('get_target_outline', '{"target_slug":"zqmcp-served"}'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'OFF: get_target_outline is refused');
SELECT is(pg_temp.call('get_target_sources', '{"target_slug":"zqmcp-served"}'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'OFF: get_target_sources is refused');
SELECT is(pg_temp.call('explain_item', '{}'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'OFF: an unknown tool gets the same refusal');
SELECT is(public.mcp_public_call('not-a-caller', 'search_catalog', '{}'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'OFF: refused before the caller is even looked at');
SELECT throws_ok($$ UPDATE private.mcp_public_settings SET per_caller_minute_limit = 600 $$,
  '42501', NULL, 'A caller cannot raise the limits');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.mcp_public_rate_windows)
        + (SELECT count(*)::int FROM private.mcp_public_usage_daily), 0,
  'OFF: no rate window and no meter row is written');
SELECT is((SELECT count(*)::int FROM private.mcp_public_settings s JOIN salt_before b
             ON b.caller_salt = s.caller_salt AND b.updated_at = s.updated_at), 1,
  'OFF: settings are untouched');

-- Switched on in the panel but not release-ready is still OFF.
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'mcp.remote';
SELECT is(pg_temp.call('search_catalog')->>'code', 'feature_off',
  'Enabled without the reviewed release gate is still refused');

-- 3. ON: only published, reviewed, source-backed targets -------------------------
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'mcp.remote';
UPDATE private.mcp_public_settings
   SET per_caller_minute_limit = 600, per_caller_daily_limit = 100000;

SET LOCAL ROLE anon;
INSERT INTO seen VALUES
 ('search', pg_temp.call('search_catalog', '{"query":"zqmcp","limit":20}')),
 ('outline', pg_temp.call('get_target_outline', '{"target_slug":"zqmcp-served"}')),
 ('sources', pg_temp.call('get_target_sources', '{"target_slug":"zqmcp-served"}')),
 ('sources_v', pg_temp.call('get_target_sources', '{"target_slug":"zqmcp-version-source"}')),
 ('secret_search', pg_temp.call('search_catalog', '{"query":"ZQSECRET","limit":20}'));

SELECT is((SELECT jsonb_agg(t->>'slug') FROM seen, jsonb_array_elements(body->'result'->'targets') t
            WHERE label = 'search'),
  '["zqmcp-served","zqmcp-version-source"]'::jsonb,
  'Search returns only the two served targets (not the draft, unsourced, pending, draft-version or bad-source ones)');
SELECT is((SELECT body->'result'->'targets' FROM seen WHERE label = 'secret_search'), '[]'::jsonb,
  'Text that exists only in unserved rows cannot be found by searching for it');
SELECT is((SELECT array_agg(pg_temp.call('get_target_outline', jsonb_build_object('target_slug', s))->>'code' ORDER BY s)
             FROM unnest(ARRAY['zqmcp-private-draft', 'zqmcp-unsourced', 'zqmcp-pending',
                               'zqmcp-draft-version', 'zqmcp-bad-source', 'zqmcp-missing']) s),
  ARRAY['not_found', 'not_found', 'not_found', 'not_found', 'not_found', 'not_found'],
  'No outline for any unserved target; indistinguishable from one that does not exist');
SELECT is((SELECT array_agg(pg_temp.call('get_target_sources', jsonb_build_object('target_slug', s))->>'code' ORDER BY s)
             FROM unnest(ARRAY['zqmcp-private-draft', 'zqmcp-unsourced', 'zqmcp-pending',
                               'zqmcp-draft-version', 'zqmcp-bad-source']) s),
  ARRAY['not_found', 'not_found', 'not_found', 'not_found', 'not_found'],
  'No sources for any unserved target');

-- 4. No private or protected field is reachable ----------------------------------
SELECT is((SELECT count(*)::int FROM seen WHERE body::text ~* 'zqsecret'), 0,
  'No draft, unreleased, metadata, notes, description or answer-bank text in any result');
SELECT is((SELECT count(*)::int FROM seen
            WHERE body::text ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'), 0,
  'No internal id in any result');
SELECT is((SELECT pg_temp.all_keys(body) FROM seen WHERE label = 'search'),
  ARRAY['category', 'issuer', 'more_available', 'ok', 'result', 'returned', 'slug', 'summary',
        'targets', 'title', 'version'],
  'search_catalog returns exactly the reviewed public fields');
SELECT is((SELECT pg_temp.all_keys(body) FROM seen WHERE label = 'outline'),
  ARRAY['category', 'citation', 'code', 'depth', 'importance', 'issuer', 'n', 'ok', 'outline',
        'parent', 'result', 'slug', 'target', 'title', 'total_entries', 'truncated', 'type',
        'version', 'weight'],
  'get_target_outline returns exactly the reviewed public fields');
SELECT is((SELECT pg_temp.all_keys(body) FROM seen WHERE label IN ('sources', 'sources_v') ORDER BY label LIMIT 1),
  ARRAY['applies_to', 'category', 'issuer', 'license', 'ok', 'publisher', 'relationship', 'result',
        'retrieved_on', 'slug', 'sources', 'target', 'title', 'url', 'version'],
  'get_target_sources returns exactly the reviewed public fields');
SELECT is((SELECT body->'result'->'outline' FROM seen WHERE label = 'outline'),
  jsonb_build_array(
    jsonb_build_object('n', 1, 'depth', 1, 'type', 'domain', 'code', 'D1', 'title', 'Zqmcp domain',
      'importance', 'core', 'weight', 0.25, 'citation', 'Zqmcp Guide, Domain 1'),
    jsonb_build_object('n', 2, 'parent', 1, 'depth', 2, 'type', 'objective', 'code', 'O1',
      'title', left(rpad('Zqmcp objective ', 400, 'x'), 160), 'importance', 'core')),
  'The outline is the published version only, in order, with long titles cut to 160 characters');
SELECT is((SELECT body->'result'->'sources' FROM seen WHERE label = 'sources'),
  jsonb_build_array(jsonb_build_object('publisher', 'Zqmcp Publisher', 'title', 'Zqmcp Exam Guide',
    'version', '2026-11', 'url', 'https://example.invalid/guide', 'license', 'Reference link only',
    'retrieved_on', '2026-11-20', 'relationship', 'official_blueprint', 'applies_to', 'target')),
  'Sources list only web sources mapped to the target or its outline, never the item bank''s');
SELECT is((SELECT body->'result'->'version_source' FROM seen WHERE label = 'sources_v'),
  '{"title":"Zqmcp Blueprint","url":"https://example.invalid/blueprint","retrieved_on":"2026-11-30"}'::jsonb,
  'A version-level source is reported with its retrieval date');

-- Tools the audit marked never_external or authenticated do not exist here.
SELECT is((SELECT array_agg(pg_temp.call(t, '{"item_id":"x","user_id":"ac050000-0000-4000-8000-000000000001"}')->>'code')
             FROM unnest(ARRAY['explain_item', 'compute_item_analytics', 'get_learner_state',
                               'get_due_items', 'submit_review', 'propose_item_fix', 'get_exam_blueprint']) t),
  ARRAY['unknown_tool', 'unknown_tool', 'unknown_tool', 'unknown_tool', 'unknown_tool',
        'unknown_tool', 'unknown_tool'],
  'Learner, answer, analytics and write tools are not reachable');

-- 5. Input validation --------------------------------------------------------------
SELECT is((SELECT array_agg(pg_temp.call('search_catalog', a::jsonb)->>'code' ORDER BY ord)
             FROM unnest(ARRAY['{"user_id":"x"}', '{"query":5}', '{"limit":0}', '{"limit":21}',
                               '{"limit":1.5}', '{"limit":"5"}', '{"category":"Career; drop"}',
                               '{"category":7}', '[]', '"zqmcp"']) WITH ORDINALITY x(a, ord)),
  ARRAY['invalid_arguments', 'invalid_arguments', 'invalid_arguments', 'invalid_arguments',
        'invalid_arguments', 'invalid_arguments', 'invalid_arguments', 'invalid_arguments',
        'invalid_arguments', 'invalid_arguments'],
  'search_catalog rejects unknown keys, wrong types and out-of-range values');
SELECT is(pg_temp.call('search_catalog', jsonb_build_object('query', repeat('a', 101)))->>'code',
  'invalid_arguments', 'A query over 100 characters is rejected');
SELECT is(pg_temp.call('search_catalog', jsonb_build_object('query', repeat('a', 2100)))->>'code',
  'invalid_arguments', 'Oversized arguments are rejected');
SELECT is((SELECT array_agg(pg_temp.call('get_target_outline', a::jsonb)->>'code' ORDER BY ord)
             FROM unnest(ARRAY['{}', '{"target_slug":7}', '{"target_slug":"Zqmcp-Served"}',
                               '{"target_slug":"x''; drop table public.lessons; --"}',
                               '{"target_slug":"zqmcp-served","version":"2027-DRAFT"}',
                               '{"target_slug":"ac050000-0000-4000-8000-000000000028"}']) WITH ORDINALITY x(a, ord)),
  ARRAY['invalid_arguments', 'invalid_arguments', 'invalid_arguments', 'invalid_arguments',
        'invalid_arguments', 'not_found'],
  'get_target_outline takes one well-formed slug; a version cannot be chosen, by code or by id');
SELECT is(jsonb_array_length(pg_temp.call('search_catalog', '{"query":"zq%mcp"}')->'result'->'targets'), 0,
  'A wildcard character is matched as plain text');
SELECT is(jsonb_array_length(pg_temp.call('search_catalog', '{"query":"_qmcp"}')->'result'->'targets'), 0,
  'A single-character wildcard is matched as plain text');
SELECT is(pg_temp.call('search_catalog', '{"query":"zqmcp","category":"career"}')->'result'->'targets'->0->>'slug',
  'zqmcp-version-source', 'Category filters the results');
SELECT is(public.mcp_public_call('203.0.113.9', 'search_catalog', '{}')->>'code', 'invalid_caller',
  'A raw address is refused as a caller key');
SELECT is(public.mcp_public_call(NULL, 'search_catalog', NULL)->>'code', 'invalid_caller',
  'A missing caller key is refused');
RESET ROLE;

-- 6. Output bounds -----------------------------------------------------------------
INSERT INTO public.learning_targets (id, slug, title, description, target_type, status, is_public, is_official)
SELECT gen_random_uuid(), 'zqbulk-' || lpad(g::text, 2, '0'), 'Zqbulk target ' || lpad(g::text, 2, '0'),
       repeat('long description ', 100), 'certification', 'published', true, true
  FROM generate_series(1, 25) g;
INSERT INTO public.target_versions (target_id, version_code, status, source_url)
SELECT id, 'v1', 'published', 'https://example.invalid/bulk' FROM public.learning_targets
 WHERE slug LIKE 'zqbulk-%';
INSERT INTO public.curriculum_nodes (target_version_id, node_type, code, title, sort_order)
SELECT 'ac050000-0000-4000-8000-000000000027', 'objective', 'B' || g, repeat('wide title ', 40), g
  FROM generate_series(1, 135) g;
INSERT INTO public.content_source_releases (id, publisher, title, version, source_url, license)
SELECT gen_random_uuid(), 'Zqbulk publisher ' || lpad(g::text, 2, '0'), repeat('t', 400), 'v', 'https://example.invalid/' || g, repeat('l', 400)
  FROM generate_series(1, 25) g;
INSERT INTO public.content_source_mappings (source_release_id, entity_type, entity_id, relationship)
SELECT r.id, 'target_version', 'ac050000-0000-4000-8000-000000000027', 'reference_citation'
  FROM public.content_source_releases r WHERE r.publisher LIKE 'Zqbulk publisher %';

SET LOCAL ROLE anon;
INSERT INTO seen VALUES
 ('bulk_default', pg_temp.call('search_catalog', '{"query":"zqbulk"}')),
 ('bulk_max', pg_temp.call('search_catalog', '{"query":"zqbulk","limit":20}')),
 ('bulk_outline', pg_temp.call('get_target_outline', '{"target_slug":"zqmcp-version-source"}')),
 ('bulk_sources', pg_temp.call('get_target_sources', '{"target_slug":"zqmcp-version-source"}'));
SELECT is((SELECT (body->'result'->>'returned')::int FROM seen WHERE label = 'bulk_default'), 10,
  'Search returns 10 targets unless asked for more');
SELECT is((SELECT (jsonb_array_length(body->'result'->'targets'), body->'result'->>'more_available')::text
             FROM seen WHERE label = 'bulk_max'), '(20,true)',
  'Search never returns more than 20 targets and says when there are more');
SELECT is((SELECT max(length(t->>'summary')) FROM seen, jsonb_array_elements(body->'result'->'targets') t
            WHERE label = 'bulk_max'), 300, 'Summaries are cut to 300 characters');
SELECT is((SELECT (jsonb_array_length(body->'result'->'outline'), body->'result'->>'total_entries',
                   body->'result'->>'truncated')::text FROM seen WHERE label = 'bulk_outline'),
  '(100,135,true)', 'An outline is cut to 100 entries and says so');
SELECT is((SELECT jsonb_array_length(body->'result'->'sources') FROM seen WHERE label = 'bulk_sources'), 20,
  'Sources are cut to 20');
SELECT ok((SELECT max(octet_length(body::text)) FROM seen) < 60000,
  'The largest possible result stays under the Edge Function''s 64 KB ceiling');
RESET ROLE;

-- 7. Only counters are stored ---------------------------------------------------
SELECT ok((SELECT sum(calls) FROM private.mcp_public_usage_daily WHERE outcome = 'ok') >= 9
      AND (SELECT min(bytes_out) FROM private.mcp_public_usage_daily WHERE outcome = 'ok') > 0,
  'The meter counts successful calls and bytes by tool');
SELECT is((SELECT array_agg(DISTINCT outcome ORDER BY outcome) FROM private.mcp_public_usage_daily),
  ARRAY['invalid_arguments', 'not_found', 'ok', 'unknown_tool'],
  'Refusals are counted by kind');
SELECT is((SELECT array_agg(DISTINCT tool ORDER BY tool) FROM private.mcp_public_usage_daily),
  ARRAY['get_target_outline', 'get_target_sources', 'search_catalog', 'unknown'],
  'An unrecognised tool name is never stored');
SELECT is((SELECT count(*)::int FROM private.mcp_public_rate_windows
            WHERE length(caller_hash) <> 32 OR encode(caller_hash, 'hex') = pg_temp.caller('a')), 0,
  'Callers are stored only as a salted hash');

-- 8. Limits ----------------------------------------------------------------------
DELETE FROM private.mcp_public_rate_windows;
DELETE FROM private.mcp_public_usage_daily;
UPDATE private.mcp_public_settings SET per_caller_minute_limit = 3;
SET LOCAL ROLE anon;
SELECT is((SELECT array_agg(coalesce(pg_temp.call('search_catalog', '{"limit":1}', 'limited')->>'code', 'ok') ORDER BY g)
             FROM generate_series(1, 5) g),
  ARRAY['ok', 'ok', 'ok', 'rate_limited', 'rate_limited'],
  'The fourth call in a minute from one caller is refused');
-- (Stored first: BETWEEN would evaluate the call twice.)
INSERT INTO seen VALUES ('retry_minute', pg_temp.call('search_catalog', '{}', 'limited'));
SELECT ok((SELECT (body->>'retry_after_seconds')::int FROM seen WHERE label = 'retry_minute') BETWEEN 1 AND 60,
  'A per-minute refusal says when to retry');
SELECT ok((pg_temp.call('search_catalog', '{"limit":1}', 'other')->>'ok')::boolean,
  'Another caller is not affected');
RESET ROLE;
UPDATE private.mcp_public_settings SET per_caller_minute_limit = 600, per_caller_daily_limit = 2;
SET LOCAL ROLE anon;
SELECT is((SELECT array_agg(coalesce(pg_temp.call('search_catalog', '{"limit":1}', 'daily')->>'code', 'ok') ORDER BY g)
             FROM generate_series(1, 3) g),
  ARRAY['ok', 'ok', 'rate_limited'], 'The per-caller daily limit holds');
INSERT INTO seen VALUES ('retry_day', pg_temp.call('search_catalog', '{}', 'daily'));
SELECT ok((SELECT (body->>'retry_after_seconds')::int FROM seen WHERE label = 'retry_day') BETWEEN 1 AND 86400,
  'A daily refusal points at the next UTC day');
RESET ROLE;
SELECT is((SELECT sum(calls)::int FROM private.mcp_public_usage_daily WHERE outcome = 'rate_limited'), 5,
  'Rate-limited calls are counted');
UPDATE private.mcp_public_settings
   SET per_caller_daily_limit = 100000,
       shared_daily_limit = (SELECT sum(calls)::int FROM private.mcp_public_usage_daily
                              WHERE outcome NOT IN ('rate_limited', 'over_budget'));
SET LOCAL ROLE anon;
SELECT is(pg_temp.call('search_catalog', '{}', 'fresh caller')->>'code', 'over_budget',
  'The shared daily ceiling refuses everyone, including a caller never seen before');
SELECT is(pg_temp.call('search_catalog', '{}', 'another invented caller')->>'code', 'over_budget',
  'Inventing caller keys does not get past the shared ceiling');
RESET ROLE;
UPDATE private.mcp_public_settings SET shared_daily_limit = 1000000, shared_daily_bytes = 1;
SET LOCAL ROLE anon;
SELECT is(pg_temp.call('search_catalog', '{}', 'bytes')->>'code', 'over_budget',
  'The shared daily byte ceiling refuses too');
RESET ROLE;
UPDATE private.mcp_public_settings SET shared_daily_bytes = 40000000;

-- 9. Housekeeping -------------------------------------------------------------------
INSERT INTO private.mcp_public_rate_windows (window_kind, window_start, caller_hash, calls)
VALUES ('day', now() - interval '3 days', '\x00', 1);
UPDATE private.mcp_public_settings SET caller_salt_day = caller_salt_day - 1;
CREATE TEMP TABLE salt_old AS SELECT caller_salt FROM private.mcp_public_settings;
SELECT ok((pg_temp.call('search_catalog', '{"limit":1}', 'housekeeping')->>'ok')::boolean,
  'A call on a new day still works');
SELECT is((SELECT count(*)::int FROM private.mcp_public_rate_windows WHERE window_start < now() - interval '2 days'),
  0, 'Windows older than two days are removed');
SELECT is((SELECT count(*)::int FROM private.mcp_public_settings s, salt_old o
            WHERE s.caller_salt <> o.caller_salt AND s.caller_salt_day = (now() AT TIME ZONE 'UTC')::date),
  1, 'The caller salt is replaced each UTC day');

-- 10. A failure inside a tool leaks nothing -------------------------------------------
CREATE OR REPLACE FUNCTION private.mcp_public_search_catalog(p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = '' AS $$
BEGIN
  RAISE EXCEPTION 'ZQSECRET relation private.mcp_public_settings line 42';
END $$;
SET LOCAL ROLE anon;
SELECT is(pg_temp.call('search_catalog', '{}', 'failure'),
  '{"ok":false,"code":"internal_error"}'::jsonb,
  'An internal failure returns a fixed code and no database text');
RESET ROLE;

-- 11. Kill switch -------------------------------------------------------------------
CREATE TEMP TABLE meter_before AS
  SELECT coalesce(sum(calls), 0) AS calls FROM private.mcp_public_usage_daily;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'mcp.remote';
SET LOCAL ROLE anon;
SELECT is(pg_temp.call('get_target_outline', '{"target_slug":"zqmcp-served"}', 'limited'),
  '{"ok":false,"code":"feature_off"}'::jsonb, 'Switching OFF refuses the very next call');
RESET ROLE;
SELECT is((SELECT coalesce(sum(calls), 0) FROM private.mcp_public_usage_daily),
  (SELECT calls FROM meter_before), 'and that call is not even counted');

SELECT * FROM finish();
ROLLBACK;
