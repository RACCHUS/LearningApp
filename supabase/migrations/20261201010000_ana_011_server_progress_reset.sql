-- ANA-011: server-side progress reset and revert (analytics plan §12).
--
-- Before this migration, Reset Center and Progress -> Reset Goal ran as a
-- sequence of browser writes that (a) cleared only the legacy user_progress
-- table nothing reads, (b) were refused on user_skill_stats (SELECT-only),
-- so "Reset all" always failed and rolled back, (c) inserted a
-- 'target_reset' snapshot the CHECK constraint rejects, so Reset Goal always
-- failed, and (d) restored from client-writable snapshot JSON.
--
-- Now one definer RPC resets in a single transaction and records what it
-- changed in server-only tables; revert restores from those records, never
-- from client data.
--
-- Lesson progress: the event ledger (private.learner_progress_events) stays
-- append-only. A reset adds marks; record_learner_progress_core ignores
-- events older than the latest active mark for a lesson, and the reset moves
-- the projection rows into a server-held backup. Revert restores them.
--
-- Kept on purpose (not progress tracking): graded answers and learning
-- evidence (learning_events), the review schedule (review_items), concept
-- state and readiness, XP, and exam reference practice (own erasure flow).

-- 1. Server-held reset records -------------------------------------------

CREATE TABLE IF NOT EXISTS private.progress_resets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  scope text NOT NULL
    CHECK (scope IN ('all','course','career_path','target','skill')),
  target_id uuid,
  target_name text NOT NULL CHECK (char_length(target_name) <= 300),
  reason text CHECK (reason IS NULL OR char_length(reason) <= 500),
  summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  expires_at timestamptz NOT NULL DEFAULT now() + interval '30 days',
  reverted_at timestamptz,
  CHECK ((scope = 'all') = (target_id IS NULL))
);
CREATE INDEX IF NOT EXISTS progress_resets_user_idx
  ON private.progress_resets (user_id, created_at DESC);

