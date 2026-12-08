-- pgTAP: learning.resume_builder (NS-3) keeps the résumé on the device only.
-- The switch has no server gate because there is nothing on the server to
-- gate: these checks fail if a résumé table, view, function, column or
-- storage bucket is ever added. The lesson-position table resume_pointers
-- ("resume where you left off") is unrelated and allowed.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(6);

select is(
  (select row(enabled, release_ready, kind, maturity)::text
     from private.site_feature_controls
    where feature_key = 'learning.resume_builder'),
  row(false, false, 'release', 'experimental')::text,
  'learning.resume_builder is seeded off, not release-ready');

select is(
  (get_site_feature_snapshot() -> 'learning.resume_builder' ->> 'enabled')::boolean,
  false, 'the public snapshot reports it off');

select is_empty(
  $$ select n.nspname || '.' || c.relname
       from pg_class c join pg_namespace n on n.oid = c.relnamespace
      where (c.relname ~* '(r[eé]sum[eé]|curriculum_vitae|(^|_)cvs?(_|$))')
        and c.relname !~ '^resume_pointers'
        and n.nspname not in ('pg_catalog', 'information_schema', 'pg_toast') $$,
  'no table, view, index or sequence holds résumés');

select is_empty(
  $$ select n.nspname || '.' || p.proname
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where p.proname ~* '(r[eé]sum[eé]|curriculum_vitae|(^|_)cvs?(_|$))'
        and p.proname !~ '^resume_pointers'
        and n.nspname not in ('pg_catalog', 'information_schema') $$,
  'no function or RPC reads or writes résumés');

select is_empty(
  $$ select table_schema || '.' || table_name || '.' || column_name
       from information_schema.columns
      where column_name ~* '(r[eé]sum[eé]|curriculum_vitae|(^|_)cvs?(_|$))'
        and table_name !~ '^resume_pointers'
        and table_schema not in ('pg_catalog', 'information_schema') $$,
  'no column holds a résumé');

select is_empty(
  $$ select id from storage.buckets
      where id ~* '(r[eé]sum[eé]|curriculum_vitae|(^|_)cvs?(_|$))'
         or name ~* '(r[eé]sum[eé]|curriculum_vitae|(^|_)cvs?(_|$))' $$,
  'no storage bucket holds résumé files');

select * from finish();
rollback;
