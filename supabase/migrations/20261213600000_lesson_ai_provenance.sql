-- Provenance on lessons a learner saves from free AI
-- (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §8, phase P1c).
--
-- * The managed-ai-generate Edge Function records a receipt for every reply
--   it returns: provider, the exact model id the reply came from, the prompt
--   pack version (none yet: P6 adds server-side packs) and when. Only the
--   service role can write receipts; browsers cannot read or write them.
-- * When the learner saves the lesson, the app passes the receipt ids of the
--   replies that filled it. public.lesson_record_ai_provenance copies the
--   receipts onto the lesson, but only the caller's own receipts and only on
--   the caller's own lesson tagged ai-generated. The provider, model, pack
--   and date always come from the receipt, never from the app.
-- * A reply written with the learner's own key never passes through
--   LearningApp's server. Those rows say provider 'own_key' and keep the
--   model the app reported; the app labels them as the learner's own key.
-- * Learners read only their own rows; anon reads nothing. Lessons saved
--   before this change have no rows and show "details not recorded".
-- * Nothing about prompts or replies is stored. Unused receipts are removed
--   after 30 days; account deletion and lesson deletion remove rows.
-- * Free AI's switches (ai.managed, ai.managed_claude, ai.claude) are not
--   touched: this only records who wrote what free AI already returns.

CREATE TABLE IF NOT EXISTS private.ai_generation_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  provider text NOT NULL CHECK (provider IN ('gemini', 'anthropic')),
  model text NOT NULL CHECK (model ~ '^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,119}$'),
  prompt_version text CHECK (prompt_version ~ '^[A-Za-z0-9][A-Za-z0-9._:/-]{0,79}$'),
  generated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ai_generation_receipts_user_idx
  ON private.ai_generation_receipts (user_id, generated_at);
ALTER TABLE private.ai_generation_receipts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.ai_generation_receipts FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.lesson_ai_provenance (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lesson_id uuid NOT NULL REFERENCES public.lessons (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  -- gemini / anthropic: from a server receipt. own_key: the learner's own
  -- key; the model is what the app reported.
  provider text NOT NULL CHECK (provider IN ('gemini', 'anthropic', 'own_key')),
  model text NOT NULL CHECK (model ~ '^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,119}$'),
  prompt_version text CHECK (prompt_version ~ '^[A-Za-z0-9][A-Za-z0-9._:/-]{0,79}$'),
  generated_at timestamptz NOT NULL,
  receipt_id uuid,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((provider = 'own_key') = (receipt_id IS NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS lesson_ai_provenance_receipt_uidx
  ON public.lesson_ai_provenance (lesson_id, receipt_id) WHERE receipt_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS lesson_ai_provenance_own_key_uidx
  ON public.lesson_ai_provenance (lesson_id, model) WHERE receipt_id IS NULL;
CREATE INDEX IF NOT EXISTS lesson_ai_provenance_user_idx
  ON public.lesson_ai_provenance (user_id);
ALTER TABLE public.lesson_ai_provenance ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lesson_ai_provenance FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.lesson_ai_provenance TO authenticated;
GRANT ALL ON public.lesson_ai_provenance TO service_role;

DROP POLICY IF EXISTS lesson_ai_provenance_owner_read ON public.lesson_ai_provenance;
CREATE POLICY lesson_ai_provenance_owner_read ON public.lesson_ai_provenance
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- Edge Function only: record one free-AI reply. Returns the receipt id.
CREATE OR REPLACE FUNCTION public.ai_managed_record_generation(
  p_user uuid,
  p_provider text,
  p_model text,
  p_prompt_version text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF p_user IS NULL THEN
    RAISE EXCEPTION 'A learner is required' USING ERRCODE = '22023';
  END IF;
  -- Keep only recent unused receipts: once copied onto a lesson the copy
  -- lives with the lesson.
  DELETE FROM private.ai_generation_receipts
  WHERE user_id = p_user AND generated_at < now() - interval '30 days';
  INSERT INTO private.ai_generation_receipts (user_id, provider, model, prompt_version)
  VALUES (p_user, p_provider, p_model, nullif(p_prompt_version, ''))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.ai_managed_record_generation(uuid, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_managed_record_generation(uuid, text, text, text)
  TO service_role;

-- The learner, on saving: copy the receipts of the replies that filled the
-- lesson (and any own-key models) onto it. Returns the number of rows added.
CREATE OR REPLACE FUNCTION public.lesson_record_ai_provenance(
  p_lesson_id uuid,
  p_receipt_ids uuid[] DEFAULT ARRAY[]::uuid[],
  p_own_key_models text[] DEFAULT ARRAY[]::text[]
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_receipts uuid[] := ARRAY(SELECT DISTINCT r FROM unnest(coalesce(p_receipt_ids, ARRAY[]::uuid[])) r WHERE r IS NOT NULL);
  v_models text[] := ARRAY(SELECT DISTINCT m FROM unnest(coalesce(p_own_key_models, ARRAY[]::text[])) m WHERE m IS NOT NULL);
  v_owner uuid;
  v_tags text[];
  v_mine integer;
  v_added integer := 0;
  v_n integer;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated user required' USING ERRCODE = '42501';
  END IF;
  IF cardinality(v_receipts) > 50 OR cardinality(v_models) > 5 THEN
    RAISE EXCEPTION 'Too many sources for one lesson' USING ERRCODE = '22023';
  END IF;
  SELECT l.user_id, l.tags INTO v_owner, v_tags
  FROM public.lessons l WHERE l.id = p_lesson_id;
  IF NOT FOUND OR v_owner IS DISTINCT FROM v_user THEN
    RAISE EXCEPTION 'Lesson not found' USING ERRCODE = '42501';
  END IF;
  IF NOT ('ai-generated' = ANY (coalesce(v_tags, ARRAY[]::text[]))) THEN
    RAISE EXCEPTION 'Only AI-generated lessons carry AI provenance' USING ERRCODE = '22023';
  END IF;
  SELECT count(*) INTO v_mine FROM private.ai_generation_receipts g
  WHERE g.id = ANY (v_receipts) AND g.user_id = v_user;
  IF v_mine <> cardinality(v_receipts) THEN
    RAISE EXCEPTION 'Unknown free-AI reply' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(v_models) m WHERE m !~ '^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,119}$') THEN
    RAISE EXCEPTION 'Unreadable model name' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.lesson_ai_provenance
    (lesson_id, user_id, provider, model, prompt_version, generated_at, receipt_id)
  SELECT p_lesson_id, v_user, g.provider, g.model, g.prompt_version, g.generated_at, g.id
  FROM private.ai_generation_receipts g
  WHERE g.id = ANY (v_receipts) AND g.user_id = v_user
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  v_added := v_added + v_n;

  INSERT INTO public.lesson_ai_provenance
    (lesson_id, user_id, provider, model, prompt_version, generated_at, receipt_id)
  SELECT p_lesson_id, v_user, 'own_key', m, NULL, now(), NULL
  FROM unnest(v_models) m
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_added + v_n;
END;
$$;
REVOKE ALL ON FUNCTION public.lesson_record_ai_provenance(uuid, uuid[], text[])
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lesson_record_ai_provenance(uuid, uuid[], text[])
  TO authenticated;
