-- ANA-007: deleting an account erases what the person made for themselves,
-- keeps shared content without its owner, and never turns private work public.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(34);

-- …01 is erased, …02 is another learner, …03 is erased while a JWT is present,
-- …04 is a guest, …05 is a registered account that never signed in (no profile).
INSERT INTO auth.users (id, email, is_anonymous)
SELECT ('a0070000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       CASE WHEN n <> 4 THEN 'ana007-' || n || '@example.invalid' END, n = 4
  FROM generate_series(1, 5) AS n;
INSERT INTO public.users (id, email, display_name)
SELECT id, email, 'ana007-private name' FROM auth.users
 WHERE id IN ('a0070000-0000-4000-8000-000000000001', 'a0070000-0000-4000-8000-000000000002',
              'a0070000-0000-4000-8000-000000000003', 'a0070000-0000-4000-8000-000000000004');

-- Everything private below carries the text 'ana007-private' and everything the
-- app should keep carries 'ana007-kept'.
-- Goals: a private one with a published version, and a published public one.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by) VALUES
 ('a0070000-0000-4000-8000-000000000101', 'career', 'ana007-private goal', 'ana007-private-goal', 'draft', false, 'unreviewed', 'a0070000-0000-4000-8000-000000000001'),
 ('a0070000-0000-4000-8000-000000000102', 'career', 'ana007-kept goal', 'ana007-kept-goal', 'published', true, 'approved', 'a0070000-0000-4000-8000-000000000001');
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('a0070000-0000-4000-8000-000000000111', 'a0070000-0000-4000-8000-000000000101', 'v1', 'ana007-private version', 'published'),
 ('a0070000-0000-4000-8000-000000000112', 'a0070000-0000-4000-8000-000000000102', 'v1', 'ana007-kept version', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title) VALUES
 ('a0070000-0000-4000-8000-000000000121', 'a0070000-0000-4000-8000-000000000111', 'domain', 'ana007-private topic'),
 ('a0070000-0000-4000-8000-000000000122', 'a0070000-0000-4000-8000-000000000112', 'domain', 'ana007-kept topic');

-- Lessons: private, self-shared, ownerless inside the private goal, and one the
-- published goal teaches (still private by its own setting).
INSERT INTO public.lessons (id, title, user_id, visibility, origin_target_version_id) VALUES
 ('a0070000-0000-4000-8000-000000000201', 'ana007-private lesson', 'a0070000-0000-4000-8000-000000000001', 'private', NULL),
 ('a0070000-0000-4000-8000-000000000202', 'ana007-private self-shared lesson', 'a0070000-0000-4000-8000-000000000001', 'public', NULL),
 ('a0070000-0000-4000-8000-000000000203', 'ana007-private imported lesson', NULL, 'public', 'a0070000-0000-4000-8000-000000000111'),
 ('a0070000-0000-4000-8000-000000000204', 'ana007-kept lesson', 'a0070000-0000-4000-8000-000000000001', 'private', NULL),
 ('a0070000-0000-4000-8000-000000000205', 'ana007-other learner lesson', 'a0070000-0000-4000-8000-000000000002', 'private', NULL);
INSERT INTO public.curriculum_node_lessons (curriculum_node_id, lesson_id) VALUES
 ('a0070000-0000-4000-8000-000000000122', 'a0070000-0000-4000-8000-000000000204');
INSERT INTO public.terms (lesson_id, user_id, term, definition) VALUES
 ('a0070000-0000-4000-8000-000000000201', 'a0070000-0000-4000-8000-000000000001', 'ana007-private term', 'x'),
 ('a0070000-0000-4000-8000-000000000204', 'a0070000-0000-4000-8000-000000000001', 'ana007-kept term', 'x');
INSERT INTO public.concepts (lesson_id, user_id, concept_text) VALUES
 ('a0070000-0000-4000-8000-000000000201', 'a0070000-0000-4000-8000-000000000001', 'ana007-private concept'),
 ('a0070000-0000-4000-8000-000000000204', 'a0070000-0000-4000-8000-000000000001', 'ana007-kept concept');
INSERT INTO public.questions (lesson_id, user_id, question_text, options, correct_answer) VALUES
 ('a0070000-0000-4000-8000-000000000201', 'a0070000-0000-4000-8000-000000000001', 'ana007-private question', '["a","b"]', 0),
 ('a0070000-0000-4000-8000-000000000204', 'a0070000-0000-4000-8000-000000000001', 'ana007-kept question', '["a","b"]', 0);
