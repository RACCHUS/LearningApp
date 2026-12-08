-- Schools & programs from College Scorecard (plan
-- LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md §4.2, step NS-5).
--
-- The US Department of Education's College Scorecard bulk files (a federal
-- work, public domain) are imported by tool/catalog_scorecard.py through the
-- service-role RPCs below: one release at a time, pinned by the SHA-256 of
-- both official zips. Rows stay in private tables. Learners read them only
-- through two switch-gated reads:
--   * get_programs_for_occupation: programs whose field the federal CIP–SOC
--     crosswalk links to a job (the occupation page's "Programs that lead
--     here");
--   * search_programs: the Library's Schools & programs list.
-- Neither ranks; both sort by school name. Suppressed values stay null.
-- Earnings are left out for anyone whose stated age makes them under 18
-- (plan §1 rule 9, goal-journey decision 6).
--
-- Each published release is a freshness item (scorecard_release), checked
-- automatically at import and due again six months after publishing.
--
-- Switch content.schools_and_programs ships OFF.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('content.schools_and_programs', 'Schools & programs (College Scorecard)', 'Content',
   'release', false, 'experimental', false,
   'Schools and programs from the US Department of Education''s College Scorecard: "Programs that lead here" on an occupation page and a Schools & programs list in Library. Cost, completion and, for adults only, earnings. No ranking. Off: the occupation page is as before and the list is hidden')
ON CONFLICT (feature_key) DO NOTHING;

-- One row per imported release. Only one is published at a time; publishing
-- a new one deletes the rest.
CREATE TABLE private.scorecard_releases (
  id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  release_label text NOT NULL CHECK (char_length(release_label) BETWEEN 3 AND 120),
  released_on date NOT NULL,
  institution_url text NOT NULL CHECK (institution_url ~ '^https://ed-public-download\.scorecard\.network/downloads/[A-Za-z0-9_.-]+\.zip$'),
  institution_sha256 text NOT NULL CHECK (institution_sha256 ~ '^[0-9a-f]{64}$'),
  field_of_study_url text NOT NULL CHECK (field_of_study_url ~ '^https://ed-public-download\.scorecard\.network/downloads/[A-Za-z0-9_.-]+\.zip$'),
  field_of_study_sha256 text NOT NULL CHECK (field_of_study_sha256 ~ '^[0-9a-f]{64}$'),
  status text NOT NULL DEFAULT 'staging' CHECK (status IN ('staging', 'published')),
  schools integer,
  programs integer,
  created_at timestamptz NOT NULL DEFAULT now(),
  published_at timestamptz,
  CHECK ((status = 'published') = (published_at IS NOT NULL))
);
CREATE UNIQUE INDEX scorecard_releases_one_published
  ON private.scorecard_releases ((true)) WHERE status = 'published';

-- Operating schools. Money is whole US dollars; rates are 0 to 1.
CREATE TABLE private.scorecard_schools (
  release_id integer NOT NULL REFERENCES private.scorecard_releases (id) ON DELETE CASCADE,
  unitid integer NOT NULL CHECK (unitid > 0),
  name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 200),
  city text CHECK (char_length(city) <= 100),
  state text NOT NULL CHECK (state ~ '^[A-Z]{2}$'),
  website text CHECK (website ~ '^https://[^[:space:]]+$' AND char_length(website) <= 300),
  control smallint CHECK (control IN (1, 2, 3)),
  cost_per_year integer CHECK (cost_per_year >= 0),
  net_price integer,
  completion_rate numeric(5, 4) CHECK (completion_rate BETWEEN 0 AND 1),
  online_only boolean,
  PRIMARY KEY (release_id, unitid)
);
CREATE INDEX scorecard_schools_state ON private.scorecard_schools (release_id, state);

-- Fields of study at the 4-digit CIP level, with Scorecard's titles.
CREATE TABLE private.scorecard_fields (
  release_id integer NOT NULL REFERENCES private.scorecard_releases (id) ON DELETE CASCADE,
  cip4 text NOT NULL CHECK (cip4 ~ '^[0-9]{4}$'),
  title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 200),
  PRIMARY KEY (release_id, cip4)
);

