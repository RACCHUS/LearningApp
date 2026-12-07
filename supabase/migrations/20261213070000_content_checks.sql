-- Content freshness learners can see, FR-1
-- (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Parts 2-4 and 7).
--
-- 1. private.content_checks: an append-only record of every check of a
--    fact-bearing item. It says when the item was checked, who or what
--    checked it ('ai', 'person' or 'automatic', with a label such as
--    "AI assistant"), the method, the sources it was checked against, the
--    result ('confirmed', 'changed', 'could_not_confirm') and when the next
--    check is due. A check does not have to change anything. No user ids
--    are stored: a person is named by role ("Site owner").
-- 2. public.record_content_check (service role only). For a course version
--    it also moves the review-by date in private.target_version_freshness
--    forward and resolves that version's open review items, so the existing
--    daily job and the owner's review list stay the single source of truth.
-- 3. public.get_content_freshness: the learner read, for anon and signed-in
--    callers, published and publicly visible items only, at most 100 keys.
--    Behind the new switch content.freshness_labels (seeded OFF): while it
--    is off the read returns an empty list and the dates are still recorded.
-- 4. Backfill from what is already stored:
--    * a review-by date for every published course version that has none
--      (production had 20 such versions, including both CLEP courses and
--      every seeded exam and certification, so the daily job never raised
--      them). Exams and certifications are V3; the catalog seeds of
--      2026-09-29 were never checked against a source, so they fall due on
--      2027-01-31 to come up for review soon. Careers, programs and courses
--      are V1. Test targets are left alone.
--    * one check per published official link and licence pathway, from the
--      dates the catalog already records. The project has no human
--      reviewers, so these are recorded as AI checks.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('content.freshness_labels', 'Freshness labels', 'Content', 'release', false, 'experimental', false,
  'Shows learners when a fact was last checked, who or what checked it, what it was checked against and when it is due for a re-check; overdue facts stay visible with a note. Off: checks are still recorded but the learner read returns nothing')
ON CONFLICT (feature_key) DO NOTHING;

-- Sources: 1-10 objects {title, url?}; url must be https.
CREATE OR REPLACE FUNCTION private.content_check_sources_valid(p_sources jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE e jsonb;
BEGIN
  IF p_sources IS NULL OR jsonb_typeof(p_sources) <> 'array' THEN
    RETURN false;
  END IF;
  IF jsonb_array_length(p_sources) NOT BETWEEN 1 AND 10 THEN
    RETURN false;
  END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(p_sources) LOOP
    IF jsonb_typeof(e) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k WHERE k NOT IN ('title', 'url')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'title') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'title')) NOT BETWEEN 2 AND 300 THEN
      RETURN false;
    END IF;
    IF e ? 'url' AND (jsonb_typeof(e->'url') <> 'string'
                      OR char_length(e->>'url') > 2000
                      OR (e->>'url') !~ '^https://[^[:space:]]+$') THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.content_check_sources_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.content_checks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_kind text NOT NULL
    CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest')),
  -- target_version, license_pathway, exam_reference_manifest: the row id;
  -- official_link: '<source_namespace>/<source_key>'.
  item_key text NOT NULL CHECK (char_length(item_key) BETWEEN 1 AND 300),
  checked_at timestamptz NOT NULL,
  checker_kind text NOT NULL CHECK (checker_kind IN ('ai', 'person', 'automatic')),
  checker_label text NOT NULL CHECK (char_length(btrim(checker_label)) BETWEEN 3 AND 120),
  method text NOT NULL CHECK (char_length(btrim(method)) BETWEEN 10 AND 500),
  sources jsonb NOT NULL CHECK (private.content_check_sources_valid(sources)),
  result text NOT NULL CHECK (result IN ('confirmed', 'changed', 'could_not_confirm')),
  check_by date NOT NULL,
  note text CHECK (note IS NULL OR char_length(note) <= 1000),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT content_checks_not_future CHECK (checked_at <= recorded_at + interval '5 minutes'),
  CONSTRAINT content_checks_due_after_check CHECK (check_by > (checked_at AT TIME ZONE 'UTC')::date)
);
CREATE INDEX IF NOT EXISTS content_checks_item_latest_idx
  ON private.content_checks (item_kind, item_key, checked_at DESC, recorded_at DESC);
ALTER TABLE private.content_checks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.content_checks FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.content_checks_append_only()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'Content checks are append-only' USING ERRCODE = '42501';
END;
$$;
REVOKE ALL ON FUNCTION private.content_checks_append_only() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS content_checks_append_only ON private.content_checks;
CREATE TRIGGER content_checks_append_only
  BEFORE UPDATE OR DELETE ON private.content_checks
  FOR EACH ROW EXECUTE FUNCTION private.content_checks_append_only();
