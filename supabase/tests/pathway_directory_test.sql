-- pgTAP: pathway directory (next steps plan NS-6 and NS-7, migrations 20261213320000 and 20261213330000;
-- the sections added for Put it to use, 20261213370000, are checked in put_it_to_use_test.sql).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(30);

-- Every state's offices (content.state_directory) are on since 20261213470000;
-- this file checks the directory as it is with that switch off (nationwide and
-- Florida sections). supabase/tests/state_directory_test.sql covers it on.
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'content.state_directory';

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
  ('cf600000-0000-4000-8000-000000000001', 'ns6-learner@example.invalid', false),
  ('cf600000-0000-4000-8000-000000000002', null, true)
on conflict (id) do nothing;

-- This file checks the original six sections: Put it to use (on since 20261213380000) adds ten more,
-- checked in put_it_to_use_test.sql, so turn it off here.
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.put_it_to_use';

-- The switch, the content and who may call what.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'content.pathway_directory'),
  'the switch is on (seeded off by 20261213320000, on since 20261213340000)');
select is((select count(*)::int from private.site_feature_change_audit as a
             join private.site_feature_controls as c using (feature_key)
            where a.feature_key = 'content.pathway_directory' and a.new_revision = c.revision
              and a.reason like '%migration 20261213340000%'), 1,
  'turning it on was recorded once');
select ok((select (public.get_site_feature_snapshot() -> 'content.pathway_directory' ->> 'enabled')::boolean),
  'the public snapshot reports it on');
select is((select array_agg(section_key order by position) from private.pathway_directory_versions
            where publication_status = 'published' and topic in ('paying', 'training') and region in ('US', 'FL')),
  array['federal-aid', 'florida-aid', 'state-aid-deadlines-a-m', 'state-aid-deadlines-m-w', 'aid-finders',
        'aid-scam-rules', 'training-finders', 'florida-training'],
  'eight paying and training sections are published, in the manifest''s order (the two state deadline sections since 20261213440000)');
select is((select count(*)::int from private.pathway_directory_versions where topic in ('paying', 'training') and region in ('US', 'FL')), 12,
  'publishing again left the unchanged sections alone (second revisions: training-finders in 20261213390000, federal-aid and florida-aid in 20261213440000, state-aid-deadlines-a-m in 20261213460000)');
select ok((select count(*)::int from private.content_checks c
             join private.pathway_directory_versions d on d.id::text = c.item_key
            where c.item_kind = 'pathway_section' and c.checker_kind = 'ai' and c.result = 'confirmed'
              and d.topic in ('paying', 'training')) >= 6,
  'each section has a recorded AI check');
select is((select count(*)::int from private.content_review_targets() where item_kind = 'pathway_section'), 368,
  'each section is on the review list (the other states'' 350 since 20261213460000)');
select ok(not has_table_privilege('anon', 'private.pathway_directory_versions', 'select'), 'visitors cannot read the table');
select ok(not has_table_privilege('authenticated', 'private.pathway_directory_versions', 'select'), 'learners cannot read the table');
select ok(has_function_privilege('anon', 'public.get_pathway_directory(text, text)', 'execute'), 'visitors can call the read');
select ok(not has_function_privilege('authenticated', 'public.publish_pathway_directory(jsonb)', 'execute'), 'learners cannot publish');
select ok(has_function_privilege('service_role', 'public.publish_pathway_directory(jsonb)', 'execute'), 'the service role publishes');

-- Published sections are kept.
select throws_ok($$update private.pathway_directory_versions set title = 'Changed' where section_key = 'federal-aid'$$,
  '42501', null, 'a published section cannot be edited');
select throws_ok($$delete from private.pathway_directory_versions where section_key = 'federal-aid'$$,
  '42501', null, 'a published section cannot be deleted');
select throws_ok($$select public.publish_pathway_directory('{"schema_version": 2}'::jsonb)$$,
  '22023', null, 'a wrong manifest is refused');
select throws_ok($$insert into private.pathway_directory_versions
    (section_key, revision, position, topic, region, title, summary, volatility_class, entries, sources)
  values ('bad', 1, 9, 'paying', 'US', 'Bad section', 'Bad.', 'V3',
          '[{"id": "x", "title": "Bad", "text": "No link url", "link": {"title": "Missing url"}}]',
          '[{"title": "A source", "url": "https://example.org/"}]')$$,
  '23514', null, 'an entry link needs a url');

-- Off: nothing, for everyone (turned off here for these checks).
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'content.pathway_directory';
select pg_temp.as_visitor();
set local role anon;
select is(public.get_pathway_directory('paying'), '[]'::jsonb, 'off: a visitor gets nothing');
reset role;
select pg_temp.as_user('cf600000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.get_pathway_directory(), '[]'::jsonb, 'off: a signed-in learner gets nothing');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'content.pathway_directory';

-- On: the same sections for a visitor, a guest and a signed-in learner.
select pg_temp.as_visitor();
set local role anon;
select is(jsonb_array_length(public.get_pathway_directory('paying')), 6, 'on: a visitor sees the six aid sections');
select is(public.get_pathway_directory('paying')->1->>'region', 'FL', 'the Florida section is marked FL');
select is(public.get_pathway_directory('paying')->5->>'key', 'aid-scam-rules', 'the scam rules come last');
select is(public.get_pathway_directory('paying')->2->'entries'->1->'dates'->0->>'date', '2027-06-30', 'a state deadline (Alaska) carries its date');
select is(jsonb_array_length(public.get_pathway_directory('training')), 2, 'on: a visitor sees the two training sections');
select is(public.get_pathway_directory('training')->0->>'key', 'training-finders', 'the national finders come first');
select is(public.get_pathway_directory('training')->1->>'region', 'FL', 'the Florida training section is marked FL');
select is(public.get_pathway_directory('licences'), '[]'::jsonb, 'licence sections stay hidden while Put it to use is off');
select throws_ok($$select public.get_pathway_directory('pets')$$, '22023', 'unknown_topic', 'an unknown topic is refused');
reset role;
-- The ids come from the private table, so this one reads as the owner with a visitor's claims.
select is((select count(*)::int from jsonb_array_elements(public.get_content_freshness('pathway_section',
  array(select id::text from private.pathway_directory_versions
         where publication_status = 'published' and region in ('US', 'FL')))) x
   where x->>'status' = 'current' and x->'last_check'->>'checker_kind' = 'ai'), 18,
  'each section has a current freshness label naming the AI check');
select pg_temp.as_user('cf600000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(jsonb_array_length(public.get_pathway_directory('paying')), 6, 'a guest sees them');
reset role;
select pg_temp.as_user('cf600000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(jsonb_array_length(public.get_pathway_directory()), 8, 'a signed-in learner sees all eight (Put it to use is off)');
reset role;

select * from finish();
rollback;
