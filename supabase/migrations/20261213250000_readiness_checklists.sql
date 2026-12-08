-- Readiness checklists, next-steps plan NS-1
-- (LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md, section 7).
--
-- 1. Switch learning.readiness_checklists, seeded OFF. While it is off the
--    learner read returns an empty list.
-- 2. private.readiness_checklist_versions: checked, versioned templates
--    (starting a job, applying for a job, college, the FAFSA, a
--    scholarship, training or an apprenticeship). Content only: nothing
--    personal is stored. A learner's ticks stay on their device.
--    Published rows are never edited; a new revision retires the old one.
-- 3. public.get_readiness_checklists(): the learner read (anon and signed
--    in), published revisions only, behind the switch.
-- 4. public.publish_readiness_checklists(manifest) (service role): adds any
--    new revision from content/checklists/readiness_checklists.json, retires
--    the revision it replaces and records the check (record_content_check).
-- 5. Freshness: a new item kind 'readiness_checklist' (key = version id) for
--    checks, the review list, labels and "This looks out of date" reports.
--    The functions below are the latest versions (20261213080000,
--    20261213110000, 20261213200000) with that kind added and nothing else
--    changed.
-- 6. Publishes revision 1 of the six checklists from the manifest.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.readiness_checklists', 'Readiness checklists', 'Learning', 'release', false, 'experimental', false,
  'Checked lists of what is usually needed for a job, college, the FAFSA, a scholarship or an apprenticeship, shown on the goal page with freshness labels. Ticks stay on the learner''s device and never count as readiness. Off: the server read returns nothing and the goal page is unchanged')
ON CONFLICT (feature_key) DO NOTHING;

-- Items: 1-30 objects {id, text, why?, only_if?, sources?}.
CREATE OR REPLACE FUNCTION private.readiness_checklist_items_valid(p_items jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  e jsonb;
  v_ids text[] := ARRAY[]::text[];
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RETURN false;
  END IF;
  IF jsonb_array_length(p_items) NOT BETWEEN 1 AND 30 THEN
    RETURN false;
  END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(e) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k
                WHERE k NOT IN ('id', 'text', 'why', 'only_if', 'sources')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'id') IS DISTINCT FROM 'string'
       OR (e->>'id') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       OR char_length(e->>'id') > 60
       OR (e->>'id') = ANY (v_ids) THEN
      RETURN false;
    END IF;
    v_ids := v_ids || (e->>'id');
    IF jsonb_typeof(e->'text') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'text')) NOT BETWEEN 3 AND 500 THEN
      RETURN false;
    END IF;
    IF e ? 'why' AND (jsonb_typeof(e->'why') <> 'string'
                      OR char_length(btrim(e->>'why')) NOT BETWEEN 3 AND 500) THEN
      RETURN false;
    END IF;
    IF e ? 'only_if' AND (e->>'only_if') NOT IN ('under_18', 'federal_job') THEN
      RETURN false;
    END IF;
    IF e ? 'sources' AND NOT private.content_check_sources_valid(e->'sources') THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.readiness_checklist_items_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.readiness_checklist_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  checklist_key text NOT NULL CHECK (checklist_key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' AND char_length(checklist_key) <= 60),
  revision integer NOT NULL CHECK (revision >= 1),
  title text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 3 AND 120),
  summary text NOT NULL CHECK (char_length(btrim(summary)) BETWEEN 3 AND 300),
  suggested_for text[] NOT NULL DEFAULT ARRAY[]::text[]
    CHECK (suggested_for <@ ARRAY['career', 'academic_program', 'certification', 'professional_license',
                                  'licensure_exam', 'standardized_exam', 'curriculum_standard', 'course']::text[]),
  volatility_class text NOT NULL CHECK (volatility_class IN ('V1', 'V3')),
  items jsonb NOT NULL CHECK (private.readiness_checklist_items_valid(items)),
  sources jsonb NOT NULL CHECK (private.content_check_sources_valid(sources)),
  publication_status text NOT NULL DEFAULT 'published' CHECK (publication_status IN ('published', 'retired')),
  created_at timestamptz NOT NULL DEFAULT now(),
  retired_at timestamptz,
  UNIQUE (checklist_key, revision),
  CONSTRAINT readiness_checklist_retired_shape CHECK ((publication_status = 'retired') = (retired_at IS NOT NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS readiness_checklist_one_published_idx
  ON private.readiness_checklist_versions (checklist_key) WHERE publication_status = 'published';
ALTER TABLE private.readiness_checklist_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.readiness_checklist_versions FROM PUBLIC, anon, authenticated;

-- A published revision is never edited: the only change allowed is retiring it.
CREATE OR REPLACE FUNCTION private.readiness_checklist_versions_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Readiness checklist revisions are kept; retire them instead' USING ERRCODE = '42501';
  END IF;
  IF OLD.publication_status = 'retired'
     OR NEW.publication_status <> 'retired'
     OR (to_jsonb(NEW) - 'publication_status' - 'retired_at')
        IS DISTINCT FROM (to_jsonb(OLD) - 'publication_status' - 'retired_at') THEN
    RAISE EXCEPTION 'A published checklist revision can only be retired; publish a new revision to change it'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.readiness_checklist_versions_guard() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS readiness_checklist_versions_guard ON private.readiness_checklist_versions;
CREATE TRIGGER readiness_checklist_versions_guard
  BEFORE UPDATE OR DELETE ON private.readiness_checklist_versions
  FOR EACH ROW EXECUTE FUNCTION private.readiness_checklist_versions_guard();

-- Freshness item kind.
ALTER TABLE private.content_checks DROP CONSTRAINT IF EXISTS content_checks_item_kind_check;
ALTER TABLE private.content_checks ADD CONSTRAINT content_checks_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'readiness_checklist'));
ALTER TABLE private.curriculum_refresh_items DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_kind_check;
ALTER TABLE private.curriculum_refresh_items ADD CONSTRAINT curriculum_refresh_items_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist'));
ALTER TABLE private.content_freshness_reports DROP CONSTRAINT IF EXISTS content_freshness_reports_item_kind_check;
ALTER TABLE private.content_freshness_reports ADD CONSTRAINT content_freshness_reports_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist'));

