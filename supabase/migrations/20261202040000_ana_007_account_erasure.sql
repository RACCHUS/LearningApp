-- ANA-007: deleting an account erases the person's data
-- (docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md).
--
-- Before this migration, deleting an auth.users row
--   * left public.users (email, display name) and everything that hangs off it,
--     because public.users had no foreign key to auth.users;
--   * left private goals, lessons and flashcards behind without an owner; and
--   * made the person's private flashcards and stimuli readable by everyone,
--     because the read policies treated "no owner, no goal" as public.
--
-- Now a trigger on auth.users removes what the person made for themselves and
-- clears the owner of what the app keeps (published goals, licensed published
-- contributions, reviewed exam items). Existing cascades remove the rest.

-- ---------------------------------------------------------------------------
-- 1. A flashcard without an owner is public only through a lesson the reader
--    can see. (Stimuli without an owner stay public: that is how official ones
--    are marked, and the purge below deletes a person's own.)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS flashcards_read ON public.flashcards;
CREATE POLICY flashcards_read ON public.flashcards FOR SELECT USING (
  user_id = (SELECT auth.uid())
  OR (origin_target_version_id IS NOT NULL AND EXISTS (
    SELECT 1
      FROM public.target_versions tv
      JOIN public.learning_targets lt ON lt.id = tv.target_id
     WHERE tv.id = flashcards.origin_target_version_id
       AND ((tv.status = 'published' AND lt.status = 'published' AND lt.is_public = true)
            OR lt.created_by = (SELECT auth.uid())
            OR (tv.status = 'review_ready' AND public.is_target_reviewer(lt.id)))))
  OR (origin_target_version_id IS NULL AND user_id IS NULL
      AND lesson_id IS NOT NULL AND public.is_lesson_visible(lesson_id))
);

-- ---------------------------------------------------------------------------
-- 2. Marker: whose account is being erased in this transaction. Rows are
--    removed again before commit, so other sessions never see one.
-- ---------------------------------------------------------------------------
CREATE TABLE private.account_erasures_in_progress (
  user_id uuid PRIMARY KEY
);
ALTER TABLE private.account_erasures_in_progress ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.account_erasures_in_progress FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.account_erasure_in_progress(p_user_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM private.account_erasures_in_progress e WHERE e.user_id = p_user_id
  );
$function$;
REVOKE ALL ON FUNCTION private.account_erasure_in_progress(uuid) FROM PUBLIC, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3. Guards that would have refused the erasure. Bodies are the previous
--    definitions plus the erasure exception.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enforce_learning_target_catalog_provenance()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_role text := coalesce(auth.role(), '');
begin
  -- Account erasure (private.handle_account_erasure) removes the owner's
  -- private goals and clears the owner of the goals the app keeps. Only a
  -- nested trigger running as the table owner can get here.
  if tg_op <> 'INSERT' and current_user = 'postgres' and pg_trigger_depth() > 1 then
    if private.account_erasure_in_progress(old.created_by) then
      if tg_op = 'DELETE' then return old; end if;
      if new.created_by is null
         and (to_jsonb(new) - 'created_by' - 'updated_at')
             = (to_jsonb(old) - 'created_by' - 'updated_at') then
        return new;
      end if;
    end if;
  end if;

  -- Migrations/SQL fixtures run directly as privileged DB users without a JWT.
  -- A security-definer RPC called by an API client retains the caller JWT and
  -- therefore is NOT granted this exception.
  if v_role = 'service_role' or
     (v_role = '' and current_user in ('postgres', 'supabase_admin', 'service_role')) then
    -- Trusted ingestion of system-authored catalog records keeps working
    -- without pretending that all such records are "official".
    if tg_op = 'INSERT'
       and new.created_by is null
       and new.is_public and new.status = 'published'
       and new.review_status = 'unreviewed' then
      new.review_status := 'approved';
    end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  if auth.uid() is null then
    raise exception 'Sign in before changing learning goals.' using errcode = '42501';
  end if;

  if tg_op = 'DELETE' then
    if old.created_by is distinct from auth.uid()
       or old.is_official or old.review_status = 'approved' then
      raise exception 'Only trusted reviewers may delete verified goals.'
        using errcode = '42501';
    end if;
    return old;
  end if;

  if tg_op = 'INSERT' then
    if new.created_by is distinct from auth.uid()
       or new.is_official or new.is_public
       or new.status <> 'draft'
       or new.review_status <> 'unreviewed' then
      raise exception 'User goals must begin as private, unreviewed drafts.'
        using errcode = '42501';
    end if;
  else
    if old.created_by is distinct from auth.uid()
       or new.created_by is distinct from old.created_by
       or old.is_official or new.is_official
       or old.review_status = 'approved'
       or new.review_status not in ('unreviewed', 'pending')
       or new.is_public
       or new.status <> 'draft' then
      raise exception 'Only trusted reviewers may publish or verify goals.'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_target_versions_lifecycle()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.status <> 'draft' and not exists (
      -- The owner's account is being erased (private.handle_account_erasure).
      select 1 from public.learning_targets lt
       where lt.id = old.target_id
         and private.account_erasure_in_progress(lt.created_by)
    ) then
      raise exception 'Cannot delete target_version with status "%". Only draft versions may be deleted.', old.status;
    end if;
    return old;
  end if;

  if tg_op = 'UPDATE' then
    -- 1. Published immutability: NO field changes allowed, except status transition to 'retired'
    if old.status = 'published' then
      if new.status <> 'retired' then
        raise exception 'Published versions are immutable and cannot be updated. Only transition to "retired" status is permitted.';
      end if;

      -- Even when transitioning to 'retired', no metadata/title/version_code/etc. can be changed
      if (to_jsonb(new) - 'status' - 'updated_at') is distinct from (to_jsonb(old) - 'status' - 'updated_at') then
        raise exception 'Cannot modify TargetVersion attributes when retiring a published version. It must be a status-only transition.';
      end if;
    end if;

    -- 2. Retired versions are completely immutable
    if old.status = 'retired' and (new.status <> 'retired' or new.* is distinct from old.*) then
      raise exception 'Retired versions are completely immutable.';
    end if;

    -- 3. Draft status transitions: must go through review_ready before publishing
    if old.status = 'draft' then
      if new.status not in ('draft', 'review_ready') then
        raise exception 'Invalid status transition: draft must be staged to "review_ready" before publishing.';
      end if;
    end if;

    -- 4. review_ready status transitions
    if old.status = 'review_ready' then
      if new.status not in ('draft', 'published', 'review_ready') then
        raise exception 'Invalid status transition: review_ready can only transition to "draft" or "published".';
      end if;

      -- In review_ready or when leaving review_ready (to published or draft), NO field edits allowed (status-only)!
      if (to_jsonb(new) - 'status' - 'updated_at') is distinct from (to_jsonb(old) - 'status' - 'updated_at') then
        if new.status = 'published' then
          raise exception 'Cannot modify TargetVersion attributes during publication from "review_ready". Publication must be a status-only transition.';
        elsif new.status = 'review_ready' then
          raise exception 'TargetVersion is frozen in "review_ready" status. Revert status to "draft" before making edits.';
        else
          raise exception 'Status change from "review_ready" to "draft" must be a status-only transition before edits can be made.';
        end if;
      end if;
    end if;

    return new;
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_exam_item_after_reference_approval()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
begin
  if exists (
    select 1 from public.assessment_item_reference_validity b
    where b.assessment_item_id=old.id
      and b.publication_status in ('published','retired')
  ) then
    if tg_op='DELETE' then
      raise exception 'Reviewed reference item is immutable';
    end if;
    -- Clearing the author when their account is deleted is not a content change.
    if (to_jsonb(new)-'updated_at'
          -case when new.user_id is null then 'user_id' else 'updated_at' end)
       is distinct from
       (to_jsonb(old)-'updated_at'
          -case when new.user_id is null then 'user_id' else 'updated_at' end) then
      raise exception 'Reviewed reference item content is immutable; create a new item';
    end if;
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end
$function$;

-- ---------------------------------------------------------------------------
-- 4. Purge of what the person made.
-- ---------------------------------------------------------------------------
CREATE FUNCTION private.purge_account_content(p_user_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_goals uuid[];
  v_versions uuid[];
  v_kept_versions uuid[];
  v_contributions uuid[];
BEGIN
  -- Goals the app keeps: official, approved or published, or the base of a
  -- reviewed exam reference manifest. Every other goal is the person's own.
  SELECT coalesce(array_agg(lt.id), '{}'::uuid[]) INTO v_goals
    FROM public.learning_targets lt
   WHERE lt.created_by = p_user_id
     AND NOT coalesce(lt.is_official, false)
     AND lt.review_status IS DISTINCT FROM 'approved'
     AND NOT (lt.status = 'published' AND coalesce(lt.is_public, false))
     AND NOT EXISTS (
       SELECT 1
         FROM public.exam_reference_manifest_revisions m
         JOIN public.target_versions tv ON tv.id = m.target_version_id
        WHERE tv.target_id = lt.id);

  SELECT coalesce(array_agg(tv.id), '{}'::uuid[]) INTO v_versions
    FROM public.target_versions tv
   WHERE tv.target_id = ANY (v_goals);

  SELECT coalesce(array_agg(tv.id), '{}'::uuid[]) INTO v_kept_versions
    FROM public.target_versions tv
    JOIN public.learning_targets lt ON lt.id = tv.target_id
   WHERE lt.created_by = p_user_id
     AND lt.id <> ALL (v_goals);

  -- Contributions: a published one stays under the licence the person chose
  -- (it is a snapshot that does not need their lesson). The rest goes.
  SELECT coalesce(array_agg(c.id), '{}'::uuid[]) INTO v_contributions
    FROM public.content_contributions c
   WHERE c.contributor_id = p_user_id
     AND c.status <> 'published';
  UPDATE public.content_wanted_needs SET fulfilled_by = NULL WHERE fulfilled_by = ANY (v_contributions);
  DELETE FROM public.content_wanted_links WHERE contribution_id = ANY (v_contributions);
  DELETE FROM public.content_refresh_proposal_events e
   USING public.content_refresh_proposals p
   WHERE p.id = e.proposal_id AND p.contribution_id = ANY (v_contributions);
  DELETE FROM public.content_refresh_proposals WHERE contribution_id = ANY (v_contributions);
  DELETE FROM public.content_contribution_events WHERE contribution_id = ANY (v_contributions);
  DELETE FROM public.content_contributions WHERE id = ANY (v_contributions);

  -- Lessons, with their terms, questions, cards and blocks. A lesson that a
  -- published public goal teaches stays.
  DELETE FROM public.lessons l
   WHERE l.origin_target_version_id = ANY (v_versions)
      OR (l.user_id = p_user_id
          AND (l.origin_target_version_id IS NULL
               OR l.origin_target_version_id <> ALL (v_kept_versions))
          AND NOT EXISTS (
            SELECT 1
              FROM public.curriculum_node_lessons cnl
              JOIN public.curriculum_nodes n ON n.id = cnl.curriculum_node_id
              JOIN public.target_versions tv ON tv.id = n.target_version_id
              JOIN public.learning_targets lt ON lt.id = tv.target_id
             WHERE cnl.lesson_id = l.id
               AND tv.status = 'published' AND lt.status = 'published' AND lt.is_public));

  DELETE FROM public.flashcards f
   WHERE f.origin_target_version_id = ANY (v_versions)
      OR (f.user_id = p_user_id
          AND (f.origin_target_version_id IS NULL
               OR f.origin_target_version_id <> ALL (v_kept_versions))
          AND NOT EXISTS (
            SELECT 1 FROM public.lessons l WHERE l.id = f.lesson_id AND l.user_id = p_user_id));

  -- Items with an exam reference binding are reviewed exam content.
  DELETE FROM public.assessment_items i
   WHERE i.origin_target_version_id = ANY (v_versions)
      OR (i.user_id = p_user_id
          AND (i.origin_target_version_id IS NULL
               OR i.origin_target_version_id <> ALL (v_kept_versions))
          AND NOT EXISTS (
            SELECT 1 FROM public.lessons l WHERE l.id = i.lesson_id AND l.user_id = p_user_id)
          AND NOT EXISTS (
            SELECT 1 FROM public.assessment_item_reference_validity b
             WHERE b.assessment_item_id = i.id));

  DELETE FROM public.assessment_stimuli s
   WHERE s.origin_target_version_id = ANY (v_versions)
      OR (s.created_by = p_user_id
          AND (s.origin_target_version_id IS NULL
               OR s.origin_target_version_id <> ALL (v_kept_versions))
          AND NOT EXISTS (
            SELECT 1 FROM public.assessment_items i WHERE i.stimulus_id = s.id));

  -- Private goals. Attempts reference goals without a cascade.
  DELETE FROM public.exam_part_practice_attempts WHERE target_id = ANY (v_goals);
  DELETE FROM public.exam_part_practice_assignments WHERE target_id = ANY (v_goals);
  DELETE FROM public.clep_simulation_attempts WHERE target_id = ANY (v_goals);
  DELETE FROM public.target_versions WHERE id = ANY (v_versions);
  DELETE FROM public.learning_targets WHERE id = ANY (v_goals);

  -- Concepts nothing else uses. One that other content or another learner's
  -- evidence relies on stays in the shared graph without its author.
  DELETE FROM public.knowledge_concepts kc
   WHERE kc.created_by = p_user_id
     AND NOT EXISTS (SELECT 1 FROM public.user_concept_state x
                      WHERE x.concept_id = kc.id AND x.user_id <> p_user_id)
     AND NOT EXISTS (SELECT 1 FROM public.curriculum_node_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.lesson_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.question_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.term_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.flashcard_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.assessment_item_concepts x WHERE x.concept_id = kc.id)
     AND NOT EXISTS (SELECT 1 FROM public.target_version_concept_mappings x
                      WHERE kc.id IN (x.from_concept_id, x.to_concept_id))
     AND NOT EXISTS (SELECT 1 FROM public.knowledge_concepts x
                      WHERE x.merged_into_id = kc.id
                        AND x.created_by IS DISTINCT FROM p_user_id);

  DELETE FROM public.career_paths
   WHERE created_by = p_user_id
     AND NOT coalesce(is_official, false)
     AND NOT coalesce(is_featured, false);

  -- What is left belongs to the app. These keys point at the profile without
  -- an ON DELETE action, so they would block its deletion.
  UPDATE public.lessons SET user_id = NULL, visibility = 'public' WHERE user_id = p_user_id;
  UPDATE public.terms SET user_id = NULL WHERE user_id = p_user_id;
  UPDATE public.concepts SET user_id = NULL WHERE user_id = p_user_id;
  UPDATE public.questions SET user_id = NULL WHERE user_id = p_user_id;
  UPDATE public.lesson_texts SET user_id = NULL WHERE user_id = p_user_id;
  UPDATE public.career_paths SET created_by = NULL WHERE created_by = p_user_id;
END;
$function$;
REVOKE ALL ON FUNCTION private.purge_account_content(uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.handle_account_erasure()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF TG_WHEN = 'BEFORE' THEN
    INSERT INTO private.account_erasures_in_progress (user_id)
    VALUES (OLD.id) ON CONFLICT (user_id) DO NOTHING;
    PERFORM private.purge_account_content(OLD.id);
  ELSE
    DELETE FROM private.account_erasures_in_progress WHERE user_id = OLD.id;
  END IF;
  RETURN OLD;
END;
$function$;
REVOKE ALL ON FUNCTION private.handle_account_erasure() FROM PUBLIC, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5. The profile goes with the account. The foreign key also stops a token
--    that is still valid after the deletion from creating the profile again.
--    Profiles whose account is already gone are erased first (production had
--    none on 2026-12-02).
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_orphan uuid;
BEGIN
  FOR v_orphan IN
    SELECT u.id FROM public.users u
     WHERE NOT EXISTS (SELECT 1 FROM auth.users a WHERE a.id = u.id)
  LOOP
    PERFORM private.purge_account_content(v_orphan);
    DELETE FROM public.users WHERE id = v_orphan;
  END LOOP;
END;
$$;

ALTER TABLE public.users
  ADD CONSTRAINT users_id_auth_users_fkey
  FOREIGN KEY (id) REFERENCES auth.users (id) ON DELETE CASCADE;

-- The AFTER trigger's name sorts after the RI_ConstraintTrigger names, so the
-- marker outlives the cascades that need it.
CREATE TRIGGER trg_account_erasure_start
  BEFORE DELETE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.handle_account_erasure();
CREATE TRIGGER trg_account_erasure_finish
  AFTER DELETE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.handle_account_erasure();