INSERT INTO public.lesson_texts (lesson_id, user_id, text) VALUES
 ('a0070000-0000-4000-8000-000000000201', 'a0070000-0000-4000-8000-000000000001', 'ana007-private text'),
 ('a0070000-0000-4000-8000-000000000204', 'a0070000-0000-4000-8000-000000000001', 'ana007-kept text');

-- Cards, items and stimuli.
INSERT INTO public.flashcards (id, lesson_id, user_id, origin_target_version_id, front, back) VALUES
 ('a0070000-0000-4000-8000-000000000301', NULL, 'a0070000-0000-4000-8000-000000000001', NULL, 'ana007-private card', 'x'),
 ('a0070000-0000-4000-8000-000000000302', NULL, NULL, 'a0070000-0000-4000-8000-000000000111', 'ana007-private imported card', 'x'),
 ('a0070000-0000-4000-8000-000000000303', 'a0070000-0000-4000-8000-000000000204', 'a0070000-0000-4000-8000-000000000001', NULL, 'ana007-kept lesson card', 'x'),
 ('a0070000-0000-4000-8000-000000000304', NULL, 'a0070000-0000-4000-8000-000000000001', 'a0070000-0000-4000-8000-000000000112', 'ana007-kept goal card', 'x');
INSERT INTO public.assessment_stimuli (id, stimulus_type, title, created_by, origin_target_version_id) VALUES
 ('a0070000-0000-4000-8000-000000000311', 'passage', 'ana007-private passage', 'a0070000-0000-4000-8000-000000000001', NULL),
 ('a0070000-0000-4000-8000-000000000312', 'passage', 'ana007-kept passage', 'a0070000-0000-4000-8000-000000000001', 'a0070000-0000-4000-8000-000000000112');
INSERT INTO public.assessment_items (stimulus_id, user_id, origin_target_version_id, interaction_type, prompt) VALUES
 ('a0070000-0000-4000-8000-000000000311', 'a0070000-0000-4000-8000-000000000001', NULL, 'single_choice', 'ana007-private item'),
 ('a0070000-0000-4000-8000-000000000312', 'a0070000-0000-4000-8000-000000000001', 'a0070000-0000-4000-8000-000000000112', 'single_choice', 'ana007-kept item');

-- Concepts: an unused one, and one the published goal teaches.
INSERT INTO public.knowledge_concepts (id, name, slug, created_by) VALUES
 ('a0070000-0000-4000-8000-000000000401', 'ana007-private idea', 'ana007-private-idea', 'a0070000-0000-4000-8000-000000000001'),
 ('a0070000-0000-4000-8000-000000000402', 'ana007-kept idea', 'ana007-kept-idea', 'a0070000-0000-4000-8000-000000000001');
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
 ('a0070000-0000-4000-8000-000000000121', 'a0070000-0000-4000-8000-000000000401'),
 ('a0070000-0000-4000-8000-000000000122', 'a0070000-0000-4000-8000-000000000402');
INSERT INTO public.user_concept_state (user_id, concept_id) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'a0070000-0000-4000-8000-000000000401');

-- Paths, courses, study sets, snapshots, contexts, evidence, skill results.
INSERT INTO public.career_paths (title, slug, created_by, is_official) VALUES
 ('ana007-private path', 'ana007-private-path', 'a0070000-0000-4000-8000-000000000001', false),
 ('ana007-kept path', 'ana007-kept-path', 'a0070000-0000-4000-8000-000000000001', true);
INSERT INTO public.courses (user_id, title) VALUES ('a0070000-0000-4000-8000-000000000001', 'ana007-private course');
INSERT INTO public.study_sets (user_id, title) VALUES ('a0070000-0000-4000-8000-000000000001', 'ana007-private set');
INSERT INTO public.user_data_snapshots (user_id, snapshot_type, snapshot_data) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'full_reset', '{"note":"ana007-private"}');
INSERT INTO public.learning_contexts (user_id, label, root_type, root_id) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'ana007-private context', 'lesson', 'ana007');
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'review', 'question', 'ana007-private');
INSERT INTO public.skills (id, name, slug) VALUES ('a0070000-0000-4000-8000-000000000501', 'ana007 skill', 'ana007-skill');
INSERT INTO public.skill_assessments (id, skill_id, title) VALUES
 ('a0070000-0000-4000-8000-000000000502', 'a0070000-0000-4000-8000-000000000501', 'ana007 skill check');
