-- pgTAP: provenance on lessons saved from free AI (content builder plan P1c).
-- Receipts are written by the service role only; a learner copies only
-- their own receipts onto their own AI-generated lesson; provider, model,
-- pack and date come from the receipt, never from the caller; learners read
-- only their own rows and anon reads nothing; direct writes, forged or
-- borrowed receipts and other people's lessons are refused; deleting the
-- lesson removes its rows; unused receipts expire after 30 days.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(43);

insert into auth.users (id, email, is_anonymous) values
 ('a1c00000-0000-4000-8000-000000000001', 'prov-a@example.invalid', false),
 ('a1c00000-0000-4000-8000-000000000002', 'prov-b@example.invalid', false),
 ('a1c00000-0000-4000-8000-000000000003', null, true)
on conflict (id) do nothing;
insert into public.users (id) select id from auth.users
 where id::text like 'a1c00000-0000-4000-8000-00000000000%'
on conflict (id) do nothing;

insert into public.lessons (id, title, user_id, tags, visibility) values
 ('a1c10000-0000-4000-8000-000000000001', 'A AI lesson', 'a1c00000-0000-4000-8000-000000000001',
  array['ai-generated', 'unreviewed'], 'private'),
 ('a1c10000-0000-4000-8000-000000000002', 'A hand-made lesson', 'a1c00000-0000-4000-8000-000000000001',
  array['notes'], 'private'),
 ('a1c10000-0000-4000-8000-000000000003', 'B AI lesson', 'a1c00000-0000-4000-8000-000000000002',
  array['ai-generated'], 'public'),
 ('a1c10000-0000-4000-8000-000000000004', 'Guest AI lesson', 'a1c00000-0000-4000-8000-000000000003',
  array['ai-generated'], 'private'),
 ('a1c10000-0000-4000-8000-000000000005', 'A older AI lesson', 'a1c00000-0000-4000-8000-000000000001',
  array['ai-generated'], 'private');

create temporary table ids (name text primary key, value uuid) on commit drop;
grant all on ids to anon, authenticated, service_role;

-- Shape ---------------------------------------------------------------------
select has_table('private', 'ai_generation_receipts', 'receipts table exists');
select has_table('public', 'lesson_ai_provenance', 'lesson provenance table exists');
select is((select relrowsecurity from pg_class where oid = 'private.ai_generation_receipts'::regclass),
  true, 'RLS is on for receipts');
select is((select relrowsecurity from pg_class where oid = 'public.lesson_ai_provenance'::regclass),
  true, 'RLS is on for lesson provenance');
select function_privs_are('public', 'lesson_record_ai_provenance', array['uuid', 'uuid[]', 'text[]'],
  'anon', array[]::text[], 'anon cannot record provenance');
select function_privs_are('public', 'ai_managed_record_generation', array['uuid', 'text', 'text', 'text'],
  'authenticated', array[]::text[], 'learners cannot write receipts');
select table_privs_are('public', 'lesson_ai_provenance', 'anon', array[]::text[],
  'anon has no privilege on lesson provenance');
select table_privs_are('public', 'lesson_ai_provenance', 'authenticated', array['SELECT'],
  'learners may only read lesson provenance');

-- Receipts, as the Edge Function writes them (service role) ----------------
set local role service_role;
insert into ids values
 ('a1', public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'anthropic', 'claude-haiku-5-5')),
 ('a2', public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'gemini', 'gemini-2.5-flash', 'free-ai-v1')),
 ('b1', public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000002', 'anthropic', 'claude-sonnet-5-5')),
 ('g1', public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000003', 'gemini', 'gemini-2.5-flash'));
select throws_ok($$ select public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'openai', 'gpt-x') $$,
  '23514', null, 'a receipt names only gemini or anthropic');
select throws_ok($$ select public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'gemini', 'bad model; drop') $$,
  '23514', null, 'a receipt refuses an unreadable model id');
select throws_ok($$ select public.ai_managed_record_generation(null, 'gemini', 'gemini-2.5-flash') $$,
  '22023', null, 'a receipt needs a learner');
reset role;
select is((select count(*)::int from private.ai_generation_receipts
           where user_id in ('a1c00000-0000-4000-8000-000000000001', 'a1c00000-0000-4000-8000-000000000002',
                             'a1c00000-0000-4000-8000-000000000003')),
  4, 'four receipts recorded');

-- anon ---------------------------------------------------------------------
set local role anon;
select throws_ok($$ select count(*) from public.lesson_ai_provenance $$, '42501', null,
  'anon cannot read lesson provenance');
select throws_ok($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001', array[(select value from ids where name = 'a1')]) $$,
  '42501', null, 'anon cannot record provenance');
select throws_ok($$ select public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'gemini', 'gemini-2.5-flash') $$,
  '42501', null, 'anon cannot write receipts');
reset role;

-- Learner A ----------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a1c00000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$ select public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'anthropic', 'claude-opus-5-5') $$,
  '42501', null, 'a learner cannot write their own receipt');
select throws_ok($$ select count(*) from private.ai_generation_receipts $$, '42501', null,
  'a learner cannot read receipts');
select throws_ok($$ insert into public.lesson_ai_provenance (lesson_id, user_id, provider, model, generated_at)
                    values ('a1c10000-0000-4000-8000-000000000001', 'a1c00000-0000-4000-8000-000000000001',
                            'anthropic', 'claude-opus-5-5', now()) $$,
  '42501', null, 'a learner cannot insert provenance directly');

