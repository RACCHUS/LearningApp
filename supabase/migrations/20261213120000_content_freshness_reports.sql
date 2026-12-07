-- Content freshness FR-5: "This looks out of date"
-- (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Part 5).
--
-- 1. Switch content.freshness_reports, seeded OFF. While it is off the
--    report call refuses and nothing is stored.
-- 2. private.content_freshness_reports: one row per report. Who can send
--    what:
--      * visitors with no session and guests (anonymous accounts): a reason
--        only, no text and no link;
--      * signed-in learners: a reason, plus an optional short note (500
--        characters) and an optional https link. Only staff see them.
--    A signed-in or guest reporter is stored so FR-6 can tell them what
--    happened; deleting the account deletes their reports. No IP address,
--    device id or anything else is stored for visitors. These are content
--    reports, not analytics: the analytics notice is unchanged.
-- 3. public.report_content_out_of_date: for anyone (anon and signed in).
--    Limits: 10 reports a day per account (guest or signed in); 50 a day in
--    total from visitors with no session; the same account reporting the
--    same item again within a day is thanked but not counted twice. Each
--    report goes onto the owner's review list as one learner_report item
--    per item, with report_count counting the reports.
-- 4. The review list accepts built-in FAQ answers (item_kind seed_faq).
-- 5. public.get_curriculum_freshness also returns the latest reports of
--    each learner_report item for the owner.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('content.freshness_reports', 'Out-of-date reports', 'Content', 'release', false, 'experimental', false,
  'Lets guests and signed-in learners say a dated fact looks out of date; reports go on the owner''s review list. Guests send a reason only; signed-in learners may add a short note and a link. Off: the button is hidden and the server refuses reports')
ON CONFLICT (feature_key) DO NOTHING;

ALTER TABLE private.curriculum_refresh_items
  DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_kind_check;
ALTER TABLE private.curriculum_refresh_items
  ADD CONSTRAINT curriculum_refresh_items_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq'));

CREATE TABLE IF NOT EXISTS private.content_freshness_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_kind text NOT NULL
    CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq')),
  item_key text NOT NULL CHECK (char_length(item_key) BETWEEN 1 AND 300),
  reason text NOT NULL CHECK (reason IN ('source_differs', 'link_broken', 'screen_changed', 'other')),
  note text CHECK (note IS NULL OR char_length(note) BETWEEN 1 AND 500),
  link text CHECK (link IS NULL OR (char_length(link) <= 2000 AND link ~ '^https://[^[:space:]]+$')),
  reporter_kind text NOT NULL CHECK (reporter_kind IN ('visitor', 'guest', 'signed_in')),
  reporter_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  review_item_id uuid REFERENCES private.curriculum_refresh_items(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT content_freshness_reports_reporter_shape CHECK (
    (reporter_kind = 'visitor') = (reporter_id IS NULL)),
  CONSTRAINT content_freshness_reports_text_needs_account CHECK (
    reporter_kind = 'signed_in' OR (note IS NULL AND link IS NULL))
);
CREATE INDEX IF NOT EXISTS content_freshness_reports_reporter_idx
  ON private.content_freshness_reports (reporter_id, created_at DESC) WHERE reporter_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS content_freshness_reports_visitor_idx
  ON private.content_freshness_reports (created_at DESC) WHERE reporter_kind = 'visitor';
CREATE INDEX IF NOT EXISTS content_freshness_reports_item_idx
  ON private.content_freshness_reports (review_item_id, created_at DESC);
