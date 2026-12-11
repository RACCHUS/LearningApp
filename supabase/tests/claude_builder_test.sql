-- pgTAP: ai.claude (master switch) and ai.claude_content_builder (owner-run
-- Message Batches). Both seeded OFF; OFF reserves nothing; browser roles
-- cannot reach any builder function; batches reserve their worst case at
-- batch prices under the shared ceiling without pausing free AI; release
-- only before Anthropic accepts; settlement prices real usage at half price,
-- counts one-hour cache writes at twice the input price, settles once and
-- records the spend on the builder's own line.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(41);

create temporary table ids (name text primary key, value uuid) on commit drop;
grant all on ids to anon, authenticated;

-- Activation (20261213590000, owner-approved 2026-12-11): both ON, with an
-- audit row each; free AI on Claude stays OFF.
select is((select enabled from private.site_feature_controls where feature_key = 'ai.claude'),
  true, 'ai.claude is ON after the owner-approved activation');
select is((select enabled from private.site_feature_controls where feature_key = 'ai.claude_content_builder'),
  true, 'ai.claude_content_builder is ON after the owner-approved activation');
select is((select count(*)::int from private.site_feature_change_audit
           where feature_key in ('ai.claude', 'ai.claude_content_builder')
             and next_enabled and reason like 'Owner-approved activation 2026-12-11%'), 2,
  'each activation has an audit row naming the owner''s approval');
select is((public.ai_managed_route() ->> 'claude_on')::boolean, false,
  'free AI on Claude stays OFF (ai.managed and ai.managed_claude)');

-- The rest of this file starts from both switches OFF, as the owner can set
-- them in the admin panel at any time.
update private.site_feature_controls set enabled = false
where feature_key in ('ai.claude', 'ai.claude_content_builder');

-- Browser roles reach nothing.
set local role anon;
select throws_ok($$ select public.ai_claude_builder_state() $$, '42501', null,
  'anon cannot read builder state');
select throws_ok($$ select public.ai_claude_builder_reserve('x', '[]') $$, '42501', null,
  'anon cannot reserve a batch');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c2000000-0000-4000-8000-000000000001', true);
select throws_ok($$ select public.ai_claude_builder_state() $$, '42501', null,
  'a signed-in user cannot read builder state');
select throws_ok($$ select public.ai_claude_builder_reserve('x', '[]') $$, '42501', null,
  'a signed-in user cannot reserve a batch');
select throws_ok($$ select public.ai_claude_builder_submitted(gen_random_uuid(), 'msgbatch_1') $$,
  '42501', null, 'a signed-in user cannot mark a batch submitted');
select throws_ok($$ select public.ai_claude_builder_release(gen_random_uuid()) $$, '42501', null,
  'a signed-in user cannot release a batch');
select throws_ok($$ select public.ai_claude_builder_batch(gen_random_uuid()) $$, '42501', null,
  'a signed-in user cannot read a batch');
select throws_ok($$ select public.ai_claude_builder_settle(gen_random_uuid(), '[]', 0, 0) $$,
  '42501', null, 'a signed-in user cannot settle a batch');
select throws_ok($$ select * from private.ai_claude_batches $$, '42501', null,
  'no direct reads of batches');
select throws_ok($$ select * from private.ai_claude_use_spend $$, '42501', null,
  'no direct reads of spend per use');
reset role;

-- OFF: nothing reserved.
create temporary table plan1 on commit drop as
  select '[{"model":"claude-sonnet-5-5","requests":10,"input_tokens":20000,"output_tokens":40000}]'::jsonb as p;
select is((public.ai_claude_builder_state() ->> 'on')::boolean, false, 'builder is off');
select is(public.ai_claude_builder_reserve('pilot test', (select p from plan1)) ->> 'code', 'off',
  'both switches OFF refuse');
update private.site_feature_controls set enabled = true where feature_key = 'ai.claude_content_builder';
select is(public.ai_claude_builder_reserve('pilot test', (select p from plan1)) ->> 'code', 'off',
  'builder ON but master OFF still refuses');
update private.site_feature_controls set enabled = false where feature_key = 'ai.claude_content_builder';
update private.site_feature_controls set enabled = true where feature_key = 'ai.claude';
select is(public.ai_claude_builder_reserve('pilot test', (select p from plan1)) ->> 'code', 'off',
  'master ON but builder OFF still refuses');
select is((select count(*)::int from private.ai_claude_batches), 0, 'OFF records no batch');
-- The master switch alone does not open free AI either.
select is((public.ai_managed_route() ->> 'claude_on')::boolean, false,
  'master ON does not turn on free AI by itself');

-- ON.
update private.site_feature_controls set enabled = true where feature_key = 'ai.claude_content_builder';
update private.ai_claude_settings set cycle_ceiling_micros = 1000000, paused_until = null;
select is((public.ai_claude_builder_state() ->> 'on')::boolean, true, 'builder is on');
select is(public.ai_claude_builder_reserve('bad label!', (select p from plan1)) ->> 'code', 'bad_label',
  'labels are short plain text');
