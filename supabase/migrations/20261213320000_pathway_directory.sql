-- Pathway directory (plan LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md
-- §4.3-§4.5, steps NS-6 and NS-7): short, checked facts with official links,
-- grouped in sections by topic (paying for school, training and
-- apprenticeships, licences) and region ('US' or a state; Florida first,
-- owner decision 4 as recommended).
--
-- 1. Switch content.pathway_directory, seeded OFF. While it is off the
--    learner read returns an empty list.
-- 2. private.pathway_directory_versions: versioned sections from
--    content/pathways/pathway_directory.json. Content only: nothing personal
--    is stored. Published rows are never edited; a new revision retires the
--    old one.
-- 3. public.get_pathway_directory(topic): the learner read (anon and signed
--    in), published sections only, behind the switch.
-- 4. public.publish_pathway_directory(manifest) (service role, and the
--    migrations): adds new revisions, retires the ones they replace and
--    records each check.
-- 5. Freshness: a new item kind 'pathway_section' (key = version id). The
--    functions below are the versions of 20261213310000 with that kind added
--    and nothing else changed.
-- 6. Publishes revision 1: federal aid, Florida aid, where to look, and the
--    FTC scam rules.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('content.pathway_directory', 'Paying for school, training and licences', 'Content',
   'release', false, 'experimental', false,
   'Checked facts with official links: federal and state student aid with the FTC scam rules, and (NS-7) training, apprenticeships and licences. Each section has a freshness label and the report button. Off: the server read returns nothing and the Next steps entries are hidden')
ON CONFLICT (feature_key) DO NOTHING;

-- Entries: 1-30 objects {id, title, text, link?}.
CREATE FUNCTION private.pathway_directory_entries_valid(p_entries jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  e jsonb;
  v_ids text[] := ARRAY[]::text[];
BEGIN
  IF p_entries IS NULL OR jsonb_typeof(p_entries) <> 'array' THEN
    RETURN false;
  END IF;
  IF jsonb_array_length(p_entries) NOT BETWEEN 1 AND 30 THEN
    RETURN false;
  END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(p_entries) LOOP
    IF jsonb_typeof(e) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k WHERE k NOT IN ('id', 'title', 'text', 'link')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'id') IS DISTINCT FROM 'string'
       OR (e->>'id') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       OR char_length(e->>'id') > 60
       OR (e->>'id') = ANY (v_ids) THEN
      RETURN false;
    END IF;
    v_ids := v_ids || (e->>'id');
    IF jsonb_typeof(e->'title') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'title')) NOT BETWEEN 3 AND 120 THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'text') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'text')) NOT BETWEEN 3 AND 600 THEN
      RETURN false;
    END IF;
    IF e ? 'link' AND NOT private.content_check_sources_valid(jsonb_build_array(e->'link')) THEN
      RETURN false;
    END IF;
    IF e ? 'link' AND NOT (e->'link') ? 'url' THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.pathway_directory_entries_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE TABLE private.pathway_directory_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  section_key text NOT NULL CHECK (section_key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' AND char_length(section_key) <= 60),
  revision integer NOT NULL CHECK (revision >= 1),
  position integer NOT NULL CHECK (position >= 0),
  topic text NOT NULL CHECK (topic IN ('paying', 'training', 'licences')),
  region text NOT NULL CHECK (region ~ '^[A-Z]{2}$'),
  title text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 3 AND 120),
  summary text NOT NULL CHECK (char_length(btrim(summary)) BETWEEN 3 AND 300),
  volatility_class text NOT NULL CHECK (volatility_class IN ('V1', 'V3')),
  entries jsonb NOT NULL CHECK (private.pathway_directory_entries_valid(entries)),
  sources jsonb NOT NULL CHECK (private.content_check_sources_valid(sources)),
  publication_status text NOT NULL DEFAULT 'published' CHECK (publication_status IN ('published', 'retired')),
  created_at timestamptz NOT NULL DEFAULT now(),
  retired_at timestamptz,
  UNIQUE (section_key, revision),
  CONSTRAINT pathway_directory_retired_shape CHECK ((publication_status = 'retired') = (retired_at IS NOT NULL))
);
CREATE UNIQUE INDEX pathway_directory_one_published_idx
  ON private.pathway_directory_versions (section_key) WHERE publication_status = 'published';
