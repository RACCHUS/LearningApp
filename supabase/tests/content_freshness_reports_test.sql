-- pgTAP: "This looks out of date" reports (migration 20261213120000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(34);

-- Both switches were turned on by 20261213180000.
select ok((select bool_and(enabled and release_ready) and count(*) = 2 from private.site_feature_controls
            where feature_key in ('content.freshness_labels', 'content.freshness_reports')),
  'both freshness switches are on');
select is((select count(*) from private.site_feature_change_audit as a
             join private.site_feature_controls as c using (feature_key)
            where a.feature_key in ('content.freshness_labels', 'content.freshness_reports')
              and a.new_revision = c.revision
              and a.reason like '%migration 20261213180000%'), 2::bigint,
  'turning them on was recorded once each');

insert into auth.users (id, email, is_anonymous) values
  ('ce000000-0000-4000-8000-000000000001', 'fr5-owner@example.invalid', false),
  ('ce000000-0000-4000-8000-000000000002', 'fr5-learner@example.invalid', false),
  ('ce000000-0000-4000-8000-000000000003', null, true),
  ('ce000000-0000-4000-8000-000000000004', 'fr5-other@example.invalid', false)
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('ce000000-0000-4000-8000-000000000001', 'fr5-owner@example.invalid'),
  ('ce000000-0000-4000-8000-000000000002', 'fr5-learner@example.invalid'),
  ('ce000000-0000-4000-8000-000000000004', 'fr5-other@example.invalid')
on conflict do nothing;
insert into public.moderation_roles (user_id, role) values ('ce000000-0000-4000-8000-000000000001', 'admin');

insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('ce000000-0000-4000-8000-000000000010', 'standardized_exam', 'Reported Exam', 'ce-reported-exam', 'published', true, true),
  ('ce000000-0000-4000-8000-000000000020', 'standardized_exam', 'Private Exam', 'ce-private-exam', 'draft', false, false);
insert into public.target_versions (id, target_id, version_code, status) values
  ('ce000000-0000-4000-8000-000000000011', 'ce000000-0000-4000-8000-000000000010', 'E1', 'draft'),
  ('ce000000-0000-4000-8000-000000000021', 'ce000000-0000-4000-8000-000000000020', 'P1', 'draft');
update public.target_versions set status = 'review_ready'
  where id in ('ce000000-0000-4000-8000-000000000011', 'ce000000-0000-4000-8000-000000000021');
update public.target_versions set status = 'published'
  where id in ('ce000000-0000-4000-8000-000000000011', 'ce000000-0000-4000-8000-000000000021');

create function pg_temp.as_visitor() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"anon"}', true);
  select set_config('request.jwt.claim.sub', '', true);
$$;
create function pg_temp.as_user(p_id text, p_anonymous boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;
create function pg_temp.item(p_key text) returns private.curriculum_refresh_items language sql as $$
  select * from private.curriculum_refresh_items
   where item_key = p_key and reason = 'learner_report' and status = 'open'
$$;

-- Switch off.
update private.site_feature_controls set enabled = false where feature_key = 'content.freshness_reports';
select pg_temp.as_visitor();
set local role anon;
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'source_differs') $$,
  '42501', 'feature_disabled', 'with the switch off reports are refused');
reset role;
select is((select count(*)::int from private.content_freshness_reports), 0, 'and nothing is stored');

update private.site_feature_controls set enabled = true, release_ready = true
  where feature_key = 'content.freshness_reports';

-- Who may call it.
select ok(has_function_privilege('anon', 'public.report_content_out_of_date(text,text,text,text,text)', 'execute'),
  'visitors with no account can report');
select ok(not has_table_privilege('authenticated', 'private.content_freshness_reports', 'select'),
  'learners cannot read reports');

-- A visitor with no session: a reason only.
select pg_temp.as_visitor();
set local role anon;
select is(public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'source_differs')->>'status', 'sent',
  'a visitor can report a built-in FAQ answer');
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'other', 'It changed') $$,
  '22023', 'note_needs_account', 'a visitor cannot add a note');
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'other', null, 'https://example.org') $$,
  '22023', 'note_needs_account', 'or a link');
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'not-a-faq', 'other') $$,
  '22023', 'unknown_item', 'an unknown FAQ key is refused');
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'looks_wrong') $$,
  '22023', 'unknown_reason', 'an unknown reason is refused');
select throws_ok($$ select public.report_content_out_of_date('target_version', 'ce000000-0000-4000-8000-000000000021', 'other') $$,
  '22023', 'unknown_item', 'a version of a private goal cannot be reported');
select throws_ok($$ select public.report_content_out_of_date('lesson', 'x', 'other') $$,
  '22023', 'unknown_item', 'an unknown kind is refused');
