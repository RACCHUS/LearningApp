-- pgTAP: ai.managed_claude (Claude for free AI, paid from the Max API
-- credit). Gate OFF means no reservation (no Anthropic call); browser roles
-- cannot reserve, settle, release or pause; worst-case reservations keep
-- parallel calls under the ceiling; settlement prices real usage, cannot
-- lower spend and records only counts; per-learner Claude cap; stale
-- reservations are released; ceiling and credit pauses; child profiles
-- refused; cycles follow the credit (25th, UTC).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(64);

insert into auth.users (id, email) values
 ('c1000000-0000-4000-8000-000000000001', 'claude1@example.invalid'),
 ('c1000000-0000-4000-8000-000000000002', 'claude2@example.invalid'),
 ('c1000000-0000-4000-8000-000000000003', 'claude3@example.invalid'),
 ('c1000000-0000-4000-8000-000000000004', 'claude-child@example.invalid'),
 ('c1000000-0000-4000-8000-000000000005', 'claude-parent@example.invalid')
on conflict (id) do nothing;

create temporary table ids (name text primary key, value uuid) on commit drop;
grant all on ids to anon, authenticated;

-- The master switch ai.claude is ON in production since 20261213590000; this
-- file starts from it OFF to show it gates free AI.
update private.site_feature_controls set enabled = false where feature_key = 'ai.claude';

-- Seed and defaults.
select is((select enabled from private.site_feature_controls where feature_key = 'ai.managed_claude'),
  false, 'ai.managed_claude is seeded OFF');
select is((select release_ready from private.site_feature_controls where feature_key = 'ai.managed_claude'),
  true, 'ai.managed_claude is ready for owner activation');
select is((select cycle_ceiling_micros from private.ai_claude_settings), 80000000::bigint,
  'ceiling is $80 of the $100 Max credit');
select is((select model from private.ai_claude_settings), 'claude-sonnet-5-5',
  'default model is Claude Sonnet 5.5');

-- Credit cycle: starts on the 25th (UTC), the day after the plan renews.
select is(private.ai_claude_cycle_start('2026-12-24 23:59+00'), '2026-11-25'::date,
  'the 24th still belongs to the previous cycle');
select is(private.ai_claude_cycle_start('2026-12-25 00:00+00'), '2026-12-25'::date,
  'a new cycle starts on the 25th');
select is(private.ai_claude_next_cycle('2026-12-30 12:00+00'), '2027-01-25 00:00+00'::timestamptz,
  'next cycle crosses the year');

-- Pricing in micro-dollars.
select is(private.ai_claude_cost_micros('claude-sonnet-5-5', 1000, 2000, 0, 0), 22000::bigint,
  'Sonnet 5.5: 1k in + 2k out = $0.022');
select is(private.ai_claude_cost_micros('claude-haiku-5-5', 1000, 2000, 0, 0), 1100::bigint,
  'Haiku 5.5: 1k in + 2k out = $0.0011');
select is(private.ai_claude_cost_micros('some-future-model', 1000, 0, 0, 0), 5000::bigint,
  'an unknown model is priced at the highest listed rate, never zero');

-- OFF: nothing reserved, nothing recorded.
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 4000) ->> 'code',
  'off', 'both switches OFF refuse');
update private.site_feature_controls set enabled = true where feature_key = 'ai.managed';
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 4000) ->> 'code',
  'off', 'ai.managed ON but ai.managed_claude OFF still refuses');
select is((public.ai_managed_route() ->> 'claude_on')::boolean, false,
  'route says Claude is off');
select is((select count(*)::int from private.ai_claude_reservations)
          + (select count(*)::int from private.ai_claude_cycles), 0,
  'OFF records no reservation and no spend');

-- Browser roles cannot reach the service-only functions.
set local role anon;
select throws_ok($$ select public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 10) $$,
  '42501', null, 'anon cannot reserve');
select throws_ok($$ select public.ai_managed_route() $$, '42501', null, 'anon cannot read the route');
select throws_ok($$ select public.ai_claude_admin_summary() $$, '42501', null,
  'anon cannot read the spend summary');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-4000-8000-000000000001', true);
select throws_ok($$ select public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 10) $$,
  '42501', null, 'a learner cannot reserve for themselves');
select throws_ok($$ select public.ai_claude_settle(gen_random_uuid(), '[{}]') $$,
  '42501', null, 'a learner cannot settle');
