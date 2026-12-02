-- MKT-105: public read-only MCP pilot (marketing plan §6.5 A, §14).
--
-- One front door, public.mcp_public_call, for the Edge Function `mcp-public`.
-- It is the server gate: the feature switch `mcp.remote`, the per-caller and
-- shared limits, the usage meter and the published-only reads all live here,
-- so calling the database function directly gains nothing over the endpoint.
--
-- * Switch OFF (the seeded state, unchanged here): every call is refused
--   before anything is read or written.
-- * Reads: published, public, reviewed targets whose published version has a
--   recorded source. Only titles, outline structure and source citations.
--   No learner data, no questions or answers, no `metadata` columns, no
--   internal ids, no drafts.
-- * Writes: counters only (calls per window per hashed caller, calls and
--   bytes per day per tool). No arguments, queries or addresses are stored.
-- * The Edge Function uses the anonymous key. No service-role key is involved.
--
-- Additive only. This migration changes no feature key. `mcp.remote` stays
-- OFF and not release-ready; switching it on needs its own reviewed step.

-- 1. Settings, rate windows and the usage meter ------------------------------

CREATE TABLE private.mcp_public_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  per_caller_minute_limit integer NOT NULL DEFAULT 20
    CHECK (per_caller_minute_limit BETWEEN 1 AND 600),
  per_caller_daily_limit integer NOT NULL DEFAULT 200
    CHECK (per_caller_daily_limit BETWEEN 1 AND 100000),
  shared_daily_limit integer NOT NULL DEFAULT 2000
    CHECK (shared_daily_limit BETWEEN 0 AND 1000000),
  -- Result bytes as counted here. The endpoint sends each result twice (as
  -- text and as structured content), so the network cost is about double.
  shared_daily_bytes bigint NOT NULL DEFAULT 40000000
    CHECK (shared_daily_bytes BETWEEN 0 AND 10000000000),
  -- Rotated every UTC day, so stored caller hashes cannot be linked across
  -- days or reversed to an address without that day's value.
  caller_salt uuid NOT NULL DEFAULT gen_random_uuid(),
  caller_salt_day date NOT NULL DEFAULT ((now() AT TIME ZONE 'UTC')::date),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO private.mcp_public_settings (id) VALUES (true)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE private.mcp_public_rate_windows (
  window_kind text NOT NULL CHECK (window_kind IN ('minute', 'day')),
  window_start timestamptz NOT NULL,
  caller_hash bytea NOT NULL,
  calls integer NOT NULL DEFAULT 0 CHECK (calls >= 0),
  PRIMARY KEY (window_kind, window_start, caller_hash)
);
CREATE INDEX mcp_public_rate_windows_start_idx
  ON private.mcp_public_rate_windows (window_start);

CREATE TABLE private.mcp_public_usage_daily (
  usage_day date NOT NULL,
  tool text NOT NULL
    CHECK (tool IN ('search_catalog', 'get_target_outline', 'get_target_sources', 'unknown')),
  outcome text NOT NULL
    CHECK (outcome IN ('ok', 'not_found', 'invalid_arguments', 'unknown_tool',
                       'rate_limited', 'over_budget', 'internal_error')),
  calls bigint NOT NULL DEFAULT 0 CHECK (calls >= 0),
  bytes_out bigint NOT NULL DEFAULT 0 CHECK (bytes_out >= 0),
  PRIMARY KEY (usage_day, tool, outcome)
);

ALTER TABLE private.mcp_public_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.mcp_public_rate_windows ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.mcp_public_usage_daily ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.mcp_public_settings, private.mcp_public_rate_windows,
  private.mcp_public_usage_daily FROM PUBLIC, anon, authenticated;

-- 2. What may be served --------------------------------------------------------

-- The complete filter: these functions run with owner rights, so row-level
-- security does not apply and nothing else narrows the result.
-- A target is served when it is published, public and official or approved
-- (the same rule as the `targets_read` policy), has a published version, and
-- that version has a recorded web source.
CREATE FUNCTION private.mcp_public_targets()
RETURNS TABLE (
  target_id uuid, slug text, title text, description text, category text,
  issuer text, jurisdiction text, version_id uuid, version_code text,
  valid_from date, valid_until date,
  source_url text, source_title text, source_retrieved_at timestamptz)
LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT lt.id, lt.slug, lt.title, lt.description, lt.target_type,
         coalesce(lt.provider_name, lt.institution_name), lt.jurisdiction,
         tv.id, tv.version_code, tv.valid_from, tv.valid_until,
         CASE WHEN tv.source_url ~* '^https?://' AND length(tv.source_url) <= 500
              THEN tv.source_url END,
         tv.source_title, tv.source_retrieved_at
    FROM public.learning_targets lt
    JOIN LATERAL (
      SELECT v.id, v.version_code, v.valid_from, v.valid_until,
             v.source_url, v.source_title, v.source_retrieved_at
        FROM public.target_versions v
       WHERE v.target_id = lt.id AND v.status = 'published'
       ORDER BY v.created_at DESC, v.id
       LIMIT 1
    ) tv ON true
   WHERE lt.status = 'published'
     AND lt.is_public
     AND (lt.is_official OR lt.review_status = 'approved')
     AND ((tv.source_url ~* '^https?://' AND length(tv.source_url) <= 500)
          OR EXISTS (
            SELECT 1
              FROM public.content_source_mappings m
              JOIN public.content_source_releases r ON r.id = m.source_release_id
             WHERE m.entity_type = 'target_version'
               AND m.entity_id = tv.id
               AND r.source_url ~* '^https?://'
               AND length(r.source_url) <= 500));
$$;

CREATE FUNCTION private.mcp_public_target_header(
  p_slug text, p_title text, p_category text, p_issuer text, p_jurisdiction text,
  p_version_code text, p_valid_from date, p_valid_until date)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT jsonb_strip_nulls(jsonb_build_object(
    'slug', p_slug,
    'title', left(p_title, 200),
    'category', p_category,
    'issuer', left(p_issuer, 160),
    'jurisdiction', left(p_jurisdiction, 80),
    'version', left(p_version_code, 80),
    'valid_from', to_char(p_valid_from, 'YYYY-MM-DD'),
    'valid_until', to_char(p_valid_until, 'YYYY-MM-DD')));
$$;

-- Tool: search_catalog {query?, category?, limit?}. At most 20 targets.
CREATE FUNCTION private.mcp_public_search_catalog(p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  c_invalid constant jsonb := jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  v_query text;
  v_like text;
  v_category text;
  v_limit integer := 10;
  v_rows jsonb;
  v_found integer;
BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_args) k
              WHERE k NOT IN ('query', 'category', 'limit')) THEN
    RETURN c_invalid;
  END IF;
  IF jsonb_typeof(p_args->'query') = 'string' THEN
    v_query := btrim(p_args->>'query');
    IF length(v_query) > 100 THEN RETURN c_invalid; END IF;
  ELSIF coalesce(jsonb_typeof(p_args->'query'), 'null') <> 'null' THEN
    RETURN c_invalid;
  END IF;
  IF jsonb_typeof(p_args->'category') = 'string' THEN
    v_category := p_args->>'category';
    IF v_category !~ '^[a-z_]{1,40}$' THEN RETURN c_invalid; END IF;
  ELSIF coalesce(jsonb_typeof(p_args->'category'), 'null') <> 'null' THEN
    RETURN c_invalid;
  END IF;
  IF jsonb_typeof(p_args->'limit') = 'number' THEN
    IF (p_args->>'limit') !~ '^[0-9]{1,2}$'
       OR (p_args->>'limit')::integer NOT BETWEEN 1 AND 20 THEN
      RETURN c_invalid;
    END IF;
    v_limit := (p_args->>'limit')::integer;
  ELSIF coalesce(jsonb_typeof(p_args->'limit'), 'null') <> 'null' THEN
    RETURN c_invalid;
  END IF;

  -- The query is matched as plain text: wildcard characters are escaped.
  IF coalesce(v_query, '') <> '' THEN
    v_like := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  END IF;

  SELECT count(*)::integer,
         coalesce(jsonb_agg(s.j ORDER BY s.rank, s.title, s.slug)
                    FILTER (WHERE s.n <= v_limit), '[]'::jsonb)
    INTO v_found, v_rows
    FROM (
      SELECT t.slug, t.title,
             CASE WHEN v_like IS NOT NULL AND t.title ILIKE v_like THEN 1 ELSE 2 END AS rank,
             row_number() OVER (
               ORDER BY CASE WHEN v_like IS NOT NULL AND t.title ILIKE v_like THEN 1 ELSE 2 END,
                        t.title, t.slug) AS n,
             private.mcp_public_target_header(t.slug, t.title, t.category, t.issuer,
               t.jurisdiction, t.version_code, t.valid_from, t.valid_until)
             || jsonb_strip_nulls(jsonb_build_object('summary', left(t.description, 300))) AS j
        FROM private.mcp_public_targets() t
       WHERE (v_category IS NULL OR t.category = v_category)
         AND (v_like IS NULL
              OR t.title ILIKE v_like
              OR t.slug ILIKE v_like
              OR coalesce(t.description, '') ILIKE v_like
              OR coalesce(t.issuer, '') ILIKE v_like)
       ORDER BY 3, t.title, t.slug
       LIMIT v_limit + 1
    ) s;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_build_object(
    'targets', v_rows,
    'returned', jsonb_array_length(v_rows),
    'more_available', v_found > v_limit));
