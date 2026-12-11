-- ANA-010: the audit of the SECURITY DEFINER functions signed-in users may call
-- (docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md).
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET search_path = public, extensions;
SELECT plan(28);

-- Fixtures: an owner, another learner, a guest; targets in each state.
INSERT INTO auth.users (id, email, is_anonymous) VALUES
  ('da010000-0000-4000-8000-000000000001', 'audit-owner@example.test', false),
  ('da010000-0000-4000-8000-000000000002', 'audit-learner@example.test', false),
  ('da010000-0000-4000-8000-000000000003', NULL, true);
INSERT INTO public.users (id, email) VALUES
  ('da010000-0000-4000-8000-000000000001', 'audit-owner@example.test'),
  ('da010000-0000-4000-8000-000000000002', 'audit-learner@example.test'),
  ('da010000-0000-4000-8000-000000000003', 'audit-guest@example.test')
ON CONFLICT DO NOTHING;

INSERT INTO public.learning_targets (id, slug, title, target_type, status, is_public, review_status, created_by) VALUES
  ('da010000-0000-4000-8000-000000000011', 'audit-private-draft', 'Private draft', 'certification', 'draft', false, 'unreviewed', 'da010000-0000-4000-8000-000000000001'),
  ('da010000-0000-4000-8000-000000000012', 'audit-flagged-draft', 'Draft flagged public', 'certification', 'draft', true, 'unreviewed', 'da010000-0000-4000-8000-000000000001'),
  ('da010000-0000-4000-8000-000000000013', 'audit-public', 'Public target', 'certification', 'published', true, 'approved', 'da010000-0000-4000-8000-000000000001');
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
  ('da010000-0000-4000-8000-000000000021', 'da010000-0000-4000-8000-000000000011', 'v1', 'Draft v1', 'draft'),
  ('da010000-0000-4000-8000-000000000022', 'da010000-0000-4000-8000-000000000013', 'v1', 'Public v1', 'published'),
  ('da010000-0000-4000-8000-000000000023', 'da010000-0000-4000-8000-000000000013', 'v0', 'Public v0', 'retired');
INSERT INTO public.knowledge_concepts (id, slug, name) VALUES
  ('da010000-0000-4000-8000-000000000031', 'audit-concept', 'Audit concept');
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type) VALUES
  ('da010000-0000-4000-8000-000000000041', 'da010000-0000-4000-8000-000000000021', 'Hidden objective', '1', 'objective'),
  ('da010000-0000-4000-8000-000000000042', 'da010000-0000-4000-8000-000000000022', 'Public objective', '1', 'objective'),
  ('da010000-0000-4000-8000-000000000043', 'da010000-0000-4000-8000-000000000023', 'Old objective', '1', 'objective');
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id, relevance) VALUES
  ('da010000-0000-4000-8000-000000000041', 'da010000-0000-4000-8000-000000000031', 'core'),
  ('da010000-0000-4000-8000-000000000042', 'da010000-0000-4000-8000-000000000031', 'core'),
  ('da010000-0000-4000-8000-000000000043', 'da010000-0000-4000-8000-000000000031', 'core');
INSERT INTO public.skills (id, name, slug) VALUES
  ('da010000-0000-4000-8000-000000000051', 'Audit skill', 'audit-skill');
INSERT INTO public.skill_assessments (id, skill_id, title, time_limit_minutes, is_active) VALUES
  ('da010000-0000-4000-8000-000000000052', 'da010000-0000-4000-8000-000000000051', 'Timed check', 10, true);
INSERT INTO public.courses (id, user_id, title, is_public) VALUES
  ('da010000-0000-4000-8000-000000000061', 'da010000-0000-4000-8000-000000000001', 'Public course', true),
  ('da010000-0000-4000-8000-000000000062', 'da010000-0000-4000-8000-000000000001', 'Second public course', true);

-- Calls every named function with NULL arguments as the current role and
-- returns the ones that did not refuse with 42501.
CREATE FUNCTION pg_temp.not_refused(p_names text[]) RETURNS text[]
LANGUAGE plpgsql AS $$
DECLARE
  v_fn record;
  v_open text[] := '{}'::text[];
