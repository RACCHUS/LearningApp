-- Manager mode, Phase 4 (20261213130000): replies, report and block, every way
-- round the server checks. The switches, signed-out callers and guests, who may
-- reply and who reads a reply, the parent rule for teenagers, report into the
-- moderation queue and what the moderator sees, block both ways (and that it
-- holds with the switch off), leaving and account deletion. All records are
-- synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(91);

-- Turned on by 20261213190000; set back to the seeded state for the checks below.
SELECT is((SELECT count(*)::int FROM private.site_feature_controls
            WHERE feature_key IN ('people.note_replies') AND enabled AND release_ready), 1,
  'Turned on in production by migration 20261213190000');
SELECT is((SELECT count(*)::int FROM private.site_feature_change_audit
            WHERE feature_key IN ('people.note_replies') AND reason LIKE '%migration 20261213190000%'), 1,
  'Turning it on was recorded once');
UPDATE private.site_feature_controls SET enabled = false, release_ready = false
 WHERE feature_key IN ('people.note_replies');

SELECT is((SELECT enabled OR release_ready FROM private.site_feature_controls
            WHERE feature_key = 'people.note_replies'), false,
  'people.note_replies is seeded OFF');

-- 1 Ann (adult, Tia's parent, owner) · 2 Ben (adult) · 3 Tia (15) · 4 guest
-- 5 Nia (adult outsider) · 6 Cal (adult, leaves later) · 7 Mo (moderator)
-- 8 Dee (adult, deletes her account)
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('ab0e0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
CREATE FUNCTION pg_temp.note(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('ab0e0000-0000-4000-8000-0000000002' || lpad(n::text, 2, '0'))::uuid $$;
CREATE FUNCTION pg_temp.grp() RETURNS uuid LANGUAGE sql AS
$$ SELECT 'ab0e0000-0000-4000-8000-000000000101'::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), CASE WHEN n <> 4 THEN 'mmr-' || n || '@example.invalid' END, n = 4
  FROM generate_series(1, 8) AS n;
CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer), pg_temp.note(integer),
  pg_temp.grp() TO authenticated, anon;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
GRANT ALL ON ids TO authenticated, anon;
CREATE FUNCTION pg_temp.id(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v::uuid FROM ids WHERE ids.k = $1 $$;
GRANT EXECUTE ON FUNCTION pg_temp.id(text) TO authenticated, anon;

-- Group: Ann, Ben, Tia, Cal, Dee; everyone shares everything; Ann is Tia's
-- parent and approved Ben for Tia. Nia is in no group.
INSERT INTO private.manager_age_statements (user_id, birth_year, birth_month)
SELECT pg_temp.person(n), CASE WHEN n = 3 THEN date_part('year', now())::int - 15 ELSE 1980 END, 1
  FROM unnest(ARRAY[1, 2, 3, 5, 6, 8]) AS n;
INSERT INTO private.manager_groups (id, name, style) VALUES (pg_temp.grp(), 'mmr family', 'together');
INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns)
VALUES (pg_temp.grp(), pg_temp.person(1), 'Ann', true, true, true),
       (pg_temp.grp(), pg_temp.person(2), 'Ben', false, true, true),
       (pg_temp.grp(), pg_temp.person(3), 'Tia', false, false, true),
       (pg_temp.grp(), pg_temp.person(6), 'Cal', false, true, true),
       (pg_temp.grp(), pg_temp.person(8), 'Dee', false, true, true);
INSERT INTO private.manager_shares (group_id, learner_id, scope)
SELECT pg_temp.grp(), pg_temp.person(n), 'all' FROM unnest(ARRAY[1, 2, 3, 6, 8]) AS n;
INSERT INTO private.manager_guardians (guardian_id, minor_id) VALUES (pg_temp.person(1), pg_temp.person(3));
INSERT INTO private.manager_minor_approvals (group_id, minor_id, viewer_id, approved_by)
VALUES (pg_temp.grp(), pg_temp.person(3), pg_temp.person(2), pg_temp.person(1));
-- Notes: 1 Ann→Ben · 2 Cal→Ben · 3 Ann→Tia · 4 Ben→Tia · 5 Dee→Ben
INSERT INTO private.manager_notes (id, group_id, author_id, learner_id, body) VALUES
 (pg_temp.note(1), pg_temp.grp(), pg_temp.person(1), pg_temp.person(2), 'mmr well done Ben'),
 (pg_temp.note(2), pg_temp.grp(), pg_temp.person(6), pg_temp.person(2), 'mmr from Cal'),
 (pg_temp.note(3), pg_temp.grp(), pg_temp.person(1), pg_temp.person(3), 'mmr from Mum'),
 (pg_temp.note(4), pg_temp.grp(), pg_temp.person(2), pg_temp.person(3), 'mmr from tutor Ben'),
 (pg_temp.note(5), pg_temp.grp(), pg_temp.person(8), pg_temp.person(2), 'mmr from Dee');
INSERT INTO public.moderation_roles (user_id, role) VALUES (pg_temp.person(7), 'admin');

-- Privileges -------------------------------------------------------------------
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'public'::regnamespace
     AND p.proname IN ('reply_to_manager_note', 'get_my_note_replies', 'get_manager_note_replies',
       'get_my_unseen_note_reply_counts', 'mark_note_replies_seen', 'report_people_message',
       'block_person_from_message', 'block_person', 'unblock_person', 'get_my_blocks',
       'get_reported_people_message')
     AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR NOT p.prosecdef) $$,
  'No reply, report or block function is callable signed out, and every one checks on the server');
