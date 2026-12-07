-- Content freshness FR-4: one review list for every fact-bearing item
-- (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Parts 4 and 7).
--
-- 1. private.curriculum_refresh_items, the owner's review list, held course
--    versions only. It now also holds official links, licence pathways and
--    exam rule lists (item_kind + item_key, as in private.content_checks).
--    Course rows keep target_version_id; a trigger fills their item_key.
--    New reasons: link_broken (the monthly link check) and learner_report
--    (reports arrive in FR-5; report_count counts repeats as one item).
--    last_result keeps what the latest check found.
-- 2. private.content_review_targets(): every published link, pathway and
--    exam rule list with its link and check-by date (the latest check's,
--    else the same default as get_content_freshness).
-- 3. public.raise_due_content_review_items() (service role, daily): raises
--    review_due for those items once their check-by date passes.
-- 4. public.list_content_links_for_check() and
--    public.report_content_link_broken() (service role, monthly link check):
--    a link that no longer answers goes on the list as link_broken.
-- 5. public.record_content_check now resolves open items of any kind on
--    confirmed/changed and stores the result; could_not_confirm keeps (or
--    puts) the item on the list, marked could_not_confirm.
-- 6. public.get_curriculum_freshness (admin) returns the new items, with a
--    label, the reason, the result and the report count, and the list of
--    checked links, pathways and exam rule lists with their check-by dates.
-- Learners see nothing new: raising an item changes nothing they see.
-- Additive only; no data is removed.

ALTER TABLE private.curriculum_refresh_items
  ADD COLUMN IF NOT EXISTS item_kind text NOT NULL DEFAULT 'target_version'
    CONSTRAINT curriculum_refresh_items_item_kind_check
    CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest')),
  ADD COLUMN IF NOT EXISTS item_key text,
  ADD COLUMN IF NOT EXISTS report_count integer NOT NULL DEFAULT 1
    CONSTRAINT curriculum_refresh_items_report_count_check CHECK (report_count BETWEEN 1 AND 1000000),
  ADD COLUMN IF NOT EXISTS last_result text
    CONSTRAINT curriculum_refresh_items_last_result_check
    CHECK (last_result IS NULL OR last_result IN ('confirmed', 'changed', 'could_not_confirm'));

UPDATE private.curriculum_refresh_items
   SET item_key = target_version_id::text
 WHERE item_key IS NULL AND target_version_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.curriculum_refresh_items_fill_key()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  IF NEW.item_kind = 'target_version' AND NEW.item_key IS NULL THEN
    NEW.item_key := NEW.target_version_id::text;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.curriculum_refresh_items_fill_key() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS curriculum_refresh_items_fill_key ON private.curriculum_refresh_items;
CREATE TRIGGER curriculum_refresh_items_fill_key
  BEFORE INSERT OR UPDATE ON private.curriculum_refresh_items
  FOR EACH ROW EXECUTE FUNCTION private.curriculum_refresh_items_fill_key();

ALTER TABLE private.curriculum_refresh_items ALTER COLUMN item_key SET NOT NULL;
ALTER TABLE private.curriculum_refresh_items ALTER COLUMN target_version_id DROP NOT NULL;
ALTER TABLE private.curriculum_refresh_items
  DROP CONSTRAINT IF EXISTS curriculum_refresh_items_reason_check;
ALTER TABLE private.curriculum_refresh_items
  ADD CONSTRAINT curriculum_refresh_items_reason_check
  CHECK (reason IN ('review_due', 'source_changed', 'link_broken', 'learner_report'));
ALTER TABLE private.curriculum_refresh_items
  DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_shape;
ALTER TABLE private.curriculum_refresh_items
  ADD CONSTRAINT curriculum_refresh_items_item_shape CHECK (
    char_length(item_key) BETWEEN 1 AND 300
    AND CASE WHEN item_kind = 'target_version'
             THEN target_version_id IS NOT NULL AND item_key = target_version_id::text
             ELSE target_version_id IS NULL END);
CREATE UNIQUE INDEX IF NOT EXISTS curriculum_refresh_items_one_open_item
  ON private.curriculum_refresh_items (item_kind, item_key, reason) WHERE status = 'open';

