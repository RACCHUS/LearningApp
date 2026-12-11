-- Give the three FIO-13 courses a subject.
--
-- U.S. Citizenship Civics Test (2025 version), Credit Reports and Credit
-- Scores, and Everyday Health and Safety were published on 2026-12-11. A
-- manifest cannot name a subject, so they were stored without one, and the
-- Library's "Life Milestones" page did not list them. That page lists targets
-- whose field_id is one of its subjects (catalog_cluster_fields), so each
-- course gets the subject the page shows, not a narrower child subject:
-- civics under "Civic and Community Literacy", credit and health under
-- "Practical Life Skills".
--
-- Same rule as 20261211020000_course_subjects.sql: only field_id is set,
-- because learning_target_fields also feeds the "Career & Labor Pathways"
-- sheet. A course that is absent in an environment is not updated, and a
-- subject that is already set is kept. No schema, policy or grant changes.

update public.learning_targets t
   set field_id = f.id
  from (values
         ('us-citizenship-civics-test-2025', 'civic-and-community-literacy'),
         ('credit-reports-and-scores',       'practical-life-skills'),
         ('everyday-health-and-safety',      'practical-life-skills')
       ) as s(target_slug, field_slug)
  join public.fields f on f.slug = s.field_slug
 where t.slug = s.target_slug
   and t.created_by is null
   and t.field_id is null;

do $$
declare
  v_missing text;
begin
  select string_agg(slug, ', ' order by slug) into v_missing
    from public.learning_targets
   where slug in (
           'us-citizenship-civics-test-2025', 'credit-reports-and-scores',
           'everyday-health-and-safety')
     and created_by is null
     and field_id is null;
  if v_missing is not null then
    raise exception 'Still without a subject: %', v_missing;
  end if;
end;
$$;
