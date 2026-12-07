-- pgTAP: one review list for every fact-bearing item (migration 20261213110000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(27);

insert into auth.users (id, email) values
  ('cd000000-0000-4000-8000-000000000001', 'review-owner@example.invalid'),
  ('cd000000-0000-4000-8000-000000000002', 'review-learner@example.invalid')
on conflict (id) do nothing;
insert into public.users (id, email) values
  ('cd000000-0000-4000-8000-000000000001', 'review-owner@example.invalid'),
  ('cd000000-0000-4000-8000-000000000002', 'review-learner@example.invalid')
on conflict do nothing;
insert into public.moderation_roles (user_id, role) values ('cd000000-0000-4000-8000-000000000001', 'admin');

-- An official link checked seven months ago (due), one checked today.
insert into public.catalog_intake_candidates (source_namespace, source_key, destination_type, title, issuer_name, issuer_url, source_url, jurisdiction, review_status, publication_status, source_rights, verified_at)
values
  ('fr4_fixture', 'old-link', 'professional_license', 'Example Old Licence', 'Example Board', 'https://example.org/old', 'https://example.org/old', 'US-FL', 'approved', 'published', 'approved_for_display', now() - interval '7 months'),
  ('fr4_fixture', 'new-link', 'professional_license', 'Example New Licence', 'Example Board', 'https://example.org/new', 'https://example.org/new', 'US-FL', 'approved', 'published', 'approved_for_display', now());
insert into public.catalog_verified_destinations (source_namespace, source_key, destination_type, title, issuer_name, jurisdiction, official_url, verification_note, verified_at)
values
  ('fr4_fixture', 'old-link', 'professional_license', 'Example Old Licence', 'Example Board', 'US-FL', 'https://example.org/old',
   'The board name and official link were verified for this disposable fixture only.', now() - interval '7 months'),
  ('fr4_fixture', 'new-link', 'professional_license', 'Example New Licence', 'Example Board', 'US-FL', 'https://example.org/new',
   'The board name and official link were verified for this disposable fixture only.', now());

insert into public.learning_targets (id, target_type, title, slug, status, is_public, is_official) values
  ('cd000000-0000-4000-8000-000000000010', 'standardized_exam', 'Review Exam', 'cd-review-exam', 'published', true, true);
insert into public.target_versions (id, target_id, version_code, status) values
  ('cd000000-0000-4000-8000-000000000011', 'cd000000-0000-4000-8000-000000000010', 'R1', 'draft');
update public.target_versions set status = 'review_ready' where id = 'cd000000-0000-4000-8000-000000000011';
update public.target_versions set status = 'published' where id = 'cd000000-0000-4000-8000-000000000011';
insert into private.target_version_freshness (target_version_id, volatility_class, review_by) values
  ('cd000000-0000-4000-8000-000000000011', 'V1', current_date + 30);

create function pg_temp.src() returns jsonb language sql as $$
  select '[{"title": "Example Board", "url": "https://example.org/old"}]'::jsonb
$$;
create function pg_temp.open_items(p_key text) returns int language sql as $$
  select count(*)::int from private.curriculum_refresh_items where item_key = p_key and status = 'open'
$$;

-- Who may do what.
select ok(not has_function_privilege('authenticated', 'public.raise_due_content_review_items()', 'execute'),
  'learners cannot raise review items');
select ok(not has_function_privilege('anon', 'public.list_content_links_for_check()', 'execute'),
  'guests cannot list the links being checked');
select ok(not has_function_privilege('authenticated', 'public.report_content_link_broken(text,text,text,text)', 'execute'),
  'learners cannot report a link as broken through the checker');
select ok(has_function_privilege('service_role', 'public.report_content_link_broken(text,text,text,text)', 'execute'),
  'the link checker can');
select ok(not has_function_privilege('authenticated', 'private.content_review_targets()', 'execute'),
  'the internal item list is not callable by learners');

-- Course rows keep working as before.
insert into private.curriculum_refresh_items (target_version_id, reason, detail) values
  ('cd000000-0000-4000-8000-000000000011', 'review_due', 'pgTAP fixture');
select is((select item_kind || ':' || item_key from private.curriculum_refresh_items
            where target_version_id = 'cd000000-0000-4000-8000-000000000011'),
  'target_version:cd000000-0000-4000-8000-000000000011', 'a course item gets its kind and key filled in');
select throws_ok($$ insert into private.curriculum_refresh_items (item_kind, item_key, target_version_id, reason)
  values ('official_link', 'fr4_fixture/old-link', 'cd000000-0000-4000-8000-000000000011', 'review_due') $$,
  '23514', null, 'a link item cannot point at a course version');
select throws_ok($$ insert into private.curriculum_refresh_items (item_kind, item_key, reason)
  values ('official_link', 'fr4_fixture/old-link', 'looks_wrong') $$,
  '23514', null, 'only the known reasons are accepted');

-- The daily job raises due links once.
select is((select check_by from private.content_review_targets() where item_key = 'fr4_fixture/old-link'),
  ((now() - interval '7 months') at time zone 'UTC' + interval '6 months')::date,
  'an unchecked link is due six months after it was verified');
select ok(public.raise_due_content_review_items() >= 1, 'a link past its check-by date is raised');
select is(pg_temp.open_items('fr4_fixture/old-link'), 1, 'the due link is on the list');
select is(pg_temp.open_items('fr4_fixture/new-link'), 0, 'a link checked today is not');
select is(public.raise_due_content_review_items(), 0, 'only one open item per item and reason');

-- The monthly link check.
select ok(public.list_content_links_for_check() @> '[{"item_key": "fr4_fixture/new-link", "url": "https://example.org/new"}]'::jsonb,
  'the link checker gets each published link');
select is(public.report_content_link_broken('official_link', 'fr4_fixture/new-link', 'https://example.org/new', 'HTTP 404'),
  1, 'a link that no longer answers goes on the list');
select is(public.report_content_link_broken('official_link', 'fr4_fixture/new-link', 'https://example.org/new', 'HTTP 404'),
  0, 'a second report of the same link is the same item');
select throws_ok($$ select public.report_content_link_broken('official_link', 'fr4_fixture/new-link', 'https://example.org/stale', 'HTTP 404') $$,
  '22023', null, 'a report about a link the item no longer uses is refused');
select is((select detail from private.curriculum_refresh_items where item_key = 'fr4_fixture/new-link' and reason = 'link_broken'),
  'https://example.org/new did not answer: HTTP 404', 'the item says which link failed and how');

-- A check resolves the items and keeps its result.
select is((public.record_content_check('official_link', 'fr4_fixture/old-link', 'ai', 'AI assistant (pgTAP)',
  'Opened the board page and compared the name', pg_temp.src(), 'confirmed'))->>'resolved_items',
  '1', 'confirming a link resolves its review item');
select is((select last_result from private.curriculum_refresh_items where item_key = 'fr4_fixture/old-link'),
  'confirmed', 'the item keeps the result');
select is(public.raise_due_content_review_items(), 0, 'a confirmed link is not due again');

select is((public.record_content_check('official_link', 'fr4_fixture/new-link', 'ai', 'AI assistant (pgTAP)',
  'The board page is gone and no replacement was found', pg_temp.src(), 'could_not_confirm'))->>'resolved_items',
  '0', 'an unconfirmed check resolves nothing');
select is(pg_temp.open_items('fr4_fixture/new-link'), 2, 'an unconfirmed link stays on the list, now also as review due');
select is((select count(*)::int from private.curriculum_refresh_items
            where item_key = 'fr4_fixture/new-link' and status = 'open' and last_result = 'could_not_confirm'),
  2, 'and every open item says it could not be confirmed');

-- The owner view.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'cd000000-0000-4000-8000-000000000001', true);
select ok(public.get_curriculum_freshness()->'open_items' @>
  '[{"item_kind": "official_link", "label": "Example New Licence (Example Board)", "reason": "link_broken", "last_result": "could_not_confirm", "report_count": 1}]'::jsonb,
  'the owner sees link items with a label, reason and result');
select ok(public.get_curriculum_freshness()->'checked_items' @>
  '[{"item_key": "fr4_fixture/old-link", "url": "https://example.org/old"}]'::jsonb,
  'the owner sees every checked link with its check-by date');
select set_config('request.jwt.claim.sub', 'cd000000-0000-4000-8000-000000000002', true);
select throws_ok($$ select public.get_curriculum_freshness() $$, '42501', null, 'the owner view stays admin-only');
reset role;

select * from finish();
rollback;
