-- MKT-302 paid acquisition: a server-side spend ceiling, built dark.
--
-- `marketing.paid_acquisition` stays OFF and not release-ready; this
-- migration changes neither value. The ceiling ships at 0.
--
-- What this is: the one door any future LearningApp code would have to pass
-- before it spends advertising money (public.paid_acquisition_admit). It
-- refuses while the switch is OFF, and refuses any amount that would take
-- total spend above the ceiling. With the ceiling at 0 it refuses everything.
--
-- What this is NOT: a control over an advertising account. Nothing in
-- LearningApp holds advertiser credentials or calls an advertiser API, and
-- nothing calls this function today. A campaign switched on by hand in an
-- ad account spends whatever that account allows, whatever this table says.
-- The independent controls are at the provider: paused campaigns, a hard
-- account and campaign budget, and a billing review.

CREATE TABLE IF NOT EXISTS private.paid_acquisition_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  max_spend_minor bigint NOT NULL DEFAULT 0 CHECK (max_spend_minor >= 0),
  currency text NOT NULL DEFAULT 'usd' CHECK (currency ~ '^[a-z]{3}$'),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO private.paid_acquisition_settings (id) VALUES (true)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.paid_acquisition_spend (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Chosen by the caller, so a retried request is counted once.
  idempotency_key text NOT NULL UNIQUE
    CHECK (idempotency_key ~ '^[A-Za-z0-9_.:-]{8,120}$'),
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL CHECK (currency ~ '^[a-z]{3}$'),
  purpose text NOT NULL CHECK (length(btrim(purpose)) BETWEEN 3 AND 120),
  recorded_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.paid_acquisition_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.paid_acquisition_spend ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.paid_acquisition_settings, private.paid_acquisition_spend
  FROM PUBLIC, anon, authenticated;

-- Ask before spending. Service role only. Answers:
--   {ok:false, code:'feature_off'}    switch OFF; nothing written
--   {ok:false, code:'invalid'}        bad arguments or a different currency
--   {ok:false, code:'over_budget', remaining_minor}
--   {ok:true,  code:'admitted'|'duplicate', remaining_minor}
CREATE OR REPLACE FUNCTION public.paid_acquisition_admit(
  p_idempotency_key text,
  p_amount_minor bigint,
  p_currency text,
  p_purpose text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_settings private.paid_acquisition_settings;
  v_spent bigint;
BEGIN
  IF NOT private.site_feature_enabled('marketing.paid_acquisition') THEN
    RETURN jsonb_build_object('ok', false, 'code', 'feature_off');
  END IF;
  IF p_idempotency_key IS NULL OR p_idempotency_key !~ '^[A-Za-z0-9_.:-]{8,120}$'
     OR p_amount_minor IS NULL OR p_amount_minor <= 0
     OR p_currency IS NULL OR p_currency !~ '^[A-Za-z]{3}$'
     OR p_purpose IS NULL OR length(btrim(p_purpose)) NOT BETWEEN 3 AND 120 THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid');
  END IF;

  -- One admission at a time, so two requests cannot both fit under the ceiling.
  SELECT * INTO v_settings FROM private.paid_acquisition_settings WHERE id FOR UPDATE;
  IF lower(p_currency) <> v_settings.currency THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid');
  END IF;

  SELECT coalesce(sum(s.amount_minor), 0) INTO v_spent FROM private.paid_acquisition_spend s;

  IF EXISTS (SELECT 1 FROM private.paid_acquisition_spend s
              WHERE s.idempotency_key = p_idempotency_key) THEN
    RETURN jsonb_build_object('ok', true, 'code', 'duplicate',
      'remaining_minor', greatest(v_settings.max_spend_minor - v_spent, 0));
  END IF;

  IF v_spent + p_amount_minor > v_settings.max_spend_minor THEN
    RETURN jsonb_build_object('ok', false, 'code', 'over_budget',
      'remaining_minor', greatest(v_settings.max_spend_minor - v_spent, 0));
  END IF;

  INSERT INTO private.paid_acquisition_spend (idempotency_key, amount_minor, currency, purpose)
  VALUES (p_idempotency_key, p_amount_minor, lower(p_currency), btrim(p_purpose));

  RETURN jsonb_build_object('ok', true, 'code', 'admitted',
    'remaining_minor', v_settings.max_spend_minor - v_spent - p_amount_minor);
END;
$$;
REVOKE ALL ON FUNCTION public.paid_acquisition_admit(text, bigint, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.paid_acquisition_admit(text, bigint, text, text)
  TO service_role;