-- As in 20261213110000, plus published readiness checklists (their first
-- source is the link the monthly check tries; CI checks every link in the
-- manifest).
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
    UNION ALL
    SELECT 'readiness_checklist',
           r.id::text,
           left('Checklist: ' || r.title || ' (revision ' || r.revision || ')', 300),
           r.sources->0->>'url',
           ((r.created_at AT TIME ZONE 'UTC') + interval '6 months')::date
      FROM private.readiness_checklist_versions r
     WHERE r.publication_status = 'published'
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

-- As in 20261213110000, plus readiness checklists.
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
  ELSIF p_item_kind = 'readiness_checklist' THEN
    IF NOT EXISTS (SELECT 1 FROM private.readiness_checklist_versions r WHERE r.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown readiness checklist' USING ERRCODE = '22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;

  -- Links, pathways, exam rule lists and checklists: six months unless told otherwise.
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

-- As in 20261213080000, plus readiness checklists.
CREATE OR REPLACE FUNCTION public.get_content_freshness(p_item_kind text, p_item_keys text[])
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.site_feature_enabled('content.freshness_labels') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF p_item_kind IS NULL
     OR p_item_kind NOT IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest',
                            'readiness_checklist') THEN
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;
  IF p_item_keys IS NULL OR cardinality(p_item_keys) = 0 THEN
    RETURN '[]'::jsonb;
  END IF;
  IF cardinality(p_item_keys) > 100 THEN
    RAISE EXCEPTION 'At most 100 items per call' USING ERRCODE = '22023';
  END IF;

  WITH items AS (
    SELECT v.id::text AS item_key,
           v.updated_at AS last_changed_at,
           v.version_code AS source_edition,
           f.review_by AS base_check_by,
           EXISTS (SELECT 1 FROM private.curriculum_refresh_items i
                    WHERE i.target_version_id = v.id AND i.status = 'open'
                      AND i.reason = 'source_changed') AS source_changed
      FROM public.target_versions v
      JOIN public.learning_targets t ON t.id = v.target_id
      LEFT JOIN private.target_version_freshness f ON f.target_version_id = v.id
     WHERE p_item_kind = 'target_version'
       AND v.id::text = ANY (p_item_keys)
       AND v.status = 'published'
       AND t.status = 'published' AND t.is_public
       AND (t.is_official OR t.review_status = 'approved')
    UNION ALL
    SELECT d.source_namespace || '/' || d.source_key,
           d.created_at,
           NULL,
           ((d.verified_at AT TIME ZONE 'UTC') + interval '6 months')::date,
           false
      FROM public.catalog_verified_destinations d
     WHERE p_item_kind = 'official_link'
       AND d.source_namespace || '/' || d.source_key = ANY (p_item_keys)
       AND d.publication_status = 'published'
    UNION ALL
    SELECT p.id::text,
           p.created_at,
           'revision ' || p.revision,
           LEAST(p.effective_until, ((p.source_checked_at AT TIME ZONE 'UTC') + interval '6 months')::date),
           false
      FROM public.catalog_license_pathway_versions p
     WHERE p_item_kind = 'license_pathway'
       AND p.id::text = ANY (p_item_keys)
       AND p.publication_status = 'published'
    UNION ALL
    SELECT m.id::text,
           m.created_at,
           'revision ' || m.revision,
           LEAST(m.effective_until, ((m.source_checked_at AT TIME ZONE 'UTC') + interval '6 months')::date),
           false
      FROM public.exam_reference_manifest_revisions m
     WHERE p_item_kind = 'exam_reference_manifest'
       AND m.id::text = ANY (p_item_keys)
       AND m.publication_status = 'published'
    UNION ALL
    SELECT r.id::text,
           r.created_at,
           'revision ' || r.revision,
           ((r.created_at AT TIME ZONE 'UTC') + interval '6 months')::date,
           false
      FROM private.readiness_checklist_versions r
     WHERE p_item_kind = 'readiness_checklist'
       AND r.id::text = ANY (p_item_keys)
       AND r.publication_status = 'published'
  ),
  latest AS (
    SELECT DISTINCT ON (c.item_key) c.*
      FROM private.content_checks c
     WHERE c.item_kind = p_item_kind AND c.item_key = ANY (p_item_keys)
     ORDER BY c.item_key, c.checked_at DESC, c.recorded_at DESC
  ),
  merged AS (
    SELECT i.*, l.checked_at, l.checker_kind, l.checker_label, l.method, l.sources, l.result,
           CASE WHEN p_item_kind = 'target_version' THEN i.base_check_by
                ELSE coalesce(l.check_by, i.base_check_by) END AS check_by
      FROM items i
      LEFT JOIN latest l ON l.item_key = i.item_key
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'item_kind', p_item_kind,
           'item_key', m.item_key,
           'status', CASE
               WHEN m.result = 'could_not_confirm' THEN 'could_not_confirm'
               WHEN m.source_changed OR m.check_by <= current_date THEN 'overdue'
               WHEN m.checked_at IS NULL THEN 'not_checked'
               ELSE 'current' END,
           'last_changed_at', m.last_changed_at,
           'source_edition', m.source_edition,
           'check_by', m.check_by,
           'source_changed', m.source_changed,
           'last_check', CASE WHEN m.checked_at IS NULL THEN NULL ELSE jsonb_build_object(
               'checked_at', m.checked_at,
               'checker_kind', m.checker_kind,
               'checker_label', m.checker_label,
               'method', m.method,
               'sources', m.sources,
               'result', m.result) END)
         ORDER BY m.item_key), '[]'::jsonb)
    INTO v_result
    FROM merged m;
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.get_content_freshness(text, text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_content_freshness(text, text[]) TO anon, authenticated;

-- As in 20261213200000, plus readiness checklists.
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
      WHEN 'readiness_checklist' THEN EXISTS (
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

-- The learner read.
CREATE OR REPLACE FUNCTION public.get_readiness_checklists()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('learning.readiness_checklists') THEN
    RETURN '[]'::jsonb;
  END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'id', r.id,
             'key', r.checklist_key,
             'revision', r.revision,
             'title', r.title,
             'summary', r.summary,
             'suggested_for', to_jsonb(r.suggested_for),
             'items', r.items,
             'sources', r.sources)
           ORDER BY r.checklist_key)
      FROM private.readiness_checklist_versions r
     WHERE r.publication_status = 'published'), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_readiness_checklists() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_readiness_checklists() TO anon, authenticated;

