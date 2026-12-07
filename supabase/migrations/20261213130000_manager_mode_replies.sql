-- Manager mode, Phase 4: replies, report and block
-- (LEARNINGAPP_MANAGER_MODE_PHASE_4_REPLIES_PLAN_V1_0_2026-12-07.md, MM-R1).
--
-- * A learner answers a note someone left them with a short reply (1-280
--   characters, 3 per note, 20 a day). It reaches the note's writer and, for a
--   teenager, their parent or guardian. Checked again at reply time: the writer
--   must still be able to see the learner (manager_can_see).
-- * Whoever receives a note, a suggestion's note or a reply can report it into
--   the existing moderation queue (public.moderation_reports). The text is
--   copied for the moderator, removed from the reporter's screen, and the copy
--   is deleted once the report is resolved.
-- * Whoever receives one can block its writer: every group, both ways, at once.
--   Notes between them and the blocked person's suggestions are deleted, any
--   parent's approval between them goes, and triggers refuse new notes,
--   suggestions, replies and approvals between them even if the switch is off.
--   No block between a teenager and their own parent or guardian.
-- * Behind people.note_replies (default OFF) as well as people.manager_mode.
--   No Phase 2 function is redefined.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('people.note_replies', 'Replies, report and block in People', 'Learning', 'release', false, 'experimental', false,
  'Learners answer a note with a short reply; whoever receives a note, suggestion or reply can report it to the moderation queue and block its writer')
ON CONFLICT (feature_key) DO NOTHING;

-- Report target types: every existing value kept (20261113010000), three added.
ALTER TABLE public.moderation_reports
  DROP CONSTRAINT IF EXISTS moderation_reports_target_type_check;
ALTER TABLE public.moderation_reports
  ADD CONSTRAINT moderation_reports_target_type_check
  CHECK (target_type IN (
    'course', 'lesson', 'study_set', 'word_list', 'curriculum',
    'resource', 'question', 'profile', 'community_question', 'community_answer',
    'lesson_contribution', 'manager_note', 'manager_assignment', 'manager_note_reply'
  ));

-- Tables ----------------------------------------------------------------------

CREATE TABLE private.manager_note_replies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  note_id uuid NOT NULL REFERENCES private.manager_notes(id) ON DELETE CASCADE,
  group_id uuid NOT NULL,
  author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 280),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  seen_at timestamptz,
  CONSTRAINT manager_note_reply_not_self CHECK (author_id <> recipient_id),
  FOREIGN KEY (group_id, author_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE,
  FOREIGN KEY (group_id, recipient_id)
    REFERENCES private.manager_group_members (group_id, user_id) ON DELETE CASCADE
);
CREATE INDEX manager_note_replies_note_idx ON private.manager_note_replies (note_id, created_at);
CREATE INDEX manager_note_replies_author_idx ON private.manager_note_replies (author_id, created_at DESC);
CREATE INDEX manager_note_replies_recipient_idx ON private.manager_note_replies (recipient_id)
  WHERE seen_at IS NULL;

-- Person to person, every group. Named people_* so Phase 8 can reuse it.
CREATE TABLE private.people_blocks (
  blocker_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CONSTRAINT people_block_not_self CHECK (blocker_id <> blocked_id)
);
CREATE INDEX people_blocks_blocked_idx ON private.people_blocks (blocked_id);

