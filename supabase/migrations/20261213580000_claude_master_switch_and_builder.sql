-- Claude master switch, the content builder switch, and batch spend
-- (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §3, §3A, phase P1a).
--
-- * ai.claude is the master switch for every use of Claude on the owner's
--   API credit. A use runs only when ai.claude AND its own switch are on.
--   Free AI (ai.managed + ai.managed_claude) now needs ai.claude too.
-- * ai.claude_content_builder gates the owner-run Edge Function
--   `claude-builder`, which submits Message Batches (half price). Only the
--   service role can call its functions; browsers never can.
-- * One budget: builder batches reserve their worst case in the same credit
--   cycle ledger and under the same ceiling as free AI. A batch that does not
--   fit is refused without pausing free AI.
-- * Spend is also recorded per use (private.ai_claude_use_spend), so the
--   admin summary shows what each use costs.
-- * Collecting results, checking status and cancelling never need the
--   switches: they cost nothing and keep the ledger right.
-- * Only counts and token totals are stored: no prompts or replies.
--
-- Both switches are seeded OFF. Turning them on in production needs the
-- owner's yes. Today's methods (copy the prompt into any AI chat; hand-run
-- authoring sessions) never depend on these switches.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('ai.claude', 'Claude (all uses)', 'AI', 'kill_switch', false, 'experimental', false,
  'Master switch for every use of Claude (Anthropic) on the owner''s API credit: free AI, the content builder and later tools. OFF stops them all; each use also has its own switch'),
 ('ai.claude_content_builder', 'Claude content builder', 'AI', 'operational', false, 'experimental', false,
  'Owner-run batch builds of shared course content with Claude (Edge Function claude-builder), within the shared spend ceiling; needs ai.claude')
ON CONFLICT (feature_key) DO NOTHING;

-- Spend per use and credit cycle.
CREATE TABLE IF NOT EXISTS private.ai_claude_use_spend (
  cycle_start date NOT NULL REFERENCES private.ai_claude_cycles (cycle_start),
  use_key text NOT NULL CHECK (use_key ~ '^[a-z][a-z0-9_]{1,39}$'),
  spent_micros bigint NOT NULL DEFAULT 0 CHECK (spent_micros >= 0),
  requests integer NOT NULL DEFAULT 0 CHECK (requests >= 0),
  PRIMARY KEY (cycle_start, use_key)
);
-- Everything spent so far was free AI.
INSERT INTO private.ai_claude_use_spend (cycle_start, use_key, spent_micros, requests)
SELECT c.cycle_start, 'free_ai', c.spent_micros, c.requests
FROM private.ai_claude_cycles AS c
WHERE c.spent_micros > 0 OR c.requests > 0
ON CONFLICT (cycle_start, use_key) DO NOTHING;

-- One Message Batch submitted by the builder.
CREATE TABLE IF NOT EXISTS private.ai_claude_batches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  label text NOT NULL CHECK (label ~ '^[A-Za-z0-9][A-Za-z0-9 ._:/-]{0,79}$'),
  cycle_start date NOT NULL REFERENCES private.ai_claude_cycles (cycle_start),
  request_count integer NOT NULL CHECK (request_count BETWEEN 1 AND 1000),
  reserved_micros bigint NOT NULL CHECK (reserved_micros > 0),
  -- reserved: room held, not yet accepted by Anthropic.
  -- submitted: Anthropic accepted it; spend settles when results are read.
  -- settled: results read and real usage recorded.
  -- released: Anthropic never created it; room given back.
  status text NOT NULL DEFAULT 'reserved'
    CHECK (status IN ('reserved', 'submitted', 'settled', 'released')),
  anthropic_batch_id text UNIQUE CHECK (anthropic_batch_id ~ '^[A-Za-z0-9_-]{1,100}$'),
  spent_micros bigint CHECK (spent_micros >= 0),
  succeeded integer CHECK (succeeded >= 0),
  not_billed integer CHECK (not_billed >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  submitted_at timestamptz,
  finished_at timestamptz
);
CREATE INDEX IF NOT EXISTS ai_claude_batches_open_idx
  ON private.ai_claude_batches (status) WHERE status IN ('reserved', 'submitted');