-- Publishing (service role, and this migration). Adds each checklist
-- revision that is not stored yet, retires the revision it replaces and
-- records the check. A revision already stored must match the manifest.
CREATE OR REPLACE FUNCTION public.publish_readiness_checklists(p_manifest jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  c jsonb;
  v_check jsonb := p_manifest->'check';
  v_existing private.readiness_checklist_versions%ROWTYPE;
  v_id uuid;
  v_published integer := 0;
  v_unchanged integer := 0;
BEGIN
  IF p_manifest IS NULL OR (p_manifest->>'schema_version') IS DISTINCT FROM '1'
     OR jsonb_typeof(p_manifest->'checklists') IS DISTINCT FROM 'array'
     OR jsonb_typeof(v_check) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Not a readiness checklist manifest' USING ERRCODE = '22023';
  END IF;
  FOR c IN SELECT value FROM jsonb_array_elements(p_manifest->'checklists') LOOP
    SELECT * INTO v_existing FROM private.readiness_checklist_versions r
     WHERE r.checklist_key = c->>'key' AND r.revision = (c->>'revision')::integer;
    IF FOUND THEN
      IF v_existing.title IS DISTINCT FROM c->>'title'
         OR v_existing.items IS DISTINCT FROM c->'items'
         OR v_existing.sources IS DISTINCT FROM c->'sources' THEN
        RAISE EXCEPTION 'Checklist % revision % is already published with different content; publish a new revision',
          c->>'key', c->>'revision' USING ERRCODE = '22023';
      END IF;
      v_unchanged := v_unchanged + 1;
      CONTINUE;
    END IF;
    IF EXISTS (SELECT 1 FROM private.readiness_checklist_versions r
                WHERE r.checklist_key = c->>'key' AND r.revision > (c->>'revision')::integer) THEN
      RAISE EXCEPTION 'Checklist % already has a newer revision', c->>'key' USING ERRCODE = '22023';
    END IF;
    UPDATE private.readiness_checklist_versions
       SET publication_status = 'retired', retired_at = now()
     WHERE checklist_key = c->>'key' AND publication_status = 'published';
    INSERT INTO private.readiness_checklist_versions
      (checklist_key, revision, title, summary, suggested_for, volatility_class, items, sources)
    VALUES (c->>'key', (c->>'revision')::integer, c->>'title', c->>'summary',
            ARRAY(SELECT jsonb_array_elements_text(c->'suggested_for')),
            c->>'volatility_class', c->'items', c->'sources')
    RETURNING id INTO v_id;
    PERFORM public.record_content_check(
      'readiness_checklist', v_id::text,
      v_check->>'checker_kind', v_check->>'checker_label', v_check->>'method',
      c->'sources', 'confirmed', (c->>'check_by')::date,
      ((v_check->>'checked_at')::date)::timestamp AT TIME ZONE 'UTC',
      NULL, NULL, NULL);
    v_published := v_published + 1;
  END LOOP;
  RETURN jsonb_build_object('published', v_published, 'unchanged', v_unchanged);
END;
$$;
REVOKE ALL ON FUNCTION public.publish_readiness_checklists(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_readiness_checklists(jsonb) TO service_role;

-- Revision 1 of the six checklists: content/checklists/readiness_checklists.json
-- (tool/verify_readiness_checklists.py keeps the two identical).
SELECT public.publish_readiness_checklists($manifest$
{
  "schema_version": 1,
  "about": "Readiness checklists (next-steps plan NS-1). Learner-facing text: needs the owner's approval before the switch learning.readiness_checklists is turned on. Published by the migration that calls public.publish_readiness_checklists with this exact JSON; validate with python tool/verify_readiness_checklists.py.",
  "check": {
    "checked_at": "2026-12-08",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each item compared with the official page it cites on 2026-12-08; items with no source are general advice and say so."
  },
  "checklists": [
    {
      "key": "starting-a-job",
      "revision": 1,
      "title": "Starting a new job",
      "summary": "What to bring and know before your first day of work.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license",
        "course"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "id-and-work-permission",
          "text": "Bring proof of who you are and that you may work in the US: one document from List A (such as a US passport or a Permanent Resident Card), or one from List B (such as a driver's licence or state ID card) plus one from List C (such as a Social Security card or a certified birth certificate).",
          "why": "Every new employee fills in Form I-9. Your employer has to see the original documents within 3 business days of your first day of paid work.",
          "sources": [
            {
              "title": "USCIS: Form I-9 Acceptable Documents",
              "url": "https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents"
            },
            {
              "title": "USCIS: Completing Section 2 of Form I-9",
              "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-2-employer-review-and-attestation"
            }
          ]
        },
        {
          "id": "form-i9-section-1",
          "text": "Fill in Section 1 of Form I-9 by your first day of paid work.",
          "why": "That is the legal deadline. You can fill it in any time after you accept the job offer.",
          "sources": [
            {
              "title": "USCIS: Completing Section 1 of Form I-9",
              "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-1-employee-information-and-attestation"
            }
          ]
        },
        {
          "id": "hours-14-15",
          "text": "If you are 14 or 15: no more than 3 hours on a school day or 18 hours in a school week, and only between 7 a.m. and 7 p.m. (until 9 p.m. from 1 June to Labor Day).",
          "why": "These are the federal limits for workers aged 14 and 15.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor YouthRules: ages 14 and 15",
              "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-14-15"
            }
          ]
        },
        {
          "id": "jobs-16-17",
          "text": "If you are 16 or 17: you can work any hours, but not in jobs the government lists as hazardous, such as driving for work, using a forklift, roofing or using a power-driven meat slicer.",
          "why": "Hazardous jobs are off-limits until 18.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor YouthRules: ages 16 and 17",
              "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-16-17"
            },
            {
              "title": "U.S. Department of Labor: jobs off-limits for workers under 18",
              "url": "https://www.dol.gov/agencies/whd/child-labor/what-jobs-are-off-limits"
            }
          ]
        },
        {
          "id": "state-youth-rules",
          "text": "Check your state's rules for workers under 18 as well.",
          "why": "Where a state's rule is stricter than the federal rule, the state rule applies.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor: state child labor standards",
              "url": "https://www.dol.gov/agencies/whd/state/child-labor"
            }
          ]
        },
        {
          "id": "licence-if-needed",
          "text": "If the job needs a state licence, make sure you have it before you start.",
          "why": "Some jobs, such as nursing or real estate, need a licence. If your goal has a licence checklist, it lists the steps.",
          "sources": [
            {
              "title": "CareerOneStop License Finder",
              "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "USCIS: Form I-9 Acceptable Documents",
          "url": "https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents"
        },
        {
          "title": "USCIS: Completing Section 2 of Form I-9",
          "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-2-employer-review-and-attestation"
        },
        {
          "title": "USCIS: Completing Section 1 of Form I-9",
          "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-1-employee-information-and-attestation"
        },
        {
          "title": "U.S. Department of Labor YouthRules: ages 14 and 15",
          "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-14-15"
        },
        {
          "title": "U.S. Department of Labor YouthRules: ages 16 and 17",
          "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-16-17"
        },
        {
          "title": "U.S. Department of Labor: jobs off-limits for workers under 18",
          "url": "https://www.dol.gov/agencies/whd/child-labor/what-jobs-are-off-limits"
        },
        {
          "title": "U.S. Department of Labor: state child labor standards",
          "url": "https://www.dol.gov/agencies/whd/state/child-labor"
        },
        {
          "title": "CareerOneStop License Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
        }
      ]
    },
    {
      "key": "applying-for-a-job",
      "revision": 1,
      "title": "Applying for a job",
      "summary": "What to have ready before you apply.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license",
        "course"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "resume",
          "text": "A résumé with your contact details, experience, education and skills. Read it through for spelling mistakes before you send it.",
          "why": "In a study, recruiters were less likely to invite someone to interview when their résumé had spelling mistakes.",
          "sources": [
            {
              "title": "Sterkens et al. 2023, PLOS ONE: spelling errors in resumes",
              "url": "https://doi.org/10.1371/journal.pone.0283280"
            }
          ]
        },
        {
          "id": "save-posting",
          "text": "Save a copy of the job posting.",
          "why": "Postings are often taken down. You will want it again to prepare for the interview."
        },
        {
          "id": "meet-requirements",
          "text": "For each requirement the posting marks as required, make sure your résumé says plainly how you meet it.",
          "why": "Many employers use software that filters applications on their stated requirements before a person reads them.",
          "sources": [
            {
              "title": "Harvard Business School Working Knowledge: Hidden Workers (2021)",
              "url": "https://hbswk.hbs.edu/item/how-to-tap-the-talent-automated-hr-platforms-miss"
            }
          ]
        },
        {
          "id": "references",
          "text": "Ask two or three people whether they are happy to be a reference before you give their names.",
          "why": "A reference who expects the call gives a better answer."
        },
        {
          "id": "background-checks",
          "text": "Know your rights on background checks: an employer needs your written permission first, and if a report is used against you, you get a copy of it.",
          "why": "This is federal law (the Fair Credit Reporting Act).",
          "sources": [
            {
              "title": "FTC: Employer Background Checks and Your Rights",
              "url": "https://consumer.ftc.gov/articles/employer-background-checks-and-your-rights"
            }
          ]
        },
        {
          "id": "scams",
          "text": "Never pay to get a job, and never send money back from a cheque an employer sent you.",
          "why": "Honest employers never ask you to pay. These are signs of a scam.",
          "sources": [
            {
              "title": "FTC: Job Scams",
              "url": "https://consumer.ftc.gov/articles/job-scams"
            }
          ]
        },
        {
          "id": "free-help",
          "text": "Free help with résumés, job search and training is available at American Job Centers.",
          "why": "There are about 2,300 of them across the country.",
          "sources": [
            {
              "title": "CareerOneStop American Job Center Finder",
              "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
            }
          ]
        },
        {
          "id": "federal-two-pages",
          "text": "Applying for a federal job on USAJOBS: keep your résumé to two pages or fewer.",
          "why": "Federal agencies only accept résumés of up to two pages.",
          "only_if": "federal_job",
          "sources": [
            {
              "title": "OPM: two-page limit on federal resumes",
              "url": "https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Sterkens et al. 2023, PLOS ONE: spelling errors in resumes",
          "url": "https://doi.org/10.1371/journal.pone.0283280"
        },
        {
          "title": "Harvard Business School Working Knowledge: Hidden Workers (2021)",
          "url": "https://hbswk.hbs.edu/item/how-to-tap-the-talent-automated-hr-platforms-miss"
        },
        {
          "title": "FTC: Employer Background Checks and Your Rights",
          "url": "https://consumer.ftc.gov/articles/employer-background-checks-and-your-rights"
        },
        {
          "title": "FTC: Job Scams",
          "url": "https://consumer.ftc.gov/articles/job-scams"
        },
        {
          "title": "CareerOneStop American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        },
        {
          "title": "OPM: two-page limit on federal resumes",
          "url": "https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length"
        }
      ]
    },
    {
      "key": "applying-to-college",
      "revision": 1,
      "title": "Applying to college (first year)",
      "summary": "What a first-year college application usually asks for.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "transcript",
          "text": "Ask your school counsellor to send your high school transcript.",
          "why": "Counsellors send the school report and transcripts to colleges.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "activities",
          "text": "List your activities and any honours or awards.",
          "why": "The application asks for them.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "testing",
          "text": "Check each college's testing rules: some want SAT or ACT scores, and many are test-optional.",
          "why": "Every college sets its own testing requirements.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "recommendations",
          "text": "Check how many recommendations each college wants, and ask the people writing them early.",
          "why": "Every college chooses its own recommendation requirements.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "essays",
          "text": "Check whether each college wants a personal essay or extra short answers.",
          "why": "The essay can be optional or required, depending on the college.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "parent-information",
          "text": "Have your parent's or guardian's information ready.",
          "why": "The application asks for it.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "deadlines",
          "text": "Write down each college's application deadline.",
          "why": "Each college sets its own dates."
        },
        {
          "id": "fafsa",
          "text": "Fill in the FAFSA to apply for financial aid (there is a separate checklist for it).",
          "why": "Colleges and states use the FAFSA to award their own aid, not just federal aid.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Common App: first-year students",
          "url": "https://www.commonapp.org/apply/first-year-students"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ]
    },
    {
      "key": "fafsa",
      "revision": 1,
      "title": "The FAFSA (federal student aid)",
      "summary": "Applying for federal student aid for the 2027–28 school year.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-09-30",
      "items": [
        {
          "id": "account",
          "text": "Create a StudentAid.gov account. A parent or spouse who has to add information needs their own account.",
          "why": "You need an account to start, see or submit the form.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "keep-login-private",
          "text": "Never share your account login with anyone, including people who offer to help.",
          "why": "Only you and your family should fill in your FAFSA.",
          "sources": [
            {
              "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
              "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
            }
          ]
        },
        {
          "id": "free-and-official",
          "text": "Use only the official .gov website. The FAFSA is free: a site that asks you to pay is the wrong site.",
          "why": "There is no fee to fill in the FAFSA.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "right-year",
          "text": "For school between 1 July 2027 and 30 June 2028, fill in the 2027–28 form. It asks for 2025 tax information.",
          "why": "Each year's form covers one school year.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "tax-consent",
          "text": "Everyone who adds information to the form must agree to bring in their federal tax information from the IRS.",
          "why": "Without that agreement, the student cannot get federal student aid.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "documents-nearby",
          "text": "Keep these nearby in case the form asks: tax returns, records of child support received, current bank balances, and the value of any investments, business or farm.",
          "why": "Most people can bring their tax information straight in, but the form tells you when it needs a document. Keep your records; don't mail them.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "list-schools",
          "text": "Add every school you are applying to (up to 20 on the online form).",
          "why": "The schools you add receive your FAFSA information and use it to work out your aid.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "deadlines",
          "text": "Note the deadlines. The federal deadline for 2027–28 is 30 June 2028, but states and schools set earlier ones. Florida's is 15 May 2027 (date processed). Some aid runs out, so apply early.",
          "why": "Missing a state or school deadline can mean missing aid.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ]
        },
        {
          "id": "check-email",
          "text": "Check your email, including the spam folder, for messages from the U.S. Department of Education or your school.",
          "why": "That is how they tell you what happens next.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: Filling Out the FAFSA Form",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
        },
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ]
    },
    {
      "key": "applying-for-a-scholarship",
      "revision": 1,
      "title": "Applying for a scholarship",
      "summary": "What to check before and while you apply.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "read-who-can-apply",
          "text": "Save the scholarship's official page and read who can apply.",
          "why": "Every scholarship sets its own rules."
        },
        {
          "id": "deadline",
          "text": "Write down the deadline, and check the sponsor's own page again just before you apply.",
          "why": "Details can change."
        },
        {
          "id": "fafsa-first",
          "text": "Fill in the FAFSA first.",
          "why": "States and colleges use FAFSA information to award their own grants and scholarships.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ]
        },
        {
          "id": "gather-materials",
          "text": "Gather what it asks for. Often that is an essay, one or two recommendations and a transcript.",
          "why": "Asking early gives the people writing recommendations time."
        },
        {
          "id": "never-pay",
          "text": "Never pay to apply. No one can guarantee you a scholarship.",
          "why": "These are the warning signs of a scam.",
          "sources": [
            {
              "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
              "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
            }
          ]
        },
        {
          "id": "free-finders",
          "text": "Search for free: the CareerOneStop Scholarship Finder, and your school's financial aid office.",
          "why": "Both are free to use.",
          "sources": [
            {
              "title": "CareerOneStop Scholarship Finder",
              "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "CareerOneStop Scholarship Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
        }
      ]
    },
    {
      "key": "training-or-apprenticeship",
      "revision": 1,
      "title": "Starting a training program or apprenticeship",
      "summary": "Finding a program and checking you can start.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "find-programs",
          "text": "Find registered apprenticeships near you on the Apprenticeship Finder.",
          "why": "It lists programs by job and place.",
          "sources": [
            {
              "title": "Apprenticeship.gov: Apprenticeship Finder",
              "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
            }
          ]
        },
        {
          "id": "minimum-age",
          "text": "Check the age limit. Registered apprenticeships can start at 16, and a sponsor can set a higher minimum.",
          "why": "Federal rules set 16 as the lowest starting age.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        },
        {
          "id": "entry-requirements",
          "text": "Read the program's entry requirements.",
          "why": "Each sponsor sets its own minimum qualifications.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        },
        {
          "id": "help-paying",
          "text": "Ask your nearest American Job Center about training and help paying for it.",
          "why": "They help people find training and answer employment questions.",
          "sources": [
            {
              "title": "CareerOneStop American Job Center Finder",
              "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
            }
          ]
        },
        {
          "id": "keep-agreement",
          "text": "If you are accepted, keep a copy of the written apprenticeship agreement you sign.",
          "why": "Every registered apprentice works under a written agreement.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Apprenticeship Finder",
          "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
        },
        {
          "title": "29 CFR 29.5: Standards of apprenticeship",
          "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
        },
        {
          "title": "CareerOneStop American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        }
      ]
    }
  ]
}
$manifest$::jsonb);