END;
$$;

-- Tool: get_target_outline {target_slug}. At most 100 outline entries, in
-- reading order. `n` numbers the entries; `parent` is the `n` of the entry
-- above. No internal ids.
CREATE FUNCTION private.mcp_public_get_target_outline(p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  c_max_nodes constant integer := 100;
  v_slug text;
  v_target record;
  v_total integer;
  v_nodes jsonb;
BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_args) k WHERE k <> 'target_slug')
     OR jsonb_typeof(p_args->'target_slug') IS DISTINCT FROM 'string' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  END IF;
  v_slug := p_args->>'target_slug';
  IF v_slug !~ '^[a-z0-9][a-z0-9_-]{0,119}$' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  END IF;

  SELECT * INTO v_target FROM private.mcp_public_targets() t WHERE t.slug = v_slug;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_found');
  END IF;

  WITH RECURSIVE ordered AS (
    SELECT n.id, n.parent_id, n.node_type, n.code, n.title, n.importance, n.weight,
           row_number() OVER (PARTITION BY n.parent_id
                              ORDER BY n.sort_order, n.code NULLS LAST, n.title, n.id) AS ord
      FROM public.curriculum_nodes n
     WHERE n.target_version_id = v_target.version_id
  ),
  tree AS (
    SELECT o.id, o.parent_id, o.node_type, o.code, o.title, o.importance, o.weight,
           1 AS depth, ARRAY[o.ord] AS path
      FROM ordered o
     WHERE o.parent_id IS NULL
    UNION ALL
    SELECT o.id, o.parent_id, o.node_type, o.code, o.title, o.importance, o.weight,
           t.depth + 1, t.path || o.ord
      FROM ordered o
      JOIN tree t ON o.parent_id = t.id
     WHERE t.depth < 8
  ),
  numbered AS (
    SELECT t.*, row_number() OVER (ORDER BY t.path) AS n FROM tree t
  )
  SELECT count(*)::integer,
         coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'n', x.n,
             'parent', p.n,
             'depth', x.depth,
             'type', left(x.node_type, 24),
             'code', left(x.code, 24),
             'title', left(x.title, 160),
             'importance', x.importance,
             'weight', x.weight,
             'citation', (
               SELECT left(m.citation_location, 160)
                 FROM public.content_source_mappings m
                WHERE m.entity_type = 'curriculum_node'
                  AND m.entity_id = x.id
                  AND m.citation_location IS NOT NULL
                ORDER BY (m.relationship = 'official_blueprint') DESC, m.created_at, m.id
                LIMIT 1)
           )) ORDER BY x.n) FILTER (WHERE x.n <= c_max_nodes), '[]'::jsonb)
    INTO v_total, v_nodes
    FROM numbered x
    LEFT JOIN numbered p ON p.id = x.parent_id;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_build_object(
    'target', private.mcp_public_target_header(v_target.slug, v_target.title,
      v_target.category, v_target.issuer, v_target.jurisdiction, v_target.version_code,
      v_target.valid_from, v_target.valid_until),
    'outline', v_nodes,
    'total_entries', v_total,
    'truncated', v_total > c_max_nodes));
END;
$$;

