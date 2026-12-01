-- pgTAP: user_concept_state bands are derived by the server
-- (20261130050000, ingestion plan v1.2 IN-8).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(9);

insert into auth.users (id, email) values
  ('cb000000-0000-4000-8000-000000000001', 'bands@example.invalid')
on conflict (id) do nothing;
insert into public.users (id, email, display_name) values
  ('cb000000-0000-4000-8000-000000000001', 'bands@example.invalid', 'bands')
on conflict (id) do nothing;
insert into public.knowledge_concepts (id, slug, name) values
  ('cb100000-0000-4000-8000-000000000001', 'bands-concept-1', 'Bands concept 1'),
  ('cb100000-0000-4000-8000-000000000002', 'bands-concept-2', 'Bands concept 2')
on conflict (id) do nothing;

-- One correct answer: developing, low confidence.
insert into public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total)
values ('cb000000-0000-4000-8000-000000000001', 'cb100000-0000-4000-8000-000000000001', 1, 1, 1);
select is(
  (select retrieval_band from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000001'),
  'developing', 'one right answer is developing');
select is(
  (select confidence from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000001'),
  'low', 'one answer is low confidence');

-- Three of three right: well retained, medium confidence.
update public.user_concept_state set evidence_count = 3, weighted_correct = 3, weighted_total = 3
where concept_id = 'cb100000-0000-4000-8000-000000000001';
select is(
  (select retrieval_band from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000001'),
  'well_retained', 'three of three is well retained');
select is(
  (select confidence from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000001'),
  'medium', 'three answers is medium confidence');

-- Five of five right: well established, high confidence.
update public.user_concept_state set evidence_count = 5, weighted_correct = 5, weighted_total = 5
where concept_id = 'cb100000-0000-4000-8000-000000000001';
select is(
  (select retrieval_band from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000001'),
  'well_established', 'five of five is well established');

-- Mostly wrong: needs reinforcement.
insert into public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total)
values ('cb000000-0000-4000-8000-000000000001', 'cb100000-0000-4000-8000-000000000002', 4, 1, 4);
select is(
  (select retrieval_band from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000002'),
  'needs_reinforcement', 'one of four is needs reinforcement');

-- No evidence stays unassessed whatever is written.
update public.user_concept_state set evidence_count = 0, retrieval_band = 'well_established'
where concept_id = 'cb100000-0000-4000-8000-000000000002';
select is(
  (select retrieval_band from public.user_concept_state where concept_id = 'cb100000-0000-4000-8000-000000000002'),
  'unassessed', 'no evidence is unassessed');

-- Learners still cannot write the projection.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cb000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok(
  $$update public.user_concept_state set retrieval_band = 'well_established'
    where user_id = 'cb000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'a learner cannot write concept state');
reset role;

select ok(
  not has_function_privilege('authenticated', 'private.derive_concept_state_band()', 'execute'),
  'learners cannot call the trigger function');

select * from finish();
rollback;