CREATE INDEX IF NOT EXISTS ai_claude_batches_cycle_idx
  ON private.ai_claude_batches (cycle_start);

REVOKE ALL ON TABLE private.ai_claude_use_spend, private.ai_claude_batches
  FROM PUBLIC, anon, authenticated;

-- True when the master switch and the use's own switch are on.
CREATE OR REPLACE FUNCTION private.ai_claude_use_on(p_use text)
RETURNS boolean LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT private.site_feature_enabled('ai.claude')
     AND CASE p_use
           WHEN 'free_ai' THEN private.site_feature_enabled('ai.managed')
                               AND private.site_feature_enabled('ai.managed_claude')
           WHEN 'content_builder' THEN private.site_feature_enabled('ai.claude_content_builder')
           ELSE false
         END
$$;
REVOKE ALL ON FUNCTION private.ai_claude_use_on(text) FROM PUBLIC, anon, authenticated;

-- Adds settled spend to one use's line for a cycle.
CREATE OR REPLACE FUNCTION private.ai_claude_add_use_spend(
  p_cycle date, p_use text, p_micros bigint, p_requests integer)
RETURNS void LANGUAGE sql VOLATILE SET search_path = ''
AS $$
  INSERT INTO private.ai_claude_use_spend AS s (cycle_start, use_key, spent_micros, requests)
  VALUES (p_cycle, p_use, greatest(p_micros, 0), greatest(p_requests, 0))
  ON CONFLICT (cycle_start, use_key) DO UPDATE
  SET spent_micros = s.spent_micros + greatest(p_micros, 0),
      requests = s.requests + greatest(p_requests, 0)
$$;
REVOKE ALL ON FUNCTION private.ai_claude_add_use_spend(date, text, bigint, integer)
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Free AI: the same as 20261213360000, plus the master switch and the
-- per-use spend line.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.ai_managed_route()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  RETURN jsonb_build_object(
    'claude_on', private.ai_claude_use_on('free_ai'),
    'order', coalesce((SELECT s.provider_order FROM private.ai_claude_settings AS s
                       WHERE s.id), 'claude_first'));
END;
$$;

CREATE OR REPLACE FUNCTION public.ai_claude_reserve(p_user uuid, p_prompt_chars integer)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_settings private.ai_claude_settings;
  v_cycle date;
  v_day date := private.ai_managed_day();
  v_row private.ai_claude_cycles;
  v_mine integer;
  v_input_tokens bigint;
  v_reserve bigint;
  v_id uuid;
BEGIN
  IF p_user IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_signed_in');
  END IF;
  IF private.is_child_profile(p_user) THEN
    RETURN jsonb_build_object('ok', false, 'code', 'child_profile');
  END IF;
  IF NOT private.ai_claude_use_on('free_ai') THEN
    RETURN jsonb_build_object('ok', false, 'code', 'off');
  END IF;
  IF p_prompt_chars IS NULL OR p_prompt_chars < 1 OR p_prompt_chars > 40000 THEN
    RETURN jsonb_build_object('ok', false, 'code', 'bad_prompt');
  END IF;

  SELECT * INTO v_settings FROM private.ai_claude_settings WHERE id FOR UPDATE;
  IF v_settings.paused_until IS NOT NULL AND v_settings.paused_until > now() THEN
    RETURN jsonb_build_object('ok', false, 'code', 'budget',
                              'resumes_at', v_settings.paused_until);
  END IF;

  PERFORM private.ai_claude_release_stale();

  INSERT INTO private.ai_managed_usage AS u (user_id, usage_day, requests)
  VALUES (p_user, v_day, 0) ON CONFLICT (user_id, usage_day) DO NOTHING;
  SELECT u.claude_requests INTO v_mine FROM private.ai_managed_usage AS u
  WHERE u.user_id = p_user AND u.usage_day = v_day FOR UPDATE;
  IF v_mine >= v_settings.per_user_daily_limit THEN
    RETURN jsonb_build_object('ok', false, 'code', 'user_limit',
                              'resumes_at', private.ai_managed_next_reset());
  END IF;

  v_input_tokens := ceil(p_prompt_chars / 2.0)::bigint + 2000;
  v_reserve := 2 * private.ai_claude_cost_micros(
    v_settings.model, v_input_tokens, v_settings.max_output_tokens, 0, 0);

  v_cycle := private.ai_claude_cycle_start();
  INSERT INTO private.ai_claude_cycles AS c (cycle_start) VALUES (v_cycle)
  ON CONFLICT (cycle_start) DO NOTHING;
  SELECT * INTO v_row FROM private.ai_claude_cycles AS c
  WHERE c.cycle_start = v_cycle FOR UPDATE;

  IF v_row.spent_micros + v_reserve > v_settings.cycle_ceiling_micros THEN
    UPDATE private.ai_claude_settings
    SET paused_until = private.ai_claude_next_cycle(), pause_reason = 'ceiling',
        updated_at = now()
    WHERE id;
    RETURN jsonb_build_object('ok', false, 'code', 'budget',
                              'resumes_at', private.ai_claude_next_cycle());
  END IF;
  IF v_row.spent_micros + v_row.reserved_micros + v_reserve > v_settings.cycle_ceiling_micros THEN
    RETURN jsonb_build_object('ok', false, 'code', 'busy');
  END IF;

  UPDATE private.ai_claude_cycles
  SET reserved_micros = reserved_micros + v_reserve
  WHERE cycle_start = v_cycle;
  UPDATE private.ai_managed_usage SET claude_requests = claude_requests + 1
  WHERE user_id = p_user AND usage_day = v_day;
  INSERT INTO private.ai_claude_reservations (user_id, usage_day, cycle_start, reserved_micros)
  VALUES (p_user, v_day, v_cycle, v_reserve)
  RETURNING id INTO v_id;

  RETURN jsonb_build_object(
    'ok', true,
    'reservation', v_id,
    'model', v_settings.model,
    'effort', v_settings.effort,
    'max_output_tokens', v_settings.max_output_tokens);