-- Tool: get_target_sources {target_slug}. The recorded sources for a target's
-- published version and its outline. At most 20.
CREATE FUNCTION private.mcp_public_get_target_sources(p_args jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  v_slug text;
  v_target record;
  v_sources jsonb;
  v_version_source jsonb;
BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_object_keys(p_args) k WHERE k <> 'target_slug')
     OR jsonb_typeof(p_args->'target_slug') IS DISTINCT FROM 'string' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  END IF;
  v_slug := p_args->>'target_slug';
  IF v_slug !~ '^[a-z0-9][a-z0-9_-]{0,119}$' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_arguments');
  END IF;

  SELECT * INTO v_target FROM private.mcp_public_targets() t WHERE t.slug = v_slug;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_found');
  END IF;

  SELECT coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'publisher', left(s.publisher, 160),
             'title', left(s.title, 200),
             'version', left(s.version, 80),
             'url', s.source_url,
             'license', left(s.license, 200),
             'retrieved_on', to_char(s.retrieved_at AT TIME ZONE 'UTC', 'YYYY-MM-DD'),
             'relationship', s.relationship,
             'applies_to', CASE s.scope_rank WHEN 1 THEN 'target' ELSE 'outline' END
           )) ORDER BY s.scope_rank, s.publisher, s.title, s.version), '[]'::jsonb)
    INTO v_sources
    FROM (
      SELECT *
        FROM (
          SELECT DISTINCT ON (r.id)
                 r.publisher, r.title, r.version, r.source_url, r.license, r.retrieved_at,
                 m.relationship,
                 CASE m.entity_type WHEN 'target_version' THEN 1 ELSE 2 END AS scope_rank
            FROM public.content_source_mappings m
            JOIN public.content_source_releases r ON r.id = m.source_release_id
           WHERE r.source_url ~* '^https?://'
             AND length(r.source_url) <= 500
             AND ((m.entity_type = 'target_version' AND m.entity_id = v_target.version_id)
                  OR (m.entity_type = 'curriculum_node' AND m.entity_id IN (
                        SELECT n.id FROM public.curriculum_nodes n
                         WHERE n.target_version_id = v_target.version_id)))
           ORDER BY r.id, CASE m.entity_type WHEN 'target_version' THEN 1 ELSE 2 END,
                    (m.relationship = 'official_blueprint') DESC
        ) d
       ORDER BY d.scope_rank, d.publisher, d.title, d.version
       LIMIT 20
    ) s;

  IF v_target.source_url IS NOT NULL THEN
    v_version_source := jsonb_strip_nulls(jsonb_build_object(
      'title', left(v_target.source_title, 200),
      'url', v_target.source_url,
      'retrieved_on', to_char(v_target.source_retrieved_at AT TIME ZONE 'UTC', 'YYYY-MM-DD')));
  END IF;

  RETURN jsonb_build_object('ok', true, 'result', jsonb_strip_nulls(jsonb_build_object(
    'target', private.mcp_public_target_header(v_target.slug, v_target.title,
      v_target.category, v_target.issuer, v_target.jurisdiction, v_target.version_code,
      v_target.valid_from, v_target.valid_until),
    'version_source', v_version_source,
    'sources', v_sources)));
END;
$$;

REVOKE ALL ON FUNCTION private.mcp_public_targets(),
  private.mcp_public_target_header(text, text, text, text, text, text, date, date),
  private.mcp_public_search_catalog(jsonb),
  private.mcp_public_get_target_outline(jsonb),
  private.mcp_public_get_target_sources(jsonb)
  FROM PUBLIC, anon, authenticated;

-- 3. The front door ------------------------------------------------------------

