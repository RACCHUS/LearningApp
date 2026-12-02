-- ANA-010: findings from reading all 149 SECURITY DEFINER functions that
-- signed-in users (guests included) may call
-- (docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md). No function let one
-- person read or change another person's data. These gaps are closed:
--
-- 1. get_target_readiness_v2 skipped the draft/private rule the other
--    readiness functions follow.
-- 2. reset_my_progress returned the title of a draft target flagged public.
-- 3. get_exam_reference_drill_practice did not re-check that the exam is
--    still published.
-- 4. submit_moderation_report accepted a description of any length.
-- 5. A client could insert an assessment attempt that starts in the future,
--    which stretched the time limit of a verified result (trigger function
--    check_attempt_client_dml).
--
-- Bodies are the previous definitions with only those changes. CREATE OR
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

CREATE OR REPLACE FUNCTION public.reset_my_progress(p_scope text, p_target_id uuid DEFAULT NULL::uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_reset uuid;
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_name text;
  v_lessons text[] := '{}'::text[];
  v_rows integer := 0;
  v_courses integer := 0;
  v_attempts integer := 0;
  v_paths integer := 0;
  v_contexts integer := 0;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated learner required' USING ERRCODE = '42501';
  END IF;
  IF p_scope IS NULL OR p_scope NOT IN ('all','course','career_path','target','skill') THEN
    RAISE EXCEPTION 'Unknown reset scope' USING ERRCODE = '22023';
  END IF;
  IF (p_scope = 'all') <> (p_target_id IS NULL) THEN
    RAISE EXCEPTION 'Reset target does not match scope' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NOT NULL AND pg_catalog.char_length(p_reason) > 500 THEN
    RAISE EXCEPTION 'Reset reason too long' USING ERRCODE = '22023';
  END IF;

  -- Only scopes the learner can see; never reveals another user's course.
  v_name := CASE p_scope
    WHEN 'all' THEN 'All progress'
    WHEN 'course' THEN (SELECT c.title FROM public.courses AS c
      WHERE c.id = p_target_id AND (c.user_id = v_user OR c.is_public))
    WHEN 'career_path' THEN (SELECT cp.title FROM public.career_paths AS cp
      WHERE cp.id = p_target_id AND (cp.is_public OR cp.created_by = v_user))
    WHEN 'target' THEN (SELECT t.title FROM public.learning_targets AS t
      WHERE t.id = p_target_id AND (t.created_by = v_user
                                OR (t.is_public AND t.status <> 'draft')))
    WHEN 'skill' THEN (SELECT s.name FROM public.skills AS s
      WHERE s.id = p_target_id)
  END;
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Reset target not found' USING ERRCODE = 'P0002';
  END IF;

  -- Same lock as progress ingestion: no event is half-projected mid-reset.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('learner-progress:' || v_user::text, 0));

  INSERT INTO private.progress_resets (user_id, scope, target_id, target_name, reason)
  VALUES (v_user, p_scope, p_target_id, pg_catalog.left(v_name, 300), p_reason)
  RETURNING id INTO v_reset;

  -- Lesson progress.
  IF p_scope <> 'skill' THEN
    IF p_scope = 'all' THEN
      INSERT INTO private.learner_progress_reset_marks (reset_id, user_id, content_id, reset_at)
      VALUES (v_reset, v_user, NULL, v_now);
    ELSE
      v_lessons := private.progress_reset_lessons(p_scope, p_target_id);
      INSERT INTO private.learner_progress_reset_marks (reset_id, user_id, content_id, reset_at)
      SELECT v_reset, v_user, l, v_now FROM pg_catalog.unnest(v_lessons) AS l;
    END IF;

    WITH moved AS (
      DELETE FROM public.learner_activity_progress AS p
       WHERE p.user_id = v_user
         AND (p_scope = 'all' OR p.content_id = ANY (v_lessons))
      RETURNING p.*
    )
    INSERT INTO private.progress_reset_projection
      (reset_id, user_id, content_kind, content_id, version_key,
       reporting_date_utc, completed, active_seconds, updated_at)
    SELECT v_reset, m.user_id, m.content_kind, m.content_id, m.version_key,
           m.reporting_date_utc, m.completed, m.active_seconds, m.updated_at
      FROM moved AS m;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  END IF;

  -- Course progress rows.
  IF p_scope IN ('all','course','career_path') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'course_progress', cp.id, pg_catalog.to_jsonb(cp)
      FROM public.course_progress AS cp
     WHERE cp.user_id = v_user
       AND (p_scope = 'all'
         OR (p_scope = 'course' AND cp.course_id = p_target_id)
         OR (p_scope = 'career_path' AND cp.course_id IN (
              SELECT cpc.course_id FROM public.career_path_courses AS cpc
               WHERE cpc.career_path_id = p_target_id)));
    GET DIAGNOSTICS v_courses = ROW_COUNT;
    UPDATE public.course_progress AS cp
       SET lessons_completed = 0, status = 'not_started',
           completed_at = NULL, total_time_minutes = 0
     WHERE cp.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                      WHERE i.reset_id = v_reset AND i.item_kind = 'course_progress');
  END IF;

  -- Skill assessment attempts (stats recompute through trg_update_skill_stats).
  IF p_scope IN ('all','skill') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'assessment_attempt', a.id,
           pg_catalog.jsonb_build_object('is_verified', a.is_verified)
      FROM public.assessment_attempts AS a
     WHERE a.user_id = v_user AND NOT a.is_deleted
       AND (p_scope = 'all' OR a.assessment_id IN (
             SELECT sa.id FROM public.skill_assessments AS sa
              WHERE sa.skill_id = p_target_id));
    GET DIAGNOSTICS v_attempts = ROW_COUNT;
    UPDATE public.assessment_attempts AS a
       SET is_deleted = true, is_verified = false
     WHERE a.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                     WHERE i.reset_id = v_reset AND i.item_kind = 'assessment_attempt');
  END IF;

  -- Career path enrolments.
  IF p_scope IN ('all','career_path') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'career_path', ucp.id, pg_catalog.jsonb_build_object(
             'status', ucp.status, 'completed_at', ucp.completed_at,
             'is_deleted', ucp.is_deleted)
      FROM public.user_career_paths AS ucp
     WHERE ucp.user_id = v_user AND NOT ucp.is_deleted
       AND (p_scope = 'all' OR ucp.career_path_id = p_target_id);
    GET DIAGNOSTICS v_paths = ROW_COUNT;
    UPDATE public.user_career_paths AS ucp
       SET status = 'active', completed_at = NULL, updated_at = v_now,
           is_deleted = (p_scope = 'all')
     WHERE ucp.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                       WHERE i.reset_id = v_reset AND i.item_kind = 'career_path');
  END IF;

  -- Goal focus pointer.
  IF p_scope = 'target' THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'learning_context', lc.id,
           pg_catalog.jsonb_build_object('active_focus_type', lc.active_focus_type,
             'active_focus_id', lc.active_focus_id)
      FROM public.learning_contexts AS lc
     WHERE lc.user_id = v_user AND lc.root_id = p_target_id::text
       AND lc.active_focus_id IS NOT NULL;
    GET DIAGNOSTICS v_contexts = ROW_COUNT;
    UPDATE public.learning_contexts AS lc
       SET active_focus_type = NULL, active_focus_id = NULL, updated_at = v_now
     WHERE lc.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                      WHERE i.reset_id = v_reset AND i.item_kind = 'learning_context');
  END IF;

  UPDATE private.progress_resets
     SET summary = pg_catalog.jsonb_build_object(
       'lessons', CASE WHEN p_scope = 'all' THEN NULL
                       ELSE pg_catalog.cardinality(v_lessons) END,
       'progress_rows', v_rows, 'course_progress', v_courses,
       'assessment_attempts', v_attempts, 'career_paths', v_paths,
       'learning_contexts', v_contexts)
   WHERE id = v_reset;

  RETURN (SELECT pg_catalog.to_jsonb(s) FROM (
    SELECT r.id AS reset_id, r.scope, r.target_name, r.summary, r.expires_at
      FROM private.progress_resets AS r WHERE r.id = v_reset) AS s);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_exam_reference_drill_practice(p_manifest_revision_id uuid, p_exam_part_key text, p_administration_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
  owner_uid uuid;
  chosen jsonb;
begin
  owner_uid := (select auth.uid());
  if owner_uid is null
     or (select (auth.jwt()->>'is_anonymous')::boolean) is distinct from false
     or p_manifest_revision_id is null
     or p_exam_part_key is null
     or p_administration_date is null then
    raise exception 'Permanent sign-in and exam identity required'
      using errcode='42501';
  end if;

  select jsonb_build_object(
    'assessment_item_id',b.assessment_item_id,
    'approved_binding_id',b.id,
    'manifest_revision_id',m.id,
    'exam_part_key',m.exam_part_key,
    'administration_date',p_administration_date,
    'item_content_revision',b.item_content_revision,
    'answer_location_revision',b.answer_location_revision,
    'steps',p.steps
  ) into chosen
  from public.exam_reference_drill_presentations p
  join public.exam_reference_drill_scoring_keys k
    on k.id=p.scoring_key_id
  join public.assessment_item_reference_validity b
    on b.id=k.approved_binding_id
  join public.exam_reference_manifest_revisions m
    on m.id=b.manifest_revision_id
  where m.id=p_manifest_revision_id
    and m.exam_part_key=p_exam_part_key
    -- Same rule as exam_reference_manifest_public_select.
    and exists (
      select 1
        from public.target_versions v
        join public.learning_targets t on t.id=v.target_id
       where v.id=m.target_version_id
         and v.status='published'
         and t.status='published'
         and t.is_public=true
    )
    and p_administration_date>=m.effective_from
    and (m.effective_until is null or p_administration_date<=m.effective_until)
    and m.publication_status='published'
    and m.review_status='approved'
    and k.publication_status='published'
    and k.review_status='approved'
    and k.rights_review_status='approved'
    and b.publication_status='published'
    and b.review_status='approved'
    and b.rights_review_status='approved'
    and b.item_content_sha256=public.exam_reference_item_fingerprint(
      b.assessment_item_id
    )
    and p.publication_status='published'
    and p.review_status='approved'
    and p.rights_review_status='approved'
  order by p.id
  limit 1;
  return chosen; -- NULL means no independently reviewed practice available.
end
$function$;

CREATE OR REPLACE FUNCTION public.submit_moderation_report(p_target_type text, p_target_id uuid, p_reason text, p_description text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_caller_id uuid;
  v_report_id uuid;
  v_recent_reports_count integer;
begin
  v_caller_id := auth.uid();
  if v_caller_id is null then
    raise exception 'Authentication required to submit moderation reports' using errcode = '42501';
  end if;

  if p_reason not in ('spam', 'harassment', 'misinformation', 'copyright', 'minor_safety', 'inappropriate', 'other') then
    raise exception 'Invalid report reason: %', p_reason using errcode = '22023';
  end if;

  -- Validate target type, verify actual target existence AND caller visibility authorization
  if char_length(p_description) > 1000 then
    raise exception 'Report description is too long (maximum 1000 characters)' using errcode = '22023';
  end if;

  case p_target_type
    when 'course' then
      if not exists (
        select 1 from public.courses
         where id = p_target_id
           and (is_public = true or user_id = v_caller_id)
      ) then
        raise exception 'Target course % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'lesson' then
      if not public.is_lesson_visible(p_target_id) then
        raise exception 'Target lesson % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'study_set' then
      if not exists (
        select 1 from public.study_sets
         where id = p_target_id
           and user_id = v_caller_id
      ) then
        raise exception 'Target study_set % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'word_list' then
      if not exists (
        select 1 from public.word_lists
         where id = p_target_id
           and user_id = v_caller_id
      ) then
        raise exception 'Target word_list % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'curriculum' then
      if not exists (
        select 1 from public.curriculum_nodes cn
          join public.target_versions v on v.id = cn.target_version_id
          join public.learning_targets t on t.id = v.target_id
         where cn.id = p_target_id
           and (
             (t.status = 'published' and t.is_public = true and v.status = 'published')
             or t.created_by = v_caller_id
           )
      ) then
        raise exception 'Target curriculum % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'resource' then
      if not exists (
        select 1 from public.user_curriculum_resources
         where id = p_target_id
           and user_id = v_caller_id
      ) then
        raise exception 'Target resource % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'question' then
      if not exists (
        select 1 from public.questions q
         where q.id = p_target_id
           and q.lesson_id is not null
           and public.is_lesson_visible(q.lesson_id)
      ) then
        raise exception 'Target question % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'community_question' then
      if not exists (
        select 1 from public.community_questions cq
         where cq.id = p_target_id
           and (cq.status = 'published' or cq.author_id = v_caller_id or private.is_admin())
      ) then
        raise exception 'Target community question % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'community_answer' then
      if not exists (
        select 1 from public.community_answers ca
         join public.community_questions cq on cq.id = ca.question_id
         where ca.id = p_target_id
           and (
             (ca.status = 'published' and cq.status = 'published')
             or (ca.author_id = v_caller_id and (cq.status = 'published' or cq.author_id = v_caller_id or private.is_admin()))
             or private.is_admin()
           )
      ) then
        raise exception 'Target community answer % does not exist or caller lacks access', p_target_id using errcode = 'P0002';
      end if;
    when 'profile' then
      raise exception 'Profile reporting is disabled until public profile launch' using errcode = '0A000';
    else
      raise exception 'Invalid target_type: %', p_target_type using errcode = '22023';
  end case;

  -- Transactional concurrency lock: serialize submissions per user to prevent concurrent rate limit bypass
  perform pg_advisory_xact_lock(hashtext('moderation_report_rate_limit'), hashtext(v_caller_id::text));

  -- Rate limit check: maximum 10 reports per hour per user
  select count(*)::integer into v_recent_reports_count
    from public.moderation_reports
   where reporter_id = v_caller_id
     and created_at > now() - interval '1 hour';

  if v_recent_reports_count >= 10 then
    raise exception 'Rate limit exceeded: too many moderation reports submitted. Please wait before submitting additional reports.' using errcode = 'P0004';
  end if;

  -- Deduplication check for active report on the same target
  if exists (
    select 1
      from public.moderation_reports
     where reporter_id = v_caller_id
       and target_type = p_target_type
       and target_id = p_target_id
       and status in ('pending', 'under_review')
  ) then
    raise exception 'Duplicate report: you already have an active report for this content.' using errcode = '23505';
  end if;

  insert into public.moderation_reports (
    reporter_id, target_type, target_id, reason, description, status
  ) values (
    v_caller_id, p_target_type, p_target_id, p_reason, p_description, 'pending'
  ) returning id into v_report_id;

  return v_report_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.check_attempt_client_dml()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'extensions'
AS $function$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    IF TG_OP = 'INSERT' THEN
      IF NEW.is_verified = TRUE THEN
        RAISE EXCEPTION 'Cannot self-certify assessment attempt: is_verified must be false'
          USING ERRCODE = '42501';
      END IF;
      IF NEW.completed_at IS NOT NULL OR NEW.score IS NOT NULL THEN
        RAISE EXCEPTION 'Direct insertion of completed assessment attempt is forbidden'
          USING ERRCODE = '42501';
      END IF;
      -- A start time in the future would stretch the assessment's time limit.
      NEW.started_at := LEAST(COALESCE(NEW.started_at, NOW()), NOW());
      NEW.was_overtime := FALSE;
      NEW.correct_count := 0;
      NEW.time_taken_seconds := NULL;
    ELSIF TG_OP = 'UPDATE' THEN
      IF NEW.started_at IS DISTINCT FROM OLD.started_at THEN
        RAISE EXCEPTION 'Cannot modify started_at of an assessment attempt'
          USING ERRCODE = '42501';
      END IF;
      IF OLD.completed_at IS NOT NULL THEN
        RAISE EXCEPTION 'Cannot modify already completed assessment attempt'
          USING ERRCODE = '42501';
      END IF;
      IF NEW.completed_at IS NOT NULL 
         OR NEW.score IS NOT NULL 
         OR NEW.correct_count IS DISTINCT FROM OLD.correct_count 
         OR NEW.total_questions IS DISTINCT FROM OLD.total_questions 
         OR NEW.time_taken_seconds IS NOT NULL 
         OR NEW.was_overtime IS DISTINCT FROM OLD.was_overtime 
         OR NEW.is_verified = TRUE THEN
        RAISE EXCEPTION 'Cannot directly modify completion or scoring fields of an assessment attempt'
          USING ERRCODE = '42501';
      END IF;
      IF NEW.assessment_id IS DISTINCT FROM OLD.assessment_id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
        RAISE EXCEPTION 'Cannot reassign attempt identity'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