END;
$$;

CREATE OR REPLACE FUNCTION public.ai_claude_settle(p_reservation uuid, p_usage jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_res private.ai_claude_reservations;
  v_model text;
  v_entry jsonb;
  v_in bigint := 0;
  v_out bigint := 0;
  v_cr bigint := 0;
  v_cw bigint := 0;
  v_cost bigint := 0;
  v_models text[] := ARRAY[]::text[];
  v_default_model text;
BEGIN
  IF p_usage IS NULL OR jsonb_typeof(p_usage) <> 'array'
     OR jsonb_array_length(p_usage) NOT BETWEEN 1 AND 8 THEN
    RAISE EXCEPTION 'usage must be a list of 1 to 8 attempts' USING errcode = '22023';
  END IF;

  DELETE FROM private.ai_claude_reservations AS x WHERE x.id = p_reservation
  RETURNING * INTO v_res;
  IF v_res.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'unknown_reservation');
  END IF;

  v_default_model := (SELECT s.model FROM private.ai_claude_settings AS s WHERE s.id);
  FOR v_entry IN SELECT e FROM jsonb_array_elements(p_usage) AS t(e) LOOP
    IF jsonb_typeof(v_entry) <> 'object' THEN
      RAISE EXCEPTION 'each attempt must be an object' USING errcode = '22023';
    END IF;
    v_model := coalesce(nullif(left(v_entry ->> 'model', 64), ''), v_default_model);
    v_cost := v_cost + private.ai_claude_cost_micros(
      v_model,
      least(greatest(coalesce((v_entry ->> 'input_tokens')::bigint, 0), 0), 2000000),
      least(greatest(coalesce((v_entry ->> 'output_tokens')::bigint, 0), 0), 2000000),
      least(greatest(coalesce((v_entry ->> 'cache_read_input_tokens')::bigint, 0), 0), 2000000),
      least(greatest(coalesce((v_entry ->> 'cache_creation_input_tokens')::bigint, 0), 0), 2000000));
    v_in := v_in + least(greatest(coalesce((v_entry ->> 'input_tokens')::bigint, 0), 0), 2000000);
    v_out := v_out + least(greatest(coalesce((v_entry ->> 'output_tokens')::bigint, 0), 0), 2000000);
    v_cr := v_cr + least(greatest(coalesce((v_entry ->> 'cache_read_input_tokens')::bigint, 0), 0), 2000000);
    v_cw := v_cw + least(greatest(coalesce((v_entry ->> 'cache_creation_input_tokens')::bigint, 0), 0), 2000000);
    v_models := array_append(v_models, v_model);
  END LOOP;

  UPDATE private.ai_claude_cycles AS c
  SET reserved_micros = greatest(c.reserved_micros - v_res.reserved_micros, 0),
      spent_micros = c.spent_micros + v_cost,
      requests = c.requests + 1
  WHERE c.cycle_start = v_res.cycle_start;
  PERFORM private.ai_claude_add_use_spend(v_res.cycle_start, 'free_ai', v_cost, 1);

  INSERT INTO public.usage_events (user_id, service_type, quantity, provider, metadata)
  VALUES (v_res.user_id, 'ai_tokens', greatest(v_in + v_out + v_cr + v_cw, 1)::integer,
          'anthropic',
          jsonb_build_object('models', to_jsonb(v_models), 'input_tokens', v_in,
                             'output_tokens', v_out, 'cache_read_input_tokens', v_cr,
                             'cache_creation_input_tokens', v_cw, 'cost_micros', v_cost));

  RETURN jsonb_build_object('ok', true, 'cost_micros', v_cost);
