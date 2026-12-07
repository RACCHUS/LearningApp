-- pgTAP: content checks and the learner freshness read (migration 20261213080000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(34);

insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('cc000000-0000-4000-8000-000000000010', 'standardized_exam', 'Checked Exam', 'cc-checked-exam', 'published', true, true),
  ('cc000000-0000-4000-8000-000000000020', 'standardized_exam', 'Hidden Exam', 'cc-hidden-exam', 'draft', false, false);
insert into public.target_versions (id, target_id, version_code, status) values
  ('cc000000-0000-4000-8000-000000000011', 'cc000000-0000-4000-8000-000000000010', 'C1', 'draft'),
  ('cc000000-0000-4000-8000-000000000012', 'cc000000-0000-4000-8000-000000000010', 'C2', 'draft'),
  ('cc000000-0000-4000-8000-000000000013', 'cc000000-0000-4000-8000-000000000010', 'C3', 'draft'),
  ('cc000000-0000-4000-8000-000000000021', 'cc000000-0000-4000-8000-000000000020', 'H1', 'draft');
update public.target_versions set status = 'review_ready'
  where id in ('cc000000-0000-4000-8000-000000000011', 'cc000000-0000-4000-8000-000000000012',
               'cc000000-0000-4000-8000-000000000021');
update public.target_versions set status = 'published'
  where id in ('cc000000-0000-4000-8000-000000000011', 'cc000000-0000-4000-8000-000000000012',
               'cc000000-0000-4000-8000-000000000021');
insert into private.target_version_freshness (target_version_id, volatility_class, review_by) values
  ('cc000000-0000-4000-8000-000000000012', 'V1', current_date + 30);
insert into private.curriculum_refresh_items (target_version_id, reason, detail) values
  ('cc000000-0000-4000-8000-000000000011', 'review_due', 'pgTAP fixture');

create function pg_temp.src() returns jsonb language sql as $$
  select '[{"title": "Official exam guide", "url": "https://example.org/guide"}]'::jsonb
$$;
create function pg_temp.read(p_key text) returns jsonb language sql as $$
  select e from jsonb_array_elements(public.get_content_freshness('target_version', array[p_key])) e
$$;

-- Who may do what.
select ok(not has_function_privilege('anon', 'public.record_content_check(text,text,text,text,text,jsonb,text,date,timestamptz,text,text,text)', 'execute'),
  'guests cannot record checks');
select ok(not has_function_privilege('authenticated', 'public.record_content_check(text,text,text,text,text,jsonb,text,date,timestamptz,text,text,text)', 'execute'),
  'learners cannot record checks');
select ok(has_function_privilege('service_role', 'public.record_content_check(text,text,text,text,text,jsonb,text,date,timestamptz,text,text,text)', 'execute'),
  'review tooling can record checks');
select ok(has_function_privilege('anon', 'public.get_content_freshness(text,text[])', 'execute'),
  'guests can read freshness');
select ok(not has_table_privilege('authenticated', 'private.content_checks', 'select'),
  'learners cannot read the raw check table');

-- Recording.
select throws_ok($$ select public.record_content_check('lesson', 'x', 'ai', 'AI assistant', 'Compared with the guide',
  pg_temp.src(), 'confirmed') $$, '22023', null, 'unknown item kinds are refused');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant', 'Compared with the guide', pg_temp.src(), 'confirmed') $$,
  '22023', null, 'a version with no freshness class needs one');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant', 'Compared with the guide', pg_temp.src(), 'confirmed', null, null, 'V3') $$,
  '22023', null, 'V3 needs an explicit check-by date');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant', 'Compared with the guide', '[{"title": "Guide", "url": "http://example.org"}]', 'confirmed', null, null, 'V1') $$,
  '23514', null, 'sources must be https');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'robot',
  'AI assistant', 'Compared with the guide', pg_temp.src(), 'confirmed', null, null, 'V1') $$,
  '23514', null, 'checker kind is ai, person or automatic');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant', 'Compared with the guide', pg_temp.src(), 'confirmed', null, now() + interval '1 day', 'V1') $$,
  '22023', null, 'a check cannot be in the future');
