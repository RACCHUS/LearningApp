-- ANA-010: security-advisor hardening. Definer views replaced by invoker views
-- over column-scoped api functions (same rows), pinned search_path, trigger
-- functions closed to browser roles while still firing, pg_graphql removed.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(24);

-- Structural guarantees (generic, so new objects are covered too) ----------
SELECT is((SELECT count(*) FROM pg_class c
            WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'v'
              AND NOT coalesce(c.reloptions::text ~ 'security_invoker=(true|on)', false)),
          0::bigint, 'No public view runs with its owner''s rights');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'public'::regnamespace AND p.prokind IN ('f', 'p')
              AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
              AND NOT EXISTS (SELECT 1 FROM unnest(coalesce(p.proconfig, '{}')) c
                               WHERE c LIKE 'search_path=%')),
          0::bigint, 'Every public function pins its search_path');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'public'::regnamespace AND p.prorettype = 'trigger'::regtype
              AND (has_function_privilege('anon', p.oid, 'EXECUTE')
                   OR has_function_privilege('authenticated', p.oid, 'EXECUTE'))),
          0::bigint, 'No trigger function is executable by browser roles');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_graphql'),
  'The unused GraphQL endpoint is removed');
SELECT ok(NOT has_function_privilege('public', 'api.public_educator_verifications_rows()', 'EXECUTE')
          AND NOT has_function_privilege('public', 'api.skill_leaderboard_rows()', 'EXECUTE'),
  'View functions are not granted to PUBLIC');
SELECT ok((SELECT bool_and(proconfig @> ARRAY['search_path=""'] AND prosecdef)
             FROM pg_proc WHERE oid IN ('api.public_educator_verifications_rows()'::regprocedure,
                                        'api.skill_leaderboard_rows()'::regprocedure)),
  'View functions run with an empty search_path');
SELECT is((SELECT array_agg(column_name::text ORDER BY ordinal_position) FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'public_educator_verifications'),
  ARRAY['id','educator_id','verification_type','subject_id','jurisdiction','issuer','status',
        'verified_at','expires_at','created_at'],
  'Educator view exposes the same public columns (no credential_reference, verified_by)');
SELECT is((SELECT array_agg(column_name::text ORDER BY ordinal_position) FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'skill_leaderboard'),
  ARRAY['skill_id','skill_name','user_id','display_name','level','best_score','total_assessments','rank'],
  'Leaderboard view keeps its columns');

-- Fixtures -----------------------------------------------------------------
-- …01 active educator, …02 draft educator, …03 opted-in learner,
-- …04 opted-out learner, …05 guest.
INSERT INTO auth.users (id, email, is_anonymous)
SELECT ('a0100000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'ana010-' || n || '@example.invalid', n = 5
  FROM generate_series(1, 5) AS n
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.users (id, email, display_name, show_on_leaderboards) VALUES
 ('a0100000-0000-4000-8000-000000000003', 'ana010-3@example.invalid', 'Opted In', true),
 ('a0100000-0000-4000-8000-000000000004', 'ana010-4@example.invalid', 'Opted Out', false),
 ('a0100000-0000-4000-8000-000000000005', NULL, 'Guest', false)
ON CONFLICT (id) DO UPDATE SET display_name = excluded.display_name,
  show_on_leaderboards = excluded.show_on_leaderboards;
INSERT INTO public.educator_profiles (id, display_name, status) VALUES
 ('a0100000-0000-4000-8000-000000000001', 'Active Educator', 'active'),
 ('a0100000-0000-4000-8000-000000000002', 'Draft Educator', 'draft');
INSERT INTO public.educator_verifications
  (id, educator_id, verification_type, status, credential_reference, verified_at, expires_at, verified_by) VALUES
 ('a0100000-0000-4000-8000-000000000101', 'a0100000-0000-4000-8000-000000000001',
  'licensed_credential', 'verified', 'SECRET-REF-1', now(), NULL, 'a0100000-0000-4000-8000-000000000004'),
 ('a0100000-0000-4000-8000-000000000102', 'a0100000-0000-4000-8000-000000000001',
  'platform_vetted', 'pending', NULL, NULL, NULL, NULL),
 ('a0100000-0000-4000-8000-000000000103', 'a0100000-0000-4000-8000-000000000001',
  'self_declared', 'verified', NULL, now() - interval '2 days', now() - interval '1 day', 'a0100000-0000-4000-8000-000000000004'),
 ('a0100000-0000-4000-8000-000000000104', 'a0100000-0000-4000-8000-000000000002',
  'licensed_credential', 'verified', NULL, now(), NULL, 'a0100000-0000-4000-8000-000000000004');
INSERT INTO public.skills (id, name, slug) VALUES
 ('a0100000-0000-4000-8000-000000000201', 'ANA-010 Skill', 'ana-010-skill');
INSERT INTO public.user_skill_stats (user_id, skill_id, level, best_score, total_assessments, is_verified) VALUES
 ('a0100000-0000-4000-8000-000000000003', 'a0100000-0000-4000-8000-000000000201', 4, 90, 3, true),
 ('a0100000-0000-4000-8000-000000000004', 'a0100000-0000-4000-8000-000000000201', 9, 99, 5, true);

INSERT INTO public.community_config (key, value) VALUES ('educator_profiles_public_enabled', false)
ON CONFLICT (key) DO UPDATE SET value = false;

-- Educator verifications: same rows as before, for every browser role -----
SET LOCAL ROLE anon;
SELECT is((SELECT count(*) FROM public.public_educator_verifications
            WHERE educator_id::text LIKE 'a0100000-%'), 0::bigint,
  'Public educator profiles switched off: nothing is listed');
RESET ROLE;
UPDATE public.community_config SET value = true WHERE key = 'educator_profiles_public_enabled';

SET LOCAL ROLE anon;
SELECT is((SELECT array_agg(id ORDER BY id) FROM public.public_educator_verifications
            WHERE educator_id::text LIKE 'a0100000-%'),
  ARRAY['a0100000-0000-4000-8000-000000000101'::uuid],
  'Signed-out visitors see only current verified credentials of active educators');
SELECT is((SELECT count(*) FROM public.public_educator_verifications
            WHERE educator_id = 'a0100000-0000-4000-8000-000000000001'), 1::bigint,
  'Client filter by educator still works on the view');
SELECT throws_ok($$ SELECT credential_reference FROM public.public_educator_verifications $$,
  '42703', NULL, 'The credential reference is not exposed');
SELECT is((SELECT count(*) FROM public.educator_verifications
            WHERE educator_id::text LIKE 'a0100000-%'), 0::bigint,
  'Signed-out visitors still get no rows from the base table');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"a0100000-0000-4000-8000-000000000003","role":"authenticated"}', true);
