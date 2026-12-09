-- Database cleanup (owner: "Do this", 2026-12-09).
--
-- Part 1. Retire the legacy progress tables public.user_progress and
-- public.user_data_snapshots (owner-approved obsolescence; ANA-004 F4).
-- Since ANA-011 neither has a writer or an app reader, and both hold 0 rows in
-- production (checked 2026-12-09). Two report functions still read
-- user_progress, so they always reported no learners. They now read the
-- server-graded answer log (private.item_response_log, joined to lessons
-- through assessment_items.lesson_id) and the canonical activity projection
-- (public.learner_activity_progress), so they measure real learners.
--
-- Part 2. Remove overlapping permissive RLS policies (Supabase advisor
-- "multiple_permissive_policies"): 26 table/SELECT pairs where two permissive
-- policies applied to the same role, so Postgres evaluated both on every read.
-- Access does not change:
-- * A FOR ALL "write" policy whose condition only admits rows the table's read
--   policy already admits is split into FOR INSERT / UPDATE / DELETE policies
--   with the same roles and conditions. Reads are then governed by the read
--   policy alone, which already allowed every row the write policy did.
-- * Where two SELECT policies admit different rows (courses, course_lessons,
--   lesson_blocks), they become one SELECT policy whose condition is the OR
--   of both. The added branches test (SELECT auth.uid()), which is null for
--   anonymous visitors, so guests read exactly what they read before.
-- * Community questions and answers and educator profiles and subjects keep a
--   public SELECT policy for anon (and service_role), and signed-in users get
--   one policy with the OR of the public and signed-in conditions. Guests never
--   evaluate private.is_moderator(), which they may not execute.
-- Conditions are copied from the catalog with pg_get_expr, never retyped.