END;
$$;

CREATE OR REPLACE FUNCTION public.ai_managed_status()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := auth.uid();
  v_settings private.ai_managed_settings;
  v_used integer;
  v_paused boolean;
BEGIN
  IF v_user IS NULL OR NOT private.site_feature_enabled('ai.managed') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;
  SELECT * INTO v_settings FROM private.ai_managed_settings WHERE id;
  SELECT coalesce(max(u.requests), 0) INTO v_used
  FROM private.ai_managed_usage u
  WHERE u.user_id = v_user AND u.usage_day = private.ai_managed_day();
  v_paused := v_settings.paused_until IS NOT NULL
              AND v_settings.paused_until > now();
  RETURN jsonb_build_object(
    'enabled', true,
    'paused', v_paused,
    'resumes_at', CASE WHEN v_paused THEN v_settings.paused_until END,
    'used_today', v_used,
    'daily_limit', v_settings.per_user_daily_limit,
    'remaining_today', greatest(v_settings.per_user_daily_limit - v_used, 0),
    'claude', private.ai_claude_use_on('free_ai')
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- Content builder (service role only).
-- ---------------------------------------------------------------------------

-- Switch and pause state. The Edge Function calls this first: only the
-- service role may, so it doubles as the caller check.
CREATE OR REPLACE FUNCTION public.ai_claude_builder_state()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_settings private.ai_claude_settings;
BEGIN
  SELECT * INTO v_settings FROM private.ai_claude_settings WHERE id;
  RETURN jsonb_build_object(
    'on', private.ai_claude_use_on('content_builder'),
    'paused_until', CASE WHEN v_settings.paused_until > now() THEN v_settings.paused_until END);
END;
$$;

-- Holds the worst case of one batch before it is sent. p_plan has one entry
-- per model: {model, requests, input_tokens, output_tokens}, where
-- input_tokens is the estimated prompt total and output_tokens the sum of
-- max_tokens. Worst case at batch prices (half the list price), with every
-- input token priced as a one-hour cache write (twice the input price).
CREATE OR REPLACE FUNCTION public.ai_claude_builder_reserve(p_label text, p_plan jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_settings private.ai_claude_settings;
  v_entry jsonb;
  v_model text;
  v_requests bigint;
  v_in bigint;
  v_out bigint;
  v_total_requests bigint := 0;
  v_full bigint := 0;
  v_reserve bigint;
  v_cycle date;
  v_row private.ai_claude_cycles;
  v_room bigint;
  v_id uuid;
BEGIN
  IF NOT private.ai_claude_use_on('content_builder') THEN
    RETURN jsonb_build_object('ok', false, 'code', 'off');
  END IF;
  IF p_label IS NULL OR p_label !~ '^[A-Za-z0-9][A-Za-z0-9 ._:/-]{0,79}$' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'bad_label');
  END IF;
  IF p_plan IS NULL OR jsonb_typeof(p_plan) <> 'array'
     OR jsonb_array_length(p_plan) NOT BETWEEN 1 AND 3 THEN
    RETURN jsonb_build_object('ok', false, 'code', 'bad_plan');
  END IF;

  FOR v_entry IN SELECT e FROM jsonb_array_elements(p_plan) AS t(e) LOOP
    IF jsonb_typeof(v_entry) <> 'object' THEN
      RETURN jsonb_build_object('ok', false, 'code', 'bad_plan');
    END IF;
    v_model := v_entry ->> 'model';
    IF v_model IS NULL
       OR v_model NOT IN ('claude-sonnet-5-5', 'claude-haiku-5-5', 'claude-opus-5-5') THEN
      RETURN jsonb_build_object('ok', false, 'code', 'bad_model');
    END IF;
    BEGIN
      v_requests := (v_entry ->> 'requests')::bigint;
      v_in := (v_entry ->> 'input_tokens')::bigint;
      v_out := (v_entry ->> 'output_tokens')::bigint;
    EXCEPTION WHEN others THEN
      RETURN jsonb_build_object('ok', false, 'code', 'bad_plan');
    END;
    IF v_requests IS NULL OR v_in IS NULL OR v_out IS NULL
       OR v_requests < 1 OR v_in < v_requests OR v_out < v_requests
       -- At most 100,000 prompt tokens (Haiku's higher price starts above
       -- that) and 32,000 output tokens per request.
       OR v_in > v_requests * 100000 OR v_out > v_requests * 32000 THEN
      RETURN jsonb_build_object('ok', false, 'code', 'bad_plan');
    END IF;
    v_total_requests := v_total_requests + v_requests;
    v_full := v_full + private.ai_claude_cost_micros(v_model, 2 * v_in, v_out, 0, 0);
  END LOOP;
  IF v_total_requests > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'code', 'too_many_requests');
  END IF;
  v_reserve := greatest((v_full + 1) / 2, 1);

  SELECT * INTO v_settings FROM private.ai_claude_settings WHERE id FOR UPDATE;
  IF v_settings.paused_until IS NOT NULL AND v_settings.paused_until > now() THEN
    RETURN jsonb_build_object('ok', false, 'code', 'budget',
                              'resumes_at', v_settings.paused_until);
  END IF;

  v_cycle := private.ai_claude_cycle_start();
  INSERT INTO private.ai_claude_cycles AS c (cycle_start) VALUES (v_cycle)
  ON CONFLICT (cycle_start) DO NOTHING;
  SELECT * INTO v_row FROM private.ai_claude_cycles AS c
  WHERE c.cycle_start = v_cycle FOR UPDATE;

  -- A batch that does not fit is refused. Free AI is not paused for it.
  v_room := v_settings.cycle_ceiling_micros - v_row.spent_micros - v_row.reserved_micros;
  IF v_reserve > v_room THEN
    RETURN jsonb_build_object('ok', false, 'code', 'budget',
                              'needed_micros', v_reserve,
                              'room_micros', greatest(v_room, 0));
  END IF;

  UPDATE private.ai_claude_cycles
  SET reserved_micros = reserved_micros + v_reserve
  WHERE cycle_start = v_cycle;
  INSERT INTO private.ai_claude_batches (label, cycle_start, request_count, reserved_micros)
  VALUES (p_label, v_cycle, v_total_requests::integer, v_reserve)
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('ok', true, 'batch', v_id, 'reserved_micros', v_reserve);
END;
$$;

