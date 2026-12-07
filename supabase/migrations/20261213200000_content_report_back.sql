-- Freshness FR-6: tell whoever reported a fact what happened to it.
--
-- 1. public.report_content_out_of_date returns the report's id, so the app
--    can remember it on the device. A visitor with no session can then ask
--    about their own reports by id: nothing about who they are is stored.
-- 2. public.get_my_content_reports(p_report_ids): the caller's own reports
--    (guest and signed-in accounts by account; visitors by the ids this
--    device kept) with what happened, in this order of evidence:
--      a recorded check of the item after the report: confirmed, changed or
--      could_not_confirm, with when and who checked (AI, person, automatic);
--      else the review item the report joined: resolved or dismissed by
--      staff, with when;
--      else waiting.
--    Behind content.freshness_reports: while it is off the read returns an
--    empty list. Notes, links and staff notes are never returned.
-- Additive only.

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
  v_report uuid;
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
    SELECT r.id INTO v_report FROM private.content_freshness_reports r
     WHERE r.reporter_id = v_uid AND r.item_kind = p_item_kind
       AND r.item_key = p_item_key AND r.created_at > now() - interval '24 hours'
     ORDER BY r.created_at DESC LIMIT 1;
    IF v_report IS NOT NULL THEN
      RETURN jsonb_build_object('status', 'already_sent', 'report_id', v_report);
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
  VALUES (p_item_kind, p_item_key, p_reason, v_note, v_link, v_kind, v_uid, v_item)
  RETURNING id INTO v_report;

  RETURN jsonb_build_object('status', 'sent', 'report_id', v_report);
END;
$$;
REVOKE ALL ON FUNCTION public.report_content_out_of_date(text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.report_content_out_of_date(text, text, text, text, text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_my_content_reports(p_report_ids uuid[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_ids uuid[];
BEGIN
  IF NOT private.site_feature_enabled('content.freshness_reports') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF coalesce(cardinality(p_report_ids), 0) > 50 THEN
    RAISE EXCEPTION 'too_many_ids' USING ERRCODE = '22023';
  END IF;
  v_ids := coalesce(p_report_ids, '{}'::uuid[]);
  IF v_uid IS NULL AND cardinality(v_ids) = 0 THEN
    RETURN '[]'::jsonb;
  END IF;

  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'report_id', x.id,
             'item_kind', x.item_kind,
             'item_key', x.item_key,
             'label', x.label,
             'reason', x.reason,
             'reported_at', x.created_at,
             'outcome', x.outcome,
             'outcome_at', x.outcome_at,
             'checker_kind', x.checker_kind,
             'checker_label', x.checker_label)
           ORDER BY x.created_at DESC)
      FROM (
        SELECT r.id, r.item_kind, r.item_key, r.reason, r.created_at,
               coalesce(
                 CASE WHEN r.item_kind = 'target_version' THEN t.title || ' (' || v.version_code || ')' END,
                 rt.label,
                 CASE WHEN r.item_kind = 'seed_faq' THEN coalesce(q.title, 'A built-in FAQ answer') END,
                 'An item you reported') AS label,
               coalesce(c.result, CASE WHEN i.status IN ('resolved', 'dismissed') THEN i.status END, 'waiting') AS outcome,
               CASE WHEN c.result IS NOT NULL THEN c.checked_at
                    WHEN i.status IN ('resolved', 'dismissed') THEN i.resolved_at END AS outcome_at,
               CASE WHEN c.result IS NOT NULL THEN c.checker_kind
                    WHEN i.status IN ('resolved', 'dismissed') THEN 'person' END AS checker_kind,
               CASE WHEN c.result IS NOT NULL THEN c.checker_label
                    WHEN i.status IN ('resolved', 'dismissed') THEN 'LearningApp staff' END AS checker_label
          FROM (
            SELECT * FROM private.content_freshness_reports cr
             WHERE ((v_uid IS NOT NULL AND cr.reporter_id = v_uid)
                    OR (cr.id = ANY (v_ids) AND cr.reporter_kind = 'visitor'))
               AND cr.created_at > now() - interval '365 days'
             ORDER BY cr.created_at DESC
             LIMIT 50) r
          LEFT JOIN private.curriculum_refresh_items i ON i.id = r.review_item_id
          LEFT JOIN public.target_versions v
            ON r.item_kind = 'target_version' AND v.id::text = r.item_key
          LEFT JOIN public.learning_targets t ON t.id = v.target_id
          LEFT JOIN private.content_review_targets() rt
            ON rt.item_kind = r.item_kind AND rt.item_key = r.item_key
          LEFT JOIN LATERAL (
            SELECT cq.title FROM public.community_questions cq
             WHERE r.item_kind = 'seed_faq' AND cq.seed_key = r.item_key
             LIMIT 1) q ON true
          LEFT JOIN LATERAL (
            SELECT ck.result, ck.checked_at, ck.checker_kind, ck.checker_label
              FROM private.content_checks ck
             WHERE ck.item_kind = r.item_kind AND ck.item_key = r.item_key
               AND ck.checked_at >= r.created_at
             ORDER BY ck.checked_at DESC, ck.recorded_at DESC
             LIMIT 1) c ON true
      ) x), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_my_content_reports(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_content_reports(uuid[]) TO anon, authenticated;
