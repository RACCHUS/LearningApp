-- ANA-006: RLS policies evaluate auth.<fn>() once per statement, not per row.
--
-- The Supabase performance advisor reported 123 auth_rls_initplan warnings
-- on production (2026-12-01): 120 policies on 67 public tables call
-- auth.uid() / auth.role() / auth.jwt() directly, so Postgres re-evaluates
-- the call for every row it checks. Wrapping the call as (SELECT auth.uid())
-- lets the planner evaluate it once (an initPlan). The value, and therefore
-- every policy decision, is unchanged; only evaluation cost changes.
-- https://supabase.com/docs/guides/database/postgres/row-level-security#call-functions-with-select
--
-- Generated from the policy text at migration head 20261201010000, which was
-- verified identical (md5 of all public policy definitions) between local and
-- production. Each statement keeps the original expression and only wraps the
-- auth calls. supabase/tests/ana_006_rls_initplan_test.sql keeps it that way.
--
-- The remaining 3 production warnings come from three lesson_texts policies
-- that exist only in production (created outside migrations). They duplicate
-- lesson_texts_owner_write (FOR ALL, same owner-of-lesson check), so dropping
-- them changes no access. On a clean database they do not exist.

DROP POLICY IF EXISTS lesson_texts_owner_delete ON public.lesson_texts;
DROP POLICY IF EXISTS lesson_texts_owner_insert ON public.lesson_texts;
DROP POLICY IF EXISTS lesson_texts_owner_update ON public.lesson_texts;

-- Expressions below are as Postgres deparsed them with search_path = public.
SET search_path = public;

ALTER POLICY "assessment_item_concepts_read" ON public."assessment_item_concepts"
  USING ((EXISTS ( SELECT 1
   FROM assessment_items a
  WHERE ((a.id = assessment_item_concepts.assessment_item_id) AND ((a.user_id = (SELECT auth.uid())) OR ((a.lesson_id IS NOT NULL) AND is_lesson_visible(a.lesson_id)) OR ((a.origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
           FROM (target_versions tv
             JOIN learning_targets lt ON ((lt.id = tv.target_id)))
          WHERE ((tv.id = a.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))))))));

ALTER POLICY "assessment_item_concepts_write" ON public."assessment_item_concepts"
  USING ((EXISTS ( SELECT 1
   FROM assessment_items a
  WHERE ((a.id = assessment_item_concepts.assessment_item_id) AND ((a.user_id = (SELECT auth.uid())) OR (EXISTS ( SELECT 1
           FROM lessons l
          WHERE ((l.id = a.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM assessment_items a
  WHERE ((a.id = assessment_item_concepts.assessment_item_id) AND ((a.user_id = (SELECT auth.uid())) OR (EXISTS ( SELECT 1
           FROM lessons l
          WHERE ((l.id = a.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))))));

ALTER POLICY "assessment_items_read" ON public."assessment_items"
  USING (((user_id = (SELECT auth.uid())) OR ((lesson_id IS NOT NULL) AND is_lesson_visible(lesson_id)) OR ((origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (target_versions tv
     JOIN learning_targets lt ON ((lt.id = tv.target_id)))
  WHERE ((tv.id = assessment_items.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id)))))))));

ALTER POLICY "assessment_items_write" ON public."assessment_items"
  USING ((((user_id IS NOT NULL) AND (user_id = (SELECT auth.uid()))) OR ((lesson_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = assessment_items.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))))
  WITH CHECK ((((user_id IS NOT NULL) AND (user_id = (SELECT auth.uid()))) OR ((lesson_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = assessment_items.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))));

ALTER POLICY "assessment_stimuli_read" ON public."assessment_stimuli"
  USING (((created_by = (SELECT auth.uid())) OR ((origin_target_version_id IS NULL) AND (created_by IS NULL)) OR ((origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (target_versions tv
     JOIN learning_targets lt ON ((lt.id = tv.target_id)))
  WHERE ((tv.id = assessment_stimuli.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id)))))))));

ALTER POLICY "assessment_stimuli_write" ON public."assessment_stimuli"
  USING ((created_by = (SELECT auth.uid())))
  WITH CHECK ((created_by = (SELECT auth.uid())));

ALTER POLICY "community_answers_auth_select_policy" ON public."community_answers"
  USING ((((author_id = (SELECT auth.uid())) AND (EXISTS ( SELECT 1
   FROM community_questions q
  WHERE ((q.id = community_answers.question_id) AND ((q.status = 'published'::text) OR (q.author_id = (SELECT auth.uid())) OR private.is_moderator()))))) OR private.is_moderator()));

ALTER POLICY "community_answers_delete_policy" ON public."community_answers"
  USING ((((author_id = (SELECT auth.uid())) AND (status = 'draft'::text)) OR private.is_admin()));

ALTER POLICY "community_answers_insert_policy" ON public."community_answers"
  WITH CHECK ((((author_id = (SELECT auth.uid())) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text])) AND (is_accepted = false) AND (is_ai_generated = false) AND (is_seeded = false) AND (upvote_count = 0)) OR private.is_admin()));

ALTER POLICY "community_answers_update_policy" ON public."community_answers"
  USING ((((author_id = (SELECT auth.uid())) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text]))) OR private.is_admin()))
  WITH CHECK ((((author_id = (SELECT auth.uid())) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text]))) OR private.is_admin()));

