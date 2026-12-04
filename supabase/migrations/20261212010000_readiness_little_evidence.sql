-- Little evidence is not weak knowledge.
--
-- get_target_readiness_v2 scores a concept as accuracy x min(1, answers / 5)
-- and counts concepts not asked about yet as zero. A first diagnostic gives two
-- to four answers per concept, so a learner with every answer right scored
-- about 0.53 and was told "Needs Reinforcement", although no concept was in
-- that group.
--
-- The score, the top band and "not yet assessed" are unchanged. Only the limit
-- between 'developing' and 'needsReinforcement' is: a low score now means
-- 'needsReinforcement' only when the assessed concepts themselves average under
-- 0.60 without those two discounts. Wrong answers and forgetting (the review
-- forecast) still count in full.
--
-- The app computes exam parts itself with the same rule:
-- TargetReadiness.evaluate in lib/models/user_concept_state.dart.
--
-- The body is the 20261202030000 definition with only that change. CREATE OR
-- REPLACE keeps the existing grants.

CREATE OR REPLACE FUNCTION public.get_target_readiness_v2(p_target_version_id uuid, p_exam_date timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
DECLARE
  v_user_id UUID;
  v_target_date TIMESTAMPTZ;
  v_result JSONB;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to evaluate readiness' USING ERRCODE = '42501';
  END IF;

  -- Same rule as the other readiness functions: hidden drafts stay hidden.
  IF NOT private.target_version_content_readable(p_target_version_id) THEN
    RAISE EXCEPTION 'Target version not available' USING ERRCODE = '42501';
  END IF;

  v_target_date := COALESCE(p_exam_date, NOW());

  WITH node_core_concepts AS (
    SELECT
      cnc.concept_id AS cid,
      MAX(COALESCE(cnc.weight, 1.0))::NUMERIC AS max_w
    FROM public.curriculum_nodes cn
    JOIN public.curriculum_node_concepts cnc ON cnc.curriculum_node_id = cn.id
    WHERE cn.target_version_id = p_target_version_id
      AND cnc.relevance = 'core'
    GROUP BY cnc.concept_id
  ),
  concept_details AS (
    SELECT
      ncc.cid AS concept_id,
      COALESCE(kc.name, kc.slug, 'Concept ' || SUBSTRING(ncc.cid::TEXT FROM 1 FOR 8)) AS concept_title,
      ncc.max_w AS weight,
      CASE
        WHEN ucs.weighted_total > 0 THEN (ucs.weighted_correct / ucs.weighted_total)::NUMERIC
        ELSE 0.0
      END AS accuracy,
      COALESCE(ucs.evidence_count, 0) AS evidence_count,
      COALESCE(ucs.retrieval_band, 'unassessed') AS retrieval_band,
      ri.stability,
      ri.last_reviewed_at,
      CASE
        WHEN ri.stability IS NOT NULL AND ri.stability > 0 THEN
          GREATEST(0.0, LEAST(1.0,
            POWER(
              1.0 + 19.0 * (
                GREATEST(0.0, EXTRACT(EPOCH FROM (v_target_date - COALESCE(ri.last_reviewed_at, NOW()))) / 86400.0)
                / (9.0 * ri.stability)
              ),
              -0.5
            )::NUMERIC
          ))
        ELSE NULL
      END AS projected_retrievability
    FROM node_core_concepts ncc
    LEFT JOIN public.knowledge_concepts kc ON kc.id = ncc.cid
    LEFT JOIN public.user_concept_state ucs ON ucs.concept_id = ncc.cid AND ucs.user_id = v_user_id
    LEFT JOIN LATERAL (
      SELECT r.stability, r.last_reviewed_at
      FROM public.review_items r
      WHERE r.user_id = v_user_id
        AND r.content_id = ncc.cid::TEXT
        AND r.stability IS NOT NULL
      ORDER BY r.last_reviewed_at DESC NULLS LAST
      LIMIT 1
    ) ri ON true
  ),
  scored_concepts AS (
    SELECT
      cd.*,
      CASE
        WHEN cd.evidence_count > 0 OR cd.projected_retrievability IS NOT NULL THEN
          CASE
            WHEN cd.projected_retrievability IS NOT NULL THEN
              (0.60 * cd.projected_retrievability) + (0.40 * cd.accuracy)
            ELSE
              cd.accuracy * LEAST(1.0, cd.evidence_count / 5.0)
          END
        ELSE 0.0
      END AS concept_score,
      -- How well this concept is holding up, without the discount for few
      -- answers. With no answers yet, only the review forecast counts.
      CASE
        WHEN cd.projected_retrievability IS NULL THEN cd.accuracy
        WHEN cd.evidence_count > 0 THEN
          (0.60 * cd.projected_retrievability) + (0.40 * cd.accuracy)
        ELSE cd.projected_retrievability
      END AS answer_quality,
      CASE
        WHEN cd.evidence_count > 0 OR cd.projected_retrievability IS NOT NULL THEN 1
        ELSE 0
      END AS is_assessed
    FROM concept_details cd
  ),
  aggregates AS (
    SELECT
      COUNT(*)::INTEGER AS total_core,
      COALESCE(SUM(is_assessed), 0)::INTEGER AS assessed_count,
      COALESCE(SUM(weight), 0.0)::NUMERIC AS total_weight,
      CASE
        WHEN COALESCE(SUM(weight), 0.0) > 0 THEN
          COALESCE(SUM(concept_score * weight), 0.0) / SUM(weight)
        ELSE 0.0
      END::NUMERIC AS final_score,
      -- Same weighting, over the assessed concepts only.
      CASE
        WHEN COALESCE(SUM(weight) FILTER (WHERE is_assessed = 1), 0.0) > 0 THEN
          SUM(answer_quality * weight) FILTER (WHERE is_assessed = 1)
            / SUM(weight) FILTER (WHERE is_assessed = 1)
        ELSE 0.0
      END::NUMERIC AS assessed_quality,
      COALESCE(
        AVG(projected_retrievability) FILTER (WHERE projected_retrievability IS NOT NULL),
        0.0
      )::NUMERIC AS avg_retrievability,
      COUNT(*) FILTER (WHERE retrieval_band = 'well_established')::INTEGER AS dist_established,
      COUNT(*) FILTER (WHERE retrieval_band = 'well_retained')::INTEGER AS dist_retained,
      COUNT(*) FILTER (WHERE retrieval_band = 'developing')::INTEGER AS dist_developing,
      COUNT(*) FILTER (WHERE retrieval_band = 'needs_reinforcement')::INTEGER AS dist_reinforce,
      COUNT(*) FILTER (WHERE retrieval_band NOT IN ('well_established', 'well_retained', 'developing', 'needs_reinforcement'))::INTEGER AS dist_unassessed
    FROM scored_concepts
  ),
  weakest AS (
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'concept_id', sc.concept_id,
          'title', sc.concept_title,
          'score', ROUND(sc.concept_score, 3),
          'projected_retrievability', CASE WHEN sc.projected_retrievability IS NOT NULL THEN ROUND(sc.projected_retrievability, 3) ELSE NULL END,
          'evidence_count', sc.evidence_count
        )
      ),
      '[]'::jsonb
    ) AS weakest_concepts
    FROM (
      SELECT *
      FROM scored_concepts
      WHERE is_assessed = 1
      ORDER BY concept_score ASC, weight DESC
      LIMIT 5
    ) sc
  )
  SELECT
    jsonb_build_object(
      'target_version_id', p_target_version_id,
      'exam_date', v_target_date,
      'readiness_score', ROUND(agg.final_score, 4),
      'readiness_band', (
        CASE
          WHEN agg.total_core = 0 OR agg.assessed_count = 0 OR (agg.assessed_count::NUMERIC / GREATEST(1, agg.total_core)) < 0.20 THEN
            'notYetAssessed'
          WHEN agg.final_score >= 0.85 AND (agg.assessed_count::NUMERIC / agg.total_core) >= 0.80 THEN
            'strongCoverage'
          WHEN agg.final_score >= 0.60 AND (agg.assessed_count::NUMERIC / agg.total_core) >= 0.40 THEN
            'developing'
          -- The score is low only because there are few answers, or concepts
          -- not asked about yet. What was answered is holding up.
          WHEN agg.assessed_quality >= 0.60 THEN
            'developing'
          ELSE
            'needsReinforcement'
        END
      ),
      'total_core_concepts', agg.total_core,
      'assessed_concepts_count', agg.assessed_count,
      'average_retrievability', ROUND(agg.avg_retrievability, 4),
      'retrieval_bands', jsonb_build_object(
        'well_established', agg.dist_established,
        'well_retained', agg.dist_retained,
        'developing', agg.dist_developing,
        'needs_reinforcement', agg.dist_reinforce,
        'unassessed', agg.dist_unassessed
      ),
      'weakest_concepts', w.weakest_concepts
    )
  INTO v_result
  FROM aggregates agg
  CROSS JOIN weakest w;

  RETURN v_result;
END;
$function$;