-- A school's program: field × credential level. Only programs with recent
-- completers are imported.
CREATE TABLE private.scorecard_programs (
  release_id integer NOT NULL,
  cip4 text NOT NULL,
  credential_level smallint NOT NULL CHECK (credential_level BETWEEN 1 AND 8),
  unitid integer NOT NULL,
  median_debt integer CHECK (median_debt >= 0),
  earnings_1yr integer CHECK (earnings_1yr >= 0),
  earnings_5yr integer CHECK (earnings_5yr >= 0),
  PRIMARY KEY (release_id, cip4, credential_level, unitid),
  FOREIGN KEY (release_id, unitid) REFERENCES private.scorecard_schools (release_id, unitid) ON DELETE CASCADE,
  FOREIGN KEY (release_id, cip4) REFERENCES private.scorecard_fields (release_id, cip4) ON DELETE CASCADE
);
CREATE INDEX scorecard_programs_school ON private.scorecard_programs (release_id, unitid);

ALTER TABLE private.scorecard_releases ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.scorecard_schools ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.scorecard_fields ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.scorecard_programs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.scorecard_releases, private.scorecard_schools,
              private.scorecard_fields, private.scorecard_programs
  FROM PUBLIC, anon, authenticated;

-- Freshness item kind.
ALTER TABLE private.content_checks DROP CONSTRAINT IF EXISTS content_checks_item_kind_check;
ALTER TABLE private.content_checks ADD CONSTRAINT content_checks_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'readiness_checklist',
         'scorecard_release'));
ALTER TABLE private.curriculum_refresh_items DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_kind_check;
ALTER TABLE private.curriculum_refresh_items ADD CONSTRAINT curriculum_refresh_items_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release'));
ALTER TABLE private.content_freshness_reports DROP CONSTRAINT IF EXISTS content_freshness_reports_item_kind_check;
ALTER TABLE private.content_freshness_reports ADD CONSTRAINT content_freshness_reports_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release'));

-- As in 20261213250000, plus the published College Scorecard release (the
-- monthly check tries the field-of-study download).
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

-- As in 20261213250000, plus College Scorecard releases.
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
  ELSE
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;

  -- Links, pathways, exam rule lists, checklists and Scorecard releases: six
  -- months unless told otherwise.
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

-- As in 20261213250000, plus College Scorecard releases.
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
                            'readiness_checklist', 'scorecard_release') THEN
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

-- As in 20261213250000, plus College Scorecard releases.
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

