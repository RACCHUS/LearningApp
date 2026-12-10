-- pgTAP: federal jobs switch (NS-8) and date reminders (migration 20261213390000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(39);

create function pg_temp.as_visitor() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"anon"}', true);
  select set_config('request.jwt.claim.sub', '', true);
$$;
create function pg_temp.as_user(p_id text, p_anonymous boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;

insert into auth.users (id, email, is_anonymous) values
  ('d1500000-0000-4000-8000-000000000001', 'dates-learner@example.invalid', false),
  ('d1500000-0000-4000-8000-000000000002', null, true),
  ('d1500000-0000-4000-8000-000000000003', 'dates-other@example.invalid', false),
  ('d1500000-0000-4000-8000-000000000004', 'dates-parent@example.invalid', false),
  ('d1500000-0000-4000-8000-000000000005', 'dates-child@example.invalid', false)
on conflict (id) do nothing;
insert into private.child_profiles (parent_id, child_id, claimed_at, display_name, birth_year, birth_month, consent_version)
values ('d1500000-0000-4000-8000-000000000004', 'd1500000-0000-4000-8000-000000000005', now(),
        'Kid', 2016, 1, 'child-profiles-2026-12-07');
insert into public.push_subscriptions (user_id, endpoint, p256dh, auth_secret) values
  ('d1500000-0000-4000-8000-000000000001', 'https://fcm.googleapis.com/fcm/send/dates-a', 'p256dh-key-0123456789abcdef', 'auth-secret-01');

-- Switches: federal jobs stays off (no USAJOBS key); date reminders were
-- turned on by 20261213400000, with one audit row. The tests below turn it
-- off again to check the gates.
select ok((select not enabled and not release_ready from private.site_feature_controls
            where feature_key = 'content.federal_jobs'), 'federal jobs is seeded off');
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'learning.deadline_reminders'), 'date reminders are on (20261213400000)');
select is((select count(*)::int from private.site_feature_change_audit
            where feature_key = 'learning.deadline_reminders' and next_enabled and reason like '%20261213400000%'), 1,
  'turning date reminders on left one audit row');
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.deadline_reminders';
select ok(not coalesce((public.get_site_feature_snapshot() -> 'content.federal_jobs' ->> 'enabled')::boolean, false),
  'the public snapshot reports federal jobs off (the function refuses)');

-- The table: owner-only reads, no direct writes.
select ok((select relrowsecurity from pg_class where oid = 'public.learner_deadline_reminders'::regclass), 'RLS is on');
select ok(not has_table_privilege('anon', 'public.learner_deadline_reminders', 'select'), 'visitors cannot read dates');
select ok(not has_table_privilege('authenticated', 'public.learner_deadline_reminders', 'insert'), 'learners cannot insert directly');
select ok(not has_table_privilege('authenticated', 'public.learner_deadline_reminders', 'update'), 'learners cannot update directly');
select ok(not has_function_privilege('anon', 'public.save_deadline_reminder(text, date, smallint[], text, uuid, smallint)', 'execute'),
  'visitors cannot save a date');
select ok(not has_function_privilege('authenticated', 'public.claim_due_deadline_reminders(integer)', 'execute'),
  'only the sender may claim');

-- The 9 a.m. local time rule.
select is(private.next_deadline_fire('2027-05-15', '{7,1}', 'America/New_York', '2027-05-01 00:00+00'),
  '2027-05-08 13:00+00'::timestamptz, 'the first reminder is 9 a.m. New York time a week before');
select is(private.next_deadline_fire('2027-05-15', '{7,1}', 'America/New_York', '2027-05-08 13:00+00'),
  '2027-05-14 13:00+00'::timestamptz, 'then 9 a.m. the day before');
select is(private.next_deadline_fire('2027-05-15', '{7,1}', 'America/New_York', '2027-05-14 13:00+00'),
  null, 'then nothing');

-- Off: saving refused.
select pg_temp.as_user('d1500000-0000-4000-8000-000000000001', false);
set local role authenticated;
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date + 30, '{7,1}', 'America/New_York')$$,
  '42501', 'feature_disabled', 'off: saving is refused');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key in ('learning.deadline_reminders', 'learning.study_reminders');

-- Guests and children cannot keep dates.
select pg_temp.as_user('d1500000-0000-4000-8000-000000000002', true);
set local role authenticated;
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date + 30, '{7,1}', 'America/New_York')$$,
  '42501', 'account_required', 'a guest cannot keep dates');
reset role;
select pg_temp.as_user('d1500000-0000-4000-8000-000000000005', false);
set local role authenticated;
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date + 30, '{7,1}', 'America/New_York')$$,
  '42501', 'account_required', 'a child''s profile cannot keep dates');
