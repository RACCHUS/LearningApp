-- ============================================================================
-- Test Suite: course_subjects_test.sql
-- Migrations: 20261211020000_course_subjects.sql
--             20261211030000_powerpoint_course_subject.sql
--             20261212020000_google_sheets_course_subject.sql
--             20261213570000_fio13_course_subjects.sql
--             20261213620000_clep_mathematics_course_subject.sql
--   The published courses have a subject, so the Library's subject pages list
--   them. The courses themselves are ingested, not seeded, so a fresh database
--   holds none of them: the subjects they need are what can be checked here.
-- ============================================================================

begin;

create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(3);

select is(
  (select count(*)::int from public.learning_targets
    where slug in (
            'clep-college-algebra', 'open-openstax-college-algebra-1e',
            'open-openstax-prealgebra-1e', 'clep-introductory-psychology',
            'software-excel-fundamentals', 'software-word-fundamentals',
            'software-powerpoint-fundamentals', 'software-google-sheets-fundamentals',
            'us-citizenship-civics-test-2025', 'credit-reports-and-scores',
            'everyday-health-and-safety', 'clep-college-mathematics')
      and created_by is null
      and field_id is null),
  0,
  'no published course is left without a subject');

-- The subject page reads: area -> its fields -> targets with that field_id.
insert into public.learning_targets (slug, title, target_type, field_id, status, is_public)
select 'cs-' || f.slug, f.slug, 'course', f.id, 'published', true
  from public.fields f
 where f.slug in ('mathematics-statistics-series', 'psychology-discipline', 'computer-sciences',
                  'civic-and-community-literacy', 'practical-life-skills');

set local role anon;

select results_eq(
  $$select c.slug::text, t.slug::text
      from public.catalog_clusters c
      join public.catalog_cluster_fields cf on cf.cluster_id = c.id
      join public.learning_targets t on t.field_id = cf.field_id
     where c.is_active and t.status = 'published' and t.slug like 'cs-%'
     order by 1, 2$$,
  $$values ('cluster_life_milestones',   'cs-civic-and-community-literacy'),
           ('cluster_life_milestones',   'cs-practical-life-skills'),
           ('computing-tech',            'cs-computer-sciences'),
           ('math-stats-data',           'cs-mathematics-statistics-series'),
           ('social-sciences-education', 'cs-psychology-discipline')$$,
  'a guest finds a course with each of these subjects on the right subject page');

reset role;

select is(
  (select count(*)::int
     from public.learning_target_fields ltf
     join public.learning_targets t on t.id = ltf.target_id
    where t.slug in (
            'clep-college-algebra', 'open-openstax-college-algebra-1e',
            'open-openstax-prealgebra-1e', 'clep-introductory-psychology',
            'software-excel-fundamentals', 'software-word-fundamentals',
            'software-powerpoint-fundamentals', 'software-google-sheets-fundamentals',
            'us-citizenship-civics-test-2025', 'credit-reports-and-scores',
            'everyday-health-and-safety', 'clep-college-mathematics')),
  0,
  'the courses do not feed the career pathways sheet');

select * from finish();
rollback;