INSERT INTO public.assessment_attempts (assessment_id, user_id, completed_at, score, correct_count, total_questions, is_verified)
SELECT 'a0070000-0000-4000-8000-000000000502', 'a0070000-0000-4000-8000-000000000001', now(), 80, 8, 10, true
  FROM generate_series(1, 2);

-- Contributions: one published under a licence, one still waiting for review.
INSERT INTO public.content_contributions (id, lesson_id, contributor_id, version, status, license, rights_attested_at, ai_assisted, snapshot, snapshot_sha256) VALUES
 ('a0070000-0000-4000-8000-000000000601', 'a0070000-0000-4000-8000-000000000202', 'a0070000-0000-4000-8000-000000000001', 1, 'published', 'CC-BY-4.0', now(), false, '{"title":"ana007-kept contribution"}', repeat('a', 64)),
 ('a0070000-0000-4000-8000-000000000602', 'a0070000-0000-4000-8000-000000000201', 'a0070000-0000-4000-8000-000000000001', 1, 'submitted', 'CC-BY-4.0', now(), false, '{"title":"ana007-private contribution"}', repeat('b', 64));
INSERT INTO public.content_contribution_events (contribution_id, actor_id, event, to_status) VALUES
 ('a0070000-0000-4000-8000-000000000601', 'a0070000-0000-4000-8000-000000000001', 'submitted', 'submitted'),
 ('a0070000-0000-4000-8000-000000000602', 'a0070000-0000-4000-8000-000000000001', 'submitted', 'submitted');
INSERT INTO public.content_refresh_proposals (id, contribution_id, proposer_id, kind, description) VALUES
 ('a0070000-0000-4000-8000-000000000603', 'a0070000-0000-4000-8000-000000000602', 'a0070000-0000-4000-8000-000000000002', 'correction', 'ana007-private correction note');
INSERT INTO public.content_refresh_proposal_events (proposal_id, actor_id, to_status) VALUES
 ('a0070000-0000-4000-8000-000000000603', 'a0070000-0000-4000-8000-000000000002', 'open');
INSERT INTO public.content_wanted_needs (id, title, fulfilled_by, proposed_by) VALUES
 ('a0070000-0000-4000-8000-000000000604', 'ana007-kept wanted topic', 'a0070000-0000-4000-8000-000000000602', 'a0070000-0000-4000-8000-000000000001');
INSERT INTO public.content_wanted_links (need_id, contribution_id, linked_by) VALUES
 ('a0070000-0000-4000-8000-000000000604', 'a0070000-0000-4000-8000-000000000602', 'a0070000-0000-4000-8000-000000000001');

-- Educator record, community, staff and cost rows.
INSERT INTO public.educator_profiles (id, display_name) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'ana007-private educator');
INSERT INTO public.educator_verifications (educator_id, verification_type, status, verified_at, verified_by) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'licensed_credential', 'verified', now(), 'a0070000-0000-4000-8000-000000000002');
INSERT INTO public.community_questions (author_id, title, body_markdown) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'ana007-private community question', 'A synthetic community question body for the erasure test.');
INSERT INTO public.usage_events (user_id, service_type, quantity) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'ai_tokens', 7007);
INSERT INTO public.moderation_reports (reporter_id, target_type, target_id, reason, description) VALUES
 ('a0070000-0000-4000-8000-000000000001', 'lesson', 'a0070000-0000-4000-8000-000000000205', 'other', 'ana007-kept report');

-- Rows per table that contain a text, across every app schema.
CREATE FUNCTION pg_temp.rows_containing(p_text text) RETURNS TABLE (tbl text, n bigint)
LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT c.oid::regclass::text AS t
             FROM pg_class c JOIN pg_namespace ns ON ns.oid = c.relnamespace
            WHERE c.relkind IN ('r', 'p')
              AND ns.nspname IN ('public', 'private', 'analytics', 'software_learning_private')
            ORDER BY 1
  LOOP
    RETURN QUERY EXECUTE format(
      'SELECT %L::text, count(*) FROM %s x WHERE strpos(to_jsonb(x)::text, %L) > 0 HAVING count(*) > 0',
      r.t, r.t, p_text);
  END LOOP;