SELECT is((SELECT count(*)::int FROM pg_proc AS p
            WHERE p.pronamespace = 'public'::regnamespace
              AND p.proname IN ('reply_to_manager_note', 'get_my_note_replies', 'get_manager_note_replies',
                'get_my_unseen_note_reply_counts', 'mark_note_replies_seen', 'report_people_message',
                'block_person_from_message', 'block_person', 'unblock_person', 'get_my_blocks',
                'get_reported_people_message')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')), 11,
  'Signed-in accounts can call all eleven (the server then checks who they are)');
SELECT is_empty($$
  SELECT c.relname FROM pg_class AS c
   WHERE c.relnamespace = 'private'::regnamespace
     AND c.relname IN ('manager_note_replies', 'people_blocks', 'people_reported_messages')
     AND (NOT c.relrowsecurity
          OR has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
          OR has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) $$,
  'No new table is reachable from the browser');
SELECT is_empty($$
  SELECT f FROM unnest(ARRAY['private.people_require_replies()', 'private.people_blocked_between(uuid, uuid)',
    'private.people_block(uuid, uuid)', 'private.people_message_to(uuid, text, uuid)',
    'private.people_can_reply(uuid, uuid)']) AS f
   WHERE has_function_privilege('authenticated', f, 'EXECUTE') $$,
  'The helpers are not callable directly');

-- Switches -------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(1), 'hi') $$, '42501', 'feature_disabled',
  'Replies switch off: a reply is refused');
SELECT throws_ok($$ SELECT public.get_my_blocks() $$, '42501', 'feature_disabled',
  'Replies switch off: nothing is read');
SELECT throws_ok($$ SELECT public.report_people_message('note', pg_temp.note(2), 'spam') $$, '42501',
  'feature_disabled', 'Replies switch off: no report from People');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'people.note_replies';
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.manager_mode';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$ SELECT public.get_my_note_replies() $$, '42501', 'feature_disabled',
  'Manager mode off: refused even with replies on');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'people.manager_mode';

-- Signed out and guests ------------------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.get_my_note_replies() $$, '42501', NULL, 'Signed out: refused');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.get_my_blocks() $$, '42501', 'account_required', 'A guest is refused');

