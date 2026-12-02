-- pgTAP: support.donations (MKT-103) and the admin summary (MKT-204).
-- OFF means no link and no recorded event; browser roles cannot record or
-- read; a replayed event is recorded once; partial refunds are not counted
-- twice; test-mode events never count as money; only admins read the summary.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(40);

insert into auth.users (id, email) values
 ('5b000000-0000-4000-8000-000000000001', 'support-admin@example.invalid'),
 ('5b000000-0000-4000-8000-000000000002', 'support-learner@example.invalid')
on conflict (id) do nothing;
insert into public.users (id, email) values
 ('5b000000-0000-4000-8000-000000000001', 'support-admin@example.invalid'),
 ('5b000000-0000-4000-8000-000000000002', 'support-learner@example.invalid')
on conflict (id) do nothing;
insert into public.moderation_roles (user_id, role, granted_by)
values ('5b000000-0000-4000-8000-000000000001', 'admin', '5b000000-0000-4000-8000-000000000001')
on conflict (user_id) do update set role = 'admin';

-- The switch ships OFF and cannot be turned on from the panel.
select is(
  (select enabled from private.site_feature_controls where feature_key = 'support.donations'),
  false, 'support.donations is OFF');
select is(
  (select release_ready from private.site_feature_controls where feature_key = 'support.donations'),
  false, 'support.donations is not release-ready');

-- No column could hold a person.
select is(
  (select count(*)::int from information_schema.columns
    where table_schema = 'private' and table_name = 'support_ledger'
      and (column_name ~ '(user|email|name|address|customer|card|ip)')),
  0, 'the ledger has no column for a person, card or address');

-- OFF: no link, nothing recorded.
update private.support_settings set checkout_url = 'https://buy.stripe.com/test_abc123';
select is(public.get_support_link() ->> 'enabled', 'false', 'OFF returns no link');
select ok(not (public.get_support_link() ? 'url'), 'OFF does not reveal the payment page');
select is(
  public.support_record_event('stripe', 'evt_off', 'payment', 'ch_off', 500, 'usd', true, now()),
  'feature_off', 'OFF refuses to record an event');
select is((select count(*)::int from private.support_ledger), 0, 'OFF writes nothing');

-- Enabled without release-ready is still OFF.
update private.site_feature_controls set enabled = true where feature_key = 'support.donations';
select is(
  public.support_record_event('stripe', 'evt_half', 'payment', 'ch_half', 500, 'usd', true, now()),
  'feature_off', 'enabled without release-ready is still OFF');
select is(public.get_support_link() ->> 'enabled', 'false',
  'enabled without release-ready returns no link');

-- Browser roles cannot record, and cannot read the tables.
set local role anon;
select throws_ok(
  $$ select public.support_record_event('stripe', 'evt_x', 'payment', 'ch_x', 500, 'usd', true, now()) $$,
  '42501', null, 'anon cannot record an event');
select throws_ok($$ select public.admin_support_summary() $$,
  '42501', null, 'anon cannot read the summary');
select throws_ok($$ select public.admin_support_ledger() $$,
  '42501', null, 'anon cannot read the ledger');
select throws_ok($$ select * from private.support_ledger $$,
  '42501', null, 'anon cannot read the ledger table');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000002', true);
select throws_ok(
  $$ select public.support_record_event('stripe', 'evt_x', 'payment', 'ch_x', 500, 'usd', true, now()) $$,
  '42501', null, 'a learner cannot record an event');
select throws_ok($$ select public.admin_support_summary() $$,
  '42501', null, 'a learner cannot read the summary');
select throws_ok($$ select public.admin_support_ledger() $$,
  '42501', null, 'a learner cannot read the ledger');
select throws_ok($$ select * from private.support_settings $$,
  '42501', null, 'a learner cannot read the settings table');
select throws_ok($$ select * from private.operating_cost_entries $$,
  '42501', null, 'a learner cannot read the cost table');
reset role;

-- Switch ON as a reviewed migration plus the owner would.
update private.site_feature_controls
   set enabled = true, release_ready = true where feature_key = 'support.donations';

set local role anon;
select is(public.get_support_link() ->> 'url', 'https://buy.stripe.com/test_abc123',
  'ON: a guest gets the payment page');
reset role;

update private.support_settings set checkout_url = null;
select is(public.get_support_link() ->> 'enabled', 'false',
  'ON with no payment page set returns no link');
select throws_ok(
  $$ update private.support_settings set checkout_url = 'https://example.com/pay' $$,
  '23514', null, 'a payment page on another site is refused');
select throws_ok(
  $$ update private.support_settings set checkout_url = 'https://buy.stripe.com.evil.example/x' $$,
  '23514', null, 'a look-alike host is refused');

-- Recording, replay and validation.
select is(
  public.support_record_event('stripe', 'evt_1', 'payment', 'ch_1', 1000, 'USD', true, '2026-11-10 12:00+00'),
  'recorded', 'a payment is recorded');
select is(
  public.support_record_event('stripe', 'evt_1', 'payment', 'ch_1', 1000, 'usd', true, '2026-11-10 12:00+00'),
  'duplicate', 'the same event again is a duplicate');
select is((select count(*)::int from private.support_ledger where provider_event_id = 'evt_1'),
  1, 'a replay adds no row');
