-- Typical pay and job openings from BLS (GJ-4,
-- docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md Part 4).
--
-- 1. Switch content.pay_and_demand, seeded OFF. While it is off the learner
--    read returns nothing and reads no table.
-- 2. private.labor_data_releases: one row per imported BLS release, one
--    published per dataset:
--      * bls_oews_wages: the yearly Occupational Employment and Wage
--        Statistics release (national median annual wage per detailed SOC
--        occupation), imported by tool/catalog_bls_pay.py from the reviewed
--        data/pay/ file;
--      * bls_ep_projections: the 2025-35 Employment Projections already
--        stored privately in public.catalog_official_demand_observations
--        (migration 20261012000001). Publishing it lets the read show one
--        occupation's projected openings a year. The observations table
--        stays private: nothing lists, sorts or ranks jobs by it.
--    BLS data is a federal work in the public domain; the app cites BLS.
-- 3. private.bls_wage_medians: the medians of a wage release. A job BLS
--    reports only inside a group of related jobs carries the group's code.
-- 4. public.pay_import_wage_release and public.pay_publish_projections_release
--    (service role): import and publish in one call each, replace the older
--    release and record an automatic check whose check-by date is the day
--    the next yearly release is due (the freshness plan's yearly data class).
-- 5. public.get_pay_and_demand(codes): the learner read (anon and signed
--    in), at most 50 SOC or O*NET-SOC codes. Pay is left out for anyone whose
--    stated age makes them under 18 (goal-journey decision 6); projected
--    openings stay.
-- 6. Freshness: a new item kind 'labor_data_release' (key = release id). The
--    functions below are the versions of 20261213320000 with that kind added
--    and nothing else changed.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('content.pay_and_demand', 'Typical pay and job openings (BLS)', 'Content',
   'release', false, 'experimental', false,
   'Typical pay (national median annual wage, for adults only) and projected job openings a year from the U.S. Bureau of Labor Statistics on job pages and cards, each with its source, year and check date. Never ranked or sorted by pay. Off: the read returns nothing and the pages are as before')
ON CONFLICT (feature_key) DO NOTHING;

CREATE TABLE private.labor_data_releases (
  id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  dataset text NOT NULL CHECK (dataset IN ('bls_oews_wages', 'bls_ep_projections')),
  label text NOT NULL CHECK (char_length(label) BETWEEN 3 AND 60),
  reference_year integer CHECK (reference_year BETWEEN 2020 AND 2100),
  released_on date NOT NULL,
  check_by date NOT NULL,
  source_url text NOT NULL CHECK (source_url ~ '^https://www\.bls\.gov/[^[:space:]]+$' AND char_length(source_url) <= 300),
  data_sha256 text CHECK (data_sha256 ~ '^[0-9a-f]{64}$'),
  source_release text,
  status text NOT NULL DEFAULT 'staging' CHECK (status IN ('staging', 'published')),
  occupations integer CHECK (occupations >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  CHECK ((status = 'published') = (published_at IS NOT NULL)),
  CHECK (check_by > released_on),
  CHECK ((dataset = 'bls_oews_wages' AND data_sha256 IS NOT NULL AND reference_year IS NOT NULL
          AND source_release IS NULL)
      OR (dataset = 'bls_ep_projections' AND source_release IS NOT NULL))
);
CREATE UNIQUE INDEX labor_data_releases_one_published
  ON private.labor_data_releases (dataset) WHERE status = 'published';

CREATE TABLE private.bls_wage_medians (
  release_id integer NOT NULL REFERENCES private.labor_data_releases (id) ON DELETE CASCADE,
  soc_code text NOT NULL CHECK (soc_code ~ '^[0-9]{2}-[0-9]{4}$'),
  annual_median integer NOT NULL CHECK (annual_median BETWEEN 10000 AND 2000000),
  group_code text CHECK (group_code ~ '^[0-9]{2}-[0-9]{3}0$'),
  PRIMARY KEY (release_id, soc_code)
);

ALTER TABLE private.labor_data_releases ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.bls_wage_medians ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.labor_data_releases, private.bls_wage_medians FROM PUBLIC, anon, authenticated;

-- Freshness item kind.
ALTER TABLE private.content_checks DROP CONSTRAINT IF EXISTS content_checks_item_kind_check;
ALTER TABLE private.content_checks ADD CONSTRAINT content_checks_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'readiness_checklist',
         'scorecard_release', 'pathway_section', 'labor_data_release'));
