-- ANA-010 follow-up: catalogue and scope functions must honour draft/private
-- visibility. Found while auditing the SECURITY DEFINER functions `anon` may
-- call (docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md): they ran with owner
-- rights and skipped the row-level-security rules, so anyone could search
-- private draft targets and read their outline.
--
-- 1. Functions that read only browser-granted tables become SECURITY INVOKER,
--    so the existing policies decide. Both the `api` function and its `public`
--    wrapper change: a definer wrapper would call the inner one as the owner.
-- 2. Functions that must count protected items keep definer rights and check
--    private.target_version_content_readable() first. Their bodies are
--    otherwise the previous definitions, unchanged.

-- 1. The caller's own access rules --------------------------------------------

ALTER FUNCTION api.search_catalog(text, text, integer) SECURITY INVOKER;
ALTER FUNCTION public.search_catalog(text, text, integer) SECURITY INVOKER;
ALTER FUNCTION api.resolve_scope(jsonb) SECURITY INVOKER;
ALTER FUNCTION public.resolve_scope(jsonb) SECURITY INVOKER;
ALTER FUNCTION public.resolve_canonical_concept(text, text, uuid) SECURITY INVOKER;

-- 2. One shared check for version content -------------------------------------

-- Published or retired versions of public, non-draft targets are public (guests
-- may read retired ones, 20261124060000). Otherwise: the owner, a reviewer of a
-- review-ready version, a learner enrolled in a retired version, an admin or
-- service_role.
CREATE FUNCTION private.target_version_content_readable(p_target_version_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
      SELECT 1
        FROM public.target_versions tv
        JOIN public.learning_targets lt ON lt.id = tv.target_id
       WHERE tv.id = p_target_version_id
         AND tv.status IN ('published', 'retired')
         AND lt.is_public
         AND lt.status <> 'draft')
    OR public.is_target_version_visible(p_target_version_id)
    OR public.has_historical_target_version_access(p_target_version_id, (SELECT auth.uid()))
    OR private.is_admin();
$$;

