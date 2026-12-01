-- ANA-006: RLS policies call auth.<fn>() through an initPlan.
-- Guards against reintroducing the Supabase auth_rls_initplan advisor finding:
-- a bare auth.uid() in a policy is re-evaluated for every row.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(3);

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
  ARRAY['lesson_texts_owner_write', 'lesson_texts_read_visible'],
  'lesson_texts keeps exactly its migration-defined policies');

SELECT * FROM finish();
ROLLBACK;
