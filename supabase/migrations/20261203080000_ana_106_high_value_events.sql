-- ANA-106: record searches, official links and failures, with fixed values.
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-106. Every event and
-- value: docs/analytics/ANA_101_PRODUCT_EVENT_DICTIONARY.md.
--
-- Four changes:
-- 1. record_product_events used to accept any short token as a value. It now
--    accepts only listed values per event and key, so a changed client cannot
--    store typed words, and an official link only if it is in our catalog.
--    goal_selected is no longer accepted: the app never sent it, and
--    public.learning_contexts already holds each goal's type and date.
-- 2. resource_search_submitted reports how many results there were
--    (result_band: none, few, many) instead of query_category, and
--    external_resource_clicked has no referral_id.
-- 3. Opting in names the notice the person was shown. An app that still shows
--    an older notice cannot opt anyone in to the new one. Opting out never
--    needs a version.
-- 4. The notice gains two sentences (owner approved, 2026-12-02), so its
--    version changes. analytics.invalidate_old_product_policy() then withdraws
--    every earlier consent and deletes events collected under the old notice.
--    On 2026-12-02 production had no eligible account, no consent and no event.
--
-- The list here and the client's list (lib/services/analytics/product_event.dart)
-- must match: the app keeps an event the server refuses, and stops sending
-- until that event expires. test/services/product_event_contract_test.dart
-- compares the two.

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
REVOKE ALL ON FUNCTION analytics.product_event_value_allowed(text, text, text)
  FROM PUBLIC, anon, authenticated;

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
         'resource_opened', 'external_resource_clicked', 'lesson_engaged',
         'feature_error_observed'])
       OR (v_name IN ('resource_search_submitted', 'external_resource_clicked',
                      'feature_error_observed')
           AND (SELECT count(*) FROM jsonb_object_keys(v_props)) <> 2) THEN
      RAISE EXCEPTION 'Unapproved or incomplete product event'
        USING ERRCODE = '22023';
    END IF;
    -- "Which official link" is only ever a row of our own catalog. Retired
    -- rows still count: the click may have waited in the outbox for a week.
    IF v_name = 'external_resource_clicked' AND NOT (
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

-- A default argument beside the old one-argument function would be ambiguous,
-- so the old one goes. A caller that sends only p_consent still resolves.
DROP FUNCTION public.set_product_analytics_consent(boolean);
CREATE FUNCTION public.set_product_analytics_consent(
  p_consent boolean, p_policy_version text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_eligible boolean;
  v_approved text;
BEGIN
  IF v_user IS NULL OR p_consent IS NULL THEN
    RAISE EXCEPTION 'Authenticated user and explicit consent choice required'
      USING ERRCODE = '42501';
  END IF;
  IF p_consent THEN
    SELECT (u.is_anonymous IS FALSE
            AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true')
      INTO v_eligible FROM auth.users u WHERE u.id = v_user;
    IF v_eligible IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Product analytics eligibility has not been verified'
        USING ERRCODE = '42501';
    END IF;
    -- Held until commit, so the notice cannot change between this check and
    -- the version analytics.check_product_consent_release() stamps.
    SELECT g.approved_policy_version INTO v_approved
      FROM analytics.product_release_gate g WHERE g.id = 1 FOR SHARE;
    IF v_approved IS NULL OR p_policy_version IS DISTINCT FROM v_approved THEN
      RAISE EXCEPTION 'The analytics notice shown is not the approved one'
        USING ERRCODE = '42501',
              HINT = 'Reload the app to read the current notice, then choose again.';
    END IF;
  END IF;
  INSERT INTO analytics.product_consents(user_id, consented, changed_at)
    VALUES (v_user, p_consent, now())
    ON CONFLICT (user_id) DO UPDATE
      SET consented = excluded.consented, changed_at = excluded.changed_at;
  IF NOT p_consent THEN
    -- Opt-out also erases previously captured raw product events for this user.
    DELETE FROM analytics.product_events WHERE user_id = v_user;
  END IF;
  RETURN jsonb_build_object('consented', p_consent, 'changed_at', now());
END;
$function$;
REVOKE ALL ON FUNCTION public.set_product_analytics_consent(boolean, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_product_analytics_consent(boolean, text)
  TO authenticated;

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'basic-2026-12-02',
       policy_approved_at = now(),
       reviewed_by = 'owner (notice wording approved in chat, 2026-12-02)',
       changed_at = now()
 WHERE id = 1
   AND approved_policy_version IS DISTINCT FROM 'basic-2026-12-02';