BEGIN
  FOR v_fn IN
    SELECT p.proname,
           (SELECT string_agg('NULL::' || format_type(t, NULL), ', ' ORDER BY o)
              FROM unnest(p.proargtypes::oid[]) WITH ORDINALITY AS a(t, o)) AS args
      FROM pg_proc p
     WHERE p.pronamespace = 'public'::regnamespace AND p.proname = ANY (p_names)
     ORDER BY p.proname
  LOOP
    BEGIN
      EXECUTE format('SELECT * FROM public.%I(%s)', v_fn.proname, coalesce(v_fn.args, ''));
      v_open := v_open || v_fn.proname::text;
    EXCEPTION
      WHEN insufficient_privilege THEN NULL;
      WHEN OTHERS THEN v_open := v_open || (v_fn.proname || ' ' || SQLSTATE);
    END;
  END LOOP;
  RETURN v_open;
END;
$$;

CREATE TEMP TABLE staff_only AS SELECT ARRAY[
  'admin_list_site_features', 'admin_recent_site_feature_changes', 'admin_set_site_feature',
  'apply_moderation_action', 'compute_item_analytics', 'contribution_duplicate_candidates',
  'decide_check_disputes', 'decide_refresh_proposal', 'dismiss_catalog_duplicate',
  'get_catalog_duplicate_candidates', 'get_companion_outcome_report', 'get_content_review_evidence',
  'get_content_version_decisions', 'get_coverage_fill_list', 'get_curriculum_freshness',
  'get_generated_lesson_feedback_overview', 'get_item_analytics', 'get_learner_signal_report', 'get_lesson_comparisons',
  'get_product_analytics_daily', 'get_product_analytics_overview', 'get_prompt_pack_signals',
  'get_prompt_quality_overview', 'get_system_usage_telemetry', 'get_version_comparison',
  'get_version_decision_candidates', 'list_resource_nominations', 'open_learner_signal_reviews',
  'publish_lesson_contribution', 'record_content_review_evidence', 'record_content_version_decision',
  'record_prompt_golden_run', 'resolve_curriculum_refresh_item', 'review_community_answer',
  'review_community_question', 'review_lesson_contribution', 'review_resource_nomination',
  'review_wanted_need', 'seed_pilot_community_faqs', 'set_wanted_need_status',
  'start_lesson_comparison', 'stop_lesson_comparison', 'takedown_lesson_contribution', 'verify_educator_credential', 'wanted_priority_list',
  'get_school_requests', 'record_school_agreement', 'record_schools_legal_review'
] AS names;
GRANT SELECT ON staff_only TO authenticated;

-- 1. Standing guards -----------------------------------------------------------

-- A new definer function that never looks at the caller fails here. Add a guard
-- to it, or list it below once its body has been read and is meant for everyone:
--   exm03_has_protected_binding          policy helper: is this item protected
--   get_assessment_questions_for_taking  questions without the answer column
--   get_content_freshness                dates and checker of published items; feature-gated
--   get_goal_finder_made_for             titles of public goals and lessons linked to a need; feature-gated (FIO-6)
--   get_learner_summary                  wrapper; the api function checks the caller
--   get_programs_for_occupation          published College Scorecard programs; feature-gated (pay
--                                        hidden for a stated teen inside the private helper)
--   get_pathway_directory                published directory sections; feature-gated
--   get_readiness_checklists             published checklist content; feature-gated
--   get_site_feature_snapshot            feature switches, needed before sign-in
--   get_support_link                     the payment page address, only while support.donations is on
--   lesson_replacement                   id of a public lesson
--   list_published_contributions         published only
--   quarantined_check_items              content ids only
--   record_learner_progress              wrapper; the private core checks the caller
--   resolve_taxonomy_lineage             official classification history
--   search_programs                      as get_programs_for_occupation
SELECT is(
  (SELECT coalesce(array_agg(p.proname::text ORDER BY p.proname::text COLLATE "C"), '{}')
     FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.prosecdef
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND p.prosrc !~* ('auth\.(uid|role|jwt)\(\)|\mis_admin\(\)|\mis_moderator\(\)'
        || '|can_read_item_statistics\(\)|learner_resources_writer\(\)|learned_items_writer\(\)'
        || '|deadline_reminders_writer\(\)'
        || '|exm03_portability_owner\(\)'
        || '|target_version_content_readable\(|\mis_target_visible\(|\mis_target_version_visible\('
        || '|\mis_lesson_visible\(|private\.require_administrator\(\)'
        || '|private\.manager_require_caller\(\)|private\.child_profiles_require_parent\(\)'
        || '|private\.school_caller\(\)')),
  ARRAY['exm03_has_protected_binding', 'get_assessment_questions_for_taking',
        'get_content_freshness', 'get_goal_finder_made_for', 'get_learner_summary', 'get_pathway_directory', 'get_programs_for_occupation',
        'get_readiness_checklists',
        'get_site_feature_snapshot', 'get_support_link',
        'lesson_replacement', 'list_published_contributions', 'quarantined_check_items',
        'record_learner_progress', 'resolve_taxonomy_lineage', 'search_programs']::text[],
  'every definer function signed-in users can call looks at the caller, except the reviewed list');