-- Replies --------------------------------------------------------------------
SELECT pg_temp.act_as(2);
SELECT ok((public.reply_to_manager_note(pg_temp.note(1), '  Thanks!  ')->>'reply_id') IS NOT NULL,
  'Ben replies to Ann''s note');
RESET ROLE;
SELECT is((SELECT recipient_id || '|' || body FROM private.manager_note_replies WHERE note_id = pg_temp.note(1)),
  pg_temp.person(1) || '|Thanks!', 'The reply goes to the note''s writer, trimmed');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(4), 'x') $$, '42501', 'not_allowed',
  'Nobody replies to a note addressed to someone else');
SELECT throws_ok($$ SELECT public.reply_to_manager_note('ab0e0000-0000-4000-8000-000000000999', 'x') $$,
  '42501', 'not_allowed', 'A made-up note gives the same answer');
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(1), '   ') $$, '22023', 'invalid_reply',
  'An empty reply is refused');
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(1), repeat('x', 281)) $$, '22023',
  'invalid_reply', 'A reply over 280 characters is refused');
SELECT public.reply_to_manager_note(pg_temp.note(1), 'Got it');
SELECT public.reply_to_manager_note(pg_temp.note(1), 'Can you help me with this?');
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(1), 'four') $$, 'P0001', 'too_many_replies',
  'Three replies per note');
SELECT is((SELECT (x->>'can_reply')::boolean FROM jsonb_array_elements(public.get_my_note_replies()) AS x
            WHERE x->>'note_id' = pg_temp.note(1)::text), false, 'After three, the note offers no reply');
SELECT is((SELECT jsonb_array_length(x->'replies') FROM jsonb_array_elements(public.get_my_note_replies()) AS x
            WHERE x->>'note_id' = pg_temp.note(1)::text), 3, 'The learner sees their own replies');
SELECT is((SELECT (x->>'can_block')::boolean FROM jsonb_array_elements(public.get_my_note_replies()) AS x
            WHERE x->>'note_id' = pg_temp.note(1)::text), true, 'An adult may block the writer of a note');
SELECT public.reply_to_manager_note(pg_temp.note(5), 'Thanks Dee');

SELECT pg_temp.act_as(3);
SELECT ok((public.reply_to_manager_note(pg_temp.note(3), 'ok Mum')->>'reply_id') IS NOT NULL,
  'A teenager replies to their parent');
SELECT ok((public.reply_to_manager_note(pg_temp.note(4), 'thanks Ben')->>'reply_id') IS NOT NULL,
  'A teenager replies to an adult their parent approved');
SELECT is((SELECT (x->>'can_block')::boolean FROM jsonb_array_elements(public.get_my_note_replies()) AS x
            WHERE x->>'note_id' = pg_temp.note(3)::text), false,
  'A teenager is not offered to block their parent');
SELECT pg_temp.act_as(1);
SELECT public.approve_manager_member_for_minor(pg_temp.grp(), pg_temp.person(3), pg_temp.person(2), false);
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(4), 'again') $$, '42501', 'not_allowed',
  'Once the parent withdraws the approval, the teenager cannot reply to that adult');
SELECT is((SELECT (x->>'can_reply')::boolean FROM jsonb_array_elements(public.get_my_note_replies()) AS x
            WHERE x->>'note_id' = pg_temp.note(4)::text), false, '… and is not offered to');
SELECT pg_temp.act_as(1);
SELECT public.approve_manager_member_for_minor(pg_temp.grp(), pg_temp.person(3), pg_temp.person(2), true);

-- Daily limit: twenty replies a day.
RESET ROLE;
INSERT INTO private.manager_notes (id, group_id, author_id, learner_id, body)
SELECT pg_temp.note(10 + n), pg_temp.grp(), pg_temp.person(1), pg_temp.person(6), 'mmr bulk ' || n
  FROM generate_series(0, 7) AS n;
