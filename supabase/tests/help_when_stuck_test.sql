-- pgTAP: Phase 6, help when stuck (migration 20261213160000).
-- Both switches seeded OFF; a hinted answer is graded as usual but is never
-- logged as a first answer, and no later answer to that question is either.
-- Fictional fixtures, rolled back.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(22);

-- 0. Turned on by 20261213190000; set back to the seeded state for the checks below.
select is((select count(*)::int from private.site_feature_controls
            where feature_key in ('learning.hints', 'learning.return_catch_up') and enabled and release_ready), 2,
  'Turned on in production by migration 20261213190000');
select is((select count(*)::int from private.site_feature_change_audit
            where feature_key in ('learning.hints', 'learning.return_catch_up') and reason like '%migration 20261213190000%'), 2,
  'Turning them on was recorded once each');
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key in ('learning.hints', 'learning.return_catch_up');

-- 1. Switches --------------------------------------------------------------------
select is((select enabled or release_ready from private.site_feature_controls
            where feature_key = 'learning.hints'), false, 'learning.hints is seeded OFF');
select is((select enabled or release_ready from private.site_feature_controls
            where feature_key = 'learning.return_catch_up'), false, 'learning.return_catch_up is seeded OFF');
select is((get_site_feature_snapshot() -> 'learning.hints' ->> 'enabled')::boolean, false,
  'the public snapshot reports learning.hints off');
select is((get_site_feature_snapshot() -> 'learning.return_catch_up' ->> 'enabled')::boolean, false,
  'the public snapshot reports learning.return_catch_up off');

-- Fixtures: learners 1-3 consent, learner 4 does not.
insert into analytics.product_release_gate (id, approved_policy_version, policy_approved_at, collection_enabled, reviewed_by)
values (1, 'pgtap-fixture', now(), true, 'pgtap fixture')
on conflict (id) do update set approved_policy_version = 'pgtap-fixture', policy_approved_at = now(),
  collection_enabled = true, reviewed_by = 'pgtap fixture';