-- p_caller is the SHA-256 (hex) the Edge Function makes from the caller's
-- network address; only a salted hash of it is stored. A caller who invents
-- caller values gets nothing extra: the same public data, under the shared
-- daily ceiling.
--
-- Returns {"ok": true, "result": {...}} or {"ok": false, "code": "..."} with
-- code feature_off | invalid_caller | over_budget | rate_limited
-- (+ retry_after_seconds) | unknown_tool | invalid_arguments | not_found |
-- internal_error. It never raises and never returns database error text.
CREATE FUNCTION public.mcp_public_call(
  p_caller text, p_tool text, p_arguments jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := now();
  v_day date := (v_now AT TIME ZONE 'UTC')::date;
  v_day_start timestamptz := (v_day::timestamp AT TIME ZONE 'UTC');
  v_minute timestamptz := date_trunc('minute', v_now);
  v_settings private.mcp_public_settings;
  v_hash bytea;
  v_calls integer;
  v_shared_calls bigint;
  v_shared_bytes bigint;
  v_tool text := 'unknown';
  v_args jsonb := coalesce(p_arguments, '{}'::jsonb);
  v_out jsonb;
  v_outcome text;
BEGIN
  -- Gate first: while OFF nothing below runs, so nothing is read or written.
  IF NOT private.site_feature_enabled('mcp.remote') THEN
    RETURN jsonb_build_object('ok', false, 'code', 'feature_off');
  END IF;
  IF p_caller IS NULL OR p_caller !~ '^[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_caller');
  END IF;
  IF p_tool IN ('search_catalog', 'get_target_outline', 'get_target_sources') THEN
    v_tool := p_tool;
  END IF;

  -- One admission at a time, so concurrent calls cannot overshoot a limit.
  SELECT * INTO v_settings FROM private.mcp_public_settings WHERE id FOR UPDATE;
  IF v_settings.caller_salt_day <> v_day THEN
    UPDATE private.mcp_public_settings
       SET caller_salt = gen_random_uuid(), caller_salt_day = v_day, updated_at = v_now
     WHERE id
     RETURNING * INTO v_settings;
  END IF;
  DELETE FROM private.mcp_public_rate_windows w
   WHERE w.window_start < v_now - interval '2 days';

  SELECT coalesce(sum(u.calls), 0), coalesce(sum(u.bytes_out), 0)
    INTO v_shared_calls, v_shared_bytes
    FROM private.mcp_public_usage_daily u
   WHERE u.usage_day = v_day
     AND u.outcome NOT IN ('rate_limited', 'over_budget');

  IF v_shared_calls >= v_settings.shared_daily_limit
     OR v_shared_bytes >= v_settings.shared_daily_bytes THEN
    v_out := jsonb_build_object('ok', false, 'code', 'over_budget',
      'retry_after_seconds',
      ceil(extract(epoch FROM (v_day_start + interval '1 day' - v_now)))::integer);
  ELSE
    v_hash := sha256(convert_to(v_settings.caller_salt::text || ':' || p_caller, 'UTF8'));

    INSERT INTO private.mcp_public_rate_windows AS w (window_kind, window_start, caller_hash, calls)
    VALUES ('minute', v_minute, v_hash, 1)
    ON CONFLICT (window_kind, window_start, caller_hash)
      DO UPDATE SET calls = w.calls + 1
    RETURNING w.calls INTO v_calls;
    IF v_calls > v_settings.per_caller_minute_limit THEN
      v_out := jsonb_build_object('ok', false, 'code', 'rate_limited',
        'retry_after_seconds',
        greatest(1, ceil(extract(epoch FROM (v_minute + interval '1 minute' - v_now)))::integer));
    ELSE
      INSERT INTO private.mcp_public_rate_windows AS w (window_kind, window_start, caller_hash, calls)
      VALUES ('day', v_day_start, v_hash, 1)
      ON CONFLICT (window_kind, window_start, caller_hash)
        DO UPDATE SET calls = w.calls + 1
      RETURNING w.calls INTO v_calls;
      IF v_calls > v_settings.per_caller_daily_limit THEN
        v_out := jsonb_build_object('ok', false, 'code', 'rate_limited',
          'retry_after_seconds',
          ceil(extract(epoch FROM (v_day_start + interval '1 day' - v_now)))::integer);
      END IF;
    END IF;
  END IF;

  IF v_out IS NULL THEN
    IF v_tool = 'unknown' THEN
      v_out := jsonb_build_object('ok', false, 'code', 'unknown_tool');
    ELSIF jsonb_typeof(v_args) <> 'object' OR octet_length(v_args::text) > 2000 THEN
      v_out := jsonb_build_object('ok', false, 'code', 'invalid_arguments');
    ELSE
      BEGIN
        v_out := CASE v_tool
          WHEN 'search_catalog' THEN private.mcp_public_search_catalog(v_args)
          WHEN 'get_target_outline' THEN private.mcp_public_get_target_outline(v_args)
          ELSE private.mcp_public_get_target_sources(v_args)
        END;
      EXCEPTION WHEN OTHERS THEN
        -- Nothing about the failure leaves the database.
        v_out := jsonb_build_object('ok', false, 'code', 'internal_error');
      END;
    END IF;
  END IF;

  v_outcome := CASE WHEN (v_out->>'ok')::boolean THEN 'ok' ELSE v_out->>'code' END;
  INSERT INTO private.mcp_public_usage_daily AS u (usage_day, tool, outcome, calls, bytes_out)
  VALUES (v_day, v_tool, v_outcome, 1, octet_length(v_out::text))
  ON CONFLICT (usage_day, tool, outcome)
    DO UPDATE SET calls = u.calls + 1, bytes_out = u.bytes_out + EXCLUDED.bytes_out;

  RETURN v_out;
END;
$$;

-- The Edge Function calls as `anon`. Signed-in sessions have no use for it.
REVOKE ALL ON FUNCTION public.mcp_public_call(text, text, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mcp_public_call(text, text, jsonb) TO anon, service_role;

COMMENT ON FUNCTION public.mcp_public_call(text, text, jsonb) IS
  'MKT-105 public read-only MCP pilot. Refuses every call while mcp.remote is OFF; '
  'per-caller and shared daily limits; serves only published, source-backed catalog metadata.';
