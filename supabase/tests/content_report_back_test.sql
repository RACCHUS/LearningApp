-- pgTAP: telling reporters what happened (freshness FR-6, migration 20261213200000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(29);

insert into auth.users (id, email, is_anonymous) values
  ('cf000000-0000-4000-8000-000000000001', 'fr6-owner@example.invalid', false),
  ('cf000000-0000-4000-8000-000000000002', 'fr6-learner@example.invalid', false),
  ('cf000000-0000-4000-8000-000000000003', null, true)
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('cf000000-0000-4000-8000-000000000001', 'fr6-owner@example.invalid'),
  ('cf000000-0000-4000-8000-000000000002', 'fr6-learner@example.invalid')
on conflict do nothing;
insert into public.moderation_roles (user_id, role) values ('cf000000-0000-4000-8000-000000000001', 'admin');

insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('cf000000-0000-4000-8000-000000000010', 'standardized_exam', 'Report Back Exam', 'cf-report-back-exam', 'published', true, true),
  ('cf000000-0000-4000-8000-000000000020', 'standardized_exam', 'Second Exam', 'cf-second-exam', 'published', true, true);
insert into public.target_versions (id, target_id, version_code, status) values
  ('cf000000-0000-4000-8000-000000000011', 'cf000000-0000-4000-8000-000000000010', 'E1', 'draft'),
  ('cf000000-0000-4000-8000-000000000021', 'cf000000-0000-4000-8000-000000000020', 'S1', 'draft');
update public.target_versions set status = 'review_ready'
  where id in ('cf000000-0000-4000-8000-000000000011', 'cf000000-0000-4000-8000-000000000021');
update public.target_versions set status = 'published'
  where id in ('cf000000-0000-4000-8000-000000000011', 'cf000000-0000-4000-8000-000000000021');
update private.site_feature_controls set enabled = true, release_ready = true
  where feature_key = 'content.freshness_reports';

create function pg_temp.as_visitor() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"anon"}', true);
  select set_config('request.jwt.claim.sub', '', true);
$$;
create function pg_temp.as_user(p_id text, p_anonymous boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;
create function pg_temp.src() returns jsonb language sql as $$
  select '[{"title":"Exam board page","url":"https://example.org/exam"}]'::jsonb
$$;

select ok(has_function_privilege('anon', 'public.get_my_content_reports(uuid[])', 'execute'),
  'visitors with no account can ask about their reports');
select ok(has_function_privilege('authenticated', 'public.get_my_content_reports(uuid[])', 'execute'),
  'guests and signed-in learners can too');

-- Sending returns the report's id.
select pg_temp.as_visitor();
set local role anon;
select set_config('fr6.visitor', (public.report_content_out_of_date(
  'target_version', 'cf000000-0000-4000-8000-000000000011', 'source_differs')->>'report_id'), true);
select set_config('fr6.visitor2', (public.report_content_out_of_date(
  'target_version', 'cf000000-0000-4000-8000-000000000021', 'link_broken')->>'report_id'), true);
reset role;
select isnt(current_setting('fr6.visitor')::uuid, null, 'a visitor gets the id of their report');

select pg_temp.as_user('cf000000-0000-4000-8000-000000000003', true);
set local role authenticated;
select set_config('fr6.guest', (public.report_content_out_of_date(
  'seed_faq', 'seed-faq-013', 'screen_changed')->>'report_id'), true);
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select set_config('fr6.learner', (public.report_content_out_of_date(
  'target_version', 'cf000000-0000-4000-8000-000000000011', 'other', 'The pass mark changed.',
  'https://example.org/news')->>'report_id'), true);
select is((public.report_content_out_of_date('target_version', 'cf000000-0000-4000-8000-000000000011', 'other')->>'report_id')::uuid,
  current_setting('fr6.learner')::uuid, 'reporting again the same day returns the same report');
reset role;

-- A visitor reads by the ids their device kept, and only those.
select pg_temp.as_visitor();
set local role anon;
select is(public.get_my_content_reports(null), '[]'::jsonb, 'a visitor with no ids gets nothing');
select is(jsonb_array_length(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])), 1,
  'a visitor sees the report whose id they kept');
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,outcome}', 'waiting',
  'before anyone looks, it is waiting');
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,label}',
  'Report Back Exam (E1)', 'it names what was reported');
