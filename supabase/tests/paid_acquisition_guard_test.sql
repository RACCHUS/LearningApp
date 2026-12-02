-- pgTAP: marketing.paid_acquisition spend ceiling (MKT-302). OFF refuses and
-- writes nothing; the ceiling ships at 0 and refuses every amount even when
-- ON; a raised ceiling is never exceeded; a retried request counts once;
-- browser roles cannot call it or read the tables.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(22);

insert into auth.users (id, email) values
 ('5c000000-0000-4000-8000-000000000001', 'spend-learner@example.invalid')
on conflict (id) do nothing;

select is(
  (select enabled from private.site_feature_controls where feature_key = 'marketing.paid_acquisition'),
  false, 'marketing.paid_acquisition is OFF');
select is(
  (select release_ready from private.site_feature_controls where feature_key = 'marketing.paid_acquisition'),
  false, 'marketing.paid_acquisition is not release-ready');
select is((select max_spend_minor from private.paid_acquisition_settings), 0::bigint,
  'the ceiling ships at zero');

-- OFF: refused, nothing written.
select is(
  public.paid_acquisition_admit('drill-0001', 100, 'usd', 'search ads') ->> 'code',
  'feature_off', 'OFF refuses');
select is((select count(*)::int from private.paid_acquisition_spend), 0, 'OFF writes nothing');

-- Enabled without release-ready is still OFF.
update private.site_feature_controls set enabled = true
 where feature_key = 'marketing.paid_acquisition';
select is(
  public.paid_acquisition_admit('drill-0001', 100, 'usd', 'search ads') ->> 'code',
  'feature_off', 'enabled without release-ready is still OFF');

-- Browser roles cannot ask, and cannot read.
set local role anon;
select throws_ok(
  $$ select public.paid_acquisition_admit('drill-0001', 100, 'usd', 'search ads') $$,
  '42501', null, 'anon cannot ask to spend');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5c000000-0000-4000-8000-000000000001', true);
select throws_ok(
  $$ select public.paid_acquisition_admit('drill-0001', 100, 'usd', 'search ads') $$,
  '42501', null, 'a learner cannot ask to spend');
select throws_ok($$ select * from private.paid_acquisition_settings $$,
  '42501', null, 'a learner cannot read the ceiling');
select throws_ok($$ select * from private.paid_acquisition_spend $$,
  '42501', null, 'a learner cannot read the spend records');
reset role;

-- ON with the shipped ceiling of zero: every amount is refused.
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'marketing.paid_acquisition';
select is(
  public.paid_acquisition_admit('drill-0001', 1, 'usd', 'search ads') ->> 'code',
  'over_budget', 'ON with a zero ceiling refuses even the smallest amount');
select is((select count(*)::int from private.paid_acquisition_spend), 0,
  'a refused request is not recorded');

-- Bad arguments.
select is(public.paid_acquisition_admit('short', 100, 'usd', 'search ads') ->> 'code',
  'invalid', 'a short idempotency key is refused');
select is(public.paid_acquisition_admit('drill-0002', 0, 'usd', 'search ads') ->> 'code',
  'invalid', 'a zero amount is refused');
select is(public.paid_acquisition_admit('drill-0002', -5, 'usd', 'search ads') ->> 'code',
  'invalid', 'a negative amount is refused');
select is(public.paid_acquisition_admit('drill-0002', 100, 'eur', 'search ads') ->> 'code',
  'invalid', 'another currency is refused, not converted');

-- A raised ceiling (as an owner-approved change would set) is never exceeded.
update private.paid_acquisition_settings set max_spend_minor = 1000;
select is(
  public.paid_acquisition_admit('drill-0003', 600, 'USD', 'search ads') -> 'remaining_minor',
  '400'::jsonb, 'an amount under the ceiling is admitted and the remainder reported');
select is(
  public.paid_acquisition_admit('drill-0003', 600, 'usd', 'search ads') ->> 'code',
  'duplicate', 'the same request again is a duplicate');
select is((select sum(amount_minor)::int from private.paid_acquisition_spend), 600,
  'a retried request is counted once');
select is(
  public.paid_acquisition_admit('drill-0004', 401, 'usd', 'search ads') ->> 'code',
  'over_budget', 'one unit over the ceiling is refused');
select is(
  public.paid_acquisition_admit('drill-0005', 400, 'usd', 'search ads') -> 'remaining_minor',
  '0'::jsonb, 'spending exactly to the ceiling is admitted');

-- Kill switch.
update private.site_feature_controls set enabled = false
 where feature_key = 'marketing.paid_acquisition';
select is(
  public.paid_acquisition_admit('drill-0006', 1, 'usd', 'search ads') ->> 'code',
  'feature_off', 'switching OFF refuses at once');

select * from finish();
rollback;