END;
$$;
CREATE TEMP TABLE kept_before AS SELECT * FROM pg_temp.rows_containing('ana007-kept');
CREATE TEMP TABLE other_before AS
  SELECT * FROM pg_temp.rows_containing('a0070000-0000-4000-8000-000000000205') WHERE tbl = 'lessons';
GRANT SELECT ON kept_before, other_before TO PUBLIC;

-- The fixture really holds each kind of data -------------------------------
SELECT cmp_ok((SELECT count(*) FROM pg_temp.rows_containing('a0070000-0000-4000-8000-000000000001')),
  '>=', 25::bigint, 'The account owns rows in at least 25 tables before it is deleted');
SELECT cmp_ok((SELECT count(*) FROM pg_temp.rows_containing('ana007-private')),
  '>=', 20::bigint, 'Its private text is in at least 20 tables');

-- The guard still refuses everyone else ------------------------------------
SELECT throws_like(
  $$DELETE FROM public.target_versions WHERE id = 'a0070000-0000-4000-8000-000000000111'$$,
  '%Only draft versions may be deleted%', 'Outside an erasure a published version still cannot be deleted');

-- Delete the account the way GoTrue does: no JWT ---------------------------
SELECT lives_ok(
  $$DELETE FROM auth.users WHERE id = 'a0070000-0000-4000-8000-000000000001'$$,
  'An account that owns every kind of content can be deleted');

SELECT is((SELECT count(*) FROM public.users WHERE id = 'a0070000-0000-4000-8000-000000000001'),
  0::bigint, 'The profile is gone with the account');
SELECT is_empty($$SELECT * FROM pg_temp.rows_containing('ana007-1@example.invalid')$$,
  'No table keeps the email address');
SELECT results_eq(
  $$SELECT tbl FROM pg_temp.rows_containing('a0070000-0000-4000-8000-000000000001')$$,
  $$VALUES ('educator_verification_audits'::text)$$,
  'Only the append-only educator audit keeps the account ID');
SELECT is((SELECT count(*) FROM pg_temp.rows_containing('ana007-private')
            WHERE tbl <> 'users'),
  0::bigint, 'No table keeps private content');
SELECT is((SELECT n FROM pg_temp.rows_containing('ana007-private') WHERE tbl = 'users'),
  3::bigint, 'The other three profiles are untouched');
SELECT is((SELECT count(*) FROM private.account_erasures_in_progress), 0::bigint,
  'No erasure marker is left');

-- What the app keeps has no owner -------------------------------------------
SELECT results_eq('SELECT * FROM pg_temp.rows_containing(''ana007-kept'') ORDER BY 1',
  'SELECT * FROM kept_before ORDER BY 1', 'Every kept row survives');
SELECT ok((SELECT created_by IS NULL AND status = 'published' AND review_status = 'approved'
             FROM public.learning_targets WHERE id = 'a0070000-0000-4000-8000-000000000102'),
  'The published goal stays, without its author');
SELECT ok((SELECT user_id IS NULL AND visibility = 'public'
             FROM public.lessons WHERE id = 'a0070000-0000-4000-8000-000000000204'),
  'A lesson the published goal teaches stays, without its author');
SELECT ok((SELECT contributor_id IS NULL AND lesson_id IS NULL AND status = 'published'
             FROM public.content_contributions WHERE id = 'a0070000-0000-4000-8000-000000000601'),
  'A published contribution keeps its licensed snapshot, without its author');
SELECT ok((SELECT fulfilled_by IS NULL AND proposed_by IS NULL
             FROM public.content_wanted_needs WHERE id = 'a0070000-0000-4000-8000-000000000604'),
  'A wanted topic no longer points at the removed contribution');
SELECT ok((SELECT reporter_id IS NULL FROM public.moderation_reports WHERE description = 'ana007-kept report'),
  'A safety report stays, without the reporter');
SELECT is((SELECT count(*) FROM public.usage_events WHERE quantity = 7007 AND user_id IS NULL),
  1::bigint, 'The cost record stays, without the account');
SELECT is((SELECT count(*) FROM public.user_skill_stats
            WHERE skill_id = 'a0070000-0000-4000-8000-000000000501'),
  0::bigint, 'Skill statistics are not recreated while results cascade away');
