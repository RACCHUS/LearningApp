-- ANA-001A: the legacy progress tables could not hold the app's progress
-- (wrong columns, UUID-only lesson ids, a foreign key to public.users), so
-- progress moved to learner_activity_progress (ANA-001B/ANA-011). Migration
-- 20261213350000 retired the empty legacy tables (owner-approved
-- obsolescence, ANA-004 F4). This guards against them coming back.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(5);

select hasnt_table('public', 'user_progress', 'legacy user_progress is retired');
select hasnt_table('public', 'user_data_snapshots', 'legacy user_data_snapshots is retired');
select hasnt_view('public', 'study_progress', 'the study_progress view over it is retired');

-- Nothing in the database still names them.
select is(
  (select string_agg(n.nspname || '.' || p.proname, ', ' order by 1)
     from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname not in ('pg_catalog', 'information_schema', 'extensions')
      and (p.prosrc ~ '\muser_progress\M' or p.prosrc ~ '\muser_data_snapshots\M')),
  null, 'no function reads the retired tables');

select has_table('public', 'learner_activity_progress', 'the canonical progress projection remains');

select * from finish();
rollback;