ALTER POLICY "community_questions_auth_select_policy" ON public."community_questions"
  USING (((author_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "community_questions_delete_policy" ON public."community_questions"
  USING ((((author_id = (SELECT auth.uid())) AND (status = 'draft'::text)) OR private.is_admin()));

ALTER POLICY "community_questions_insert_policy" ON public."community_questions"
  WITH CHECK ((((author_id = (SELECT auth.uid())) AND (is_seeded = false) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text])) AND (upvote_count = 0) AND (answer_count = 0) AND (view_count = 0)) OR private.is_admin()));

ALTER POLICY "community_questions_update_policy" ON public."community_questions"
  USING ((((author_id = (SELECT auth.uid())) AND (is_seeded = false) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text]))) OR private.is_admin()))
  WITH CHECK ((((author_id = (SELECT auth.uid())) AND (is_seeded = false) AND (status = ANY (ARRAY['draft'::text, 'under_review'::text]))) OR private.is_admin()));

ALTER POLICY "community_votes_select_policy" ON public."community_votes"
  USING (((user_id = (SELECT auth.uid())) OR private.is_admin()));

ALTER POLICY "concept_fields_read_inherited" ON public."concept_fields"
  USING ((EXISTS ( SELECT 1
   FROM knowledge_concepts c
  WHERE ((c.id = concept_fields.concept_id) AND ((c.status = 'active'::text) OR (c.created_by = (SELECT auth.uid())))))));

ALTER POLICY "concepts_owner_delete" ON public."concepts"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = concepts.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "concepts_owner_insert" ON public."concepts"
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = concepts.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "concepts_owner_update" ON public."concepts"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = concepts.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = concepts.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "concepts_read_visible" ON public."concepts"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = concepts.lesson_id) AND ((l.visibility = 'public'::text) OR (l.user_id = (SELECT auth.uid())))))));

ALTER POLICY "content_contribution_events_select" ON public."content_contribution_events"
  USING ((private.is_moderator() OR (EXISTS ( SELECT 1
   FROM content_contributions c
  WHERE ((c.id = content_contribution_events.contribution_id) AND (c.contributor_id = (SELECT auth.uid())))))));

