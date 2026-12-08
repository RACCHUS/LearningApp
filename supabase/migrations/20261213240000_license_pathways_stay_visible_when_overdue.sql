-- Licence pathways stay visible when their check is overdue.
--
-- The read policy from 20261012000006 hid a published pathway once its
-- source_checked_at was more than 180 days old. That contradicts the owner's
-- freshness decision of 2026-12-06 ("overdue facts stay visible with a
-- note"), and a later recorded check (private.content_checks, FR-1) never
-- moved source_checked_at, so a pathway would vanish even after being checked
-- again. Learners now see an overdue pathway with the freshness label's
-- overdue note (FR-3), and it stays on the review list (FR-4) until checked.
-- Nothing was hidden yet: the oldest published check (2026-10-12) would have
-- been hidden from 2027-04-10.
--
-- Unchanged: only published, approved revisions inside their effective dates
-- whose destination is a published professional licence in the same
-- jurisdiction are readable, and publishing a revision still needs a source
-- check from the last 180 days (guard_catalog_license_pathway_version).
DROP POLICY catalog_license_pathway_reviewed_public_select
  ON public.catalog_license_pathway_versions;

CREATE POLICY catalog_license_pathway_reviewed_public_select
ON public.catalog_license_pathway_versions FOR SELECT TO anon, authenticated
USING (
  publication_status = 'published' AND review_status = 'approved'
  AND (effective_from IS NULL OR effective_from <= current_date)
  AND (effective_until IS NULL OR effective_until >= current_date)
  AND EXISTS (
    SELECT 1 FROM public.catalog_verified_destinations d
    WHERE d.source_namespace = public.catalog_license_pathway_versions.source_namespace
      AND d.source_key = public.catalog_license_pathway_versions.source_key
      AND d.publication_status = 'published'
      AND d.destination_type = 'professional_license'
      AND d.jurisdiction = public.catalog_license_pathway_versions.jurisdiction
  )
);
