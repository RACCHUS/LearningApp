-- Ask us to add this (plan LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md
-- §5.3, §5.4, §16; build step FIO-6).
--
-- 1. Switch content.goal_finder_requests, seeded OFF. While it is off the
--    request call refuses before it reads or writes anything, and the two
--    learner reads return an empty list without touching a table.
-- 2. private.goal_finder_needs: the owner's review list, one row per need.
--    A need is what the request was about: a job (O*NET/SOC code), a field
--    of study (CIP code), a goal (a public goal's id), a question-map answer
--    (the picked tile ids) or plain search words. Repeated requests are
--    counted on the need (request_count).
-- 3. private.goal_finder_requests: one row per request. It keeps only the
--    words (at most 120 characters, no links) and the path the learner came
--    from (at most 200 characters, built by the app from fixed labels).
--    Visitors with no session: nothing about who they are (no account, no
--    device id, no IP). Guests and signed-in learners: their account, so
--    the per-account limit works and signed-in learners can be told what
--    happened; deleting the account deletes their requests. These are
--    content requests, not analytics: the analytics notice is unchanged.
-- 4. private.goal_finder_need_links (§5.3): what was made or brought in for
--    a need (a goal, a public lesson or a catalog outside resource). Linking
--    marks the need made. public.get_goal_finder_made_for shows the links
--    on the page the need came from, so the next person finds it.
-- 5. public.ask_us_to_add_this: for anyone (anon and signed in). Limits: 10
--    requests a day per account (guest or signed in); 50 a day in total
--    from visitors with no session; the same account asking for the same
--    need while it is open is thanked but not counted twice.
-- 6. public.get_my_goal_finder_requests: signed-in learners' own requests
--    and what happened (waiting, planned, made with what was made, or
--    declined). Fixed outcomes only: no staff text reaches learners.
-- 7. Owner (admin) only: public.get_goal_finder_request_review (the review
--    list with the counts that feed the demand-driven ingestion plan's
--    priority score as internal demand, never who asked),
--    public.decide_goal_finder_need, public.link_goal_finder_need and
--    public.unlink_goal_finder_need. They do not depend on the switch, so
--    switching it off strands nothing.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('content.goal_finder_requests', 'Ask us to add this', 'Content', 'release', false, 'experimental', false,
  'Lets visitors, guests and signed-in learners ask for something LearningApp has no lessons for, from Help me figure it out, a job page or a goal page. Keeps only the words and the path they came from; rate-limited; requests land on the owner''s review list and what gets made is linked back. Off: the button says Not available yet and the server refuses requests')
ON CONFLICT (feature_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.goal_finder_needs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  need_kind text NOT NULL CHECK (need_kind IN ('job', 'field', 'goal', 'answer', 'search')),
  -- The code, id or tile ids; for search, the words in lower case.
  need_key text NOT NULL CHECK (char_length(need_key) BETWEEN 1 AND 120),
  label text NOT NULL CHECK (char_length(label) BETWEEN 1 AND 120),
  last_path text NOT NULL CHECK (char_length(last_path) BETWEEN 1 AND 200),
  request_count integer NOT NULL DEFAULT 0 CHECK (request_count >= 0),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'planned', 'made', 'declined')),
  decided_at timestamptz,
  first_asked_at timestamptz NOT NULL DEFAULT now(),
  last_asked_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (need_kind, need_key)
);
CREATE INDEX IF NOT EXISTS goal_finder_needs_status_idx
  ON private.goal_finder_needs (status, last_asked_at DESC);
ALTER TABLE private.goal_finder_needs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.goal_finder_needs FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.goal_finder_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  need_id uuid NOT NULL REFERENCES private.goal_finder_needs(id) ON DELETE CASCADE,
  words text NOT NULL CHECK (char_length(words) BETWEEN 1 AND 120),
  path text NOT NULL CHECK (char_length(path) BETWEEN 1 AND 200),
  reporter_kind text NOT NULL CHECK (reporter_kind IN ('visitor', 'guest', 'signed_in')),
  reporter_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT goal_finder_requests_reporter_shape CHECK (
    (reporter_kind = 'visitor') = (reporter_id IS NULL))
);
CREATE INDEX IF NOT EXISTS goal_finder_requests_reporter_idx
  ON private.goal_finder_requests (reporter_id, created_at DESC) WHERE reporter_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS goal_finder_requests_visitor_idx
  ON private.goal_finder_requests (created_at DESC) WHERE reporter_kind = 'visitor';