INSERT INTO private.manager_note_replies (note_id, group_id, author_id, recipient_id, body)
SELECT pg_temp.note(10 + n), pg_temp.grp(), pg_temp.person(6), pg_temp.person(1), 'r'
  FROM generate_series(0, 6) AS n, generate_series(1, 3);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.reply_to_manager_note(pg_temp.note(17), 'one more') $$, 'P0001',
  'too_many_replies_today', 'Twenty replies a day');
RESET ROLE;
DELETE FROM private.manager_notes WHERE id IN (SELECT pg_temp.note(10 + n) FROM generate_series(0, 7) AS n);
SET LOCAL ROLE authenticated;

-- Who reads a reply ----------------------------------------------------------
SELECT pg_temp.act_as(1);
SELECT is(jsonb_array_length(public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(2))), 3,
  'The note''s writer reads the replies to her note');
SELECT pg_temp.act_as(6);
SELECT is(jsonb_array_length(public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(2))), 0,
  'Another manager in the group does not');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(2)) $$, '42501',
  'not_shared', 'A non-member reads nothing');
SELECT pg_temp.act_as(1);
SELECT is(jsonb_array_length(public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(3))), 2,
  'A parent reads all her teenager''s replies, including to someone else');
SELECT is((SELECT x->>'to_name' FROM jsonb_array_elements(public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(3))) AS x
            WHERE NOT (x->>'to_me')::boolean), 'Ben', '… and sees whom each answered');
SELECT pg_temp.act_as(2);
SELECT is(jsonb_array_length(public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(3))), 1,
  'An approved adult reads only the teenager''s replies to him');
SELECT pg_temp.act_as(1);
SELECT is((SELECT sum((x->>'count')::int)::int FROM jsonb_array_elements(public.get_my_unseen_note_reply_counts()) AS x),
  4, 'Ann has four replies she has not opened');
SELECT pg_temp.act_as(6);
SELECT is(public.mark_note_replies_seen('{}'::uuid[])->>'seen', '0',
  'Marking nothing marks nothing');
RESET ROLE;
INSERT INTO ids SELECT 'ann_replies', string_agg(id::text, ',') FROM private.manager_note_replies
 WHERE recipient_id = pg_temp.person(1) AND author_id = pg_temp.person(2);
SET LOCAL ROLE authenticated;
SELECT is(public.mark_note_replies_seen(string_to_array((SELECT v FROM ids WHERE k = 'ann_replies'), ',')::uuid[])->>'seen',
  '0', 'Someone else cannot mark Ann''s replies seen');
SELECT pg_temp.act_as(1);
SELECT is(public.mark_note_replies_seen(string_to_array((SELECT v FROM ids WHERE k = 'ann_replies'), ',')::uuid[])->>'seen',
  '3', 'Ann marks them seen');
SELECT pg_temp.act_as(2);
SELECT public.set_my_manager_share(pg_temp.grp(), 'none', NULL);
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_manager_note_replies(pg_temp.grp(), pg_temp.person(2)) $$, '42501',
  'not_shared', 'Once Ben stops sharing, his replies are not read');
SELECT pg_temp.act_as(2);
SELECT is((SELECT bool_or((x->>'can_reply')::boolean) FROM jsonb_array_elements(public.get_my_note_replies()) AS x),
  false, '… and he cannot reply');
SELECT public.set_my_manager_share(pg_temp.grp(), 'all', NULL);

-- Report ---------------------------------------------------------------------
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.report_people_message('note', pg_temp.note(1), 'spam') $$, 'P0002',
  'not_found', 'Nobody reports a note addressed to someone else');
SELECT throws_ok($$ SELECT public.report_people_message('note', 'ab0e0000-0000-4000-8000-000000000999', 'spam') $$,
  'P0002', 'not_found', 'A made-up id gives the same answer');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.report_people_message('reply', pg_temp.note(1), 'rude') $$, '22023',
  'invalid_reason', 'An unknown reason is refused');