SELECT results_eq(
  $$SELECT * FROM pg_temp.rows_containing('a0070000-0000-4000-8000-000000000205') WHERE tbl = 'lessons'$$,
  'SELECT * FROM other_before', 'Another learner''s lesson is untouched');

-- A token that outlives the account cannot bring the profile back -----------
SET LOCAL request.jwt.claims = '{"sub":"a0070000-0000-4000-8000-000000000001","role":"authenticated"}';
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$INSERT INTO public.users (id, email) VALUES ('a0070000-0000-4000-8000-000000000001', 'ana007-1@example.invalid')$$,
  '23503', NULL, 'A still-valid token cannot recreate the profile');
RESET ROLE;
SET LOCAL request.jwt.claims = '';
SELECT lives_ok($$
  INSERT INTO auth.users (id, email) VALUES ('a0070000-0000-4000-8000-000000000009', 'ana007-1@example.invalid');
  INSERT INTO public.users (id, email) VALUES ('a0070000-0000-4000-8000-000000000009', 'ana007-1@example.invalid')$$,
  'The same email can sign up again');

-- Ownerless cards are public only through a visible lesson -------------------
INSERT INTO public.flashcards (front, back) VALUES ('ana007 stray card', 'x');
SET LOCAL ROLE anon;
SELECT is((SELECT count(*) FROM public.flashcards WHERE front = 'ana007 stray card'), 0::bigint,
  'A card without an owner, goal or lesson is not readable when signed out');
SELECT is((SELECT count(*) FROM public.flashcards WHERE front = 'ana007-kept lesson card'), 1::bigint,
  'A card in a public lesson still is');
RESET ROLE;
SET LOCAL request.jwt.claims = '{"sub":"a0070000-0000-4000-8000-000000000004","role":"authenticated","is_anonymous":true}';
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM public.flashcards WHERE front = 'ana007 stray card'), 0::bigint,
  'Nor by a guest');
RESET ROLE;
SET LOCAL request.jwt.claims = '';

-- Deleting while the owner's JWT is present (what self-service would do) ------
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by) VALUES
 ('a0070000-0000-4000-8000-000000000103', 'career', 'ana007 third private', 'ana007-third-private', 'draft', false, 'unreviewed', 'a0070000-0000-4000-8000-000000000003'),
 ('a0070000-0000-4000-8000-000000000104', 'career', 'ana007 third kept', 'ana007-third-kept', 'published', true, 'approved', 'a0070000-0000-4000-8000-000000000003');
SET LOCAL request.jwt.claims = '{"sub":"a0070000-0000-4000-8000-000000000003","role":"authenticated"}';
SELECT throws_ok(
  $$UPDATE public.learning_targets SET created_by = NULL WHERE id = 'a0070000-0000-4000-8000-000000000104'$$,
  '42501', NULL, 'Outside an erasure the owner of a published goal still cannot change it');
SELECT lives_ok($$DELETE FROM auth.users WHERE id = 'a0070000-0000-4000-8000-000000000003'$$,
  'Deletion also works while the owner''s token is in the session');
SET LOCAL request.jwt.claims = '';
SELECT results_eq(
  $$SELECT slug, created_by FROM public.learning_targets WHERE slug LIKE 'ana007-third-%'$$,
  $$VALUES ('ana007-third-kept'::text, NULL::uuid)$$, 'It removes the private goal and keeps the published one');

-- Guests and accounts that never signed in -----------------------------------
SELECT lives_ok($$DELETE FROM auth.users WHERE id IN
  ('a0070000-0000-4000-8000-000000000004', 'a0070000-0000-4000-8000-000000000005')$$,
  'A guest, and an account without a profile, can be deleted');
SELECT is((SELECT count(*) FROM public.users WHERE id = 'a0070000-0000-4000-8000-000000000004'), 0::bigint,
  'The guest profile is gone');

-- Privileges -----------------------------------------------------------------
SELECT ok(NOT has_function_privilege(r, f, 'EXECUTE'), r || ' cannot call ' || f)
  FROM unnest(ARRAY['authenticated', 'service_role']) r,
       unnest(ARRAY['private.purge_account_content(uuid)']) f;