ALTER POLICY "content_contributions_select" ON public."content_contributions"
  USING (((contributor_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "artifacts_service_role" ON public."content_import_artifacts"
  USING (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "content_refresh_proposals_select" ON public."content_refresh_proposals"
  USING (((proposer_id = (SELECT auth.uid())) OR private.is_moderator() OR (EXISTS ( SELECT 1
   FROM content_contributions c
  WHERE ((c.id = content_refresh_proposals.contribution_id) AND (c.contributor_id = (SELECT auth.uid())))))));

ALTER POLICY "content_source_artifacts_read" ON public."content_source_artifacts"
  USING ((((SELECT auth.role()) = 'service_role'::text) OR (EXISTS ( SELECT 1
   FROM content_source_mappings csm
  WHERE (csm.source_release_id = content_source_artifacts.source_release_id)))));

ALTER POLICY "content_source_artifacts_service_write" ON public."content_source_artifacts"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "content_source_mappings_read" ON public."content_source_mappings"
  USING ((((SELECT auth.role()) = 'service_role'::text) OR
CASE entity_type
    WHEN 'target_version'::text THEN (EXISTS ( SELECT 1
       FROM (target_versions tv
         JOIN learning_targets lt ON ((lt.id = tv.target_id)))
      WHERE ((tv.id = content_source_mappings.entity_id) AND (((lt.status = 'published'::text) AND (lt.is_public = true) AND (tv.status = 'published'::text)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))
    WHEN 'curriculum_node'::text THEN (EXISTS ( SELECT 1
       FROM ((curriculum_nodes cn
         JOIN target_versions tv ON ((tv.id = cn.target_version_id)))
         JOIN learning_targets lt ON ((lt.id = tv.target_id)))
      WHERE ((cn.id = content_source_mappings.entity_id) AND (((lt.status = 'published'::text) AND (lt.is_public = true) AND (tv.status = 'published'::text)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))
    WHEN 'lesson'::text THEN is_lesson_visible(entity_id)
    WHEN 'lesson_block'::text THEN (EXISTS ( SELECT 1
       FROM lesson_blocks lb
      WHERE ((lb.id = content_source_mappings.entity_id) AND is_lesson_visible(lb.lesson_id))))
    WHEN 'assessment_item'::text THEN (EXISTS ( SELECT 1
       FROM assessment_items ai
      WHERE ((ai.id = content_source_mappings.entity_id) AND ((ai.user_id = (SELECT auth.uid())) OR ((ai.lesson_id IS NOT NULL) AND is_lesson_visible(ai.lesson_id)) OR ((ai.origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
               FROM (target_versions tv
                 JOIN learning_targets lt ON ((lt.id = tv.target_id)))
              WHERE ((tv.id = ai.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id)))))))))))
    WHEN 'assessment_stimulus'::text THEN (EXISTS ( SELECT 1
       FROM assessment_stimuli ast
      WHERE ((ast.id = content_source_mappings.entity_id) AND ((ast.created_by = (SELECT auth.uid())) OR ((ast.origin_target_version_id IS NULL) AND (ast.created_by IS NULL)) OR ((ast.origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
               FROM (target_versions tv
                 JOIN learning_targets lt ON ((lt.id = tv.target_id)))
              WHERE ((tv.id = ast.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id)))))))))))
    WHEN 'flashcard'::text THEN (EXISTS ( SELECT 1
       FROM flashcards f
      WHERE ((f.id = content_source_mappings.entity_id) AND ((f.user_id = (SELECT auth.uid())) OR ((f.origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
               FROM (target_versions tv
                 JOIN learning_targets lt ON ((lt.id = tv.target_id)))
              WHERE ((tv.id = f.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))) OR ((f.origin_target_version_id IS NULL) AND (f.user_id IS NULL))))))
    WHEN 'knowledge_concept'::text THEN (EXISTS ( SELECT 1
       FROM knowledge_concepts kc
      WHERE ((kc.id = content_source_mappings.entity_id) AND ((kc.status = 'active'::text) OR (kc.created_by = (SELECT auth.uid()))))))
    WHEN 'question'::text THEN (EXISTS ( SELECT 1
       FROM questions q
      WHERE ((q.id = content_source_mappings.entity_id) AND ((q.lesson_id IS NULL) OR is_lesson_visible(q.lesson_id)))))
    WHEN 'term'::text THEN (EXISTS ( SELECT 1
       FROM terms t
      WHERE ((t.id = content_source_mappings.entity_id) AND ((t.lesson_id IS NULL) OR is_lesson_visible(t.lesson_id)))))
    ELSE false
END));

ALTER POLICY "content_source_mappings_service_write" ON public."content_source_mappings"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "content_source_releases_service_write" ON public."content_source_releases"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "content_wanted_links_select" ON public."content_wanted_links"
  USING (((linked_by = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "content_wanted_needs_select" ON public."content_wanted_needs"
  USING (((proposed_by = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "content_wanted_votes_select" ON public."content_wanted_votes"
  USING ((user_id = (SELECT auth.uid())));

ALTER POLICY "course_lessons_owner_all" ON public."course_lessons"
  USING ((EXISTS ( SELECT 1
   FROM courses c
  WHERE ((c.id = course_lessons.course_id) AND (c.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM courses c
  WHERE ((c.id = course_lessons.course_id) AND (c.user_id = (SELECT auth.uid()))))));

ALTER POLICY "course_progress_owner_all" ON public."course_progress"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "courses_owner_all" ON public."courses"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "node_concepts_owner_write" ON public."curriculum_node_concepts"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_concepts.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_concepts.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))));

ALTER POLICY "node_concepts_read" ON public."curriculum_node_concepts"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_concepts.curriculum_node_id) AND (((t.status = 'published'::text) AND (t.is_public = true) AND (v.status = 'published'::text)) OR (t.created_by = (SELECT auth.uid())) OR ((v.status = 'review_ready'::text) AND is_target_reviewer(t.id)))))));

ALTER POLICY "node_courses_owner_write" ON public."curriculum_node_courses"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_courses.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_courses.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))));

