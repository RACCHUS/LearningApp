-- pgTAP: content.free_first_ranking (figure-it-out plan FIO-9) is a client
-- switch over public data. The list is ranked on the device from the
-- shipped catalog and the public Coverage Matrix; nothing is written. These
-- checks fail if a ranking table, view or function appears on the server
-- without its own gate (a server-side ranking would be a place for a paid
-- placement to ride on, which §6.2 rules out).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(4);

select is(
  (select row(enabled, release_ready, kind, maturity)::text
     from private.site_feature_controls
    where feature_key = 'content.free_first_ranking'),
  row(false, false, 'release', 'experimental')::text,
  'content.free_first_ranking is seeded off and not release-ready (20261213430000)');

select is(
  (get_site_feature_snapshot() -> 'content.free_first_ranking' ->> 'enabled')::boolean,
  false, 'the public snapshot reports it off');

select is(
  (select count(*)::int from pg_catalog.pg_class as c
     join pg_catalog.pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')
      and c.relname ~ '(free_first|best_free_way|free_way_rank)'),
  0, 'no free-ways ranking table or view');

select is(
  (select count(*)::int from pg_catalog.pg_proc as p
     join pg_catalog.pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.proname ~ '(free_first|best_free_way|free_way_rank)'),
  0, 'no free-ways ranking function');

select * from finish();
rollback;
