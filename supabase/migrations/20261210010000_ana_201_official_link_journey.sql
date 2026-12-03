-- ANA-201: official links shown, opened, and what people did here afterwards.
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-201. Definitions:
-- docs/analytics/ANA_201_OFFICIAL_LINK_JOURNEY.md.
--
-- 1. One new event, external_resource_shown: an official link from our own
--    catalog was on the screen. Same two fixed values as opening one.
-- 2. The Usage report gains the journey: shown, opened, came back, studied.
--    Everything after "opened" comes from records that already exist. Nothing
--    is known, or guessed, about what happens on the other site.
-- 3. The Usage report says where the links come from and when we checked them.
-- 4. The notice says so, so its version changes (owner approved, 2026-12-03).
--    analytics.invalidate_old_product_policy() then withdraws every earlier
--    consent and deletes events collected under the old notice. On 2026-12-03
--    production had no consent and no event.
--
-- The list here and lib/services/analytics/product_event.dart must match;
-- test/services/product_event_contract_test.dart compares the two.

ALTER TABLE analytics.product_events
  DROP CONSTRAINT product_events_event_name_check,
  ADD CONSTRAINT product_events_event_name_check CHECK (event_name = ANY (ARRAY[
    'app_session_started', 'surface_viewed', 'goal_selected',
    'resource_search_submitted', 'resource_opened', 'external_resource_shown',
    'external_resource_clicked', 'lesson_engaged', 'feature_error_observed']));

CREATE OR REPLACE FUNCTION analytics.product_event_value_allowed(
  p_event text, p_key text, p_value text
) RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $function$
  SELECT CASE p_event || '.' || p_key
    WHEN 'app_session_started.surface' THEN
      p_value = ANY (ARRAY['learn', 'library', 'progress'])
    WHEN 'surface_viewed.surface' THEN
      p_value = ANY (ARRAY['learn', 'library', 'progress'])
    WHEN 'resource_search_submitted.source_type' THEN
      p_value = ANY (ARRAY['library', 'library_goal'])
    WHEN 'resource_search_submitted.result_band' THEN
      p_value = ANY (ARRAY['none', 'few', 'many'])
    WHEN 'resource_opened.resource_id' THEN
      p_value ~ '^[a-zA-Z0-9_.:-]{1,64}$'
    WHEN 'resource_opened.resource_type' THEN
      p_value = ANY (ARRAY['objective'])
    WHEN 'resource_opened.source_tier' THEN
      p_value = ANY (ARRAY['companion_gap'])
    WHEN 'external_resource_shown.resource_id' THEN
      p_value ~ '^[a-zA-Z0-9_.:-]{1,64}$'
    WHEN 'external_resource_shown.provider_category' THEN
      p_value = ANY (ARRAY['issuer', 'regulator', 'preparation', 'exam_reference'])
    WHEN 'external_resource_clicked.resource_id' THEN
      p_value ~ '^[a-zA-Z0-9_.:-]{1,64}$'
    WHEN 'external_resource_clicked.provider_category' THEN
      p_value = ANY (ARRAY['issuer', 'regulator', 'preparation', 'exam_reference'])
    WHEN 'lesson_engaged.resource_id' THEN
      p_value ~ '^[a-zA-Z0-9_.:-]{1,64}$'
    WHEN 'lesson_engaged.mode' THEN
      p_value = ANY (ARRAY['open'])
    WHEN 'feature_error_observed.error_category' THEN
      p_value = ANY (ARRAY['offline', 'timeout', 'denied', 'not_found', 'server', 'unknown'])
    WHEN 'feature_error_observed.feature' THEN
      p_value = ANY (ARRAY['library_search', 'library_catalog', 'goal', 'lesson', 'progress'])
    ELSE false
  END;
$function$;

