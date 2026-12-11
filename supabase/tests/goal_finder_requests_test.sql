-- pgTAP: Ask us to add this (figure-it-out plan FIO-6, migration
-- 20261213540000, turned on by the owner in 20261213560000): the switch is
-- checked inside the request call, bypass attempts fail with it off, limits,
-- the owner's review list, report-back and linking what was made (§5.3).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(73);

select is(
  (select row(enabled, release_ready, kind, maturity)::text
     from private.site_feature_controls
    where feature_key = 'content.goal_finder_requests'),
  row(true, true, 'release', 'experimental')::text,
  'content.goal_finder_requests is on, release-ready and still Experimental (20261213560000)');
select is(
  (select count(*)::int from private.site_feature_change_audit
    where feature_key = 'content.goal_finder_requests' and next_enabled
      and actor_id is null and reason like '%20261213560000%'),
  1, 'turning it on left one audit row');
select is((get_site_feature_snapshot() -> 'content.goal_finder_requests' ->> 'enabled')::boolean, true,
  'the public snapshot reports it on');

insert into auth.users (id, email, is_anonymous) values
  ('f6000000-0000-4000-8000-000000000001', 'fio6-owner@example.invalid', false),
  ('f6000000-0000-4000-8000-000000000002', 'fio6-learner@example.invalid', false),
  ('f6000000-0000-4000-8000-000000000003', null, true),
  ('f6000000-0000-4000-8000-000000000004', 'fio6-other@example.invalid', false)
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('f6000000-0000-4000-8000-000000000001', 'fio6-owner@example.invalid'),
  ('f6000000-0000-4000-8000-000000000002', 'fio6-learner@example.invalid'),
  ('f6000000-0000-4000-8000-000000000004', 'fio6-other@example.invalid')
on conflict do nothing;
insert into public.moderation_roles (user_id, role) values ('f6000000-0000-4000-8000-000000000001', 'admin');

insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('f6000000-0000-4000-8000-000000000010', 'standardized_exam', 'Asked For Exam', 'f6-asked-for', 'published', true, true),
  ('f6000000-0000-4000-8000-000000000020', 'standardized_exam', 'Private Draft', 'f6-private', 'draft', false, false),
  ('f6000000-0000-4000-8000-000000000030', 'standardized_exam', 'Made For You', 'f6-made-for-you', 'published', true, true);

create function pg_temp.as_visitor() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"anon"}', true);
  select set_config('request.jwt.claim.sub', '', true);
