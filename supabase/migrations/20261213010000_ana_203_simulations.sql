-- ANA-203: simulations started, and how they ended.
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-203. Definitions:
-- docs/analytics/ANA_203_SIMULATIONS.md.
--
-- 1. Two new events. They carry which simulation, and completed, left or
--    failed. No score, no choice, nothing typed, and no way to send one.
-- 2. They go where every product event goes. Nothing that decides mastery,
--    readiness or a review date reads analytics.product_events.
-- 3. The Usage report gains a simulations section.
-- 4. The notice says so, so its version changes.
--    analytics.invalidate_old_product_policy() then withdraws every earlier
--    consent and deletes events collected under the old notice.
--
-- The list here and lib/services/analytics/product_event.dart must match;
-- test/services/product_event_contract_test.dart compares the two, and the
-- simulations with SimulationActivityRegistry.

ALTER TABLE analytics.product_events
  DROP CONSTRAINT product_events_event_name_check,
  ADD CONSTRAINT product_events_event_name_check CHECK (event_name = ANY (ARRAY[
    'app_session_started', 'surface_viewed', 'goal_selected',
    'resource_search_submitted', 'resource_opened', 'external_resource_shown',
    'external_resource_clicked', 'lesson_engaged', 'feature_error_observed',
    'simulation_started', 'simulation_ended']));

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
    WHEN 'simulation_started.simulation_id' THEN
      p_value = ANY (ARRAY['networking-basics', 'atm-withdrawal', 'excel-budget-total-v1'])
    WHEN 'simulation_ended.simulation_id' THEN
      p_value = ANY (ARRAY['networking-basics', 'atm-withdrawal', 'excel-budget-total-v1'])
    WHEN 'simulation_ended.outcome' THEN
      p_value = ANY (ARRAY['completed', 'left', 'failed'])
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
         'lesson_engaged', 'feature_error_observed',
         'simulation_started', 'simulation_ended'])
       OR (v_name IN ('resource_search_submitted', 'external_resource_shown',
                      'external_resource_clicked', 'feature_error_observed',
                      'simulation_ended')
           AND (SELECT count(*) FROM jsonb_object_keys(v_props)) <> 2)
       OR (v_name = 'simulation_started' AND NOT v_props ? 'simulation_id') THEN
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

-- Same breakdown (20261205010000), of only the events that carry p_where.
DROP FUNCTION analytics.product_event_breakdown(text, text, text[], timestamptz);
CREATE FUNCTION analytics.product_event_breakdown(
  p_event text, p_key text, p_values text[], p_since timestamptz,
  p_where jsonb DEFAULT '{}')
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH ev AS (
    SELECT e.user_id, e.properties->>p_key AS value
      FROM analytics.product_events AS e
     WHERE e.received_at >= p_since
       AND e.event_name = p_event
       AND e.properties->>p_key = ANY (p_values)
       AND e.properties @> p_where
  ), parts AS (
    SELECT v.value, v.ord, count(DISTINCT ev.user_id) AS people,
           count(ev.user_id) AS n
      FROM pg_catalog.unnest(p_values) WITH ORDINALITY AS v(value, ord)
      LEFT JOIN ev ON ev.value = v.value
     GROUP BY v.value, v.ord
  )
  SELECT pg_catalog.jsonb_build_object(
    'total', (SELECT analytics.small_group_count(
                       count(DISTINCT ev.user_id), count(*)) FROM ev),
    'parts', (SELECT CASE WHEN bool_or(p.people BETWEEN 1 AND 4) THEN NULL
                ELSE pg_catalog.jsonb_agg(
                  analytics.small_group_count(p.people, p.n)
                    || pg_catalog.jsonb_build_object('key', p.value)
                  ORDER BY p.ord) END
                FROM parts AS p));
$$;
REVOKE ALL ON FUNCTION analytics.product_event_breakdown(text, text, text[], timestamptz, jsonb)
  FROM PUBLIC, anon, authenticated;

-- started    each opening of a simulation, by simulation
-- ended      those with a known ending, by how. Closing the tab leaves none,
--            so started is usually more than ended
-- completed  the completed ones, by simulation
CREATE FUNCTION analytics.simulation_runs(p_since timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH r AS (
    SELECT analytics.product_event_breakdown('simulation_started', 'simulation_id',
             s.ids, p_since) AS started,
           analytics.product_event_breakdown('simulation_ended', 'outcome',
             ARRAY['completed', 'left', 'failed'], p_since) AS ended,
           analytics.product_event_breakdown('simulation_ended', 'simulation_id',
             s.ids, p_since, '{"outcome": "completed"}') AS completed
      FROM (SELECT ARRAY['networking-basics', 'atm-withdrawal', 'excel-budget-total-v1']
                     AS ids) AS s
  )
  SELECT pg_catalog.jsonb_build_object(
    'started', r.started, 'ended', r.ended, 'completed', r.completed,
    -- A share rests on at least 20 people, and never gives away a withheld
    -- count. A run that began just before the period can end inside it.
    'completed_share', CASE WHEN (r.started->'total'->>'people')::bigint >= 20
                             AND r.completed->'total'->>'status' = 'measured'
      THEN least(1, round((r.completed->'total'->>'count')::numeric
                          / (r.started->'total'->>'count')::numeric, 3)) END)
    FROM r;
$$;
REVOKE ALL ON FUNCTION analytics.simulation_runs(timestamptz)
  FROM PUBLIC, anon, authenticated;

-- Same report (20261210010000), with simulations.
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
    'link_journey', analytics.official_link_journey(v_asof, p_days),
    'simulations', analytics.simulation_runs(v_since));
END;
$$;

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'basic-2026-12-05',
       policy_approved_at = now(),
       reviewed_by = 'owner (notice wording approved in chat, 2026-12-05)',
       changed_at = now()
 WHERE id = 1
   AND approved_policy_version IS DISTINCT FROM 'basic-2026-12-05';