SELECT throws_ok($$ SELECT public.report_people_message('letter', pg_temp.note(1), 'spam') $$, '22023',
  'invalid_kind', 'An unknown kind is refused');
RESET ROLE;
INSERT INTO ids SELECT 'reported_reply', id::text FROM private.manager_note_replies
 WHERE recipient_id = pg_temp.person(1) AND author_id = pg_temp.person(2) AND body = 'Got it';
SET LOCAL ROLE authenticated;
SELECT ok((public.report_people_message('reply', pg_temp.id('reported_reply'), 'harassment', 'not nice')
           ->>'report_id') IS NOT NULL, 'Ann reports a reply from Ben');
RESET ROLE;
INSERT INTO ids SELECT 'report_1', id::text FROM public.moderation_reports
 WHERE reporter_id = pg_temp.person(1) AND target_id = pg_temp.id('reported_reply');
SELECT is((SELECT target_type || '|' || reason || '|' || status || '|' || description FROM public.moderation_reports
            WHERE id = pg_temp.id('report_1')), 'manager_note_reply|harassment|pending|not nice',
  'It lands in the moderation queue');
SELECT is((SELECT body || '|' || context_body || '|' || author_id FROM private.people_reported_messages
            WHERE report_id = pg_temp.id('report_1')), 'Got it|mmr well done Ben|' || pg_temp.person(2),
  'The text and the note it answered are copied for the moderator');
SELECT is((SELECT count(*)::int FROM private.manager_note_replies WHERE id = pg_temp.id('reported_reply')), 0,
  'The reply is gone from Ann''s screen');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.get_reported_people_message(pg_temp.id('report_1')) $$, '42501',
  'moderators_only', 'Only moderators read a reported message');
SELECT pg_temp.act_as(7);
SELECT is(public.get_reported_people_message(pg_temp.id('report_1'))->>'body', 'Got it',
  'The moderator reads it');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.note_replies';
SET LOCAL ROLE authenticated;
SELECT is(public.get_reported_people_message(pg_temp.id('report_1'))->>'available', 'true',
  'It stays reviewable with the replies switch off');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.note_replies';
SET LOCAL ROLE authenticated;
SELECT public.apply_moderation_action(pg_temp.id('report_1'), 'dismiss', 'mmr reviewed');
SELECT is(public.get_reported_people_message(pg_temp.id('report_1'))->>'available', 'false',
  'Resolving the report deletes the copy');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.people_reported_messages WHERE report_id = pg_temp.id('report_1')), 0,
  '… from the table too');

-- A teenager reports a note and blocks its writer; not her parent.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.report_people_message('note', pg_temp.note(3), 'other', NULL, true) $$, 'P0001',
  'guardian_link', 'A teenager cannot block her parent, even with a report');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_notes WHERE id = pg_temp.note(3)), 1,
  '… and nothing of that report is kept');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.block_person(pg_temp.grp(), pg_temp.person(1)) $$, 'P0001', 'guardian_link',
  'A teenager cannot block her parent from the group');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.block_person(pg_temp.grp(), pg_temp.person(3)) $$, 'P0001', 'guardian_link',
  'A parent cannot block her teenager');
SELECT pg_temp.act_as(3);
SELECT is(public.report_people_message('note', pg_temp.note(4), 'minor_safety', NULL, true)->>'blocked', 'true',
  'Tia reports Ben''s note and blocks him');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_notes WHERE id = pg_temp.note(4)), 0, 'The note is gone');
SELECT ok(EXISTS (SELECT 1 FROM private.people_blocks WHERE blocker_id = pg_temp.person(3)
                   AND blocked_id = pg_temp.person(2)), 'The block is stored');
