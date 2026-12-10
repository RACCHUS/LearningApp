-- pgTAP: readiness checklists (next-steps plan NS-1, migration 20261213250000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(39);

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
  ('cf000000-0000-4000-8000-000000000001', 'ns1-learner@example.invalid', false),
  ('cf000000-0000-4000-8000-000000000002', null, true)
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('cf000000-0000-4000-8000-000000000001', 'ns1-learner@example.invalid')
on conflict do nothing;

-- The switch and the content.
-- Seeded off by 20261213250000, turned on by 20261213280000.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'learning.readiness_checklists'),
  'the readiness checklists switch is on');
select is((select count(*)::int from private.site_feature_change_audit as a
             join private.site_feature_controls as c using (feature_key)
            where a.feature_key = 'learning.readiness_checklists'
              and a.new_revision = c.revision
              and a.reason like '%migration 20261213280000%'), 1,
  'turning it on was recorded once');
select is((select count(*)::int from private.readiness_checklist_versions where publication_status = 'published'), 6,
  'six checklists are published');
select is((select count(*)::int from private.content_checks c
             join private.readiness_checklist_versions r on r.id::text = c.item_key
            where c.item_kind = 'readiness_checklist' and c.checker_kind = 'ai' and c.result = 'confirmed'
              and r.publication_status = 'published'), 6,
  'each published checklist has a recorded AI check');
select is((select check_by from private.content_checks c
             join private.readiness_checklist_versions r on r.id::text = c.item_key
            where c.item_kind = 'readiness_checklist' and r.checklist_key = 'fafsa'
              and r.publication_status = 'published'), '2027-09-30'::date,
  'the FAFSA checklist keeps the check-by date it was given');

-- Who may do what.
select ok(not has_table_privilege('anon', 'private.readiness_checklist_versions', 'select'),
  'visitors cannot read the table');
select ok(not has_table_privilege('authenticated', 'private.readiness_checklist_versions', 'select'),
  'learners cannot read the table');
select ok(has_function_privilege('anon', 'public.get_readiness_checklists()', 'execute'),
  'visitors can call the read');
select ok(has_function_privilege('authenticated', 'public.get_readiness_checklists()', 'execute'),
  'learners can call the read');
select ok(not has_function_privilege('anon', 'public.publish_readiness_checklists(jsonb)', 'execute'),
  'visitors cannot publish');
select ok(not has_function_privilege('authenticated', 'public.publish_readiness_checklists(jsonb)', 'execute'),
  'learners cannot publish');
select ok(has_function_privilege('service_role', 'public.publish_readiness_checklists(jsonb)', 'execute'),
  'the service role can publish');

-- Switch off: every caller gets an empty list.
update private.site_feature_controls set enabled = false, release_ready = false
  where feature_key = 'learning.readiness_checklists';
select pg_temp.as_visitor();
set local role anon;
select is(public.get_readiness_checklists(), '[]'::jsonb, 'switch off: a visitor gets nothing');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(public.get_readiness_checklists(), '[]'::jsonb, 'switch off: a guest gets nothing');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(public.get_readiness_checklists(), '[]'::jsonb, 'switch off: a signed-in learner gets nothing');
reset role;

-- Enabled but not release-ready still counts as off.
update private.site_feature_controls set enabled = true where feature_key = 'learning.readiness_checklists';
select pg_temp.as_visitor();
set local role anon;
select is(public.get_readiness_checklists(), '[]'::jsonb, 'enabled but not release-ready: still nothing');
reset role;

update private.site_feature_controls set enabled = true, release_ready = true
  where feature_key = 'learning.readiness_checklists';

-- Switch on.
select pg_temp.as_visitor();
set local role anon;
select is(jsonb_array_length(public.get_readiness_checklists()), 6, 'switch on: a visitor gets six checklists');
select is((select array_agg(e->>'key' order by e->>'key') from jsonb_array_elements(public.get_readiness_checklists()) e),
  array['applying-for-a-job', 'applying-for-a-scholarship', 'applying-to-college', 'fafsa', 'starting-a-job',
        'training-or-apprenticeship'],
  'the six checklists are the planned ones');
select ok((select bool_and(e ? 'id' and e ? 'items' and e ? 'sources' and e ? 'suggested_for' and e ? 'revision')
             from jsonb_array_elements(public.get_readiness_checklists()) e),
  'each checklist carries its id, items, sources, goal types and revision');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000002', true);
set local role authenticated;
select is(jsonb_array_length(public.get_readiness_checklists()), 6, 'switch on: a guest gets six checklists');
reset role;
select pg_temp.as_user('cf000000-0000-4000-8000-000000000001', false);
set local role authenticated;
select is(jsonb_array_length(public.get_readiness_checklists()), 6, 'switch on: a signed-in learner gets six');
reset role;

-- Published revisions are kept as they are.
select throws_ok($$ update private.readiness_checklist_versions set title = 'Changed'
                     where checklist_key = 'fafsa' $$,
  '42501', null, 'a published revision cannot be edited');
select throws_ok($$ delete from private.readiness_checklist_versions where checklist_key = 'fafsa' $$,
  '42501', null, 'a revision cannot be deleted');
select throws_ok($$ insert into private.readiness_checklist_versions
                      (checklist_key, revision, title, summary, volatility_class, items, sources)
                    values ('bad-items', 1, 'Bad items', 'Items with an unknown field.', 'V3',
                            '[{"id":"a","text":"Do this","extra":1}]', '[]') $$,
  '23514', null, 'items with unknown fields are refused');
