-- Give the six published courses a subject.
--
-- Found 2026-12-03: the Library's subject pages list targets by
-- learning_targets.field_id (or learning_target_fields). A manifest cannot
-- name a subject, so every ingested course was stored without one, and
-- "Mathematics, Statistics & Data" said "Nothing to study in this area yet"
-- while three algebra and prealgebra courses were live.
--
-- Only field_id is set, as for programming-fundamentals. learning_target_fields
-- also feeds the "Career & Labor Pathways" sheet, which would then list
-- actuaries for Prealgebra and software developers for Word.
--
-- A slug that is absent in an environment is simply not updated, and a target
-- that already has a subject keeps it. No schema, policy or grant changes.

update public.learning_targets t
   set field_id = f.id
  from (values
         ('clep-college-algebra',             'mathematics-statistics-series'),
         ('open-openstax-college-algebra-1e', 'mathematics-statistics-series'),
         ('open-openstax-prealgebra-1e',      'mathematics-statistics-series'),
         ('clep-introductory-psychology',     'psychology-discipline'),
         ('software-excel-fundamentals',      'computer-sciences'),
         ('software-word-fundamentals',       'computer-sciences')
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
           'clep-college-algebra', 'open-openstax-college-algebra-1e',
           'open-openstax-prealgebra-1e', 'clep-introductory-psychology',
           'software-excel-fundamentals', 'software-word-fundamentals')
     and created_by is null
     and field_id is null;
  if v_missing is not null then
    raise exception 'Still without a subject: %', v_missing;
  end if;
end;
$$;