select throws_ok($$ select public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant', 'Compared with the guide', pg_temp.src(), 'confirmed', current_date, null, 'V1') $$,
  '22023', null, 'the check-by date must come after the check');

select is((public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'ai',
  'AI assistant (pgTAP)', 'Compared each topic with the guide', pg_temp.src(), 'confirmed',
  null, null, 'V1', 'guide-2026', 'private reviewer note'))->>'check_by',
  (current_date + interval '24 months')::date::text, 'a V1 confirmation is due again in 24 months');
select is((select review_by from private.target_version_freshness
            where target_version_id = 'cc000000-0000-4000-8000-000000000011'),
  (current_date + interval '24 months')::date, 'the check moves the review-by date the daily job uses');
select is((select source_pin from private.target_version_freshness
            where target_version_id = 'cc000000-0000-4000-8000-000000000011'),
  'guide-2026', 'the check records the source edition it pinned');
select is((select status from private.curriculum_refresh_items
            where target_version_id = 'cc000000-0000-4000-8000-000000000011'),
  'resolved', 'a confirmation resolves the open review item');

select throws_ok($$ update private.content_checks set result = 'changed' $$, '42501', null, 'checks cannot be edited');
select throws_ok($$ delete from private.content_checks $$, '42501', null, 'checks cannot be deleted');

-- Reading: switch off.
update private.site_feature_controls set enabled = false where feature_key = 'content.freshness_labels';
select is(public.get_content_freshness('target_version', array['cc000000-0000-4000-8000-000000000011']),
  '[]'::jsonb, 'with the switch off the read returns nothing');

update private.site_feature_controls set enabled = true, release_ready = true
  where feature_key = 'content.freshness_labels';

select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')->>'status', 'current', 'a fresh check reads as current');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')#>>'{last_check,checker_label}', 'AI assistant (pgTAP)',
  'learners see who checked it');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')#>>'{last_check,checker_kind}', 'ai',
  'and whether it was an AI, a person or a script');
select ok(not (pg_temp.read('cc000000-0000-4000-8000-000000000011')->'last_check') ? 'note',
  'the reviewer note stays private');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000012')->>'status', 'not_checked',
  'a dated version with no recorded check says so');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000013'), null, 'draft versions are not returned');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000021'), null, 'versions of private goals are not returned');

set local role anon;
select is(public.get_content_freshness('target_version', array['cc000000-0000-4000-8000-000000000011'])->0->>'status',
  'current', 'guests get the same answer');
reset role;

-- Time passes: overdue items stay readable, with their last check.
update private.target_version_freshness set review_by = current_date
  where target_version_id = 'cc000000-0000-4000-8000-000000000011';
select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')->>'status', 'overdue', 'a passed check-by date reads as overdue');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')#>>'{last_check,result}', 'confirmed',
  'an overdue item still shows its last check');

insert into private.curriculum_refresh_items (target_version_id, reason, detail) values
  ('cc000000-0000-4000-8000-000000000011', 'review_due', 'pgTAP fixture 2');
select is((public.record_content_check('target_version', 'cc000000-0000-4000-8000-000000000011', 'person',
  'Site owner', 'Looked for the current guide; the page was gone', pg_temp.src(), 'could_not_confirm',
  current_date + 14))->>'resolved_items', '0', 'a person can record that a fact could not be confirmed');
select is(pg_temp.read('cc000000-0000-4000-8000-000000000011')->>'status', 'could_not_confirm',
  'an unconfirmed check says so');
select is((select count(*)::int from private.curriculum_refresh_items
            where target_version_id = 'cc000000-0000-4000-8000-000000000011' and status = 'open'),
  1, 'an unconfirmed check leaves the item on the review list');

select throws_ok($$ select public.get_content_freshness('target_version', array_fill('x'::text, array[101])) $$,
  '22023', null, 'at most 100 items per call');

select is((select count(*)::int from public.catalog_verified_destinations d
            where d.publication_status = 'published'
              and not exists (select 1 from private.content_checks c
                               where c.item_kind = 'official_link'
                                 and c.item_key = d.source_namespace || '/' || d.source_key)),
  0, 'every published official link has a recorded check');

select * from finish();
rollback;