select is(public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001',
            array[(select value from ids where name = 'a1'), (select value from ids where name = 'a2'),
                  (select value from ids where name = 'a1')]),
  2, 'A copies two of their receipts onto their AI lesson (duplicates ignored)');
select results_eq(
  $$ select provider, model, coalesce(prompt_version, '-') from public.lesson_ai_provenance
     where lesson_id = 'a1c10000-0000-4000-8000-000000000001' order by provider $$,
  $$ values ('anthropic'::text, 'claude-haiku-5-5'::text, '-'::text),
            ('gemini'::text, 'gemini-2.5-flash'::text, 'free-ai-v1'::text) $$,
  'provider, model and pack come from the receipts');
select ok((select bool_and(generated_at <= now() and receipt_id is not null)
           from public.lesson_ai_provenance where lesson_id = 'a1c10000-0000-4000-8000-000000000001'),
  'each row keeps its receipt and generation date');
select is(public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001',
            array[(select value from ids where name = 'a1')]),
  0, 'recording again adds nothing');

select throws_ok($$ update public.lesson_ai_provenance set model = 'claude-opus-5-5'
                    where lesson_id = 'a1c10000-0000-4000-8000-000000000001' $$,
  '42501', null, 'a learner cannot rewrite a model');
select throws_ok($$ delete from public.lesson_ai_provenance $$, '42501', null,
  'a learner cannot delete provenance directly');

-- Bypass attempts.
select throws_ok(format($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001', array['%s'::uuid]) $$,
                        (select value from ids where name = 'b1')),
  '42501', null, 'A cannot borrow B''s receipt');
select throws_ok($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001', array[gen_random_uuid()]) $$,
  '42501', null, 'A cannot invent a receipt id');
select throws_ok(format($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000003', array['%s'::uuid]) $$,
                        (select value from ids where name = 'a1')),
  '42501', null, 'A cannot write onto B''s public lesson');
select throws_ok(format($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000002', array['%s'::uuid]) $$,
                        (select value from ids where name = 'a1')),
  '22023', null, 'a lesson not tagged ai-generated takes no AI provenance');
select throws_ok($$ select public.lesson_record_ai_provenance(gen_random_uuid(), array[]::uuid[]) $$,
  '42501', null, 'an unknown lesson is refused');
select throws_ok($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001',
                      array(select gen_random_uuid() from generate_series(1, 51))) $$,
  '22023', null, 'more than 50 receipts is refused');
select throws_ok($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001',
                      array[]::uuid[], array['<script>']) $$,
  '22023', null, 'an unreadable own-key model is refused');

-- Own key: labelled own_key whatever the app claims.
select is(public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000001',
            array[]::uuid[], array['claude-opus-5-5']),
  1, 'an own-key model is recorded');
select is((select provider from public.lesson_ai_provenance
           where lesson_id = 'a1c10000-0000-4000-8000-000000000001' and receipt_id is null),
  'own_key', 'an own-key row never claims to be from LearningApp''s free AI');

select is((select count(*)::int from public.lesson_ai_provenance
           where lesson_id = 'a1c10000-0000-4000-8000-000000000005'),
  0, 'a lesson saved before this change has no provenance');

-- Learner B sees only their own rows ---------------------------------------
select set_config('request.jwt.claims',
  '{"sub":"a1c00000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.lesson_ai_provenance), 0,
  'B reads none of A''s rows');
select is(public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000003',
            array[(select value from ids where name = 'b1')]),
  1, 'B records their own lesson');
select is((select count(*)::int from public.lesson_ai_provenance), 1,
  'B reads exactly their own row');

-- A guest (anonymous sign-in) works the same way, for their own lesson only.
select set_config('request.jwt.claims',
  '{"sub":"a1c00000-0000-4000-8000-000000000003","role":"authenticated","is_anonymous":true}', true);
select is(public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000004',
            array[(select value from ids where name = 'g1')]),
  1, 'a guest records their own lesson');
select throws_ok(format($$ select public.lesson_record_ai_provenance('a1c10000-0000-4000-8000-000000000004', array['%s'::uuid]) $$,
                        (select value from ids where name = 'a2')),
  '42501', null, 'a guest cannot borrow another learner''s receipt');
select is((select count(*)::int from public.lesson_ai_provenance), 1,
  'a guest reads only their own row');
reset role;

-- Lesson deletion and receipt expiry ---------------------------------------
delete from public.lessons where id = 'a1c10000-0000-4000-8000-000000000001';
select is((select count(*)::int from public.lesson_ai_provenance
           where lesson_id = 'a1c10000-0000-4000-8000-000000000001'),
  0, 'deleting the lesson removes its provenance');

update private.ai_generation_receipts set generated_at = now() - interval '31 days'
where id = (select value from ids where name = 'a1');
set local role service_role;
select isnt(public.ai_managed_record_generation('a1c00000-0000-4000-8000-000000000001', 'gemini', 'gemini-2.5-flash'),
  null, 'a new receipt is recorded');
reset role;
select is((select count(*)::int from private.ai_generation_receipts
           where id = (select value from ids where name = 'a1')),
  0, 'a receipt older than 30 days is removed');

select * from finish();
rollback;
