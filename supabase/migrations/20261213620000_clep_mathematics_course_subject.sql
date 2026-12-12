-- Give the CLEP College Mathematics course its subject.
--
-- The course (content/clep_college_mathematics.yaml, built with the Claude content
-- builder) is ingested, not seeded, and a manifest cannot name a subject, so it
-- would be stored without one and the Library's "Mathematics & Statistics" page
-- would not list it. Same rule as 20261211020000_course_subjects.sql: only
-- field_id is set, because learning_target_fields also feeds the "Career & Labor
-- Pathways" sheet.
--
-- The course was loaded into production on 2026-12-12 (controlled-curriculum-
-- ingestion run 48934471738), before this migration, because run earlier this
-- update finds no course and does nothing. If the course is absent in an
-- environment nothing is updated, and a subject that is already set is kept.
-- No schema, policy or grant changes.

update public.learning_targets t
   set field_id = f.id
  from public.fields f
 where f.slug = 'mathematics-statistics-series'
   and t.slug = 'clep-college-mathematics'
   and t.created_by is null
   and t.field_id is null;

do $$
begin
  if exists (
    select 1
      from public.learning_targets
     where slug = 'clep-college-mathematics'
       and created_by is null
       and field_id is null
  ) then
    raise exception 'Still without a subject: clep-college-mathematics';
  end if;
end;
$$;