-- Anthropic accepted the batch.
CREATE OR REPLACE FUNCTION public.ai_claude_builder_submitted(p_batch uuid, p_anthropic_id text)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF p_anthropic_id IS NULL OR p_anthropic_id !~ '^[A-Za-z0-9_-]{1,100}$' THEN
    RAISE EXCEPTION 'bad batch id' USING errcode = '22023';
  END IF;
  UPDATE private.ai_claude_batches AS b
  SET status = 'submitted', anthropic_batch_id = p_anthropic_id, submitted_at = now()
  WHERE b.id = p_batch AND b.status = 'reserved';
  RETURN FOUND;
END;
$$;

-- Anthropic never created the batch: give the room back. Only a batch that
-- was never accepted can be released.
CREATE OR REPLACE FUNCTION public.ai_claude_builder_release(p_batch uuid)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_batch private.ai_claude_batches;
BEGIN
  UPDATE private.ai_claude_batches AS b
  SET status = 'released', finished_at = now()
  WHERE b.id = p_batch AND b.status = 'reserved'
  RETURNING * INTO v_batch;
  IF v_batch.id IS NULL THEN
    RETURN false;
  END IF;
  UPDATE private.ai_claude_cycles AS c
  SET reserved_micros = greatest(c.reserved_micros - v_batch.reserved_micros, 0)
  WHERE c.cycle_start = v_batch.cycle_start;
  RETURN true;
