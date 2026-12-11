-- pgTAP: Put it to use and What I've learned (next steps plan NS-9 and NS-10, migration 20261213370000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(44);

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
  ('cf900000-0000-4000-8000-000000000001', 'ns9-learner@example.invalid', false),
  ('cf900000-0000-4000-8000-000000000002', null, true),
  ('cf900000-0000-4000-8000-000000000003', 'ns9-other@example.invalid', false),
  ('cf900000-0000-4000-8000-000000000004', 'ns9-parent@example.invalid', false),
  ('cf900000-0000-4000-8000-000000000005', 'ns9-child@example.invalid', false)
on conflict (id) do nothing;
insert into private.child_profiles (parent_id, child_id, claimed_at, display_name, birth_year, birth_month, consent_version)
values ('cf900000-0000-4000-8000-000000000004', 'cf900000-0000-4000-8000-000000000005', now(),
        'Kid', 2016, 1, 'child-profiles-2026-12-07');

-- The switches: on since 20261213380000 (owner's yes, 2026-12-10), with an audit row each.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'learning.put_it_to_use')
          and (select enabled and release_ready from private.site_feature_controls
            where feature_key = 'learning.learned_items'), 'both switches are on after the activation');
select is((select count(*)::int from private.site_feature_change_audit
            where feature_key in ('learning.put_it_to_use', 'learning.learned_items')
              and next_enabled and reason like '%20261213380000%'), 2,
  'the activation left one audit row per switch');
select ok(coalesce((public.get_site_feature_snapshot() -> 'learning.put_it_to_use' ->> 'enabled')::boolean, false),
  'the public snapshot reports Put it to use on');
-- The rest of this file checks both states: turn both off here first.
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key in ('learning.put_it_to_use', 'learning.learned_items');

-- The directory: ten new sections, each with an AI check, behind the switch.
select is((select count(*)::int from private.pathway_directory_versions where publication_status = 'published' and region in ('US', 'FL')), 18,
  'eighteen sections are published (two state FAFSA deadline sections since 20261213440000)');
select is((select array_agg(section_key order by position) from private.pathway_directory_versions
            where publication_status = 'published' and topic not in ('paying', 'training') and region in ('US', 'FL')),
  array['job-sites', 'florida-job-sites', 'entrance-tests', 'florida-school', 'licence-after-exam',
        'florida-licences', 'start-a-business', 'florida-business', 'find-your-people', 'florida-hobbies'],
  'the ten new sections, in the manifest''s order');
select is((select count(*)::int from private.content_checks c
             join private.pathway_directory_versions d on d.id::text = c.item_key
            where c.item_kind = 'pathway_section' and c.checker_kind = 'ai' and c.result = 'confirmed'
              and d.topic not in ('paying', 'training') and d.region in ('US', 'FL')), 10,
  'each new section has a recorded AI check');
select ok((select bool_and(e ? 'fallback') from private.pathway_directory_versions d,
             jsonb_array_elements(d.entries) e
            where d.section_key = 'job-sites' and e ? 'link'),
  'each linked job-site entry says what to do if the link does not open');
select throws_ok($$insert into private.pathway_directory_versions
    (section_key, revision, position, topic, region, title, summary, volatility_class, entries, sources)
  values ('bad', 1, 99, 'jobs', 'US', 'Bad section', 'Bad.', 'V3',
          '[{"id": "x", "title": "Bad", "text": "Fallback too short", "fallback": "x",
             "link": {"title": "Somewhere", "url": "https://example.org/"}}]',
          '[{"title": "A source", "url": "https://example.org/"}]')$$,
  '23514', null, 'a fallback line must be a real sentence');
select throws_ok($$insert into private.pathway_directory_versions
    (section_key, revision, position, topic, region, title, summary, volatility_class, entries, sources)
  values ('bad', 1, 99, 'pets', 'US', 'Bad section', 'Bad.', 'V3',
          '[{"id": "x", "title": "Bad", "text": "Wrong topic."}]',
          '[{"title": "A source", "url": "https://example.org/"}]')$$,
  '23514', null, 'an unknown topic is refused by the table');

select pg_temp.as_visitor();
set local role anon;
select is(public.get_pathway_directory('jobs'), '[]'::jsonb, 'off: a visitor gets no job sites');
select is(jsonb_array_length(public.get_pathway_directory()), 8, 'off: the whole directory is the paying and training sections');
select is(jsonb_array_length(public.get_pathway_directory('paying')), 6, 'off: paying for school is unchanged');
select throws_ok($$select public.get_pathway_directory('pets')$$, '22023', 'unknown_topic', 'an unknown topic is refused');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'learning.put_it_to_use';

