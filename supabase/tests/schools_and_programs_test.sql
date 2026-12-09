-- pgTAP: schools & programs from College Scorecard (next steps plan NS-5,
-- migration 20261213310000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(42);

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
  ('cf500000-0000-4000-8000-000000000001', 'ns5-adult@example.invalid', false),
  ('cf500000-0000-4000-8000-000000000002', null, true),
  ('cf500000-0000-4000-8000-000000000003', 'ns5-teen@example.invalid', false)
on conflict (id) do nothing;
insert into private.manager_age_statements (user_id, birth_year, birth_month) values
  ('cf500000-0000-4000-8000-000000000001',
   extract(year from now())::int - 30, 1),
  ('cf500000-0000-4000-8000-000000000003',
   extract(year from now())::int - 15, extract(month from now())::int);

-- The switch, and who may call what.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'content.schools_and_programs'),
  'the switch is on (seeded off by 20261213310000, on since 20261213340000)');
select is((select count(*)::int from private.site_feature_change_audit as a
             join private.site_feature_controls as c using (feature_key)
            where a.feature_key = 'content.schools_and_programs' and a.new_revision = c.revision
              and a.reason like '%migration 20261213340000%'), 1,
  'turning it on was recorded once');
select ok((select (public.get_site_feature_snapshot() -> 'content.schools_and_programs' ->> 'enabled')::boolean),
  'the public snapshot reports it on');
select ok(not has_table_privilege('anon', 'private.scorecard_programs', 'select'), 'visitors cannot read programs');
select ok(not has_table_privilege('authenticated', 'private.scorecard_schools', 'select'), 'learners cannot read schools');
select ok(has_function_privilege('anon', 'public.get_programs_for_occupation(text, text, integer, integer, integer)', 'execute'),
  'visitors can call the occupation read');
select ok(has_function_privilege('authenticated', 'public.search_programs(text, text, integer, integer, integer)', 'execute'),
  'learners can call the search');
select ok(not has_function_privilege('anon', 'private.scorecard_programs_page(text[], text, text, integer, integer, integer)', 'execute'),
  'the page helper is not callable');
select ok(not has_function_privilege('authenticated', 'public.scorecard_import_begin(text, date, text, text, text, text)', 'execute'),
  'learners cannot start an import');
select ok(not has_function_privilege('anon', 'public.scorecard_import_rows(integer, text, jsonb)', 'execute'),
  'visitors cannot add rows');
select ok(not has_function_privilege('authenticated', 'public.scorecard_import_publish(integer, integer, integer, integer)', 'execute'),
  'learners cannot publish');
select ok(has_function_privilege('service_role', 'public.scorecard_import_publish(integer, integer, integer, integer)', 'execute'),
  'the service role publishes');

-- A small release through the service role.
create temp table ns5 (rel integer);
grant all on ns5 to service_role;
set local role service_role;
insert into ns5 select (public.scorecard_import_begin(
  'test release', '2026-11-02',
  'https://ed-public-download.scorecard.network/downloads/inst.zip', repeat('a', 64),
  'https://ed-public-download.scorecard.network/downloads/fos.zip', repeat('b', 64))->>'release_id')::int;
select is(public.scorecard_import_rows((select rel from ns5), 'schools', '[
  {"unitid": 1, "name": "Bay College", "city": "Tampa", "state": "FL", "website": "https://bay.example", "control": 1,
   "cost_per_year": 20000, "net_price": 9000, "completion_rate": 0.65, "online_only": false},
  {"unitid": 2, "name": "Atlanta Tech", "city": "Atlanta", "state": "GA", "website": null, "control": 3,
   "cost_per_year": null, "net_price": null, "completion_rate": null, "online_only": true}]'::jsonb), 2,
  'schools are staged');
select is(public.scorecard_import_rows((select rel from ns5), 'fields',
  '[{"cip4": "5138", "title": "Registered Nursing"}, {"cip4": "4806", "title": "Welding"}]'::jsonb), 2,
  'fields are staged');
select is(public.scorecard_import_rows((select rel from ns5), 'programs', '[
  {"cip4": "5138", "credential_level": 3, "unitid": 1, "median_debt": 25000, "earnings_1yr": 60000, "earnings_5yr": 71000},
  {"cip4": "5138", "credential_level": 2, "unitid": 2, "median_debt": null, "earnings_1yr": null, "earnings_5yr": null},
  {"cip4": "4806", "credential_level": 1, "unitid": 2, "median_debt": null, "earnings_1yr": 41000, "earnings_5yr": null}]'::jsonb), 3,
  'programs are staged');
select throws_ok(format('select public.scorecard_import_publish(%s, 2, 2, 4)', (select rel from ns5)), '22023', null,
  'publishing refuses counts that differ');
select is(public.scorecard_import_publish((select rel from ns5), 2, 2, 3)->>'status', 'published', 'the release is published');
select is((public.scorecard_import_begin(
  'same again', '2026-11-02',
  'https://ed-public-download.scorecard.network/downloads/inst.zip', repeat('a', 64),
  'https://ed-public-download.scorecard.network/downloads/fos.zip', repeat('b', 64)))->>'status', 'already_published',
  'the same files are not imported twice');
select throws_ok(format('select public.scorecard_import_rows(%s, ''fields'', ''[]''::jsonb)', (select rel from ns5)),
  '22023', null, 'a published release takes no more rows');