select is(public.ai_claude_builder_reserve('pilot test',
  '[{"model":"claude-fable-5-2","requests":1,"input_tokens":10,"output_tokens":10}]') ->> 'code',
  'bad_model', 'only Sonnet, Haiku and Opus 5.5');
select is(public.ai_claude_builder_reserve('pilot test',
  '[{"model":"claude-haiku-5-5","requests":1,"input_tokens":100001,"output_tokens":10}]') ->> 'code',
  'bad_plan', 'at most 100,000 prompt tokens per request');
select is(public.ai_claude_builder_reserve('pilot test',
  '[{"model":"claude-haiku-5-5","requests":1001,"input_tokens":2000,"output_tokens":2000}]') ->> 'code',
  'too_many_requests', 'at most 1,000 requests per batch');

-- Worst case: Sonnet 5.5, 20,000 prompt tokens priced as one-hour cache
-- writes (40,000 at $2) + 40,000 output at $10, per million, halved:
-- (80,000 + 400,000) / 2 = 240,000 micro-dollars.
insert into ids select 'b1', (public.ai_claude_builder_reserve('pilot test', (select p from plan1)) ->> 'batch')::uuid;
select isnt((select value from ids where name = 'b1'), null, 'ON reserves a batch');
select is((select reserved_micros from private.ai_claude_batches where id = (select value from ids where name = 'b1')),
  240000::bigint, 'the batch worst case is reserved at batch prices');
select is((select reserved_micros from private.ai_claude_cycles where cycle_start = private.ai_claude_cycle_start()),
  240000::bigint, 'the batch holds room in the shared cycle ledger');

-- A batch that does not fit is refused without pausing free AI.
select is(public.ai_claude_builder_reserve('too big',
  '[{"model":"claude-opus-5-5","requests":100,"input_tokens":100000,"output_tokens":3200000}]') ->> 'code',
  'budget', 'a batch above the remaining room is refused');
select is((select paused_until from private.ai_claude_settings), null,
  'refusing a batch does not pause Claude for free AI');

-- Release only before Anthropic accepts.
insert into ids select 'b2', (public.ai_claude_builder_reserve('released', (select p from plan1)) ->> 'batch')::uuid;
select is(public.ai_claude_builder_release((select value from ids where name = 'b2')), true,
  'a batch Anthropic never created is released');
select is((select reserved_micros from private.ai_claude_cycles where cycle_start = private.ai_claude_cycle_start()),
  240000::bigint, 'its room is given back');
select is(public.ai_claude_builder_submitted((select value from ids where name = 'b1'), 'msgbatch_01abc'), true,
  'Anthropic accepted the first batch');
select is(public.ai_claude_builder_release((select value from ids where name = 'b1')), false,
  'an accepted batch cannot be released (Anthropic may bill it)');

-- Settle: 10 succeeded. 8,000 input + 2,000 one-hour cache writes + 5,000
-- cache reads + 30,000 output on Sonnet 5.5, halved:
-- (8,000*2 + 2*2,000*2 + 5,000*0.1 + 30,000*10) / 2 = (16,000 + 8,000 + 500
-- + 300,000) / 2 = 162,250 micro-dollars.
select is(public.ai_claude_builder_settle((select value from ids where name = 'b1'),
  '[{"model":"claude-sonnet-5-5","input_tokens":8000,"output_tokens":30000,"cache_read_input_tokens":5000,"cache_creation_5m_input_tokens":0,"cache_creation_1h_input_tokens":2000}]',
  10, 0) ->> 'cost_micros', '162250', 'settlement prices real usage at batch rates');
select is((select array[reserved_micros, spent_micros, requests::bigint] from private.ai_claude_cycles
           where cycle_start = private.ai_claude_cycle_start()), array[0, 162250, 10]::bigint[],
  'the reservation becomes real spend in the shared ledger');
select is((select spent_micros from private.ai_claude_use_spend
           where use_key = 'content_builder' and cycle_start = private.ai_claude_cycle_start()),
  162250::bigint, 'builder spend is recorded on its own line');
select is(public.ai_claude_builder_settle((select value from ids where name = 'b1'), '[]', 0, 0) ->> 'already_settled',
  'true', 'a batch settles once');
select is((select spent_micros from private.ai_claude_cycles where cycle_start = private.ai_claude_cycle_start()),
  162250::bigint, 'settling again adds nothing');

-- A credit stop pauses the builder too.
select public.ai_claude_record_credit_stop();
select is(public.ai_claude_builder_reserve('after stop', (select p from plan1)) ->> 'code', 'budget',
  'a credit stop pauses the builder');

-- Master switch OFF closes it at once.
update private.ai_claude_settings set paused_until = null;
update private.site_feature_controls set enabled = false where feature_key = 'ai.claude';
select is(public.ai_claude_builder_reserve('after off', (select p from plan1)) ->> 'code', 'off',
  'turning the master switch OFF stops the builder immediately');

select * from finish();
rollback;
