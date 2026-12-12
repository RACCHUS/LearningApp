-- pgTAP: typical pay and job openings from BLS (GJ-4, migration
-- 20261213630000; turned on by 20261213640000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(51);

create function pg_temp.as_visitor() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"anon"}', true);
  select set_config('request.jwt.claim.sub', '', true);
$$;
create function pg_temp.as_user(p_id text, p_anonymous boolean) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', p_anonymous)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;

insert into auth.users (id, email, is_anonymous) values
  ('9a400000-0000-4000-8000-000000000001', 'gj4-adult@example.invalid', false),
  ('9a400000-0000-4000-8000-000000000002', null, true),
  ('9a400000-0000-4000-8000-000000000003', 'gj4-teen@example.invalid', false),
  ('9a400000-0000-4000-8000-000000000004', 'gj4-unstated@example.invalid', false)
on conflict (id) do nothing;
insert into private.manager_age_statements (user_id, birth_year, birth_month) values
  ('9a400000-0000-4000-8000-000000000001', extract(year from now())::int - 30, 1),
  ('9a400000-0000-4000-8000-000000000003', extract(year from now())::int - 15, extract(month from now())::int);

-- The switch, and who may call what.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'content.pay_and_demand'),
  'the switch is on as migrated (owner-approved activation)');
select ok((select (public.get_site_feature_snapshot() -> 'content.pay_and_demand' ->> 'enabled')::boolean),
  'the public snapshot reports it on');
select is((select count(*)::int from private.site_feature_change_audit
            where feature_key = 'content.pay_and_demand' and actor_id is null
              and prior_enabled = false and next_enabled = true),
  1, 'the activation left one audit row');
select ok(not has_table_privilege('anon', 'private.bls_wage_medians', 'select'), 'visitors cannot read the medians');
select ok(not has_table_privilege('authenticated', 'private.labor_data_releases', 'select'), 'learners cannot read the releases');
select ok(not has_table_privilege('anon', 'public.catalog_official_demand_observations', 'select'),
  'the projections table stays private');
select ok(has_function_privilege('anon', 'public.get_pay_and_demand(text[])', 'execute'), 'visitors can call the read');
select ok(has_function_privilege('authenticated', 'public.get_pay_and_demand(text[])', 'execute'), 'learners can call the read');
select ok(not has_function_privilege('authenticated', 'public.pay_import_wage_release(jsonb, jsonb)', 'execute'),
  'learners cannot import pay');
select ok(not has_function_privilege('anon', 'public.pay_import_wage_release(jsonb, jsonb)', 'execute'),
  'visitors cannot import pay');
select ok(not has_function_privilege('authenticated', 'public.pay_publish_projections_release(text, date, date, text)', 'execute'),
  'learners cannot publish projections');
select ok(has_function_privilege('service_role', 'public.pay_import_wage_release(jsonb, jsonb)', 'execute'),
  'the service role imports');

-- A small wage release through the service role.
create temp table gj4 (wages integer, wages2 integer, proj integer);
insert into gj4 values (null, null, null);
grant all on gj4 to service_role;
grant select on gj4 to anon, authenticated;
create function pg_temp.release(p_sha text, p_released date, p_check_by date) returns jsonb language sql as $$
  select jsonb_build_object('reference_period', 'May 2025', 'reference_year', 2025,
    'released_on', p_released, 'check_by', p_check_by,
    'source_url', 'https://www.bls.gov/oes/current/oes_nat.htm', 'data_sha256', p_sha);
$$;
grant execute on function pg_temp.release(text, date, date) to service_role;
set local role service_role;
select throws_ok($$select public.pay_import_wage_release(pg_temp.release(repeat('a', 64), current_date + 1, current_date + 300),
    '[{"soc_code": "99-1111", "annual_median": 50000}]'::jsonb)$$, '22023', null,
  'a release date in the future is refused');
select throws_ok($$select public.pay_import_wage_release(pg_temp.release(repeat('a', 64), current_date - 200, current_date),
    '[{"soc_code": "99-1111", "annual_median": 50000}]'::jsonb)$$, '22023', null,
  'a release whose next one is already due is refused');
select throws_ok($$select public.pay_import_wage_release(pg_temp.release(repeat('a', 64), current_date - 200, current_date + 100),
    '[]'::jsonb)$$, '22023', null, 'a release with no rows is refused');
select throws_ok($$select public.pay_import_wage_release(pg_temp.release(repeat('a', 64), current_date - 200, current_date + 100),
    '[{"soc_code": "99-1111", "annual_median": 12}]'::jsonb)$$, '23514', null, 'an implausible wage is refused');
select throws_ok($$select public.pay_import_wage_release(pg_temp.release('not-a-sha', current_date - 200, current_date + 100),
    '[{"soc_code": "99-1111", "annual_median": 50000}]'::jsonb)$$, '23514', null, 'a release needs the data file SHA-256');
