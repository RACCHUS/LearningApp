-- ============================================================================
-- Test Suite: course_target_type_test.sql
-- Migration:  20261207010000_course_target_type.sql
--   A plain course has its own target type, and manifest ingestion has no
--   default type: the old 'certification' default labelled courses as
--   certifications in the Library.
-- ============================================================================

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(16);

-- ----------------------------------------------------------------------------
-- 1-3. The check constraint
-- ----------------------------------------------------------------------------
select lives_ok(
  $$insert into public.learning_targets (slug, title, target_type)
    values ('ctt-plain-course', 'Plain Course', 'course')$$,
  'a target can be typed course');

select throws_ok(
  $$insert into public.learning_targets (slug, title, target_type)
    values ('ctt-unknown-type', 'Unknown Type', 'training_course')$$,
  '23514', null,
  'an unknown target type is still refused by the constraint');

select is(
  (select column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'learning_targets'
      and column_name = 'target_type'),
  null,
  'the target_type column has no default');

-- ----------------------------------------------------------------------------
-- 4-5. The corrected catalog rows
-- ----------------------------------------------------------------------------
select is(
  (select count(*)::int from public.learning_targets
    where slug in (
            'software-excel-fundamentals', 'software-word-fundamentals',
            'programming-fundamentals', 'open-openstax-college-algebra-1e',
            'open-openstax-prealgebra-1e', 'clep-college-algebra',
            'clep-introductory-psychology')
      and created_by is null
      and target_type = 'certification'),
  0,
  'no course, open textbook or CLEP exam is still typed certification');

select is(
  (select count(*)::int from public.learning_targets
    where slug in ('cert-aws-solutions-architect', 'cert-comptia-a-plus',
                   'cert-comptia-security-plus')
      and target_type <> 'certification'),
  0,
  'the real certifications keep their type');

-- ----------------------------------------------------------------------------
-- 6-8. The ingestion function lists exactly the constraint's types and has
--      no 'certification' fallback
-- ----------------------------------------------------------------------------
select is(
  (select count(*)::int
     from regexp_matches(
            (select pg_get_constraintdef(c.oid) from pg_constraint c
              where c.conname = 'learning_targets_target_type_check'
                and c.conrelid = 'public.learning_targets'::regclass),
            '''([a-z_]+)''', 'g') as m(v)),
  8,
  'the constraint allows eight target types');

select is(
  (select count(*)::int
     from regexp_matches(
            (select pg_get_constraintdef(c.oid) from pg_constraint c
              where c.conname = 'learning_targets_target_type_check'
                and c.conrelid = 'public.learning_targets'::regclass),
            '''([a-z_]+)''', 'g') as m(v)
    where position('''' || m.v[1] || '''' in
            (select prosrc from pg_proc
              where oid = 'public.ingest_curriculum_manifest(jsonb)'::regprocedure)) = 0),
  0,
  'every type the constraint allows is known to manifest ingestion');

select ok(
  (select prosrc !~ 'target_kind'
          and prosrc !~ 'coalesce\([^\n]*''certification'''
     from pg_proc
    where oid = 'public.ingest_curriculum_manifest(jsonb)'::regprocedure),
  'manifest ingestion has no certification fallback and no legacy target_kind key');

-- ----------------------------------------------------------------------------
-- 9-16. Manifest ingestion
-- ----------------------------------------------------------------------------
set local role service_role;
set local "request.jwt.claim.role" to 'service_role';

select throws_like(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-no-type", "title": "No Type"},
    "target_version": {"version_code": "V1"},
    "domains": []
  }'::jsonb)$$,
  'Missing target.target_type in manifest payload%',
  'a manifest that names no target type is refused');

select throws_like(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-no-type", "title": "No Type", "target_type": "  "},
    "target_version": {"version_code": "V1"},
    "domains": []
  }'::jsonb)$$,
  'Missing target.target_type in manifest payload%',
  'a blank target type is refused');

select throws_like(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-no-type", "title": "No Type", "target_kind": "certification"},
    "target_version": {"version_code": "V1"},
    "domains": []
  }'::jsonb)$$,
  'Missing target.target_type in manifest payload%',
  'the legacy target_kind key no longer supplies a type');

select throws_like(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-no-type", "title": "No Type", "target_type": "training_course"},
    "target_version": {"version_code": "V1"},
    "domains": []
  }'::jsonb)$$,
  'Unknown target.target_type "training_course"%',
  'an unknown target type is refused by name');

select is(
  (select count(*)::int from public.learning_targets where slug = 'ctt-no-type'),
  0,
  'a refused manifest creates no target');

select lives_ok(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-ingested-course", "title": "Ingested Course", "target_type": "course"},
    "target_version": {"version_code": "V1"},
    "domains": []
  }'::jsonb)$$,
  'a manifest that declares course is ingested');

select is(
  (select target_type from public.learning_targets where slug = 'ctt-ingested-course'),
  'course',
  'the new target is stored with the declared type');

select throws_like(
  $$select public.ingest_curriculum_manifest('{
    "target": {"slug": "ctt-ingested-course", "title": "Ingested Course", "target_type": "certification"},
    "target_version": {"version_code": "V2"},
    "domains": []
  }'::jsonb)$$,
  'Manifest target.target_type "certification" does not match the stored type "course"%',
  'a later manifest cannot retype an existing target');

select * from finish();
rollback;