CREATE OR REPLACE FUNCTION public.record_product_events(p_events jsonb[])
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_eligible boolean;
  v_consent boolean;
  v_item jsonb;
  v_props jsonb;
  v_name text;
  v_id uuid;
  v_session uuid;
  v_occurred timestamptz;
  v_digest text;
  v_existing text;
  v_inserted uuid;
  v_result jsonb := '[]'::jsonb;
  v_status text;
  v_count integer := 0;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated user required' USING ERRCODE = '42501';
  END IF;
  SELECT (u.is_anonymous IS FALSE
          AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true')
    INTO v_eligible FROM auth.users u WHERE u.id = v_user;
  IF v_eligible IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Product analytics account not eligible'
      USING ERRCODE = '42501';
  END IF;
  -- Lock consent row until the transaction finishes. A concurrent withdrawal
  -- must then delete prior events AFTER this batch, never before it.
  SELECT consented INTO v_consent
    FROM analytics.product_consents
    WHERE user_id = v_user FOR SHARE;
  IF v_consent IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Product analytics consent required'
      USING ERRCODE = '42501';
  END IF;
  IF p_events IS NULL OR cardinality(p_events) < 1
     OR cardinality(p_events) > 25 THEN
    RAISE EXCEPTION 'Product event batch must contain 1 to 25 items'
      USING ERRCODE = '22023';
  END IF;
  IF (SELECT count(*) FROM analytics.product_events
      WHERE user_id = v_user AND received_at >= now() - interval '1 minute')
      + cardinality(p_events) > 60 THEN
    RAISE EXCEPTION 'Product event rate limit exceeded'
      USING ERRCODE = '22023';
  END IF;
  FOREACH v_item IN ARRAY p_events LOOP
    IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
       OR octet_length(v_item::text) > 2048
       OR (SELECT count(*) FROM jsonb_object_keys(v_item)) <> 6
       OR EXISTS (
         SELECT 1 FROM jsonb_object_keys(v_item) AS k(key)
         WHERE k.key <> ALL(ARRAY[
           'event_id','session_id','event_name','schema_version',
           'occurred_at_client','properties'])
       ) THEN
      RAISE EXCEPTION 'Invalid product event envelope'
        USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(v_item->'event_id') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_item->'session_id') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_item->'event_name') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_item->'occurred_at_client') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_item->'schema_version') IS DISTINCT FROM 'number'
       OR v_item->>'schema_version' <> '1' THEN
      RAISE EXCEPTION 'Invalid product event field types or version'
        USING ERRCODE = '22023';
    END IF;
    BEGIN
      v_id := (v_item->>'event_id')::uuid;
      v_session := (v_item->>'session_id')::uuid;
      v_occurred := (v_item->>'occurred_at_client')::timestamptz;
    EXCEPTION WHEN invalid_text_representation OR datetime_field_overflow THEN
      RAISE EXCEPTION 'Invalid event UUID or timestamp' USING ERRCODE = '22023';
    END;
    IF v_occurred < now() - interval '7 days'
       OR v_occurred > now() + interval '5 minutes' THEN
      RAISE EXCEPTION 'Event timestamp outside permitted window'
        USING ERRCODE = '22023';
    END IF;
    v_name := v_item->>'event_name';
    v_props := v_item->'properties';
    -- Every key is listed for its event, and every listed key but the in-app
    -- resource ids takes a value from a fixed list.
    IF jsonb_typeof(v_props) IS DISTINCT FROM 'object'
       OR octet_length(v_props::text) > 512
       OR (SELECT count(*) FROM jsonb_object_keys(v_props)) > 5
       OR EXISTS (
         SELECT 1 FROM jsonb_each(v_props) AS p(key, value)
         WHERE jsonb_typeof(p.value) IS DISTINCT FROM 'string'
           OR analytics.product_event_value_allowed(
                v_name, p.key, v_props->>p.key) IS DISTINCT FROM true
       ) THEN
      RAISE EXCEPTION 'Unapproved or unbounded product event properties'
        USING ERRCODE = '22023';
    END IF;
    IF v_name <> ALL (ARRAY[
         'app_session_started', 'surface_viewed', 'resource_search_submitted',
         'resource_opened', 'external_resource_shown', 'external_resource_clicked',
         'lesson_engaged', 'feature_error_observed'])
       OR (v_name IN ('resource_search_submitted', 'external_resource_shown',
                      'external_resource_clicked', 'feature_error_observed')
           AND (SELECT count(*) FROM jsonb_object_keys(v_props)) <> 2) THEN
      RAISE EXCEPTION 'Unapproved or incomplete product event'
        USING ERRCODE = '22023';
    END IF;
    -- "Which official link" is only ever a row of our own catalog. Retired
    -- rows still count: the event may have waited in the outbox for a week.
    IF v_name IN ('external_resource_shown', 'external_resource_clicked') AND NOT (
         (v_props->>'provider_category' = 'exam_reference' AND EXISTS (
           SELECT 1 FROM public.exam_reference_manifest_revisions m
            WHERE m.id::text = v_props->>'resource_id'
              AND m.publication_status IN ('published', 'retired')))
         OR (v_props->>'provider_category' <> 'exam_reference' AND EXISTS (
           SELECT 1 FROM public.catalog_verified_destinations d
            WHERE d.source_namespace || ':' || d.source_key
                  = v_props->>'resource_id'))
       ) THEN
      RAISE EXCEPTION 'Only official catalog links can be recorded'
        USING ERRCODE = '22023';
    END IF;
    v_digest := encode(extensions.digest(v_item::text, 'sha256'), 'hex');
    v_inserted := NULL;
    INSERT INTO analytics.product_events(
      user_id,event_id,session_id,event_name,schema_version,
      occurred_at_client,properties,payload_sha256)
    VALUES (v_user,v_id,v_session,v_name,1,v_occurred,v_props,v_digest)
    ON CONFLICT (user_id,event_id) DO NOTHING
    RETURNING event_id INTO v_inserted;
    IF v_inserted IS NOT NULL THEN
      v_status := 'accepted';
    ELSE
      SELECT payload_sha256 INTO v_existing
        FROM analytics.product_events
        WHERE user_id = v_user AND event_id = v_id;
      v_status := CASE WHEN v_existing = v_digest
        THEN 'duplicate_noop' ELSE 'idempotency_payload_mismatch' END;
    END IF;
    v_result := v_result || jsonb_build_array(jsonb_build_object(
      'event_id',v_id,'status',v_status));
    v_count := v_count + 1;
  END LOOP;
  RETURN jsonb_build_object('status','success',
    'processed_count',v_count,'results',v_result);