END;
$$;

-- What the builder needs to know about one of its batches.
CREATE OR REPLACE FUNCTION public.ai_claude_builder_batch(p_batch uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_batch private.ai_claude_batches;
BEGIN
  SELECT * INTO v_batch FROM private.ai_claude_batches AS b WHERE b.id = p_batch;
  IF v_batch.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'unknown_batch');
  END IF;
  RETURN jsonb_build_object(
    'ok', true,
    'status', v_batch.status,
    'anthropic_batch_id', v_batch.anthropic_batch_id,
    'label', v_batch.label,
    'request_count', v_batch.request_count,
    'reserved_micros', v_batch.reserved_micros,
    'spent_micros', v_batch.spent_micros);
END;
$$;

-- Records what a finished batch really used. p_usage has one entry per
-- model: {model, input_tokens, output_tokens, cache_read_input_tokens,
-- cache_creation_5m_input_tokens, cache_creation_1h_input_tokens}, summed
-- over the requests that succeeded (errored, cancelled and expired requests
-- are not billed). Priced at batch rates; a one-hour cache write costs twice
-- the input price. Settles once.
CREATE OR REPLACE FUNCTION public.ai_claude_builder_settle(
  p_batch uuid, p_usage jsonb, p_succeeded integer, p_not_billed integer)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_batch private.ai_claude_batches;
  v_entry jsonb;
  v_model text;
  v_full bigint := 0;
  v_cost bigint;
  v_cap constant bigint := 10000000000;
BEGIN
  IF p_usage IS NULL OR jsonb_typeof(p_usage) <> 'array'
     OR jsonb_array_length(p_usage) > 8 THEN
    RAISE EXCEPTION 'usage must be a list of at most 8 models' USING errcode = '22023';
  END IF;
  IF p_succeeded IS NULL OR p_succeeded < 0 OR p_not_billed IS NULL OR p_not_billed < 0 THEN
    RAISE EXCEPTION 'counts must be zero or more' USING errcode = '22023';
  END IF;

  SELECT * INTO v_batch FROM private.ai_claude_batches AS b
  WHERE b.id = p_batch FOR UPDATE;
  IF v_batch.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'unknown_batch');
  END IF;
  IF v_batch.status = 'settled' THEN
    RETURN jsonb_build_object('ok', true, 'already_settled', true,
                              'cost_micros', v_batch.spent_micros);
  END IF;
  IF v_batch.status <> 'submitted' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_submitted');
  END IF;

  FOR v_entry IN SELECT e FROM jsonb_array_elements(p_usage) AS t(e) LOOP
    IF jsonb_typeof(v_entry) <> 'object' THEN
      RAISE EXCEPTION 'each entry must be an object' USING errcode = '22023';
    END IF;
    v_model := coalesce(nullif(left(v_entry ->> 'model', 64), ''), 'unknown');
    v_full := v_full + private.ai_claude_cost_micros(
      v_model,
      least(greatest(coalesce((v_entry ->> 'input_tokens')::bigint, 0), 0), v_cap)
        + 2 * least(greatest(coalesce((v_entry ->> 'cache_creation_1h_input_tokens')::bigint, 0), 0), v_cap),
      least(greatest(coalesce((v_entry ->> 'output_tokens')::bigint, 0), 0), v_cap),
      least(greatest(coalesce((v_entry ->> 'cache_read_input_tokens')::bigint, 0), 0), v_cap),
      least(greatest(coalesce((v_entry ->> 'cache_creation_5m_input_tokens')::bigint, 0), 0), v_cap));
  END LOOP;
  v_cost := (v_full + 1) / 2;

  UPDATE private.ai_claude_batches
  SET status = 'settled', spent_micros = v_cost, succeeded = p_succeeded,
      not_billed = p_not_billed, finished_at = now()
  WHERE id = v_batch.id;
  UPDATE private.ai_claude_cycles AS c
  SET reserved_micros = greatest(c.reserved_micros - v_batch.reserved_micros, 0),
      spent_micros = c.spent_micros + v_cost,
      requests = c.requests + p_succeeded
  WHERE c.cycle_start = v_batch.cycle_start;
  PERFORM private.ai_claude_add_use_spend(v_batch.cycle_start, 'content_builder', v_cost, p_succeeded);

  RETURN jsonb_build_object('ok', true, 'cost_micros', v_cost);