-- The moderator's copy of a reported private message, until the report is
-- resolved or either person's account is deleted.
CREATE TABLE private.people_reported_messages (
  report_id uuid PRIMARY KEY REFERENCES public.moderation_reports(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('note', 'assignment', 'reply')),
  author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  group_id uuid,
  body text NOT NULL,
  context_body text,
  sent_at timestamptz NOT NULL,
  author_was_teen boolean NOT NULL,
  recipient_was_teen boolean NOT NULL
);
CREATE INDEX people_reported_messages_author_idx ON private.people_reported_messages (author_id);
CREATE INDEX people_reported_messages_recipient_idx ON private.people_reported_messages (recipient_id);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['manager_note_replies', 'people_blocks', 'people_reported_messages'] LOOP
    EXECUTE format('ALTER TABLE private.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE private.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END $$;

-- Helpers (not callable by clients) -------------------------------------------

-- Refuses while people.note_replies is off. Every function below first takes
-- its caller from private.manager_require_caller() (people.manager_mode, signed
-- in, not a guest) and then calls this.
CREATE FUNCTION private.people_require_replies()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('people.note_replies') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE FUNCTION private.people_blocked_between(p_a uuid, p_b uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM private.people_blocks AS b
                  WHERE (b.blocker_id = p_a AND b.blocked_id = p_b)
                     OR (b.blocker_id = p_b AND b.blocked_id = p_a))
$$;

-- Refuses a note, suggestion, reply or teenager approval between two people
-- when either has blocked the other. Runs whatever the switches say.
CREATE FUNCTION private.people_refuse_blocked()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_a uuid;
  v_b uuid;
BEGIN
  CASE TG_TABLE_NAME
    WHEN 'manager_notes' THEN v_a := NEW.author_id; v_b := NEW.learner_id;
    WHEN 'manager_assignments' THEN v_a := NEW.assigned_by; v_b := NEW.learner_id;
    WHEN 'manager_note_replies' THEN v_a := NEW.author_id; v_b := NEW.recipient_id;
    WHEN 'manager_minor_approvals' THEN v_a := NEW.viewer_id; v_b := NEW.minor_id;
  END CASE;
  IF private.people_blocked_between(v_a, v_b) THEN
    RAISE EXCEPTION 'blocked' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER people_refuse_blocked BEFORE INSERT ON private.manager_notes
  FOR EACH ROW EXECUTE FUNCTION private.people_refuse_blocked();
CREATE TRIGGER people_refuse_blocked BEFORE INSERT ON private.manager_assignments
  FOR EACH ROW EXECUTE FUNCTION private.people_refuse_blocked();
CREATE TRIGGER people_refuse_blocked BEFORE INSERT ON private.manager_note_replies
  FOR EACH ROW EXECUTE FUNCTION private.people_refuse_blocked();
CREATE TRIGGER people_refuse_blocked BEFORE INSERT ON private.manager_minor_approvals
  FOR EACH ROW EXECUTE FUNCTION private.people_refuse_blocked();

-- Block p_blocked for p_blocker, and remove what passed between them.
CREATE FUNCTION private.people_block(p_blocker uuid, p_blocked uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_blocker IS NULL OR p_blocked IS NULL OR p_blocker = p_blocked THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF private.manager_is_guardian(p_blocker, p_blocked) OR private.manager_is_guardian(p_blocked, p_blocker) THEN
    RAISE EXCEPTION 'guardian_link' USING ERRCODE = 'P0001';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.people_blocks AS b
                  WHERE b.blocker_id = p_blocker AND b.blocked_id = p_blocked)
     AND (SELECT count(*) FROM private.people_blocks AS b WHERE b.blocker_id = p_blocker) >= 200 THEN
    RAISE EXCEPTION 'too_many_blocks' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.people_blocks (blocker_id, blocked_id)
  VALUES (p_blocker, p_blocked) ON CONFLICT DO NOTHING;
  DELETE FROM private.manager_notes AS n
   WHERE (n.author_id = p_blocker AND n.learner_id = p_blocked)
      OR (n.author_id = p_blocked AND n.learner_id = p_blocker);
  DELETE FROM private.manager_note_replies AS r
   WHERE (r.author_id = p_blocker AND r.recipient_id = p_blocked)
      OR (r.author_id = p_blocked AND r.recipient_id = p_blocker);
  DELETE FROM private.manager_assignments AS a
   WHERE a.assigned_by = p_blocked AND a.learner_id = p_blocker;
  DELETE FROM private.manager_minor_approvals AS ap
   WHERE (ap.viewer_id = p_blocker AND ap.minor_id = p_blocked)
      OR (ap.viewer_id = p_blocked AND ap.minor_id = p_blocker);
END;
$$;

-- The writer of a note, suggestion or reply addressed to p_user, with what the
-- moderator's copy needs. No row when it is not addressed to p_user.
CREATE FUNCTION private.people_message_to(p_user uuid, p_kind text, p_id uuid)
RETURNS TABLE (author_id uuid, group_id uuid, body text, context_body text, sent_at timestamptz)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT n.author_id, n.group_id, n.body, NULL::text, n.created_at
    FROM private.manager_notes AS n
   WHERE p_kind = 'note' AND n.id = p_id AND n.learner_id = p_user
  UNION ALL
  SELECT a.assigned_by, a.group_id, a.note, private.manager_item_title(a.item_kind, a.item_id), a.created_at
    FROM private.manager_assignments AS a
   WHERE p_kind = 'assignment' AND a.id = p_id AND a.learner_id = p_user
  UNION ALL
  SELECT r.author_id, r.group_id, r.body,
         (SELECT n.body FROM private.manager_notes AS n WHERE n.id = r.note_id), r.created_at
    FROM private.manager_note_replies AS r
   WHERE p_kind = 'reply' AND r.id = p_id AND r.recipient_id = p_user
$$;

-- Whether p_user may still reply to note p_note (addressed to them).
CREATE FUNCTION private.people_can_reply(p_user uuid, p_note uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM private.manager_notes AS n
     WHERE n.id = p_note AND n.learner_id = p_user
       AND private.manager_can_see(n.author_id, p_user, n.group_id)
       AND NOT private.people_blocked_between(n.author_id, p_user)
       AND (SELECT count(*) FROM private.manager_note_replies AS r WHERE r.note_id = n.id) < 3)
$$;

-- A resolved report keeps no copy of the private message.
CREATE FUNCTION private.people_report_resolved()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM private.people_reported_messages AS m WHERE m.report_id = NEW.id;
  RETURN NULL;
END;
$$;
CREATE TRIGGER people_report_resolved
  AFTER UPDATE OF status ON public.moderation_reports
  FOR EACH ROW
  WHEN (NEW.status IN ('actioned', 'dismissed')
        AND NEW.target_type IN ('manager_note', 'manager_assignment', 'manager_note_reply'))
  EXECUTE FUNCTION private.people_report_resolved();

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'private.people_require_replies()',
    'private.people_blocked_between(uuid, uuid)',
    'private.people_refuse_blocked()',
    'private.people_block(uuid, uuid)',
    'private.people_message_to(uuid, text, uuid)',
    'private.people_can_reply(uuid, uuid)',
    'private.people_report_resolved()'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f);
  END LOOP;