ALTER TABLE private.curriculum_refresh_items DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_kind_check;
ALTER TABLE private.curriculum_refresh_items ADD CONSTRAINT curriculum_refresh_items_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release', 'pathway_section', 'labor_data_release'));
ALTER TABLE private.content_freshness_reports DROP CONSTRAINT IF EXISTS content_freshness_reports_item_kind_check;
ALTER TABLE private.content_freshness_reports ADD CONSTRAINT content_freshness_reports_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release', 'pathway_section', 'labor_data_release'));

-- As in 20261213320000, plus published BLS pay and projections releases
-- (the monthly check tries each release's BLS page).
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
    UNION ALL
    SELECT 'scorecard_release',
           s.id::text,
           left('College Scorecard: ' || s.release_label, 300),
           s.field_of_study_url,
           ((s.published_at AT TIME ZONE 'UTC') + interval '6 months')::date
      FROM private.scorecard_releases s
     WHERE s.status = 'published'
    UNION ALL
    SELECT 'pathway_section',
           d.id::text,
           left('Next steps: ' || d.title || ' (revision ' || d.revision || ')', 300),
           d.sources->0->>'url',
           ((d.created_at AT TIME ZONE 'UTC') + interval '6 months')::date
      FROM private.pathway_directory_versions d
     WHERE d.publication_status = 'published'
    UNION ALL
    SELECT 'labor_data_release',
           l.id::text,
           left(CASE l.dataset WHEN 'bls_oews_wages' THEN 'BLS typical pay: '
                               ELSE 'BLS job openings projections: ' END || l.label, 300),
           l.source_url,
           l.check_by
      FROM private.labor_data_releases l
     WHERE l.status = 'published'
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

-- As in 20261213320000, plus BLS pay and projections releases.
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
  ELSIF p_item_kind = 'scorecard_release' THEN
    IF NOT EXISTS (SELECT 1 FROM private.scorecard_releases s WHERE s.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown College Scorecard release' USING ERRCODE = '22023';
    END IF;
  ELSIF p_item_kind = 'pathway_section' THEN
    IF NOT EXISTS (SELECT 1 FROM private.pathway_directory_versions d WHERE d.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown pathway directory section' USING ERRCODE = '22023';
    END IF;
  ELSIF p_item_kind = 'labor_data_release' THEN
    IF NOT EXISTS (SELECT 1 FROM private.labor_data_releases l WHERE l.id::text = p_item_key) THEN
      RAISE EXCEPTION 'Unknown BLS release' USING ERRCODE = '22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;

  -- Links, pathways, exam rule lists, checklists, Scorecard releases and
  -- directory sections: six months unless told otherwise. BLS releases pass
  -- the date of the next yearly release.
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

-- As in 20261213320000, plus BLS pay and projections releases.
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
                            'readiness_checklist', 'scorecard_release', 'pathway_section',
                            'labor_data_release') THEN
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
    UNION ALL
    SELECT s.id::text,
           s.published_at,
           s.release_label,
           ((s.published_at AT TIME ZONE 'UTC') + interval '6 months')::date,
           false
      FROM private.scorecard_releases s
     WHERE p_item_kind = 'scorecard_release'
       AND s.id::text = ANY (p_item_keys)
       AND s.status = 'published'
    UNION ALL
    SELECT d.id::text,
           d.created_at,
           'revision ' || d.revision,
           ((d.created_at AT TIME ZONE 'UTC') + interval '6 months')::date,
           false
      FROM private.pathway_directory_versions d
     WHERE p_item_kind = 'pathway_section'
       AND d.id::text = ANY (p_item_keys)
       AND d.publication_status = 'published'
    UNION ALL
    SELECT l.id::text,
           l.published_at,
           l.label,
           l.check_by,
           false
      FROM private.labor_data_releases l
     WHERE p_item_kind = 'labor_data_release'
       AND l.id::text = ANY (p_item_keys)
       AND l.status = 'published'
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

-- As in 20261213320000, plus BLS pay and projections releases.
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
      WHEN 'scorecard_release' THEN EXISTS (
        SELECT 1 FROM private.content_review_targets() r
         WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key)
      WHEN 'pathway_section' THEN EXISTS (
        SELECT 1 FROM private.content_review_targets() r
         WHERE r.item_kind = p_item_kind AND r.item_key = p_item_key)
      WHEN 'labor_data_release' THEN EXISTS (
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

-- Import a wage release (service role): the release and every median in one
-- call. The same reviewed file already published: nothing to do. The older
-- release is deleted, its open review items closed, and the import is
-- recorded as an automatic check due when the next yearly release is.
CREATE FUNCTION public.pay_import_wage_release(p_release jsonb, p_rows jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_id integer;
  v_label text := btrim(coalesce(p_release->>'reference_period', ''));
  v_year integer := (p_release->>'reference_year')::integer;
  v_released date := (p_release->>'released_on')::date;
  v_check_by date := (p_release->>'check_by')::date;
  v_url text := p_release->>'source_url';
  v_sha text := p_release->>'data_sha256';
  v_count integer;
  v_check jsonb;
BEGIN
  IF jsonb_typeof(p_release) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'The release must be an object' USING ERRCODE = '22023';
  END IF;
  SELECT l.id INTO v_id FROM private.labor_data_releases l
   WHERE l.dataset = 'bls_oews_wages' AND l.status = 'published' AND l.data_sha256 = v_sha;
  IF FOUND THEN
    RETURN jsonb_build_object('status', 'already_published', 'release_id', v_id);
  END IF;
  IF v_released IS NULL OR v_released > current_date THEN
    RAISE EXCEPTION 'A release date cannot be in the future' USING ERRCODE = '22023';
  END IF;
  IF v_check_by IS NULL OR v_check_by <= current_date THEN
    RAISE EXCEPTION 'The next release is already due: import that one' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_rows) IS DISTINCT FROM 'array' OR jsonb_array_length(p_rows) NOT BETWEEN 1 AND 2000 THEN
    RAISE EXCEPTION 'Rows must be an array of 1 to 2000' USING ERRCODE = '22023';
  END IF;

  DELETE FROM private.labor_data_releases WHERE dataset = 'bls_oews_wages' AND status = 'staging';
  INSERT INTO private.labor_data_releases
    (dataset, label, reference_year, released_on, check_by, source_url, data_sha256)
  VALUES ('bls_oews_wages', v_label, v_year, v_released, v_check_by, v_url, v_sha)
  RETURNING id INTO v_id;
  INSERT INTO private.bls_wage_medians (release_id, soc_code, annual_median, group_code)
  SELECT v_id, x.soc_code, x.annual_median, x.group_code
    FROM jsonb_to_recordset(p_rows) AS x(soc_code text, annual_median integer, group_code text);
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> jsonb_array_length(p_rows) THEN
    RAISE EXCEPTION 'Rows differ: % stored of %', v_count, jsonb_array_length(p_rows) USING ERRCODE = '22023';
  END IF;

  UPDATE private.curriculum_refresh_items r
     SET status = 'resolved',
         resolution_note = left('Replaced by BLS pay ' || v_label, 1000),
         resolved_at = now()
   WHERE r.item_kind = 'labor_data_release' AND r.status = 'open'
     AND r.item_key IN (SELECT l.id::text FROM private.labor_data_releases l
                         WHERE l.dataset = 'bls_oews_wages' AND l.id <> v_id);
  DELETE FROM private.labor_data_releases WHERE dataset = 'bls_oews_wages' AND id <> v_id;
  UPDATE private.labor_data_releases
     SET status = 'published', published_at = now(), occupations = v_count
   WHERE id = v_id;

  v_check := public.record_content_check(
    'labor_data_release', v_id::text, 'automatic', 'BLS pay import',
    'comparison with the BLS Occupational Employment and Wage Statistics release',
    jsonb_build_array(jsonb_build_object(
      'title', 'U.S. Bureau of Labor Statistics, Occupational Employment and Wage Statistics, ' || v_label,
      'url', v_url)),
    'confirmed',
    p_check_by => v_check_by,
    p_note => 'Reviewed data file SHA-256 ' || v_sha);

  RETURN jsonb_build_object('status', 'published', 'release_id', v_id, 'occupations', v_count,
                            'check_by', v_check->'check_by');
END;
$$;
REVOKE ALL ON FUNCTION public.pay_import_wage_release(jsonb, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pay_import_wage_release(jsonb, jsonb) TO service_role;

-- Publish the projections release already imported privately (service
-- role). Its observations stay where they are; this only records the
-- release, its dates and a check, so the read may show one job's figure.
CREATE FUNCTION public.pay_publish_projections_release(
  p_source_release text,
  p_released_on date,
  p_check_by date,
  p_source_url text
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_id integer;
  v_import public.catalog_official_demand_imports%ROWTYPE;
  v_count integer;
  v_check jsonb;
BEGIN
  IF p_source_release IS DISTINCT FROM 'BLS_EMP_2025_2035' THEN
    RAISE EXCEPTION 'Unknown projections release' USING ERRCODE = '22023';
  END IF;
  SELECT l.id INTO v_id FROM private.labor_data_releases l
   WHERE l.dataset = 'bls_ep_projections' AND l.status = 'published'
     AND l.source_release = p_source_release;
  IF FOUND THEN
    RETURN jsonb_build_object('status', 'already_published', 'release_id', v_id);
  END IF;
  SELECT * INTO v_import FROM public.catalog_official_demand_imports i
   WHERE i.source_release = p_source_release;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'The projections are not imported here' USING ERRCODE = '22023';
  END IF;
  SELECT count(*) INTO v_count FROM public.catalog_official_demand_observations o
   WHERE o.source_release = p_source_release AND o.taxonomy_system = 'bls_soc'
     AND o.metric = 'bls_annual_openings_thousands';
  IF v_count = 0 THEN
    RAISE EXCEPTION 'The projections have no rows here' USING ERRCODE = '22023';
  END IF;
  IF p_released_on IS NULL OR p_released_on > current_date THEN
    RAISE EXCEPTION 'A release date cannot be in the future' USING ERRCODE = '22023';
  END IF;
  IF p_check_by IS NULL OR p_check_by <= current_date THEN
    RAISE EXCEPTION 'The next release is already due: import that one' USING ERRCODE = '22023';
  END IF;

  UPDATE private.curriculum_refresh_items r
     SET status = 'resolved',
         resolution_note = left('Replaced by BLS projections ' || p_source_release, 1000),
         resolved_at = now()
   WHERE r.item_kind = 'labor_data_release' AND r.status = 'open'
     AND r.item_key IN (SELECT l.id::text FROM private.labor_data_releases l
                         WHERE l.dataset = 'bls_ep_projections');
  DELETE FROM private.labor_data_releases WHERE dataset = 'bls_ep_projections';
  INSERT INTO private.labor_data_releases
    (dataset, label, released_on, check_by, source_url, source_release, status, occupations, published_at)
  VALUES ('bls_ep_projections', '2025-35', p_released_on, p_check_by, p_source_url, p_source_release,
          'published', v_count, now())
  RETURNING id INTO v_id;

  v_check := public.record_content_check(
    'labor_data_release', v_id::text, 'automatic', 'BLS projections import',
    'comparison with the BLS Employment Projections release',
    jsonb_build_array(jsonb_build_object(
      'title', 'U.S. Bureau of Labor Statistics, Employment Projections, 2025-35',
      'url', p_source_url)),
    'confirmed',
    p_check_by => p_check_by,
    p_note => 'Source workbook SHA-256 ' || v_import.sha256);

  RETURN jsonb_build_object('status', 'published', 'release_id', v_id, 'occupations', v_count,
                            'check_by', v_check->'check_by');
END;
$$;
REVOKE ALL ON FUNCTION public.pay_publish_projections_release(text, date, date, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pay_publish_projections_release(text, date, date, text) TO service_role;

-- The learner read: typical pay and projected openings for up to 50 jobs
-- (SOC 15-1252 or O*NET-SOC 15-1252.00; the O*NET code uses its SOC). Each
-- item says which release it comes from. Nothing is sorted by pay: items
-- come back in code order. Pay is left out for anyone whose stated age makes
-- them under 18.
CREATE FUNCTION public.get_pay_and_demand(p_codes text[])
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hide boolean;
  v_soc text[];
  v_wages private.labor_data_releases%ROWTYPE;
  v_proj private.labor_data_releases%ROWTYPE;
  v_items jsonb;
BEGIN
  IF NOT private.site_feature_enabled('content.pay_and_demand') THEN
    RETURN jsonb_build_object('wages', NULL, 'projections', NULL, 'pay_hidden', false,
                              'items', '[]'::jsonb);
  END IF;
  IF p_codes IS NULL OR cardinality(p_codes) = 0 THEN
    RETURN jsonb_build_object('wages', NULL, 'projections', NULL, 'pay_hidden', false,
                              'items', '[]'::jsonb);
  END IF;
  IF cardinality(p_codes) > 50 THEN
    RAISE EXCEPTION 'At most 50 jobs per call' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(p_codes) AS c
              WHERE c IS NULL OR c !~ '^[0-9]{2}-[0-9]{4}(\.[0-9]{2})?$') THEN
    RAISE EXCEPTION 'unknown_occupation' USING ERRCODE = '22023';
  END IF;
  SELECT array_agg(DISTINCT split_part(c, '.', 1)) INTO v_soc FROM unnest(p_codes) AS c;

  v_hide := v_uid IS NOT NULL AND private.manager_age_band(v_uid) IN ('teen', 'too_young');
  SELECT * INTO v_wages FROM private.labor_data_releases l
   WHERE l.dataset = 'bls_oews_wages' AND l.status = 'published';
  SELECT * INTO v_proj FROM private.labor_data_releases l
   WHERE l.dataset = 'bls_ep_projections' AND l.status = 'published';

  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'code', s.code,
           'annual_median', CASE WHEN v_hide THEN NULL ELSE w.annual_median END,
           'pay_group_code', CASE WHEN v_hide THEN NULL ELSE w.group_code END,
           'openings_thousands', o.metric_value)
           ORDER BY s.code), '[]'::jsonb)
    INTO v_items
    FROM unnest(v_soc) AS s(code)
    LEFT JOIN private.bls_wage_medians w
      ON w.release_id = v_wages.id AND w.soc_code = s.code
    LEFT JOIN public.catalog_official_demand_observations o
      ON v_proj.id IS NOT NULL
     AND o.source_release = v_proj.source_release
     AND o.taxonomy_system = 'bls_soc' AND o.taxonomy_version = 'soc_2018'
     AND o.metric = 'bls_annual_openings_thousands' AND o.dimension = 'all'
     AND o.geography = 'US' AND o.taxonomy_code = s.code
   WHERE (w.soc_code IS NOT NULL AND NOT v_hide) OR o.taxonomy_code IS NOT NULL;

  RETURN jsonb_build_object(
    'wages', CASE WHEN v_wages.id IS NULL OR v_hide THEN NULL ELSE jsonb_build_object(
        'release_id', v_wages.id, 'label', v_wages.label, 'reference_year', v_wages.reference_year,
        'released_on', v_wages.released_on, 'check_by', v_wages.check_by,
        'source_url', v_wages.source_url) END,
    'projections', CASE WHEN v_proj.id IS NULL THEN NULL ELSE jsonb_build_object(
        'release_id', v_proj.id, 'label', v_proj.label,
        'released_on', v_proj.released_on, 'check_by', v_proj.check_by,
        'source_url', v_proj.source_url) END,
    'pay_hidden', v_hide,
    'items', v_items);
END;
$$;
REVOKE ALL ON FUNCTION public.get_pay_and_demand(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pay_and_demand(text[]) TO anon, authenticated;