reset role;
select is((select count(*)::int from private.content_checks
            where item_kind = 'scorecard_release' and item_key = (select rel from ns5)::text
              and checker_kind = 'automatic' and result = 'confirmed'), 1,
  'the import is recorded as an automatic check');
select is((select count(*)::int from private.content_review_targets()
            where item_kind = 'scorecard_release' and item_key = (select rel from ns5)::text), 1,
  'the release is on the review list');

-- A federal crosswalk link from Registered Nurses to the nursing field.
insert into public.taxonomy_source_releases (id, source_system, release_version, license_name)
values ('cf500000-0000-4000-8000-0000000000a1', 'ns5_test', 'test', 'public domain');
insert into public.occupation_nodes (id, code, title, level, taxonomy_system, taxonomy_version, data_release_version)
values ('cf500000-0000-4000-8000-0000000000b1', '99-1141', 'Test Nurses', 'detailed_occupation', 'bls_soc', '2018', 'ns5-test');
insert into public.external_classification_nodes (id, source_release_id, system, version, code, level_code, title)
values ('cf500000-0000-4000-8000-0000000000c1', 'cf500000-0000-4000-8000-0000000000a1', 'cip', 'ns5-test', '51.3801', 'program', 'Registered Nursing'),
       ('cf500000-0000-4000-8000-0000000000c2', 'cf500000-0000-4000-8000-0000000000a1', 'cip', 'ns5-test', '51', 'series', 'Health');
insert into public.external_classification_occupation_mappings (classification_node_id, occupation_id, source_release_id)
values ('cf500000-0000-4000-8000-0000000000c1', 'cf500000-0000-4000-8000-0000000000b1', 'cf500000-0000-4000-8000-0000000000a1'),
       ('cf500000-0000-4000-8000-0000000000c2', 'cf500000-0000-4000-8000-0000000000b1', 'cf500000-0000-4000-8000-0000000000a1');

-- Off: nothing, for everyone (turned off here for these checks).
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'content.schools_and_programs';
select pg_temp.as_visitor();
set local role anon;
select is((public.get_programs_for_occupation('99-1141.00')->>'total')::int, 0, 'off: a visitor gets no programs');
select is(public.search_programs('nurs')->'programs', '[]'::jsonb, 'off: a visitor finds nothing');
reset role;
select pg_temp.as_user('cf500000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is((public.get_programs_for_occupation('99-1141')->>'total')::int, 0, 'off: a signed-in learner gets no programs');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'content.schools_and_programs';

-- On, as a visitor.
select pg_temp.as_visitor();
set local role anon;
select is((public.get_programs_for_occupation('99-1141.00')->>'total')::int, 2,
  'on: a visitor sees both nursing programs, and not the series-level link');
select is(public.get_programs_for_occupation('99-1141')->'fields', '[{"cip4": "5138", "title": "Registered Nursing"}]'::jsonb,
  'the linked field is named');
select is(public.get_programs_for_occupation('99-1141')->'programs'->0->>'school', 'Atlanta Tech',
  'programs are sorted by school name, not ranked');
select is((public.get_programs_for_occupation('99-1141', 'FL')->>'total')::int, 1, 'the state filter works');
select is(public.get_programs_for_occupation('99-1141', 'FL')->'programs'->0->>'earnings_5yr', '71000',
  'a visitor sees pay');
select is(public.get_programs_for_occupation('99-1141', 'GA')->'programs'->0->'median_debt', 'null'::jsonb,
  'a suppressed value stays null');
select is((public.search_programs('weld')->>'total')::int, 1, 'search finds a field');
select is((public.search_programs('bay', null, 3)->>'total')::int, 1, 'search finds a school by name and credential');
select is((public.search_programs(null, 'GA')->>'total')::int, 2, 'a state alone lists its programs');
select is((public.search_programs('100%')->>'total')::int, 0, 'search treats % as a letter');
select throws_ok($$select public.search_programs(null, null)$$, '22023', 'narrow_search', 'a search needs words or a state');
select throws_ok($$select public.search_programs('x')$$, '22023', 'query_length', 'one letter is too short');
select throws_ok($$select public.get_programs_for_occupation('nurse')$$, '22023', 'unknown_occupation', 'a bad code is refused');
select throws_ok($$select public.search_programs(null, 'FL', null, 500)$$, '22023', 'bad_page', 'pages are at most 50');
reset role;

-- On, as a guest and as a signed-in adult: pay shown.
select pg_temp.as_user('cf500000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(public.search_programs(null, 'FL')->'programs'->0->>'earnings_5yr', '71000', 'a guest sees pay');
reset role;
select pg_temp.as_user('cf500000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.search_programs(null, 'FL')->>'earnings_hidden', 'false', 'an adult sees pay');

-- A teenager (stated age): no pay figures.
reset role;
select pg_temp.as_user('cf500000-0000-4000-8000-000000000003', false);
set local role authenticated;
select is(public.search_programs(null, 'FL')->'programs'->0->'earnings_5yr', 'null'::jsonb, 'a teenager sees no pay');
select is(public.search_programs(null, 'FL')->>'earnings_hidden', 'true', 'and is told pay is hidden');
reset role;

select * from finish();
rollback;