-- Lessons whose earlier events no longer count. content_id NULL = all.
CREATE TABLE IF NOT EXISTS private.learner_progress_reset_marks (
  reset_id uuid NOT NULL REFERENCES private.progress_resets(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  content_id text CHECK (content_id IS NULL OR char_length(content_id) BETWEEN 1 AND 128),
  reset_at timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS learner_progress_reset_marks_user_idx
  ON private.learner_progress_reset_marks (user_id, content_id);

-- Projection rows removed by a reset, restored by revert.
CREATE TABLE IF NOT EXISTS private.progress_reset_projection (
  reset_id uuid NOT NULL REFERENCES private.progress_resets(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  content_kind text NOT NULL,
  content_id text NOT NULL,
  version_key text NOT NULL,
  reporting_date_utc date NOT NULL,
  completed boolean NOT NULL,
  active_seconds integer,
  updated_at timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS progress_reset_projection_reset_idx
  ON private.progress_reset_projection (reset_id);

-- Prior values of other rows a reset changed, restored by revert.
CREATE TABLE IF NOT EXISTS private.progress_reset_items (
  reset_id uuid NOT NULL REFERENCES private.progress_resets(id) ON DELETE CASCADE,
  item_kind text NOT NULL CHECK (item_kind IN
    ('course_progress','assessment_attempt','career_path','learning_context')),
  item_id uuid NOT NULL,
  prior jsonb NOT NULL
);
CREATE INDEX IF NOT EXISTS progress_reset_items_reset_idx
  ON private.progress_reset_items (reset_id);

REVOKE ALL ON TABLE private.progress_resets, private.learner_progress_reset_marks,
  private.progress_reset_projection, private.progress_reset_items
  FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE private.progress_resets, private.learner_progress_reset_marks,
  private.progress_reset_projection, private.progress_reset_items TO service_role;

-- 2. Projection core honours reset marks ---------------------------------
-- Same body as 20261110190000 (moved unchanged by 20261121000000) plus the
-- ANA-011 blocks: the reset floor, the two event filters, and no row for a
-- day with nothing left to count. Without marks, behaviour is unchanged.

CREATE OR REPLACE FUNCTION private.record_learner_progress_core(p_events jsonb[])
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid;
  v_received timestamptz := now();
  v_item jsonb;
  v_key text;
  v_type text;
  v_kind text;
  v_content text;
  v_version text;
  v_ts timestamptz;
  v_start timestamptz;
  v_end timestamptz;
  v_day date;
  v_day_from date;
  v_day_to date;
  v_begin timestamptz;
  v_finish timestamptz;
  v_digest text;
  v_existing_digest text;
  v_canonical jsonb;
  v_id uuid;
  v_status text;
  v_completed boolean;
  v_active_seconds integer;
  v_floor timestamptz;
  v_results jsonb := '[]'::jsonb;
  v_accepted integer := 0;
  v_replayed integer := 0;
BEGIN
  v_user := (SELECT auth.uid());
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated learner required'
      USING ERRCODE = '42501';
  END IF;
  IF p_events IS NULL OR coalesce(array_length(p_events, 1), 0) = 0 THEN
    RETURN jsonb_build_object('status','success','processed_count',0,
      'accepted_count',0,'replayed_count',0,'results','[]'::jsonb);
  END IF;
  IF array_length(p_events, 1) > 25 THEN
    RAISE EXCEPTION 'Progress batch exceeds 25 events'
      USING ERRCODE = '22023';
  END IF;

  -- Serialize per-user projections across tabs and devices. This prevents
  -- concurrent recomputation from publishing stale duration totals.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('learner-progress:' || v_user::text, 0));

  FOR v_i IN 1..array_length(p_events, 1) LOOP
    v_item := p_events[v_i];
    IF v_item IS NULL OR jsonb_typeof(v_item) <> 'object'
       OR pg_catalog.octet_length(v_item::text) > 2048 THEN
      RAISE EXCEPTION 'Malformed or oversized progress event'
        USING ERRCODE = '22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_object_keys(v_item) AS k(name)
      WHERE k.name <> ALL(ARRAY[
        'idempotency_key','event_type','content_kind','content_id',
        'version_key','occurred_at','interval_start','interval_end'
      ])
    ) THEN
      RAISE EXCEPTION 'Unknown progress event field'
        USING ERRCODE = '22023';
    END IF;
    v_key := v_item->>'idempotency_key';
    v_type := v_item->>'event_type';
    v_kind := v_item->>'content_kind';
    v_content := v_item->>'content_id';
    v_version := v_item->>'version_key';
    IF coalesce(char_length(v_key),0) NOT BETWEEN 1 AND 150
       OR v_type IS NULL OR v_type NOT IN ('lesson_completed','lesson_uncompleted','active_study_interval')
       OR v_kind IS NULL OR v_kind NOT IN ('legacy_lesson','bundled_asset_lesson','curriculum_node_lesson')
       OR coalesce(char_length(v_content),0) NOT BETWEEN 1 AND 128
       OR coalesce(char_length(v_version),0) NOT BETWEEN 1 AND 128
       OR v_content !~ '^[A-Za-z0-9_-]+$'
       OR v_version !~ '^[A-Za-z0-9_.:-]+$'
       OR v_item->>'occurred_at' IS NULL THEN
      RAISE EXCEPTION 'Invalid progress event fields'
        USING ERRCODE = '22023';
    END IF;
    -- Reject UUID-looking IDs that do not correspond to an actual legacy
    -- lesson, without requiring bundled lessons to exist in public.lessons.
    IF v_kind='legacy_lesson' THEN
      IF v_content !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         OR NOT EXISTS (SELECT 1 FROM public.lessons WHERE id=v_content::uuid) THEN
        RAISE EXCEPTION 'Unknown legacy lesson id' USING ERRCODE='22023';
      END IF;
    END IF;
    BEGIN
      v_ts := (v_item->>'occurred_at')::timestamptz;
      IF v_type='active_study_interval' THEN
        v_start := (v_item->>'interval_start')::timestamptz;
        v_end := (v_item->>'interval_end')::timestamptz;
      ELSE
        v_start := NULL;
        v_end := NULL;
      END IF;
    EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow
        OR invalid_text_representation THEN
      RAISE EXCEPTION 'Invalid progress timestamp' USING ERRCODE='22023';
    END;
    IF v_ts IS NULL OR v_ts < v_received - interval '7 days'
       OR v_ts > v_received + interval '5 minutes' THEN
      RAISE EXCEPTION 'Progress timestamp outside permitted window'
        USING ERRCODE='22023';
    END IF;
    IF v_type='active_study_interval' THEN
      IF v_start IS NULL OR v_end IS NULL OR v_end <= v_start
         OR v_end - v_start > interval '120 seconds'
         OR v_start < v_received - interval '7 days'
         OR v_end > v_received + interval '5 minutes'
         OR v_ts <> v_end THEN
        RAISE EXCEPTION 'Invalid or unbounded active-study interval'
          USING ERRCODE='22023';
      END IF;
      v_day_from := (v_start AT TIME ZONE 'UTC')::date;
      v_day_to := ((v_end - interval '1 microsecond')
        AT TIME ZONE 'UTC')::date;
    ELSE
      IF v_item ? 'interval_start' OR v_item ? 'interval_end' THEN
        RAISE EXCEPTION 'Completion must not claim active seconds'
          USING ERRCODE='22023';
      END IF;
      v_day_from := (v_ts AT TIME ZONE 'UTC')::date;
      v_day_to := v_day_from;
    END IF;

    v_canonical := pg_catalog.jsonb_build_object(
      'event_type',v_type,'content_kind',v_kind,'content_id',v_content,
      'version_key',v_version,
      'occurred_at',pg_catalog.to_char(v_ts AT TIME ZONE 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'interval_start',CASE WHEN v_start IS NULL THEN NULL ELSE
        pg_catalog.to_char(v_start AT TIME ZONE 'UTC',
          'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') END,
      'interval_end',CASE WHEN v_end IS NULL THEN NULL ELSE
        pg_catalog.to_char(v_end AT TIME ZONE 'UTC',
          'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') END
    );
    v_digest := pg_catalog.encode(
      extensions.digest(pg_catalog.convert_to(v_canonical::text,'UTF8'),'sha256'),'hex');

    v_id := NULL;
    INSERT INTO private.learner_progress_events
      (user_id,idempotency_key,payload_sha256,event_type,
       content_kind,content_id,version_key,occurred_at,
       interval_start,interval_end,reporting_date_utc)
    VALUES (v_user,v_key,v_digest,v_type,v_kind,v_content,v_version,
      v_ts,v_start,v_end,v_day_from)
    ON CONFLICT (user_id,idempotency_key) DO NOTHING
    RETURNING id INTO v_id;

    IF v_id IS NULL THEN
      SELECT e.payload_sha256 INTO v_existing_digest
        FROM private.learner_progress_events AS e
       WHERE e.user_id=v_user AND e.idempotency_key=v_key;
      v_status := CASE WHEN v_existing_digest=v_digest
        THEN 'duplicate_noop' ELSE 'idempotency_payload_mismatch' END;
      IF v_status='duplicate_noop' THEN
        v_replayed := v_replayed+1;
      END IF;
    ELSE
      v_status := 'accepted';
      v_accepted := v_accepted+1;

      -- ANA-011: events from before the learner's latest active reset of
      -- this lesson (or of all lessons) stay in the ledger but no longer
      -- count. Reverting the reset makes them count again.
      SELECT pg_catalog.max(m.reset_at) INTO v_floor
        FROM private.learner_progress_reset_marks AS m
        JOIN private.progress_resets AS r ON r.id=m.reset_id
       WHERE m.user_id=v_user AND r.reverted_at IS NULL
         AND (m.content_id IS NULL OR m.content_id=v_content);

      -- Recompute the affected event days AND any later existing day rows.
      -- A late completion/reversal must not leave later projections stale.
      FOR v_day IN
        SELECT affected.day FROM (
          SELECT d::date AS day
          FROM pg_catalog.generate_series(v_day_from::timestamp,
            v_day_to::timestamp, interval '1 day') AS d
          UNION
          SELECT p.reporting_date_utc
          FROM public.learner_activity_progress AS p
          WHERE p.user_id=v_user AND p.content_kind=v_kind
            AND p.content_id=v_content AND p.version_key=v_version
            AND p.reporting_date_utc >= v_day_from
        ) AS affected
        ORDER BY affected.day
      LOOP
        v_begin := (v_day::timestamp AT TIME ZONE 'UTC');
        v_finish := ((v_day + 1)::timestamp AT TIME ZONE 'UTC');

        SELECT (e.event_type='lesson_completed') INTO v_completed
          FROM private.learner_progress_events AS e
         WHERE e.user_id=v_user AND e.content_kind=v_kind
           AND e.content_id=v_content AND e.version_key=v_version
           AND e.event_type IN ('lesson_completed','lesson_uncompleted')
           AND e.occurred_at < v_finish
           AND (v_floor IS NULL OR e.occurred_at >= v_floor)
         ORDER BY e.occurred_at DESC,e.received_at DESC,e.id DESC
         LIMIT 1;

        WITH slices AS (
          SELECT pg_catalog.tstzrange(
            greatest(e.interval_start,v_begin),
            least(e.interval_end,v_finish),'[)') AS span
          FROM private.learner_progress_events AS e
          WHERE e.user_id=v_user AND e.content_kind=v_kind
            AND e.content_id=v_content AND e.version_key=v_version
            AND e.event_type='active_study_interval'
            AND e.interval_start < v_finish AND e.interval_end > v_begin
            AND (v_floor IS NULL OR e.occurred_at >= v_floor)
        ), merged AS (
          SELECT pg_catalog.unnest(pg_catalog.range_agg(span)) AS span
          FROM slices
        )
        SELECT pg_catalog.sum(
          extract(epoch FROM (upper(span)-lower(span))))::integer
          INTO v_active_seconds
          FROM merged;

        -- After a reset, a day with nothing left to count has no row
        -- (a row would count the lesson as started).
        IF v_floor IS NOT NULL AND v_completed IS NULL
           AND v_active_seconds IS NULL THEN
          DELETE FROM public.learner_activity_progress AS p
           WHERE p.user_id=v_user AND p.content_kind=v_kind
             AND p.content_id=v_content AND p.version_key=v_version
             AND p.reporting_date_utc=v_day;
          CONTINUE;
        END IF;

        INSERT INTO public.learner_activity_progress
          (user_id,content_kind,content_id,version_key,
           reporting_date_utc,completed,active_seconds,updated_at)
        VALUES (v_user,v_kind,v_content,v_version,v_day,
          coalesce(v_completed,false),v_active_seconds,v_received)
        ON CONFLICT (user_id,content_kind,content_id,version_key,
                     reporting_date_utc) DO UPDATE
        SET completed=excluded.completed,
            active_seconds=excluded.active_seconds,
            updated_at=excluded.updated_at;
      END LOOP;
    END IF;
    v_results := v_results || jsonb_build_array(
      jsonb_build_object('idempotency_key',v_key,'status',v_status,
        'event_id',v_id));
  END LOOP;
  RETURN jsonb_build_object('status','success',
    'processed_count',v_accepted+v_replayed,
    'accepted_count',v_accepted,'replayed_count',v_replayed,
    'results',v_results);
END;
$$;

REVOKE ALL ON FUNCTION private.record_learner_progress_core(jsonb[])
  FROM PUBLIC, anon, authenticated;

-- 3. Lesson ids in a reset scope ----------------------------------------

CREATE OR REPLACE FUNCTION private.progress_reset_lessons(
  p_scope text, p_target_id uuid)
RETURNS text[]
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT coalesce(pg_catalog.array_agg(DISTINCT l.lesson_id::text), '{}')
  FROM (
    SELECT cl.lesson_id FROM public.course_lessons AS cl
     WHERE p_scope = 'course' AND cl.course_id = p_target_id
    UNION ALL
    SELECT cl.lesson_id
      FROM public.career_path_courses AS cpc
      JOIN public.course_lessons AS cl ON cl.course_id = cpc.course_id
     WHERE p_scope = 'career_path' AND cpc.career_path_id = p_target_id
    UNION ALL
    SELECT cnl.lesson_id
      FROM public.target_versions AS tv
      JOIN public.curriculum_nodes AS cn ON cn.target_version_id = tv.id
      JOIN public.curriculum_node_lessons AS cnl ON cnl.curriculum_node_id = cn.id
     WHERE p_scope = 'target' AND tv.target_id = p_target_id
  ) AS l;
$$;
REVOKE ALL ON FUNCTION private.progress_reset_lessons(text, uuid)
  FROM PUBLIC, anon, authenticated;

-- 4. Reset ----------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.reset_my_progress(
  p_scope text, p_target_id uuid DEFAULT NULL, p_reason text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_reset uuid;
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_name text;
  v_lessons text[] := '{}'::text[];
  v_rows integer := 0;
  v_courses integer := 0;
  v_attempts integer := 0;
  v_paths integer := 0;
  v_contexts integer := 0;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated learner required' USING ERRCODE = '42501';
  END IF;
  IF p_scope IS NULL OR p_scope NOT IN ('all','course','career_path','target','skill') THEN
    RAISE EXCEPTION 'Unknown reset scope' USING ERRCODE = '22023';
  END IF;
  IF (p_scope = 'all') <> (p_target_id IS NULL) THEN
    RAISE EXCEPTION 'Reset target does not match scope' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NOT NULL AND pg_catalog.char_length(p_reason) > 500 THEN
    RAISE EXCEPTION 'Reset reason too long' USING ERRCODE = '22023';
  END IF;

  -- Only scopes the learner can see; never reveals another user's course.
  v_name := CASE p_scope
    WHEN 'all' THEN 'All progress'
    WHEN 'course' THEN (SELECT c.title FROM public.courses AS c
      WHERE c.id = p_target_id AND (c.user_id = v_user OR c.is_public))
    WHEN 'career_path' THEN (SELECT cp.title FROM public.career_paths AS cp
      WHERE cp.id = p_target_id AND (cp.is_public OR cp.created_by = v_user))
    WHEN 'target' THEN (SELECT t.title FROM public.learning_targets AS t
      WHERE t.id = p_target_id AND (t.is_public OR t.created_by = v_user))
    WHEN 'skill' THEN (SELECT s.name FROM public.skills AS s
      WHERE s.id = p_target_id)
  END;
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Reset target not found' USING ERRCODE = 'P0002';
  END IF;

  -- Same lock as progress ingestion: no event is half-projected mid-reset.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('learner-progress:' || v_user::text, 0));

  INSERT INTO private.progress_resets (user_id, scope, target_id, target_name, reason)
  VALUES (v_user, p_scope, p_target_id, pg_catalog.left(v_name, 300), p_reason)
  RETURNING id INTO v_reset;

  -- Lesson progress.
  IF p_scope <> 'skill' THEN
    IF p_scope = 'all' THEN
      INSERT INTO private.learner_progress_reset_marks (reset_id, user_id, content_id, reset_at)
      VALUES (v_reset, v_user, NULL, v_now);
    ELSE
      v_lessons := private.progress_reset_lessons(p_scope, p_target_id);
      INSERT INTO private.learner_progress_reset_marks (reset_id, user_id, content_id, reset_at)
      SELECT v_reset, v_user, l, v_now FROM pg_catalog.unnest(v_lessons) AS l;
    END IF;

    WITH moved AS (
      DELETE FROM public.learner_activity_progress AS p
       WHERE p.user_id = v_user
         AND (p_scope = 'all' OR p.content_id = ANY (v_lessons))
      RETURNING p.*
    )
    INSERT INTO private.progress_reset_projection
      (reset_id, user_id, content_kind, content_id, version_key,
       reporting_date_utc, completed, active_seconds, updated_at)
    SELECT v_reset, m.user_id, m.content_kind, m.content_id, m.version_key,
           m.reporting_date_utc, m.completed, m.active_seconds, m.updated_at
      FROM moved AS m;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  END IF;

  -- Course progress rows.
  IF p_scope IN ('all','course','career_path') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'course_progress', cp.id, pg_catalog.to_jsonb(cp)
      FROM public.course_progress AS cp
     WHERE cp.user_id = v_user
       AND (p_scope = 'all'
         OR (p_scope = 'course' AND cp.course_id = p_target_id)
         OR (p_scope = 'career_path' AND cp.course_id IN (
              SELECT cpc.course_id FROM public.career_path_courses AS cpc
               WHERE cpc.career_path_id = p_target_id)));
    GET DIAGNOSTICS v_courses = ROW_COUNT;
    UPDATE public.course_progress AS cp
       SET lessons_completed = 0, status = 'not_started',
           completed_at = NULL, total_time_minutes = 0
     WHERE cp.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                      WHERE i.reset_id = v_reset AND i.item_kind = 'course_progress');
  END IF;

  -- Skill assessment attempts (stats recompute through trg_update_skill_stats).
  IF p_scope IN ('all','skill') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'assessment_attempt', a.id,
           pg_catalog.jsonb_build_object('is_verified', a.is_verified)
      FROM public.assessment_attempts AS a
     WHERE a.user_id = v_user AND NOT a.is_deleted
       AND (p_scope = 'all' OR a.assessment_id IN (
             SELECT sa.id FROM public.skill_assessments AS sa
              WHERE sa.skill_id = p_target_id));
    GET DIAGNOSTICS v_attempts = ROW_COUNT;
    UPDATE public.assessment_attempts AS a
       SET is_deleted = true, is_verified = false
     WHERE a.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                     WHERE i.reset_id = v_reset AND i.item_kind = 'assessment_attempt');
  END IF;

  -- Career path enrolments.
  IF p_scope IN ('all','career_path') THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'career_path', ucp.id, pg_catalog.jsonb_build_object(
             'status', ucp.status, 'completed_at', ucp.completed_at,
             'is_deleted', ucp.is_deleted)
      FROM public.user_career_paths AS ucp
     WHERE ucp.user_id = v_user AND NOT ucp.is_deleted
       AND (p_scope = 'all' OR ucp.career_path_id = p_target_id);
    GET DIAGNOSTICS v_paths = ROW_COUNT;
    UPDATE public.user_career_paths AS ucp
       SET status = 'active', completed_at = NULL, updated_at = v_now,
           is_deleted = (p_scope = 'all')
     WHERE ucp.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                       WHERE i.reset_id = v_reset AND i.item_kind = 'career_path');
  END IF;

  -- Goal focus pointer.
  IF p_scope = 'target' THEN
    INSERT INTO private.progress_reset_items (reset_id, item_kind, item_id, prior)
    SELECT v_reset, 'learning_context', lc.id,
           pg_catalog.jsonb_build_object('active_focus_type', lc.active_focus_type,
             'active_focus_id', lc.active_focus_id)
      FROM public.learning_contexts AS lc
     WHERE lc.user_id = v_user AND lc.root_id = p_target_id::text
       AND lc.active_focus_id IS NOT NULL;
    GET DIAGNOSTICS v_contexts = ROW_COUNT;
    UPDATE public.learning_contexts AS lc
       SET active_focus_type = NULL, active_focus_id = NULL, updated_at = v_now
     WHERE lc.id IN (SELECT i.item_id FROM private.progress_reset_items AS i
                      WHERE i.reset_id = v_reset AND i.item_kind = 'learning_context');
  END IF;

  UPDATE private.progress_resets
     SET summary = pg_catalog.jsonb_build_object(
       'lessons', CASE WHEN p_scope = 'all' THEN NULL
                       ELSE pg_catalog.cardinality(v_lessons) END,
       'progress_rows', v_rows, 'course_progress', v_courses,
       'assessment_attempts', v_attempts, 'career_paths', v_paths,
       'learning_contexts', v_contexts)
   WHERE id = v_reset;

  RETURN (SELECT pg_catalog.to_jsonb(s) FROM (
    SELECT r.id AS reset_id, r.scope, r.target_name, r.summary, r.expires_at
      FROM private.progress_resets AS r WHERE r.id = v_reset) AS s);