ALTER TABLE private.pathway_directory_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.pathway_directory_versions FROM PUBLIC, anon, authenticated;

-- A published revision is never edited: the only change allowed is retiring it.
CREATE FUNCTION private.pathway_directory_versions_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Pathway directory revisions are kept; retire them instead' USING ERRCODE = '42501';
  END IF;
  IF OLD.publication_status = 'retired'
     OR NEW.publication_status <> 'retired'
     OR (to_jsonb(NEW) - 'publication_status' - 'retired_at')
        IS DISTINCT FROM (to_jsonb(OLD) - 'publication_status' - 'retired_at') THEN
    RAISE EXCEPTION 'A published directory section can only be retired; publish a new revision to change it'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.pathway_directory_versions_guard() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER pathway_directory_versions_guard
  BEFORE UPDATE OR DELETE ON private.pathway_directory_versions
  FOR EACH ROW EXECUTE FUNCTION private.pathway_directory_versions_guard();

-- Freshness item kind.
ALTER TABLE private.content_checks DROP CONSTRAINT IF EXISTS content_checks_item_kind_check;
ALTER TABLE private.content_checks ADD CONSTRAINT content_checks_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'readiness_checklist',
         'scorecard_release', 'pathway_section'));
ALTER TABLE private.curriculum_refresh_items DROP CONSTRAINT IF EXISTS curriculum_refresh_items_item_kind_check;
ALTER TABLE private.curriculum_refresh_items ADD CONSTRAINT curriculum_refresh_items_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release', 'pathway_section'));
ALTER TABLE private.content_freshness_reports DROP CONSTRAINT IF EXISTS content_freshness_reports_item_kind_check;
ALTER TABLE private.content_freshness_reports ADD CONSTRAINT content_freshness_reports_item_kind_check
  CHECK (item_kind IN ('target_version', 'official_link', 'license_pathway', 'exam_reference_manifest', 'seed_faq', 'readiness_checklist',
         'scorecard_release', 'pathway_section'));

-- As in 20261213310000, plus published pathway directory sections (the
-- monthly check tries each section's first source).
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

-- As in 20261213310000, plus pathway directory sections.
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
  ELSE
    RAISE EXCEPTION 'Unknown item kind' USING ERRCODE = '22023';
  END IF;

  -- Links, pathways, exam rule lists, checklists, Scorecard releases and
  -- directory sections: six months unless told otherwise.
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

-- As in 20261213310000, plus pathway directory sections.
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
                            'readiness_checklist', 'scorecard_release', 'pathway_section') THEN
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

-- As in 20261213310000, plus pathway directory sections.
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