insert into auth.users (id, email, is_anonymous, raw_app_meta_data)
select ('d6600000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid, 'hint-' || g || '@example.invalid',
       false, '{"product_analytics_eligible": "true"}'::jsonb
from generate_series(1, 4) g
on conflict (id) do nothing;
insert into public.users (id, email)
select id, email from auth.users where email like 'hint-%@example.invalid' on conflict do nothing;
insert into analytics.product_consents (user_id, consented)
select ('d6600000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid, true from generate_series(1, 3) g;

insert into public.lessons (id, title, visibility)
values ('d6600000-0000-4000-8000-000000000051', 'Hint lesson', 'public');
insert into public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec, explanation) values
  ('d6600000-0000-4000-8000-000000000061', 'd6600000-0000-4000-8000-000000000051', 'single_choice', 'Pick A',
   '{"options": ["A", "B", "C", "D"]}'::jsonb, '{"correct_index": 0}'::jsonb, 'A is right.'),
  ('d6600000-0000-4000-8000-000000000062', 'd6600000-0000-4000-8000-000000000051', 'single_choice', 'Pick B',
   '{"options": ["A", "B", "C", "D"]}'::jsonb, '{"correct_index": 1}'::jsonb, 'B is right.');

create function pg_temp.grade_as(p_user text, p_item text, p_choice int, p_hinted boolean) returns jsonb
language plpgsql as $$
declare v jsonb;
begin
  set local role authenticated;
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  v := public.grade_and_record_assessment_items(jsonb_build_array(
         jsonb_build_object('item_id', 'd6600000-0000-4000-8000-0000000000' || p_item, 'response', p_choice)
         || case when p_hinted then '{"hinted": true}'::jsonb else '{}'::jsonb end));
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $$;
create function pg_temp.logged(p_user int, p_item text) returns int language sql as $$
  select count(*)::int from private.item_response_log
  where user_id = ('d6600000-0000-4000-8000-' || lpad(p_user::text, 12, '0'))::uuid
    and item_id = ('d6600000-0000-4000-8000-0000000000' || p_item)::uuid;
$$;
create function pg_temp.marked(p_user int, p_item text) returns int language sql as $$
  select count(*)::int from private.item_hint_marks
  where user_id = ('d6600000-0000-4000-8000-' || lpad(p_user::text, 12, '0'))::uuid
    and item_id = ('d6600000-0000-4000-8000-0000000000' || p_item)::uuid;
$$;

-- 2. Grading is the same with or without a hint -----------------------------------
select is(pg_temp.grade_as('d6600000-0000-4000-8000-000000000001', '61', 0, true) - 0,
          pg_temp.grade_as('d6600000-0000-4000-8000-000000000004', '61', 0, false) - 0,
  'a hinted answer is graded exactly like an unhinted one');
select is(pg_temp.grade_as('d6600000-0000-4000-8000-000000000001', '61', 1, true)->0->>'is_correct', 'false',
  'a wrong hinted answer is still wrong');

-- 3. The first-answer log -----------------------------------------------------------
select is(pg_temp.logged(1, '61'), 0, 'a hinted answer is not logged as a first answer');
select is(pg_temp.marked(1, '61'), 1, 'it leaves one hint mark');
select pg_temp.grade_as('d6600000-0000-4000-8000-000000000001', '61', 0, false);
select is(pg_temp.logged(1, '61'), 0, 'a later answer without a hint is not a first answer either');
select pg_temp.grade_as('d6600000-0000-4000-8000-000000000001', '62', 1, false);
select is(pg_temp.logged(1, '62'), 1, 'an answer to another question without a hint is logged as before');
select pg_temp.grade_as('d6600000-0000-4000-8000-000000000001', '62', 0, true);
select is((select score from private.item_response_log
           where user_id = 'd6600000-0000-4000-8000-000000000001'
             and item_id = 'd6600000-0000-4000-8000-000000000062'), 1::numeric,
  'a hint opened after a logged first answer does not change it');
select is(pg_temp.logged(4, '61') + pg_temp.marked(4, '61'), 0,
  'nothing is kept for a learner who did not opt in');

-- 4. Export, privacy, opt-out --------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"d6600000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select is(jsonb_array_length(public.export_my_hint_marks()), 2, 'learners can export their own hint marks');
select is(public.export_my_hint_marks()->0->>'question_id', 'd6600000-0000-4000-8000-000000000061',
  'each mark names the question');
select set_config('request.jwt.claims',
  '{"sub":"d6600000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select is(jsonb_array_length(public.export_my_hint_marks()), 0, 'and nobody else''s');
reset role;
select set_config('request.jwt.claims', '', true);

set local role anon;
select throws_ok('select public.export_my_hint_marks()', '42501', null, 'guests cannot call the export');
reset role;

select ok(not has_table_privilege('authenticated', 'private.item_hint_marks', 'select')
          and not has_table_privilege('anon', 'private.item_hint_marks', 'select'),
  'learners and guests cannot read hint marks');
select ok(not has_function_privilege('anon', 'public.export_my_hint_marks()', 'execute'),
  'the export is for signed-in learners only');

update analytics.product_consents set consented = false
 where user_id = 'd6600000-0000-4000-8000-000000000001';
select is(pg_temp.marked(1, '61') + pg_temp.marked(1, '62'), 0, 'opting out deletes hint marks');

-- Hidden keys stay hidden: the hint flag reveals nothing for an invisible item.
insert into public.lessons (id, title, visibility, user_id)
values ('d6600000-0000-4000-8000-000000000052', 'Private lesson', 'private',
        'd6600000-0000-4000-8000-000000000003');
insert into public.assessment_items (id, lesson_id, interaction_type, prompt, response_spec, scoring_spec) values
  ('d6600000-0000-4000-8000-000000000063', 'd6600000-0000-4000-8000-000000000052', 'single_choice', 'Hidden',
   '{"options": ["A", "B"]}'::jsonb, '{"correct_index": 1}'::jsonb);
select ok(pg_temp.grade_as('d6600000-0000-4000-8000-000000000002', '63', 1, true)->0->'scoring_spec' is null,
  'a hinted answer to an item the learner cannot see reveals no key');

select * from finish();
rollback;