-- Import, step 1 (service role): start a release. Same two files already
-- published: nothing to do. Any unfinished staging release is dropped.
CREATE FUNCTION public.scorecard_import_begin(
  p_release_label text,
  p_released_on date,
  p_institution_url text,
  p_institution_sha256 text,
  p_field_of_study_url text,
  p_field_of_study_sha256 text
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_id integer;
BEGIN
  SELECT s.id INTO v_id FROM private.scorecard_releases s
   WHERE s.status = 'published'
     AND s.institution_sha256 = p_institution_sha256
     AND s.field_of_study_sha256 = p_field_of_study_sha256;
  IF FOUND THEN
    RETURN jsonb_build_object('status', 'already_published', 'release_id', v_id);
  END IF;
  IF p_released_on IS NULL OR p_released_on > current_date THEN
    RAISE EXCEPTION 'A release date cannot be in the future' USING ERRCODE = '22023';
  END IF;
  DELETE FROM private.scorecard_releases WHERE status = 'staging';
  INSERT INTO private.scorecard_releases
    (release_label, released_on, institution_url, institution_sha256, field_of_study_url, field_of_study_sha256)
  VALUES (btrim(p_release_label), p_released_on, p_institution_url, p_institution_sha256,
          p_field_of_study_url, p_field_of_study_sha256)
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('status', 'staging', 'release_id', v_id);
END;
$$;
REVOKE ALL ON FUNCTION public.scorecard_import_begin(text, date, text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.scorecard_import_begin(text, date, text, text, text, text) TO service_role;

-- Import, step 2 (service role): add up to 10,000 rows of one kind to a
-- staging release. Schools first, then fields, then programs.
CREATE FUNCTION public.scorecard_import_rows(p_release_id integer, p_kind text, p_rows jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_count integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM private.scorecard_releases s
                  WHERE s.id = p_release_id AND s.status = 'staging') THEN
    RAISE EXCEPTION 'Not a staging release' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_rows) IS DISTINCT FROM 'array' OR jsonb_array_length(p_rows) > 10000 THEN
    RAISE EXCEPTION 'Rows must be an array of at most 10000' USING ERRCODE = '22023';
  END IF;
  IF p_kind = 'schools' THEN
    INSERT INTO private.scorecard_schools
      (release_id, unitid, name, city, state, website, control, cost_per_year, net_price,
       completion_rate, online_only)
    SELECT p_release_id, x.unitid, x.name, x.city, x.state, x.website, x.control, x.cost_per_year,
           x.net_price, x.completion_rate, x.online_only
      FROM jsonb_to_recordset(p_rows) AS x(unitid integer, name text, city text, state text,
           website text, control smallint, cost_per_year integer, net_price integer,
           completion_rate numeric, online_only boolean);
  ELSIF p_kind = 'fields' THEN
    INSERT INTO private.scorecard_fields (release_id, cip4, title)
    SELECT p_release_id, x.cip4, x.title
      FROM jsonb_to_recordset(p_rows) AS x(cip4 text, title text);
  ELSIF p_kind = 'programs' THEN
    INSERT INTO private.scorecard_programs
      (release_id, cip4, credential_level, unitid, median_debt, earnings_1yr, earnings_5yr)
    SELECT p_release_id, x.cip4, x.credential_level, x.unitid, x.median_debt, x.earnings_1yr,
           x.earnings_5yr
      FROM jsonb_to_recordset(p_rows) AS x(cip4 text, credential_level smallint, unitid integer,
           median_debt integer, earnings_1yr integer, earnings_5yr integer);
  ELSE
    RAISE EXCEPTION 'Unknown row kind' USING ERRCODE = '22023';
  END IF;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.scorecard_import_rows(integer, text, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.scorecard_import_rows(integer, text, jsonb) TO service_role;

-- Import, step 3 (service role): publish when every row arrived. Older
-- releases are deleted, their open review items closed, and the import is
-- recorded as an automatic check.
CREATE FUNCTION public.scorecard_import_publish(
  p_release_id integer,
  p_schools integer,
  p_fields integer,
  p_programs integer
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_rel private.scorecard_releases%ROWTYPE;
  v_schools integer;
  v_fields integer;
  v_programs integer;
  v_check jsonb;
BEGIN
  SELECT * INTO v_rel FROM private.scorecard_releases s
   WHERE s.id = p_release_id AND s.status = 'staging' FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a staging release' USING ERRCODE = '22023';
  END IF;
  SELECT count(*) INTO v_schools FROM private.scorecard_schools WHERE release_id = p_release_id;
  SELECT count(*) INTO v_fields FROM private.scorecard_fields WHERE release_id = p_release_id;
  SELECT count(*) INTO v_programs FROM private.scorecard_programs WHERE release_id = p_release_id;
  IF v_schools IS DISTINCT FROM p_schools OR v_fields IS DISTINCT FROM p_fields
     OR v_programs IS DISTINCT FROM p_programs OR v_programs = 0 THEN
    RAISE EXCEPTION 'Counts differ: % schools, % fields, % programs', v_schools, v_fields, v_programs
      USING ERRCODE = '22023';
  END IF;

  DELETE FROM private.scorecard_releases WHERE id <> p_release_id;
  UPDATE private.curriculum_refresh_items
     SET status = 'resolved',
         resolution_note = left('Replaced by College Scorecard ' || v_rel.release_label, 1000),
         resolved_at = now()
   WHERE item_kind = 'scorecard_release' AND item_key <> p_release_id::text AND status = 'open';
  UPDATE private.scorecard_releases
     SET status = 'published', published_at = now(), schools = v_schools, programs = v_programs
   WHERE id = p_release_id;

  v_check := public.record_content_check(
    'scorecard_release', p_release_id::text, 'automatic', 'College Scorecard import',
    'comparison with the College Scorecard release',
    jsonb_build_array(
      jsonb_build_object('title', 'College Scorecard, most recent field of study data',
                         'url', v_rel.field_of_study_url),
      jsonb_build_object('title', 'College Scorecard, most recent institution data',
                         'url', v_rel.institution_url)),
    'confirmed',
    p_note => 'SHA-256 field of study ' || v_rel.field_of_study_sha256
              || ', institution ' || v_rel.institution_sha256);

  RETURN jsonb_build_object('status', 'published', 'release_id', p_release_id,
                            'schools', v_schools, 'fields', v_fields, 'programs', v_programs,
                            'check_by', v_check->'check_by');
END;
$$;
REVOKE ALL ON FUNCTION public.scorecard_import_publish(integer, integer, integer, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.scorecard_import_publish(integer, integer, integer, integer) TO service_role;

-- One page of published programs, sorted by school name (never ranked).
-- p_cip4 NULL means any field. Earnings are left out for anyone whose stated
-- age makes them under 18.
CREATE FUNCTION private.scorecard_programs_page(
  p_cip4 text[],
  p_query text,
  p_state text,
  p_credential integer,
  p_limit integer,
  p_offset integer
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_rel private.scorecard_releases%ROWTYPE;
  v_uid uuid := auth.uid();
  v_hide boolean;
  v_q text;
  v_total integer;
  v_rows jsonb;
  v_fields jsonb;
BEGIN
  IF p_state IS NOT NULL AND p_state !~ '^[A-Z]{2}$' THEN
    RAISE EXCEPTION 'unknown_state' USING ERRCODE = '22023';
  END IF;
  IF p_credential IS NOT NULL AND p_credential NOT BETWEEN 1 AND 8 THEN
    RAISE EXCEPTION 'unknown_credential' USING ERRCODE = '22023';
  END IF;
  IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 50 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 10000 THEN
    RAISE EXCEPTION 'bad_page' USING ERRCODE = '22023';
  END IF;
  IF p_query IS NOT NULL THEN
    v_q := btrim(p_query);
    IF char_length(v_q) < 2 OR char_length(v_q) > 80 THEN
      RAISE EXCEPTION 'query_length' USING ERRCODE = '22023';
    END IF;
    v_q := '%' || replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  END IF;

  SELECT * INTO v_rel FROM private.scorecard_releases s WHERE s.status = 'published';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('release', NULL, 'total', 0, 'programs', '[]'::jsonb,
                              'fields', '[]'::jsonb, 'earnings_hidden', false);
  END IF;
  v_hide := v_uid IS NOT NULL AND private.manager_age_band(v_uid) IN ('teen', 'too_young');

  SELECT coalesce(jsonb_agg(jsonb_build_object('cip4', f.cip4, 'title', f.title) ORDER BY f.title), '[]'::jsonb)
    INTO v_fields
    FROM private.scorecard_fields f
   WHERE f.release_id = v_rel.id AND p_cip4 IS NOT NULL AND f.cip4 = ANY (p_cip4);

  WITH schools AS (
    SELECT s.* FROM private.scorecard_schools s
     WHERE s.release_id = v_rel.id AND (p_state IS NULL OR s.state = p_state)
  ),
  named AS (
    SELECT s.unitid FROM schools s WHERE v_q IS NOT NULL AND s.name ILIKE v_q
  ),
  titled AS (
    SELECT f.cip4 FROM private.scorecard_fields f
     WHERE f.release_id = v_rel.id AND v_q IS NOT NULL AND f.title ILIKE v_q
  ),
  hits AS (
    SELECT p.*, s.name, s.city, s.state, s.website, s.control, s.cost_per_year, s.net_price,
           s.completion_rate, s.online_only, f.title,
           count(*) OVER () AS total
      FROM private.scorecard_programs p
      JOIN schools s ON s.unitid = p.unitid
      JOIN private.scorecard_fields f ON f.release_id = p.release_id AND f.cip4 = p.cip4
     WHERE p.release_id = v_rel.id
       AND (p_cip4 IS NULL OR p.cip4 = ANY (p_cip4))
       AND (p_credential IS NULL OR p.credential_level = p_credential)
       AND (v_q IS NULL OR p.unitid IN (SELECT unitid FROM named) OR p.cip4 IN (SELECT cip4 FROM titled))
     ORDER BY s.name, s.city, f.title, p.credential_level, p.unitid
     LIMIT p_limit OFFSET p_offset
  )
  SELECT max(h.total),
         coalesce(jsonb_agg(jsonb_build_object(
           'unitid', h.unitid,
           'school', h.name,
           'city', h.city,
           'state', h.state,
           'website', h.website,
           'control', h.control,
           'cip4', h.cip4,
           'field', h.title,
           'credential_level', h.credential_level,
           'cost_per_year', h.cost_per_year,
           'net_price', h.net_price,
           'completion_rate', h.completion_rate,
           'online_only', h.online_only,
           'median_debt', h.median_debt,
           'earnings_1yr', CASE WHEN v_hide THEN NULL ELSE h.earnings_1yr END,
           'earnings_5yr', CASE WHEN v_hide THEN NULL ELSE h.earnings_5yr END)
           ORDER BY h.name, h.city, h.title, h.credential_level, h.unitid), '[]'::jsonb)
    INTO v_total, v_rows
    FROM hits h;

  -- A page past the end returns no programs and no count; the app pages
  -- only up to the total it was given.
  RETURN jsonb_build_object(
    'release', jsonb_build_object('id', v_rel.id, 'label', v_rel.release_label,
                                  'released_on', v_rel.released_on),
    'total', coalesce(v_total, 0),
    'programs', v_rows,
    'fields', v_fields,
    'earnings_hidden', v_hide);
END;
$$;
REVOKE ALL ON FUNCTION private.scorecard_programs_page(text[], text, text, integer, integer, integer)
  FROM PUBLIC, anon, authenticated;

-- "Programs that lead here": fields the federal CIP–SOC crosswalk links to
-- the occupation (an O*NET code like 29-1141.00 uses its SOC 29-1141).
CREATE FUNCTION public.get_programs_for_occupation(
  p_occupation_code text,
  p_state text DEFAULT NULL,
  p_credential integer DEFAULT NULL,
  p_limit integer DEFAULT 25,
  p_offset integer DEFAULT 0
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_cip4 text[];
BEGIN
  IF NOT private.site_feature_enabled('content.schools_and_programs') THEN
    RETURN jsonb_build_object('release', NULL, 'total', 0, 'programs', '[]'::jsonb,
                              'fields', '[]'::jsonb, 'earnings_hidden', false);
  END IF;
  IF p_occupation_code IS NULL OR p_occupation_code !~ '^[0-9]{2}-[0-9]{4}(\.[0-9]{2})?$' THEN
    RAISE EXCEPTION 'unknown_occupation' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(array_agg(DISTINCT replace(left(n.code, 5), '.', '')), '{}')
    INTO v_cip4
    FROM public.external_classification_occupation_mappings m
    JOIN public.occupation_nodes o ON o.id = m.occupation_id
    JOIN public.external_classification_nodes n ON n.id = m.classification_node_id
   WHERE o.code = split_part(p_occupation_code, '.', 1)
     AND o.taxonomy_system = 'bls_soc'
     AND n.system = 'cip'
     AND n.code ~ '^[0-9]{2}\.[0-9]{4}$'
     AND m.mapping_kind = 'official_qualitative';
  RETURN private.scorecard_programs_page(v_cip4, NULL, p_state, p_credential, p_limit, p_offset);
END;
$$;
REVOKE ALL ON FUNCTION public.get_programs_for_occupation(text, text, integer, integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_programs_for_occupation(text, text, integer, integer, integer) TO anon, authenticated;

-- The Library list: a school or field name, a state, or both.
CREATE FUNCTION public.search_programs(
  p_query text DEFAULT NULL,
  p_state text DEFAULT NULL,
  p_credential integer DEFAULT NULL,
  p_limit integer DEFAULT 25,
  p_offset integer DEFAULT 0
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('content.schools_and_programs') THEN
    RETURN jsonb_build_object('release', NULL, 'total', 0, 'programs', '[]'::jsonb,
                              'fields', '[]'::jsonb, 'earnings_hidden', false);
  END IF;
  IF nullif(btrim(coalesce(p_query, '')), '') IS NULL AND p_state IS NULL THEN
    RAISE EXCEPTION 'narrow_search' USING ERRCODE = '22023';
  END IF;
  RETURN private.scorecard_programs_page(NULL, nullif(btrim(coalesce(p_query, '')), ''),
                                         p_state, p_credential, p_limit, p_offset);
END;
$$;
REVOKE ALL ON FUNCTION public.search_programs(text, text, integer, integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_programs(text, text, integer, integer, integer) TO anon, authenticated;