END $$;

-- Replies ---------------------------------------------------------------------

CREATE FUNCTION public.reply_to_manager_note(p_note uuid, p_body text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_note record;
  v_id uuid;
BEGIN
  PERFORM private.people_require_replies();
  SELECT n.id, n.group_id, n.author_id INTO v_note
    FROM private.manager_notes AS n
   WHERE n.id = p_note AND n.learner_id = v_user;
  IF NOT FOUND OR NOT private.manager_can_see(v_note.author_id, v_user, v_note.group_id) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF private.people_blocked_between(v_note.author_id, v_user) THEN
    RAISE EXCEPTION 'blocked' USING ERRCODE = 'P0001';
  END IF;
  IF char_length(btrim(coalesce(p_body, ''))) NOT BETWEEN 1 AND 280 THEN
    RAISE EXCEPTION 'invalid_reply' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('people_note_reply'),
                                           pg_catalog.hashtext(v_user::text));
  IF (SELECT count(*) FROM private.manager_note_replies AS r WHERE r.note_id = p_note) >= 3 THEN
    RAISE EXCEPTION 'too_many_replies' USING ERRCODE = 'P0001';
  END IF;
  IF (SELECT count(*) FROM private.manager_note_replies AS r
       WHERE r.author_id = v_user AND r.created_at > now() - interval '1 day') >= 20 THEN
    RAISE EXCEPTION 'too_many_replies_today' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO private.manager_note_replies (note_id, group_id, author_id, recipient_id, body)
  VALUES (p_note, v_note.group_id, v_user, v_note.author_id, btrim(p_body))
  RETURNING id INTO v_id;
  RETURN pg_catalog.jsonb_build_object('reply_id', v_id);
END;
$$;

-- For the learner: per note addressed to them (the newest 50, as People shows),
-- their replies, whether they may still reply, and whether they may block the
-- writer (not their own parent or guardian).
CREATE FUNCTION public.get_my_note_replies()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_replies();
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'note_id', n.id,
      'can_reply', private.people_can_reply(v_user, n.id),
      'can_block', NOT private.manager_is_guardian(n.author_id, v_user)
                   AND NOT private.manager_is_guardian(v_user, n.author_id),
      'replies', coalesce((
        SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'id', r.id, 'body', r.body, 'created_at', r.created_at, 'seen', r.seen_at IS NOT NULL)
          ORDER BY r.created_at)
          FROM private.manager_note_replies AS r
         WHERE r.note_id = n.id AND r.author_id = v_user), '[]'::jsonb))
      ORDER BY n.created_at DESC)
      FROM (SELECT x.* FROM private.manager_notes AS x
             WHERE x.learner_id = v_user
             ORDER BY x.created_at DESC LIMIT 50) AS n), '[]'::jsonb);
END;
$$;