END;
$$;

REVOKE ALL ON FUNCTION public.ai_claude_builder_state(),
  public.ai_claude_builder_reserve(text, jsonb),
  public.ai_claude_builder_submitted(uuid, text),
  public.ai_claude_builder_release(uuid),
  public.ai_claude_builder_batch(uuid),
  public.ai_claude_builder_settle(uuid, jsonb, integer, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_claude_builder_state(),
  public.ai_claude_builder_reserve(text, jsonb),
  public.ai_claude_builder_submitted(uuid, text),
  public.ai_claude_builder_release(uuid),
  public.ai_claude_builder_batch(uuid),
  public.ai_claude_builder_settle(uuid, jsonb, integer, integer)
  TO service_role;

-- Spend this cycle for administrators: switches, totals, each use, and
-- batches still holding room.
CREATE OR REPLACE FUNCTION public.ai_claude_admin_summary()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_settings private.ai_claude_settings;
  v_cycle date := private.ai_claude_cycle_start();
  v_row private.ai_claude_cycles;
BEGIN
  IF NOT private.is_admin() THEN
    RAISE EXCEPTION 'administrators only' USING errcode = '42501';
  END IF;
  SELECT * INTO v_settings FROM private.ai_claude_settings WHERE id;
  SELECT * INTO v_row FROM private.ai_claude_cycles AS c WHERE c.cycle_start = v_cycle;
  RETURN jsonb_build_object(
    'master_on', private.site_feature_enabled('ai.claude'),
    'switch_on', private.site_feature_enabled('ai.managed_claude'),
    'free_ai_on', private.ai_claude_use_on('free_ai'),
    'builder_on', private.ai_claude_use_on('content_builder'),
    'model', v_settings.model,
    'cycle_start', v_cycle,
    'next_cycle', private.ai_claude_next_cycle(),
    'ceiling_micros', v_settings.cycle_ceiling_micros,
    'spent_micros', coalesce(v_row.spent_micros, 0),
    'reserved_micros', coalesce(v_row.reserved_micros, 0),
    'requests', coalesce(v_row.requests, 0),
    'by_use', coalesce((
      SELECT jsonb_object_agg(s.use_key, jsonb_build_object(
               'spent_micros', s.spent_micros, 'requests', s.requests))
      FROM private.ai_claude_use_spend AS s WHERE s.cycle_start = v_cycle), '{}'::jsonb),
    'open_batches', (SELECT count(*) FROM private.ai_claude_batches AS b
                     WHERE b.status IN ('reserved', 'submitted')),
    'paused_until', CASE WHEN v_settings.paused_until > now() THEN v_settings.paused_until END,
    'pause_reason', CASE WHEN v_settings.paused_until > now() THEN v_settings.pause_reason END);
END;
$$;

-- Ready for owner activation; both stay OFF. Server gates, the builder's
-- reservations and settlement, and the master gate on free AI are covered by
-- supabase/tests/claude_builder_test.sql and the claude-builder Deno tests.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('ai.claude', 'ai.claude_content_builder')
    AND c.release_ready = false
  FOR UPDATE
),
changed AS (
  UPDATE private.site_feature_controls c
  SET release_ready = true, revision = b.revision + 1, updated_at = now()
  FROM before b
  WHERE c.feature_key = b.feature_key
  RETURNING c.feature_key
)
INSERT INTO private.site_feature_change_audit
  (feature_key, actor_id, prior_enabled, next_enabled, prior_maturity,
   next_maturity, previous_revision, new_revision, reason)
SELECT b.feature_key, NULL, b.enabled, b.enabled, b.maturity, b.maturity,
       b.revision, b.revision + 1,
       'Master Claude gate and content builder wired (migration 20261213580000); '
       'switch left OFF for owner activation'
FROM before b JOIN changed USING (feature_key);