select throws_ok($$ insert into private.readiness_checklist_versions
                      (checklist_key, revision, title, summary, volatility_class, items, sources)
                    values ('bad-items', 1, 'Bad items', 'Two items with one id.', 'V3',
                            '[{"id":"a","text":"Do this"},{"id":"a","text":"Do that"}]', '[]') $$,
  '23514', null, 'two items with the same id are refused');
select throws_ok($$ insert into private.readiness_checklist_versions
                      (checklist_key, revision, title, summary, volatility_class, items, sources)
                    values ('bad-items', 1, 'Bad items', 'A condition nobody shows.', 'V3',
                            '[{"id":"a","text":"Do this","only_if":"over_65"}]', '[]') $$,
  '23514', null, 'an unknown condition is refused');

-- Publishing again with the same content changes nothing; changed content needs a new revision.
select is(public.publish_readiness_checklists(
            (select jsonb_build_object('schema_version', 1,
                      'check', jsonb_build_object('checked_at', '2026-12-08', 'checker_kind', 'ai',
                                                  'checker_label', 'AI assistant', 'method', 'Compared again.'),
                      'checklists', jsonb_build_array(jsonb_build_object(
                         'key', checklist_key, 'revision', revision, 'title', title, 'summary', summary,
                         'suggested_for', to_jsonb(suggested_for), 'volatility_class', volatility_class,
                         'check_by', '2027-09-30', 'items', items, 'sources', sources)))
               from private.readiness_checklist_versions where checklist_key = 'fafsa' and publication_status = 'published'))->>'unchanged',
  '1', 'publishing the same revision again changes nothing');
select throws_ok($$ select public.publish_readiness_checklists(
            (select jsonb_build_object('schema_version', 1,
                      'check', jsonb_build_object('checked_at', '2026-12-08', 'checker_kind', 'ai',
                                                  'checker_label', 'AI assistant', 'method', 'Compared again.'),
                      'checklists', jsonb_build_array(jsonb_build_object(
                         'key', checklist_key, 'revision', revision, 'title', 'A different title',
                         'summary', summary, 'suggested_for', to_jsonb(suggested_for),
                         'volatility_class', volatility_class, 'check_by', '2027-09-30',
                         'items', items, 'sources', sources)))
               from private.readiness_checklist_versions where checklist_key = 'fafsa' and publication_status = 'published')) $$,
  '22023', null, 'changed content under the same revision is refused');

create temp table old_fafsa as
  select id from private.readiness_checklist_versions where checklist_key = 'fafsa' and publication_status = 'published';
select is(public.publish_readiness_checklists(
            (select jsonb_build_object('schema_version', 1,
                      'check', jsonb_build_object('checked_at', '2026-12-08', 'checker_kind', 'person',
                                                  'checker_label', 'Test reviewer', 'method', 'Compared again.'),
                      'checklists', jsonb_build_array(jsonb_build_object(
                         'key', checklist_key, 'revision', revision + 1, 'title', 'Filling out the FAFSA, again',
                         'summary', summary, 'suggested_for', to_jsonb(suggested_for),
                         'volatility_class', volatility_class, 'check_by', '2027-09-30',
                         'items', items, 'sources', sources)))
               from private.readiness_checklist_versions where checklist_key = 'fafsa' and publication_status = 'published'))->>'published',
  '1', 'a new revision is published');
select is((select publication_status from private.readiness_checklist_versions where id = (select id from old_fafsa)),
  'retired', 'and the revision it replaces is retired');
select is((select count(*)::int from private.readiness_checklist_versions
            where checklist_key = 'fafsa' and publication_status = 'published'), 1,
  'one published revision per checklist');

-- Freshness: labels, the review list and reports know the new kind.
create temp table new_fafsa as
  select id from private.readiness_checklist_versions where checklist_key = 'fafsa' and publication_status = 'published';
grant select on old_fafsa, new_fafsa to anon, authenticated;
select pg_temp.as_visitor();
set local role anon;
select is((select count(*)::int from jsonb_array_elements(
             public.get_content_freshness('readiness_checklist', array[(select id::text from new_fafsa)]))), 1,
  'the freshness label read knows checklists');
select is((public.get_content_freshness('readiness_checklist', array[(select id::text from old_fafsa)])),
  '[]'::jsonb, 'a retired revision has no label');
reset role;
select is((select count(*)::int from private.content_review_targets() where item_kind = 'readiness_checklist'), 6,
  'every published checklist is on the review list');
select is((select count(*)::int from (select item_kind, item_key from private.content_review_targets()
                                        group by 1, 2 having count(*) > 1) d), 0,
  'the review list still has one row per item');
select pg_temp.as_visitor();
set local role anon;
select is(public.report_content_out_of_date('readiness_checklist', (select id::text from new_fafsa),
            'source_differs')->>'status', 'sent', 'a visitor can report a checklist as out of date');
select throws_ok(format($$ select public.report_content_out_of_date('readiness_checklist', %L, 'other') $$,
                        (select id::text from old_fafsa)),
  '22023', 'unknown_item', 'a retired revision cannot be reported');
reset role;
select is((select count(*)::int from private.curriculum_refresh_items
            where item_kind = 'readiness_checklist' and reason = 'learner_report' and status = 'open'), 1,
  'the report joins the review list');
select throws_ok($$ select public.record_content_check('readiness_checklist', 'cf000000-0000-4000-8000-0000000000ff',
                     'ai', 'AI assistant', 'Compared.', '[]', 'confirmed') $$,
  '22023', 'Unknown readiness checklist', 'a check of an unknown checklist is refused');

select * from finish();
rollback;
