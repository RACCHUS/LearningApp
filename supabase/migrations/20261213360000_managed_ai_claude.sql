-- ai.managed_claude: Claude (Anthropic) as a provider for free AI, next to
-- Gemini, paid from the owner's Claude Max monthly API credit
-- (docs/product/CLAUDE_MANAGED_AI_PLAN.md).
--
-- * The Edge Function `managed-ai-generate` holds the key (ANTHROPIC_API_KEY
--   secret). Browsers never see it.
-- * Every Claude call is admitted twice: first by public.ai_managed_admit
--   (sign-in, child profile, ai.managed, learner and shared daily caps), then
--   here by public.ai_claude_reserve (ai.managed_claude, Claude pause, the
--   learner's Claude cap, the spend ceiling for the credit cycle). With the
--   switch OFF the function never calls Anthropic: zero cost.
-- * Spend is reserved at the worst case before the call, under a row lock,
--   so parallel requests cannot pass the ceiling. After the call the real
--   usage is priced and recorded, and the reservation released.
-- * The cycle follows the Max credit, not the calendar month. The plan renews
--   on the 24th; the app cycle starts on the 25th (UTC) so it never starts
--   before the credit has refreshed.
-- * Only counts and token totals are stored: no prompts, replies or content.
--
-- The switch is seeded OFF; release_ready is set at the end, after the local
-- walk, so the owner can turn it on from the admin panel. Turning it on in
-- production needs the owner's yes.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('ai.managed_claude', 'Claude for free AI', 'AI', 'operational', false, 'experimental', false,
  'Free AI uses Claude (Anthropic) on the owner''s Max API credit, within a spend ceiling per credit cycle; needs ai.managed')