-- ---------------------------------------------------------------- Part 1 --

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
  -- Server-graded answers to the version's lesson checks.
  learners AS (
    SELECT r.user_id, count(*) AS answered, sum(r.score) AS correct
    FROM private.item_response_log r
    JOIN public.assessment_items a ON a.id = r.item_id
    JOIN ls ON ls.id = a.lesson_id
    GROUP BY r.user_id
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

CREATE OR REPLACE FUNCTION public.get_prompt_pack_signals(p_days integer DEFAULT 90)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_golden jsonb;
  v_review jsonb;
  v_downstream jsonb;
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF p_days IS NULL OR p_days NOT IN (30, 90, 365) THEN
    RAISE EXCEPTION 'Unsupported window' USING ERRCODE = '22023';
  END IF;

  -- Signal 5: every golden run in the window, newest first.
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'pack_version', g.pack_version, 'ai_label', g.ai_label, 'run_on', g.run_on,
           'cases_total', g.cases_total, 'cases_passed', g.cases_passed,
           'pass_rate', round(g.cases_passed::numeric / g.cases_total, 3), 'note', g.note)
         ORDER BY g.run_on DESC, g.recorded_at DESC), '[]'::jsonb)
  INTO v_golden
  FROM private.prompt_golden_runs g
  WHERE g.run_on >= current_date - p_days;

  -- Signal 3: review evidence on AI-generated lessons, per pack and aspect.
  -- Reviewer notes are moderator text about content, never learner data.
  SELECT coalesce(jsonb_agg(r ORDER BY r->>'pack_version', r->>'aspect'), '[]'::jsonb)
  INTO v_review
  FROM (
    SELECT jsonb_build_object(
      'pack_version', x.pack, 'aspect', x.aspect,
      'lessons', count(DISTINCT x.lesson_id),
      'ok', count(*) FILTER (WHERE x.outcome = 'ok'),
      'concern', count(*) FILTER (WHERE x.outcome = 'concern')) AS r
    FROM (
      SELECT coalesce(private.lesson_prompt_pack(l.tags), 'unknown') AS pack,
             e.aspect, e.lesson_id, e.outcome
      FROM private.content_review_evidence e
      JOIN public.lessons l ON l.id = e.lesson_id
      WHERE 'ai-generated' = ANY (coalesce(l.tags, '{}'))
        AND e.recorded_at >= now() - make_interval(days => p_days)
    ) x
    GROUP BY x.pack, x.aspect
  ) s;

  -- Signal 4: later checks on the same topic after using a generated lesson.
  -- Use = lesson activity in the canonical projection; later checks = server-
  -- graded answers on the topic's other lessons.
  WITH used AS (
    SELECT r.user_id, r.curriculum_node_id,
           coalesce(private.lesson_prompt_pack(l.tags), 'unknown') AS pack,
           min(p.reporting_date_utc) AS first_used
    FROM public.user_curriculum_resources r
    JOIN public.lessons l ON l.id = r.lesson_id AND 'ai-generated' = ANY (coalesce(l.tags, '{}'))
    JOIN public.learner_activity_progress p
      ON p.user_id = r.user_id AND p.content_kind IN ('legacy_lesson', 'curriculum_node_lesson')
     AND p.content_id = r.lesson_id::text
    JOIN analytics.prompt_quality_consents c
      ON c.user_id = r.user_id AND c.consented AND c.scope >= 2
    WHERE p.reporting_date_utc >= current_date - p_days
      AND analytics.prompt_quality_base_ok(r.user_id)
    GROUP BY 1, 2, 3
  ), later AS (
    SELECT u.pack, u.user_id,
           count(*) AS answered, sum(g.score) AS correct
    FROM used u
    JOIN public.curriculum_node_lessons cnl ON cnl.curriculum_node_id = u.curriculum_node_id
    JOIN public.lessons l2 ON l2.id = cnl.lesson_id
      AND NOT ('ai-generated' = ANY (coalesce(l2.tags, '{}')))
    JOIN public.assessment_items a ON a.lesson_id = cnl.lesson_id
    JOIN private.item_response_log g
      ON g.item_id = a.id AND g.user_id = u.user_id
     AND g.responded_at >= u.first_used::timestamptz
    GROUP BY 1, 2
  )
  SELECT coalesce(jsonb_agg(d ORDER BY d->>'pack_version'), '[]'::jsonb) INTO v_downstream
  FROM (
    SELECT CASE WHEN count(*) < 5
      THEN jsonb_build_object('pack_version', pack, 'status', 'small_cohort_suppressed')
      ELSE jsonb_build_object('pack_version', pack, 'status', 'measured',
        'accounts', count(*), 'answered', sum(answered),
        'later_check_accuracy', round(sum(correct)::numeric / nullif(sum(answered), 0), 3))
      END AS d
    FROM later
    GROUP BY pack
  ) s;

  RETURN jsonb_build_object(
    'window_days', p_days, 'as_of', now(),
    'golden_runs', v_golden,
    'review_evidence', v_review,
    'downstream', v_downstream,
    'downstream_coverage', 'scope_2_opted_in_eligible_accounts_only; not a controlled comparison');
END;
$$;
REVOKE ALL ON FUNCTION public.get_prompt_pack_signals(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_prompt_pack_signals(integer) TO authenticated, service_role;

-- No rows to lose: refuse to drop if either table gained any.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.user_progress) OR EXISTS (SELECT 1 FROM public.user_data_snapshots) THEN
    RAISE EXCEPTION 'Legacy progress tables are not empty; stop and review before retiring them';
  END IF;
END $$;

DROP VIEW public.study_progress;
DROP TABLE public.user_progress;
DROP TABLE public.user_data_snapshots;

-- ---------------------------------------------------------------- Part 2 --

