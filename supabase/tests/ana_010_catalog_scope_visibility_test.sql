-- ANA-010 follow-up (20261202020000): catalogue, scope, coverage, readiness and
-- rescue functions must not reveal private drafts to signed-out visitors or to
-- other users, and must keep working for public content and for the owner.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(36);

-- …01 owns the private draft, …02 is another learner.
INSERT INTO auth.users (id, email) VALUES
 ('a0120000-0000-4000-8000-000000000001', 'vis-owner@example.invalid'),
 ('a0120000-0000-4000-8000-000000000002', 'vis-other@example.invalid');
INSERT INTO public.users (id) VALUES
 ('a0120000-0000-4000-8000-000000000001'), ('a0120000-0000-4000-8000-000000000002')
ON CONFLICT (id) DO NOTHING;

-- …11 public target. …12 private draft target whose version is "published":
-- the shape that leaked in production. …13 is a draft version of the public one.
INSERT INTO public.learning_targets
  (id, slug, title, description, target_type, created_by, status, is_public, is_official) VALUES
 ('a0120000-0000-4000-8000-000000000011', 'vis-public', 'Zqvis Public Target', 'd',
  'certification', NULL, 'published', true, true),
 ('a0120000-0000-4000-8000-000000000012', 'vis-private', 'Zqvis Private Draft', 'secret',
  'certification', 'a0120000-0000-4000-8000-000000000001', 'draft', false, false);
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('a0120000-0000-4000-8000-000000000021', 'a0120000-0000-4000-8000-000000000011', 'v1', 'Public v1', 'published'),
 ('a0120000-0000-4000-8000-000000000022', 'a0120000-0000-4000-8000-000000000012', 'v1', 'Private v1', 'published'),
 ('a0120000-0000-4000-8000-000000000023', 'a0120000-0000-4000-8000-000000000011', 'v2', 'Public v2 draft', 'draft');
INSERT INTO public.curriculum_nodes
  (id, target_version_id, parent_id, node_type, code, title, sort_order) VALUES
 ('a0120000-0000-4000-8000-000000000031', 'a0120000-0000-4000-8000-000000000021', NULL, 'domain', 'D1', 'Public domain', 1),
 ('a0120000-0000-4000-8000-000000000032', 'a0120000-0000-4000-8000-000000000021', 'a0120000-0000-4000-8000-000000000031', 'objective', 'O1', 'Public objective', 2),
 ('a0120000-0000-4000-8000-000000000033', 'a0120000-0000-4000-8000-000000000022', NULL, 'domain', 'D1', 'Secret domain', 1),
 ('a0120000-0000-4000-8000-000000000034', 'a0120000-0000-4000-8000-000000000022', 'a0120000-0000-4000-8000-000000000033', 'objective', 'O1', 'Secret objective', 2),
 ('a0120000-0000-4000-8000-000000000035', 'a0120000-0000-4000-8000-000000000023', NULL, 'domain', 'D1', 'Unreleased domain', 1);
INSERT INTO public.lessons (id, title, visibility, user_id, tags, origin_target_version_id) VALUES
 ('a0120000-0000-4000-8000-000000000041', 'Zqvis public lesson', 'public', NULL, ARRAY['zqvis-topic'], NULL),
 ('a0120000-0000-4000-8000-000000000042', 'Zqvis public sibling', 'public', NULL, ARRAY['zqvis-topic'],
  'a0120000-0000-4000-8000-000000000021'),
 ('a0120000-0000-4000-8000-000000000043', 'Zqvis lesson of the private draft', 'public', NULL,
  ARRAY['zqvis-topic'], 'a0120000-0000-4000-8000-000000000022'),
 ('a0120000-0000-4000-8000-000000000044', 'Zqvis private lesson', 'private',
  'a0120000-0000-4000-8000-000000000001', ARRAY['zqvis-topic'], NULL);
INSERT INTO public.knowledge_concepts (id, name, slug, status, created_by)
SELECT 'a0120000-0000-4000-8000-000000000051', 'Zqvis active concept', 'zqvis-active', 'active', NULL;

UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('learning.quick_rescue', 'learning.readiness_coverage_gate',
                       'learning.objective_readiness_view', 'learning.readiness_projection');

-- What one caller gets from every function, as one comparable row.
CREATE FUNCTION pg_temp.denied(p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  EXECUTE p_sql INTO v;
  RETURN 'returned';
EXCEPTION WHEN insufficient_privilege THEN RETURN 'denied';
END $$;

-- Structure -----------------------------------------------------------------
SELECT is((SELECT count(*) FROM pg_proc WHERE prosecdef AND oid IN (
    'api.search_catalog(text,text,integer)'::regprocedure, 'public.search_catalog(text,text,integer)'::regprocedure,
    'api.resolve_scope(jsonb)'::regprocedure, 'public.resolve_scope(jsonb)'::regprocedure,
    'public.resolve_canonical_concept(text,text,uuid)'::regprocedure)), 0::bigint,
  'Catalogue, scope and concept lookups use the caller''s own access rules');
SELECT ok(NOT has_function_privilege('anon', 'private.target_version_content_readable(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('authenticated', 'private.target_version_content_readable(uuid)', 'EXECUTE'),
  'The shared check is internal');

-- Signed-out visitor ----------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);
SELECT is((SELECT jsonb_agg(x->>'title') FROM jsonb_array_elements(public.search_catalog('Zqvis', NULL, 50)) x),
  '["Zqvis Public Target"]'::jsonb, 'Signed out: search finds the public target only');
SELECT is((SELECT jsonb_agg(x->>'title') FROM jsonb_array_elements(api.search_catalog('Zqvis', NULL, 50)) x),
  '["Zqvis Public Target"]'::jsonb, 'Signed out: the api function behaves the same');
SELECT is(jsonb_array_length(public.resolve_scope('{"root_type":"target","root_id":"vis-public"}')->'curriculum_node_ids'),
  2, 'Signed out: a public target''s scope still resolves');
SELECT is(public.resolve_scope('{"root_type":"target","root_id":"vis-private"}')->'curriculum_node_ids',
  '[]'::jsonb, 'Signed out: no private draft outline by slug');
SELECT is(public.resolve_scope('{"root_type":"target","root_id":"a0120000-0000-4000-8000-000000000012"}')->'ordered_activities',
  '[]'::jsonb, 'Signed out: no private draft outline by target id');
SELECT is(public.resolve_scope('{"root_type":"target","target_version_id":"a0120000-0000-4000-8000-000000000022"}')->'ordered_activities',
  '[]'::jsonb, 'Signed out: no private draft outline by version id');
SELECT is(public.resolve_scope('{"root_type":"target","target_version_id":"a0120000-0000-4000-8000-000000000023"}')->'ordered_activities',
  '[]'::jsonb, 'Signed out: no unreleased version of a public target');
SELECT is(public.resolve_scope('{"root_type":"lesson","root_id":"a0120000-0000-4000-8000-000000000044"}')->'ordered_activities',
  '[]'::jsonb, 'Signed out: no private lesson title');
SELECT is(public.resolve_scope('{"root_type":"lesson","root_id":"a0120000-0000-4000-8000-000000000041"}')->'ordered_activities'->0->>'title',
  'Zqvis public lesson', 'Signed out: a public lesson still resolves');
SELECT is(jsonb_array_length(public.get_coverage_matrix('vis-public')->'objectives'), 1,
  'Signed out: public coverage still works');
SELECT is(public.get_coverage_matrix('vis-private')->'objectives', '[]'::jsonb,
  'Signed out: no private draft coverage');
SELECT is(pg_temp.denied($$ SELECT public.get_target_readiness_coverage('a0120000-0000-4000-8000-000000000021') $$),
  'returned', 'Signed out: public readiness coverage still works');
SELECT is(pg_temp.denied($$ SELECT public.get_target_readiness_coverage('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Signed out: private readiness coverage refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_objective_readiness('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Signed out: private objective titles refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_study_estimates('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Signed out: private study estimates refused');
SELECT is((SELECT jsonb_agg(x->>'title' ORDER BY x->>'title') FROM jsonb_array_elements(
    public.find_rescue_candidates('a0120000-0000-4000-8000-000000000041', 10)) x),
  '["Zqvis public sibling"]'::jsonb, 'Signed out: rescue offers public lessons, not the private draft''s');
SELECT is(public.find_rescue_candidates('a0120000-0000-4000-8000-000000000043', 10), '[]'::jsonb,
  'Signed out: the private draft''s lesson cannot be used as the query');
SELECT is((SELECT match_type FROM public.resolve_canonical_concept('zqvis-active')), 'exact_slug',
  'Signed out: concept lookup still works');
RESET ROLE;

-- Another signed-in learner ------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"a0120000-0000-4000-8000-000000000002","role":"authenticated"}', true);
SELECT is((SELECT jsonb_agg(x->>'title') FROM jsonb_array_elements(public.search_catalog('Zqvis', NULL, 50)) x),
  '["Zqvis Public Target"]'::jsonb, 'Other learner: search finds the public target only');
SELECT is(public.resolve_scope('{"root_type":"target","root_id":"vis-private"}')->'curriculum_node_ids',
  '[]'::jsonb, 'Other learner: no private draft outline');
SELECT is(public.resolve_scope('{"root_type":"lesson","root_id":"a0120000-0000-4000-8000-000000000044"}')->'ordered_activities',
  '[]'::jsonb, 'Other learner: no private lesson title');
SELECT is(public.get_coverage_matrix('vis-private')->'objectives', '[]'::jsonb,
  'Other learner: no private draft coverage');
SELECT is(pg_temp.denied($$ SELECT public.get_target_readiness_coverage('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Other learner: private readiness coverage refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_objective_readiness('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Other learner: private objective titles refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_study_estimates('a0120000-0000-4000-8000-000000000022') $$),
  'denied', 'Other learner: private study estimates refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_objective_readiness('a0120000-0000-4000-8000-000000000023') $$),
  'denied', 'Other learner: unreleased version of a public target refused');
SELECT is(pg_temp.denied($$ SELECT public.get_target_objective_readiness('a0120000-0000-4000-8000-000000000021') $$),
  'returned', 'Other learner: public objective readiness still works');

-- The owner keeps access ---------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"a0120000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SELECT is(jsonb_array_length(public.search_catalog('Zqvis', NULL, 50)), 2, 'Owner: search includes their draft');
SELECT is(jsonb_array_length(public.resolve_scope('{"root_type":"target","root_id":"vis-private"}')->'curriculum_node_ids'),
  2, 'Owner: their draft''s scope resolves');
SELECT is(public.resolve_scope('{"root_type":"lesson","root_id":"a0120000-0000-4000-8000-000000000044"}')->'ordered_activities'->0->>'title',
  'Zqvis private lesson', 'Owner: their private lesson resolves');
SELECT is(jsonb_array_length(public.get_coverage_matrix('vis-private')->'objectives'), 1,
  'Owner: their draft''s coverage');
SELECT is(pg_temp.denied($$ SELECT public.get_target_objective_readiness('a0120000-0000-4000-8000-000000000022') $$),
  'returned', 'Owner: their draft''s readiness');
RESET ROLE;

-- Retired versions of public targets stay readable by guests (20261124060000) ---
UPDATE public.target_versions SET status = 'retired' WHERE id = 'a0120000-0000-4000-8000-000000000021';
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);
SELECT is(pg_temp.denied($$ SELECT public.get_target_readiness_coverage('a0120000-0000-4000-8000-000000000021') $$),
  'returned', 'Signed out: a retired public version is still readable');
SELECT is(pg_temp.denied($$ SELECT public.get_target_study_estimates('a0120000-0000-4000-8000-000000000021') $$),
  'returned', 'Signed out: its study estimates too');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