select is((select currency from private.support_ledger where provider_event_id = 'evt_1'),
  'usd', 'currency is stored in lower case');
select is(
  public.support_record_event('stripe', 'evt_bad', 'gift', 'ch_1', 1000, 'usd', true, now()),
  'invalid', 'an unknown kind is refused');
select is(
  public.support_record_event('stripe', 'evt_neg', 'payment', 'ch_1', -5, 'usd', true, now()),
  'invalid', 'a negative amount is refused');
select is(
  public.support_record_event('paypal', 'evt_pp', 'payment', 'ch_1', 500, 'usd', true, now()),
  'invalid', 'an unknown provider is refused');
select is(
  public.support_record_event('stripe', 'evt_null', 'payment', 'ch_1', null, 'usd', true, now()),
  'invalid', 'a missing amount is refused');

-- Partial refunds: the provider sends the running total each time.
do $$ begin
  perform public.support_record_event('stripe', 'evt_r1', 'refund', 'ch_1', 300, 'usd', true, '2026-11-12 09:00+00');
  perform public.support_record_event('stripe', 'evt_r2', 'refund', 'ch_1', 700, 'usd', true, '2026-11-13 09:00+00');
end $$;
-- A late copy of an older total adds nothing.
do $$ begin
  perform public.support_record_event('stripe', 'evt_r0', 'refund', 'ch_1', 200, 'usd', true, '2026-11-11 09:00+00');
end $$;
select is(
  (select sum(amount_minor)::int from private.support_ledger where kind = 'refund' and provider_object_id = 'ch_1'),
  700, 'partial refunds add up to the latest running total');

-- A second payment, a dispute, a test-mode event, another currency, a cost.
do $$ begin
  perform public.support_record_event('stripe', 'evt_2', 'payment', 'ch_2', 2500, 'usd', true, '2026-11-20 12:00+00');
  perform public.support_record_event('stripe', 'evt_d1', 'dispute_withdrawn', 'dp_1', 2500, 'usd', true, '2026-11-25 12:00+00');
  perform public.support_record_event('stripe', 'evt_d2', 'dispute_reinstated', 'dp_1', 2500, 'usd', true, '2026-11-28 12:00+00');
  perform public.support_record_event('stripe', 'evt_t', 'payment', 'ch_t', 99900, 'usd', false, '2026-11-21 12:00+00');
  perform public.support_record_event('stripe', 'evt_e', 'payment', 'ch_e', 500, 'eur', true, '2026-12-01 00:30+00');
  perform public.support_record_event('stripe', 'evt_s1', 'recurring_started', 'sub_1', 0, 'usd', true, '2026-11-20 12:00+00');
  perform public.support_record_event('stripe', 'evt_s2', 'recurring_cancelled', 'sub_1', 0, 'usd', true, '2026-11-29 12:00+00');
end $$;
insert into private.operating_cost_entries (cost_month, category, amount_minor, currency, note)
values ('2026-11-01', 'domain', 1200, 'usd', 'yearly domain');
select throws_ok(
  $$ insert into private.operating_cost_entries (cost_month, category, amount_minor, currency)
     values ('2026-11-15', 'domain', 1, 'usd') $$,
  '23514', null, 'a cost is recorded against the first day of a month');

set local role authenticated;
select set_config('request.jwt.claim.sub', '5b000000-0000-4000-8000-000000000001', true);
select is(
  (select m from jsonb_array_elements(public.admin_support_summary() -> 'months') m
    where m ->> 'month' = '2026-11' and m ->> 'currency' = 'usd'),
  '{"month": "2026-11", "currency": "usd", "payments": 2, "gross_minor": 3500,
    "refunded_minor": 700, "dispute_withdrawn_minor": 2500,
    "dispute_reinstated_minor": 2500, "net_before_fees_minor": 2800}'::jsonb,
  'the admin summary nets refunds and disputes, and leaves test events out');
select is(
  (select (m ->> 'gross_minor')::int from jsonb_array_elements(public.admin_support_summary() -> 'months') m
    where m ->> 'currency' = 'eur'),
  500, 'currencies are never added together');
select is((public.admin_support_summary() ->> 'test_events')::int, 1,
  'test-mode events are counted apart');
select is(public.admin_support_summary() -> 'recurring', '{"started": 1, "cancelled": 1}'::jsonb,
  'recurring starts and cancellations are counted');
select is(
  (select (c ->> 'cost_minor')::int from jsonb_array_elements(public.admin_support_summary() -> 'costs') c
    where c ->> 'month' = '2026-11'),
  1200, 'recorded costs are shown by month');
select is(jsonb_array_length(public.admin_support_summary() -> 'not_recorded'), 4,
  'the summary says what it does not record, fees included');
select is(jsonb_array_length(public.admin_support_ledger(3)), 3, 'the ledger export honours its limit');
reset role;

-- Kill switch: the link goes and recording stops; history stays readable.
update private.site_feature_controls set enabled = false where feature_key = 'support.donations';
select is(
  public.support_record_event('stripe', 'evt_after', 'payment', 'ch_9', 500, 'usd', true, now()),
  'feature_off', 'switching OFF stops recording at once');

select * from finish();
rollback;