DO $$
DECLARE
  r record;
  v_roles text;
  v_using text;
  v_check text;
  v_a record;
  v_b record;
  -- FOR ALL policies whose rows the table's read policy already admits.
  v_split text[][] := ARRAY[
    ['assessment_item_concepts', 'assessment_item_concepts_write'],
    ['assessment_items', 'assessment_items_write'],
    ['assessment_stimuli', 'assessment_stimuli_write'],
    ['career_path_courses', 'career_path_courses_write'],
    ['career_paths', 'career_paths_write'],
    ['content_source_artifacts', 'content_source_artifacts_service_write'],
    ['content_source_mappings', 'content_source_mappings_service_write'],
    ['content_source_releases', 'content_source_releases_service_write'],
    ['course_lessons', 'course_lessons_owner_all'],
    ['courses', 'courses_owner_all'],
    ['curriculum_node_concepts', 'node_concepts_owner_write'],
    ['curriculum_node_courses', 'node_courses_owner_write'],
    ['curriculum_node_lessons', 'node_lessons_owner_write'],
    ['curriculum_node_modules', 'node_modules_owner_write'],
    ['curriculum_nodes', 'nodes_write'],
    ['flashcards', 'flashcards_write'],
    ['knowledge_concepts', 'concepts_write'],
    ['learning_targets', 'targets_write'],
    ['lesson_blocks', 'lesson_blocks_write_owner'],
    ['lesson_texts', 'lesson_texts_owner_write'],
    ['modules', 'modules_write'],
    ['study_set_flashcards', 'study_set_flashcards_write']
  ];
  -- SELECT policy pairs merged into one: table, kept (renamed) policy, first,
  -- second. For courses and course_lessons the second is the owner's FOR ALL
  -- policy, already split above; its read condition is folded in here.
  v_merge text[][] := ARRAY[
    ['lesson_blocks', 'lesson_blocks_read', 'lesson_blocks_read', 'lesson_blocks_read_visible'],
    ['courses', 'courses_read', 'courses_public_read', 'courses_owner_all'],
    ['course_lessons', 'course_lessons_read', 'course_lessons_public_read', 'course_lessons_owner_all']
  ];
  -- Public and signed-in SELECT policies split by role instead: the signed-in
  -- condition calls private.is_moderator(), which anon may not execute, and
  -- Postgres checks EXECUTE when planning even a branch that is false for a
  -- guest. The public policy keeps its other roles; the signed-in policy gets
  -- the OR of both conditions. One policy per role, guests unchanged.
  v_by_role text[][] := ARRAY[
    ['community_answers', 'community_answers_public_select_policy', 'community_answers_auth_select_policy'],
    ['community_questions', 'community_questions_public_select_policy', 'community_questions_auth_select_policy'],
    ['educator_profiles', 'educator_profiles_public_select', 'educator_profiles_auth_select'],
    ['educator_subjects', 'educator_subjects_public_select', 'educator_subjects_auth_select']
  ];
  v_rest text;
  i int;
