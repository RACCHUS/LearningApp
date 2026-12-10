-- pgTAP: learning.goal_finder (figure-it-out plan FIO-2) keeps the interview
-- on the device. The switch has no server gate because there is nothing on
-- the server to gate: answers and plans never leave the device. These checks
-- fail if a goal-finder table, view, function or storage bucket is added
-- without its own gate (FIO-6 adds content.goal_finder_requests for that).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(5);

select is(
  (select row(enabled, release_ready, kind, maturity)::text
     from private.site_feature_controls
    where feature_key = 'learning.goal_finder'),
  row(false, false, 'release', 'experimental')::text,
  'learning.goal_finder is seeded off and not release-ready (20261213400000)');

select is(
  (get_site_feature_snapshot() -> 'learning.goal_finder' ->> 'enabled')::boolean,
  false, 'the public snapshot reports it off');

select is(
  (select count(*)::int from pg_catalog.pg_class as c
     join pg_catalog.pg_namespace as n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')
      and c.relname ~ '(goal_finder|figure_it_out|interview_plan)'),
  0, 'no goal-finder table or view');

select is(
  (select count(*)::int from pg_catalog.pg_proc as p
     join pg_catalog.pg_namespace as n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.proname ~ '(goal_finder|figure_it_out|interview_plan)'),
  0, 'no goal-finder function');

select is(
  (select count(*)::int from storage.buckets
    where id ~ '(goal_finder|figure_it_out|interview_plan)'),
  0, 'no goal-finder storage bucket');

select * from finish();
rollback;
