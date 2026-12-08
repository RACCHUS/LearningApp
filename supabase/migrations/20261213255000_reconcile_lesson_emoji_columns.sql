-- Reconcile hosted drift: production's public.lessons, public.terms and
-- public.concepts predate the 20241228000000 baseline (created with IF NOT
-- EXISTS) and never received its emoji columns, which pending
-- 20261213260000_job_search_guide.sql inserts into. Its first production push
-- failed on 2026-12-08 ("column emoji of relation lessons does not exist") and
-- rolled back, so this must sort before it (approved in
-- supabase/governance/approved_backdated_migrations.txt). Nullable, no default:
-- a metadata-only change. No-op on databases built from the migration chain.
ALTER TABLE public.lessons ADD COLUMN IF NOT EXISTS emoji text;
ALTER TABLE public.terms ADD COLUMN IF NOT EXISTS emoji text;
ALTER TABLE public.concepts ADD COLUMN IF NOT EXISTS emoji text;
