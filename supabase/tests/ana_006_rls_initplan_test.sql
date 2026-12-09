-- ANA-006: RLS policies call auth.<fn>() through an initPlan.
-- Guards against reintroducing the Supabase auth_rls_initplan advisor finding:
-- a bare auth.uid() in a policy is re-evaluated for every row.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(4);

SELECT is(
  (SELECT pg_catalog.string_agg(tablename || '.' || policyname, ', ' ORDER BY tablename, policyname)
     FROM pg_policies
    WHERE schemaname = 'public'
      AND (coalesce(qual, '') || ' ' || coalesce(with_check, ''))
          ~ '(?<!SELECT )auth\.(uid|jwt|role|email)\(\)'),
  NULL,
  'No public RLS policy calls auth.<fn>() per row; wrap it as (SELECT auth.uid())');

SELECT is(
  (SELECT count(*) FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'lesson_texts'
      AND policyname IN ('lesson_texts_owner_delete','lesson_texts_owner_insert','lesson_texts_owner_update')),
  0::bigint,
  'Production-only duplicate lesson_texts policies are gone');

SELECT policies_are('public', 'lesson_texts',
  ARRAY['lesson_texts_owner_write_delete', 'lesson_texts_owner_write_insert',
        'lesson_texts_owner_write_update', 'lesson_texts_read_visible'],
  'lesson_texts keeps exactly its migration-defined policies');

-- Supabase advisor multiple_permissive_policies (20261213350000): two
-- permissive policies for one role and action are both evaluated on every
-- row. Merge their conditions with OR, or split FOR ALL into the commands it
-- needs, instead of adding a second one.
SELECT is(
  (SELECT pg_catalog.string_agg(t, ', ' ORDER BY t) FROM (
     SELECT DISTINCT p.tablename || ' ' || a.action || ' ' || r.role AS t
       FROM pg_policies p
       CROSS JOIN LATERAL unnest(CASE WHEN p.roles @> ARRAY['public']::name[]
                                      THEN ARRAY['anon', 'authenticated']::name[]
                                      ELSE p.roles END) AS r(role)
       CROSS JOIN LATERAL unnest(CASE p.cmd WHEN 'ALL' THEN ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE']
                                            ELSE ARRAY[p.cmd] END) AS a(action)
      WHERE p.schemaname = 'public' AND p.permissive = 'PERMISSIVE'
        AND r.role IN ('anon', 'authenticated')
      GROUP BY p.tablename, a.action, r.role
     HAVING count(*) > 1) x),
  NULL,
  'No public table has two permissive policies for the same role and action');

SELECT * FROM finish();
ROLLBACK;
