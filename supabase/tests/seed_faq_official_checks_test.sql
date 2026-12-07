-- pgTAP: built-in FAQ answers checked against the official text
-- (migration 20261213090000_seed_faq_official_checks.sql).
-- The seed function now carries the corrected answers, and a rerun brings an
-- old answer up to date in place instead of keeping it.

begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(8);

insert into auth.users (id, email) values
  ('5eed0fa0-0000-4000-8000-000000000001', 'faq-admin@example.invalid')
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('5eed0fa0-0000-4000-8000-000000000001', 'faq-admin@example.invalid')
on conflict (id) do nothing;
insert into public.moderation_roles (user_id, role, granted_by)
values ('5eed0fa0-0000-4000-8000-000000000001', 'admin', '5eed0fa0-0000-4000-8000-000000000001')
on conflict (user_id) do update set role = 'admin';

delete from public.community_answers where is_seeded = true;
delete from public.community_questions where is_seeded = true;

select is(
  public.seed_pilot_community_faqs('5eed0fa0-0000-4000-8000-000000000001'::uuid),
  18,
  'The seed function publishes the 18 pilot FAQs'
);

select is(
  (select count(*)::integer
     from public.community_answers
    where is_seeded and is_accepted
      and body_markdown like '%Checked against the official text on 6 December 2026 by an AI assistant.%'),
  12,
  'The 12 regulated pilot answers (007-018) say when and by whom they were checked'
);

select is(
  (select count(*)::integer
     from public.community_answers
    where is_seeded
      and (body_markdown like '%61G5-20.002%'
           or body_markdown like '%Hydrogen Sulfide < 10 ppm%'
           or body_markdown like '%emergency telephone number%'
           or body_markdown like '%12 hours per calendar year%')),
  0,
  'None of the corrected wrong statements is seeded any more'
);

select ok(
  (select a.body_markdown like '%Rule 61G5-32.001%2 hours state and federal laws and rules%'
     from public.community_answers a
     join public.community_questions q on q.id = a.question_id
    where q.seed_key = 'seed-faq-013' and a.is_accepted),
  'The cosmetology answer follows Rule 61G5-32.001'
);

select ok(
  (select a.body_markdown like '%NIOSH Hierarchy of Controls (CDC/NIOSH). Checked against the official text%'
     from public.community_answers a
     join public.community_questions q on q.id = a.question_id
    where q.seed_key = 'seed-faq-007' and a.is_accepted),
  'A confirmed answer keeps its text and names what it was checked against'
);

-- An answer left with old text is corrected in place when the seed runs again.
update public.community_answers a
   set body_markdown = 'Old answer. Source: OSHA Standard 29 CFR 1910.22. Verified October 2026.'
  from public.community_questions q
 where q.id = a.question_id and q.seed_key = 'seed-faq-011' and a.is_accepted;

select is(
  public.seed_pilot_community_faqs('5eed0fa0-0000-4000-8000-000000000001'::uuid),
  0,
  'A second run adds no new questions'
);

select ok(
  (select a.body_markdown like '%dry standing places such as false floors, platforms and mats%'
     from public.community_answers a
     join public.community_questions q on q.id = a.question_id
    where q.seed_key = 'seed-faq-011' and a.is_accepted),
  'A stale seeded answer is brought up to the checked text'
);

select is(
  (select count(*)::integer from public.community_questions where is_seeded),
  18,
  'No duplicate questions are created'
);

select * from finish();
rollback;