SELECT is((SELECT count(*)::int FROM private.manager_minor_approvals WHERE minor_id = pg_temp.person(3)
            AND viewer_id = pg_temp.person(2)), 0, 'Ben''s approval for Tia is withdrawn at once');
SELECT is((SELECT count(*)::int FROM private.manager_note_replies WHERE author_id = pg_temp.person(3)
            AND recipient_id = pg_temp.person(2)), 0, 'Tia''s reply to Ben is gone');
SELECT is((SELECT recipient_was_teen FROM private.people_reported_messages AS m
             JOIN public.moderation_reports AS r ON r.id = m.report_id
            WHERE r.reporter_id = pg_temp.person(3)), true, 'The moderator sees a teenager was involved');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.grp(), pg_temp.person(3)) $$, '42501',
  'not_shared', 'Ben no longer sees Tia');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.approve_manager_member_for_minor(pg_temp.grp(), pg_temp.person(3), pg_temp.person(2), true) $$,
  'P0001', 'blocked', 'Her parent cannot approve him again while the block stands');

-- A suggestion's note can be reported; the suggestion stays.
RESET ROLE;
INSERT INTO private.manager_assignments (id, group_id, learner_id, assigned_by, item_kind, item_id, note)
VALUES ('ab0e0000-0000-4000-8000-000000000301', pg_temp.grp(), pg_temp.person(2), pg_temp.person(1),
        'lesson', gen_random_uuid(), 'mmr do this or else');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT ok((public.report_people_message('assignment', 'ab0e0000-0000-4000-8000-000000000301', 'inappropriate')
           ->>'report_id') IS NOT NULL, 'Ben reports a suggestion''s note');
RESET ROLE;
SELECT is((SELECT coalesce(note, 'none') FROM private.manager_assignments
            WHERE id = 'ab0e0000-0000-4000-8000-000000000301'), 'none',
  'The note goes; the suggestion stays');
SELECT is((SELECT body FROM private.people_reported_messages WHERE kind = 'assignment'), 'mmr do this or else',
  'The moderator gets the suggestion''s note');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.report_people_message('assignment', 'ab0e0000-0000-4000-8000-000000000301', 'spam') $$,
  'P0002', 'not_found', 'A suggestion without a note has nothing to report');

-- Hourly limit, shared with the rest of the queue.
RESET ROLE;
INSERT INTO public.moderation_reports (reporter_id, target_type, target_id, reason)
SELECT pg_temp.person(8), 'lesson', gen_random_uuid(), 'spam' FROM generate_series(1, 10);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
SELECT throws_ok($$ SELECT public.report_people_message('reply', NULL, 'spam') $$, 'P0002', 'not_found',
  'A missing id is refused before the limit is counted');
RESET ROLE;
INSERT INTO ids SELECT 'dee_reply', id::text FROM private.manager_note_replies WHERE note_id = pg_temp.note(5);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$ SELECT public.report_people_message('reply', pg_temp.id('dee_reply'), 'spam') $$, '54000',
  'rate_limited', 'Ten reports an hour, counted with the rest of the queue');
RESET ROLE;
DELETE FROM public.moderation_reports WHERE reporter_id = pg_temp.person(8);

-- Block between adults ---------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.block_person(pg_temp.grp(), pg_temp.person(2)) $$, '42501', 'not_allowed',
  'An outsider cannot block a member of a group she is not in');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.block_person(pg_temp.grp(), pg_temp.person(3)) $$, '42501', 'not_allowed',
  'Nobody can block a teenager they may not know about');
SELECT throws_ok($$ SELECT public.block_person(pg_temp.grp(), 'ab0e0000-0000-4000-8000-000000000999') $$,
  '42501', 'not_allowed', '… the same answer as for a made-up person');