ALTER POLICY "node_courses_read" ON public."curriculum_node_courses"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_courses.curriculum_node_id) AND (((t.status = 'published'::text) AND (t.is_public = true) AND (v.status = 'published'::text)) OR (t.created_by = (SELECT auth.uid())) OR ((v.status = 'review_ready'::text) AND is_target_reviewer(t.id)))))));

ALTER POLICY "node_lessons_owner_write" ON public."curriculum_node_lessons"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_lessons.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_lessons.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))));

ALTER POLICY "node_lessons_read" ON public."curriculum_node_lessons"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_lessons.curriculum_node_id) AND (((t.status = 'published'::text) AND (t.is_public = true) AND (v.status = 'published'::text)) OR (t.created_by = (SELECT auth.uid())) OR ((v.status = 'review_ready'::text) AND is_target_reviewer(t.id)))))));

ALTER POLICY "node_modules_owner_write" ON public."curriculum_node_modules"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_modules.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_modules.curriculum_node_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))));

ALTER POLICY "node_modules_read" ON public."curriculum_node_modules"
  USING ((EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = curriculum_node_modules.curriculum_node_id) AND (((t.status = 'published'::text) AND (t.is_public = true) AND (v.status = 'published'::text)) OR (t.created_by = (SELECT auth.uid())) OR ((v.status = 'review_ready'::text) AND is_target_reviewer(t.id)))))));

