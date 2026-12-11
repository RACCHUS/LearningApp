-- pgTAP: every state's offices in the pathway directory (content.state_directory, migration 20261213460000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(24);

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
  ('cf960000-0000-4000-8000-000000000001', 'states-learner@example.invalid', false),
  ('cf960000-0000-4000-8000-000000000002', null, true)
on conflict (id) do nothing;

-- The switch: seeded off in 20261213460000, turned on in 20261213470000 with one audit row.
select ok(exists (select 1 from private.site_feature_controls where feature_key = 'content.state_directory'
                   and enabled and release_ready)
          and (select count(*) from private.site_feature_change_audit
                where feature_key = 'content.state_directory' and next_enabled
                  and reason like '%20261213470000%') = 1,
  'content.state_directory is on after the owner-approved activation, recorded once');

-- The content: seven sections for each of the 49 other states and DC.
select is((select count(*)::int from private.pathway_directory_versions
            where publication_status = 'published' and region not in ('US', 'FL')), 350,
  'seven sections for each of the other 49 states and DC are published');
select is((select count(distinct region)::int from private.pathway_directory_versions
            where publication_status = 'published' and region not in ('US', 'FL')), 50, 'fifty regions besides Florida');
select is((select count(*)::int from (
             select region from private.pathway_directory_versions
              where publication_status = 'published' and region not in ('US', 'FL')
              group by region having count(distinct topic) = 7) r), 50, 'each has all seven topics');
select is((select count(*)::int from private.pathway_directory_versions d
            where d.publication_status = 'published' and d.region not in ('US', 'FL')
              and not exists (select 1 from private.content_checks c
                               where c.item_kind = 'pathway_section' and c.item_key = d.id::text
                                 and c.checker_kind = 'ai' and c.result = 'confirmed')), 0,
  'each state section has a recorded AI check');
select is((select e->'dates'->0->>'date' from private.pathway_directory_versions v, jsonb_array_elements(v.entries) e
            where v.section_key = 'alaska-aid' and v.publication_status = 'published' and e->>'id' = 'fafsa-date'),
  '2027-06-30', 'a state''s aid section carries its FAFSA date');
select is((select array_agg(section_key order by position) from private.pathway_directory_versions
            where publication_status = 'published' and topic = 'paying' and region in ('US', 'FL', 'AL', 'WY')),
  array['federal-aid', 'florida-aid', 'alabama-aid', 'wyoming-aid', 'state-aid-deadlines-a-m',
        'state-aid-deadlines-m-w', 'aid-finders', 'aid-scam-rules'],
  'state sections sit after Florida''s, and the sections before them kept their order');
select is((select revision from private.pathway_directory_versions
            where section_key = 'federal-aid' and publication_status = 'published'), 2, 'federal-aid is unchanged');
select ok(has_function_privilege('anon', 'public.get_pathway_directory(text, text)', 'execute'), 'visitors can call the read');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'get_pathway_directory' and p.pronargs = 1),
  'the one-argument read is gone (no ambiguous overload)');

-- Switch off: the read is what it was; the state is ignored.
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key in ('content.pathway_directory', 'learning.put_it_to_use');
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'content.state_directory';
select pg_temp.as_visitor();
set local role anon;
select is(jsonb_array_length(public.get_pathway_directory()), 18, 'off: the nationwide and Florida sections, as before');
select is(jsonb_array_length(public.get_pathway_directory('paying', 'TX')), 6, 'off: a state is ignored');
select is((select count(*)::int from jsonb_array_elements(public.get_pathway_directory(null, 'TX')) s
            where s->>'region' = 'TX'), 0, 'off: no Texas section');
select lives_ok($$select public.get_pathway_directory('paying', 'nonsense')$$, 'off: the state is not even read');
reset role;

-- Switch on.
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'content.state_directory';
set local role anon;
select is(jsonb_array_length(public.get_pathway_directory()), 11, 'on, no state: only the nationwide sections');
select is(jsonb_array_length(public.get_pathway_directory(null, 'TX')), 18, 'on, Texas: nationwide plus seven Texas sections');
select is((select array_agg(distinct s->>'region' order by s->>'region')
             from jsonb_array_elements(public.get_pathway_directory(null, 'TX')) s), array['TX', 'US'],
  'on, Texas: no other state''s sections');
select is(jsonb_array_length(public.get_pathway_directory(null, 'FL')), 18, 'on, Florida: Florida''s sections as before');
select is(public.get_pathway_directory('paying', 'TX')->1->>'key', 'texas-aid', 'Texas aid comes right after the federal aid');
select throws_ok($$select public.get_pathway_directory('paying', 'tx')$$, '22023', 'unknown_region', 'a lowercase code is refused');
select throws_ok($$select public.get_pathway_directory('paying', 'US')$$, '22023', 'unknown_region', 'US is not a state');
select throws_ok($$select public.get_pathway_directory('paying', 'Texas')$$, '22023', 'unknown_region', 'a name is refused');
reset role;
select pg_temp.as_user('cf960000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(jsonb_array_length(public.get_pathway_directory('licences', 'CA')), 2, 'a guest sees California''s licences');
reset role;
select pg_temp.as_user('cf960000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(jsonb_array_length(public.get_pathway_directory('business', 'DC')), 2, 'a learner sees DC''s business section');
reset role;

select * from finish();
rollback;