DROP TRIGGER IF EXISTS content_checks_no_truncate ON private.content_checks;
CREATE TRIGGER content_checks_no_truncate
  BEFORE TRUNCATE ON private.content_checks
  FOR EACH STATEMENT EXECUTE FUNCTION private.content_checks_append_only();

-- Record one check (service role: review tooling).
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
    IF p_result IN ('confirmed', 'changed') THEN
      UPDATE private.curriculum_refresh_items
        SET status = 'resolved',
            resolution_note = left('Checked on ' || (v_checked AT TIME ZONE 'UTC')::date || ' by '
                                   || btrim(p_checker_label) || ': ' || p_result, 1000),
            resolved_at = now()
        WHERE target_version_id::text = p_item_key AND status = 'open';
      GET DIAGNOSTICS v_resolved = ROW_COUNT;
    END IF;
  END IF;

  RETURN jsonb_build_object('id', v_id, 'item_kind', p_item_kind, 'item_key', p_item_key,
                            'check_by', v_check_by, 'resolved_items', v_resolved);
END;
$$;
REVOKE ALL ON FUNCTION public.record_content_check(text, text, text, text, text, jsonb, text, date, timestamptz, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_content_check(text, text, text, text, text, jsonb, text, date, timestamptz, text, text, text)
  TO service_role;

-- The learner read. Published, publicly visible items only; the note stays
-- private. status: current | overdue | could_not_confirm | not_checked.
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
     OR p_item_kind NOT IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest') THEN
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

-- Backfill 1: review-by dates for published course versions that have none.
INSERT INTO private.target_version_freshness (target_version_id, volatility_class, review_by, source_pin)
SELECT v.id,
       CASE WHEN t.slug IN ('clep-college-algebra', 'clep-introductory-psychology')
                 OR t.slug LIKE 'cert-%' OR t.slug LIKE 'exam-%' THEN 'V3'
            ELSE 'V1' END,
       CASE WHEN t.slug IN ('clep-college-algebra', 'clep-introductory-psychology') THEN DATE '2027-06-30'
            WHEN t.slug LIKE 'cert-%' OR t.slug LIKE 'exam-%' THEN DATE '2027-01-31'
            ELSE private.default_review_by('V1', v.updated_at::date) END,
       NULL
  FROM public.target_versions v
  JOIN public.learning_targets t ON t.id = v.target_id
 WHERE v.status = 'published'
   AND t.slug NOT LIKE 'test-%'
ON CONFLICT (target_version_id) DO NOTHING;

-- Backfill 2: official links, checked when they were added.
INSERT INTO private.content_checks
  (item_kind, item_key, checked_at, checker_kind, checker_label, method, sources, result, check_by, recorded_at)
SELECT 'official_link',
       d.source_namespace || '/' || d.source_key,
       d.verified_at,
       'ai',
       'AI assistant',
       'Issuer name and official link checked when the link was added; requirements were not checked. Backfilled from the catalog record.',
       jsonb_build_array(jsonb_build_object('title', left(d.issuer_name, 300), 'url', d.official_url)),
       'confirmed',
       ((d.verified_at AT TIME ZONE 'UTC') + interval '6 months')::date,
       now()
  FROM public.catalog_verified_destinations d
 WHERE d.publication_status = 'published'
   AND d.verified_at <= now()
   AND NOT EXISTS (SELECT 1 FROM private.content_checks c
                    WHERE c.item_kind = 'official_link'
                      AND c.item_key = d.source_namespace || '/' || d.source_key);

-- Backfill 3: published licence pathway revisions, checked against their
-- official source when the revision was added.
INSERT INTO private.content_checks
  (item_kind, item_key, checked_at, checker_kind, checker_label, method, sources, result, check_by, recorded_at)
SELECT 'license_pathway',
       p.id::text,
       p.source_checked_at,
       'ai',
       'AI assistant',
       'Selected steps checked against the official source when this revision was added. Backfilled from the catalog record.',
       jsonb_build_array(jsonb_build_object('title', left(p.title, 300), 'url', p.source_url)),
       'confirmed',
       GREATEST(
         LEAST(p.effective_until, ((p.source_checked_at AT TIME ZONE 'UTC') + interval '6 months')::date),
         ((p.source_checked_at AT TIME ZONE 'UTC') + interval '1 day')::date),
       now()
  FROM public.catalog_license_pathway_versions p
 WHERE p.publication_status = 'published'
   AND p.source_checked_at <= now()
   AND NOT EXISTS (SELECT 1 FROM private.content_checks c
                    WHERE c.item_kind = 'license_pathway' AND c.item_key = p.id::text);