ON CONFLICT (feature_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.ai_claude_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  model text NOT NULL DEFAULT 'claude-sonnet-5-5'
    CHECK (model IN ('claude-sonnet-5-5', 'claude-haiku-5-5', 'claude-opus-5-5')),
  effort text NOT NULL DEFAULT 'low' CHECK (effort IN ('low', 'medium', 'high')),
  max_output_tokens integer NOT NULL DEFAULT 8192
    CHECK (max_output_tokens BETWEEN 1024 AND 16000),
  -- Owner decision 2026-12-09: $80 of the $100 Max credit.
  cycle_ceiling_micros bigint NOT NULL DEFAULT 80000000
    CHECK (cycle_ceiling_micros BETWEEN 0 AND 100000000),
  cycle_anchor_day smallint NOT NULL DEFAULT 25 CHECK (cycle_anchor_day BETWEEN 1 AND 28),
  per_user_daily_limit integer NOT NULL DEFAULT 5 CHECK (per_user_daily_limit BETWEEN 0 AND 1000),
  provider_order text NOT NULL DEFAULT 'claude_first'
    CHECK (provider_order IN ('claude_first', 'gemini_first')),
  paused_until timestamptz,
  pause_reason text CHECK (pause_reason IN ('ceiling', 'provider_credit')),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO private.ai_claude_settings (id) VALUES (true) ON CONFLICT (id) DO NOTHING;

-- Anthropic list prices in micro-dollars per million tokens (checked
-- 2026-12-09). Includes the models a refusal fallback may run on.
CREATE TABLE IF NOT EXISTS private.ai_claude_prices (
  model text PRIMARY KEY CHECK (length(model) BETWEEN 1 AND 64),
  input_micros bigint NOT NULL CHECK (input_micros >= 0),
  output_micros bigint NOT NULL CHECK (output_micros >= 0),
  cache_read_micros bigint NOT NULL CHECK (cache_read_micros >= 0),
  cache_write_micros bigint NOT NULL CHECK (cache_write_micros >= 0)
);
INSERT INTO private.ai_claude_prices VALUES
  ('claude-haiku-5-5',     100000,   500000,  10000,  125000),
  ('claude-sonnet-5-5',   2000000, 10000000, 100000, 2500000),
  ('claude-sonnet-5',     2000000, 10000000, 200000, 2500000),
  ('claude-opus-5-5',     4000000, 20000000, 200000, 5000000),
  ('claude-opus-5',       5000000, 25000000, 500000, 6250000),
  ('claude-opus-4-8',     5000000, 25000000, 500000, 6250000)
ON CONFLICT (model) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.ai_claude_cycles (
  cycle_start date PRIMARY KEY,
  reserved_micros bigint NOT NULL DEFAULT 0 CHECK (reserved_micros >= 0),
  spent_micros bigint NOT NULL DEFAULT 0 CHECK (spent_micros >= 0),
  requests integer NOT NULL DEFAULT 0 CHECK (requests >= 0)
);

CREATE TABLE IF NOT EXISTS private.ai_claude_reservations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  usage_day date NOT NULL,
  cycle_start date NOT NULL REFERENCES private.ai_claude_cycles (cycle_start),
  reserved_micros bigint NOT NULL CHECK (reserved_micros > 0),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ai_claude_reservations_created_idx
  ON private.ai_claude_reservations (created_at);
CREATE INDEX IF NOT EXISTS ai_claude_reservations_user_idx
  ON private.ai_claude_reservations (user_id);
CREATE INDEX IF NOT EXISTS ai_claude_reservations_cycle_idx
  ON private.ai_claude_reservations (cycle_start);

ALTER TABLE private.ai_managed_usage
  ADD COLUMN IF NOT EXISTS claude_requests integer NOT NULL DEFAULT 0
    CHECK (claude_requests >= 0);

REVOKE ALL ON TABLE private.ai_claude_settings, private.ai_claude_prices,
  private.ai_claude_cycles, private.ai_claude_reservations
  FROM PUBLIC, anon, authenticated;

-- First day of the credit cycle that contains p_at (UTC calendar).
CREATE OR REPLACE FUNCTION private.ai_claude_cycle_start(p_at timestamptz DEFAULT now())
RETURNS date LANGUAGE plpgsql STABLE SET search_path = ''
AS $$
DECLARE
  v_anchor integer := coalesce(
    (SELECT s.cycle_anchor_day FROM private.ai_claude_settings AS s WHERE s.id), 25);
  v_day date := (p_at AT TIME ZONE 'UTC')::date;
  v_this date := make_date(extract(year FROM v_day)::integer,
                           extract(month FROM v_day)::integer, v_anchor);
BEGIN
  IF v_day >= v_this THEN
    RETURN v_this;
  END IF;
  RETURN (v_this - interval '1 month')::date;
END;
$$;

CREATE OR REPLACE FUNCTION private.ai_claude_next_cycle(p_at timestamptz DEFAULT now())
RETURNS timestamptz LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT ((private.ai_claude_cycle_start(p_at) + interval '1 month')::date)::timestamp
         AT TIME ZONE 'UTC'
$$;

-- Cost of one usage entry in micro-dollars, rounded up. An unknown model is
-- priced at the most expensive listed rate, never at zero.
CREATE OR REPLACE FUNCTION private.ai_claude_cost_micros(
  p_model text, p_input bigint, p_output bigint, p_cache_read bigint, p_cache_write bigint)
RETURNS bigint LANGUAGE sql STABLE SET search_path = ''
AS $$
  WITH p AS (
    SELECT coalesce(
             (SELECT pr.input_micros FROM private.ai_claude_prices AS pr WHERE pr.model = p_model),
             (SELECT max(pr.input_micros) FROM private.ai_claude_prices AS pr)) AS i,
           coalesce(
             (SELECT pr.output_micros FROM private.ai_claude_prices AS pr WHERE pr.model = p_model),
             (SELECT max(pr.output_micros) FROM private.ai_claude_prices AS pr)) AS o,
           coalesce(
             (SELECT pr.cache_read_micros FROM private.ai_claude_prices AS pr WHERE pr.model = p_model),
             (SELECT max(pr.cache_read_micros) FROM private.ai_claude_prices AS pr)) AS r,
           coalesce(
             (SELECT pr.cache_write_micros FROM private.ai_claude_prices AS pr WHERE pr.model = p_model),
             (SELECT max(pr.cache_write_micros) FROM private.ai_claude_prices AS pr)) AS w
  )
  SELECT ceil((greatest(p_input, 0)::numeric * p.i
             + greatest(p_output, 0)::numeric * p.o
             + greatest(p_cache_read, 0)::numeric * p.r
             + greatest(p_cache_write, 0)::numeric * p.w) / 1000000)::bigint
  FROM p
$$;

-- Releases reservations whose call never settled (the function crashed or
-- timed out). The learner's Claude request is not refunded.
CREATE OR REPLACE FUNCTION private.ai_claude_release_stale(p_older_than interval DEFAULT interval '15 minutes')
RETURNS integer LANGUAGE plpgsql VOLATILE SET search_path = ''
AS $$
DECLARE
  v_count integer := 0;
  r record;
BEGIN
  FOR r IN
    DELETE FROM private.ai_claude_reservations AS x
    WHERE x.created_at < now() - p_older_than
    RETURNING x.cycle_start, x.reserved_micros
  LOOP
    UPDATE private.ai_claude_cycles AS c
    SET reserved_micros = greatest(c.reserved_micros - r.reserved_micros, 0)
    WHERE c.cycle_start = r.cycle_start;
    v_count := v_count + 1;
  END LOOP;
  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION private.ai_claude_cycle_start(timestamptz),
  private.ai_claude_next_cycle(timestamptz),
  private.ai_claude_cost_micros(text, bigint, bigint, bigint, bigint),
  private.ai_claude_release_stale(interval)
  FROM PUBLIC, anon, authenticated;

-- Which providers to try, in order (Edge Function only).
CREATE OR REPLACE FUNCTION public.ai_managed_route()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  RETURN jsonb_build_object(
    'claude_on', private.site_feature_enabled('ai.managed')
                 AND private.site_feature_enabled('ai.managed_claude'),
    'order', coalesce((SELECT s.provider_order FROM private.ai_claude_settings AS s
                       WHERE s.id), 'claude_first'));
END;
$$;

-- Admission for one Claude call, after public.ai_managed_admit said yes.
-- Checks again everything that keeps Claude closed, so it is safe on its own.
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
  IF NOT (private.site_feature_enabled('ai.managed')
          AND private.site_feature_enabled('ai.managed_claude')) THEN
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

  -- The learner's Claude requests today (same Pacific day as the free-AI cap).
  INSERT INTO private.ai_managed_usage AS u (user_id, usage_day, requests)
  VALUES (p_user, v_day, 0) ON CONFLICT (user_id, usage_day) DO NOTHING;
  SELECT u.claude_requests INTO v_mine FROM private.ai_managed_usage AS u
  WHERE u.user_id = p_user AND u.usage_day = v_day FOR UPDATE;
  IF v_mine >= v_settings.per_user_daily_limit THEN
    RETURN jsonb_build_object('ok', false, 'code', 'user_limit',
                              'resumes_at', private.ai_managed_next_reset());
  END IF;

  -- Worst case: a prompt of p_prompt_chars at one token per two characters
  -- plus 2,000 tokens of framing, the full output, twice (a refusal fallback
  -- can run a second attempt).
  v_input_tokens := ceil(p_prompt_chars / 2.0)::bigint + 2000;
  v_reserve := 2 * private.ai_claude_cost_micros(
    v_settings.model, v_input_tokens, v_settings.max_output_tokens, 0, 0);

  v_cycle := private.ai_claude_cycle_start();
  INSERT INTO private.ai_claude_cycles AS c (cycle_start) VALUES (v_cycle)
  ON CONFLICT (cycle_start) DO NOTHING;
  SELECT * INTO v_row FROM private.ai_claude_cycles AS c
  WHERE c.cycle_start = v_cycle FOR UPDATE;

  IF v_row.spent_micros + v_reserve > v_settings.cycle_ceiling_micros THEN
    -- Used up for this cycle: pause Claude until the next one.
    UPDATE private.ai_claude_settings
    SET paused_until = private.ai_claude_next_cycle(), pause_reason = 'ceiling',
        updated_at = now()
    WHERE id;
    RETURN jsonb_build_object('ok', false, 'code', 'budget',
                              'resumes_at', private.ai_claude_next_cycle());
  END IF;
  IF v_row.spent_micros + v_row.reserved_micros + v_reserve > v_settings.cycle_ceiling_micros THEN
    -- Room is held by calls in flight; try again shortly.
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

-- Records what a finished call really used. p_usage is the list of attempts
-- (usage.iterations, or the top-level usage as a single entry).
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

  INSERT INTO public.usage_events (user_id, service_type, quantity, provider, metadata)
  VALUES (v_res.user_id, 'ai_tokens', greatest(v_in + v_out + v_cr + v_cw, 1)::integer,
          'anthropic',
          jsonb_build_object('models', to_jsonb(v_models), 'input_tokens', v_in,
                             'output_tokens', v_out, 'cache_read_input_tokens', v_cr,
                             'cache_creation_input_tokens', v_cw, 'cost_micros', v_cost));

  RETURN jsonb_build_object('ok', true, 'cost_micros', v_cost);
END;
$$;

-- A call that Anthropic did not bill (no reply, rate limit, outage):
-- give back the reserved room and, if asked, the learner's Claude request.
CREATE OR REPLACE FUNCTION public.ai_claude_release(p_reservation uuid, p_refund boolean)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_res private.ai_claude_reservations;
BEGIN
  DELETE FROM private.ai_claude_reservations AS x WHERE x.id = p_reservation
  RETURNING * INTO v_res;
  IF v_res.id IS NULL THEN
    RETURN;
  END IF;
  UPDATE private.ai_claude_cycles AS c
  SET reserved_micros = greatest(c.reserved_micros - v_res.reserved_micros, 0)
  WHERE c.cycle_start = v_res.cycle_start;
  IF coalesce(p_refund, false) THEN
    UPDATE private.ai_managed_usage AS u
    SET claude_requests = greatest(u.claude_requests - 1, 0)
    WHERE u.user_id = v_res.user_id AND u.usage_day = v_res.usage_day;
  END IF;
END;
$$;

-- Anthropic said the credit balance is too low. Pause Claude for six hours,
-- then try again: the Max credit may have refreshed by then. A refused call
-- costs nothing, so the retry is free.
CREATE OR REPLACE FUNCTION public.ai_claude_record_credit_stop()
RETURNS timestamptz LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_until timestamptz := now() + interval '6 hours';
BEGIN
  UPDATE private.ai_claude_settings
  SET paused_until = v_until, pause_reason = 'provider_credit', updated_at = now()
  WHERE id;
  RETURN v_until;
END;
$$;

REVOKE ALL ON FUNCTION public.ai_managed_route(), public.ai_claude_reserve(uuid, integer),
  public.ai_claude_settle(uuid, jsonb), public.ai_claude_release(uuid, boolean),
  public.ai_claude_record_credit_stop()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_managed_route(), public.ai_claude_reserve(uuid, integer),
  public.ai_claude_settle(uuid, jsonb), public.ai_claude_release(uuid, boolean),
  public.ai_claude_record_credit_stop()
  TO service_role;

-- Spend this cycle, for administrators (read in the SQL editor or the app).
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
    'switch_on', private.site_feature_enabled('ai.managed_claude'),
    'model', v_settings.model,
    'cycle_start', v_cycle,
    'next_cycle', private.ai_claude_next_cycle(),
    'ceiling_micros', v_settings.cycle_ceiling_micros,
    'spent_micros', coalesce(v_row.spent_micros, 0),
    'reserved_micros', coalesce(v_row.reserved_micros, 0),
    'requests', coalesce(v_row.requests, 0),
    'paused_until', CASE WHEN v_settings.paused_until > now() THEN v_settings.paused_until END,
    'pause_reason', CASE WHEN v_settings.paused_until > now() THEN v_settings.pause_reason END);
END;
$$;
REVOKE ALL ON FUNCTION public.ai_claude_admin_summary() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ai_claude_admin_summary() TO authenticated;

-- What the signed-in learner sees before asking (20261120010000), plus
-- whether Claude may answer, so the first-use notice names the right
-- provider. No other user's data.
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
    'claude', private.site_feature_enabled('ai.managed_claude')
  );
END;
$$;
REVOKE ALL ON FUNCTION public.ai_managed_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ai_managed_status() TO authenticated;

-- Ready for owner activation; still OFF. Walked locally on 2026-12-09
-- against a stand-in Anthropic endpoint: guest refused, signed-in reply
-- settled and recorded, OFF made no request, credit stop and ceiling paused.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'ai.managed_claude' AND c.release_ready = false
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
       'Server gate, spend ceiling, reservations and provider order wired '
       '(migration 20261213360000); switch left OFF for owner activation'
FROM before b JOIN changed USING (feature_key);