END;
$function$;

-- What each kind of official link rests on today: how many of our listings have
-- one, and when we last checked the oldest and the newest. Not about people.
-- A listing is the same unit as an event's resource_id.
CREATE FUNCTION analytics.official_link_sources()
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH listing AS (
    SELECT 'issuer' AS kind, d.source_namespace || ':' || d.source_key AS id,
           d.verified_at AS checked_at
      FROM public.catalog_verified_destinations AS d
     WHERE d.publication_status = 'published'
    UNION ALL
    SELECT 'regulator', p.source_namespace || ':' || p.source_key, p.source_checked_at
      FROM public.catalog_license_pathway_versions AS p
      JOIN public.catalog_verified_destinations AS d
        USING (source_namespace, source_key)
     WHERE p.publication_status = 'published' AND d.publication_status = 'published'
    UNION ALL
    SELECT 'preparation', r.source_namespace || ':' || r.source_key, r.verified_at
      FROM public.catalog_destination_resources AS r
      JOIN public.catalog_verified_destinations AS d
        USING (source_namespace, source_key)
     WHERE r.status = 'published' AND d.publication_status = 'published'
    UNION ALL
    SELECT 'exam_reference', m.id::text, m.source_checked_at
      FROM public.exam_reference_manifest_revisions AS m
     WHERE m.publication_status = 'published'
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'key', k.kind, 'listings', k.n,
           'oldest_check', k.oldest, 'newest_check', k.newest) ORDER BY k.ord)
    FROM (SELECT v.kind, v.ord, count(DISTINCT l.id) AS n,
                 min(l.checked_at) AS oldest, max(l.checked_at) AS newest
            FROM pg_catalog.unnest(ARRAY['issuer', 'regulator', 'preparation',
                   'exam_reference']) WITH ORDINALITY AS v(kind, ord)
            LEFT JOIN listing AS l ON l.kind = v.kind
           GROUP BY v.kind, v.ord) AS k;
$$;
REVOKE ALL ON FUNCTION analytics.official_link_sources()
  FROM PUBLIC, anon, authenticated;

