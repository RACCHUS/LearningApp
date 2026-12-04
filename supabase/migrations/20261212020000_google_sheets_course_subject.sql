-- Give the Google Sheets Fundamentals course its subject.
--
-- The course was published on 2026-12-04. A manifest cannot name a subject, so
-- the course was stored without one and the Library's "Computing & Information
-- Technology" page does not list it. Same rule as 20261211020000_course_subjects.sql:
-- only field_id is set, because learning_target_fields also feeds the
-- "Career & Labor Pathways" sheet.
--
-- If the course is absent in an environment nothing is updated, and a subject
-- that is already set is kept. No schema, policy or grant changes.

update public.learning_targets t
   set field_id = f.id
  from public.fields f
 where f.slug = 'computer-sciences'
   and t.slug = 'software-google-sheets-fundamentals'
   and t.created_by is null
   and t.field_id is null;

do $$
begin
  if exists (
    select 1
      from public.learning_targets
     where slug = 'software-google-sheets-fundamentals'
       and created_by is null
       and field_id is null
  ) then
    raise exception 'Still without a subject: software-google-sheets-fundamentals';
  end if;
end;
$$;