CREATE INDEX IF NOT EXISTS goal_finder_requests_need_idx
  ON private.goal_finder_requests (need_id, created_at DESC);
ALTER TABLE private.goal_finder_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.goal_finder_requests FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.goal_finder_need_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  need_id uuid NOT NULL REFERENCES private.goal_finder_needs(id) ON DELETE CASCADE,
  link_kind text NOT NULL CHECK (link_kind IN ('goal', 'lesson', 'resource')),
  -- A goal or lesson id, or a catalog record id from data/external_resources/.
  link_ref text NOT NULL CHECK (char_length(link_ref) BETWEEN 1 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (need_id, link_kind, link_ref)
);
CREATE INDEX IF NOT EXISTS goal_finder_need_links_need_idx
  ON private.goal_finder_need_links (need_id);
ALTER TABLE private.goal_finder_need_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.goal_finder_need_links FROM PUBLIC, anon, authenticated;

-- The need's key in one shape, wherever the request came from: job codes
-- without a trailing .00 (the job page uses SOC codes, the device list
-- O*NET codes), tile ids sorted, search words in lower case. Null when the
-- key does not fit its kind.
CREATE OR REPLACE FUNCTION private.goal_finder_need_key(p_kind text, p_key text, p_words text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  v_key text := btrim(coalesce(p_key, ''));
BEGIN
  RETURN CASE p_kind
    WHEN 'job' THEN CASE WHEN v_key ~ '^[0-9]{2}-[0-9]{4}(\.[0-9]{2})?$'
                         THEN regexp_replace(v_key, '\.00$', '') END
    WHEN 'field' THEN CASE WHEN v_key ~ '^[0-9]{2}(\.[0-9]{2}([0-9]{2})?)?$' THEN v_key END
    WHEN 'goal' THEN CASE WHEN v_key ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                          THEN lower(v_key) END
    WHEN 'answer' THEN CASE WHEN char_length(v_key) <= 120 AND v_key ~ '^[a-z0-9_]+(,[a-z0-9_]+){0,5}$'
                            THEN (SELECT string_agg(t, ',' ORDER BY t)
                                    FROM (SELECT DISTINCT unnest(string_to_array(v_key, ',')) AS t) x) END
    WHEN 'search' THEN nullif(lower(regexp_replace(btrim(coalesce(p_words, '')), '\s+', ' ', 'g')), '')
  END;
END;
$$;
REVOKE ALL ON FUNCTION private.goal_finder_need_key(text, text, text) FROM PUBLIC, anon, authenticated;

-- What was made for a need that learners can open: public published goals,
-- public lessons and catalog records (the app shows a catalog record only
-- when it is in the catalog that ships with it).
CREATE OR REPLACE FUNCTION private.goal_finder_made_links(p_need_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'ref', x.ref, 'title', x.title)
                            ORDER BY x.created_at), '[]'::jsonb)
    FROM (
      SELECT k.link_kind AS kind, k.link_ref AS ref, k.created_at,
             CASE k.link_kind
               WHEN 'goal' THEN (SELECT t.title FROM public.learning_targets t
                                  WHERE t.id::text = k.link_ref AND t.status = 'published' AND t.is_public
                                    AND (t.is_official OR t.review_status = 'approved'))
               WHEN 'lesson' THEN (SELECT l.title FROM public.lessons l
                                    WHERE l.id::text = k.link_ref AND l.visibility = 'public'
                                      AND l.origin_target_version_id IS NULL)
               ELSE k.link_ref
             END AS title
        FROM private.goal_finder_need_links k
       WHERE k.need_id = p_need_id) x
   WHERE x.title IS NOT NULL;