select pg_temp.as_visitor();
set local role anon;
select is(jsonb_array_length(public.get_pathway_directory()), 18, 'on: a visitor sees all eighteen');
select is(jsonb_array_length(public.get_pathway_directory('jobs')), 2, 'on: two job sections');
select is(jsonb_array_length(public.get_pathway_directory('school')), 2, 'on: two school sections');
select is(jsonb_array_length(public.get_pathway_directory('licences')), 2, 'on: two licence sections');
select is(jsonb_array_length(public.get_pathway_directory('business')), 2, 'on: two business sections');
select is(jsonb_array_length(public.get_pathway_directory('hobbies')), 2, 'on: two hobby sections');
select is(public.get_pathway_directory('licences')->1->>'region', 'FL', 'the Florida licence section is marked FL');
reset role;
select pg_temp.as_user('cf900000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(jsonb_array_length(public.get_pathway_directory('business')), 2, 'on: a guest sees them');
reset role;

-- What I've learned: who may call what.
select ok(not has_table_privilege('anon', 'public.learner_learned_items', 'select'), 'visitors cannot read the list');
select ok(not has_table_privilege('authenticated', 'public.learner_learned_items', 'insert'), 'learners cannot insert directly');
select ok(not has_table_privilege('authenticated', 'public.learner_learned_items', 'update'), 'learners cannot update directly');
select ok(not has_function_privilege('anon', 'public.save_learned_item(text, text, text, date, text, uuid)', 'execute'),
  'visitors cannot save');
select ok(not has_function_privilege('anon', 'public.delete_learned_item(uuid)', 'execute'), 'visitors cannot delete');

-- Off: saving is refused.
select pg_temp.as_user('cf900000-0000-4000-8000-000000000001', false);
set local role authenticated;
select throws_ok($$select public.save_learned_item('CNA certificate', 'certificate')$$, '42501', 'feature_disabled',
  'off: saving is refused');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'learning.learned_items';

-- On: a signed-in learner adds, edits and reads only their own.
select pg_temp.as_user('cf900000-0000-4000-8000-000000000001', false);
set local role authenticated;
select lives_ok($$select public.save_learned_item('CNA certificate', 'certificate', ' Valencia College ',
  date '2026-05-17', 'finished')$$, 'a signed-in learner adds an item');
select is((select place || ' ' || finished_on::text from public.learner_learned_items),
  'Valencia College 2026-05-01', 'the place is trimmed and the date kept as its month');
select lives_ok($$select public.save_learned_item('CNA certificate (Florida)', 'licence', null, null, 'almost',
  (select id from public.learner_learned_items limit 1))$$, 'they edit it');
select is((select title || ' ' || kind || ' ' || status || ' ' || coalesce(place, '-') from public.learner_learned_items),
  'CNA certificate (Florida) licence almost -', 'the edit is saved');
select throws_ok($$select public.save_learned_item('Excel course', 'course', null, null, 'finished',
  'cf900000-0000-4000-8000-0000000000ff')$$, 'P0002', 'item_not_found', 'editing an unknown item is refused');
select throws_ok($$select public.save_learned_item('x')$$, '23514', null, 'a one-letter title is refused');
select throws_ok($$select public.save_learned_item('Something', 'spaceship')$$, '23514', null, 'an unknown kind is refused');
reset role;

-- Another learner who somehow knows the item's id.
select set_config('test.item', (select id::text from public.learner_learned_items
  where user_id = 'cf900000-0000-4000-8000-000000000001'), true);
select pg_temp.as_user('cf900000-0000-4000-8000-000000000003', false);
set local role authenticated;
select is((select count(*)::int from public.learner_learned_items), 0, 'another learner cannot see it');
select is(public.delete_learned_item(current_setting('test.item')::uuid), false, 'or delete it');
select throws_ok($$select public.save_learned_item('Stolen', 'other', null, null, 'finished',
  current_setting('test.item')::uuid)$$, 'P0002', 'item_not_found', 'or edit it');
reset role;
select is((select count(*)::int from public.learner_learned_items
            where user_id = 'cf900000-0000-4000-8000-000000000001'), 1, 'the owner''s item is still there');

-- Guests and children keep their list in the browser, never here.
select pg_temp.as_user('cf900000-0000-4000-8000-000000000002', true);
set local role authenticated;
select throws_ok($$select public.save_learned_item('Guest item')$$, '42501', 'account_required', 'a guest is refused');
reset role;
select pg_temp.as_user('cf900000-0000-4000-8000-000000000005', false);
set local role authenticated;
select throws_ok($$select public.save_learned_item('Child item')$$, '42501', 'account_required',
  'a child''s profile is refused');
reset role;

-- At most fifty.
select pg_temp.as_user('cf900000-0000-4000-8000-000000000003', false);
set local role authenticated;
select lives_ok($$select public.save_learned_item('Item ' || n) from generate_series(1, 50) n$$, 'fifty items fit');
select throws_ok($$select public.save_learned_item('One too many')$$, '54000', 'item_limit', 'the fifty-first is refused');
reset role;

-- Off again: deleting still works, and the rows are kept until then.
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.learned_items';
select pg_temp.as_user('cf900000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.delete_learned_item((select id from public.learner_learned_items limit 1)), true,
  'off: the owner can still delete');
reset role;

-- Deleting the account removes the list.
delete from auth.users where id = 'cf900000-0000-4000-8000-000000000003';
select is((select count(*)::int from public.learner_learned_items
            where user_id = 'cf900000-0000-4000-8000-000000000003'), 0, 'deleting the account removes the list');

select * from finish();
rollback;
