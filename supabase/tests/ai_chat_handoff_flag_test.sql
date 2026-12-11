-- pgTAP: learning.ai_chat_handoff (figure-it-out plan FIO-12), seeded off in
-- 20261213530000 and turned on by the owner in 20261213550000, keeps the AI
-- chat hand-off on the device. The learner copies the prompt themselves and
-- the pasted answer is read and kept in the browser, so there is nothing on
-- the server to gate. These checks fail if an AI-chat table, view, function
-- or storage bucket is added without its own gate. Suggesting a source goes
-- through the existing nominate_learner_resource, which has its own switch.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(6);

select is(
  (select row(enabled, release_ready, kind, maturity)::text
     from private.site_feature_controls
    where feature_key = 'learning.ai_chat_handoff'),
  row(true, true, 'release', 'experimental')::text,
  'learning.ai_chat_handoff is on, release-ready and still Experimental (20261213550000)');

select is(
  (select count(*)::int from private.site_feature_change_audit
    where feature_key = 'learning.ai_chat_handoff' and next_enabled
      and actor_id is null and reason like '%20261213550000%'),
  1, 'turning it on left one audit row');

select is(
  (get_site_feature_snapshot() -> 'learning.ai_chat_handoff' ->> 'enabled')::boolean,
  true, 'the public snapshot reports it on');

select is(
  (select count(*)::int from pg_catalog.pg_class as c
     join pg_catalog.pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')
      and c.relname ~ '(ai_chat|chat_handoff|pasted_answer)'),
  0, 'no AI-chat table or view');

select is(
  (select count(*)::int from pg_catalog.pg_proc as p
     join pg_catalog.pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.proname ~ '(ai_chat|chat_handoff|pasted_answer)'),
  0, 'no AI-chat function');

select is(
  (select count(*)::int from storage.buckets
    where id ~ '(ai_chat|chat_handoff|pasted_answer)'),
  0, 'no AI-chat storage bucket');

select * from finish();
rollback;