reset role;

-- A guest (anonymous account): a reason only, counted per account.
select pg_temp.as_user('ce000000-0000-4000-8000-000000000003', true);
set local role authenticated;
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'other', 'note') $$,
  '22023', 'note_needs_account', 'a guest cannot add a note');
select is(public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'link_broken')->>'status', 'sent',
  'a guest can report with a reason');
select is(public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'other')->>'status', 'already_sent',
  'the same guest reporting the same item again the same day is thanked');

-- A signed-in learner: note and link.
reset role;
select pg_temp.as_user('ce000000-0000-4000-8000-000000000002', false);
set local role authenticated;
select throws_ok($$ select public.report_content_out_of_date('target_version', 'ce000000-0000-4000-8000-000000000011',
  'source_differs', 'x', 'http://example.org/rule') $$, '22023', 'link_not_https', 'only https links');
select throws_ok($$ select public.report_content_out_of_date('target_version', 'ce000000-0000-4000-8000-000000000011',
  'source_differs', repeat('x', 501)) $$, '22023', 'note_too_long', 'notes are short');
select is(public.report_content_out_of_date('target_version', 'ce000000-0000-4000-8000-000000000011',
  'source_differs', '  The 2027 guide moved the passing score.  ', 'https://example.org/guide')->>'status', 'sent',
  'a signed-in learner can add a note and a link');
select is(public.report_content_out_of_date('seed_faq', 'seed-faq-013', 'screen_changed')->>'status', 'sent',
  'and report another item');
reset role;

select is((pg_temp.item('seed-faq-013')).report_count, 3, 'three people reporting one FAQ make one item counted three times');
select is((pg_temp.item('seed-faq-013')).detail, 'Latest report: The screen or menu looks different now',
  'the item shows the latest reason');
select is((pg_temp.item('ce000000-0000-4000-8000-000000000011')).target_version_id,
  'ce000000-0000-4000-8000-000000000011'::uuid, 'a course report is tied to its version');
select is((select note from private.content_freshness_reports where item_kind = 'target_version'),
  'The 2027 guide moved the passing score.', 'the note is stored trimmed');
select is((select array_agg(reporter_kind order by reporter_kind) from private.content_freshness_reports
            where item_key = 'seed-faq-013'),
  array['guest', 'signed_in', 'visitor'], 'each report records only what kind of reporter sent it');
select is((select count(*)::int from private.content_freshness_reports where reporter_kind = 'visitor' and reporter_id is not null),
  0, 'nothing identifies a visitor');

-- The owner sees the reports, never who sent them.
select pg_temp.as_user('ce000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select ok(public.get_curriculum_freshness()->'open_items' @>
  '[{"item_kind": "seed_faq", "item_key": "seed-faq-013", "reason": "learner_report", "report_count": 3}]'::jsonb,
  'the owner sees one FAQ item with three reports');
select ok(public.get_curriculum_freshness()->'open_items' @>
  '[{"item_kind": "target_version", "reports": [{"note": "The 2027 guide moved the passing score.", "link": "https://example.org/guide", "reporter_kind": "signed_in"}]}]'::jsonb,
  'and the signed-in learner''s note and link');
select ok(public.get_curriculum_freshness()::text !~ 'ce000000-0000-4000-8000-00000000000[234]',
  'without any reporter id');
reset role;

-- Limits.
select pg_temp.as_user('ce000000-0000-4000-8000-000000000004', false);
set local role authenticated;
select is((select count(*)::int from generate_series(1, 9) n
            where public.report_content_out_of_date('seed_faq', 'seed-faq-' || lpad(n::text, 3, '0'), 'other')->>'status' = 'sent'),
  9, 'nine reports in a day are accepted');
select is(public.report_content_out_of_date('seed_faq', 'seed-faq-020', 'other')->>'status', 'sent', 'the tenth too');
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-021', 'other') $$,
  '54000', 'rate_limited', 'an eleventh is refused');
reset role;

insert into private.content_freshness_reports (item_kind, item_key, reason, reporter_kind)
select 'seed_faq', 'seed-faq-030', 'other', 'visitor' from generate_series(1, 49);
select pg_temp.as_visitor();
set local role anon;
select throws_ok($$ select public.report_content_out_of_date('seed_faq', 'seed-faq-031', 'other') $$,
  '54000', 'rate_limited', 'visitors with no account share a daily cap');
reset role;

-- Deleting an account deletes its reports.
delete from auth.users where id = 'ce000000-0000-4000-8000-000000000002';
select is((select count(*)::int from private.content_freshness_reports where reporter_kind = 'signed_in'
            and item_key = 'ce000000-0000-4000-8000-000000000011'), 0, 'a deleted account''s reports go with it');

select * from finish();
rollback;
