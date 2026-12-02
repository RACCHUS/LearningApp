-- MKT-103 voluntary support and MKT-204 business summary, built dark.
--
-- `support.donations` stays OFF and not release-ready. This migration changes
-- neither value, so nothing here can be switched on from the admin panel.
--
-- * Learners never pay inside LearningApp. When the switch is on, the app
--   shows one link to a payment page hosted by the provider (Stripe Payment
--   Links). No card data, name, email or address reaches this database.
-- * The Edge Function `support-webhook` checks the provider's signature and
--   then calls public.support_record_event (service role only). A redirect
--   or anything the browser says is never treated as proof of payment.
-- * The ledger stores money events only: provider ids, amount, currency,
--   time. It has no user column, so it holds nothing about a learner.
-- * With the switch OFF: no link is returned and no event is recorded.
--   Admins can still read what was recorded earlier.
-- * Processor fees are not in these events and are not recorded. Take them
--   from the provider's payout report.

CREATE TABLE IF NOT EXISTS private.support_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  -- Hosted payment page. Only Stripe's own payment-link hosts are accepted,
  -- so a mistake here cannot send learners to an arbitrary site.
  checkout_url text CHECK (
    checkout_url IS NULL
    OR checkout_url ~ '^https://(buy|donate)[.]stripe[.]com/[A-Za-z0-9_-]{1,200}$'
  ),
  updated_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO private.support_settings (id) VALUES (true)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.support_ledger (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  provider text NOT NULL CHECK (provider = 'stripe'),
  -- The provider's event id. Unique, so a replayed or retried webhook is
  -- recorded once.
  provider_event_id text NOT NULL
    CHECK (provider_event_id ~ '^[A-Za-z0-9_]{1,255}$'),
  kind text NOT NULL CHECK (kind IN (
    'payment', 'refund', 'dispute_withdrawn', 'dispute_reinstated',
    'recurring_started', 'recurring_cancelled'
  )),
  -- The charge, dispute or subscription the event is about.
  provider_object_id text NOT NULL
    CHECK (provider_object_id ~ '^[A-Za-z0-9_]{1,255}$'),
  -- Smallest currency unit. For a refund this is the amount this event
  -- added; `cumulative_minor` is the provider's running total for the charge.
  amount_minor bigint NOT NULL CHECK (amount_minor >= 0),
  cumulative_minor bigint CHECK (cumulative_minor IS NULL OR cumulative_minor >= 0),
  currency text NOT NULL CHECK (currency ~ '^[a-z]{3}$'),
  -- false for the provider's test mode. Test events never count as money.
  live boolean NOT NULL,
  occurred_at timestamptz NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provider, provider_event_id)
);
CREATE INDEX IF NOT EXISTS support_ledger_object_idx
  ON private.support_ledger (provider_object_id, kind);