-- For someone who may see the learner: the learner's replies to notes the
-- caller wrote, and, for the learner's parent or guardian, every reply the
-- teenager wrote in that group.
CREATE FUNCTION public.get_manager_note_replies(p_group uuid, p_learner uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_guardian boolean;
BEGIN
  PERFORM private.people_require_replies();
  IF NOT private.manager_can_see(v_user, p_learner, p_group) THEN
    RAISE EXCEPTION 'not_shared' USING ERRCODE = '42501';
  END IF;
  v_guardian := private.manager_is_guardian(v_user, p_learner);
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', r.id, 'note_id', r.note_id, 'body', r.body, 'created_at', r.created_at,
      'seen', r.seen_at IS NOT NULL, 'to_me', r.recipient_id = v_user,
      'to_name', t.display_name)
      ORDER BY r.created_at)
      FROM private.manager_note_replies AS r
      JOIN private.manager_group_members AS t
        ON t.group_id = r.group_id AND t.user_id = r.recipient_id
     WHERE r.group_id = p_group AND r.author_id = p_learner
       AND (r.recipient_id = v_user OR v_guardian)), '[]'::jsonb);
END;
$$;

-- Per group and person, replies to the caller not yet opened.
CREATE FUNCTION public.get_my_unseen_note_reply_counts()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_replies();
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'group_id', x.group_id, 'learner_id', x.author_id, 'count', x.n))
      FROM (SELECT r.group_id, r.author_id, count(*) AS n
              FROM private.manager_note_replies AS r
             WHERE r.recipient_id = v_user AND r.seen_at IS NULL
               AND private.manager_can_see(v_user, r.author_id, r.group_id)
             GROUP BY r.group_id, r.author_id) AS x), '[]'::jsonb);
END;
$$;

CREATE FUNCTION public.mark_note_replies_seen(p_ids uuid[])
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_count integer;
BEGIN
  PERFORM private.people_require_replies();
  UPDATE private.manager_note_replies AS r SET seen_at = now()
   WHERE r.recipient_id = v_user AND r.seen_at IS NULL AND r.id = ANY (coalesce(p_ids, '{}'));
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('seen', v_count);
END;
$$;

-- Report and block ------------------------------------------------------------