SELECT is((SELECT array_agg(id ORDER BY id) FROM public.public_educator_verifications
            WHERE educator_id::text LIKE 'a0100000-%'),
  ARRAY['a0100000-0000-4000-8000-000000000101'::uuid],
  'Signed-in learners see the same public list');
SELECT is((SELECT count(*) FROM public.educator_verifications
            WHERE educator_id::text LIKE 'a0100000-%'), 0::bigint,
  'Base-table row security still hides other educators'' records');

-- Leaderboard ----------------------------------------------------------------
SELECT is((SELECT array_agg(display_name ORDER BY rank) FROM public.skill_leaderboard
            WHERE skill_id = 'a0100000-0000-4000-8000-000000000201'),
  ARRAY['Opted In'], 'Leaderboard lists opted-in learners only');
SELECT is((SELECT rank FROM public.skill_leaderboard
            WHERE skill_id = 'a0100000-0000-4000-8000-000000000201'), 1::bigint,
  'Rank is computed among listed learners');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT is((SELECT count(*) FROM public.skill_leaderboard
            WHERE skill_id = 'a0100000-0000-4000-8000-000000000201'), 1::bigint,
  'Signed-out visitors can read the leaderboard as before');
SELECT throws_ok($$ SELECT count(*) FROM public.user_skill_stats $$,
  '42501', NULL, 'Signed-out visitors still cannot read raw skill stats');
RESET ROLE;

-- Trigger functions still fire for browser writes ----------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"a0100000-0000-4000-8000-000000000003","role":"authenticated"}', true);
SELECT throws_ok($$ SELECT public.update_updated_at_column() $$, '42501', NULL,
  'A trigger function cannot be called as an RPC');
INSERT INTO public.study_sets (id, user_id, title, updated_at)
VALUES ('a0100000-0000-4000-8000-000000000301', 'a0100000-0000-4000-8000-000000000003',
        'ANA-010 set', now() - interval '1 day');
UPDATE public.study_sets SET title = 'ANA-010 set renamed', updated_at = now() - interval '1 day'
 WHERE id = 'a0100000-0000-4000-8000-000000000301';
SELECT ok((SELECT updated_at > now() - interval '1 minute' FROM public.study_sets
            WHERE id = 'a0100000-0000-4000-8000-000000000301'),
  'An updated_at trigger still fires on a learner''s own write');

SELECT set_config('request.jwt.claims',
  '{"sub":"a0100000-0000-4000-8000-000000000005","role":"authenticated","is_anonymous":true}', true);
INSERT INTO public.lessons (title, user_id, visibility)
SELECT 'ANA-010 guest lesson ' || n, 'a0100000-0000-4000-8000-000000000005', 'private'
  FROM generate_series(1, 5) AS n;
SELECT throws_ok($$ INSERT INTO public.lessons (title, user_id, visibility)
                    VALUES ('one too many', 'a0100000-0000-4000-8000-000000000005', 'private') $$,
  '23514', NULL, 'The guest lesson limit (a definer trigger) is still enforced');
RESET ROLE;

-- search_path pinning keeps behaviour ---------------------------------------
SELECT ok(public.is_protected_simulation_item('{"bank":"simulation_exam"}'::jsonb)
          AND NOT public.is_protected_simulation_item('{}'::jsonb),
  'Protected-item check unchanged after pinning');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid = 'public.finalize_official_taxonomy_import(uuid)'::regprocedure),
  ARRAY['statement_timeout=120s', 'search_path=public, extensions, pg_temp'],
  'Existing function settings are kept alongside the pinned path');

SELECT * FROM finish();
ROLLBACK;