-- Operating costs are typed in by the owner (SQL editor or a reviewed
-- migration). There is no write function: nothing in the app adds a cost.
CREATE TABLE IF NOT EXISTS private.operating_cost_entries (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  cost_month date NOT NULL CHECK (extract(day FROM cost_month) = 1),
  category text NOT NULL CHECK (category IN (
    'hosting', 'domain', 'ai', 'email', 'legal', 'tools', 'advertising', 'other'
  )),
  amount_minor bigint NOT NULL CHECK (amount_minor >= 0),
  currency text NOT NULL CHECK (currency ~ '^[a-z]{3}$'),
  note text NOT NULL DEFAULT '' CHECK (length(note) <= 200),
  recorded_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.support_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.support_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.operating_cost_entries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.support_settings, private.support_ledger,
  private.operating_cost_entries FROM PUBLIC, anon, authenticated;

-- The link a learner may follow. Returns nothing useful while OFF or while
-- no payment page is set.
CREATE OR REPLACE FUNCTION public.get_support_link()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_url text;
BEGIN
  IF NOT private.site_feature_enabled('support.donations') THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;
  SELECT s.checkout_url INTO v_url FROM private.support_settings s WHERE s.id;
  IF v_url IS NULL THEN
    RETURN jsonb_build_object('enabled', false);
  END IF;
  RETURN jsonb_build_object('enabled', true, 'url', v_url);
END;
$$;
REVOKE ALL ON FUNCTION public.get_support_link() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_support_link() TO anon, authenticated, service_role;

-- Record one verified provider event (Edge Function only, after it has
-- checked the signature). Returns 'feature_off', 'recorded', 'duplicate' or
-- 'invalid'. While OFF it writes nothing.
CREATE OR REPLACE FUNCTION public.support_record_event(
  p_provider text,
  p_event_id text,
  p_kind text,
  p_object_id text,
  p_amount_minor bigint,
  p_currency text,
  p_live boolean,
  p_occurred_at timestamptz
)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_amount bigint := p_amount_minor;
  v_cumulative bigint;
  v_previous bigint;
  v_inserted integer;
BEGIN
  IF NOT private.site_feature_enabled('support.donations') THEN
    RETURN 'feature_off';
  END IF;
  IF p_provider IS NULL OR p_event_id IS NULL OR p_kind IS NULL
     OR p_object_id IS NULL OR p_amount_minor IS NULL OR p_currency IS NULL
     OR p_live IS NULL OR p_occurred_at IS NULL THEN
    RETURN 'invalid';
  END IF;

  IF p_kind = 'refund' THEN
    -- The provider reports the running total refunded on a charge. Store
    -- only what this event adds, so partial refunds are not counted twice
    -- and events arriving out of order still sum to the latest total.
    PERFORM pg_advisory_xact_lock(hashtextextended('support_ledger:' || p_object_id, 0));
    SELECT coalesce(max(l.cumulative_minor), 0) INTO v_previous
    FROM private.support_ledger l
    WHERE l.provider = p_provider
      AND l.provider_object_id = p_object_id
      AND l.kind = 'refund';
    v_cumulative := p_amount_minor;
    v_amount := greatest(p_amount_minor - v_previous, 0);
  END IF;

  BEGIN
    INSERT INTO private.support_ledger (
      provider, provider_event_id, kind, provider_object_id, amount_minor,
      cumulative_minor, currency, live, occurred_at
    ) VALUES (
      p_provider, p_event_id, p_kind, p_object_id, v_amount,
      v_cumulative, lower(p_currency), p_live, p_occurred_at
    )
    ON CONFLICT (provider, provider_event_id) DO NOTHING;
    GET DIAGNOSTICS v_inserted = ROW_COUNT;
  EXCEPTION WHEN check_violation THEN
    RETURN 'invalid';
  END;

  RETURN CASE WHEN v_inserted = 1 THEN 'recorded' ELSE 'duplicate' END;
END;
$$;
REVOKE ALL ON FUNCTION public.support_record_event(
  text, text, text, text, bigint, text, boolean, timestamptz
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.support_record_event(
  text, text, text, text, bigint, text, boolean, timestamptz
) TO service_role;

-- Admin summary: recorded support by month and currency, recorded costs,
-- and what is not recorded. Readable while the switch is OFF, so earlier
-- records stay visible. Test-mode events are counted apart and never summed.
CREATE OR REPLACE FUNCTION public.admin_support_summary()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_months jsonb;
  v_costs jsonb;
  v_recurring jsonb;
  v_test_events integer;
  v_last timestamptz;
  v_url_set boolean;
BEGIN
  IF auth.uid() IS NULL OR NOT private.is_admin() THEN
    RAISE EXCEPTION 'Not authorized to read the support summary'
      USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(to_jsonb(m) ORDER BY m.month DESC, m.currency), '[]'::jsonb)
  INTO v_months
  FROM (
    SELECT to_char(date_trunc('month', l.occurred_at AT TIME ZONE 'utc'), 'YYYY-MM') AS month,
           l.currency,
           count(*) FILTER (WHERE l.kind = 'payment')::int AS payments,
           coalesce(sum(l.amount_minor) FILTER (WHERE l.kind = 'payment'), 0)::bigint AS gross_minor,
           coalesce(sum(l.amount_minor) FILTER (WHERE l.kind = 'refund'), 0)::bigint AS refunded_minor,
           coalesce(sum(l.amount_minor) FILTER (WHERE l.kind = 'dispute_withdrawn'), 0)::bigint
             AS dispute_withdrawn_minor,
           coalesce(sum(l.amount_minor) FILTER (WHERE l.kind = 'dispute_reinstated'), 0)::bigint
             AS dispute_reinstated_minor,
           (coalesce(sum(l.amount_minor) FILTER (WHERE l.kind IN ('payment', 'dispute_reinstated')), 0)
            - coalesce(sum(l.amount_minor) FILTER (WHERE l.kind IN ('refund', 'dispute_withdrawn')), 0)
           )::bigint AS net_before_fees_minor
    FROM private.support_ledger l
    WHERE l.live
      AND l.kind IN ('payment', 'refund', 'dispute_withdrawn', 'dispute_reinstated')
    GROUP BY 1, 2
  ) m;

  SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.month DESC, c.currency), '[]'::jsonb)
  INTO v_costs
  FROM (
    SELECT to_char(e.cost_month, 'YYYY-MM') AS month,
           e.currency,
           sum(e.amount_minor)::bigint AS cost_minor
    FROM private.operating_cost_entries e
    GROUP BY 1, 2
  ) c;

  SELECT jsonb_build_object(
           'started', count(*) FILTER (WHERE l.kind = 'recurring_started'),
           'cancelled', count(*) FILTER (WHERE l.kind = 'recurring_cancelled'))
  INTO v_recurring
  FROM private.support_ledger l
  WHERE l.live;

  SELECT count(*)::int INTO v_test_events FROM private.support_ledger l WHERE NOT l.live;
  SELECT max(l.received_at) INTO v_last FROM private.support_ledger l WHERE l.live;
  SELECT s.checkout_url IS NOT NULL INTO v_url_set FROM private.support_settings s WHERE s.id;

  RETURN jsonb_build_object(
    'switch_on', private.site_feature_enabled('support.donations'),
    'payment_page_set', coalesce(v_url_set, false),
    'months', v_months,
    'costs', v_costs,
    'recurring', v_recurring,
    'test_events', v_test_events,
    'last_event_at', v_last,
    'not_recorded', jsonb_build_array(
      jsonb_build_object(
        'measure', 'Processor fees',
        'reason', 'not in the provider events; take them from the payout report'),
      jsonb_build_object(
        'measure', 'Dispute fees',
        'reason', 'not in the provider events'),
      jsonb_build_object(
        'measure', 'Sponsor and paid-link income',
        'reason', 'no source connected'),
      jsonb_build_object(
        'measure', 'Payouts to the bank',
        'reason', 'not reconciled here; compare with the provider')
    )
  );
END;
$$;
REVOKE ALL ON FUNCTION public.admin_support_summary() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_support_summary() TO authenticated, service_role;

-- Admin export of ledger rows, newest first, for audit.
CREATE OR REPLACE FUNCTION public.admin_support_ledger(
  p_limit integer DEFAULT 200,
  p_before_id bigint DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT private.is_admin() THEN
    RAISE EXCEPTION 'Not authorized to read the support ledger'
      USING ERRCODE = '42501';
  END IF;
  RETURN (
    SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.id DESC), '[]'::jsonb)
    FROM (
      SELECT l.id, l.provider, l.provider_event_id, l.kind, l.provider_object_id,
             l.amount_minor, l.cumulative_minor, l.currency, l.live,
             l.occurred_at, l.received_at
      FROM private.support_ledger l
      WHERE p_before_id IS NULL OR l.id < p_before_id
      ORDER BY l.id DESC
      LIMIT least(greatest(coalesce(p_limit, 200), 1), 1000)
    ) r
  );
END;
$$;
REVOKE ALL ON FUNCTION public.admin_support_ledger(integer, bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_support_ledger(integer, bigint) TO authenticated, service_role;
