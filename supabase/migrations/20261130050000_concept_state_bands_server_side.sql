-- ============================================================================
-- Concept-state bands are computed by the server (ingestion plan v1.2 IN-8).
--
-- 20261107050000 made user_concept_state a server-only projection: clients may
-- not write it, and record_events updates evidence_count and the weighted
-- totals. The client used to compute retrieval_band and confidence before its
-- own upsert; record_events never did, so every server-written row stayed
-- 'unassessed' / 'low' and the readiness card showed concepts as assessed but
-- every band as "Not assessed" (found in the 2026-11-30 acceptance
-- walk-through).
--
-- This trigger derives both columns from the evidence on every insert and
-- update, with the thresholds of UserConceptState.computeBandAndConfidence
-- (lib/models/user_concept_state.dart). Additive: no data is removed and no
-- client gains write access. Existing rows are recomputed once.
-- ============================================================================

CREATE OR REPLACE FUNCTION private.derive_concept_state_band()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_count integer := coalesce(NEW.evidence_count, 0);
  v_accuracy numeric := CASE
    WHEN coalesce(NEW.weighted_total, 0) > 0
      THEN least(1, greatest(0, NEW.weighted_correct / NEW.weighted_total))
    ELSE 0
  END;
BEGIN
  IF v_count <= 0 THEN
    NEW.retrieval_band := 'unassessed';
    NEW.confidence := 'low';
    RETURN NEW;
  END IF;

  NEW.confidence := CASE
    WHEN v_count >= 5 THEN 'high'
    WHEN v_count >= 2 THEN 'medium'
    ELSE 'low'
  END;

  NEW.retrieval_band := CASE
    WHEN v_accuracy >= 0.90 AND v_count >= 5 THEN 'well_established'
    WHEN v_accuracy >= 0.85 AND v_count >= 3 THEN 'well_retained'
    WHEN v_accuracy >= 0.60 THEN 'developing'
    ELSE 'needs_reinforcement'
  END;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.derive_concept_state_band() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_derive_concept_state_band ON public.user_concept_state;
CREATE TRIGGER trg_derive_concept_state_band
  BEFORE INSERT OR UPDATE OF evidence_count, weighted_correct, weighted_total
  ON public.user_concept_state
  FOR EACH ROW EXECUTE FUNCTION private.derive_concept_state_band();

-- Recompute rows written before this trigger existed.
UPDATE public.user_concept_state
SET evidence_count = evidence_count
WHERE evidence_count > 0;