SELECT is(
  (SELECT count(DISTINCT p.proname)::integer
     FROM pg_proc p, staff_only s
    WHERE p.pronamespace = 'public'::regnamespace AND p.proname = ANY (s.names)),
  (SELECT cardinality(names) FROM staff_only),
  'every staff-only function in the list exists');

-- 2. A guest -------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"da010000-0000-4000-8000-000000000003","role":"authenticated","is_anonymous":true}', true);

SELECT is(pg_temp.not_refused((SELECT names FROM staff_only)), '{}'::text[],
  'a guest is refused by every staff-only function');

SELECT throws_ok(
  $$ SELECT public.get_target_readiness_v2('da010000-0000-4000-8000-000000000021') $$,
  '42501', 'Target version not available', 'a guest cannot read readiness of a private draft');
SELECT is(
  (public.get_target_readiness_v2('da010000-0000-4000-8000-000000000022')->>'total_core_concepts')::integer,
  1, 'a guest still gets readiness for a public version');
SELECT is(
  (public.get_target_readiness_v2('da010000-0000-4000-8000-000000000023')->>'total_core_concepts')::integer,
  1, 'a guest still gets readiness for a retired public version');

SELECT throws_ok(
  $$ SELECT public.reset_my_progress('target', 'da010000-0000-4000-8000-000000000012', NULL) $$,
  'P0002', 'Reset target not found', 'a reset does not reveal the title of a draft flagged public');
SELECT is(
  public.reset_my_progress('target', 'da010000-0000-4000-8000-000000000013', NULL)->>'target_name',
  'Public target', 'a guest can still reset a public target');

-- 3. Another signed-in learner -------------------------------------------------

SELECT set_config('request.jwt.claims',
  '{"sub":"da010000-0000-4000-8000-000000000002","role":"authenticated","is_anonymous":false}', true);

SELECT is(pg_temp.not_refused((SELECT names FROM staff_only)), '{}'::text[],
  'a learner is refused by every staff-only function');
SELECT throws_ok(
  $$ SELECT public.get_target_readiness_v2('da010000-0000-4000-8000-000000000021') $$,
  '42501', 'Target version not available', 'another learner cannot read readiness of a private draft');
SELECT throws_ok(
  $$ SELECT public.reset_my_progress('target', 'da010000-0000-4000-8000-000000000011', NULL) $$,
  'P0002', 'Reset target not found', 'a reset does not reveal the title of a private draft');

-- Functions that take a user id accept only the caller's own.
SELECT throws_ok(
  $$ SELECT public.soft_delete_skill_attempts('da010000-0000-4000-8000-000000000001',
       'da010000-0000-4000-8000-000000000051') $$,
  'P0001', 'Not authorized', 'a learner cannot delete the attempts of another learner');
SELECT throws_ok(
  $$ SELECT public.increment_course_time('da010000-0000-4000-8000-000000000001',
       'da010000-0000-4000-8000-000000000061', 5) $$,
  'P0001', 'Not authorized', 'a learner cannot add study time for another learner');