select is(jsonb_array_length(public.get_my_content_reports(array[
    current_setting('fr6.guest')::uuid, current_setting('fr6.learner')::uuid])), 0,
  'an account''s report cannot be read by id');
select throws_ok($$ select public.get_my_content_reports(array_fill(gen_random_uuid(), array[51])) $$,
  '22023', 'too_many_ids', 'at most 50 ids per read');
reset role;

-- Accounts read their own by account.
select pg_temp.as_user('cf000000-0000-4000-8000-000000000003', true);
set local role authenticated;
select is(jsonb_array_length(public.get_my_content_reports()), 1, 'a guest sees their own report');
select is(public.get_my_content_reports()#>>'{0,item_key}', 'seed-faq-013', 'the guest''s report is the FAQ one');
select isnt(public.get_my_content_reports()#>>'{0,label}', null, 'a built-in FAQ answer has a name');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select is(jsonb_array_length(public.get_my_content_reports()), 1, 'a learner sees only their own report');
select ok(not (public.get_my_content_reports()->0) ? 'note', 'notes are not sent back');
select ok(not (public.get_my_content_reports()->0) ? 'link', 'links are not sent back');
reset role;

-- A check before the report does not count; a check after it does.
select public.record_content_check('target_version', 'cf000000-0000-4000-8000-000000000021', 'ai', 'AI assistant (pgTAP)',
  'Opened the exam board page; it did not load', pg_temp.src(), 'could_not_confirm',
  p_checked_at => now() - interval '1 day', p_volatility_class => 'V2');
select pg_temp.as_visitor();
set local role anon;
select is(public.get_my_content_reports(array[current_setting('fr6.visitor2')::uuid])#>>'{0,outcome}', 'waiting',
  'a check from before the report is not an answer to it');
reset role;

select public.record_content_check('target_version', 'cf000000-0000-4000-8000-000000000011', 'ai', 'AI assistant (pgTAP)',
  'Compared the outline with the exam board page', pg_temp.src(), 'confirmed', p_volatility_class => 'V2');
select pg_temp.as_visitor();
set local role anon;
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,outcome}', 'confirmed',
  'after a confirming check the visitor is told it is still correct');
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,checker_kind}', 'ai',
  'and that an AI checked it');
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,checker_label}',
  'AI assistant (pgTAP)', 'and which');
select isnt(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid])#>>'{0,outcome_at}', null,
  'and when');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select is(public.get_my_content_reports()#>>'{0,outcome}', 'confirmed', 'the learner who reported it is told too');
reset role;

-- Could not confirm, after the report.
select public.record_content_check('target_version', 'cf000000-0000-4000-8000-000000000021', 'person', 'Owner (pgTAP)',
  'Rang the exam board; they could not say', pg_temp.src(), 'could_not_confirm', p_volatility_class => 'V2');
select pg_temp.as_visitor();
set local role anon;
select is(public.get_my_content_reports(array[current_setting('fr6.visitor2')::uuid])#>>'{0,outcome}',
  'could_not_confirm', 'a check that could not confirm says so');
select is(public.get_my_content_reports(array[current_setting('fr6.visitor2')::uuid])#>>'{0,checker_kind}',
  'person', 'and that a person checked');
reset role;

-- Staff can resolve or dismiss without a recorded check (built-in FAQ answers).
select set_config('fr6.guest_item', (select review_item_id::text from private.content_freshness_reports
                                      where id = current_setting('fr6.guest')::uuid), true);
select pg_temp.as_user('cf000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select public.resolve_curriculum_refresh_item(current_setting('fr6.guest_item')::uuid, 'dismissed', 'Same menu, renamed');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000003', true);
set local role authenticated;
select is(public.get_my_content_reports()#>>'{0,outcome}', 'dismissed', 'a dismissed report says it was looked at');
select is(public.get_my_content_reports()#>>'{0,checker_label}', 'LearningApp staff', 'by staff');
select ok(not (public.get_my_content_reports()->0) ? 'resolution_note', 'the staff note stays private');
reset role;

-- Switch off: nothing is read.
update private.site_feature_controls set enabled = false where feature_key = 'content.freshness_reports';
select pg_temp.as_visitor();
set local role anon;
select is(public.get_my_content_reports(array[current_setting('fr6.visitor')::uuid]), '[]'::jsonb,
  'with the switch off the read returns nothing');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select is(public.get_my_content_reports(), '[]'::jsonb, 'for accounts too');
reset role;

select * from finish();
rollback;
