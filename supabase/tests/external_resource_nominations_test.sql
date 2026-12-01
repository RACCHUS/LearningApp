-- pgTAP: learner suggestions for the outside-resource catalog (migration
-- 20261130030000, companion plan v1.0 §3.3). Only the learner's own resource
-- can be suggested, only four fields of it are copied, nothing is published,
-- and the moderator queue never shows who sent what.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(30);

insert into auth.users (id, email, is_anonymous) values
  ('5e400000-0000-4000-8000-000000000001', 'nom-a@example.invalid', false),
  ('5e400000-0000-4000-8000-000000000002', 'nom-b@example.invalid', false),
  ('5e400000-0000-4000-8000-000000000003', 'nom-mod@example.invalid', false),
  ('5e400000-0000-4000-8000-000000000004', 'nom-guest@example.invalid', true)
on conflict (id) do nothing;
insert into public.users (id) select id from auth.users where id::text like '5e400000-%' on conflict (id) do nothing;
insert into public.moderation_roles (user_id, role)
values ('5e400000-0000-4000-8000-000000000003', 'moderator') on conflict (user_id) do nothing;

-- A public goal, and a private goal owned by A.
insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('5e400000-0000-4000-8000-000000000a10', 'standardized_exam', 'Nomination Public Goal', 'test-nom-public', 'published', true, true);
insert into public.learning_targets (id, target_type, title, slug, created_by) values
  ('5e400000-0000-4000-8000-000000000a20', 'curriculum_standard', 'Nomination Private Goal', 'test-nom-private',
   '5e400000-0000-4000-8000-000000000001');

-- Resources: A has one with a link, one without, one on the private goal,
-- and six more with links. B and the guest each have the same link as A.
insert into public.learner_external_resources (id, user_id, target_id, title, kind, url, access) values
  ('5e400000-0000-4000-8000-0000000c0001', '5e400000-0000-4000-8000-000000000001', '5e400000-0000-4000-8000-000000000a10',
   'Algebra videos', 'video_series', 'https://example.org/algebra', 'free_no_login'),
  ('5e400000-0000-4000-8000-0000000c0002', '5e400000-0000-4000-8000-000000000001', '5e400000-0000-4000-8000-000000000a10',
   'My printed book', 'book', null, 'paid'),
  ('5e400000-0000-4000-8000-0000000c0003', '5e400000-0000-4000-8000-000000000001', '5e400000-0000-4000-8000-000000000a20',
   'Private goal course', 'course', 'https://example.org/private', null),
  ('5e400000-0000-4000-8000-0000000c0010', '5e400000-0000-4000-8000-000000000002', '5e400000-0000-4000-8000-000000000a10',
   'Same videos, my name for them', 'video', 'https://example.org/algebra', null),
  ('5e400000-0000-4000-8000-0000000c0020', '5e400000-0000-4000-8000-000000000004', '5e400000-0000-4000-8000-000000000a10',
   'Guest course', 'course', 'https://example.org/algebra', null);
insert into public.learner_external_resources (id, user_id, target_id, title, kind, url)
select ('5e400000-0000-4000-8000-0000000c01' || lpad(g::text, 2, '0'))::uuid, '5e400000-0000-4000-8000-000000000001',
       '5e400000-0000-4000-8000-000000000a10', 'Extra ' || g, 'article', 'https://example.org/extra/' || g
from generate_series(1, 6) g;
-- Things that must never travel with a suggestion.
insert into public.learner_resource_objectives (resource_id, user_id, objective_key, studied_at)
values ('5e400000-0000-4000-8000-0000000c0001', '5e400000-0000-4000-8000-000000000001', 'SECRET-OBJ', now());

-- Structure and privileges.
select ok((select relrowsecurity from pg_class where oid = 'public.external_resource_nominations'::regclass),
  'the table has RLS');
select ok(not has_table_privilege('anon', 'public.external_resource_nominations', 'select'), 'guests cannot read it');
select ok(not has_table_privilege('authenticated', 'public.external_resource_nominations', 'insert')
  and not has_table_privilege('authenticated', 'public.external_resource_nominations', 'update'),
  'no direct writes from browsers');
select ok(not has_function_privilege('anon', 'public.nominate_learner_resource(uuid)', 'execute'),
  'guests cannot suggest');
select ok(
  not exists (select 1 from information_schema.columns
               where table_schema = 'public' and table_name = 'external_resource_nominations'
                 and column_name in ('objective_keys', 'studied_at', 'sections', 'resource_id')),
  'a suggestion has no column for ticks, outline or studied marks, and no link back to the learner''s row');

-- The switch was seeded OFF and later activated (20261130040000), so the
-- test turns it off itself to prove the refusal.
update private.site_feature_controls set enabled = false
 where feature_key = 'content.resource_nominations';

set local role authenticated;
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000001', true);