CREATE FUNCTION public.report_people_message(
  p_kind text, p_id uuid, p_reason text, p_details text DEFAULT NULL, p_also_block boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_msg record;
  v_report uuid;
BEGIN
  PERFORM private.people_require_replies();
  IF p_kind IS NULL OR p_kind NOT IN ('note', 'assignment', 'reply') THEN
    RAISE EXCEPTION 'invalid_kind' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NULL OR p_reason NOT IN (
      'spam', 'harassment', 'misinformation', 'copyright', 'minor_safety', 'inappropriate', 'other') THEN
    RAISE EXCEPTION 'invalid_reason' USING ERRCODE = '22023';
  END IF;
  IF p_details IS NOT NULL AND char_length(p_details) > 500 THEN
    RAISE EXCEPTION 'invalid_details' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_msg FROM private.people_message_to(v_user, p_kind, p_id) LIMIT 1;
  IF NOT FOUND OR v_msg.body IS NULL THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002';
  END IF;

  -- Same lock key and hourly limit as submit_moderation_report.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('moderation_report_rate_limit'),
                                           pg_catalog.hashtext(v_user::text));
  IF (SELECT count(*) FROM public.moderation_reports AS m
       WHERE m.reporter_id = v_user AND m.created_at > now() - interval '1 hour') >= 10 THEN
    RAISE EXCEPTION 'rate_limited' USING ERRCODE = '54000';
  END IF;
  BEGIN
    INSERT INTO public.moderation_reports (reporter_id, target_type, target_id, reason, description)
    VALUES (v_user,
            CASE p_kind WHEN 'note' THEN 'manager_note'
                        WHEN 'assignment' THEN 'manager_assignment'
                        ELSE 'manager_note_reply' END,
            p_id, p_reason, nullif(btrim(coalesce(p_details, '')), ''))
    RETURNING id INTO v_report;
  EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'already_reported' USING ERRCODE = '23505';
  END;
  INSERT INTO private.people_reported_messages
    (report_id, kind, author_id, recipient_id, group_id, body, context_body, sent_at,
     author_was_teen, recipient_was_teen)
  VALUES (v_report, p_kind, v_msg.author_id, v_user, v_msg.group_id, v_msg.body, v_msg.context_body,
          v_msg.sent_at, private.manager_age_band(v_msg.author_id) = 'teen',
          private.manager_age_band(v_user) = 'teen');

  -- Gone from the reporter's screen at once.
  IF p_kind = 'note' THEN
    DELETE FROM private.manager_notes AS n WHERE n.id = p_id;
  ELSIF p_kind = 'assignment' THEN
    UPDATE private.manager_assignments AS a SET note = NULL WHERE a.id = p_id;
  ELSE
    DELETE FROM private.manager_note_replies AS r WHERE r.id = p_id;
  END IF;

  IF coalesce(p_also_block, false) THEN
    PERFORM private.people_block(v_user, v_msg.author_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object('report_id', v_report, 'blocked', coalesce(p_also_block, false));
END;
$$;

CREATE FUNCTION public.block_person_from_message(p_kind text, p_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_author uuid;
BEGIN
  PERFORM private.people_require_replies();
  IF p_kind IS NULL OR p_kind NOT IN ('note', 'assignment', 'reply') THEN
    RAISE EXCEPTION 'invalid_kind' USING ERRCODE = '22023';
  END IF;
  SELECT m.author_id INTO v_author FROM private.people_message_to(v_user, p_kind, p_id) AS m LIMIT 1;
  IF v_author IS NULL THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002';
  END IF;
  PERFORM private.people_block(v_user, v_author);
  RETURN pg_catalog.jsonb_build_object('blocked', true);
END;
$$;

-- Block a member of a group the caller is in, whom the caller may know about.
CREATE FUNCTION public.block_person(p_group uuid, p_person uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_replies();
  IF p_person IS NULL OR p_person = v_user
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = v_user)
     OR NOT EXISTS (SELECT 1 FROM private.manager_group_members AS m
                     WHERE m.group_id = p_group AND m.user_id = p_person)
     OR NOT private.manager_person_reachable(v_user, p_person, p_group) THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  PERFORM private.people_block(v_user, p_person);
  RETURN pg_catalog.jsonb_build_object('blocked', true);
END;
$$;

CREATE FUNCTION public.unblock_person(p_person uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
  v_count integer;
BEGIN
  PERFORM private.people_require_replies();
  DELETE FROM private.people_blocks AS b WHERE b.blocker_id = v_user AND b.blocked_id = p_person;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN pg_catalog.jsonb_build_object('unblocked', v_count > 0);
END;
$$;

-- People the caller blocked, named as they are in a group still shared (null
-- when none is; the app then says "Someone you blocked").
CREATE FUNCTION public.get_my_blocks()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.manager_require_caller();
BEGIN
  PERFORM private.people_require_replies();
  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'user_id', b.blocked_id,
      'display_name', (SELECT m.display_name
                         FROM private.manager_group_members AS m
                         JOIN private.manager_group_members AS me
                           ON me.group_id = m.group_id AND me.user_id = v_user
                        WHERE m.user_id = b.blocked_id
                          AND private.manager_person_reachable(v_user, b.blocked_id, m.group_id)
                        ORDER BY m.joined_at LIMIT 1),
      'created_at', b.created_at)
      ORDER BY b.created_at DESC)
      FROM private.people_blocks AS b
     WHERE b.blocker_id = v_user), '[]'::jsonb);
END;
$$;

-- Moderators only: the reported text. Not behind either switch, so a report
-- stays reviewable after a switch is turned off.
CREATE FUNCTION public.get_reported_people_message(p_report uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_type text;
  v_msg record;
BEGIN
  IF NOT private.is_moderator() THEN
    RAISE EXCEPTION 'moderators_only' USING ERRCODE = '42501';
  END IF;
  SELECT r.target_type INTO v_type FROM public.moderation_reports AS r WHERE r.id = p_report;
  IF v_type IS NULL OR v_type NOT IN ('manager_note', 'manager_assignment', 'manager_note_reply') THEN
    RAISE EXCEPTION 'not_a_people_report' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_msg FROM private.people_reported_messages AS m WHERE m.report_id = p_report;
  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('available', false);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'available', true, 'kind', v_msg.kind, 'body', v_msg.body, 'context_body', v_msg.context_body,
    'sent_at', v_msg.sent_at, 'author_id', v_msg.author_id, 'recipient_id', v_msg.recipient_id,
    'group_id', v_msg.group_id, 'author_was_teen', v_msg.author_was_teen,
    'recipient_was_teen', v_msg.recipient_was_teen);
END;
$$;

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.reply_to_manager_note(uuid, text)',
    'public.get_my_note_replies()',
    'public.get_manager_note_replies(uuid, uuid)',
    'public.get_my_unseen_note_reply_counts()',
    'public.mark_note_replies_seen(uuid[])',
    'public.report_people_message(text, uuid, text, text, boolean)',
    'public.block_person_from_message(text, uuid)',
    'public.block_person(uuid, uuid)',
    'public.unblock_person(uuid)',
    'public.get_my_blocks()',
    'public.get_reported_people_message(uuid)'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;
