-- pgTAP: the one-off companion reminder (migration 20261130020000, companion
-- plan v1.0 §5.2). One pending reminder per learner holding only a time,
-- gated writes, owner-only, sent at most once through the existing sender.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(27);

insert into auth.users (id, email) values
  ('5e300000-0000-4000-8000-000000000001', 'cr-a@example.invalid'),
  ('5e300000-0000-4000-8000-000000000002', 'cr-b@example.invalid'),
  ('5e300000-0000-4000-8000-000000000003', 'cr-c@example.invalid')
on conflict (id) do nothing;
insert into public.users (id) select id from auth.users where id::text like '5e300000-%' on conflict (id) do nothing;
-- A and B have a browser registered for reminders; C has none.
insert into public.push_subscriptions (user_id, endpoint, p256dh, auth_secret) values
  ('5e300000-0000-4000-8000-000000000001', 'https://fcm.googleapis.com/fcm/send/cr-a', 'p256dh-key-0123456789abcdef', 'auth-secret-01'),
  ('5e300000-0000-4000-8000-000000000002', 'https://fcm.googleapis.com/fcm/send/cr-b', 'p256dh-key-0123456789abcdef', 'auth-secret-02');
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key in ('content.learner_resources', 'learning.study_reminders');

-- Structure and privileges.
select ok((select relrowsecurity from pg_class where oid = 'public.companion_study_reminders'::regclass),
  'the table has RLS');
select ok(not has_table_privilege('anon', 'public.companion_study_reminders', 'select'), 'guests cannot read it');
select ok(not has_table_privilege('authenticated', 'public.companion_study_reminders', 'insert')
  and not has_table_privilege('authenticated', 'public.companion_study_reminders', 'update')
  and not has_table_privilege('authenticated', 'public.companion_study_reminders', 'delete'),
  'no direct writes from browsers');
select ok(not has_function_privilege('anon', 'public.set_companion_study_reminder(integer)', 'execute'),
  'guests cannot set a reminder');
select ok(not has_function_privilege('authenticated', 'public.claim_due_study_reminders(integer)', 'execute'),
  'browsers still cannot run the sender''s claim');
select is(
  (select array_agg(column_name::text order by column_name) from information_schema.columns
    where table_schema = 'public' and table_name = 'companion_study_reminders'),
  array['created_at', 'due_at', 'id', 'user_id'],
  'the reminder stores a time and nothing about what is studied');
-- No readiness, coverage, mastery or outcome function reads it.
select is_empty(
  $$ select p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname in ('public', 'private') and p.prosrc ilike '%companion_study_reminders%'
        and p.proname not in ('set_companion_study_reminder', 'cancel_companion_study_reminder',
                              'claim_due_study_reminders') $$,
  'only its own two writers and the sender''s claim mention the table');

set local role authenticated;
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000001', true);

select throws_ok($$ select public.set_companion_study_reminder(0) $$, '22023', 'invalid_minutes', 'zero minutes is refused');
select throws_ok($$ select public.set_companion_study_reminder(601) $$, '22023', 'invalid_minutes', 'more than 10 hours is refused');
select ok(
  public.set_companion_study_reminder(25) between now() + interval '24 minutes' and now() + interval '26 minutes',
  'a reminder is set that many minutes from now');
select lives_ok($$ select public.set_companion_study_reminder(40) $$, 'setting again replaces it');
select is((select count(*)::int from public.companion_study_reminders), 1, 'there is one pending reminder per learner');
select ok((select due_at > now() + interval '39 minutes' from public.companion_study_reminders),
  'the later time replaced the earlier one');

-- A learner with no registered browser is told, not silently promised.
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000003', true);
select throws_ok($$ select public.set_companion_study_reminder(25) $$, 'P0001', 'no_push_subscription',
  'a reminder nobody could receive is refused');

-- Another learner sees nothing of A's and can only cancel their own.
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000002', true);
select is_empty($$ select 1 from public.companion_study_reminders $$, 'another learner cannot see it');
select is(public.cancel_companion_study_reminder(), false, 'cancelling with nothing pending changes nothing');
reset role;
select is((select count(*)::int from public.companion_study_reminders), 1, 'the other learner''s reminder is untouched');

-- Either switch off refuses a new reminder.
update private.site_feature_controls set enabled = false where feature_key = 'learning.study_reminders';
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000002', true);
select throws_ok($$ select public.set_companion_study_reminder(25) $$, '42501', 'feature_disabled',
  'refused while study reminders are off');
reset role;
update private.site_feature_controls set enabled = true where feature_key = 'learning.study_reminders';
update private.site_feature_controls set enabled = false where feature_key = 'content.learner_resources';
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000002', true);
select throws_ok($$ select public.set_companion_study_reminder(25) $$, '42501', 'feature_disabled',
  'refused while outside resources are off');

-- The sender. A's reminder is due now; with outside resources off it is
-- removed without being sent.
reset role;
update public.companion_study_reminders set due_at = now() - interval '1 minute';
set local role service_role;
select is((select count(*)::int from public.claim_due_study_reminders()), 0,
  'a due one-off is not sent while outside resources are off');
reset role;
select is((select count(*)::int from public.companion_study_reminders), 0, 'and it is not kept to be sent later');

update private.site_feature_controls set enabled = true where feature_key = 'content.learner_resources';
insert into public.companion_study_reminders (user_id, due_at) values
  ('5e300000-0000-4000-8000-000000000001', now() - interval '2 minutes'),   -- due
  ('5e300000-0000-4000-8000-000000000002', now() - interval '45 minutes');  -- far too late
set local role service_role;
select results_eq(
  $$ select endpoint from public.claim_due_study_reminders() $$,
  $$ values ('https://fcm.googleapis.com/fcm/send/cr-a'::text) $$,
  'the due reminder is sent to that learner''s browser; one more than 30 minutes late is dropped');
select is((select count(*)::int from public.claim_due_study_reminders()), 0, 'a second run sends nothing (at most once)');
reset role;
select is((select count(*)::int from public.companion_study_reminders), 0, 'claimed and stale reminders are both removed');

-- A reminder that is not due yet is left alone, and study reminders off
-- stops the sender entirely without losing it.
insert into public.companion_study_reminders (user_id, due_at)
values ('5e300000-0000-4000-8000-000000000001', now() + interval '10 minutes');
set local role service_role;
select is((select count(*)::int from public.claim_due_study_reminders()), 0, 'a reminder not yet due is not sent');
reset role;
select is((select count(*)::int from public.companion_study_reminders), 1, 'and it stays pending');

-- The owner can cancel with the switches off.
update private.site_feature_controls set enabled = false
 where feature_key in ('content.learner_resources', 'learning.study_reminders');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5e300000-0000-4000-8000-000000000001', true);
select is(public.cancel_companion_study_reminder(), true, 'the owner can cancel with both switches off');

select * from finish();
rollback;