-- Called only from the definer functions below.
REVOKE ALL ON FUNCTION private.target_version_content_readable(uuid)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_target_readiness_coverage(p_target_version_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  c_min_items constant integer := 6;
  c_provisional constant numeric := 0.60;
  c_full constant numeric := 0.90;
  v_total integer;
  v_covered integer;
  v_weight_all numeric;
  v_weight_covered numeric;
  v_editorial boolean;
  v_ratio numeric;
  v_ai_items integer;
  v_human_items integer;
BEGIN
  -- Coverage describes published content, not a learner, so signed-out
  -- guests may read it for published or retired versions of public targets
  -- (20261124060000). Anything else needs access to
  -- that version (private.target_version_content_readable).
  IF NOT private.target_version_content_readable(p_target_version_id) THEN
    RAISE EXCEPTION '%', CASE WHEN (SELECT auth.uid()) IS NULL
      THEN 'Authentication required' ELSE 'Target version not available' END
      USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.readiness_coverage_gate') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;

  WITH domains AS (
    SELECT n.id, n.weight
    FROM public.curriculum_nodes n
    WHERE n.target_version_id = p_target_version_id
      AND n.node_type = 'domain'
  ),
  flags AS (
    SELECT coalesce(bool_and(d.weight IS NOT NULL AND d.weight > 0), false) AS all_weighted
    FROM domains d
  ),
  domain_w AS (
    SELECT d.id,
           CASE WHEN f.all_weighted
                THEN d.weight / sum(d.weight) OVER ()
                ELSE 1.0 / count(*) OVER ()
           END AS w
    FROM domains d CROSS JOIN flags f
  ),
  objectives AS (
    SELECT o.id,
           dw.w / count(*) OVER (PARTITION BY o.parent_id) AS w
    FROM public.curriculum_nodes o
    JOIN domain_w dw ON dw.id = o.parent_id
    WHERE o.target_version_id = p_target_version_id
      AND o.node_type = 'objective'
  ),
  held AS (
    -- Exam-reference held-out bindings made for this target version.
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
    -- General held-out items (20261124020000): an approved review whose
    -- fingerprint still matches the live item.
    SELECT ai.id, ai.lesson_id
    FROM private.held_out_item_reviews r
    JOIN public.assessment_items ai ON ai.id = r.assessment_item_id
    WHERE r.target_version_id = p_target_version_id
      AND r.review_status = 'approved'
      AND r.item_content_sha256 = public.exam_reference_item_fingerprint(ai.id)
      AND NOT private.held_out_item_unreliable(ai.id)
  ),
  links AS (
    -- An item reaches an objective through its concepts or its lesson.
    SELECT cnc.curriculum_node_id AS objective_id, h.id AS item_id
    FROM held h
    JOIN public.assessment_item_concepts aic ON aic.assessment_item_id = h.id
    JOIN public.curriculum_node_concepts cnc ON cnc.concept_id = aic.concept_id
    UNION
    SELECT cnl.curriculum_node_id, h.id
    FROM held h
    JOIN public.curriculum_node_lessons cnl ON cnl.lesson_id = h.lesson_id
  ),
  held_out AS (
    SELECT l.objective_id, count(DISTINCT l.item_id) AS n
    FROM links l
    JOIN objectives ob ON ob.id = l.objective_id
    GROUP BY l.objective_id
  )
  SELECT count(*)::integer,
         count(*) FILTER (WHERE coalesce(h.n, 0) >= c_min_items)::integer,
         coalesce(sum(ob.w), 0),
         coalesce(sum(ob.w) FILTER (WHERE coalesce(h.n, 0) >= c_min_items), 0),
         NOT (SELECT all_weighted FROM flags)
  INTO v_total, v_covered, v_weight_all, v_weight_covered, v_editorial
  FROM objectives ob
  LEFT JOIN held_out h ON h.objective_id = ob.id;

  -- Who reviewed the held-out items that count (20261124030000, D-16).
  WITH objectives AS (
    SELECT o.id FROM public.curriculum_nodes o
    WHERE o.target_version_id = p_target_version_id AND o.node_type = 'objective'
  ),
  kinds AS (
    SELECT DISTINCT ai.id, 'human'::text AS kind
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
    SELECT r.assessment_item_id, r.reviewer_kind
    FROM private.held_out_item_reviews r
    WHERE r.target_version_id = p_target_version_id
      AND r.review_status = 'approved'
      AND r.item_content_sha256 = public.exam_reference_item_fingerprint(r.assessment_item_id)
      AND NOT private.held_out_item_unreliable(r.assessment_item_id)
  )
  SELECT count(*) FILTER (WHERE k.kind = 'ai')::integer,
         count(*) FILTER (WHERE k.kind = 'human')::integer
  INTO v_ai_items, v_human_items
  FROM kinds k
  WHERE EXISTS (
    SELECT 1 FROM public.assessment_item_concepts aic
    JOIN public.curriculum_node_concepts cnc ON cnc.concept_id = aic.concept_id
    JOIN objectives ob ON ob.id = cnc.curriculum_node_id
    WHERE aic.assessment_item_id = k.id
  ) OR EXISTS (
    SELECT 1 FROM public.assessment_items ai
    JOIN public.curriculum_node_lessons cnl ON cnl.lesson_id = ai.lesson_id
    JOIN objectives ob ON ob.id = cnl.curriculum_node_id
    WHERE ai.id = k.id
  );

  v_ratio := CASE WHEN v_weight_all > 0 THEN round(v_weight_covered / v_weight_all, 4) ELSE 0 END;

  RETURN jsonb_build_object(
    'enabled', true,
    'state', CASE WHEN v_total > 0 AND v_ratio >= c_full THEN 'full'
                  WHEN v_total > 0 AND v_ratio >= c_provisional THEN 'provisional'
                  ELSE 'hidden' END,
    'covered_weight', v_ratio,
    'objectives_total', v_total,
    'objectives_covered', v_covered,
    'min_held_out_items', c_min_items,
    'provisional_threshold', c_provisional,
    'full_threshold', c_full,
    'weights_editorial', coalesce(v_editorial, true),
    'review_basis', CASE WHEN coalesce(v_ai_items, 0) + coalesce(v_human_items, 0) = 0 THEN NULL
                         WHEN coalesce(v_ai_items, 0) = 0 THEN 'human'
                         WHEN coalesce(v_human_items, 0) = 0 THEN 'ai'
                         ELSE 'mixed' END
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_target_objective_readiness(p_target_version_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  c_min_held_out constant integer := 6;
  c_strong_score constant numeric := 0.85;
  c_strong_assessed constant numeric := 0.80;
  v_uid uuid := (SELECT auth.uid());
  v_result jsonb;
BEGIN
  IF NOT private.target_version_content_readable(p_target_version_id) THEN
    RAISE EXCEPTION '%', CASE WHEN (SELECT auth.uid()) IS NULL
      THEN 'Authentication required' ELSE 'Target version not available' END
      USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.objective_readiness_view') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;

  WITH domains AS (
    SELECT n.id, n.code, n.title, n.weight, n.sort_order
    FROM public.curriculum_nodes n
    WHERE n.target_version_id = p_target_version_id
      AND n.node_type = 'domain'
  ),
  flags AS (
    SELECT coalesce(bool_and(d.weight IS NOT NULL AND d.weight > 0), false) AS all_weighted
    FROM domains d
  ),
  domain_w AS (
    SELECT d.*,
           CASE WHEN f.all_weighted
                THEN d.weight / sum(d.weight) OVER ()
                ELSE 1.0 / count(*) OVER ()
           END AS share
    FROM domains d CROSS JOIN flags f
  ),
  objectives AS (
    SELECT o.id, o.parent_id AS domain_id, o.code, o.title, o.sort_order
    FROM public.curriculum_nodes o
    JOIN domains d ON d.id = o.parent_id
    WHERE o.target_version_id = p_target_version_id
      AND o.node_type = 'objective'
  ),
  held AS (
    -- Same held-out sources as get_target_readiness_coverage.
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
  held_counts AS (
    SELECT l.objective_id, count(DISTINCT l.item_id) AS n
    FROM held_links l
    JOIN objectives o ON o.id = l.objective_id
    GROUP BY l.objective_id
  ),
  obj_concepts AS (
    SELECT cnc.curriculum_node_id AS objective_id, cnc.concept_id,
           coalesce(cnc.weight, 1.0)::numeric AS w
    FROM public.curriculum_node_concepts cnc
    JOIN objectives o ON o.id = cnc.curriculum_node_id
    WHERE cnc.relevance = 'core'
  ),
  concept_scores AS (
    SELECT oc.objective_id, oc.concept_id, oc.w,
           (coalesce(ucs.evidence_count, 0) > 0 OR ri.stability IS NOT NULL) AS assessed,
           CASE
             WHEN ri.stability IS NOT NULL AND ri.stability > 0 THEN
               0.60 * greatest(0.0, least(1.0, power(
                 1.0 + 19.0 * (greatest(0.0, extract(epoch FROM (now() - coalesce(ri.last_reviewed_at, now()))) / 86400.0)
                               / (9.0 * ri.stability)),
                 -0.5)::numeric))
               + 0.40 * CASE WHEN ucs.weighted_total > 0 THEN (ucs.weighted_correct / ucs.weighted_total)::numeric ELSE 0.0 END
             WHEN coalesce(ucs.evidence_count, 0) > 0 THEN
               CASE WHEN ucs.weighted_total > 0 THEN (ucs.weighted_correct / ucs.weighted_total)::numeric ELSE 0.0 END
               * least(1.0, ucs.evidence_count / 5.0)
             ELSE 0.0
           END AS score
    FROM obj_concepts oc
    LEFT JOIN public.user_concept_state ucs
      ON v_uid IS NOT NULL AND ucs.concept_id = oc.concept_id AND ucs.user_id = v_uid
    LEFT JOIN LATERAL (
      SELECT r.stability, r.last_reviewed_at
      FROM public.review_items r
      WHERE v_uid IS NOT NULL
        AND r.user_id = v_uid
        AND r.content_id = oc.concept_id::text
        AND r.stability IS NOT NULL
      ORDER BY r.last_reviewed_at DESC NULLS LAST
      LIMIT 1
    ) ri ON true
  ),
  obj_rollup AS (
    SELECT o.id, o.domain_id, o.code, o.title, o.sort_order,
           EXISTS (SELECT 1 FROM public.curriculum_node_lessons cnl
                   WHERE cnl.curriculum_node_id = o.id) AS has_lessons,
           coalesce(max(h.n), 0) AS held_out,
           count(cs.concept_id) AS concepts,
           count(cs.concept_id) FILTER (WHERE cs.assessed) AS assessed,
           CASE WHEN sum(cs.w) > 0 THEN sum(cs.score * cs.w) / sum(cs.w) END AS score
    FROM objectives o
    LEFT JOIN held_counts h ON h.objective_id = o.id
    LEFT JOIN concept_scores cs ON cs.objective_id = o.id
    GROUP BY o.id, o.domain_id, o.code, o.title, o.sort_order
  ),
  obj_status AS (
    SELECT r.*,
           r.held_out >= c_min_held_out AS checked,
           CASE
             WHEN NOT r.has_lessons THEN 'not_available'
             WHEN r.assessed = 0 THEN 'not_started'
             WHEN r.held_out >= c_min_held_out
                  AND r.concepts > 0
                  AND r.assessed::numeric / r.concepts >= c_strong_assessed
                  AND r.score >= c_strong_score THEN 'strong'
             ELSE 'building'
           END AS status
    FROM obj_rollup r
  ),
  domain_status AS (
    SELECT d.id,
           CASE
             WHEN NOT EXISTS (SELECT 1 FROM obj_status s WHERE s.domain_id = d.id) THEN
               CASE WHEN EXISTS (SELECT 1 FROM public.curriculum_node_lessons cnl
                                 WHERE cnl.curriculum_node_id = d.id)
                    THEN 'not_started' ELSE 'not_available' END
             WHEN NOT EXISTS (SELECT 1 FROM obj_status s
                              WHERE s.domain_id = d.id AND s.status <> 'not_available') THEN 'not_available'
             WHEN NOT EXISTS (SELECT 1 FROM obj_status s
                              WHERE s.domain_id = d.id AND s.status NOT IN ('strong', 'not_available')) THEN 'strong'
             WHEN NOT EXISTS (SELECT 1 FROM obj_status s
                              WHERE s.domain_id = d.id AND s.status IN ('strong', 'building')) THEN 'not_started'
             ELSE 'building'
           END AS status
    FROM domains d
  )
  SELECT jsonb_build_object(
    'enabled', true,
    'signed_in', v_uid IS NOT NULL,
    'weights_editorial', NOT (SELECT all_weighted FROM flags),
    'min_held_out_items', c_min_held_out,
    'domains', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
               'code', d.code,
               'title', d.title,
               'weight_share', round(d.share, 4),
               'status', ds.status,
               'objectives', coalesce((
                 SELECT jsonb_agg(jsonb_build_object(
                          'code', s.code,
                          'title', s.title,
                          'status', s.status,
                          'checked', s.checked,
                          'concepts', s.concepts,
                          'assessed', s.assessed
                        ) ORDER BY s.sort_order, s.code)
                 FROM obj_status s
                 WHERE s.domain_id = d.id
               ), '[]'::jsonb)
             ) ORDER BY d.sort_order, d.code)
      FROM domain_w d
      JOIN domain_status ds ON ds.id = d.id
    ), '[]'::jsonb)
  )
  INTO v_result;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_target_study_estimates(p_target_version_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.target_version_content_readable(p_target_version_id) THEN
    RAISE EXCEPTION '%', CASE WHEN (SELECT auth.uid()) IS NULL
      THEN 'Authentication required' ELSE 'Target version not available' END
      USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.readiness_projection') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;

  WITH objectives AS (
    SELECT o.id, o.code, o.sort_order
    FROM public.curriculum_nodes o
    WHERE o.target_version_id = p_target_version_id
      AND o.node_type = 'objective'
  ),
  obj_lessons AS (
    SELECT DISTINCT o.id AS objective_id, cnl.lesson_id
    FROM objectives o
    JOIN public.curriculum_node_lessons cnl ON cnl.curriculum_node_id = o.id
  ),
  words AS (
    SELECT ol.objective_id,
           coalesce(sum(coalesce(array_length(
             regexp_split_to_array(btrim(s.v #>> '{}'), '\s+'), 1), 0)), 0) AS n
    FROM obj_lessons ol
    JOIN public.lesson_blocks b ON b.lesson_id = ol.lesson_id
    CROSS JOIN LATERAL jsonb_path_query(b.content, 'strict $.** ? (@.type() == "string")') AS s(v)
    WHERE btrim(s.v #>> '{}') <> ''
    GROUP BY ol.objective_id
  ),
  blocks AS (
    SELECT ol.objective_id,
           count(*) FILTER (WHERE b.block_type = 'practice_prompt') AS prompts,
           count(*) FILTER (WHERE b.block_type = 'performance_task') AS tasks
    FROM obj_lessons ol
    JOIN public.lesson_blocks b ON b.lesson_id = ol.lesson_id
    GROUP BY ol.objective_id
  ),
  graded AS (
    SELECT ol.objective_id,
           (SELECT count(*) FROM public.assessment_items ai WHERE ai.lesson_id = ol.lesson_id)
           + (SELECT count(*) FROM public.questions q WHERE q.lesson_id = ol.lesson_id) AS n
    FROM obj_lessons ol
  ),
  graded_sum AS (
    SELECT objective_id, sum(n) AS n FROM graded GROUP BY objective_id
  ),
  estimates AS (
    SELECT o.code, o.sort_order,
           EXISTS (SELECT 1 FROM obj_lessons ol WHERE ol.objective_id = o.id) AS has_lessons,
           coalesce(w.n, 0) AS words,
           coalesce(bl.prompts, 0) AS prompts,
           coalesce(bl.tasks, 0) AS tasks,
           coalesce(g.n, 0) AS graded
    FROM objectives o
    LEFT JOIN words w ON w.objective_id = o.id
    LEFT JOIN blocks bl ON bl.objective_id = o.id
    LEFT JOIN graded_sum g ON g.objective_id = o.id
  )
  SELECT jsonb_build_object(
    'enabled', true,
    'method', 'content-v1',
    'objectives', coalesce(jsonb_agg(
      CASE WHEN e.has_lessons THEN
        jsonb_build_object(
          'code', e.code,
          'minutes_low', greatest(5, round(e.words / 180.0 + 2 * e.prompts + 1 * e.graded + 20 * e.tasks)),
          'minutes_high', greatest(5, round(e.words / 100.0 + 4 * e.prompts + 2 * e.graded + 45 * e.tasks)),
          'words', e.words, 'practice_prompts', e.prompts, 'graded_questions', e.graded, 'tasks', e.tasks)
      ELSE
        jsonb_build_object('code', e.code, 'minutes_low', NULL, 'minutes_high', NULL)
      END
      ORDER BY e.sort_order, e.code), '[]'::jsonb)
  )
  INTO v_result
  FROM estimates e;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_coverage_matrix(p_target_slug text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_version uuid;
  v_rows jsonb;
BEGIN
  SELECT v.id INTO v_version
  FROM public.learning_targets t
  JOIN public.target_versions v ON v.target_id = t.id AND v.status = 'published'
  WHERE t.slug = p_target_slug
     AND private.target_version_content_readable(v.id)
  ORDER BY v.updated_at DESC
  LIMIT 1;
  IF v_version IS NULL THEN
    RETURN jsonb_build_object('target_slug', p_target_slug, 'objectives', '[]'::jsonb);
  END IF;

  WITH held AS (
    -- Independent checks for this version: the same sources and rules as
    -- get_target_readiness_coverage (approved, fingerprint-matching, not
    -- flagged unreliable while a report is open).
    SELECT DISTINCT ai.id, ai.lesson_id
    FROM public.assessment_item_reference_validity v
    JOIN public.exam_reference_manifest_revisions mr ON mr.id = v.manifest_revision_id
    JOIN public.assessment_items ai ON ai.id = v.assessment_item_id
    WHERE mr.target_version_id = v_version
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
    WHERE r.target_version_id = v_version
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
  base AS (
    SELECT n.id, n.code, n.title, coalesce(n.sort_order, 0) AS sort,
      count(DISTINCT l.id) AS lessons,
      coalesce((SELECT jsonb_agg(DISTINCT t) FROM public.curriculum_node_lessons c2
                JOIN public.lessons l2 ON l2.id = c2.lesson_id
                CROSS JOIN LATERAL unnest(l2.tags) t
                WHERE c2.curriculum_node_id = n.id), '[]'::jsonb) AS tags,
      coalesce((SELECT array_agg(DISTINCT t) FROM public.curriculum_node_lessons c2
                JOIN public.lessons l2 ON l2.id = c2.lesson_id
                CROSS JOIN LATERAL unnest(l2.tags) t
                WHERE c2.curriculum_node_id = n.id AND NOT private.is_generic_tag(t)), '{}') AS topic_tags,
      bool_or('unreviewed' = ANY (l.tags)) AS unreviewed,
      (SELECT count(*) FROM public.curriculum_node_lessons c3
       JOIN public.lesson_blocks b ON b.lesson_id = c3.lesson_id
       WHERE c3.curriculum_node_id = n.id AND b.block_type IN ('markdown','callout','formula','table')) AS teach_blocks,
      (SELECT count(*) FROM public.curriculum_node_lessons c3
       JOIN public.lesson_blocks b ON b.lesson_id = c3.lesson_id
       WHERE c3.curriculum_node_id = n.id
         AND (b.block_type = 'example'
              -- imported worked examples are reading blocks
              OR (b.block_type = 'markdown' AND b.content->>'text' ~ '^\*\*Example'))) AS example_blocks,
      (SELECT count(*) FROM public.curriculum_node_lessons c3
       JOIN public.lesson_blocks b ON b.lesson_id = c3.lesson_id
       WHERE c3.curriculum_node_id = n.id AND b.block_type = 'practice_prompt') AS practice_items,
      (SELECT count(*) FROM public.curriculum_node_lessons c3
       JOIN public.assessment_items a ON a.lesson_id = c3.lesson_id
       WHERE c3.curriculum_node_id = n.id) AS check_items,
      -- (20261124130000) check_items keeps its meaning (graded questions in
      -- the lessons, i.e. practice); independent checks are counted apart.
      (SELECT count(DISTINCT hl.item_id) FROM held_links hl
       WHERE hl.objective_id = n.id) AS held_out_items,
      (SELECT count(*) FROM public.curriculum_node_lessons c3
       JOIN public.questions q ON q.lesson_id = c3.lesson_id
       WHERE c3.curriculum_node_id = n.id) AS lesson_questions
    FROM public.curriculum_nodes n
    LEFT JOIN public.curriculum_node_lessons c ON c.curriculum_node_id = n.id
    LEFT JOIN public.lessons l ON l.id = c.lesson_id
    WHERE n.target_version_id = v_version AND n.node_type = 'objective'
    GROUP BY n.id
  ),
  terms AS (
    SELECT b.*,
      greatest(1, (SELECT count(DISTINCT v2.target_id)::integer
                   FROM public.lessons l2
                   JOIN public.target_versions v2 ON v2.id = l2.origin_target_version_id AND v2.status = 'published'
                   WHERE l2.tags && b.topic_tags)) AS fan_in,
      (SELECT coalesce(sum(CASE WHEN x.cnt >= private.wanted_vote_floor() THEN x.cnt ELSE 0 END), 0)::integer
       FROM (SELECT count(*) AS cnt FROM public.content_wanted_needs w
             JOIN public.content_wanted_votes vt ON vt.need_id = w.id
             WHERE w.status = 'open' AND w.subject_tag = ANY (b.topic_tags)
             GROUP BY w.id) x) AS gap_count,
      -- Practice counts reveal-the-answer prompts and graded questions;
      -- Check needs at least 6 independent checks (plan v1.2 §8.2, D-14).
      ((b.teach_blocks = 0)::int + (b.example_blocks = 0)::int
        + (b.practice_items + b.check_items + b.lesson_questions = 0)::int + (b.held_out_items < 6)::int)::numeric / 4 AS deficit
    FROM base b
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'objective_id', t.id,
      'code', t.code,
      'title', t.title,
      'sort', t.sort,
      'lessons', t.lessons,
      'tags', t.tags,
      'unreviewed', t.unreviewed,
      'teach_blocks', t.teach_blocks,
      'example_blocks', t.example_blocks,
      'practice_items', t.practice_items,
      'check_items', t.check_items,
      'graded_practice_items', t.check_items + t.lesson_questions,
      'held_out_items', t.held_out_items,
      'fan_in', t.fan_in,
      'gap_count', t.gap_count,
      'priority', round((t.fan_in * (1 + least(1.0, ln(1 + t.gap_count) / ln(101))) * t.deficit)::numeric, 3))
    ORDER BY t.sort, t.title), '[]'::jsonb)
  INTO v_rows
  FROM terms t;

  RETURN jsonb_build_object('target_slug', p_target_slug, 'objectives', v_rows);
END;
$function$;

CREATE OR REPLACE FUNCTION public.find_rescue_candidates(p_lesson_id uuid, p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_tags text[];
BEGIN
  IF NOT private.site_feature_enabled('learning.quick_rescue') THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT coalesce(array_agg(DISTINCT t) FILTER (WHERE NOT private.is_generic_tag(t)), '{}')
    INTO v_tags
  FROM public.lessons l
  CROSS JOIN LATERAL unnest(coalesce(l.tags, '{}')) t
  WHERE l.id = p_lesson_id
    AND (l.user_id = (SELECT auth.uid())
          OR (l.visibility = 'public'
              AND (l.origin_target_version_id IS NULL
                   OR private.target_version_content_readable(l.origin_target_version_id))));
  IF cardinality(v_tags) = 0 THEN
    RETURN '[]'::jsonb;
  END IF;

  RETURN coalesce((
    SELECT jsonb_agg(c ORDER BY (c->>'rank_shared')::int DESC, (c->>'rank_cover')::int DESC,
                                (c->>'reviewed')::boolean DESC, c->>'title')
    FROM (
      SELECT jsonb_build_object(
        'lesson_id', l.id,
        'title', l.title,
        'target_title', tg.title,
        'shared_tags', to_jsonb(ARRAY(SELECT x FROM (SELECT unnest(l.tags) INTERSECT SELECT unnest(v_tags)) i(x) ORDER BY x)),
        'reviewed', NOT ('unreviewed' = ANY (coalesce(l.tags, '{}'))),
        'has_example', ex.n > 0,
        'has_practice', pr.n > 0,
        'has_check', ck.n > 0,
        'rank_shared', cardinality(ARRAY(SELECT unnest(l.tags) INTERSECT SELECT unnest(v_tags))),
        'rank_cover', (ex.n > 0)::int + (pr.n > 0)::int + (ck.n > 0)::int) AS c
      FROM public.lessons l
      LEFT JOIN public.target_versions v ON v.id = l.origin_target_version_id
      LEFT JOIN public.learning_targets tg ON tg.id = v.target_id
      CROSS JOIN LATERAL (SELECT count(*) AS n FROM public.lesson_blocks b WHERE b.lesson_id = l.id
                          AND (b.block_type = 'example'
                               OR (b.block_type = 'markdown' AND b.content->>'text' ~ '^\*\*Example'))) ex
      CROSS JOIN LATERAL (SELECT count(*) AS n FROM public.lesson_blocks b WHERE b.lesson_id = l.id
                          AND b.block_type = 'practice_prompt') pr
      CROSS JOIN LATERAL (SELECT count(*) AS n FROM public.assessment_items a WHERE a.lesson_id = l.id) ck
      WHERE l.id <> p_lesson_id
        AND l.visibility = 'public'
        AND (l.origin_target_version_id IS NULL
             OR (v.status = 'published' AND tg.status = 'published' AND tg.is_public))
        AND l.tags && v_tags
      ORDER BY cardinality(ARRAY(SELECT unnest(l.tags) INTERSECT SELECT unnest(v_tags))) DESC,
               (ex.n > 0)::int + (pr.n > 0)::int + (ck.n > 0)::int DESC,
               NOT ('unreviewed' = ANY (coalesce(l.tags, '{}'))) DESC, l.title
      LIMIT least(greatest(coalesce(p_limit, 5), 1), 10)
    ) s
  ), '[]'::jsonb);
END;
$function$;