select throws_ok($$ select public.ai_claude_release(gen_random_uuid(), true) $$,
  '42501', null, 'a learner cannot release or refund');
select throws_ok($$ select public.ai_claude_record_credit_stop() $$,
  '42501', null, 'a learner cannot pause Claude');
select throws_ok($$ select public.ai_claude_admin_summary() $$,
  '42501', null, 'a learner who is not an administrator cannot read spend');
select throws_ok($$ select * from private.ai_claude_cycles $$,
  '42501', null, 'no direct reads of the spend ledger');
select is(public.ai_managed_status() ->> 'claude', 'false',
  'status tells the learner Claude is off');
reset role;

-- Switch ON (as the owner would), with a small learner cap for the test.
-- The master switch ai.claude is still OFF: Claude stays closed.
update private.site_feature_controls set enabled = true where feature_key = 'ai.managed_claude';
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 4000) ->> 'code',
  'off', 'the master switch ai.claude OFF keeps free AI off Claude');
select is((public.ai_managed_route() ->> 'claude_on')::boolean, false,
  'route says Claude is off while the master switch is OFF');
update private.site_feature_controls set enabled = true where feature_key = 'ai.claude';
update private.ai_claude_settings set per_user_daily_limit = 2;
select is((public.ai_managed_route() ->> 'claude_on')::boolean, true, 'route says Claude is on');
select is(public.ai_managed_route() ->> 'order', 'claude_first', 'Claude is tried first');

insert into ids select 'r1', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 4000) ->> 'reservation')::uuid;
select isnt((select value from ids where name = 'r1'), null, 'ON reserves room for a call');
-- Worst case for a 4,000-character prompt: (4,000 in at $2 + 8,192 out at
-- $10 per million) twice = 179,840 micro-dollars.
select is((select reserved_micros from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), 179840::bigint,
  'the worst case is reserved before the call');
select is((select claude_requests from private.ai_managed_usage
           where user_id = 'c1000000-0000-4000-8000-000000000001'
             and usage_day = private.ai_managed_day()), 1,
  'the learner''s Claude request is counted');

select is(public.ai_claude_settle((select value from ids where name = 'r1'),
  '[{"model":"claude-sonnet-5-5","input_tokens":1000,"output_tokens":2000,"cache_read_input_tokens":0,"cache_creation_input_tokens":0}]'
  ) ->> 'cost_micros', '22000', 'settlement prices the real usage');
select is((select array[reserved_micros, spent_micros, requests::bigint] from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), array[0, 22000, 1]::bigint[],
  'the reservation is released and the real cost recorded');
select is((select array[quantity::text, provider, metadata ->> 'cost_micros']
           from public.usage_events
           where user_id = 'c1000000-0000-4000-8000-000000000001' and provider = 'anthropic'),
  array['3000', 'anthropic', '22000'], 'one usage event with token totals and cost');
select is((select count(*)::int from public.usage_events, jsonb_object_keys(metadata) as k
           where provider = 'anthropic' and k not in
             ('models', 'input_tokens', 'output_tokens', 'cache_read_input_tokens',
              'cache_creation_input_tokens', 'cost_micros')), 0,
  'the usage event holds counts only, no prompt or reply');
select is(public.ai_claude_settle((select value from ids where name = 'r1'),
  '[{"input_tokens":1}]') ->> 'code', 'unknown_reservation',
  'a reservation settles once');
select throws_ok($$ select public.ai_claude_settle(gen_random_uuid(), '{"input_tokens":1}') $$,
  '22023', null, 'usage must be a list of attempts');

-- Negative or absurd numbers cannot lower spend.
insert into ids select 'r2', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 100) ->> 'reservation')::uuid;
select is(public.ai_claude_settle((select value from ids where name = 'r2'),
  '[{"input_tokens":-1000000,"output_tokens":-5}]') ->> 'cost_micros', '0',
  'negative token counts cost nothing');
select is((select spent_micros from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), 22000::bigint,
  'and spend never goes down');

-- Per-learner Claude cap (2 a day in this test).
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000001', 100) ->> 'code',
  'user_limit', 'the learner''s Claude cap is enforced');

-- Release with refund gives back the room and the request.
insert into ids select 'r3', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000002', 4000) ->> 'reservation')::uuid;
select lives_ok($$ select public.ai_claude_release((select value from ids where name = 'r3'), true) $$,
  'an unbilled call is released');
select is((select reserved_micros from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), 0::bigint,
  'released room is free again');