SELECT pg_temp.act_as(2);
SELECT is(public.block_person_from_message('note', pg_temp.note(2))->>'blocked', 'true',
  'Ben blocks Cal from Cal''s note');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_notes WHERE id = pg_temp.note(2)), 0,
  'Cal''s note to Ben is gone');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.add_manager_note(pg_temp.grp(), pg_temp.person(2), 'hello?') $$, 'P0001',
  'blocked', 'Cal cannot leave Ben a note');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.add_manager_note(pg_temp.grp(), pg_temp.person(6), 'hello') $$, 'P0001',
  'blocked', 'nor Ben Cal: a block works both ways');
SELECT is((SELECT x->>'display_name' FROM jsonb_array_elements(public.get_my_blocks()) AS x), 'Cal',
  'Ben sees whom he blocked');
SELECT pg_temp.act_as(6);
SELECT is(jsonb_array_length(public.get_my_blocks()), 0, 'Cal''s own list is empty');
SELECT pg_temp.act_as(2);
SELECT is(public.unblock_person(pg_temp.person(6))->>'unblocked', 'true', 'Ben unblocks Cal');
SELECT pg_temp.act_as(6);
SELECT ok((public.add_manager_note(pg_temp.grp(), pg_temp.person(2), 'mmr hello again')->>'note_id') IS NOT NULL,
  'After unblocking, notes flow again');

-- A block holds with the replies switch off.
SELECT pg_temp.act_as(2);
SELECT public.block_person(pg_temp.grp(), pg_temp.person(6));
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.note_replies';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.add_manager_note(pg_temp.grp(), pg_temp.person(2), 'switch off') $$, 'P0001',
  'blocked', 'A block holds with the replies switch off');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.note_replies';
DELETE FROM private.people_blocks WHERE blocker_id = pg_temp.person(2);

-- Leaving and account deletion -------------------------------------------------
INSERT INTO private.manager_notes (id, group_id, author_id, learner_id, body)
VALUES (pg_temp.note(6), pg_temp.grp(), pg_temp.person(6), pg_temp.person(2), 'mmr Cal again');
INSERT INTO ids VALUES ('cal_note', pg_temp.note(6)::text);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT public.reply_to_manager_note(pg_temp.id('cal_note'), 'hi Cal');
SELECT pg_temp.act_as(6);
SELECT public.leave_manager_group(pg_temp.grp());
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_note_replies
            WHERE recipient_id = pg_temp.person(6) OR author_id = pg_temp.person(6)), 0,
  'Leaving a group deletes the replies to and from that person');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
SELECT public.block_person(pg_temp.grp(), pg_temp.person(1));
SELECT public.report_people_message('reply', pg_temp.id('dee_reply'), 'spam');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.people_reported_messages WHERE recipient_id = pg_temp.person(8)), 1,
  'Dee''s report keeps a copy for now');
DELETE FROM auth.users WHERE id = pg_temp.person(8);
SELECT is((SELECT count(*)::int FROM private.people_blocks
            WHERE blocker_id = pg_temp.person(8) OR blocked_id = pg_temp.person(8)), 0,
  'Deleting an account deletes its blocks');
SELECT is((SELECT count(*)::int FROM private.people_reported_messages
            WHERE recipient_id = pg_temp.person(8) OR author_id = pg_temp.person(8)), 0,
  '… and the moderator''s copies involving it');
SELECT is((SELECT count(*)::int FROM private.manager_note_replies
            WHERE recipient_id = pg_temp.person(8) OR author_id = pg_temp.person(8)), 0,
  '… and replies to and from it');
SELECT is((SELECT count(*)::int FROM public.moderation_reports AS r
            WHERE r.reporter_id IS NULL AND r.target_type = 'manager_note_reply'), 1,
  'The report itself stays in the queue without the reporter, as for every report');

-- Reporting removes the reply for the moderator too: the note's other replies stay.
SELECT is((SELECT count(*)::int FROM private.manager_note_replies WHERE note_id = pg_temp.note(1)), 2,
  'Only the reported reply was removed from the note');

SELECT * FROM finish();
ROLLBACK;
