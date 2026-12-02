-- MKT-204 business summary: admins record and correct operating costs from
-- the admin screen (/admin/support), instead of typing SQL.
--
-- Admin-only bookkeeping. No learner surface, no outside service, no money
-- moved, and no switch value changed. The figures are what an admin typed;
-- nothing checks them against a bank or an invoice.
--
-- A mistaken entry is not edited or erased: it is moved to a "removed" table
-- with the reason, so the summary stops counting it and the history stays.
-- Neither table holds a user column.

CREATE TABLE IF NOT EXISTS private.operating_cost_removed (
  id bigint PRIMARY KEY,
  cost_month date NOT NULL,
  category text NOT NULL,
  amount_minor bigint NOT NULL,
  currency text NOT NULL,
  note text NOT NULL,
  recorded_at timestamptz NOT NULL,
  removed_at timestamptz NOT NULL DEFAULT now(),
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 8 AND 200)
);
ALTER TABLE private.operating_cost_removed ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.operating_cost_removed FROM PUBLIC, anon, authenticated;

-- Record one cost. p_month is 'YYYY-MM'. The amount is in the currency's
-- smallest unit (cents). Refuses a month after next month, and amounts of 0
-- or above 100,000,000 (a guard against a slipped decimal point).
CREATE OR REPLACE FUNCTION public.admin_record_operating_cost(
  p_month text,
  p_category text,
  p_amount_minor bigint,
  p_currency text,
  p_note text DEFAULT ''
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_month date;
  v_currency text := lower(btrim(coalesce(p_currency, '')));
  v_note text := btrim(coalesce(p_note, ''));
  v_row private.operating_cost_entries;
BEGIN
  IF auth.uid() IS NULL OR NOT private.is_admin() THEN
    RAISE EXCEPTION 'Not authorized to record a cost' USING ERRCODE = '42501';
  END IF;

  IF p_month IS NULL OR p_month !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' THEN
    RAISE EXCEPTION 'Month must look like 2026-12' USING ERRCODE = '22023';
  END IF;
  v_month := to_date(p_month || '-01', 'YYYY-MM-DD');
  IF v_month < DATE '2024-01-01' THEN
    RAISE EXCEPTION 'Month is before 2024' USING ERRCODE = '22023';
  END IF;
  IF v_month > (date_trunc('month', now() AT TIME ZONE 'utc') + interval '1 month')::date THEN
    RAISE EXCEPTION 'Month is too far in the future' USING ERRCODE = '22023';
  END IF;
  IF p_category IS NULL OR p_category NOT IN (
    'hosting', 'domain', 'ai', 'email', 'legal', 'tools', 'advertising', 'other'
  ) THEN
    RAISE EXCEPTION 'Unknown cost category' USING ERRCODE = '22023';
  END IF;
  IF p_amount_minor IS NULL OR p_amount_minor < 1 OR p_amount_minor > 100000000 THEN
    RAISE EXCEPTION 'Amount must be above 0 and at most 100000000 in the smallest unit'
      USING ERRCODE = '22023';
  END IF;
  IF v_currency !~ '^[a-z]{3}$' THEN
    RAISE EXCEPTION 'Currency must be a three-letter code' USING ERRCODE = '22023';
  END IF;
  IF length(v_note) > 200 THEN
    RAISE EXCEPTION 'Note is longer than 200 characters' USING ERRCODE = '22023';
  END IF;

  INSERT INTO private.operating_cost_entries (cost_month, category, amount_minor, currency, note)
  VALUES (v_month, p_category, p_amount_minor, v_currency, v_note)
  RETURNING * INTO v_row;

  RETURN jsonb_build_object(
    'id', v_row.id,
    'month', to_char(v_row.cost_month, 'YYYY-MM'),
    'category', v_row.category,
    'amount_minor', v_row.amount_minor,
    'currency', v_row.currency,
    'note', v_row.note,
    'recorded_at', v_row.recorded_at);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_record_operating_cost(text, text, bigint, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_record_operating_cost(text, text, bigint, text, text)
  TO authenticated, service_role;

-- The entries the summary counts, newest month first.
CREATE OR REPLACE FUNCTION public.admin_list_operating_costs(p_limit integer DEFAULT 50)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_entries jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT private.is_admin() THEN
    RAISE EXCEPTION 'Not authorized to read recorded costs' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.month DESC, r.id DESC), '[]'::jsonb)
  INTO v_entries
  FROM (
    SELECT e.id,
           to_char(e.cost_month, 'YYYY-MM') AS month,
           e.category,
           e.amount_minor,
           e.currency,
           e.note,
           e.recorded_at
    FROM private.operating_cost_entries e
    ORDER BY e.cost_month DESC, e.id DESC
    LIMIT v_limit
  ) r;

  RETURN jsonb_build_object(
    'entries', v_entries,
    'total', (SELECT count(*)::int FROM private.operating_cost_entries),
    'removed', (SELECT count(*)::int FROM private.operating_cost_removed));
END;
$$;
REVOKE ALL ON FUNCTION public.admin_list_operating_costs(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_operating_costs(integer)
  TO authenticated, service_role;

-- Take a mistaken entry out of the totals, keeping it and the reason.
-- Returns false when there is no such entry.
CREATE OR REPLACE FUNCTION public.admin_remove_operating_cost(p_id bigint, p_reason text)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_reason text := btrim(coalesce(p_reason, ''));
  v_row private.operating_cost_entries;
BEGIN
  IF auth.uid() IS NULL OR NOT private.is_admin() THEN
    RAISE EXCEPTION 'Not authorized to remove a cost' USING ERRCODE = '42501';
  END IF;
  IF length(v_reason) < 8 OR length(v_reason) > 200 THEN
    RAISE EXCEPTION 'Give a reason of 8 to 200 characters' USING ERRCODE = '22023';
  END IF;

  DELETE FROM private.operating_cost_entries e WHERE e.id = p_id RETURNING * INTO v_row;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO private.operating_cost_removed
    (id, cost_month, category, amount_minor, currency, note, recorded_at, reason)
  VALUES
    (v_row.id, v_row.cost_month, v_row.category, v_row.amount_minor, v_row.currency,
     v_row.note, v_row.recorded_at, v_reason);
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_remove_operating_cost(bigint, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_remove_operating_cost(bigint, text)
  TO authenticated, service_role;