$$;
REVOKE ALL ON FUNCTION private.goal_finder_made_links(uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.ask_us_to_add_this(
  p_words text,
  p_need_kind text,
  p_need_key text DEFAULT NULL,
  p_path text DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_kind text;
  v_words text := regexp_replace(btrim(coalesce(p_words, '')), '\s+', ' ', 'g');
  v_path text := regexp_replace(btrim(coalesce(p_path, '')), '\s+', ' ', 'g');
  v_key text;
  v_count integer;
  v_need uuid;
  v_request uuid;
BEGIN
  -- The gate comes first: with the switch off nothing below runs.
  IF NOT private.site_feature_enabled('content.goal_finder_requests') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;

  IF v_words = '' OR char_length(v_words) > 120 THEN
    RAISE EXCEPTION 'words_length' USING ERRCODE = '22023';
  END IF;
  -- Pasted links are dropped (§1 item 4): words only.
  IF v_words ~* '(https?:|www\.|://)' THEN
    RAISE EXCEPTION 'words_not_link' USING ERRCODE = '22023';
  END IF;
  IF v_path = '' OR char_length(v_path) > 200 OR v_path ~* '(https?:|www\.|://)' THEN
    RAISE EXCEPTION 'bad_path' USING ERRCODE = '22023';
  END IF;
  v_key := private.goal_finder_need_key(p_need_kind, p_need_key, v_words);
  IF v_key IS NULL THEN
    RAISE EXCEPTION 'unknown_need' USING ERRCODE = '22023';
  END IF;
  IF p_need_kind = 'goal' AND NOT EXISTS (
      SELECT 1 FROM public.learning_targets t
       WHERE t.id::text = v_key AND t.status = 'published' AND t.is_public
         AND (t.is_official OR t.review_status = 'approved')) THEN
    RAISE EXCEPTION 'unknown_need' USING ERRCODE = '22023';
  END IF;

  v_kind := CASE
    WHEN v_uid IS NULL THEN 'visitor'
    WHEN coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) THEN 'guest'
    ELSE 'signed_in' END;

  IF v_uid IS NOT NULL THEN
    SELECT r.id INTO v_request FROM private.goal_finder_requests r
      JOIN private.goal_finder_needs n ON n.id = r.need_id
     WHERE r.reporter_id = v_uid AND n.need_kind = p_need_kind AND n.need_key = v_key
       AND n.status IN ('open', 'planned')
     ORDER BY r.created_at DESC LIMIT 1;
    IF v_request IS NOT NULL THEN
      RETURN jsonb_build_object('status', 'already_sent', 'request_id', v_request);
    END IF;
    SELECT count(*) INTO v_count FROM private.goal_finder_requests r
     WHERE r.reporter_id = v_uid AND r.created_at > now() - interval '24 hours';
    IF v_count >= 10 THEN
      RAISE EXCEPTION 'rate_limited' USING ERRCODE = '54000';
    END IF;
  ELSE
    SELECT count(*) INTO v_count FROM private.goal_finder_requests r
     WHERE r.reporter_kind = 'visitor' AND r.created_at > now() - interval '24 hours';
    IF v_count >= 50 THEN
      RAISE EXCEPTION 'rate_limited' USING ERRCODE = '54000';
    END IF;
  END IF;

  -- A need that was made or declined and is asked for again opens again.
  INSERT INTO private.goal_finder_needs (need_kind, need_key, label, last_path, request_count)
  VALUES (p_need_kind, v_key, v_words, v_path, 1)
  ON CONFLICT (need_kind, need_key)
  DO UPDATE SET request_count = private.goal_finder_needs.request_count + 1,
                label = EXCLUDED.label,
                last_path = EXCLUDED.last_path,
                last_asked_at = now(),
                status = CASE WHEN private.goal_finder_needs.status = 'declined'
                              THEN 'open' ELSE private.goal_finder_needs.status END,
                decided_at = CASE WHEN private.goal_finder_needs.status = 'declined'
                                  THEN NULL ELSE private.goal_finder_needs.decided_at END
  RETURNING id INTO v_need;

  INSERT INTO private.goal_finder_requests (need_id, words, path, reporter_kind, reporter_id)
  VALUES (v_need, v_words, v_path, v_kind, v_uid)
  RETURNING id INTO v_request;

  RETURN jsonb_build_object('status', 'sent', 'request_id', v_request);
END;
$$;
REVOKE ALL ON FUNCTION public.ask_us_to_add_this(text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ask_us_to_add_this(text, text, text, text) TO anon, authenticated;

-- Signed-in learners' own requests, newest first, with what happened.
-- Visitors and guests get an empty list (§5.4: signed-in learners).
CREATE OR REPLACE FUNCTION public.get_my_goal_finder_requests()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF NOT private.site_feature_enabled('content.goal_finder_requests') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF v_uid IS NULL OR coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) THEN
    RETURN '[]'::jsonb;
  END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'request_id', x.id,
             'words', x.words,
             'path', x.path,
             'asked_at', x.created_at,
             'outcome', x.outcome,
             'outcome_at', x.decided_at,
             'made', x.made)
           ORDER BY x.created_at DESC)
      FROM (
        SELECT r.id, r.words, r.path, r.created_at, n.decided_at,
               CASE WHEN n.status = 'made' AND jsonb_array_length(m.made) = 0 THEN 'planned'
                    ELSE n.status END AS outcome,
               CASE WHEN n.status = 'made' THEN m.made ELSE '[]'::jsonb END AS made
          FROM (SELECT * FROM private.goal_finder_requests gr
                 WHERE gr.reporter_id = v_uid
                   AND gr.created_at > now() - interval '365 days'
                 ORDER BY gr.created_at DESC LIMIT 50) r
          JOIN private.goal_finder_needs n ON n.id = r.need_id
          CROSS JOIN LATERAL (SELECT private.goal_finder_made_links(n.id) AS made) m
      ) x), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_my_goal_finder_requests() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_goal_finder_requests() TO anon, authenticated;