reset role;

-- A learner adds, reads and edits a date.
select pg_temp.as_user('d1500000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is((public.save_deadline_reminder('  FAFSA  ', current_date + 30, '{1,7,7}', 'America/New_York') ->> 'title'),
  'FAFSA', 'a learner adds a date (title trimmed)');
select is((select remind_days from public.learner_deadline_reminders), '{1,7}'::smallint[], 'days are de-duplicated and sorted');
reset role;
select ok((select next_fire_at = private.next_deadline_fire(due_on, remind_days, timezone, now())
             from public.learner_deadline_reminders), 'the server sets the next reminder');
set local role authenticated;
select is((public.save_deadline_reminder('Nursing exam', current_date + 60, '{3}', 'America/New_York',
            (select id from public.learner_deadline_reminders limit 1)) ->> 'title'), 'Nursing exam', 'they edit it');
select throws_ok($$select public.save_deadline_reminder('x', current_date + 30, '{7}', 'America/New_York')$$,
  '22023', 'invalid_title', 'a one-letter title is refused');
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date + 30, '{5}', 'America/New_York')$$,
  '22023', 'invalid_days', 'only the offered days are allowed');
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date - 10, '{1}', 'America/New_York')$$,
  '22023', 'invalid_date', 'a date long past is refused');
select throws_ok($$select public.save_deadline_reminder('FAFSA', current_date + 30, '{1}', 'Mars/Olympus')$$,
  '22023', 'invalid_timezone', 'an unknown time zone is refused');
reset role;

select pg_temp.as_user('d1500000-0000-4000-8000-000000000003', false);
set local role authenticated;
select is((select count(*)::int from public.learner_deadline_reminders), 0, 'another learner cannot see it');
select lives_ok(format('select public.delete_deadline_reminder(%L)',
  (select id from public.learner_deadline_reminders limit 1)), 'their delete call runs');
reset role;
select is((select count(*)::int from public.learner_deadline_reminders), 1, '... and removes nothing of someone else''s');

-- The sender: due now, claimed once, moved on.
update public.learner_deadline_reminders
   set due_on = current_date + 3, remind_days = '{3,1}', next_fire_at = now() - interval '1 minute';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 1, 'a due reminder is claimed for the learner''s browser');
select ok((select next_fire_at > now() from public.learner_deadline_reminders), 'it moves on to the next day');
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'and is not claimed twice');
update public.learner_deadline_reminders set next_fire_at = now() - interval '2 hours';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'a reminder more than 30 minutes late is skipped');

update public.learner_deadline_reminders set next_fire_at = now() - interval '1 minute';
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.deadline_reminders';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'off: nothing is sent');
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'learning.deadline_reminders';
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.study_reminders';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'study reminders off: nothing is sent either');

-- Clean-up: a date 31 days past is deleted by the sender's run.
insert into public.learner_deadline_reminders (user_id, title, due_on, remind_days, timezone)
values ('d1500000-0000-4000-8000-000000000001', 'Old date', current_date - 31, '{1}', 'UTC');
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'the run itself sends nothing while off');
select is((select count(*)::int from public.learner_deadline_reminders where title = 'Old date'), 0,
  'a date more than 30 days past is removed');

-- Deleting never depends on a switch; deleting the account removes the rest.
select pg_temp.as_user('d1500000-0000-4000-8000-000000000001', false);
set local role authenticated;
select lives_ok(format('select public.delete_deadline_reminder(%L)',
  (select id from public.learner_deadline_reminders limit 1)), 'off: the owner can still delete');
reset role;
select is((select count(*)::int from public.learner_deadline_reminders
            where user_id = 'd1500000-0000-4000-8000-000000000001'), 0, 'the date is gone');
insert into public.learner_deadline_reminders (user_id, title, due_on, remind_days, timezone)
values ('d1500000-0000-4000-8000-000000000003', 'Exam', current_date + 9, '{1}', 'UTC');
delete from auth.users where id = 'd1500000-0000-4000-8000-000000000003';
select is((select count(*)::int from public.learner_deadline_reminders
            where user_id = 'd1500000-0000-4000-8000-000000000003'), 0, 'deleting the account removes the dates');

-- Training & apprenticeships: TrainingProviderResults.gov, revision 2.
select ok((select entries @> '[{"id": "training-programs"}]' from private.pathway_directory_versions
            where section_key = 'training-finders' and publication_status = 'published'),
  'the published training section links TrainingProviderResults.gov');

select * from finish();
rollback;