ALTER POLICY "nodes_read" ON public."curriculum_nodes"
  USING ((EXISTS ( SELECT 1
   FROM (target_versions v
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((v.id = curriculum_nodes.target_version_id) AND (((t.status = 'published'::text) AND (t.is_public = true) AND (v.status = 'published'::text)) OR (t.created_by = (SELECT auth.uid())) OR ((v.status = 'review_ready'::text) AND is_target_reviewer(t.id)))))));

ALTER POLICY "nodes_write" ON public."curriculum_nodes"
  USING ((EXISTS ( SELECT 1
   FROM (target_versions v
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((v.id = curriculum_nodes.target_version_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM (target_versions v
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((v.id = curriculum_nodes.target_version_id) AND (t.created_by = (SELECT auth.uid())) AND (v.status = 'draft'::text)))));

ALTER POLICY "reviewers_read" ON public."curriculum_reviewers"
  USING ((((SELECT auth.uid()) = user_id) OR ((SELECT auth.role()) = 'service_role'::text)));

ALTER POLICY "educator_follows_delete" ON public."educator_follows"
  USING (((follower_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_follows_insert" ON public."educator_follows"
  WITH CHECK (((follower_id = (SELECT auth.uid())) AND (private.is_moderator() OR (private.is_educator_profiles_public_enabled() AND (EXISTS ( SELECT 1
   FROM educator_profiles ep
  WHERE ((ep.id = educator_follows.educator_id) AND (ep.status = 'active'::text))))))));

ALTER POLICY "educator_follows_select" ON public."educator_follows"
  USING ((((follower_id = (SELECT auth.uid())) OR (educator_id = (SELECT auth.uid())) OR private.is_moderator()) AND (private.is_moderator() OR (educator_id = (SELECT auth.uid())) OR private.is_educator_profiles_public_enabled())));

ALTER POLICY "educator_profiles_auth_select" ON public."educator_profiles"
  USING (((id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_profiles_delete" ON public."educator_profiles"
  USING (((id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_profiles_insert" ON public."educator_profiles"
  WITH CHECK ((id = (SELECT auth.uid())));

ALTER POLICY "educator_profiles_update" ON public."educator_profiles"
  USING (((id = (SELECT auth.uid())) OR private.is_moderator()))
  WITH CHECK (((id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_subjects_auth_select" ON public."educator_subjects"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_subjects_delete" ON public."educator_subjects"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_subjects_insert" ON public."educator_subjects"
  WITH CHECK (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_subjects_update" ON public."educator_subjects"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()))
  WITH CHECK (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_verifications_auth_select" ON public."educator_verifications"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_verifications_delete" ON public."educator_verifications"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "educator_verifications_insert" ON public."educator_verifications"
  WITH CHECK ((((educator_id = (SELECT auth.uid())) AND (status = ANY (ARRAY['unverified'::text, 'pending'::text]))) OR private.is_moderator()));

ALTER POLICY "educator_verifications_update" ON public."educator_verifications"
  USING (((educator_id = (SELECT auth.uid())) OR private.is_moderator()))
  WITH CHECK (((educator_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "exm_drill_permanent_owner_delete" ON public."exam_reference_drill_events"
  USING (((owner_auth_uid = ( SELECT auth.uid() AS uid)) AND (( SELECT (((SELECT auth.jwt()) ->> 'is_anonymous'::text))::boolean AS bool) IS FALSE)));

ALTER POLICY "exm_drill_permanent_owner_insert" ON public."exam_reference_drill_events"
  WITH CHECK (((owner_auth_uid = ( SELECT auth.uid() AS uid)) AND (( SELECT (((SELECT auth.jwt()) ->> 'is_anonymous'::text))::boolean AS bool) IS FALSE)));

ALTER POLICY "exm_drill_permanent_owner_select" ON public."exam_reference_drill_events"
  USING (((owner_auth_uid = ( SELECT auth.uid() AS uid)) AND (( SELECT (((SELECT auth.jwt()) ->> 'is_anonymous'::text))::boolean AS bool) IS FALSE)));

ALTER POLICY "exm_drill_grade_owner_read" ON public."exam_reference_drill_grades"
  USING (((owner_auth_uid = ( SELECT auth.uid() AS uid)) AND (( SELECT (((SELECT auth.jwt()) ->> 'is_anonymous'::text))::boolean AS bool) IS FALSE)));

ALTER POLICY "flashcard_concepts_read" ON public."flashcard_concepts"
  USING ((EXISTS ( SELECT 1
   FROM flashcards f
  WHERE ((f.id = flashcard_concepts.flashcard_id) AND ((f.user_id = (SELECT auth.uid())) OR ((f.origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
           FROM (target_versions tv
             JOIN learning_targets lt ON ((lt.id = tv.target_id)))
          WHERE ((tv.id = f.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))) OR ((f.origin_target_version_id IS NULL) AND (f.user_id IS NULL)))))));

ALTER POLICY "flashcards_read" ON public."flashcards"
  USING (((user_id = (SELECT auth.uid())) OR ((origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (target_versions tv
     JOIN learning_targets lt ON ((lt.id = tv.target_id)))
  WHERE ((tv.id = flashcards.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id))))))) OR ((origin_target_version_id IS NULL) AND (user_id IS NULL))));

ALTER POLICY "flashcards_write" ON public."flashcards"
  USING ((user_id = (SELECT auth.uid())))
  WITH CHECK ((user_id = (SELECT auth.uid())));

ALTER POLICY "concepts_read" ON public."knowledge_concepts"
  USING (((status = 'active'::text) OR (created_by = (SELECT auth.uid()))));

ALTER POLICY "concepts_write" ON public."knowledge_concepts"
  USING (((SELECT auth.uid()) = created_by))
  WITH CHECK (((SELECT auth.uid()) = created_by));

ALTER POLICY "learning_check_disputes_select" ON public."learning_check_disputes"
  USING (((reporter_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "learning_contexts_owner" ON public."learning_contexts"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "target_fields_read_inherited" ON public."learning_target_fields"
  USING ((EXISTS ( SELECT 1
   FROM learning_targets t
  WHERE ((t.id = learning_target_fields.target_id) AND ((t.is_public = true) OR (t.created_by = (SELECT auth.uid())))))));

ALTER POLICY "targets_read" ON public."learning_targets"
  USING ((((SELECT auth.uid()) = created_by) OR ((status = 'published'::text) AND is_public AND (is_official OR (review_status = 'approved'::text)))));

ALTER POLICY "targets_write" ON public."learning_targets"
  USING (((SELECT auth.uid()) = created_by))
  WITH CHECK (((SELECT auth.uid()) = created_by));

ALTER POLICY "lesson_blocks_read_visible" ON public."lesson_blocks"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = lesson_blocks.lesson_id) AND ((l.visibility = 'public'::text) OR (l.user_id = (SELECT auth.uid())))))));

ALTER POLICY "lesson_blocks_write_owner" ON public."lesson_blocks"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = lesson_blocks.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = lesson_blocks.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "lessons_owner_delete" ON public."lessons"
  USING (((SELECT auth.uid()) = user_id));

ALTER POLICY "lessons_owner_insert" ON public."lessons"
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "lessons_owner_update" ON public."lessons"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "lessons_read_visible" ON public."lessons"
  USING (((user_id = (SELECT auth.uid())) OR ((origin_target_version_id IS NULL) AND (visibility = 'public'::text)) OR ((origin_target_version_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (target_versions tv
     JOIN learning_targets lt ON ((lt.id = tv.target_id)))
  WHERE ((tv.id = lessons.origin_target_version_id) AND (((tv.status = 'published'::text) AND (lt.status = 'published'::text) AND (lt.is_public = true)) OR (lt.created_by = (SELECT auth.uid())) OR ((tv.status = 'review_ready'::text) AND is_target_reviewer(lt.id)))))))));

ALTER POLICY "moderation_reports_select_policy" ON public."moderation_reports"
  USING (((reporter_id = (SELECT auth.uid())) OR private.is_moderator()));

ALTER POLICY "modules_read" ON public."modules"
  USING ((EXISTS ( SELECT 1
   FROM courses c
  WHERE ((c.id = modules.course_id) AND ((c.is_public = true) OR (c.visibility = 'public'::text) OR (c.user_id = (SELECT auth.uid())))))));

ALTER POLICY "modules_write" ON public."modules"
  USING ((EXISTS ( SELECT 1
   FROM courses c
  WHERE ((c.id = modules.course_id) AND (c.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM courses c
  WHERE ((c.id = modules.course_id) AND (c.user_id = (SELECT auth.uid()))))));

ALTER POLICY "offline_content_owner_all" ON public."offline_content"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "questions_owner_delete" ON public."questions"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = questions.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "questions_owner_insert" ON public."questions"
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = questions.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "questions_owner_update" ON public."questions"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = questions.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = questions.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "reminders_owner_all" ON public."reminders"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "resume_pointers_owner" ON public."resume_pointers"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "review_items_owner_all" ON public."review_items"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "service_role_manage_stg_cip" ON public."stg_external_classification_nodes"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "service_role_manage_stg_map" ON public."stg_external_classification_occupation_mappings"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "service_role_manage_stg_occ" ON public."stg_occupation_nodes"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "service_role_manage_stg_lin" ON public."stg_taxonomy_node_lineage"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "service_role_manage_stg_artifacts" ON public."stg_taxonomy_source_artifacts"
  USING (((SELECT auth.role()) = 'service_role'::text))
  WITH CHECK (((SELECT auth.role()) = 'service_role'::text));

ALTER POLICY "study_set_flashcards_read" ON public."study_set_flashcards"
  USING ((EXISTS ( SELECT 1
   FROM study_sets s
  WHERE ((s.id = study_set_flashcards.study_set_id) AND (s.user_id = (SELECT auth.uid()))))));

ALTER POLICY "study_set_flashcards_write" ON public."study_set_flashcards"
  USING ((EXISTS ( SELECT 1
   FROM study_sets s
  WHERE ((s.id = study_set_flashcards.study_set_id) AND (s.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM study_sets s
  WHERE ((s.id = study_set_flashcards.study_set_id) AND (s.user_id = (SELECT auth.uid()))))));

ALTER POLICY "study_set_progress_owner_all" ON public."study_set_progress"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "study_sets_owner_all" ON public."study_sets"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "tv_concept_mappings_read" ON public."target_version_concept_mappings"
  USING (((COALESCE((SELECT auth.role()), ''::text) = 'service_role'::text) OR (is_target_version_visible(from_target_version_id) AND is_target_version_visible(to_target_version_id))));

ALTER POLICY "versions_delete" ON public."target_versions"
  USING (((status = 'draft'::text) AND (EXISTS ( SELECT 1
   FROM learning_targets t
  WHERE ((t.id = target_versions.target_id) AND (t.created_by = (SELECT auth.uid())))))));

ALTER POLICY "versions_insert" ON public."target_versions"
  WITH CHECK ((EXISTS ( SELECT 1
   FROM learning_targets t
  WHERE ((t.id = target_versions.target_id) AND (t.created_by = (SELECT auth.uid()))))));

ALTER POLICY "versions_read" ON public."target_versions"
  USING (((COALESCE((SELECT auth.role()), ''::text) = 'service_role'::text) OR is_target_version_visible(id) OR has_historical_target_version_access(id, (SELECT auth.uid()))));

ALTER POLICY "versions_update" ON public."target_versions"
  USING (((status = ANY (ARRAY['draft'::text, 'review_ready'::text])) AND (EXISTS ( SELECT 1
   FROM learning_targets t
  WHERE ((t.id = target_versions.target_id) AND (t.created_by = (SELECT auth.uid())))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM learning_targets t
  WHERE ((t.id = target_versions.target_id) AND (t.created_by = (SELECT auth.uid()))))));

ALTER POLICY "terms_owner_delete" ON public."terms"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = terms.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "terms_owner_insert" ON public."terms"
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = terms.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "terms_owner_update" ON public."terms"
  USING ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = terms.lesson_id) AND (l.user_id = (SELECT auth.uid()))))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = terms.lesson_id) AND (l.user_id = (SELECT auth.uid()))))));

ALTER POLICY "usage_events_select_policy" ON public."usage_events"
  USING (((user_id = (SELECT auth.uid())) OR private.is_admin()));

ALTER POLICY "usage_quotas_select_policy" ON public."usage_quotas"
  USING (((user_id = (SELECT auth.uid())) OR private.is_admin()));

ALTER POLICY "user_concept_state_owner_select" ON public."user_concept_state"
  USING (((SELECT auth.uid()) = user_id));

ALTER POLICY "user_curriculum_resources_owner_delete" ON public."user_curriculum_resources"
  USING ((user_id = (SELECT auth.uid())));

ALTER POLICY "user_curriculum_resources_owner_insert" ON public."user_curriculum_resources"
  WITH CHECK (((user_id = (SELECT auth.uid())) AND (EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = user_curriculum_resources.lesson_id) AND (l.user_id = (SELECT auth.uid()))))) AND (EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = user_curriculum_resources.curriculum_node_id) AND t.is_official AND (t.status = 'published'::text) AND t.is_public AND (v.status = 'published'::text))))));

ALTER POLICY "user_curriculum_resources_owner_read" ON public."user_curriculum_resources"
  USING ((user_id = (SELECT auth.uid())));

ALTER POLICY "user_curriculum_resources_owner_update" ON public."user_curriculum_resources"
  USING ((user_id = (SELECT auth.uid())))
  WITH CHECK (((user_id = (SELECT auth.uid())) AND (EXISTS ( SELECT 1
   FROM lessons l
  WHERE ((l.id = user_curriculum_resources.lesson_id) AND (l.user_id = (SELECT auth.uid()))))) AND (EXISTS ( SELECT 1
   FROM ((curriculum_nodes n
     JOIN target_versions v ON ((v.id = n.target_version_id)))
     JOIN learning_targets t ON ((t.id = v.target_id)))
  WHERE ((n.id = user_curriculum_resources.curriculum_node_id) AND t.is_official AND (t.status = 'published'::text) AND t.is_public AND (v.status = 'published'::text))))));

ALTER POLICY "user_progress_owner_all" ON public."user_progress"
  USING (((SELECT auth.uid()) = user_id))
  WITH CHECK (((SELECT auth.uid()) = user_id));

ALTER POLICY "user_migration_logs_read" ON public."user_version_migration_logs"
  USING ((user_id = (SELECT auth.uid())));

ALTER POLICY "users_self_insert" ON public."users"
  WITH CHECK (((SELECT auth.uid()) = id));

ALTER POLICY "users_self_select" ON public."users"
  USING (((SELECT auth.uid()) = id));

ALTER POLICY "users_self_update" ON public."users"
  USING (((SELECT auth.uid()) = id))
  WITH CHECK (((SELECT auth.uid()) = id));

RESET search_path;