-- Gate OFF.
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0001') $$,
  '42501', 'feature_disabled', 'suggesting is refused while the switch is off');

reset role;
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key in ('content.resource_nominations', 'content.learner_resources');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000001', true);

select lives_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0001') $$,
  'a learner suggests their own resource');
select results_eq(
  $$ select title, kind, url, access, status from public.external_resource_nominations $$,
  $$ values ('Algebra videos'::text, 'video_series'::text, 'https://example.org/algebra'::text,
             'free_no_login'::text, 'pending'::text) $$,
  'the name, kind, link and cost are copied from the learner''s own row');
select is(
  public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0001'),
  (select id from public.external_resource_nominations where url = 'https://example.org/algebra'
    and user_id = '5e400000-0000-4000-8000-000000000001'),
  'suggesting the same link again returns the same suggestion');
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0002') $$,
  'P0001', 'link_required', 'a resource without a link cannot be suggested');
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0003') $$,
  'P0001', 'goal_not_public', 'a resource on a private goal cannot be suggested');
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0010') $$,
  'P0002', 'resource_not_found', 'another learner''s resource cannot be suggested');

-- At most five pending suggestions per learner.
select lives_ok(
  $$ select public.nominate_learner_resource(('5e400000-0000-4000-8000-0000000c01' || lpad(g::text, 2, '0'))::uuid)
       from generate_series(1, 4) g $$,
  'four more make five pending');
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0105') $$,
  'P0001', 'nomination_limit', 'a sixth pending suggestion is refused');

-- A guest session has no account to answer for a suggestion.
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000004', true);
select throws_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0020') $$,
  '42501', 'account_required', 'a guest session cannot suggest');

-- B suggests the same link; each learner sees only their own.
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000002', true);
select lives_ok(
  $$ select public.nominate_learner_resource('5e400000-0000-4000-8000-0000000c0010') $$,
  'a second learner suggests the same link');
select is((select count(*)::int from public.external_resource_nominations), 1, 'a learner reads only their own suggestions');
select throws_ok($$ select * from public.list_resource_nominations() $$, '42501', null,
  'a learner cannot read the moderator queue');
select throws_ok(
  $$ select public.review_resource_nomination(
       (select id from public.external_resource_nominations limit 1), true) $$,
  '42501', null, 'a learner cannot accept their own suggestion');

-- The moderator queue.
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000003', true);
select is((select count(*)::int from public.list_resource_nominations()), 6, 'the moderator sees every pending suggestion');
select is(
  (select max(same_link_count) from public.list_resource_nominations() where url = 'https://example.org/algebra'),
  2, 'the queue counts how many learners sent the same link for the goal');
select ok(
  (select bool_and(to_jsonb(q)::text !~ '5e400000-0000-4000-8000-00000000000[1-4]'
                   and to_jsonb(q)::text !~* 'SECRET-OBJ')
     from public.list_resource_nominations() q),
  'the queue holds no learner id and nothing the learner ticked or studied');
select lives_ok(
  $$ select public.review_resource_nomination(
       (select id from public.list_resource_nominations() where title = 'Algebra videos'), true, '  Worth a record.  ') $$,
  'a moderator accepts a suggestion');
select throws_ok(
  $$ select public.review_resource_nomination(
       (select id from public.list_resource_nominations('accepted') limit 1), false) $$,
  'P0002', 'not_pending', 'a suggestion is decided once');
select results_eq(
  $$ select status, review_note from public.list_resource_nominations('accepted') $$,
  $$ values ('accepted'::text, 'Worth a record.'::text) $$,
  'the decision and the trimmed note are kept');

-- Accepting publishes nothing: no function turns a suggestion into anything
-- else, and no readiness, coverage or outcome function reads suggestions.
reset role;
select is_empty(
  $$ select p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname in ('public', 'private') and p.prosrc ilike '%external_resource_nominations%'
        and p.proname not in ('nominate_learner_resource', 'withdraw_resource_nomination',
                              'list_resource_nominations', 'review_resource_nomination') $$,
  'only the four suggestion functions mention the table');

-- The learner sees the decision, and can withdraw even with the gate off.
update private.site_feature_controls set enabled = false where feature_key = 'content.resource_nominations';
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000001', true);
select is(
  (select status from public.external_resource_nominations where title = 'Algebra videos'),
  'accepted', 'the learner can read the decision with the switch off');
select is(
  public.withdraw_resource_nomination((select id from public.external_resource_nominations where title = 'Extra 1')),
  true, 'the learner can withdraw a suggestion with the switch off');
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000002', true);
select is(
  public.withdraw_resource_nomination('00000000-0000-4000-8000-000000000000'), false,
  'withdrawing something that is not yours changes nothing');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e400000-0000-4000-8000-000000000003', true);
select is((select count(*)::int from public.list_resource_nominations()), 4,
  'the moderator can still clear the queue with the switch off');

select * from finish();
rollback;
