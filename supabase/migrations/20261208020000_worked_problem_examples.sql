-- One rule for "this block is a worked example".
--
-- The coverage matrix, the rescue suggestions and the version evidence each had
-- a copy of the rule: an example block, or reading text that starts "**Example"
-- as the imported textbooks do. The 20 CLEP College Algebra lessons each have a
-- problem worked to its answer under the heading "Applied Problem", so all 20
-- objectives were reported as having no example.
--
-- The three functions are re-created from their latest definitions
-- (20261202020000, 20261123040000) with only that condition changed. Their
-- fields, access and grants stay the same.

CREATE FUNCTION private.is_example_block(p_block_type text, p_content jsonb)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT p_block_type = 'example'
      OR (p_block_type = 'markdown'
          AND coalesce(p_content->>'text', '') ~ '^(\*\*Example|#+ Applied Problem)');
$$;
REVOKE ALL ON FUNCTION private.is_example_block(text, jsonb) FROM PUBLIC, anon, authenticated;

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
         AND private.is_example_block(b.block_type, b.content)) AS example_blocks,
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
                          AND private.is_example_block(b.block_type, b.content)) ex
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

CREATE OR REPLACE FUNCTION private.version_evidence(p_version_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  WITH ls AS (
    SELECT DISTINCT l.id FROM public.lessons l
    WHERE l.origin_target_version_id = p_version_id
    UNION
    SELECT c.lesson_id FROM public.curriculum_node_lessons c
    JOIN public.curriculum_nodes n ON n.id = c.curriculum_node_id
    WHERE n.target_version_id = p_version_id
  ),
  learners AS (
    SELECT p.user_id, sum(p.questions_answered) AS answered, sum(p.correct_count) AS correct
    FROM public.user_progress p JOIN ls ON ls.id = p.lesson_id
    WHERE p.questions_answered > 0
    GROUP BY p.user_id
  )
  SELECT jsonb_build_object(
    'version_id', v.id, 'version_code', v.version_code, 'status', v.status,
    'lessons', (SELECT count(*) FROM ls),
    'teach_blocks', (SELECT count(*) FROM public.lesson_blocks b JOIN ls ON ls.id = b.lesson_id
                     WHERE b.block_type IN ('markdown','callout','formula','table')),
    'example_blocks', (SELECT count(*) FROM public.lesson_blocks b JOIN ls ON ls.id = b.lesson_id
                       WHERE private.is_example_block(b.block_type, b.content)),
    'practice_items', (SELECT count(*) FROM public.lesson_blocks b JOIN ls ON ls.id = b.lesson_id
                       WHERE b.block_type = 'practice_prompt'),
    'check_items', (SELECT count(*) FROM public.assessment_items a JOIN ls ON ls.id = a.lesson_id),
    'review', coalesce((SELECT jsonb_object_agg(x.aspect, jsonb_build_object('ok', x.ok, 'concern', x.concern))
                        FROM (SELECT e.aspect,
                                     count(*) FILTER (WHERE e.outcome = 'ok') AS ok,
                                     count(*) FILTER (WHERE e.outcome = 'concern') AS concern
                              FROM private.content_review_evidence e JOIN ls ON ls.id = e.lesson_id
                              GROUP BY e.aspect) x), '{}'::jsonb),
    'learner_accounts', CASE WHEN (SELECT count(*) FROM learners) >= 5
                             THEN (SELECT count(*) FROM learners) END,
    'check_accuracy', CASE WHEN (SELECT count(*) FROM learners) >= 5
                           THEN (SELECT round(sum(correct)::numeric / nullif(sum(answered), 0), 3) FROM learners) END,
    'learner_evidence', CASE WHEN v.status <> 'published' AND (SELECT count(*) FROM learners) = 0 THEN 'not_published'
                             WHEN (SELECT count(*) FROM learners) < 5 THEN 'too_few_learners'
                             ELSE 'measured' END)
  FROM public.target_versions v WHERE v.id = p_version_id;
$$;