-- Published links, licence pathways and exam rule lists, with the link to
-- check and the check-by date learners are shown.
CREATE OR REPLACE FUNCTION private.content_review_targets()
RETURNS TABLE (item_kind text, item_key text, label text, url text, check_by date)
LANGUAGE sql STABLE SET search_path = ''
AS $$
  WITH base AS (
    SELECT 'official_link'::text AS kind,
           d.source_namespace || '/' || d.source_key AS key,
           left(d.title || ' (' || d.issuer_name || ')', 300) AS lbl,
           d.official_url AS link,
           ((d.verified_at AT TIME ZONE 'UTC') + interval '6 months')::date AS base_check_by
      FROM public.catalog_verified_destinations d
     WHERE d.publication_status = 'published'
    UNION ALL
    SELECT 'license_pathway',
           p.id::text,
           left(p.title || ' (revision ' || p.revision || ')', 300),
           p.source_url,
           LEAST(p.effective_until, ((p.source_checked_at AT TIME ZONE 'UTC') + interval '6 months')::date)
      FROM public.catalog_license_pathway_versions p
     WHERE p.publication_status = 'published'
    UNION ALL
    SELECT 'exam_reference_manifest',
           m.id::text,
           left(t.title || ': ' || m.exam_part_key || ' (revision ' || m.revision || ')', 300),
           m.official_source_url,
           LEAST(m.effective_until, ((m.source_checked_at AT TIME ZONE 'UTC') + interval '6 months')::date)
      FROM public.exam_reference_manifest_revisions m
      JOIN public.target_versions v ON v.id = m.target_version_id
      JOIN public.learning_targets t ON t.id = v.target_id
     WHERE m.publication_status = 'published'
  )
  SELECT b.kind, b.key, b.lbl, b.link,
         coalesce((SELECT c.check_by
                     FROM private.content_checks c
                    WHERE c.item_kind = b.kind AND c.item_key = b.key
                    ORDER BY c.checked_at DESC, c.recorded_at DESC
                    LIMIT 1),
                  b.base_check_by)
    FROM base b;
$$;
REVOKE ALL ON FUNCTION private.content_review_targets() FROM PUBLIC, anon, authenticated;

-- Daily: links, pathways and exam rule lists past their check-by date.
CREATE OR REPLACE FUNCTION public.raise_due_content_review_items()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_count integer;
BEGIN
  INSERT INTO private.curriculum_refresh_items (item_kind, item_key, reason, detail)
  SELECT r.item_kind, r.item_key, 'review_due',
         left('Check-by date ' || r.check_by || ' has passed: ' || r.label, 500)
    FROM private.content_review_targets() r
   WHERE r.check_by <= current_date
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.raise_due_content_review_items() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.raise_due_content_review_items() TO service_role;

-- Monthly link check: the links to try.
CREATE OR REPLACE FUNCTION public.list_content_links_for_check()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'item_kind', r.item_kind, 'item_key', r.item_key, 'label', r.label, 'url', r.url)
           ORDER BY r.item_kind, r.item_key), '[]'::jsonb)
    FROM private.content_review_targets() r
   WHERE r.url IS NOT NULL;
$$;
REVOKE ALL ON FUNCTION public.list_content_links_for_check() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.list_content_links_for_check() TO service_role;

