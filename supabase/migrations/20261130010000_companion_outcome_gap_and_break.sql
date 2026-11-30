-- Companion to external resources, plan v1.0 §10: the two measures the
-- outcome report listed as "not measured" (gap offers opened, return after
-- a break).
--
-- Replaces get_companion_outcome_report (20261126010000). Everything it
-- already returned is unchanged. Two groups are added, both for opted-in
-- learners with an outside resource on the goal, both from product events
-- the ingestion already accepts (ANA-102), so no event type is added:
--   gap_offers_opened   resource_opened events with source_tier
--                       'companion_gap', sent when a learner taps "Open the
--                       LearningApp lesson" for an objective nothing of theirs
--                       covers. Counts learners and (learner, objective)
--                       pairs, and how many checkable pairs were followed by
--                       one of LearningApp's own checks within 7 days.
--   return_after_break  from app_session_started (once per app run): learners
--                       whose last session is 7 or more days ago (still away)
--                       and learners who are active now and came back from
--                       such a silence. Only sessions inside the event
--                       retention period can be seen.
-- Same rules as before: groups under 5 are withheld, and so is any figure
-- that would let a withheld one be worked out by subtraction. The gap group
-- gives no share of learners for that reason. The event carries the
-- objective's public id and nothing about what the learner studies outside.
-- Still admins and moderators only, read-only, descriptive: no comparison
-- between groups and no causal claim. It feeds no readiness, coverage or
-- evidence calculation.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_companion_outcome_report(p_target_version_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  c_min_group constant integer := 5;
  c_follow_up constant interval := interval '7 days';
  c_break constant interval := interval '7 days';
  v_target uuid;
  v_goal_learners bigint;
  v_with_resource bigint;
  v_listed bigint;
  v_ticked bigint;
  v_outline bigint;
  v_own_ai bigint;
  v_pairs bigint;
  v_pair_learners bigint;
  v_checked bigint;
  v_checked_learners bigint;
  v_mean numeric;
  v_share_ok boolean;
  v_mapping_ok boolean;
  v_check_ok boolean;
  v_gap_openers bigint;
  v_gap_pairs bigint;
  v_gap_checkable bigint;
  v_gap_checkable_learners bigint;
  v_gap_checked bigint;
  v_gap_checked_learners bigint;
  v_break_returned bigint;
  v_break_away bigint;
  v_gap_ok boolean;
  v_gap_check_ok boolean;
  v_break_ok boolean;
BEGIN
  IF NOT private.can_read_item_statistics() THEN
    RAISE EXCEPTION 'Admins and moderators only' USING ERRCODE = '42501';
  END IF;

  SELECT tv.target_id INTO v_target
  FROM public.target_versions tv WHERE tv.id = p_target_version_id;
  IF v_target IS NULL THEN
    RAISE EXCEPTION 'target_version_not_found' USING ERRCODE = 'P0002';
  END IF;

  WITH consenting AS (
    SELECT pc.user_id FROM analytics.product_consents pc WHERE pc.consented
  ),
  -- One row per opted-in learner with an outside resource on this goal: the
  -- furthest mapping rung they reached on any of them.
  per_learner AS (
    SELECT r.user_id,
           bool_or(EXISTS (SELECT 1 FROM public.learner_resource_objectives o
                           WHERE o.resource_id = r.id)) AS ticked,
           bool_or(EXISTS (SELECT 1 FROM public.learner_resource_sections s
                           WHERE s.resource_id = r.id AND s.map_source = 'outline_match')) AS outline,
           bool_or(EXISTS (SELECT 1 FROM public.learner_resource_sections s
                           WHERE s.resource_id = r.id AND s.map_source = 'own_ai')) AS own_ai
    FROM public.learner_external_resources r
    JOIN consenting c ON c.user_id = r.user_id
    WHERE r.target_id = v_target
    GROUP BY r.user_id
  ),
  studying AS (
    SELECT DISTINCT p.user_id
    FROM public.learner_activity_progress p
    JOIN consenting c ON c.user_id = p.user_id
    JOIN public.curriculum_node_lessons cnl
      ON p.content_kind = 'legacy_lesson' AND p.content_id = cnl.lesson_id::text
    JOIN public.curriculum_nodes n ON n.id = cnl.curriculum_node_id
    WHERE n.target_version_id = p_target_version_id
  )
  SELECT (SELECT count(*) FROM (SELECT user_id FROM studying UNION SELECT user_id FROM per_learner) u),
         (SELECT count(*) FROM per_learner),
         (SELECT count(*) FROM per_learner l WHERE NOT l.ticked AND NOT l.outline AND NOT l.own_ai),
         (SELECT count(*) FROM per_learner l WHERE l.ticked AND NOT l.outline AND NOT l.own_ai),
         (SELECT count(*) FROM per_learner l WHERE l.outline AND NOT l.own_ai),
         (SELECT count(*) FROM per_learner l WHERE l.own_ai)
    INTO v_goal_learners, v_with_resource, v_listed, v_ticked, v_outline, v_own_ai;

  WITH consenting AS (
    SELECT pc.user_id FROM analytics.product_consents pc WHERE pc.consented
  ),
  -- The same independent checks the learner-signal report counts.
  held AS (
    SELECT DISTINCT ai.id, ai.lesson_id
    FROM public.assessment_item_reference_validity v
    JOIN public.exam_reference_manifest_revisions mr ON mr.id = v.manifest_revision_id
    JOIN public.assessment_items ai ON ai.id = v.assessment_item_id
    WHERE mr.target_version_id = p_target_version_id
      AND mr.publication_status = 'published'
      AND v.usage_role = 'held_out_transfer'
      AND v.publication_status = 'published'
      AND v.review_status = 'approved'
      AND v.rights_review_status = 'approved'
      AND NOT private.held_out_item_unreliable(ai.id)
    UNION
    SELECT ai.id, ai.lesson_id
    FROM private.held_out_item_reviews r
    JOIN public.assessment_items ai ON ai.id = r.assessment_item_id
    WHERE r.target_version_id = p_target_version_id
      AND r.review_status = 'approved'
      AND r.item_content_sha256 = public.exam_reference_item_fingerprint(ai.id)
      AND NOT private.held_out_item_unreliable(ai.id)
  ),
  held_links AS (
    SELECT cnc.curriculum_node_id AS objective_id, h.id AS item_id
    FROM held h
    JOIN public.assessment_item_concepts aic ON aic.assessment_item_id = h.id
    JOIN public.curriculum_node_concepts cnc ON cnc.concept_id = aic.concept_id
    UNION
    SELECT cnl.curriculum_node_id, h.id
    FROM held h
    JOIN public.curriculum_node_lessons cnl ON cnl.lesson_id = h.lesson_id
  ),
  -- (learner, objective) pairs marked studied on this goal, at the earliest
  -- mark, for objectives LearningApp can actually check.
  studied AS (
    SELECT o.user_id, n.id AS objective_id, min(o.studied_at) AS studied_at
    FROM public.learner_resource_objectives o
    JOIN public.learner_external_resources r ON r.id = o.resource_id AND r.target_id = v_target
    JOIN consenting c ON c.user_id = o.user_id
    JOIN public.curriculum_nodes n
      ON n.target_version_id = p_target_version_id
     AND (n.code = o.objective_key OR (coalesce(n.code, '') = '' AND n.title = o.objective_key))
    WHERE o.studied_at IS NOT NULL
      AND EXISTS (SELECT 1 FROM held_links hl WHERE hl.objective_id = n.id)
    GROUP BY o.user_id, n.id
  ),
  followed AS (
    SELECT s.user_id, s.objective_id, avg(l.score) AS mean_score
    FROM studied s
    JOIN held_links hl ON hl.objective_id = s.objective_id
    JOIN private.item_response_log l
      ON l.item_id = hl.item_id AND l.user_id = s.user_id
     AND l.responded_at >= s.studied_at
     AND l.responded_at < s.studied_at + c_follow_up
    GROUP BY s.user_id, s.objective_id
  )
  SELECT (SELECT count(*) FROM studied),
         (SELECT count(DISTINCT user_id) FROM studied),
         (SELECT count(*) FROM followed),
         (SELECT count(DISTINCT user_id) FROM followed),
         (SELECT round(avg(mean_score)::numeric, 3) FROM followed)
    INTO v_pairs, v_pair_learners, v_checked, v_checked_learners, v_mean;

  -- Gap offers opened (plan §10): the learner tapped "Open the LearningApp
  -- lesson" for an objective their outside resources do not cover. The app
  -- records it as the existing product event resource_opened with
  -- source_tier 'companion_gap' and the objective's public id; no resource
  -- name or link is in it. Counted for opted-in learners with an outside
  -- resource on this goal, per (learner, objective), at the first tap.
  WITH consenting AS (
    SELECT pc.user_id FROM analytics.product_consents pc WHERE pc.consented
  ),
  with_resource AS (
    SELECT DISTINCT r.user_id
    FROM public.learner_external_resources r
    JOIN consenting c ON c.user_id = r.user_id
    WHERE r.target_id = v_target
  ),
  held AS (
    SELECT DISTINCT ai.id, ai.lesson_id
    FROM public.assessment_item_reference_validity v
    JOIN public.exam_reference_manifest_revisions mr ON mr.id = v.manifest_revision_id
    JOIN public.assessment_items ai ON ai.id = v.assessment_item_id
    WHERE mr.target_version_id = p_target_version_id
      AND mr.publication_status = 'published'
      AND v.usage_role = 'held_out_transfer'
      AND v.publication_status = 'published'
      AND v.review_status = 'approved'
      AND v.rights_review_status = 'approved'
      AND NOT private.held_out_item_unreliable(ai.id)
    UNION
    SELECT ai.id, ai.lesson_id
    FROM private.held_out_item_reviews r
    JOIN public.assessment_items ai ON ai.id = r.assessment_item_id
    WHERE r.target_version_id = p_target_version_id
      AND r.review_status = 'approved'
      AND r.item_content_sha256 = public.exam_reference_item_fingerprint(ai.id)
      AND NOT private.held_out_item_unreliable(ai.id)
  ),
  held_links AS (
    SELECT cnc.curriculum_node_id AS objective_id, h.id AS item_id
    FROM held h
    JOIN public.assessment_item_concepts aic ON aic.assessment_item_id = h.id
    JOIN public.curriculum_node_concepts cnc ON cnc.concept_id = aic.concept_id
    UNION
    SELECT cnl.curriculum_node_id, h.id
    FROM held h
    JOIN public.curriculum_node_lessons cnl ON cnl.lesson_id = h.lesson_id
  ),
  opened AS (
    SELECT e.user_id, n.id AS objective_id, min(e.received_at) AS opened_at
    FROM analytics.product_events e
    JOIN with_resource w ON w.user_id = e.user_id
    JOIN public.curriculum_nodes n
      ON n.target_version_id = p_target_version_id
     AND n.id::text = lower(e.properties->>'resource_id')
    WHERE e.event_name = 'resource_opened'
      AND e.properties->>'source_tier' = 'companion_gap'
    GROUP BY e.user_id, n.id
  ),
  checkable AS (
    SELECT o.* FROM opened o
    WHERE EXISTS (SELECT 1 FROM held_links hl WHERE hl.objective_id = o.objective_id)
  ),
  gap_followed AS (
    SELECT c.user_id, c.objective_id
    FROM checkable c
    JOIN held_links hl ON hl.objective_id = c.objective_id
    JOIN private.item_response_log l
      ON l.item_id = hl.item_id AND l.user_id = c.user_id
     AND l.responded_at >= c.opened_at
     AND l.responded_at < c.opened_at + c_follow_up
    GROUP BY c.user_id, c.objective_id
  )
  SELECT (SELECT count(DISTINCT user_id) FROM opened),
         (SELECT count(*) FROM opened),
         (SELECT count(*) FROM checkable),
         (SELECT count(DISTINCT user_id) FROM checkable),
         (SELECT count(*) FROM gap_followed),
         (SELECT count(DISTINCT user_id) FROM gap_followed)
    INTO v_gap_openers, v_gap_pairs, v_gap_checkable, v_gap_checkable_learners,
         v_gap_checked, v_gap_checked_learners;

  -- Return after a break (plan §10), from app_session_started, which the app
  -- records once per run. A break is c_break or longer with no session.
  -- still_away: the learner's last session is that long ago. returned: they
  -- are active now and came back from such a silence at least once. Only
  -- sessions still inside the event retention period can be seen.
  WITH consenting AS (
    SELECT pc.user_id FROM analytics.product_consents pc WHERE pc.consented
  ),
  with_resource AS (
    SELECT DISTINCT r.user_id
    FROM public.learner_external_resources r
    JOIN consenting c ON c.user_id = r.user_id
    WHERE r.target_id = v_target
  ),
  sessions AS (
    SELECT e.user_id, e.received_at,
           lag(e.received_at) OVER (PARTITION BY e.user_id ORDER BY e.received_at) AS previous_at
    FROM analytics.product_events e
    JOIN with_resource w ON w.user_id = e.user_id
    WHERE e.event_name = 'app_session_started'
  ),
  per_learner_sessions AS (
    SELECT s.user_id,
           max(s.received_at) AS last_at,
           coalesce(bool_or(s.received_at - s.previous_at >= c_break), false) AS came_back
    FROM sessions s
    GROUP BY s.user_id
  )
  SELECT count(*) FILTER (WHERE now() - p.last_at < c_break AND p.came_back),
         count(*) FILTER (WHERE now() - p.last_at >= c_break)
    INTO v_break_returned, v_break_away
  FROM per_learner_sessions p;

  -- A figure is shown only if it, and whatever is left when it is taken
  -- from its total, each rest on no accounts or on at least c_min_group.
  v_share_ok := v_goal_learners >= c_min_group
            AND v_with_resource >= c_min_group
            AND (v_goal_learners - v_with_resource = 0
                 OR v_goal_learners - v_with_resource >= c_min_group);
  v_mapping_ok := v_with_resource >= c_min_group
              AND (v_listed = 0 OR v_listed >= c_min_group)
              AND (v_ticked = 0 OR v_ticked >= c_min_group)
              AND (v_outline = 0 OR v_outline >= c_min_group)
              AND (v_own_ai = 0 OR v_own_ai >= c_min_group);
  v_check_ok := v_pair_learners >= c_min_group
            AND v_checked_learners >= c_min_group
            AND (v_pair_learners - v_checked_learners = 0
                 OR v_pair_learners - v_checked_learners >= c_min_group);

  v_gap_ok := v_gap_openers >= c_min_group
          AND (v_with_resource - v_gap_openers = 0
               OR v_with_resource - v_gap_openers >= c_min_group);
  v_gap_check_ok := v_gap_ok
                AND v_gap_checkable_learners >= c_min_group
                AND v_gap_checked_learners >= c_min_group
                AND (v_gap_checkable_learners - v_gap_checked_learners = 0
                     OR v_gap_checkable_learners - v_gap_checked_learners >= c_min_group);
  v_break_ok := v_break_returned + v_break_away >= c_min_group
            AND (v_break_returned = 0 OR v_break_returned >= c_min_group)
            AND (v_break_away = 0 OR v_break_away >= c_min_group)
            AND (v_with_resource - v_break_returned - v_break_away = 0
                 OR v_with_resource - v_break_returned - v_break_away >= c_min_group);

  RETURN jsonb_build_object(
    'target_version_id', p_target_version_id,
    'population', 'learners who opted in to product analytics',
    'thresholds', jsonb_build_object('min_group', c_min_group, 'follow_up_days', 7, 'break_days', 7),
    'goal_learners', CASE WHEN v_goal_learners >= c_min_group THEN v_goal_learners END,
    'goal_learners_status',
      CASE WHEN v_goal_learners >= c_min_group THEN 'ok' ELSE 'small_cohort_suppressed' END,
    'with_outside_resource', CASE WHEN v_share_ok THEN v_with_resource END,
    'outside_resource_share',
      CASE WHEN v_share_ok THEN round(v_with_resource::numeric / v_goal_learners, 3) END,
    'outside_resource_status', CASE WHEN v_share_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
    -- The furthest mapping rung each learner reached.
    'mapping', jsonb_build_object(
      'status', CASE WHEN v_mapping_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
      'listed_only', CASE WHEN v_mapping_ok THEN v_listed END,
      'ticked_objectives', CASE WHEN v_mapping_ok THEN v_ticked END,
      'outline_word_match', CASE WHEN v_mapping_ok THEN v_outline END,
      'outline_own_ai', CASE WHEN v_mapping_ok THEN v_own_ai END),
    'studied_then_checked', jsonb_build_object(
      'status', CASE WHEN v_check_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
      'studied_pairs', CASE WHEN v_check_ok THEN v_pairs END,
      'checked_within_7_days', CASE WHEN v_check_ok THEN v_checked END,
      'checked_share', CASE WHEN v_check_ok THEN round(v_checked::numeric / v_pairs, 3) END,
      'mean_check_score', CASE WHEN v_check_ok THEN v_mean END),
    -- Among learners with an outside resource on this goal. The share is
    -- left out on purpose: with it, the number of learners with a resource
    -- could be worked out even where that number is withheld above.
    'gap_offers_opened', jsonb_build_object(
      'status', CASE WHEN v_gap_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
      'learners_who_opened', CASE WHEN v_gap_ok THEN v_gap_openers END,
      'objectives_opened', CASE WHEN v_gap_ok THEN v_gap_pairs END,
      'check_status', CASE WHEN v_gap_check_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
      'checkable_objectives_opened', CASE WHEN v_gap_check_ok THEN v_gap_checkable END,
      'checked_within_7_days', CASE WHEN v_gap_check_ok THEN v_gap_checked END,
      'checked_share',
        CASE WHEN v_gap_check_ok THEN round(v_gap_checked::numeric / v_gap_checkable, 3) END),
    'return_after_break', jsonb_build_object(
      'status', CASE WHEN v_break_ok THEN 'ok' ELSE 'small_cohort_suppressed' END,
      'learners_with_break', CASE WHEN v_break_ok THEN v_break_returned + v_break_away END,
      'returned', CASE WHEN v_break_ok THEN v_break_returned END,
      'still_away', CASE WHEN v_break_ok THEN v_break_away END,
      'returned_share',
        CASE WHEN v_break_ok
             THEN round(v_break_returned::numeric / (v_break_returned + v_break_away), 3) END),
    'not_measured', jsonb_build_array(
      jsonb_build_object('measure', 'whether an objective opened from a gap later reaches strong',
        'reason', 'readiness is not recomputed per learner here; the report counts a check within 7 days instead'),
      jsonb_build_object('measure', 'readiness with and without outside resources',
        'reason', 'not defined yet; would be descriptive only, with no causal claim'),
      jsonb_build_object('measure', 'pages visited, watch time, resource names or links',
        'reason', 'never collected, by design')),
    'note', 'Descriptive only. Marked studied is self-report; this counts how often a real check followed it.'
  );
END;
$$;
REVOKE ALL ON FUNCTION public.get_companion_outcome_report(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_companion_outcome_report(uuid) TO authenticated, service_role;

COMMIT;