END;
$$;

REVOKE ALL ON FUNCTION public.reset_my_progress(text, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_my_progress(text, uuid, text)
  TO authenticated, service_role;

-- 5. Revert ---------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.revert_my_reset(p_reset_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_created timestamptz;
  v_reverted timestamptz;
  v_expires timestamptz;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated learner required' USING ERRCODE = '42501';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('learner-progress:' || v_user::text, 0));

  SELECT r.created_at, r.reverted_at, r.expires_at
    INTO v_created, v_reverted, v_expires
    FROM private.progress_resets AS r
   WHERE r.id = p_reset_id AND r.user_id = v_user
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reset not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_reverted IS NOT NULL THEN
    RAISE EXCEPTION 'Reset already reverted' USING ERRCODE = '22023';
  END IF;
  IF v_expires <= now() THEN
    RAISE EXCEPTION 'Reset can no longer be reverted' USING ERRCODE = '22023';
  END IF;
  -- Newest first: an older reset's backup predates a newer one.
  IF EXISTS (SELECT 1 FROM private.progress_resets AS r
              WHERE r.user_id = v_user AND r.reverted_at IS NULL
                AND r.created_at > v_created) THEN
    RAISE EXCEPTION 'Revert your newer resets first' USING ERRCODE = '22023';
  END IF;

  UPDATE private.progress_resets SET reverted_at = now() WHERE id = p_reset_id;

  -- Lesson progress: backup rows come back, merged with anything recorded
  -- since the reset on the same lesson-day (disjoint events, so seconds add).
  INSERT INTO public.learner_activity_progress AS p
    (user_id, content_kind, content_id, version_key, reporting_date_utc,
     completed, active_seconds, updated_at)
  SELECT b.user_id, b.content_kind, b.content_id, b.version_key,
         b.reporting_date_utc, b.completed, b.active_seconds, b.updated_at
    FROM private.progress_reset_projection AS b
   WHERE b.reset_id = p_reset_id
  ON CONFLICT (user_id, content_kind, content_id, version_key, reporting_date_utc)
  DO UPDATE SET
    completed = p.completed OR excluded.completed,
    active_seconds = CASE
      WHEN p.active_seconds IS NULL AND excluded.active_seconds IS NULL THEN NULL
      ELSE least(86400,
        coalesce(p.active_seconds, 0) + coalesce(excluded.active_seconds, 0)) END,
    updated_at = greatest(p.updated_at, excluded.updated_at);
  DELETE FROM private.progress_reset_projection WHERE reset_id = p_reset_id;

  UPDATE public.course_progress AS cp
     SET lessons_completed = (i.prior->>'lessons_completed')::integer,
         status = i.prior->>'status',
         completed_at = (i.prior->>'completed_at')::timestamptz,
         total_time_minutes = (i.prior->>'total_time_minutes')::integer
    FROM private.progress_reset_items AS i
   WHERE i.reset_id = p_reset_id AND i.item_kind = 'course_progress'
     AND cp.id = i.item_id AND cp.user_id = v_user;

  UPDATE public.assessment_attempts AS a
     SET is_deleted = false,
         is_verified = (i.prior->>'is_verified')::boolean
    FROM private.progress_reset_items AS i
   WHERE i.reset_id = p_reset_id AND i.item_kind = 'assessment_attempt'
     AND a.id = i.item_id AND a.user_id = v_user;

  UPDATE public.user_career_paths AS ucp
     SET status = i.prior->>'status',
         completed_at = (i.prior->>'completed_at')::timestamptz,
         is_deleted = (i.prior->>'is_deleted')::boolean,
         updated_at = now()
    FROM private.progress_reset_items AS i
   WHERE i.reset_id = p_reset_id AND i.item_kind = 'career_path'
     AND ucp.id = i.item_id AND ucp.user_id = v_user;

  -- A focus the learner chose after the reset wins.
  UPDATE public.learning_contexts AS lc
     SET active_focus_type = i.prior->>'active_focus_type',
         active_focus_id = i.prior->>'active_focus_id',
         updated_at = now()
    FROM private.progress_reset_items AS i
   WHERE i.reset_id = p_reset_id AND i.item_kind = 'learning_context'
     AND lc.id = i.item_id AND lc.user_id = v_user
     AND lc.active_focus_id IS NULL;

  RETURN pg_catalog.jsonb_build_object('reset_id', p_reset_id, 'reverted', true);
END;
$$;

REVOKE ALL ON FUNCTION public.revert_my_reset(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.revert_my_reset(uuid) TO authenticated, service_role;

-- 6. Reset history for the Reset Center ----------------------------------

CREATE OR REPLACE FUNCTION public.list_my_progress_resets(p_limit integer DEFAULT 50)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.created_at DESC),
                  '[]'::jsonb)
  FROM (
    SELECT r.id, r.user_id, r.scope, r.target_id, r.target_name, r.summary,
           r.reason, r.created_at, r.expires_at, r.reverted_at
      FROM private.progress_resets AS r
     WHERE r.user_id = (SELECT auth.uid())
     ORDER BY r.created_at DESC
     LIMIT least(greatest(coalesce(p_limit, 50), 1), 200)
  ) AS x;
$$;

REVOKE ALL ON FUNCTION public.list_my_progress_resets(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.list_my_progress_resets(integer) TO authenticated, service_role;