-- Monthly link check: a link that no longer answers. Only the item's
-- current link counts, so a stale report raises nothing.
CREATE OR REPLACE FUNCTION public.report_content_link_broken(
  p_item_kind text,
  p_item_key text,
  p_url text,
  p_detail text DEFAULT NULL
)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_count integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.content_review_targets() r
                  WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key AND r.url = p_url) THEN
    RAISE EXCEPTION 'Unknown published item or link' USING ERRCODE = '22023';
  END IF;
  INSERT INTO private.curriculum_refresh_items (item_kind, item_key, reason, detail)
  VALUES (p_item_kind, p_item_key, 'link_broken',
          left(p_url || ' did not answer: ' || coalesce(nullif(btrim(p_detail), ''), 'no detail'), 500))
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.report_content_link_broken(text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.report_content_link_broken(text, text, text, text) TO service_role;

-- Record one check (service role: review tooling). As in 20261213080000,
-- plus: open items of any kind are resolved on confirmed/changed with the
-- result kept; could_not_confirm keeps the item on the list.
CREATE OR REPLACE FUNCTION public.record_content_check(
  p_item_kind text,
  p_item_key text,
  p_checker_kind text,
  p_checker_label text,
  p_method text,
  p_sources jsonb,
  p_result text,
  p_check_by date DEFAULT NULL,
  p_checked_at timestamptz DEFAULT NULL,
  p_volatility_class text DEFAULT NULL,
  p_source_pin text DEFAULT NULL,
  p_note text DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_checked timestamptz := coalesce(p_checked_at, clock_timestamp());
  v_class text;
  v_check_by date;
  v_id uuid;
  v_resolved integer := 0;
BEGIN
  IF v_checked > now() + interval '5 minutes' THEN
    RAISE EXCEPTION 'A check cannot be in the future' USING ERRCODE = '22023';
  END IF;

  IF p_item_kind = 'target_version' THEN
    IF NOT EXISTS (SELECT 1 FROM public.target_versions v WHERE v.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown target version' USING ERRCODE = '22023';
    END IF;
    SELECT f.volatility_class INTO v_class
      FROM private.target_version_freshness f WHERE f.target_version_id::text = p_item_key;
    v_class := coalesce(p_volatility_class, v_class);
    IF v_class IS NULL THEN
      RAISE EXCEPTION 'This version has no freshness class; pass one' USING ERRCODE = '22023';
    END IF;
    IF v_class = 'V4' THEN
      RAISE EXCEPTION 'V4 fast-moving content is linked, not authored as durable lessons' USING ERRCODE = '22023';
    END IF;
    IF v_class NOT IN ('V0', 'V1', 'V2', 'V3') THEN
      RAISE EXCEPTION 'Unknown volatility class' USING ERRCODE = '22023';
    END IF;
    IF v_class = 'V3' AND p_check_by IS NULL THEN
      RAISE EXCEPTION 'V3 regulated content needs a check-by date tied to its source release' USING ERRCODE = '22023';
    END IF;
    v_check_by := coalesce(p_check_by, private.default_review_by(v_class, (v_checked AT TIME ZONE 'UTC')::date));
  ELSIF p_item_kind = 'official_link' THEN
    IF NOT EXISTS (SELECT 1 FROM public.catalog_verified_destinations d
                    WHERE d.source_namespace || '/' || d.source_key = p_item_key) THEN
      RAISE EXCEPTION 'Unknown official link' USING ERRCODE = '22023';
    END IF;
  ELSIF p_item_kind = 'license_pathway' THEN
    IF NOT EXISTS (SELECT 1 FROM public.catalog_license_pathway_versions p WHERE p.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown licence pathway' USING ERRCODE = '22023';
    END IF;
  ELSIF p_item_kind = 'exam_reference_manifest' THEN
    IF NOT EXISTS (SELECT 1 FROM public.exam_reference_manifest_revisions m WHERE m.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown exam reference list' USING ERRCODE = '22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;

  -- Links, pathways and exam rule lists: six months unless told otherwise.
  v_check_by := coalesce(v_check_by, p_check_by,
                         ((v_checked AT TIME ZONE 'UTC') + interval '6 months')::date);
  IF v_check_by <= (v_checked AT TIME ZONE 'UTC')::date THEN
    RAISE EXCEPTION 'The check-by date must come after the check' USING ERRCODE = '22023';
  END IF;

  INSERT INTO private.content_checks
    (item_kind, item_key, checked_at, checker_kind, checker_label, method, sources, result, check_by, note)
  VALUES
    (p_item_kind, p_item_key, v_checked, p_checker_kind, btrim(p_checker_label), btrim(p_method),
     p_sources, p_result, v_check_by, p_note)
  RETURNING id INTO v_id;

  IF p_item_kind = 'target_version' THEN
    INSERT INTO private.target_version_freshness (target_version_id, volatility_class, review_by, source_pin, updated_at)
    VALUES (p_item_key::uuid, v_class, v_check_by, p_source_pin, now())
    ON CONFLICT (target_version_id) DO UPDATE
      SET volatility_class = EXCLUDED.volatility_class,
          review_by = EXCLUDED.review_by,
          source_pin = coalesce(EXCLUDED.source_pin, private.target_version_freshness.source_pin),
          updated_at = now();
  END IF;

  IF p_result IN ('confirmed', 'changed') THEN
    UPDATE private.curriculum_refresh_items
      SET status = 'resolved',
          last_result = p_result,
          resolution_note = left('Checked on ' || (v_checked AT TIME ZONE 'UTC')::date || ' by '
                                 || btrim(p_checker_label) || ': ' || p_result, 1000),
          resolved_at = now()
      WHERE item_kind = p_item_kind AND item_key = p_item_key AND status = 'open';
    GET DIAGNOSTICS v_resolved = ROW_COUNT;
  ELSE
    INSERT INTO private.curriculum_refresh_items (item_kind, item_key, target_version_id, reason, detail)
    VALUES (p_item_kind, p_item_key,
            CASE WHEN p_item_kind = 'target_version' THEN p_item_key::uuid END,
            'review_due',
            left('Could not be confirmed on ' || (v_checked AT TIME ZONE 'UTC')::date || ' by '
                 || btrim(p_checker_label), 500))
    ON CONFLICT DO NOTHING;
    UPDATE private.curriculum_refresh_items
      SET last_result = p_result
      WHERE item_kind = p_item_kind AND item_key = p_item_key AND status = 'open';
  END IF;

  RETURN jsonb_build_object('id', v_id, 'item_kind', p_item_kind, 'item_key', p_item_key,
                            'check_by', v_check_by, 'resolved_items', v_resolved);
END;
$$;
REVOKE ALL ON FUNCTION public.record_content_check(text, text, text, text, text, jsonb, text, date, timestamptz, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_content_check(text, text, text, text, text, jsonb, text, date, timestamptz, text, text, text)
  TO service_role;

-- Owner view: as in 20261122010000, plus links, pathways and exam rule
-- lists on the list and their own check-by dates.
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
               'label', coalesce(t.slug || ' (' || v.version_code || ')', r.label, i.item_key),
               'url', r.url,
               'reason', i.reason, 'detail', i.detail, 'report_count', i.report_count,
               'last_result', i.last_result, 'created_at', i.created_at)
             ORDER BY i.created_at)
      FROM private.curriculum_refresh_items i
      LEFT JOIN public.target_versions v ON v.id = i.target_version_id
      LEFT JOIN public.learning_targets t ON t.id = v.target_id
      LEFT JOIN private.content_review_targets() r
        ON r.item_kind = i.item_kind AND r.item_key = i.item_key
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