-- Standing guards: a new table must say what happens to its rows -------------
SELECT is_empty($$
  SELECT c.conrelid::regclass || '.' || a.attname
    FROM pg_constraint c
    JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
   WHERE c.contype = 'f'
     AND c.confrelid IN ('auth.users'::regclass, 'public.users'::regclass)
     AND c.connamespace::regnamespace::text IN ('public', 'private', 'analytics', 'software_learning_private')
     AND c.confdeltype NOT IN ('c', 'n')
     -- Cleared by private.purge_account_content before the profile goes.
     AND c.conrelid::regclass::text || '.' || a.attname NOT IN
       ('lessons.user_id', 'terms.user_id', 'concepts.user_id', 'questions.user_id',
        'lesson_texts.user_id', 'career_paths.created_by')$$,
  'No other foreign key to a person can block account deletion');
SELECT is_empty($$
  SELECT c.conrelid::regclass || '.' || a.attname
    FROM pg_constraint c
    JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
   WHERE c.contype = 'f'
     AND c.confrelid IN ('auth.users'::regclass, 'public.users'::regclass)
     AND c.connamespace::regnamespace::text IN ('public', 'private', 'analytics', 'software_learning_private')
     AND c.confdeltype = 'n'
     -- Reviewed: ANA_007_ELIGIBILITY_AND_ERASURE.md lists why each one keeps
     -- its row. A new one needs the same review, or ON DELETE CASCADE.
     AND c.conrelid::regclass::text || '.' || a.attname NOT IN (
       -- purged first; what is left belongs to the app
       'learning_targets.created_by', 'knowledge_concepts.created_by', 'flashcards.user_id',
       'assessment_stimuli.created_by', 'assessment_items.user_id',
       'content_contributions.contributor_id',
       -- reports and suggestions people send to staff
       'moderation_reports.reporter_id', 'learning_check_disputes.reporter_id',
       'content_refresh_proposals.proposer_id', 'content_wanted_needs.proposed_by',
       -- cost ledger
       'usage_events.user_id',
       -- staff actions and their audit trail
       'content_contributions.reviewer_id', 'content_contribution_events.actor_id',
       'content_refresh_proposals.reviewer_id', 'content_refresh_proposal_events.actor_id',
       'content_wanted_needs.reviewed_by', 'content_wanted_links.linked_by',
       'learning_check_disputes.reviewer_id', 'moderation_roles.granted_by',
       'moderation_actions.moderator_id', 'community_config.updated_by',
       'community_review_audit.reviewer_id', 'external_resource_nominations.reviewed_by',
       'private.site_feature_controls.updated_by', 'private.site_feature_change_audit.actor_id',
       'private.content_review_evidence.recorded_by', 'private.prompt_golden_runs.recorded_by',
       'private.content_version_decisions.decided_by', 'private.catalog_duplicate_dismissals.dismissed_by',
       'private.product_analytics_eligibility_changes.changed_by',
       'private.partner_barred.barred_by',
       -- a school's agreement record outlives the people who asked, recorded or ended it
       'private.school_agreements.requested_by', 'private.school_agreements.recorded_by',
       'private.school_agreements.ended_by')$$,
  'Every foreign key that keeps a row after its person is deleted has been reviewed');
SELECT is_empty($$
  SELECT c.table_schema || '.' || c.table_name || '.' || c.column_name
    FROM information_schema.columns c
    JOIN information_schema.tables t USING (table_schema, table_name)
   WHERE t.table_type = 'BASE TABLE'
     AND c.table_schema IN ('public', 'private', 'analytics', 'software_learning_private')
     AND c.data_type = 'uuid'
     AND c.column_name ~ '(^|_)(user|owner|learner|author|creator|actor|reporter|reviewer|educator|moderator|proposer|contributor)(_auth_uid|_uid|_id)?$|_by$'
     AND NOT EXISTS (
       SELECT 1 FROM pg_constraint k
         JOIN pg_attribute a ON a.attrelid = k.conrelid AND a.attnum = ANY (k.conkey)
        WHERE k.contype = 'f' AND a.attname = c.column_name
          AND k.conrelid = format('%I.%I', c.table_schema, c.table_name)::regclass)
     AND c.table_schema || '.' || c.table_name || '.' || c.column_name NOT IN (
       'private.account_erasures_in_progress.user_id',
       'public.educator_verifications.verified_by',
       'public.educator_verification_audits.educator_id',
       'public.educator_verification_audits.reviewer_id')$$,
  'Every column that names a person has a foreign key, or a reviewed reason not to');

SELECT * FROM finish();
ROLLBACK;