-- §5.3: what was made for this need, shown on the page it came from.
CREATE OR REPLACE FUNCTION public.get_goal_finder_made_for(
  p_need_kind text,
  p_need_key text DEFAULT NULL,
  p_words text DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_key text;
  v_need uuid;
BEGIN
  IF NOT private.site_feature_enabled('content.goal_finder_requests') THEN
    RETURN '[]'::jsonb;
  END IF;
  v_key := private.goal_finder_need_key(p_need_kind, p_need_key, left(coalesce(p_words, ''), 120));
  IF v_key IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;
  SELECT n.id INTO v_need FROM private.goal_finder_needs n
   WHERE n.need_kind = p_need_kind AND n.need_key = v_key AND n.status = 'made';
  IF v_need IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;
  RETURN private.goal_finder_made_links(v_need);
END;
$$;
REVOKE ALL ON FUNCTION public.get_goal_finder_made_for(text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_goal_finder_made_for(text, text, text) TO anon, authenticated;

-- Owner's review list. Counts feed the ingestion plan's priority score as
-- internal demand (plan v1.2 §4.1): requests, accounts that asked, visitor
-- requests (visitors cannot be told apart) and the last 30 days. Never who
-- asked.
CREATE OR REPLACE FUNCTION public.get_goal_finder_request_review()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'id', n.id, 'need_kind', n.need_kind, 'need_key', n.need_key,
             'label', n.label, 'last_path', n.last_path, 'status', n.status,
             'decided_at', n.decided_at,
             'request_count', n.request_count,
             'accounts', c.accounts, 'visitor_requests', c.visitors,
             'last_30_days', c.recent,
             'first_asked_at', n.first_asked_at, 'last_asked_at', n.last_asked_at,
             'paths', c.paths,
             'links', coalesce((
               SELECT jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.link_kind, 'ref', k.link_ref)
                                ORDER BY k.created_at)
                 FROM private.goal_finder_need_links k WHERE k.need_id = n.id), '[]'::jsonb))
           ORDER BY (n.status IN ('made', 'declined')), c.accounts + c.visitors DESC,
                    c.recent DESC, n.last_asked_at DESC)
      FROM private.goal_finder_needs n
      CROSS JOIN LATERAL (
        SELECT count(DISTINCT r.reporter_id)::integer AS accounts,
               count(*) FILTER (WHERE r.reporter_kind = 'visitor')::integer AS visitors,
               count(*) FILTER (WHERE r.created_at > now() - interval '30 days')::integer AS recent,
               coalesce((SELECT jsonb_agg(p.path ORDER BY p.cnt DESC, p.path)
                           FROM (SELECT r2.path, count(*) AS cnt FROM private.goal_finder_requests r2
                                  WHERE r2.need_id = n.id GROUP BY r2.path
                                  ORDER BY count(*) DESC, r2.path LIMIT 5) p), '[]'::jsonb) AS paths
          FROM private.goal_finder_requests r
         WHERE r.need_id = n.id) c), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_goal_finder_request_review() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_goal_finder_request_review() TO authenticated;