-- The learner read: published sections of one topic (or all), in the
-- manifest's order.
CREATE FUNCTION public.get_pathway_directory(p_topic text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('content.pathway_directory') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF p_topic IS NOT NULL AND p_topic NOT IN ('paying', 'training', 'licences') THEN
    RAISE EXCEPTION 'unknown_topic' USING ERRCODE = '22023';
  END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'id', d.id,
             'key', d.section_key,
             'revision', d.revision,
             'topic', d.topic,
             'region', d.region,
             'title', d.title,
             'summary', d.summary,
             'entries', d.entries,
             'sources', d.sources)
           ORDER BY d.position, d.section_key)
      FROM private.pathway_directory_versions d
     WHERE d.publication_status = 'published'
       AND (p_topic IS NULL OR d.topic = p_topic)), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_pathway_directory(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pathway_directory(text) TO anon, authenticated;

-- Publishing (service role, and the migrations). Adds each section revision
-- that is not stored yet, retires the revision it replaces and records the
-- check. A revision already stored must match the manifest.
CREATE FUNCTION public.publish_pathway_directory(p_manifest jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  s jsonb;
  v_position integer := 0;
  v_check jsonb := p_manifest->'check';
  v_existing private.pathway_directory_versions%ROWTYPE;
  v_id uuid;
  v_published integer := 0;
  v_unchanged integer := 0;
BEGIN
  IF p_manifest IS NULL OR (p_manifest->>'schema_version') IS DISTINCT FROM '1'
     OR jsonb_typeof(p_manifest->'sections') IS DISTINCT FROM 'array'
     OR jsonb_typeof(v_check) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Not a pathway directory manifest' USING ERRCODE = '22023';
  END IF;
  FOR s IN SELECT value FROM jsonb_array_elements(p_manifest->'sections') LOOP
    v_position := v_position + 1;
    SELECT * INTO v_existing FROM private.pathway_directory_versions d
     WHERE d.section_key = s->>'key' AND d.revision = (s->>'revision')::integer;
    IF FOUND THEN
      IF v_existing.title IS DISTINCT FROM s->>'title'
         OR v_existing.summary IS DISTINCT FROM s->>'summary'
         OR v_existing.entries IS DISTINCT FROM s->'entries'
         OR v_existing.sources IS DISTINCT FROM s->'sources' THEN
        RAISE EXCEPTION 'Section % revision % is already published with different content; publish a new revision',
          s->>'key', s->>'revision' USING ERRCODE = '22023';
      END IF;
      v_unchanged := v_unchanged + 1;
      CONTINUE;
    END IF;
    IF EXISTS (SELECT 1 FROM private.pathway_directory_versions d
                WHERE d.section_key = s->>'key' AND d.revision > (s->>'revision')::integer) THEN
      RAISE EXCEPTION 'Section % already has a newer revision', s->>'key' USING ERRCODE = '22023';
    END IF;
    UPDATE private.pathway_directory_versions
       SET publication_status = 'retired', retired_at = now()
     WHERE section_key = s->>'key' AND publication_status = 'published';
    INSERT INTO private.pathway_directory_versions
      (section_key, revision, position, topic, region, title, summary, volatility_class, entries, sources)
    VALUES (s->>'key', (s->>'revision')::integer, v_position, s->>'topic', s->>'region', s->>'title',
            s->>'summary', s->>'volatility_class', s->'entries', s->'sources')
    RETURNING id INTO v_id;
    PERFORM public.record_content_check(
      'pathway_section', v_id::text,
      v_check->>'checker_kind', v_check->>'checker_label', v_check->>'method',
      s->'sources', 'confirmed', (s->>'check_by')::date,
      ((v_check->>'checked_at')::date)::timestamp AT TIME ZONE 'UTC',
      NULL, NULL, NULL);
    v_published := v_published + 1;
  END LOOP;
  RETURN jsonb_build_object('published', v_published, 'unchanged', v_unchanged);
END;
$$;
REVOKE ALL ON FUNCTION public.publish_pathway_directory(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_pathway_directory(jsonb) TO service_role;

-- Revision 1 of the directory: content/pathways/pathway_directory.json
-- (tool/verify_content_freshness.py keeps the two identical).
SELECT public.publish_pathway_directory($manifest$
{
  "schema_version": 1,
  "about": "Pathway directory (next steps plan NS-6 and NS-7): short, checked facts with official links. Learner-facing text: needs the owner's approval before the switch content.pathway_directory is turned on. Published by the migration that calls public.publish_pathway_directory with this exact JSON; validate with python tool/verify_content_freshness.py.",
  "check": {
    "checked_at": "2026-12-08",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each entry compared with the official page it links to on 2026-12-08 (studentaid.gov, the Florida Office of Student Financial Assistance fact sheets and handbook, the FTC)."
  },
  "sections": [
    {
      "key": "federal-aid",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Federal student aid",
      "summary": "Grants, work-study and loans from the U.S. Department of Education. One free form, the FAFSA, is how you apply for all of them.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa",
          "title": "The FAFSA",
          "text": "Fill in the Free Application for Federal Student Aid every year you are in school. It is free on the official .gov site. For school between 1 July 2027 and 30 June 2028, use the 2027–28 form. The federal deadline is 30 June 2028, but states and schools set earlier ones, and some aid runs out, so apply early.",
          "link": {"title": "StudentAid.gov: Filling Out the FAFSA Form", "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"}
        },
        {
          "id": "pell-grant",
          "title": "Pell Grant",
          "text": "Money for undergraduates with exceptional financial need that usually does not have to be paid back. The most for 2026–27 is $7,395; your amount depends on your FAFSA, your school's cost and whether you study full-time. Some short job-training programs can qualify too: ask the school.",
          "link": {"title": "StudentAid.gov: Federal Pell Grants", "url": "https://studentaid.gov/understand-aid/types/grants/pell"}
        },
        {
          "id": "fseog",
          "title": "Supplemental grant (FSEOG)",
          "text": "Some schools also give $100 to $4,000 a year to undergraduates with the most need. Not every school takes part, and each school's money runs out, so apply early.",
          "link": {"title": "StudentAid.gov: FSEOG", "url": "https://studentaid.gov/understand-aid/types/grants/fseog"}
        },
        {
          "id": "work-study",
          "title": "Work-study",
          "text": "Part-time jobs on or off campus for students with financial need, paying at least the federal minimum wage. Ask your school's financial aid office whether it takes part.",
          "link": {"title": "StudentAid.gov: Work-Study Jobs", "url": "https://studentaid.gov/understand-aid/types/work-study"}
        },
        {
          "id": "direct-loans",
          "title": "Federal student loans",
          "text": "Loans have to be paid back. Subsidized loans are for undergraduates with financial need, and the government pays the interest while you are in school at least half-time. Unsubsidized loans do not need financial need, and interest adds up from the start. Your school decides how much you can borrow, within federal limits.",
          "link": {"title": "StudentAid.gov: Subsidized and Unsubsidized Loans", "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"}
        },
        {
          "id": "plus-loans",
          "title": "PLUS loans",
          "text": "Parents of dependent undergraduates can borrow a Parent PLUS loan after a credit check. Since 1 July 2026, graduate students borrowing for a new program can no longer get a Grad PLUS loan, and new borrowing limits apply.",
          "link": {"title": "StudentAid.gov: PLUS Loans", "url": "https://studentaid.gov/understand-aid/types/loans/plus"}
        }
      ],
      "sources": [
        {"title": "StudentAid.gov: Filling Out the FAFSA Form", "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"},
        {"title": "StudentAid.gov: FAFSA Application Deadlines", "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"},
        {"title": "StudentAid.gov: Federal Pell Grants", "url": "https://studentaid.gov/understand-aid/types/grants/pell"},
        {"title": "StudentAid.gov: FSEOG", "url": "https://studentaid.gov/understand-aid/types/grants/fseog"},
        {"title": "StudentAid.gov: Work-Study Jobs", "url": "https://studentaid.gov/understand-aid/types/work-study"},
        {"title": "StudentAid.gov: Subsidized and Unsubsidized Loans", "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"},
        {"title": "StudentAid.gov: PLUS Loans", "url": "https://studentaid.gov/understand-aid/types/loans/plus"}
      ]
    },
    {
      "key": "florida-aid",
      "revision": 1,
      "topic": "paying",
      "region": "FL",
      "title": "Florida aid",
      "summary": "Florida's own scholarships and grants, run by the Office of Student Financial Assistance.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-fafsa-deadline",
          "title": "Florida's FAFSA deadline",
          "text": "For 2027–28 aid, Florida's FAFSA deadline is 15 May 2027 (the date your form is processed). Your school may set an earlier one.",
          "link": {"title": "StudentAid.gov: FAFSA Application Deadlines", "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"}
        },
        {
          "id": "ffaa",
          "title": "Florida Financial Aid Application (FFAA)",
          "text": "Florida's scholarships use their own form, the FFAA, separate from the FAFSA. High school seniors can file it from 1 October of their senior year.",
          "link": {"title": "Florida OSFA: Florida Student Scholarship and Grant Programs", "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"}
        },
        {
          "id": "bright-futures",
          "title": "Bright Futures",
          "text": "Lottery-funded scholarships for Florida high school graduates, based on grades, test scores and 100 hours of volunteer service or paid work. 2027 graduates must file the FFAA between 1 October 2026 and 31 August 2027, or they cannot get the scholarship.",
          "link": {"title": "Florida OSFA: Bright Futures Scholarship Program", "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"}
        },
        {
          "id": "fsag",
          "title": "Florida Student Assistance Grant (FSAG)",
          "text": "A grant for Florida residents in an undergraduate degree program who have substantial financial need. You apply through the FAFSA; each school sets its own deadline and amount, so ask its financial aid office.",
          "link": {"title": "Florida OSFA: FSAG fact sheet", "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"}
        }
      ],
      "sources": [
        {"title": "StudentAid.gov: FAFSA Application Deadlines", "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"},
        {"title": "Florida OSFA: Florida Student Scholarship and Grant Programs", "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"},
        {"title": "Florida OSFA: 2027-28 FFAA Reference Guide", "url": "https://www.floridastudentfinancialaidsg.org/PDF/FFAA%20Guide.pdf"},
        {"title": "Florida OSFA: Bright Futures Student Handbook, Chapter 1 (2026-27)", "url": "https://www.floridastudentfinancialaidsg.org/PDF/BFHandbookChapter1.pdf"},
        {"title": "Florida OSFA: Bright Futures Scholarship Program", "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"},
        {"title": "Florida OSFA: FSAG fact sheet (2026-27)", "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"}
      ]
    },
    {
      "key": "aid-finders",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Where to look for more",
      "summary": "Free places to find more money for school. LearningApp does not list private scholarships or say who qualifies.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "school-aid-office",
          "title": "Your school's financial aid office",
          "text": "The office at the school you plan to attend decides most of your aid, knows its own scholarships and deadlines, and helps for free."
        },
        {
          "id": "scholarship-finder",
          "title": "CareerOneStop Scholarship Finder",
          "text": "A free scholarship search from CareerOneStop, sponsored by the U.S. Department of Labor. Check each scholarship's rules on the sponsor's own site.",
          "link": {"title": "CareerOneStop: Scholarship Finder", "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"}
        },
        {
          "id": "state-aid-agency",
          "title": "Florida's student aid office",
          "text": "The Office of Student Financial Assistance runs Florida's scholarships and grants and answers questions about them.",
          "link": {"title": "Florida OSFA: Florida Student Scholarship and Grant Programs", "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"}
        }
      ],
      "sources": [
        {"title": "CareerOneStop: Scholarship Finder", "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"},
        {"title": "Florida OSFA: Florida Student Scholarship and Grant Programs", "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"}
      ]
    },
    {
      "key": "aid-scam-rules",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Spot a scholarship or aid scam",
      "summary": "Rules from the Federal Trade Commission. They apply to every offer, however official it looks.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "never-pay",
          "title": "Never pay to apply",
          "text": "Never pay to apply for a scholarship, and never pay anyone to fill in or send your FAFSA. A \"processing fee\" or \"redemption fee\" means walk away."
        },
        {
          "id": "keep-login",
          "title": "Keep your login to yourself",
          "text": "Never share your StudentAid.gov username and password (your FSA ID) with anyone, including companies or consultants. Only you and your family fill in your FAFSA."
        },
        {
          "id": "warning-words",
          "title": "Warning words",
          "text": "It is a scam if they say the scholarship is guaranteed or your money back, that you can't get this information anywhere else, that they need your card or bank number to hold it, or that you are a finalist in a contest you never entered."
        },
        {
          "id": "seminars",
          "title": "Seminars and pressure",
          "text": "Don't pay at a seminar or under pressure. Look the company up with the words \"complaint\" and \"scam\" first, and ask a school counselor or financial aid office, who help for free."
        },
        {
          "id": "report",
          "title": "Report it",
          "text": "Report a scam to the FTC at ReportFraud.ftc.gov.",
          "link": {"title": "FTC: ReportFraud.ftc.gov", "url": "https://reportfraud.ftc.gov/"}
        }
      ],
      "sources": [
        {"title": "FTC: How To Avoid Scholarship and Financial Aid Scams", "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"},
        {"title": "FTC: ReportFraud.ftc.gov", "url": "https://reportfraud.ftc.gov/"}
      ]
    }
  ]
}
$manifest$::jsonb);
