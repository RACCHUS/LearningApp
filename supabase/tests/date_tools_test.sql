-- pgTAP: date tools (migration 20261213420000): dates in checked content,
-- repeating dates and 60/90-day lead times behind learning.date_tools.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(30);

create function pg_temp.as_user(p_id text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_id, 'role', 'authenticated', 'is_anonymous', false)::text, true);
  select set_config('request.jwt.claim.sub', p_id, true);
$$;

insert into auth.users (id, email, is_anonymous) values
  ('da700000-0000-4000-8000-000000000001', 'date-tools@example.invalid', false)
on conflict (id) do nothing;

-- The switch: seeded off in 20261213420000, turned on in 20261213430000.
select ok((select enabled and release_ready from private.site_feature_controls
            where feature_key = 'learning.date_tools'), 'date tools are on (owner-approved 2026-12-10)');
select is((select count(*)::int from private.site_feature_change_audit
            where feature_key = 'learning.date_tools' and next_enabled and actor_id is null
              and reason like '%20261213430000%'), 1, 'turning them on was recorded once');

-- Dates in checked content.
select ok(private.content_dates_valid('[{"title": "Federal FAFSA deadline", "date": "2028-06-30"}]'), 'a date is valid');
select ok(not private.content_dates_valid('[]'), 'an empty list is not');
select ok(not private.content_dates_valid('[{"title": "Deadline", "date": "2028-02-30"}]'), 'a day that does not exist is not');
select ok(not private.content_dates_valid('[{"title": "Deadline", "date": "30 June 2028"}]'), 'only YYYY-MM-DD');
select ok(not private.content_dates_valid('[{"title": "x", "date": "2028-06-30"}]'), 'a title needs 3 characters');
select ok(not private.content_dates_valid('[{"title": "Deadline", "date": "2028-06-30", "url": "https://x.gov/"}]'),
  'only title and date');
select ok(not private.content_dates_valid(
  '[{"title":"A deadline","date":"2028-01-01"},{"title":"A deadline","date":"2028-01-02"},{"title":"A deadline","date":"2028-01-03"},{"title":"A deadline","date":"2028-01-04"}]'),
  'at most three');
select ok(not private.pathway_directory_entries_valid('[{"id": "a", "title": "Entry", "text": "Some text", "dates": []}]'),
  'the directory refuses a bad dates list');
select ok(not private.readiness_checklist_items_valid('[{"id": "a", "text": "Some text", "dates": [{"title": "Deadline"}]}]'),
  'the checklists refuse a bad dates list');
select is((select e->'dates'->0->>'date' from private.pathway_directory_versions v, jsonb_array_elements(v.entries) e
            where v.section_key = 'florida-aid' and v.publication_status = 'published' and e->>'id' = 'florida-fafsa-deadline'),
  '2027-05-15', 'Florida''s FAFSA deadline is published as a date (florida-aid revision 2)');
select is((select revision from private.pathway_directory_versions
            where section_key = 'federal-aid' and publication_status = 'published'), 2, 'federal-aid is at revision 2');
select is((select sum(jsonb_array_length(entries))::int from private.pathway_directory_versions
            where section_key in ('state-aid-deadlines-a-m', 'state-aid-deadlines-m-w')
              and publication_status = 'published'), 52, 'every state, DC and the territories have a FAFSA entry');
select is((select jsonb_array_length(i->'dates') from private.readiness_checklist_versions v, jsonb_array_elements(v.items) i
            where v.checklist_key = 'fafsa' and v.publication_status = 'published' and i->>'id' = 'deadlines'),
  2, 'the FAFSA checklist offers its two deadlines (revision 2)');

-- Reminders: repeats and long lead times need the switch.
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key in ('learning.deadline_reminders', 'learning.study_reminders');
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.date_tools';
select pg_temp.as_user('da700000-0000-4000-8000-000000000001');
set local role authenticated;
select is((public.save_deadline_reminder('FAFSA', current_date + 30, '{7,1}', 'UTC') ->> 'repeat_months'), null,
  'the app''s existing call still works and does not repeat');
select throws_ok($$select public.save_deadline_reminder('Renew licence', current_date + 200, '{90,30}', 'UTC')$$,
  '42501', 'feature_disabled', 'off: a 90-day lead time is refused');
select throws_ok($$select public.save_deadline_reminder('Renew licence', current_date + 200, '{30}', 'UTC', null, 24::smallint)$$,
  '42501', 'feature_disabled', 'off: a repeat is refused');
reset role;
update private.site_feature_controls set enabled = true, release_ready = true
 where feature_key = 'learning.date_tools';
set local role authenticated;
select is((public.save_deadline_reminder('Renew nursing licence', current_date + 200, '{90,30,7}', 'UTC', null, 24::smallint)
            ->> 'repeat_months'), '24', 'on: a licence renewal repeats every 2 years');
select throws_ok($$select public.save_deadline_reminder('Renew licence', current_date + 200, '{30}', 'UTC', null, 6::smallint)$$,
  '22023', 'invalid_repeat', 'only every 1 to 4 years');
select throws_ok($$select public.save_deadline_reminder('Renew licence', current_date + 200, '{45}', 'UTC')$$,
  '22023', 'invalid_days', 'only the offered lead times');
reset role;
select ok((select next_fire_at = ((due_on - 90) + time '09:00') at time zone 'UTC'
             from public.learner_deadline_reminders where title = 'Renew nursing licence'),
  'the first reminder is 90 days before, at 9 a.m.');

-- The sender moves a passed repeating date on, and keeps it.
update public.learner_deadline_reminders set due_on = current_date - 1, next_fire_at = null
 where title = 'Renew nursing licence';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'nothing is due');
select is((select due_on from public.learner_deadline_reminders where title = 'Renew nursing licence'),
  ((current_date - 1) + interval '24 months')::date, 'the renewal moved on two years');
select ok((select next_fire_at > now() from public.learner_deadline_reminders where title = 'Renew nursing licence'),
  'with its next reminder set');

update public.learner_deadline_reminders set due_on = current_date - 800, next_fire_at = null
 where title = 'Renew nursing licence';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'still nothing due');
select ok((select due_on >= current_date and due_on < current_date + 731
             from public.learner_deadline_reminders where title = 'Renew nursing licence'),
  'a long-passed renewal skips to its next occurrence ahead');

-- Off: a repeating date is neither moved nor deleted; a one-off is deleted as before.
update private.site_feature_controls set enabled = false, release_ready = false
 where feature_key = 'learning.date_tools';
update public.learner_deadline_reminders set due_on = current_date - 40, next_fire_at = null
 where title = 'Renew nursing licence';
update public.learner_deadline_reminders set due_on = current_date - 40, next_fire_at = null
 where title = 'FAFSA';
select is((select count(*)::int from public.claim_due_deadline_reminders(10)), 0, 'off: nothing is sent');
select is((select due_on from public.learner_deadline_reminders where title = 'Renew nursing licence'),
  current_date - 40, 'off: the renewal is kept as it was');
select is((select count(*)::int from public.learner_deadline_reminders where title = 'FAFSA'), 0,
  'a one-off date 40 days past is deleted');

select * from finish();
rollback;