$$;
create function pg_temp.as_user(p_id text, p_anonymous boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;
create function pg_temp.need(p_kind text, p_key text) returns private.goal_finder_needs language sql as $$
  select * from private.goal_finder_needs where need_kind = p_kind and need_key = p_key
$$;

-- As turned on by the migration, a visitor's request goes through.
select pg_temp.as_visitor();
set local role anon;
select is(public.ask_us_to_add_this('Switch check', 'search', null, 'search → switch check')->>'status', 'sent',
  'switch on (as migrated): a visitor''s request is accepted');
reset role;
select is((select count(*)::int from private.goal_finder_requests r
             join private.goal_finder_needs n on n.id = r.need_id
            where n.need_key = 'switch check' and r.reporter_kind = 'visitor' and r.reporter_id is null),
  1, 'and stored with the words only');
delete from private.goal_finder_needs where need_key = 'switch check';

-- Switch off: every way in is refused and nothing is stored or read.
update private.site_feature_controls set enabled = false
  where feature_key = 'content.goal_finder_requests';
select pg_temp.as_visitor();
set local role anon;
select throws_ok($$ select public.ask_us_to_add_this('dog grooming', 'search', null, 'search → dog grooming') $$,
  '42501', 'feature_disabled', 'switch off: a visitor''s request is refused');
select is(public.get_goal_finder_made_for('search', null, 'dog grooming'), '[]'::jsonb,
  'switch off: the made-for read is empty');
select throws_ok($$ insert into private.goal_finder_needs (need_kind, need_key, label, last_path) values ('search', 'x', 'x', 'x') $$,
  '42501', null, 'a visitor cannot write the review list directly');
select throws_ok($$ insert into private.goal_finder_requests (need_id, words, path, reporter_kind) values (gen_random_uuid(), 'x', 'x', 'visitor') $$,
  '42501', null, 'or a request');
reset role;
select pg_temp.as_user('f6000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select throws_ok($$ select public.ask_us_to_add_this('Registered Nurses', 'job', '29-1141.00', 'job → Registered Nurses') $$,
  '42501', 'feature_disabled', 'switch off: a signed-in learner''s request is refused');
select is(public.get_my_goal_finder_requests(), '[]'::jsonb, 'switch off: Things you asked for is empty');
select throws_ok($$ select count(*) from private.goal_finder_requests $$,
  '42501', null, 'a learner cannot read requests');
select throws_ok($$ update private.goal_finder_needs set status = 'made' $$,
  '42501', null, 'or mark a need made');
select throws_ok($$ insert into private.goal_finder_need_links (need_id, link_kind, link_ref) values (gen_random_uuid(), 'resource', 'x') $$,
  '42501', null, 'or link something');
select throws_ok($$ select public.get_goal_finder_request_review() $$,
  '42501', 'Administrator authorization required', 'a learner cannot open the review list');
select throws_ok($$ select private.goal_finder_need_key('search', null, 'x') $$,
  '42501', null, 'the private helpers are closed to learners');
reset role;
select is((select count(*)::int from private.goal_finder_requests), 0, 'switch off: no request was stored');
select is((select count(*)::int from private.goal_finder_needs), 0, 'and no need');

-- Zero-cost OFF path: the gate is the first statement, before any read.
select ok(
  position('site_feature_enabled(''content.goal_finder_requests'')' in pg_get_functiondef('public.ask_us_to_add_this(text,text,text,text)'::regprocedure))
  < position('private.goal_finder' in pg_get_functiondef('public.ask_us_to_add_this(text,text,text,text)'::regprocedure)),
  'the request call checks the switch before it touches a table');
select ok(
  position('site_feature_enabled(''content.goal_finder_requests'')' in pg_get_functiondef('public.get_goal_finder_made_for(text,text,text)'::regprocedure))
  < position('private.goal_finder_needs' in pg_get_functiondef('public.get_goal_finder_made_for(text,text,text)'::regprocedure)),
  'so does the made-for read');
select ok(
  position('site_feature_enabled(''content.goal_finder_requests'')' in pg_get_functiondef('public.get_my_goal_finder_requests()'::regprocedure))
  < position('private.goal_finder_requests' in pg_get_functiondef('public.get_my_goal_finder_requests()'::regprocedure)),
  'and Things you asked for');

-- Who may call what.
select ok(has_function_privilege('anon', 'public.ask_us_to_add_this(text,text,text,text)', 'execute'),
  'visitors may ask');
select ok(not has_function_privilege('anon', 'public.get_goal_finder_request_review()', 'execute'),
  'visitors cannot call the review list');
select ok(not has_function_privilege('anon', 'public.link_goal_finder_need(uuid,text,text)', 'execute'),
  'or link');
select ok(not has_table_privilege('authenticated', 'private.goal_finder_needs', 'select'),
  'learners have no table rights on needs');
select ok(not has_table_privilege('anon', 'private.goal_finder_need_links', 'select'),
  'or links');

update private.site_feature_controls set enabled = true, release_ready = true
  where feature_key = 'content.goal_finder_requests';

-- A visitor: words and path only, nothing about who they are.
select pg_temp.as_visitor();
set local role anon;
select is(public.ask_us_to_add_this('  Dog   grooming ', 'search', null, 'search → dog grooming')->>'status', 'sent',
  'a visitor can ask for search words');
select throws_ok($$ select public.ask_us_to_add_this('see https://example.org', 'search', null, 'search') $$,
  '22023', 'words_not_link', 'a pasted link is refused');
select throws_ok($$ select public.ask_us_to_add_this('www.example.org', 'search', null, 'search') $$,
  '22023', 'words_not_link', 'with or without the scheme');
select throws_ok($$ select public.ask_us_to_add_this(repeat('x', 121), 'search', null, 'search') $$,
  '22023', 'words_length', 'words are at most 120 characters');
select throws_ok($$ select public.ask_us_to_add_this('   ', 'search', null, 'search') $$,
  '22023', 'words_length', 'and not empty');
select throws_ok($$ select public.ask_us_to_add_this('x', 'search', null, repeat('p', 201)) $$,
  '22023', 'bad_path', 'the path is at most 200 characters');
select throws_ok($$ select public.ask_us_to_add_this('Nurse', 'job', 'nurse', 'job') $$,
  '22023', 'unknown_need', 'a job needs a job code');
select throws_ok($$ select public.ask_us_to_add_this('Private', 'goal', 'f6000000-0000-4000-8000-000000000020', 'goal') $$,
  '22023', 'unknown_need', 'a private goal cannot be asked for');
select throws_ok($$ select public.ask_us_to_add_this('x', 'lesson', 'x', 'x') $$,
  '22023', 'unknown_need', 'an unknown kind is refused');
reset role;

-- A guest: counted per account; no report-back.
select pg_temp.as_user('f6000000-0000-4000-8000-000000000003', true);
set local role authenticated;
select is(public.ask_us_to_add_this('dog grooming', 'search', null, 'search → dog grooming')->>'status', 'sent',
  'a guest can ask');
select is(public.ask_us_to_add_this('Dog Grooming', 'search', null, 'search → dog grooming')->>'status', 'already_sent',
  'the same guest asking again for the same open need is thanked, not counted');
select is(public.get_my_goal_finder_requests(), '[]'::jsonb, 'guests get no report-back list');
reset role;

-- A signed-in learner.
select pg_temp.as_user('f6000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select is(public.ask_us_to_add_this('Registered Nurses', 'job', '29-1141.00', 'job → Registered Nurses → study for the exam')->>'status', 'sent',
  'a signed-in learner can ask from a job');
select is(public.ask_us_to_add_this('Asked For Exam', 'goal', 'F6000000-0000-4000-8000-000000000010', 'goal → Asked For Exam')->>'status', 'sent',
  'and from a public goal with no lessons');
select is(public.ask_us_to_add_this('Cooking and baking', 'answer', 'cooking,baking', 'Something for everyday life → Cooking and baking')->>'status', 'sent',
  'and from the question map''s answers');
reset role;
select pg_temp.as_user('f6000000-0000-4000-8000-000000000004', false);
set local role authenticated;
select is(public.ask_us_to_add_this('Registered nurses', 'job', '29-1141', 'job → Registered Nurses') ->>'status', 'sent',
  'another learner asks for the same job from its SOC code');
select is(public.ask_us_to_add_this('Baking and cooking', 'answer', 'baking,cooking', 'Something for everyday life') ->>'status', 'sent',
  'and the same answers in another order');
reset role;

select is((pg_temp.need('search', 'dog grooming')).request_count, 2, 'one search need, counted for the visitor and the guest');
select is((pg_temp.need('job', '29-1141')).request_count, 2, 'O*NET and SOC codes are one job');
select is((pg_temp.need('answer', 'baking,cooking')).request_count, 2, 'tile ids are one need in any order');
select is((pg_temp.need('goal', 'f6000000-0000-4000-8000-000000000010')).label, 'Asked For Exam', 'the goal need keeps its words');
select is((select words from private.goal_finder_requests where reporter_kind = 'visitor'), 'Dog grooming',
  'words are stored trimmed, spaces collapsed');
select is((select count(*)::int from private.goal_finder_requests where reporter_kind = 'visitor' and reporter_id is not null),
  0, 'nothing identifies a visitor');

-- The owner's review list and the priority-score feed: counts, never who.
-- (Need ids are stashed in settings: the owner's role cannot read the table.)
select set_config('fio6.search', (pg_temp.need('search', 'dog grooming')).id::text, true);
select set_config('fio6.job', (pg_temp.need('job', '29-1141')).id::text, true);
select set_config('fio6.goal', (pg_temp.need('goal', 'f6000000-0000-4000-8000-000000000010')).id::text, true);
select pg_temp.as_user('f6000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select ok(public.get_goal_finder_request_review() @>
  '[{"need_kind": "search", "need_key": "dog grooming", "request_count": 2, "accounts": 1, "visitor_requests": 1, "last_30_days": 2, "status": "open"}]'::jsonb,
  'the owner sees the search need with its counts');
select ok(public.get_goal_finder_request_review() @>
  '[{"need_kind": "job", "need_key": "29-1141", "accounts": 2, "paths": ["job → Registered Nurses", "job → Registered Nurses → study for the exam"]}]'::jsonb,
  'and the paths people came from');
select ok(public.get_goal_finder_request_review()::text !~ 'f6000000-0000-4000-8000-00000000000[234]',
  'without any account id');
select throws_ok($$ select public.decide_goal_finder_need(current_setting('fio6.search')::uuid, 'made') $$,
  '22023', 'unknown_status', '"made" only comes from linking');
select lives_ok($$ select public.decide_goal_finder_need(current_setting('fio6.goal')::uuid, 'planned') $$,
  'the owner can mark a need planned');
select throws_ok($$ select public.link_goal_finder_need(current_setting('fio6.job')::uuid, 'goal', 'f6000000-0000-4000-8000-000000000020') $$,
  '22023', 'unknown_link', 'a private goal cannot be linked');
select throws_ok($$ select public.link_goal_finder_need(current_setting('fio6.job')::uuid, 'resource', 'Not A Slug') $$,
  '22023', 'unknown_link', 'a catalog record id is a slug');
select lives_ok($$ select public.link_goal_finder_need(current_setting('fio6.job')::uuid, 'goal', 'f6000000-0000-4000-8000-000000000030') $$,
  'the owner links a goal made for the job');
select lives_ok($$ select public.link_goal_finder_need(current_setting('fio6.job')::uuid, 'resource', 'openstax-college-algebra') $$,
  'and a catalog outside resource');
reset role;
select is((pg_temp.need('job', '29-1141')).status, 'made', 'linking marks the need made');

-- Report-back and §5.3: the next person finds it.
select pg_temp.as_user('f6000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select ok(public.get_my_goal_finder_requests() @>
  '[{"words": "Registered Nurses", "outcome": "made", "made": [{"kind": "goal", "ref": "f6000000-0000-4000-8000-000000000030", "title": "Made For You"}]}]'::jsonb,
  'the learner sees what was made for their request');
select ok(public.get_my_goal_finder_requests() @> '[{"words": "Asked For Exam", "outcome": "planned"}]'::jsonb,
  'and that another is planned');
select ok(public.get_my_goal_finder_requests() @> '[{"words": "Cooking and baking", "outcome": "open"}]'::jsonb,
  'and that one is waiting');
select is(jsonb_array_length(public.get_my_goal_finder_requests()), 3, 'only their own requests');
select is(public.ask_us_to_add_this('Registered Nurses', 'job', '29-1141.00', 'job → Registered Nurses')->>'status', 'sent',
  'asking again once it is made counts as a new request');
reset role;
select pg_temp.as_visitor();
set local role anon;
select is(jsonb_array_length(public.get_goal_finder_made_for('job', '29-1141.00')), 2,
  'a visitor on the job page sees both things made for it');
select is(public.get_goal_finder_made_for('search', null, 'dog grooming'), '[]'::jsonb,
  'an open need shows nothing');
reset role;
-- (Goal-edit triggers are skipped: this only stands in for a goal taken down.)
set local session_replication_role = replica;
update public.learning_targets set is_public = false where id = 'f6000000-0000-4000-8000-000000000030';
set local session_replication_role = origin;
select is(public.get_goal_finder_made_for('job', '29-1141')->0->>'kind', 'resource',
  'a goal that is no longer public drops out of the list');

-- Limits.
select pg_temp.as_user('f6000000-0000-4000-8000-000000000004', false);
set local role authenticated;
select is((select count(*)::int from generate_series(1, 8) n
            where public.ask_us_to_add_this('thing ' || n, 'search', null, 'search')->>'status' = 'sent'),
  8, 'ten requests a day per account are accepted');
select throws_ok($$ select public.ask_us_to_add_this('one too many', 'search', null, 'search') $$,
  '54000', 'rate_limited', 'the eleventh is refused');
reset role;
insert into private.goal_finder_requests (need_id, words, path, reporter_kind, created_at)
select (pg_temp.need('search', 'dog grooming')).id, 'filler', 'search', 'visitor', now() - interval '1 hour'
  from generate_series(1, 49);
select pg_temp.as_visitor();
set local role anon;
select throws_ok($$ select public.ask_us_to_add_this('visitor fifty one', 'search', null, 'search') $$,
  '54000', 'rate_limited', 'visitors share a cap of 50 a day');
reset role;

-- Turned off again: nothing more is accepted, and nothing was lost.
update private.site_feature_controls set enabled = false where feature_key = 'content.goal_finder_requests';
select pg_temp.as_visitor();
set local role anon;
select throws_ok($$ select public.ask_us_to_add_this('later', 'search', null, 'search') $$,
  '42501', 'feature_disabled', 'switched off again, requests are refused');
reset role;
select pg_temp.as_user('f6000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select ok(jsonb_array_length(public.get_goal_finder_request_review()) >= 4,
  'the review list still works with the switch off');
reset role;

-- Deleting an account deletes its requests.
delete from auth.users where id = 'f6000000-0000-4000-8000-000000000002';
select is((select count(*)::int from private.goal_finder_requests where reporter_id = 'f6000000-0000-4000-8000-000000000002'),
  0, 'deleting the account deletes its requests');

select * from finish();
rollback;
