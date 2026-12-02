-- ANA-010: database security prerequisites from the Supabase security advisor.
-- Audit and decisions: docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md.
--
-- 1. The two SECURITY DEFINER views become security-invoker views over
--    explicit, column-scoped SECURITY DEFINER functions in the non-exposed
--    `api` schema. Rows and columns returned are unchanged; the bypass of
--    row-level security is now a reviewed function with a pinned search_path
--    instead of an implicit view property.
-- 2. Ten functions get a pinned search_path (same resolution as the default,
--    minus "$user", with pg_temp last).
-- 3. Trigger functions lose EXECUTE for browser roles. Trigger functions
--    cannot be called directly, and EXECUTE is only checked when a trigger is
--    created, so firing is unaffected.
-- 4. pg_graphql is dropped: the app never calls /graphql/v1 and production
--    has recorded no GraphQL query. Supabase's event trigger installs a
--    placeholder that answers "pg_graphql extension is not enabled".
--    Re-enable with `CREATE EXTENSION pg_graphql` if ever needed.

-- 1. Definer views -> invoker views over api functions -----------------------

CREATE OR REPLACE FUNCTION api.public_educator_verifications_rows()
RETURNS TABLE (
  id uuid,
  educator_id uuid,
  verification_type text,
  subject_id text,
  jurisdiction text,
  issuer text,
  status text,
  verified_at timestamptz,
  expires_at timestamptz,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ev.id, ev.educator_id, ev.verification_type, ev.subject_id,
         ev.jurisdiction, ev.issuer, ev.status, ev.verified_at, ev.expires_at,
         ev.created_at
    FROM public.educator_verifications ev
   WHERE private.is_educator_profiles_public_enabled()
     AND ev.status = 'verified'
     AND (ev.expires_at IS NULL OR ev.expires_at > now())
     AND EXISTS (SELECT 1 FROM public.educator_profiles ep
                  WHERE ep.id = ev.educator_id AND ep.status = 'active');
$$;

REVOKE ALL ON FUNCTION api.public_educator_verifications_rows() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.public_educator_verifications_rows()
  TO anon, authenticated, service_role;

CREATE OR REPLACE VIEW public.public_educator_verifications
WITH (security_invoker = true) AS
SELECT id, educator_id, verification_type, subject_id, jurisdiction, issuer,
       status, verified_at, expires_at, created_at
  FROM api.public_educator_verifications_rows();

CREATE OR REPLACE FUNCTION api.skill_leaderboard_rows()
RETURNS TABLE (
  skill_id uuid,
  skill_name text,
  user_id uuid,
  display_name text,
  level integer,
  best_score integer,
  total_assessments integer,
  rank bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT uss.skill_id, s.name, u.id, u.display_name, uss.level, uss.best_score,
         uss.total_assessments,
         row_number() OVER (PARTITION BY uss.skill_id
                            ORDER BY uss.level DESC, uss.best_score DESC)
    FROM public.user_skill_stats uss
    JOIN public.users u ON u.id = uss.user_id
    JOIN public.skills s ON s.id = uss.skill_id
   WHERE u.show_on_leaderboards = true
     AND uss.is_verified = true
     AND uss.level > 0;
$$;

REVOKE ALL ON FUNCTION api.skill_leaderboard_rows() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.skill_leaderboard_rows()
  TO anon, authenticated, service_role;

CREATE OR REPLACE VIEW public.skill_leaderboard
WITH (security_invoker = true) AS
SELECT skill_id, skill_name, user_id, display_name, level, best_score,
       total_assessments, rank
  FROM api.skill_leaderboard_rows();

-- 2. Pinned search_path -------------------------------------------------------

ALTER FUNCTION public.check_concept_relation_cycle() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.fields_generate_search_tsv() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.finalize_official_taxonomy_import(uuid) SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.is_anonymous_user() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.is_protected_simulation_item(jsonb) SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.resolve_taxonomy_lineage(text, text, text) SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.update_course_lesson_count() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.update_review_items_updated_at() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.update_updated_at_column() SET search_path = public, extensions, pg_temp;
ALTER FUNCTION public.update_user_xp_updated_at() SET search_path = public, extensions, pg_temp;

-- 3. Trigger functions are not browser RPCs ------------------------------------

REVOKE EXECUTE ON FUNCTION
  public.check_assessment_attempt_immutability(),
  public.check_attempt_client_dml(),
  public.check_concept_relation_cycle(),
  public.enforce_guest_lesson_limit(),
  public.enforce_learning_target_catalog_provenance(),
  public.fields_generate_search_tsv(),
  public.touch_updated_at(),
  public.trg_fn_sync_target_version_simulation_bank(),
  public.trg_target_versions_lifecycle(),
  public.update_course_lesson_count(),
  public.update_review_items_updated_at(),
  public.update_skill_stats_after_assessment(),
  public.update_updated_at_column(),
  public.update_user_xp_updated_at(),
  public.validate_learning_context_target_version()
FROM PUBLIC, anon, authenticated;

-- 4. Unused GraphQL endpoint ----------------------------------------------------

DROP EXTENSION IF EXISTS pg_graphql;
