-- Phase 6, help when stuck: hints on lesson practice and a catch-up after a
-- break. Plan: LEARNINGAPP_HELP_WHEN_STUCK_PLAN_V1_0_2026-12-07.md.
--
-- 1. Two switches, both OFF. Each is a UI-only gate over bundled content and
--    state kept on the device:
--      learning.hints            hints from bundled Bridge blocks under lesson
--                                practice questions;
--      learning.return_catch_up  a capped review batch after a week away.
-- 2. A hinted answer is never a first answer. The app sends "hinted": true
--    with a response given after opening a hint. For a person who opted in to
--    analytics, grade_and_record_assessment_items then writes a hint mark
--    instead of a row in private.item_response_log, and no later answer by
--    that person to that question is logged either: it would not be a first
--    try (the rule 20261211010000 set before any "show answer" screen).
--    Grading itself is unchanged: grade_assessment_items still grades every
--    response, hinted or not, and still never reveals a hidden key it would
--    not reveal before. The flag can only withhold a log row, so a client
--    that hides it is no worse than before and one that sends it only removes
--    its own data.
-- 3. Hint marks are a detail of first answers, inside the notice's existing
--    "first answers" kind, so the notice version does not change. They exist
--    only for people who opted in, go when they opt out (trigger) or delete
--    their account (cascade), and can be exported.
--
-- Additive: one new table, one new trigger, two replaced functions with the
-- same signatures and grants, one new export function.

-- 1. Switches ---------------------------------------------------------------------

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.hints', 'Hints on lesson practice', 'Learning', 'release', false, 'experimental', false,
  'Show a hint under lesson practice questions: a reminder and a worked example from bundled, reviewed Bridge blocks; never on checks, diagnostics or practice exams'),
 ('learning.return_catch_up', 'Catch-up after a break', 'Learning', 'release', false, 'experimental', false,
  'After a week or more away, offer at most 10 reviews at a time with a plain welcome back; device-only, nothing stored on the server')
ON CONFLICT (feature_key) DO NOTHING;

-- 2. Hint marks ------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS private.item_hint_marks (
  item_id uuid NOT NULL REFERENCES public.assessment_items(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  marked_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (item_id, user_id)
);
CREATE INDEX IF NOT EXISTS item_hint_marks_user_idx ON private.item_hint_marks (user_id);
ALTER TABLE private.item_hint_marks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.item_hint_marks FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE private.item_hint_marks TO service_role;

CREATE OR REPLACE FUNCTION private.forget_item_hint_marks_on_consent_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM private.item_hint_marks WHERE user_id = OLD.user_id;
    RETURN OLD;
  END IF;
  IF NOT NEW.consented THEN
    DELETE FROM private.item_hint_marks WHERE user_id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.forget_item_hint_marks_on_consent_change() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_forget_item_hint_marks ON analytics.product_consents;
CREATE TRIGGER trg_forget_item_hint_marks
  AFTER UPDATE OF consented OR DELETE ON analytics.product_consents
  FOR EACH ROW EXECUTE FUNCTION private.forget_item_hint_marks_on_consent_change();

-- 3. Grading and the first-answer log ---------------------------------------------

CREATE OR REPLACE FUNCTION public.grade_and_record_assessment_items(p_responses jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_results jsonb;
BEGIN
  v_results := public.grade_assessment_items(p_responses);
  IF v_uid IS NOT NULL AND EXISTS (
    SELECT 1 FROM analytics.product_consents pc WHERE pc.user_id = v_uid AND pc.consented
  ) THEN
    -- A hinted answer leaves a mark, not a first answer.
    INSERT INTO private.item_hint_marks (item_id, user_id)
    SELECT DISTINCT ai.id, v_uid
    FROM jsonb_array_elements(v_results) r
    JOIN public.assessment_items ai ON ai.id::text = r.value->>'item_id'
    JOIN LATERAL (
      SELECT q.value FROM jsonb_array_elements(p_responses) q
      WHERE q.value->>'item_id' = r.value->>'item_id' LIMIT 1
    ) req ON true
    WHERE r.value->>'error' IS NULL
      AND req.value->'hinted' = 'true'::jsonb
    ON CONFLICT (item_id, user_id) DO NOTHING;

    INSERT INTO private.item_response_log (item_id, user_id, score, selected)
    SELECT DISTINCT ON (ai.id) ai.id, v_uid,
           greatest(0, least(1, (r.value->>'score')::numeric)),
           CASE WHEN ai.interaction_type = 'single_choice'
                 AND (req.value->'response') #>> '{}' ~ '^\s*[0-9]{1,3}\s*$'
                THEN btrim((req.value->'response') #>> '{}') END
    FROM jsonb_array_elements(v_results) r
    JOIN public.assessment_items ai ON ai.id::text = r.value->>'item_id'
    JOIN LATERAL (
      SELECT q.value FROM jsonb_array_elements(p_responses) q
      WHERE q.value->>'item_id' = r.value->>'item_id' LIMIT 1
    ) req ON true
    WHERE r.value->>'error' IS NULL
      AND jsonb_typeof(r.value->'score') = 'number'
      -- Left unanswered: the app sends false to see the answer. Not an answer.
      AND req.value->'response' <> 'false'::jsonb
      -- Given after a hint, now or earlier: not a first try.
      AND NOT EXISTS (
        SELECT 1 FROM private.item_hint_marks hm
        WHERE hm.item_id = ai.id AND hm.user_id = v_uid
      )
    ON CONFLICT (item_id, user_id) DO NOTHING;
  END IF;
  RETURN v_results;
END;
$$;

-- The questions the signed-in person opened a hint on. Nobody else's.
CREATE OR REPLACE FUNCTION public.export_my_hint_marks()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated account required' USING ERRCODE = '42501';
  END IF;
  RETURN (
    SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'question_id', m.item_id, 'hint_opened_at', m.marked_at)
             ORDER BY m.marked_at, m.item_id), '[]'::jsonb)
      FROM private.item_hint_marks AS m WHERE m.user_id = v_user);
END;
$$;
REVOKE ALL ON FUNCTION public.export_my_hint_marks() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.export_my_hint_marks() TO authenticated, service_role;