CREATE OR REPLACE FUNCTION public.decide_goal_finder_need(p_need_id uuid, p_status text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  -- "made" comes only from linking what was made.
  IF p_status NOT IN ('open', 'planned', 'declined') THEN
    RAISE EXCEPTION 'unknown_status' USING ERRCODE = '22023';
  END IF;
  UPDATE private.goal_finder_needs
     SET status = p_status,
         decided_at = CASE WHEN p_status = 'open' THEN NULL ELSE now() END
   WHERE id = p_need_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'unknown_need' USING ERRCODE = '22023';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.decide_goal_finder_need(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.decide_goal_finder_need(uuid, text) TO authenticated;

-- Link something made for a need (§5.3) and mark the need made. Only things
-- learners can open: a public published goal, a public lesson, or a catalog
-- record id (a slug, as the files in data/external_resources/ are named).
CREATE OR REPLACE FUNCTION public.link_goal_finder_need(p_need_id uuid, p_link_kind text, p_link_ref text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_ref text := btrim(coalesce(p_link_ref, ''));
  v_ok boolean;
  v_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.goal_finder_needs WHERE id = p_need_id) THEN
    RAISE EXCEPTION 'unknown_need' USING ERRCODE = '22023';
  END IF;
  v_ok := CASE p_link_kind
    WHEN 'goal' THEN EXISTS (
      SELECT 1 FROM public.learning_targets t
       WHERE t.id::text = lower(v_ref) AND t.status = 'published' AND t.is_public
         AND (t.is_official OR t.review_status = 'approved'))
    WHEN 'lesson' THEN EXISTS (
      SELECT 1 FROM public.lessons l
       WHERE l.id::text = lower(v_ref) AND l.visibility = 'public' AND l.origin_target_version_id IS NULL)
    WHEN 'resource' THEN v_ref ~ '^[a-z0-9]+(-[a-z0-9]+)*$' AND char_length(v_ref) <= 120
    ELSE false
  END;
  IF NOT coalesce(v_ok, false) THEN
    RAISE EXCEPTION 'unknown_link' USING ERRCODE = '22023';
  END IF;
  IF p_link_kind IN ('goal', 'lesson') THEN
    v_ref := lower(v_ref);
  END IF;
  INSERT INTO private.goal_finder_need_links (need_id, link_kind, link_ref)
  VALUES (p_need_id, p_link_kind, v_ref)
  ON CONFLICT (need_id, link_kind, link_ref) DO UPDATE SET link_ref = EXCLUDED.link_ref
  RETURNING id INTO v_id;
  UPDATE private.goal_finder_needs SET status = 'made', decided_at = now() WHERE id = p_need_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.link_goal_finder_need(uuid, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_goal_finder_need(uuid, text, text) TO authenticated;

-- Remove a link; a need left with no links goes back to planned.
CREATE OR REPLACE FUNCTION public.unlink_goal_finder_need(p_link_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_need uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT coalesce((SELECT public.is_admin()), false) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM private.goal_finder_need_links WHERE id = p_link_id RETURNING need_id INTO v_need;
  IF v_need IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM private.goal_finder_need_links WHERE need_id = v_need) THEN
    UPDATE private.goal_finder_needs SET status = 'planned', decided_at = now()
     WHERE id = v_need AND status = 'made';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.unlink_goal_finder_need(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.unlink_goal_finder_need(uuid) TO authenticated;