-- The journey, each stage with its own denominator.
--
-- shown    (person, link) pairs on the screen in the period
-- opened   those of them the person then opened
-- later    links opened in the same length of time, ending seven days ago, so
--          that everyone counted has had the full seven days. The person came
--          back if they then started the app again, opened a lesson, or
--          answered a question we scored; the last two are also counted alone
--
-- Opening one link several times in one app run is one opening in `later`.
CREATE FUNCTION analytics.official_link_journey(p_asof timestamptz, p_days integer)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH kinds AS (
    SELECT v.kind, v.ord
      FROM pg_catalog.unnest(ARRAY['issuer', 'regulator', 'preparation',
             'exam_reference']) WITH ORDINALITY AS v(kind, ord)
  ), shown AS (
    SELECT e.user_id, e.properties->>'provider_category' AS kind,
           e.properties->>'resource_id' AS id, min(e.occurred_at_client) AS at
      FROM analytics.product_events AS e
     WHERE e.event_name = 'external_resource_shown'
       AND e.received_at >= p_asof - make_interval(days => p_days)
     GROUP BY 1, 2, 3
  ), pairs AS (
    SELECT s.user_id, s.kind, EXISTS (
             SELECT 1 FROM analytics.product_events AS c
              WHERE c.user_id = s.user_id
                AND c.event_name = 'external_resource_clicked'
                AND c.properties->>'resource_id' = s.id
                AND c.properties->>'provider_category' = s.kind
                AND c.occurred_at_client >= s.at) AS opened
      FROM shown AS s
  ), by_kind AS (
    SELECT k.kind, k.ord,
           count(DISTINCT p.user_id) AS shown_people, count(p.user_id) AS shown_n,
           count(DISTINCT p.user_id) FILTER (WHERE p.opened) AS opened_people,
           count(*) FILTER (WHERE p.opened) AS opened_n
      FROM kinds AS k LEFT JOIN pairs AS p ON p.kind = k.kind
     GROUP BY k.kind, k.ord
  ), totals AS (
    SELECT count(DISTINCT p.user_id) AS shown_people, count(*) AS shown_n,
           count(DISTINCT p.user_id) FILTER (WHERE p.opened) AS opened_people,
           count(*) FILTER (WHERE p.opened) AS opened_n
      FROM pairs AS p
  ), attempts AS (
    SELECT e.user_id, e.session_id, min(e.occurred_at_client) AS at
      FROM analytics.product_events AS e
     WHERE e.event_name = 'external_resource_clicked'
       AND e.received_at >= p_asof - make_interval(days => p_days + 7)
       AND e.received_at < p_asof - interval '7 days'
     GROUP BY e.user_id, e.session_id, e.properties->>'provider_category',
              e.properties->>'resource_id'
  ), after AS (
    SELECT a.user_id,
           EXISTS (SELECT 1 FROM analytics.product_events AS e
                    WHERE e.user_id = a.user_id AND e.session_id <> a.session_id
                      AND e.event_name = 'app_session_started'
                      AND e.occurred_at_client > a.at
                      AND e.occurred_at_client <= a.at + interval '7 days') AS started,
           EXISTS (SELECT 1 FROM analytics.product_events AS e
                    WHERE e.user_id = a.user_id
                      AND e.event_name IN ('lesson_engaged', 'resource_opened')
                      AND e.occurred_at_client > a.at
                      AND e.occurred_at_client <= a.at + interval '7 days') AS lesson,
           EXISTS (SELECT 1 FROM private.item_response_log AS r
                    WHERE r.user_id = a.user_id AND r.responded_at > a.at
                      AND r.responded_at <= a.at + interval '7 days') AS answered
      FROM attempts AS a
  ), later AS (
    SELECT count(DISTINCT f.user_id) AS people, count(*) AS n,
           count(DISTINCT f.user_id) FILTER (
             WHERE f.started OR f.lesson OR f.answered) AS returned_people,
           count(*) FILTER (WHERE f.started OR f.lesson OR f.answered) AS returned_n,
           count(DISTINCT f.user_id) FILTER (WHERE f.lesson) AS lesson_people,
           count(*) FILTER (WHERE f.lesson) AS lesson_n,
           count(DISTINCT f.user_id) FILTER (WHERE f.answered) AS answered_people,
           count(*) FILTER (WHERE f.answered) AS answered_n
      FROM after AS f
  )
  SELECT pg_catalog.jsonb_build_object(
    'shown', pg_catalog.jsonb_build_object(
      'total', analytics.small_group_count(t.shown_people, t.shown_n),
      'parts', (SELECT CASE WHEN bool_or(k.shown_people BETWEEN 1 AND 4) THEN NULL
                  ELSE pg_catalog.jsonb_agg(
                    analytics.small_group_count(k.shown_people, k.shown_n)
                      || pg_catalog.jsonb_build_object('key', k.kind) ORDER BY k.ord) END
                  FROM by_kind AS k)),
    'opened', pg_catalog.jsonb_build_object(
      'total', analytics.small_group_count(t.opened_people, t.opened_n),
      'parts', (SELECT CASE WHEN bool_or(k.opened_people BETWEEN 1 AND 4) THEN NULL
                  ELSE pg_catalog.jsonb_agg(
                    analytics.small_group_count(k.opened_people, k.opened_n)
                      || pg_catalog.jsonb_build_object('key', k.kind) ORDER BY k.ord) END
                  FROM by_kind AS k)),
    -- A share rests on at least 20 people, and never gives away a withheld count.
    'opened_share', CASE WHEN t.shown_people >= 20
                          AND t.opened_people NOT BETWEEN 1 AND 4
      THEN round(t.opened_n::numeric / t.shown_n, 3) END,
    'later', CASE WHEN NOT EXISTS (
        SELECT 1 FROM analytics.product_events AS e
         WHERE e.received_at < p_asof - interval '7 days') THEN NULL
      ELSE pg_catalog.jsonb_build_object(
        'from', p_asof - make_interval(days => p_days + 7),
        'to', p_asof - interval '7 days',
        'opened', analytics.small_group_count(l.people, l.n),
        'returned', analytics.small_group_count(l.returned_people, l.returned_n),
        'returned_share', CASE WHEN l.people >= 20
                                AND l.returned_people NOT BETWEEN 1 AND 4
          THEN round(l.returned_n::numeric / l.n, 3) END,
        'lesson', analytics.small_group_count(l.lesson_people, l.lesson_n),
        'answered', analytics.small_group_count(l.answered_people, l.answered_n)) END)
    FROM totals AS t, later AS l;