update gj4 set wages = (public.pay_import_wage_release(
  pg_temp.release(repeat('a', 64), current_date - 200, current_date + 100),
  '[{"soc_code": "99-1111", "annual_median": 51230},
    {"soc_code": "99-1112", "annual_median": 88000},
    {"soc_code": "99-1121", "annual_median": 34900, "group_code": "99-1120"}]'::jsonb)->>'release_id')::int;
select ok((select wages from gj4) is not null, 'the release is published');
select is((public.pay_import_wage_release(pg_temp.release(repeat('a', 64), current_date - 200, current_date + 100),
    '[{"soc_code": "99-1111", "annual_median": 1}]'::jsonb))->>'status', 'already_published',
  'the same reviewed file is not imported twice');
select throws_ok($$select public.pay_publish_projections_release('BLS_EMP_2025_2035', current_date - 100, current_date + 200,
    'https://www.bls.gov/emp/')$$, '22023', null, 'projections not imported here cannot be published');
select throws_ok($$select public.pay_publish_projections_release('OTHER', current_date - 100, current_date + 200,
    'https://www.bls.gov/emp/')$$, '22023', null, 'an unknown projections release is refused');
reset role;

select is((select count(*)::int from private.content_checks
            where item_kind = 'labor_data_release' and item_key = (select wages from gj4)::text
              and checker_kind = 'automatic' and result = 'confirmed' and check_by = current_date + 100), 1,
  'the import is recorded as an automatic check due when the next release is');
select is((select check_by from private.content_review_targets()
            where item_kind = 'labor_data_release' and item_key = (select wages from gj4)::text),
  current_date + 100, 'the release is on the review list with that date');

-- The projections already imported privately (as in production).
insert into public.catalog_official_demand_imports (source_release, source_url, sha256, source_bytes, observations, method_note)
values ('BLS_EMP_2025_2035', 'https://www.bls.gov/emp/ind-occ-matrix/occupation.xlsx', repeat('c', 64), 1000, 2, 'test')
on conflict (source_release) do nothing;
insert into public.catalog_official_demand_observations
  (taxonomy_system, taxonomy_version, taxonomy_code, metric, metric_value, metric_unit, period, dimension,
   publisher, source_release, source_url, source_sha256, method_note)
values
  ('bls_soc', 'soc_2018', '99-1111', 'bls_annual_openings_thousands', 10.5, 'thousands_of_jobs', '2025-2035', 'all',
   'BLS_EMP', 'BLS_EMP_2025_2035', 'https://www.bls.gov/emp/ind-occ-matrix/occupation.xlsx', repeat('c', 64),
   'test row for the pay and demand read'),
  ('bls_soc', 'soc_2018', '99-1131', 'bls_annual_openings_thousands', 0.4, 'thousands_of_jobs', '2025-2035', 'all',
   'BLS_EMP', 'BLS_EMP_2025_2035', 'https://www.bls.gov/emp/ind-occ-matrix/occupation.xlsx', repeat('c', 64),
   'test row for the pay and demand read')
on conflict do nothing;
set local role service_role;
update gj4 set proj = (public.pay_publish_projections_release('BLS_EMP_2025_2035', current_date - 100, current_date + 200,
  'https://www.bls.gov/emp/tables/occupational-projections-and-characteristics.htm')->>'release_id')::int;
select ok((select proj from gj4) is not null, 'the projections release is published');
select is(public.pay_publish_projections_release('BLS_EMP_2025_2035', current_date - 100, current_date + 200,
  'https://www.bls.gov/emp/')->>'status', 'already_published', 'publishing the projections twice changes nothing');
reset role;
select is((select count(*)::int from private.content_checks
            where item_kind = 'labor_data_release' and item_key = (select proj from gj4)::text
              and checker_kind = 'automatic' and check_by = current_date + 200), 1,
  'publishing the projections is recorded as a check');

-- Off: nothing, for everyone, although the data is there. (Turned off here,
-- as the admin switch would.)
update private.site_feature_controls set enabled = false
 where feature_key = 'content.pay_and_demand';
select pg_temp.as_visitor();
set local role anon;
select is(public.get_pay_and_demand(array['99-1111', '99-1131']),
  '{"wages": null, "projections": null, "pay_hidden": false, "items": []}'::jsonb,
  'off: a visitor gets nothing');
select throws_ok($$select count(*) from private.bls_wage_medians$$, '42501', null,
  'a visitor cannot read the medians around the switch');
reset role;
select pg_temp.as_user('9a400000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.get_pay_and_demand(array['99-1111'])->'items', '[]'::jsonb, 'off: a signed-in learner gets nothing');
select throws_ok($$select count(*) from public.catalog_official_demand_observations$$, '42501', null,
  'a learner cannot read the projections around the switch');
reset role;

-- On again.
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'content.pay_and_demand';

select pg_temp.as_visitor();
set local role anon;
select is(public.get_pay_and_demand(array['99-1112', '99-1111.00', '99-1131', '99-1199'])->'items',
  '[{"code": "99-1111", "annual_median": 51230, "pay_group_code": null, "openings_thousands": 10.5},
    {"code": "99-1112", "annual_median": 88000, "pay_group_code": null, "openings_thousands": null},
    {"code": "99-1131", "annual_median": null, "pay_group_code": null, "openings_thousands": 0.4}]'::jsonb,
  'on: a visitor gets pay and openings in code order, an O*NET code uses its SOC, a job with neither is left out');
select is(public.get_pay_and_demand(array['99-1111'])->'wages'->>'label', 'May 2025', 'the read names the pay release');
select is((public.get_pay_and_demand(array['99-1111'])->'wages'->>'check_by')::date, current_date + 100,
  'the read gives the pay check-by date');
select is(public.get_pay_and_demand(array['99-1111'])->'projections'->>'label', '2025-35',
  'the read names the projections release');
select is(public.get_pay_and_demand(array['99-1121'])->'items'->0->>'pay_group_code', '99-1120',
  'a job BLS reports inside a group says so');
select is(public.get_pay_and_demand(array[]::text[])->'items', '[]'::jsonb, 'no codes, nothing');
select throws_ok($$select public.get_pay_and_demand(array['15-1252; drop table x'])$$, '22023', null,
  'a malformed code is refused');
select throws_ok($$select public.get_pay_and_demand(array(select '99-1111' from generate_series(1, 51)))$$, '22023', null,
  'at most 50 jobs per call');
select is(jsonb_array_length(public.get_content_freshness('labor_data_release',
  array[(select wages from gj4)::text, (select proj from gj4)::text])), 2,
  'both releases have a freshness label');
select is(public.get_content_freshness('labor_data_release', array[(select wages from gj4)::text])->0->>'status', 'current',
  'the pay release is current until its check-by date');
reset role;

select pg_temp.as_user('9a400000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(public.get_pay_and_demand(array['99-1111'])->'items'->0->>'annual_median', '51230', 'a guest gets pay');
select is(public.report_content_out_of_date('labor_data_release', (select wages from gj4)::text, 'source_differs')->>'status',
  'sent', 'a guest can report the pay release out of date');
reset role;

select pg_temp.as_user('9a400000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.get_pay_and_demand(array['99-1111'])->'items'->0->>'annual_median', '51230', 'an adult gets pay');
reset role;

select pg_temp.as_user('9a400000-0000-4000-8000-000000000004', false);
set local role authenticated;
select is(public.get_pay_and_demand(array['99-1111'])->>'pay_hidden', 'false',
  'a learner who stated no age gets pay (the app cannot know)');
reset role;

-- Never under 18.
select pg_temp.as_user('9a400000-0000-4000-8000-000000000003', false);
set local role authenticated;
select is(public.get_pay_and_demand(array['99-1111', '99-1112', '99-1121']),
  jsonb_build_object('wages', null,
    'projections', public.get_pay_and_demand(array['99-1111'])->'projections',
    'pay_hidden', true,
    'items', '[{"code": "99-1111", "annual_median": null, "pay_group_code": null, "openings_thousands": 10.5}]'::jsonb),
  'a teen gets openings but no pay, no pay release and no job that has only pay');
select ok(public.get_pay_and_demand(array['99-1111'])::text !~ '51230', 'no pay figure reaches a teen');
reset role;

-- A new yearly release replaces the old one and closes its review items.
insert into private.curriculum_refresh_items (item_kind, item_key, reason, detail)
values ('labor_data_release', (select wages from gj4)::text, 'review_due', 'test');
set local role service_role;
update gj4 set wages2 = (public.pay_import_wage_release(
  pg_temp.release(repeat('b', 64), current_date - 10, current_date + 365),
  '[{"soc_code": "99-1111", "annual_median": 53000}]'::jsonb)->>'release_id')::int;
reset role;
select is((select count(*)::int from private.labor_data_releases where dataset = 'bls_oews_wages'), 1,
  'only the new pay release is kept');
select is((select count(*)::int from private.curriculum_refresh_items
            where item_kind = 'labor_data_release' and item_key = (select wages from gj4)::text
              and status = 'open'), 0,
  'the old release''s review items (the due check and the learner''s report) are closed');
select is((select count(*)::int from private.labor_data_releases where dataset = 'bls_ep_projections'), 1,
  'the projections release is untouched');
select pg_temp.as_visitor();
set local role anon;
select is(public.get_pay_and_demand(array['99-1112'])->'items'->0->>'annual_median', null,
  'a job left out of the new release has no pay');
reset role;
select throws_ok($$select public.record_content_check('labor_data_release', '999999', 'ai', 'AI assistant',
    'checked the release page', '[{"title": "BLS"}]'::jsonb, 'confirmed', current_date + 30)$$, '22023', null,
  'a check of an unknown release is refused');

select * from finish();
rollback;
