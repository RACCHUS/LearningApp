-- pgTAP: admin cost entry for the business summary (MKT-204).
-- Only admins record, list and remove costs; bad input is refused with a
-- reason; a removed entry leaves the totals and stays in the history.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(31);

insert into auth.users (id, email) values
 ('5d000000-0000-4000-8000-000000000001', 'cost-admin@example.invalid'),
 ('5d000000-0000-4000-8000-000000000002', 'cost-learner@example.invalid')
on conflict (id) do nothing;
insert into public.users (id, email) values
 ('5d000000-0000-4000-8000-000000000001', 'cost-admin@example.invalid'),
 ('5d000000-0000-4000-8000-000000000002', 'cost-learner@example.invalid')
on conflict (id) do nothing;
insert into public.moderation_roles (user_id, role, granted_by)
values ('5d000000-0000-4000-8000-000000000001', 'admin', '5d000000-0000-4000-8000-000000000001')
on conflict (user_id) do update set role = 'admin';

-- Start from an empty book, whatever the database held.
delete from private.operating_cost_entries;
delete from private.operating_cost_removed;

-- Neither table could hold a person.
select is(
  (select count(*)::int from information_schema.columns
    where table_schema = 'private'
      and table_name in ('operating_cost_entries', 'operating_cost_removed')
      and (column_name ~ '(user|email|name|actor|ip)')),
  0, 'the cost tables have no column for a person');

-- Guests and learners can do nothing.
set local role anon;
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 1200, 'usd', 'x') $$,
  '42501', null, 'anon cannot record a cost');
select throws_ok($$ select public.admin_list_operating_costs() $$,
  '42501', null, 'anon cannot list costs');
select throws_ok($$ select public.admin_remove_operating_cost(1, 'typed it twice') $$,
  '42501', null, 'anon cannot remove a cost');
set local role authenticated;
select set_config('request.jwt.claim.sub', '5d000000-0000-4000-8000-000000000002', true);
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 1200, 'usd', 'x') $$,
  '42501', null, 'a learner cannot record a cost');
select throws_ok($$ select public.admin_list_operating_costs() $$,
  '42501', null, 'a learner cannot list costs');
select throws_ok($$ select public.admin_remove_operating_cost(1, 'typed it twice') $$,
  '42501', null, 'a learner cannot remove a cost');
select throws_ok($$ select * from private.operating_cost_removed $$,
  '42501', null, 'a learner cannot read the removed-costs table');
reset role;
select is((select count(*)::int from private.operating_cost_entries), 0,
  'refused requests wrote nothing');

-- The admin records costs.
set local role authenticated;
select set_config('request.jwt.claim.sub', '5d000000-0000-4000-8000-000000000001', true);

select is(
  public.admin_record_operating_cost('2026-11', 'domain', 1200, ' USD ', '  yearly renewal  ')
    - 'id' - 'recorded_at',
  '{"month": "2026-11", "category": "domain", "amount_minor": 1200, "currency": "usd", "note": "yearly renewal"}'::jsonb,
  'a cost is recorded, with the currency lower-cased and the note trimmed');
do $$ begin
  perform public.admin_record_operating_cost('2026-11', 'hosting', 300, 'usd');
  perform public.admin_record_operating_cost('2026-10', 'ai', 4000, 'usd', 'trial month');
  perform public.admin_record_operating_cost('2026-11', 'tools', 900, 'eur', '');
end $$;

-- Bad input is refused, each with its own message.
select throws_ok(
  $$ select public.admin_record_operating_cost('November', 'domain', 1200, 'usd', '') $$,
  '22023', 'Month must look like 2026-12', 'a month that is not YYYY-MM is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-13', 'domain', 1200, 'usd', '') $$,
  '22023', 'Month must look like 2026-12', 'month 13 is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2023-12', 'domain', 1200, 'usd', '') $$,
  '22023', 'Month is before 2024', 'a month before 2024 is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost(
       to_char(now() at time zone 'utc' + interval '3 months', 'YYYY-MM'), 'domain', 1200, 'usd', '') $$,
  '22023', 'Month is too far in the future', 'a month three months ahead is refused');
select lives_ok(
  $$ select public.admin_record_operating_cost(
       to_char(date_trunc('month', now() at time zone 'utc') + interval '1 month', 'YYYY-MM'),
       'other', 1, 'usd', 'paid ahead') $$,
  'next month is allowed, for a bill paid ahead');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'salary', 1200, 'usd', '') $$,
  '22023', 'Unknown cost category', 'an unknown category is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 0, 'usd', '') $$,
  '22023', null, 'a zero amount is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', -5, 'usd', '') $$,
  '22023', null, 'a negative amount is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 100000001, 'usd', '') $$,
  '22023', null, 'an amount above the slipped-decimal guard is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 1200, 'dollars', '') $$,
  '22023', 'Currency must be a three-letter code', 'a currency that is not three letters is refused');
select throws_ok(
  $$ select public.admin_record_operating_cost('2026-11', 'domain', 1200, 'usd', repeat('n', 201)) $$,
  '22023', 'Note is longer than 200 characters', 'a note over 200 characters is refused');

-- The list and the summary agree.
select is((public.admin_list_operating_costs() ->> 'total')::int, 5, 'five entries are listed');
select is(
  (select array_agg(e ->> 'category')
     from jsonb_array_elements(public.admin_list_operating_costs() -> 'entries') e
    where e ->> 'month' = '2026-11'),
  array['tools', 'hosting', 'domain'], 'entries come newest first within a month');
select is(jsonb_array_length(public.admin_list_operating_costs(1) -> 'entries'), 1,
  'the limit is honoured');
select is(
  (select (c ->> 'cost_minor')::int
     from jsonb_array_elements(public.admin_support_summary() -> 'costs') c
    where c ->> 'month' = '2026-11' and c ->> 'currency' = 'usd'),
  1500, 'the summary adds the month''s costs in one currency');

-- Removing a mistaken entry.
-- The admin finds the entry's id the way the screen does: from the list.
select throws_ok(
  format($$ select public.admin_remove_operating_cost(%s, 'oops') $$,
    (select e ->> 'id' from jsonb_array_elements(public.admin_list_operating_costs() -> 'entries') e
      where e ->> 'category' = 'hosting')),
  '22023', 'Give a reason of 8 to 200 characters', 'removing needs a reason');
select is(public.admin_remove_operating_cost(-1, 'no such entry here'), false,
  'removing an unknown entry answers false');
select is(
  public.admin_remove_operating_cost(
    (select (e ->> 'id')::bigint
       from jsonb_array_elements(public.admin_list_operating_costs() -> 'entries') e
      where e ->> 'category' = 'hosting'),
    '  typed the hosting bill twice  '),
  true, 'an entry is removed with a reason');
select is(
  (select (c ->> 'cost_minor')::int
     from jsonb_array_elements(public.admin_support_summary() -> 'costs') c
    where c ->> 'month' = '2026-11' and c ->> 'currency' = 'usd'),
  1200, 'the summary no longer counts the removed entry');
select is((public.admin_list_operating_costs() ->> 'removed')::int, 1,
  'the list reports one removed entry');
reset role;
select is(
  (select reason || '|' || amount_minor || '|' || category from private.operating_cost_removed),
  'typed the hosting bill twice|300|hosting', 'the removed entry is kept with its reason');

select * from finish();
rollback;