ALTER TABLE private.content_freshness_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.content_freshness_reports FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.report_content_out_of_date(
  p_item_kind text,
  p_item_key text,
  p_reason text,
  p_note text DEFAULT NULL,
  p_link text DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_kind text;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_link text := nullif(btrim(coalesce(p_link, '')), '');
  v_count integer;
  v_item uuid;
  v_reason_label text;
  v_known boolean;
BEGIN
  IF NOT private.site_feature_enabled('content.freshness_reports') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  v_reason_label := CASE p_reason
    WHEN 'source_differs' THEN 'The official source says something different'
    WHEN 'link_broken' THEN 'A link does not work'
    WHEN 'screen_changed' THEN 'The screen or menu looks different now'
    WHEN 'other' THEN 'Something else'
  END;
  IF v_reason_label IS NULL THEN
    RAISE EXCEPTION 'unknown_reason' USING ERRCODE = '22023';
  END IF;

  -- Only items learners can see.
  v_known := CASE p_item_kind
      WHEN 'target_version' THEN EXISTS (
        SELECT 1 FROM public.target_versions v
          JOIN public.learning_targets t ON t.id = v.target_id
         WHERE v.id::text = p_item_key AND v.status = 'published'
           AND t.status = 'published' AND t.is_public
           AND (t.is_official OR t.review_status = 'approved'))
      WHEN 'seed_faq' THEN coalesce(p_item_key ~ '^seed-faq-[0-9]{3}$', false)
      WHEN 'official_link' THEN EXISTS (
        SELECT 1 FROM private.content_review_targets() r
         WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key)
      WHEN 'license_pathway' THEN EXISTS (
        SELECT 1 FROM private.content_review_targets() r
         WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key)
      WHEN 'exam_reference_manifest' THEN EXISTS (
        SELECT 1 FROM private.content_review_targets() r
         WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key)
      ELSE false
    END;
  IF NOT coalesce(v_known, false) THEN
    RAISE EXCEPTION 'unknown_item' USING ERRCODE = '22023';
  END IF;

  v_kind := CASE
    WHEN v_uid IS NULL THEN 'visitor'
    WHEN coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) THEN 'guest'
    ELSE 'signed_in' END;

  IF v_kind <> 'signed_in' AND (v_note IS NOT NULL OR v_link IS NOT NULL) THEN
    RAISE EXCEPTION 'note_needs_account' USING ERRCODE = '22023';
  END IF;
  IF v_note IS NOT NULL AND char_length(v_note) > 500 THEN
    RAISE EXCEPTION 'note_too_long' USING ERRCODE = '22023';
  END IF;
  IF v_link IS NOT NULL AND (char_length(v_link) > 2000 OR v_link !~ '^https://[^[:space:]]+$') THEN
    RAISE EXCEPTION 'link_not_https' USING ERRCODE = '22023';
  END IF;

  IF v_uid IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM private.content_freshness_reports r
                WHERE r.reporter_id = v_uid AND r.item_kind = p_item_kind
                  AND r.item_key = p_item_key AND r.created_at > now() - interval '24 hours') THEN
      RETURN jsonb_build_object('status', 'already_sent');
    END IF;
    SELECT count(*) INTO v_count FROM private.content_freshness_reports r
     WHERE r.reporter_id = v_uid AND r.created_at > now() - interval '24 hours';
    IF v_count >= 10 THEN
      RAISE EXCEPTION 'rate_limited' USING ERRCODE = '54000';
    END IF;
  ELSE
    SELECT count(*) INTO v_count FROM private.content_freshness_reports r
     WHERE r.reporter_kind = 'visitor' AND r.created_at > now() - interval '24 hours';
    IF v_count >= 50 THEN
      RAISE EXCEPTION 'rate_limited' USING ERRCODE = '54000';
    END IF;
  END IF;

  INSERT INTO private.curriculum_refresh_items (item_kind, item_key, target_version_id, reason, detail)
  VALUES (p_item_kind, p_item_key,
          CASE WHEN p_item_kind = 'target_version' THEN p_item_key::uuid END,
          'learner_report', left('Latest report: ' || v_reason_label, 500))
  ON CONFLICT (item_kind, item_key, reason) WHERE status = 'open'
  DO UPDATE SET report_count = private.curriculum_refresh_items.report_count + 1,
                detail = EXCLUDED.detail
  RETURNING id INTO v_item;

  INSERT INTO private.content_freshness_reports
    (item_kind, item_key, reason, note, link, reporter_kind, reporter_id, review_item_id)
  VALUES (p_item_kind, p_item_key, p_reason, v_note, v_link, v_kind, v_uid, v_item);

  RETURN jsonb_build_object('status', 'sent');
END;
$$;
REVOKE ALL ON FUNCTION public.report_content_out_of_date(text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.report_content_out_of_date(text, text, text, text, text) TO anon, authenticated;

-- Owner view: as in 20261213110000, plus the latest reports of each
-- learner_report item (reason, note, link, kind of reporter; never who).
CREATE OR REPLACE FUNCTION public.get_curriculum_freshness()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  RETURN jsonb_build_object(
    'versions', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
               'target_slug', t.slug, 'target_title', t.title, 'version_code', v.version_code,
               'volatility_class', f.volatility_class, 'review_by', f.review_by,
               'source_pin', f.source_pin) ORDER BY f.review_by NULLS FIRST, t.slug)
      FROM public.target_versions v
      JOIN public.learning_targets t ON t.id = v.target_id
      LEFT JOIN private.target_version_freshness f ON f.target_version_id = v.id
      WHERE v.status = 'published'), '[]'::jsonb),
    'open_items', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
               'id', i.id, 'item_kind', i.item_kind, 'item_key', i.item_key,
               'target_slug', t.slug, 'version_code', v.version_code,
               'label', coalesce(t.slug || ' (' || v.version_code || ')', r.label,
                                 CASE WHEN i.item_kind = 'seed_faq' THEN 'FAQ: ' || coalesce(q.title, i.item_key) END,
                                 i.item_key),
               'url', r.url,
               'reason', i.reason, 'detail', i.detail, 'report_count', i.report_count,
               'last_result', i.last_result, 'created_at', i.created_at,
               'reports', CASE WHEN i.reason = 'learner_report' THEN coalesce((
                   SELECT jsonb_agg(jsonb_build_object(
                            'reason', x.reason, 'note', x.note, 'link', x.link,
                            'reporter_kind', x.reporter_kind, 'created_at', x.created_at)
                          ORDER BY x.created_at DESC)
                     FROM (SELECT * FROM private.content_freshness_reports cr
                            WHERE cr.review_item_id = i.id
                            ORDER BY cr.created_at DESC LIMIT 10) x), '[]'::jsonb) END)
             ORDER BY i.created_at)
      FROM private.curriculum_refresh_items i
      LEFT JOIN public.target_versions v ON v.id = i.target_version_id
      LEFT JOIN public.learning_targets t ON t.id = v.target_id
      LEFT JOIN private.content_review_targets() r
        ON r.item_kind = i.item_kind AND r.item_key = i.item_key
      LEFT JOIN LATERAL (SELECT cq.title FROM public.community_questions cq
                          WHERE i.item_kind = 'seed_faq' AND cq.seed_key = i.item_key
                          LIMIT 1) q ON true
      WHERE i.status = 'open'), '[]'::jsonb),
    'checked_items', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
               'item_kind', r.item_kind, 'item_key', r.item_key, 'label', r.label,
               'url', r.url, 'check_by', r.check_by)
             ORDER BY r.check_by NULLS FIRST, r.item_kind, r.label)
      FROM private.content_review_targets() r), '[]'::jsonb));
END;
$$;
REVOKE ALL ON FUNCTION public.get_curriculum_freshness() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_curriculum_freshness() TO authenticated;