BEGIN
  -- Fully qualified names in pg_get_expr output.
  PERFORM set_config('search_path', '', true);

  FOR i IN 1 .. array_length(v_by_role, 1) LOOP
    SELECT p.polname, p.polcmd, p.polpermissive, p.polroles,
           pg_get_expr(p.polqual, p.polrelid) AS qual
      INTO v_a
      FROM pg_policy p
     WHERE p.polrelid = format('public.%I', v_by_role[i][1])::regclass AND p.polname = v_by_role[i][2];
    SELECT p.polname, p.polcmd, p.polpermissive, p.polroles,
           pg_get_expr(p.polqual, p.polrelid) AS qual
      INTO v_b
      FROM pg_policy p
     WHERE p.polrelid = format('public.%I', v_by_role[i][1])::regclass AND p.polname = v_by_role[i][3];
    IF v_a.polname IS NULL OR v_b.polname IS NULL OR NOT v_a.polpermissive OR NOT v_b.polpermissive
       OR v_a.polcmd <> 'r' OR v_b.polcmd <> 'r'
       OR v_b.polroles <> ARRAY['authenticated'::regrole::oid]
       OR NOT ('authenticated'::regrole::oid = ANY (v_a.polroles)) THEN
      RAISE EXCEPTION 'Unexpected policies on %: % / %', v_by_role[i][1], v_by_role[i][2], v_by_role[i][3];
    END IF;
    SELECT string_agg(quote_ident(rolname), ', ' ORDER BY rolname) INTO v_rest
      FROM pg_roles WHERE oid = ANY (v_a.polroles) AND rolname <> 'authenticated';
    EXECUTE format('ALTER POLICY %I ON public.%I TO %s', v_by_role[i][2], v_by_role[i][1], v_rest);
    EXECUTE format('ALTER POLICY %I ON public.%I USING ((%s) OR (%s))',
                   v_by_role[i][3], v_by_role[i][1], v_a.qual, v_b.qual);
  END LOOP;

  -- Merges first: they read the owner FOR ALL policies before those are split.
  FOR i IN 1 .. array_length(v_merge, 1) LOOP
    SELECT p.polname, p.polcmd, p.polpermissive,
           pg_get_expr(p.polqual, p.polrelid) AS qual,
           CASE WHEN p.polroles = '{0}' THEN 'public'
                ELSE (SELECT string_agg(quote_ident(rolname), ', ' ORDER BY rolname)
                        FROM pg_roles WHERE oid = ANY (p.polroles)) END AS roles
      INTO v_a
      FROM pg_policy p
     WHERE p.polrelid = format('public.%I', v_merge[i][1])::regclass AND p.polname = v_merge[i][3];
    SELECT p.polname, p.polcmd, p.polpermissive,
           pg_get_expr(p.polqual, p.polrelid) AS qual,
           CASE WHEN p.polroles = '{0}' THEN 'public'
                ELSE (SELECT string_agg(quote_ident(rolname), ', ' ORDER BY rolname)
                        FROM pg_roles WHERE oid = ANY (p.polroles)) END AS roles
      INTO v_b
      FROM pg_policy p
     WHERE p.polrelid = format('public.%I', v_merge[i][1])::regclass AND p.polname = v_merge[i][4];
    IF v_a.polname IS NULL OR v_b.polname IS NULL OR NOT v_a.polpermissive OR NOT v_b.polpermissive
       OR v_a.polcmd <> 'r' OR v_b.polcmd NOT IN ('r', '*') OR v_a.qual IS NULL OR v_b.qual IS NULL THEN
      RAISE EXCEPTION 'Unexpected policies on %: % / %', v_merge[i][1], v_merge[i][3], v_merge[i][4];
    END IF;
    -- The first policy's roles cover the second's for every merged pair
    -- (checked 2026-12-09); the union is the first policy's roles.
    EXECUTE format('DROP POLICY %I ON public.%I', v_merge[i][3], v_merge[i][1]);
    IF v_b.polcmd = 'r' THEN
      EXECUTE format('DROP POLICY %I ON public.%I', v_merge[i][4], v_merge[i][1]);
    END IF;
    EXECUTE format('CREATE POLICY %I ON public.%I AS PERMISSIVE FOR SELECT TO %s USING ((%s) OR (%s))',
                   v_merge[i][2], v_merge[i][1], v_a.roles, v_a.qual, v_b.qual);
  END LOOP;

  FOR i IN 1 .. array_length(v_split, 1) LOOP
    SELECT p.polname, p.polcmd, p.polpermissive,
           pg_get_expr(p.polqual, p.polrelid) AS qual,
           pg_get_expr(p.polwithcheck, p.polrelid) AS chk,
           CASE WHEN p.polroles = '{0}' THEN 'public'
                ELSE (SELECT string_agg(quote_ident(rolname), ', ' ORDER BY rolname)
                        FROM pg_roles WHERE oid = ANY (p.polroles)) END AS roles
      INTO r
      FROM pg_policy p
     WHERE p.polrelid = format('public.%I', v_split[i][1])::regclass AND p.polname = v_split[i][2];
    IF r.polname IS NULL OR r.polcmd <> '*' OR NOT r.polpermissive OR r.qual IS NULL THEN
      RAISE EXCEPTION 'Expected a permissive FOR ALL policy %.%', v_split[i][1], v_split[i][2];
    END IF;
    v_using := r.qual;
    -- FOR ALL without WITH CHECK uses its USING condition for new rows.
    v_check := coalesce(r.chk, r.qual);
    v_roles := r.roles;
    EXECUTE format('DROP POLICY %I ON public.%I', r.polname, v_split[i][1]);
    EXECUTE format('CREATE POLICY %I ON public.%I AS PERMISSIVE FOR INSERT TO %s WITH CHECK (%s)',
                   r.polname || '_insert', v_split[i][1], v_roles, v_check);
    EXECUTE format('CREATE POLICY %I ON public.%I AS PERMISSIVE FOR UPDATE TO %s USING (%s) WITH CHECK (%s)',
                   r.polname || '_update', v_split[i][1], v_roles, v_using, v_check);
    EXECUTE format('CREATE POLICY %I ON public.%I AS PERMISSIVE FOR DELETE TO %s USING (%s)',
                   r.polname || '_delete', v_split[i][1], v_roles, v_using);
  END LOOP;
END $$;