$$;
REVOKE ALL ON FUNCTION analytics.official_link_journey(timestamptz, integer)
  FROM PUBLIC, anon, authenticated;

-- Same report (20261205010000), with the journey and where the links come from.
CREATE OR REPLACE FUNCTION public.get_product_analytics_usage(p_days integer DEFAULT 7)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_asof timestamptz := now();
  v_since timestamptz;
  v_people bigint;
  v_events bigint;
  v_status text;
  v_searches jsonb;
  v_no_result numeric;
  v_out jsonb;
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false)
     OR NOT EXISTS (
       SELECT 1 FROM auth.users u WHERE u.id = v_user AND u.is_anonymous IS FALSE
     ) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF p_days IS NULL OR p_days NOT IN (1, 7, 30) THEN
    RAISE EXCEPTION 'Unsupported analytics window' USING ERRCODE = '22023';
  END IF;
  v_since := v_asof - make_interval(days => p_days);
  SELECT count(DISTINCT e.user_id), count(*) INTO v_people, v_events
    FROM analytics.product_events AS e WHERE e.received_at >= v_since;
  v_status := CASE WHEN v_events = 0 THEN 'not_measured'
                   WHEN v_people < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END;

  v_out := pg_catalog.jsonb_build_object(
    'status', v_status, 'window_days', p_days, 'as_of', v_asof,
    'window_start', v_since, 'coverage', 'opted_in_eligible_accounts_only',
    'min_people', 5, 'min_people_for_share', 20,
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'Activation and retention',
        'reason', 'They need a group of people who opted in when they signed up, followed for at least 30 days. There is none yet.'),
      pg_catalog.jsonb_build_object('measure', 'What happens on the other site',
        'reason', 'LearningApp cannot see other sites and does not try to.'),
      pg_catalog.jsonb_build_object('measure', 'Whether an official link helped someone learn',
        'reason', 'Coming back or answering a question after opening a link does not show that the link caused it.')),
    'link_sources', analytics.official_link_sources());
  IF v_status <> 'measured' THEN
    RETURN v_out;
  END IF;

  v_searches := analytics.product_event_breakdown(
    'resource_search_submitted', 'result_band',
    ARRAY['none', 'few', 'many'], v_since);
  -- A share needs the whole breakdown and at least 20 people who searched.
  IF (v_searches->'total'->>'people')::bigint >= 20
     AND jsonb_typeof(v_searches->'parts') = 'array' THEN
    v_no_result := round(
      (v_searches->'parts'->0->>'count')::numeric
        / (v_searches->'total'->>'count')::numeric, 3);
  END IF;

  RETURN v_out || pg_catalog.jsonb_build_object(
    'active_people', v_people,
    'destinations', analytics.product_event_breakdown(
      'surface_viewed', 'surface', ARRAY['learn', 'library', 'progress'], v_since),
    'searches', v_searches,
    'no_result_share', v_no_result,
    'lessons_opened', analytics.product_event_breakdown(
      'lesson_engaged', 'mode', ARRAY['open'], v_since)->'total',
    'gap_lessons_opened', analytics.product_event_breakdown(
      'resource_opened', 'source_tier', ARRAY['companion_gap'], v_since)->'total',
    'official_links', analytics.product_event_breakdown(
      'external_resource_clicked', 'provider_category',
      ARRAY['issuer', 'regulator', 'preparation', 'exam_reference'], v_since),
    'link_journey', analytics.official_link_journey(v_asof, p_days));
END;
$$;

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'basic-2026-12-03',
       policy_approved_at = now(),
       reviewed_by = 'owner (notice wording approved in chat, 2026-12-03)',
       changed_at = now()
 WHERE id = 1
   AND approved_policy_version IS DISTINCT FROM 'basic-2026-12-03';