SELECT throws_like(
  $$ SELECT public.evaluate_target_version_migration('da010000-0000-4000-8000-000000000001',
       'da010000-0000-4000-8000-000000000023', 'da010000-0000-4000-8000-000000000022') $$,
  'Unauthorized%', 'a learner cannot evaluate a migration for another learner');
SELECT throws_like(
  $$ SELECT public.migrate_user_context_target_version('da010000-0000-4000-8000-000000000001',
       gen_random_uuid(), 'da010000-0000-4000-8000-000000000022') $$,
  'Unauthorized%', 'a learner cannot migrate the goal of another learner');

-- Target lifecycle functions accept only the owner.
SELECT throws_like(
  $$ SELECT public.clean_draft_target_version('da010000-0000-4000-8000-000000000021') $$,
  'Unauthorized%', 'a learner cannot clean the draft of another owner');
SELECT throws_like(
  $$ SELECT public.publish_target_version('da010000-0000-4000-8000-000000000021', false) $$,
  'Unauthorized%', 'a learner cannot publish the draft of another owner');
SELECT throws_like(
  $$ SELECT public.retire_target_version('da010000-0000-4000-8000-000000000022') $$,
  'Unauthorized%', 'a learner cannot retire the version of another owner');
SELECT throws_like(
  $$ SELECT public.audit_target_version_readiness('da010000-0000-4000-8000-000000000021') $$,
  'Unauthorized%', 'a learner cannot audit the draft of another owner');

-- Timed assessments start no later than now.
INSERT INTO public.assessment_attempts (id, assessment_id, user_id, started_at) VALUES
  ('da010000-0000-4000-8000-000000000071', 'da010000-0000-4000-8000-000000000052',
   'da010000-0000-4000-8000-000000000002', now() + interval '1 hour'),
  ('da010000-0000-4000-8000-000000000072', 'da010000-0000-4000-8000-000000000052',
   'da010000-0000-4000-8000-000000000002', now() - interval '5 minutes');
SELECT is(
  (SELECT started_at FROM public.assessment_attempts WHERE id = 'da010000-0000-4000-8000-000000000071'),
  now(), 'an attempt inserted with a future start begins now');
SELECT is(
  (SELECT started_at FROM public.assessment_attempts WHERE id = 'da010000-0000-4000-8000-000000000072'),
  now() - interval '5 minutes', 'an earlier start is kept');
SELECT throws_ok(
  $$ UPDATE public.assessment_attempts SET started_at = now() + interval '1 hour'
      WHERE id = 'da010000-0000-4000-8000-000000000072' $$,
  '42501', NULL, 'the start cannot be moved afterwards');

-- Reports.
SELECT throws_ok(
  $$ SELECT public.submit_moderation_report('course', 'da010000-0000-4000-8000-000000000061',
       'spam', repeat('x', 1001)) $$,
  '22023', NULL, 'an oversized report description is refused');
SELECT isnt(
  public.submit_moderation_report('course', 'da010000-0000-4000-8000-000000000061', 'spam', repeat('x', 1000)),
  NULL, 'a 1000-character description is accepted');
SELECT isnt(
  public.submit_moderation_report('course', 'da010000-0000-4000-8000-000000000062', 'spam', NULL),
  NULL, 'a report without a description is accepted');

-- 4. The owner -----------------------------------------------------------------

SELECT set_config('request.jwt.claims',
  '{"sub":"da010000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}', true);

SELECT is(
  (public.get_target_readiness_v2('da010000-0000-4000-8000-000000000021')->>'total_core_concepts')::integer,
  1, 'the owner still gets readiness for a private draft');
SELECT is(
  public.reset_my_progress('target', 'da010000-0000-4000-8000-000000000012', NULL)->>'target_name',
  'Draft flagged public', 'the owner can still reset an own draft');
SELECT is(
  public.audit_target_version_readiness('da010000-0000-4000-8000-000000000021')->>'target_title',
  'Private draft', 'the owner can still audit an own draft');

SELECT * FROM finish();
ROLLBACK;