select is((select claude_requests from private.ai_managed_usage
           where user_id = 'c1000000-0000-4000-8000-000000000002'
             and usage_day = private.ai_managed_day()), 0,
  'and the learner gets the request back');

-- A reservation that never settled (crash, timeout) is released later.
insert into ids select 'r4', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000002', 4000) ->> 'reservation')::uuid;
update private.ai_claude_reservations set created_at = now() - interval '1 hour'
where id = (select value from ids where name = 'r4');
insert into ids select 'r5', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000002', 4000) ->> 'reservation')::uuid;
select is((select count(*)::int from private.ai_claude_reservations), 1,
  'the stale reservation was released');
select is((select reserved_micros from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), 179840::bigint,
  'only the live reservation holds room');
select lives_ok($$ select public.ai_claude_release((select value from ids where name = 'r5'), false) $$,
  'release without refund');

-- Room held by calls in flight: try again shortly, no pause.
update private.ai_claude_settings set cycle_ceiling_micros = 22000 + 250000, per_user_daily_limit = 10;
insert into ids select 'r6', (public.ai_claude_reserve('c1000000-0000-4000-8000-000000000002', 4000) ->> 'reservation')::uuid;
select isnt((select value from ids where name = 'r6'), null, 'a call that fits is reserved');
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'busy', 'a parallel call that would pass the ceiling is refused');
select is((select paused_until from private.ai_claude_settings), null,
  'busy does not pause Claude');
select lives_ok($$ select public.ai_claude_release((select value from ids where name = 'r6'), true) $$,
  'release the call in flight');

-- Ceiling reached: pause until the next cycle.
update private.ai_claude_settings set cycle_ceiling_micros = 22000 + 100000;
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'budget', 'a call that would pass the ceiling is refused');
select is((select array[paused_until::text, pause_reason] from private.ai_claude_settings),
  array[private.ai_claude_next_cycle()::text, 'ceiling'],
  'Claude pauses until the next credit cycle');
update private.ai_claude_settings set cycle_ceiling_micros = 80000000;
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'budget', 'the pause holds even after the ceiling is raised');
update private.ai_claude_settings set paused_until = null, pause_reason = null;

-- Anthropic says the credit is used up: pause six hours.
select cmp_ok(public.ai_claude_record_credit_stop(), '>', now() + interval '5 hours',
  'a credit stop pauses Claude for hours');
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'budget', 'no reservations while the credit is used up');
update private.ai_claude_settings set paused_until = null, pause_reason = null;

-- Children never reach Claude; bad sizes are refused.
insert into private.child_profiles (parent_id, child_id, claimed_at, display_name, birth_year, birth_month, consent_version)
values ('c1000000-0000-4000-8000-000000000005', 'c1000000-0000-4000-8000-000000000004', now(),
        'Kid', 2016, 1, 'child-profiles-2026-12-07');
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000004', 4000) ->> 'code',
  'child_profile', 'a child profile is refused');
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 0) ->> 'code',
  'bad_prompt', 'an empty prompt is refused');
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 40001) ->> 'code',
  'bad_prompt', 'an oversized prompt is refused');
select is(public.ai_claude_reserve(null, 4000) ->> 'code', 'not_signed_in',
  'no user, no reservation');

-- Administrators see spend; learners see only that Claude is on.
insert into public.moderation_roles (user_id, role) values ('c1000000-0000-4000-8000-000000000001', 'admin');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-4000-8000-000000000001', true);
select is(public.ai_claude_admin_summary() ->> 'spent_micros', '22000',
  'an administrator reads spend this cycle');
select is(public.ai_managed_status() ->> 'claude', 'true',
  'status tells the learner Claude may answer');
reset role;

-- Switch OFF again: refused at once.
update private.site_feature_controls set enabled = false where feature_key = 'ai.managed_claude';
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'off', 'turning the switch OFF stops Claude immediately');
update private.site_feature_controls set enabled = true where feature_key = 'ai.managed_claude';
update private.site_feature_controls set enabled = false where feature_key = 'ai.claude';
select is(public.ai_claude_reserve('c1000000-0000-4000-8000-000000000003', 4000) ->> 'code',
  'off', 'turning the master switch OFF stops Claude immediately');
select is((select spent_micros from private.ai_claude_use_spend
           where use_key = 'free_ai' and cycle_start = private.ai_claude_cycle_start()), 22000::bigint,
  'free AI spend is recorded on its own line');

select * from finish();
rollback;
