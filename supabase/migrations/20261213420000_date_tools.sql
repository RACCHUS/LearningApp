-- Date tools (next steps plan §16), behind learning.date_tools (seeded OFF
-- here; 20261213430000 turns it on after the owner's yes). Owner 2026-12-10:
-- "Do 1 2 and 3 together" ("Remind me" on dated facts, Add to calendar,
-- repeating renewal reminders), "Yes go, do it all".
--
-- 1. learning.date_tools, seeded OFF.
-- 2. Checked content may carry up to three dates per checklist item or
--    directory entry ({title, date}); the validators accept a "dates" list.
--    The FAFSA and Bright Futures dates were checked again on 2026-12-10.
--    Dates are public content; the buttons that use them are app-side and
--    hidden while the switch is off. Add to calendar makes a file on the
--    device and sends nothing.
-- 2b. Unchanged directory sections take their position from the manifest, so
--    new sections slot in where the manifest puts them (positions only).
-- 3. Date reminders gain a repeat (every 1 to 4 years, for licence and
--    certificate renewals) and longer lead times (60 and 90 days). Both are
--    refused unless learning.date_tools is on. A repeating date moves to its
--    next occurrence the day after it passes, instead of being deleted.
-- 4. The directory and the checklists are published again (federal-aid and
--    florida-aid revision 2, the FAFSA checklist revision 2), with two new
--    sections of every state's FAFSA date for 2027-28 aid (owner 2026-12-10:
--    "Aid dates for states other than Florida should be there").

-- 1. The switch ------------------------------------------------------------------------
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.date_tools', 'Date tools (Remind me, calendar, renewals)', 'Learning', 'release', false, 'experimental', false,
  'Remind me and Add to calendar next to checked dates (FAFSA and aid deadlines) and on saved dates; repeating reminders and 60/90-day lead times for licence and certificate renewals, offered from What I''ve learned. Calendar files are made on the device. Off: buttons hidden; repeats and long lead times refused; saved repeating dates are kept but not moved on')
ON CONFLICT (feature_key) DO NOTHING;

-- 2. Dates in checked content ------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.content_dates_valid(p_dates jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  d jsonb;
  v_day date;
BEGIN
  IF p_dates IS NULL OR jsonb_typeof(p_dates) <> 'array'
     OR jsonb_array_length(p_dates) NOT BETWEEN 1 AND 3 THEN
    RETURN false;
  END IF;
  FOR d IN SELECT value FROM jsonb_array_elements(p_dates) LOOP
    IF jsonb_typeof(d) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(d) AS k WHERE k NOT IN ('title', 'date')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(d->'title') IS DISTINCT FROM 'string'
       OR char_length(btrim(d->>'title')) NOT BETWEEN 3 AND 80 THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(d->'date') IS DISTINCT FROM 'string'
       OR (d->>'date') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
      RETURN false;
    END IF;
    BEGIN
      v_day := (d->>'date')::date;
    EXCEPTION WHEN others THEN
      RETURN false;
    END;
    IF to_char(v_day, 'YYYY-MM-DD') <> (d->>'date') THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.content_dates_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.pathway_directory_entries_valid(p_entries jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  e jsonb;
  v_ids text[] := ARRAY[]::text[];
BEGIN
  IF p_entries IS NULL OR jsonb_typeof(p_entries) <> 'array' THEN
    RETURN false;
  END IF;
  IF jsonb_array_length(p_entries) NOT BETWEEN 1 AND 30 THEN
    RETURN false;
  END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(p_entries) LOOP
    IF jsonb_typeof(e) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k
                WHERE k NOT IN ('id', 'title', 'text', 'link', 'fallback', 'dates')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'id') IS DISTINCT FROM 'string'
       OR (e->>'id') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       OR char_length(e->>'id') > 60
       OR (e->>'id') = ANY (v_ids) THEN
      RETURN false;
    END IF;
    v_ids := v_ids || (e->>'id');
    IF jsonb_typeof(e->'title') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'title')) NOT BETWEEN 3 AND 120 THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'text') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'text')) NOT BETWEEN 3 AND 600 THEN
      RETURN false;
    END IF;
    IF e ? 'link' AND NOT private.content_check_sources_valid(jsonb_build_array(e->'link')) THEN
      RETURN false;
    END IF;
    IF e ? 'link' AND NOT (e->'link') ? 'url' THEN
      RETURN false;
    END IF;
    IF e ? 'fallback' AND (jsonb_typeof(e->'fallback') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'fallback')) NOT BETWEEN 3 AND 300) THEN
      RETURN false;
    END IF;
    IF e ? 'dates' AND NOT private.content_dates_valid(e->'dates') THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.pathway_directory_entries_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.readiness_checklist_items_valid(p_items jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = ''
AS $$
DECLARE
  e jsonb;
  v_ids text[] := ARRAY[]::text[];
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RETURN false;
  END IF;
  IF jsonb_array_length(p_items) NOT BETWEEN 1 AND 30 THEN
    RETURN false;
  END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(e) <> 'object' THEN RETURN false; END IF;
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k
                WHERE k NOT IN ('id', 'text', 'why', 'only_if', 'sources', 'dates')) THEN
      RETURN false;
    END IF;
    IF jsonb_typeof(e->'id') IS DISTINCT FROM 'string'
       OR (e->>'id') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       OR char_length(e->>'id') > 60
       OR (e->>'id') = ANY (v_ids) THEN
      RETURN false;
    END IF;
    v_ids := v_ids || (e->>'id');
    IF jsonb_typeof(e->'text') IS DISTINCT FROM 'string'
       OR char_length(btrim(e->>'text')) NOT BETWEEN 3 AND 500 THEN
      RETURN false;
    END IF;
    IF e ? 'why' AND (jsonb_typeof(e->'why') <> 'string'
                      OR char_length(btrim(e->>'why')) NOT BETWEEN 3 AND 500) THEN
      RETURN false;
    END IF;
    IF e ? 'only_if' AND (e->>'only_if') NOT IN ('under_18', 'federal_job') THEN
      RETURN false;
    END IF;
    IF e ? 'sources' AND NOT private.content_check_sources_valid(e->'sources') THEN
      RETURN false;
    END IF;
    IF e ? 'dates' AND NOT private.content_dates_valid(e->'dates') THEN
      RETURN false;
    END IF;
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.readiness_checklist_items_valid(jsonb) FROM PUBLIC, anon, authenticated;

-- 2b. Display order follows the manifest ---------------------------------------------------
-- A section keeps the position it was first published at, so new sections
-- tied with older ones (the state deadlines with the aid finders and the scam
-- rules, which must come last). The position is not content: a published row
-- may now change its position and nothing else, and publishing sets every
-- unchanged section's position from the manifest.
CREATE OR REPLACE FUNCTION private.pathway_directory_versions_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Pathway directory revisions are kept; retire them instead' USING ERRCODE = '42501';
  END IF;
  IF OLD.publication_status = 'published' AND NEW.publication_status = 'published'
     AND (to_jsonb(NEW) - 'position') IS NOT DISTINCT FROM (to_jsonb(OLD) - 'position') THEN
    RETURN NEW;
  END IF;
  IF OLD.publication_status = 'retired'
     OR NEW.publication_status <> 'retired'
     OR (to_jsonb(NEW) - 'publication_status' - 'retired_at')
        IS DISTINCT FROM (to_jsonb(OLD) - 'publication_status' - 'retired_at') THEN
    RAISE EXCEPTION 'A published directory section can only be retired; publish a new revision to change it'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.pathway_directory_versions_guard() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.publish_pathway_directory(p_manifest jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  s jsonb;
  v_position integer := 0;
  v_check jsonb := p_manifest->'check';
  v_existing private.pathway_directory_versions%ROWTYPE;
  v_id uuid;
  v_published integer := 0;
  v_unchanged integer := 0;
BEGIN
  IF p_manifest IS NULL OR (p_manifest->>'schema_version') IS DISTINCT FROM '1'
     OR jsonb_typeof(p_manifest->'sections') IS DISTINCT FROM 'array'
     OR jsonb_typeof(v_check) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Not a pathway directory manifest' USING ERRCODE = '22023';
  END IF;
  FOR s IN SELECT value FROM jsonb_array_elements(p_manifest->'sections') LOOP
    v_position := v_position + 1;
    SELECT * INTO v_existing FROM private.pathway_directory_versions d
     WHERE d.section_key = s->>'key' AND d.revision = (s->>'revision')::integer;
    IF FOUND THEN
      IF v_existing.title IS DISTINCT FROM s->>'title'
         OR v_existing.summary IS DISTINCT FROM s->>'summary'
         OR v_existing.entries IS DISTINCT FROM s->'entries'
         OR v_existing.sources IS DISTINCT FROM s->'sources' THEN
        RAISE EXCEPTION 'Section % revision % is already published with different content; publish a new revision',
          s->>'key', s->>'revision' USING ERRCODE = '22023';
      END IF;
      -- The manifest's order is the display order, for unchanged sections too.
      IF v_existing.publication_status = 'published' AND v_existing.position <> v_position THEN
        UPDATE private.pathway_directory_versions SET position = v_position WHERE id = v_existing.id;
      END IF;
      v_unchanged := v_unchanged + 1;
      CONTINUE;
    END IF;
    IF EXISTS (SELECT 1 FROM private.pathway_directory_versions d
                WHERE d.section_key = s->>'key' AND d.revision > (s->>'revision')::integer) THEN
      RAISE EXCEPTION 'Section % already has a newer revision', s->>'key' USING ERRCODE = '22023';
    END IF;
    UPDATE private.pathway_directory_versions
       SET publication_status = 'retired', retired_at = now()
     WHERE section_key = s->>'key' AND publication_status = 'published';
    INSERT INTO private.pathway_directory_versions
      (section_key, revision, position, topic, region, title, summary, volatility_class, entries, sources)
    VALUES (s->>'key', (s->>'revision')::integer, v_position, s->>'topic', s->>'region', s->>'title',
            s->>'summary', s->>'volatility_class', s->'entries', s->'sources')
    RETURNING id INTO v_id;
    PERFORM public.record_content_check(
      'pathway_section', v_id::text,
      v_check->>'checker_kind', v_check->>'checker_label', v_check->>'method',
      s->'sources', 'confirmed', (s->>'check_by')::date,
      ((v_check->>'checked_at')::date)::timestamp AT TIME ZONE 'UTC',
      NULL, NULL, NULL);
    v_published := v_published + 1;
  END LOOP;
  RETURN jsonb_build_object('published', v_published, 'unchanged', v_unchanged);
END;
$$;
REVOKE ALL ON FUNCTION public.publish_pathway_directory(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_pathway_directory(jsonb) TO service_role;

-- 3. Repeating dates and longer lead times ----------------------------------------------
ALTER TABLE public.learner_deadline_reminders
  DROP CONSTRAINT IF EXISTS learner_deadline_reminders_remind_days_check;
ALTER TABLE public.learner_deadline_reminders
  ADD CONSTRAINT learner_deadline_reminders_remind_days_check
  CHECK (cardinality(remind_days) BETWEEN 1 AND 6
         AND remind_days <@ ARRAY[0, 1, 3, 7, 14, 30, 60, 90]::smallint[]);
-- Months between occurrences (licence and certificate renewals); null = once.
ALTER TABLE public.learner_deadline_reminders
  ADD COLUMN IF NOT EXISTS repeat_months smallint
  CHECK (repeat_months IN (12, 24, 36, 48));

DROP FUNCTION IF EXISTS public.save_deadline_reminder(text, date, smallint[], text, uuid);
-- Add (p_id null) or edit one of the caller's dates. At most 20 per learner.
-- 60/90-day lead times and repeats need learning.date_tools.
CREATE FUNCTION public.save_deadline_reminder(
  p_title text,
  p_due_on date,
  p_remind_days smallint[],
  p_timezone text,
  p_id uuid DEFAULT NULL,
  p_repeat_months smallint DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.deadline_reminders_writer();
  v_title text := btrim(coalesce(p_title, ''));
  v_days smallint[];
  v_row public.learner_deadline_reminders%ROWTYPE;
  v_tools boolean := private.site_feature_enabled('learning.date_tools');
BEGIN
  IF char_length(v_title) NOT BETWEEN 2 AND 80 THEN
    RAISE EXCEPTION 'invalid_title' USING ERRCODE = '22023';
  END IF;
  IF p_due_on IS NULL OR p_due_on < current_date - 1 OR p_due_on > current_date + 1100 THEN
    RAISE EXCEPTION 'invalid_date' USING ERRCODE = '22023';
  END IF;
  SELECT array_agg(DISTINCT d ORDER BY d) INTO v_days FROM unnest(p_remind_days) AS d;
  IF v_days IS NULL OR cardinality(v_days) > 6
     OR NOT v_days <@ ARRAY[0, 1, 3, 7, 14, 30, 60, 90]::smallint[] THEN
    RAISE EXCEPTION 'invalid_days' USING ERRCODE = '22023';
  END IF;
  IF NOT v_tools AND NOT v_days <@ ARRAY[0, 1, 3, 7, 14, 30]::smallint[] THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  IF p_repeat_months IS NOT NULL THEN
    IF NOT v_tools THEN
      RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
    END IF;
    IF p_repeat_months NOT IN (12, 24, 36, 48) THEN
      RAISE EXCEPTION 'invalid_repeat' USING ERRCODE = '22023';
    END IF;
  END IF;
  IF p_timezone IS NULL
     OR (NOT EXISTS (SELECT 1 FROM private.known_timezones WHERE name = p_timezone)
         AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = p_timezone)) THEN
    RAISE EXCEPTION 'invalid_timezone' USING ERRCODE = '22023';
  END IF;

  IF p_id IS NULL THEN
    IF (SELECT count(*) FROM public.learner_deadline_reminders WHERE user_id = v_user) >= 20 THEN
      RAISE EXCEPTION 'reminder_limit' USING ERRCODE = '54000';
    END IF;
    INSERT INTO public.learner_deadline_reminders
      (user_id, title, due_on, remind_days, timezone, repeat_months, next_fire_at)
    VALUES (v_user, v_title, p_due_on, v_days, p_timezone, p_repeat_months,
            private.next_deadline_fire(p_due_on, v_days, p_timezone, now()))
    RETURNING * INTO v_row;
  ELSE
    UPDATE public.learner_deadline_reminders
       SET title = v_title, due_on = p_due_on, remind_days = v_days, timezone = p_timezone,
           repeat_months = p_repeat_months,
           next_fire_at = private.next_deadline_fire(p_due_on, v_days, p_timezone, now()),
           updated_at = now()
     WHERE id = p_id AND user_id = v_user
    RETURNING * INTO v_row;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002';
    END IF;
  END IF;
  RETURN to_jsonb(v_row) - 'user_id';
END;
$$;
REVOKE ALL ON FUNCTION public.save_deadline_reminder(text, date, smallint[], text, uuid, smallint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_deadline_reminder(text, date, smallint[], text, uuid, smallint) TO authenticated;

-- The sender's claim, as in 20261213390000, plus repeats: a repeating date is
-- never deleted for being past; while learning.date_tools is on it moves to
-- its next occurrence the day after it passes.
CREATE OR REPLACE FUNCTION public.claim_due_deadline_reminders(p_limit integer DEFAULT 200)
RETURNS TABLE (reminder_id uuid, subscription_id uuid, endpoint text, p256dh text, auth_secret text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  r record;
  v_next date;
BEGIN
  DELETE FROM public.learner_deadline_reminders
   WHERE due_on < current_date - 30 AND repeat_months IS NULL;
  IF NOT private.site_feature_enabled('learning.deadline_reminders')
     OR NOT private.site_feature_enabled('learning.study_reminders') THEN
    RETURN;
  END IF;
  IF private.site_feature_enabled('learning.date_tools') THEN
    FOR r IN
      SELECT x.id, x.due_on, x.repeat_months, x.remind_days, x.timezone
        FROM public.learner_deadline_reminders x
       WHERE x.repeat_months IS NOT NULL AND x.due_on < current_date
       LIMIT 500
         FOR UPDATE SKIP LOCKED
    LOOP
      v_next := r.due_on;
      WHILE v_next < current_date LOOP
        v_next := (v_next + make_interval(months => r.repeat_months))::date;
      END LOOP;
      UPDATE public.learner_deadline_reminders
         SET due_on = v_next,
             next_fire_at = private.next_deadline_fire(v_next, r.remind_days, r.timezone, now()),
             updated_at = now()
       WHERE id = r.id;
    END LOOP;
  END IF;
  RETURN QUERY
  WITH due AS (
    SELECT x.id, x.user_id, x.next_fire_at AS due_at
      FROM public.learner_deadline_reminders x
     WHERE x.next_fire_at <= now()
     ORDER BY x.next_fire_at
     LIMIT greatest(1, least(coalesce(p_limit, 200), 1000))
       FOR UPDATE SKIP LOCKED
  ), advanced AS (
    UPDATE public.learner_deadline_reminders x
       SET next_fire_at = private.next_deadline_fire(x.due_on, x.remind_days, x.timezone, now()),
           last_sent_at = CASE WHEN due.due_at > now() - interval '30 minutes'
                               THEN now() ELSE x.last_sent_at END
      FROM due
     WHERE x.id = due.id
    RETURNING x.id, x.user_id, due.due_at
  )
  SELECT a.id, s.id, s.endpoint, s.p256dh, s.auth_secret
    FROM advanced a
    JOIN public.push_subscriptions s ON s.user_id = a.user_id
   WHERE a.due_at > now() - interval '30 minutes'
     AND NOT private.is_child_profile(a.user_id);
END;
$$;
REVOKE ALL ON FUNCTION public.claim_due_deadline_reminders(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_due_deadline_reminders(integer) TO service_role;

-- 4. Content published again --------------------------------------------------------------
-- content/pathways/pathway_directory.json
SELECT public.publish_pathway_directory($manifest$
{
  "schema_version": 1,
  "about": "Pathway directory (next steps plan NS-6 and NS-7; Put it to use, NS-9): short, checked facts with official links. Learner-facing text: needs the owner's approval before the switch content.pathway_directory is turned on. Published by the migration that calls public.publish_pathway_directory with this exact JSON; validate with python tool/verify_content_freshness.py.",
  "check": {
    "checked_at": "2026-12-10",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each entry compared with the official page it links to: aid and training on 2026-12-08; jobs, tests, licences, business and hobbies on 2026-12-09 (usajobs.gov, careeronestop.org, the FTC, ged.com, College Board, ACT, ATI, fldoe.org, the Florida boards, sba.gov, irs.gov, sunbiz, usopc.org); TrainingProviderResults.gov, every state's FAFSA date (studentaid.gov deadlines page) and the Bright Futures handbook on 2026-12-10."
  },
  "sections": [
    {
      "key": "federal-aid",
      "revision": 2,
      "topic": "paying",
      "region": "US",
      "title": "Federal student aid",
      "summary": "Grants, work-study and loans from the U.S. Department of Education. One free form, the FAFSA, is how you apply for all of them.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "fafsa",
          "title": "The FAFSA",
          "text": "Fill in the Free Application for Federal Student Aid every year you are in school. It is free on the official .gov site. For school between 1 July 2027 and 30 June 2028, use the 2027–28 form. The federal deadline is 30 June 2028, but states and schools set earlier ones, and some aid runs out, so apply early.",
          "link": {
            "title": "StudentAid.gov: Filling Out the FAFSA Form",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
          },
          "dates": [
            {
              "title": "Federal FAFSA deadline for 2027–28",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "pell-grant",
          "title": "Pell Grant",
          "text": "Money for undergraduates with exceptional financial need that usually does not have to be paid back. The most for 2026–27 is $7,395; your amount depends on your FAFSA, your school's cost and whether you study full-time. Some short job-training programs can qualify too: ask the school.",
          "link": {
            "title": "StudentAid.gov: Federal Pell Grants",
            "url": "https://studentaid.gov/understand-aid/types/grants/pell"
          }
        },
        {
          "id": "fseog",
          "title": "Supplemental grant (FSEOG)",
          "text": "Some schools also give $100 to $4,000 a year to undergraduates with the most need. Not every school takes part, and each school's money runs out, so apply early.",
          "link": {
            "title": "StudentAid.gov: FSEOG",
            "url": "https://studentaid.gov/understand-aid/types/grants/fseog"
          }
        },
        {
          "id": "work-study",
          "title": "Work-study",
          "text": "Part-time jobs on or off campus for students with financial need, paying at least the federal minimum wage. Ask your school's financial aid office whether it takes part.",
          "link": {
            "title": "StudentAid.gov: Work-Study Jobs",
            "url": "https://studentaid.gov/understand-aid/types/work-study"
          }
        },
        {
          "id": "direct-loans",
          "title": "Federal student loans",
          "text": "Loans have to be paid back. Subsidized loans are for undergraduates with financial need, and the government pays the interest while you are in school at least half-time. Unsubsidized loans do not need financial need, and interest adds up from the start. Your school decides how much you can borrow, within federal limits.",
          "link": {
            "title": "StudentAid.gov: Subsidized and Unsubsidized Loans",
            "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"
          }
        },
        {
          "id": "plus-loans",
          "title": "PLUS loans",
          "text": "Parents of dependent undergraduates can borrow a Parent PLUS loan after a credit check. Since 1 July 2026, graduate students borrowing for a new program can no longer get a Grad PLUS loan, and new borrowing limits apply.",
          "link": {
            "title": "StudentAid.gov: PLUS Loans",
            "url": "https://studentaid.gov/understand-aid/types/loans/plus"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: Filling Out the FAFSA Form",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "StudentAid.gov: Federal Pell Grants",
          "url": "https://studentaid.gov/understand-aid/types/grants/pell"
        },
        {
          "title": "StudentAid.gov: FSEOG",
          "url": "https://studentaid.gov/understand-aid/types/grants/fseog"
        },
        {
          "title": "StudentAid.gov: Work-Study Jobs",
          "url": "https://studentaid.gov/understand-aid/types/work-study"
        },
        {
          "title": "StudentAid.gov: Subsidized and Unsubsidized Loans",
          "url": "https://studentaid.gov/understand-aid/types/loans/subsidized-unsubsidized"
        },
        {
          "title": "StudentAid.gov: PLUS Loans",
          "url": "https://studentaid.gov/understand-aid/types/loans/plus"
        }
      ]
    },
    {
      "key": "florida-aid",
      "revision": 2,
      "topic": "paying",
      "region": "FL",
      "title": "Florida aid",
      "summary": "Florida's own scholarships and grants, run by the Office of Student Financial Assistance.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-fafsa-deadline",
          "title": "Florida's FAFSA deadline",
          "text": "For 2027–28 aid, Florida's FAFSA deadline is 15 May 2027 (the date your form is processed). Your school may set an earlier one.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Florida FAFSA deadline for 2027–28 aid",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "ffaa",
          "title": "Florida Financial Aid Application (FFAA)",
          "text": "Florida's scholarships use their own form, the FFAA, separate from the FAFSA. High school seniors can file it from 1 October of their senior year.",
          "link": {
            "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
          }
        },
        {
          "id": "bright-futures",
          "title": "Bright Futures",
          "text": "Lottery-funded scholarships for Florida high school graduates, based on grades, test scores and 100 hours of volunteer service or paid work. 2027 graduates must file the FFAA between 1 October 2026 and 31 August 2027, or they cannot get the scholarship.",
          "link": {
            "title": "Florida OSFA: Bright Futures Scholarship Program",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"
          },
          "dates": [
            {
              "title": "Bright Futures: last day for 2027 graduates to file the FFAA",
              "date": "2027-08-31"
            }
          ]
        },
        {
          "id": "fsag",
          "title": "Florida Student Assistance Grant (FSAG)",
          "text": "A grant for Florida residents in an undergraduate degree program who have substantial financial need. You apply through the FAFSA; each school sets its own deadline and amount, so ask its financial aid office.",
          "link": {
            "title": "Florida OSFA: FSAG fact sheet",
            "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"
          }
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
        },
        {
          "title": "Florida OSFA: 2027-28 FFAA Reference Guide",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/FFAA%20Guide.pdf"
        },
        {
          "title": "Florida OSFA: Bright Futures Student Handbook, Chapter 1 (2026-27)",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/BFHandbookChapter1.pdf"
        },
        {
          "title": "Florida OSFA: Bright Futures Scholarship Program",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPBFMAIN/SAPBFMAIN"
        },
        {
          "title": "Florida OSFA: FSAG fact sheet (2026-27)",
          "url": "https://www.floridastudentfinancialaidsg.org/PDF/factsheets/FSAG.pdf"
        }
      ]
    },
    {
      "key": "state-aid-deadlines-a-m",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "State aid deadlines: Alabama to Mississippi",
      "summary": "Each state's own FAFSA date for 2027–28 aid, from StudentAid.gov's list. Many schools set earlier dates, so ask yours too.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ],
      "entries": [
        {
          "id": "alabama",
          "title": "Alabama",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "alaska",
          "title": "Alaska",
          "text": "Alaska Education Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Alaska Performance Scholarship: file by 30 June 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Alaska Performance Scholarship: FAFSA priority date",
              "date": "2027-06-30"
            }
          ]
        },
        {
          "id": "arizona",
          "title": "Arizona",
          "text": "Arizona Promise Program: file by 1 April 2027 for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arizona Promise Program: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "arkansas",
          "title": "Arkansas",
          "text": "Governor's Scholars (Distinguished): file by 1 March 2027. Academic Challenge and Governor's Scholars (Non-Distinguished): by 1 July 2027. Arkansas Future Grant: by 1 July 2027 for the fall term, by 10 January 2028 for spring.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Arkansas Governor's Scholars (Distinguished): FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "Arkansas Academic Challenge and Future Grant (fall): FAFSA deadline",
              "date": "2027-07-01"
            },
            {
              "title": "Arkansas Future Grant (spring): FAFSA deadline",
              "date": "2028-01-10"
            }
          ]
        },
        {
          "id": "california",
          "title": "California",
          "text": "Most state aid, including Cal Grant: file by 2 March 2027 (postmark date); for Cal Grant your school also sends your GPA by then. More community college Cal Grants: by 2 September 2027. If you can't use the FAFSA, California has its own form, the California Dream Act Application.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "California state aid and Cal Grant: FAFSA deadline",
              "date": "2027-03-02"
            },
            {
              "title": "California community college Cal Grant: FAFSA deadline",
              "date": "2027-09-02"
            }
          ]
        },
        {
          "id": "colorado",
          "title": "Colorado",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "connecticut",
          "title": "Connecticut",
          "text": "File by 15 February 2027 (midnight Central time) for priority. Your school may ask for more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Connecticut: FAFSA priority date",
              "date": "2027-02-15"
            }
          ]
        },
        {
          "id": "delaware",
          "title": "Delaware",
          "text": "File by 15 May 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Delaware: FAFSA deadline",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "district-of-columbia",
          "title": "District of Columbia",
          "text": "File by 25 June 2027 for priority. DC Tuition Assistance Grant: finish the DC OneApp and send its papers by 1 July 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "District of Columbia: FAFSA priority date",
              "date": "2027-06-25"
            },
            {
              "title": "DC Tuition Assistance Grant: DC OneApp priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "florida",
          "title": "Florida",
          "text": "File by 15 May 2027 (the date your form is processed). Florida's own programs are under Florida aid.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Florida FAFSA deadline for 2027–28 aid",
              "date": "2027-05-15"
            }
          ]
        },
        {
          "id": "georgia",
          "title": "Georgia",
          "text": "File as soon as you can after 1 October 2026. GAfutures.org has Georgia's programs; you may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "hawaii",
          "title": "Hawaii",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "idaho",
          "title": "Idaho",
          "text": "Opportunity Scholarship: file by 1 March 2027 (midnight Mountain time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Idaho Opportunity Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "illinois",
          "title": "Illinois",
          "text": "Monetary Award Program: file as soon as you can after 1 October 2026; money is given until it runs out. isac.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "indiana",
          "title": "Indiana",
          "text": "File by 15 April 2027 for the Adult Student Grant, Workforce Ready Grant, Frank O'Bannon Grant and 21st Century Scholarship.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Indiana state aid: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "iowa",
          "title": "Iowa",
          "text": "File by 1 July 2027 (midnight Central time). Some programs have earlier dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Iowa: FAFSA deadline",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "kansas",
          "title": "Kansas",
          "text": "File by 1 April 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Kansas: FAFSA priority date",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "kentucky",
          "title": "Kentucky",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "louisiana",
          "title": "Louisiana",
          "text": "File by 30 June 2028. The state suggests filing by 1 February 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Louisiana: suggested FAFSA date",
              "date": "2027-02-01"
            },
            {
              "title": "Louisiana: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "maine",
          "title": "Maine",
          "text": "File by 1 May 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maine: FAFSA deadline",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "maryland",
          "title": "Maryland",
          "text": "Howard P. Rawlings Educational Excellence Awards: file by 1 March 2027 (the date it is received).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Maryland Educational Excellence Awards: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "massachusetts",
          "title": "Massachusetts",
          "text": "File by 1 May 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Massachusetts: FAFSA priority date",
              "date": "2027-05-01"
            }
          ]
        },
        {
          "id": "michigan",
          "title": "Michigan",
          "text": "Michigan Competitive Scholarship and Michigan Tuition Grant: file by 1 July 2027 (midnight Central time) for priority.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Michigan scholarships and grants: FAFSA priority date",
              "date": "2027-07-01"
            }
          ]
        },
        {
          "id": "minnesota",
          "title": "Minnesota",
          "text": "State Grant: file by the 30th day of your term. North Star Promise: file by 1 February 2027 for priority. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Minnesota North Star Promise: FAFSA priority date",
              "date": "2027-02-01"
            }
          ]
        },
        {
          "id": "mississippi",
          "title": "Mississippi",
          "text": "HELP Grant: file by 30 April 2027. MTAG and MESG grants: file by 15 October 2027 (both midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Mississippi HELP Grant: FAFSA deadline",
              "date": "2027-04-30"
            },
            {
              "title": "Mississippi MTAG and MESG: FAFSA deadline",
              "date": "2027-10-15"
            }
          ]
        }
      ]
    },
    {
      "key": "state-aid-deadlines-m-w",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "State aid deadlines: Missouri to Wyoming, and territories",
      "summary": "Each state's own FAFSA date for 2027–28 aid, from StudentAid.gov's list. Many schools set earlier dates, so ask yours too.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ],
      "entries": [
        {
          "id": "missouri",
          "title": "Missouri",
          "text": "File by 1 February 2027 for priority. Forms are taken until 1 April 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Missouri: FAFSA priority date",
              "date": "2027-02-01"
            },
            {
              "title": "Missouri: last day for the FAFSA",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "montana",
          "title": "Montana",
          "text": "File as soon as you can after 1 October 2026 for priority. You may need more forms: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "nebraska",
          "title": "Nebraska",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "nevada",
          "title": "Nevada",
          "text": "Silver State Opportunity Grant: file as soon as you can after 1 October 2026; money is given until it runs out. Nevada Promise Scholarship: by 1 April 2027. Other aid: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Nevada Promise Scholarship: FAFSA deadline",
              "date": "2027-04-01"
            }
          ]
        },
        {
          "id": "new-hampshire",
          "title": "New Hampshire",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "new-jersey",
          "title": "New Jersey",
          "text": "Tuition Aid Grant: if you had it in 2026–27, file by 15 April 2027. Everyone else: by 15 September 2027 for fall and spring, or by 15 February 2028 for spring only (11 p.m. Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New Jersey Tuition Aid Grant (renewing): FAFSA deadline",
              "date": "2027-04-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (fall and spring): FAFSA deadline",
              "date": "2027-09-15"
            },
            {
              "title": "New Jersey Tuition Aid Grant (spring only): FAFSA deadline",
              "date": "2028-02-15"
            }
          ]
        },
        {
          "id": "new-mexico",
          "title": "New Mexico",
          "text": "No state FAFSA deadline is listed for 2027–28; priority dates vary by school. Ask the financial aid office at your school; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "new-york",
          "title": "New York",
          "text": "File by 30 June 2028 (midnight Central time). You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "New York: FAFSA deadline",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "north-carolina",
          "title": "North Carolina",
          "text": "Priority dates depend on your school: private schools, as soon as you can after 1 October 2026; UNC System schools and community colleges, by 1 June 2027. Money is given until it runs out. CFNC.org has more.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "North Carolina UNC System and community colleges: FAFSA priority date",
              "date": "2027-06-01"
            }
          ]
        },
        {
          "id": "north-dakota",
          "title": "North Dakota",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "ohio",
          "title": "Ohio",
          "text": "File by 1 October 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Ohio: FAFSA deadline",
              "date": "2027-10-01"
            }
          ]
        },
        {
          "id": "oklahoma",
          "title": "Oklahoma",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "oregon",
          "title": "Oregon",
          "text": "Oregon Opportunity Grant: file the FAFSA or the Oregon Student Aid Application as soon as you can after 1 October 2026; money is given until it runs out. OSAC private scholarships: by 1 March 2027. Oregon Promise and other state grants: ask Oregon's Office of Student Access and Completion.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Oregon OSAC scholarships: FAFSA deadline",
              "date": "2027-03-01"
            }
          ]
        },
        {
          "id": "pennsylvania",
          "title": "Pennsylvania",
          "text": "Most students: file by 1 May 2027. First-time applicants at a community college, business, trade or technical school, hospital school of nursing, open-admission college or two-year program that doesn't transfer: by 1 August 2027.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Pennsylvania: FAFSA deadline for most students",
              "date": "2027-05-01"
            },
            {
              "title": "Pennsylvania (community, trade and two-year schools): FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "rhode-island",
          "title": "Rhode Island",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "south-carolina",
          "title": "South Carolina",
          "text": "Need-based grants: file as soon as you can after 1 October 2026; first come, first served. SC Tuition Grants (private colleges in South Carolina only): by 1 August 2027 (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "SC Tuition Grants: FAFSA deadline",
              "date": "2027-08-01"
            }
          ]
        },
        {
          "id": "south-dakota",
          "title": "South Dakota",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "tennessee",
          "title": "Tennessee",
          "text": "State grant: if you had it in 2026–27, file by 1 April 2027; other awards are first come, first served. Tennessee Promise: by 1 April 2027. Lottery scholarships: by 1 September 2027 for fall, 1 March 2028 for spring and 1 May 2028 for summer (midnight Central time).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Tennessee state grant and Tennessee Promise: FAFSA deadline",
              "date": "2027-04-01"
            },
            {
              "title": "Tennessee lottery scholarships (fall): FAFSA deadline",
              "date": "2027-09-01"
            },
            {
              "title": "Tennessee lottery scholarships (spring): FAFSA deadline",
              "date": "2028-03-01"
            }
          ]
        },
        {
          "id": "texas",
          "title": "Texas",
          "text": "File by 15 January 2027 for priority. Private and two-year schools may set other dates: ask your school.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "Texas: FAFSA priority date",
              "date": "2027-01-15"
            }
          ]
        },
        {
          "id": "utah",
          "title": "Utah",
          "text": "Opportunity Scholarship: opportunityscholarship.org gives its FAFSA deadline. Other state aid: ask your school; money is given until it runs out.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "vermont",
          "title": "Vermont",
          "text": "File as soon as you can after 1 October 2026; money is given until it runs out. You may need more forms.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "virginia",
          "title": "Virginia",
          "text": "File as soon as you can after 1 October 2026; deadlines vary by school. If you can't get federal aid but meet Virginia's rules, use the Virginia Alternative State Aid Application instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "washington",
          "title": "Washington",
          "text": "File as soon as you can after 1 October 2026. If you can't get federal aid but meet Washington's rules, use the Washington Application for State Financial Aid (WASFA) instead.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "west-virginia",
          "title": "West Virginia",
          "text": "PROMISE Scholarship: file by 1 March 2027; new applicants also fill in a form at cfwv.com. WV Higher Education Grant and WV Invests Grant: by 15 April 2027 (WV Invests also needs a form at cfwv.com).",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          },
          "dates": [
            {
              "title": "West Virginia PROMISE Scholarship: FAFSA deadline",
              "date": "2027-03-01"
            },
            {
              "title": "West Virginia state grants: FAFSA deadline",
              "date": "2027-04-15"
            }
          ]
        },
        {
          "id": "wisconsin",
          "title": "Wisconsin",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "wyoming",
          "title": "Wyoming",
          "text": "No state FAFSA deadline is listed for 2027–28. Ask the financial aid office at your school about state aid and its deadline; you may need forms besides the FAFSA.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        },
        {
          "id": "territories",
          "title": "U.S. territories and freely associated states",
          "text": "Puerto Rico, Guam, the U.S. Virgin Islands, American Samoa, Micronesia and Palau list no deadline: ask your school. The Marshall Islands and the Northern Mariana Islands: file as soon as you can after 1 October 2026.",
          "link": {
            "title": "StudentAid.gov: FAFSA Application Deadlines",
            "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
          }
        }
      ]
    },
    {
      "key": "aid-finders",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Where to look for more",
      "summary": "Free places to find more money for school. LearningApp does not list private scholarships or say who qualifies.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "school-aid-office",
          "title": "Your school's financial aid office",
          "text": "The office at the school you plan to attend decides most of your aid, knows its own scholarships and deadlines, and helps for free."
        },
        {
          "id": "scholarship-finder",
          "title": "CareerOneStop Scholarship Finder",
          "text": "A free scholarship search from CareerOneStop, sponsored by the U.S. Department of Labor. Check each scholarship's rules on the sponsor's own site.",
          "link": {
            "title": "CareerOneStop: Scholarship Finder",
            "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
          }
        },
        {
          "id": "state-aid-agency",
          "title": "Florida's student aid office",
          "text": "The Office of Student Financial Assistance runs Florida's scholarships and grants and answers questions about them.",
          "link": {
            "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
            "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
          }
        }
      ],
      "sources": [
        {
          "title": "CareerOneStop: Scholarship Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
        },
        {
          "title": "Florida OSFA: Florida Student Scholarship and Grant Programs",
          "url": "https://www.floridastudentfinancialaidsg.org/SAPHome/SAPHome"
        }
      ]
    },
    {
      "key": "aid-scam-rules",
      "revision": 1,
      "topic": "paying",
      "region": "US",
      "title": "Spot a scholarship or aid scam",
      "summary": "Rules from the Federal Trade Commission. They apply to every offer, however official it looks.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "never-pay",
          "title": "Never pay to apply",
          "text": "Never pay to apply for a scholarship, and never pay anyone to fill in or send your FAFSA. A \"processing fee\" or \"redemption fee\" means walk away."
        },
        {
          "id": "keep-login",
          "title": "Keep your login to yourself",
          "text": "Never share your StudentAid.gov username and password (your FSA ID) with anyone, including companies or consultants. Only you and your family fill in your FAFSA."
        },
        {
          "id": "warning-words",
          "title": "Warning words",
          "text": "It is a scam if they say the scholarship is guaranteed or your money back, that you can't get this information anywhere else, that they need your card or bank number to hold it, or that you are a finalist in a contest you never entered."
        },
        {
          "id": "seminars",
          "title": "Seminars and pressure",
          "text": "Don't pay at a seminar or under pressure. Look the company up with the words \"complaint\" and \"scam\" first, and ask a school counselor or financial aid office, who help for free."
        },
        {
          "id": "report",
          "title": "Report it",
          "text": "Report a scam to the FTC at ReportFraud.ftc.gov.",
          "link": {
            "title": "FTC: ReportFraud.ftc.gov",
            "url": "https://reportfraud.ftc.gov/"
          }
        }
      ],
      "sources": [
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "FTC: ReportFraud.ftc.gov",
          "url": "https://reportfraud.ftc.gov/"
        }
      ]
    },
    {
      "key": "training-finders",
      "revision": 2,
      "topic": "training",
      "region": "US",
      "title": "Find training and apprenticeships",
      "summary": "Free official places to find training, apprenticeships and help near you. LearningApp does not rank programs or say who qualifies.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "apprenticeship-finder",
          "title": "Apprenticeship Finder",
          "text": "Apprenticeships are paid jobs with training. The U.S. Department of Labor's finder searches open apprenticeship jobs by job or place. You apply with the employer.",
          "link": {
            "title": "Apprenticeship.gov: Apprenticeship Finder",
            "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
          }
        },
        {
          "id": "training-programs",
          "title": "Training programs with results",
          "text": "Programs that states approved for job-training funds, with how many people finished and found work. Search by program or place, then ask the provider or your American Job Center about costs and help paying.",
          "link": {
            "title": "TrainingProviderResults.gov",
            "url": "https://www.trainingproviderresults.gov/"
          },
          "fallback": "If the link doesn't open, search for TrainingProviderResults.gov, or ask your American Job Center for the approved training list in your state."
        },
        {
          "id": "apprenticeship-offices",
          "title": "Apprenticeship offices",
          "text": "The U.S. Department of Labor lists its apprenticeship offices by state. Some states, Florida among them, run their own apprenticeship agency.",
          "link": {
            "title": "Apprenticeship.gov: State Offices",
            "url": "https://www.apprenticeship.gov/about-us/state-office"
          }
        },
        {
          "id": "job-centers",
          "title": "American Job Centers",
          "text": "Free local centers that help with job searches, training and résumés. Find the nearest one by city, state or ZIP code.",
          "link": {
            "title": "CareerOneStop: American Job Center Finder",
            "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
          }
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Apprenticeship Finder",
          "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
        },
        {
          "title": "TrainingProviderResults.gov",
          "url": "https://www.trainingproviderresults.gov/"
        },
        {
          "title": "Apprenticeship.gov: State Offices",
          "url": "https://www.apprenticeship.gov/about-us/state-office"
        },
        {
          "title": "CareerOneStop: American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        }
      ]
    },
    {
      "key": "florida-training",
      "revision": 1,
      "topic": "training",
      "region": "FL",
      "title": "Training help in Florida",
      "summary": "Florida's own offices for apprenticeships and career help.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-apprenticeship-office",
          "title": "Florida's apprenticeship office",
          "text": "The Florida Department of Education's Office of Apprenticeship is Florida's official apprenticeship agency. Its page links a map of registered apprenticeship programs and the staff for each region.",
          "link": {
            "title": "Florida Department of Education: Registered Apprenticeship Programs",
            "url": "https://www.fldoe.org/academics/career-adult-edu/apprenticeship-programs/"
          }
        },
        {
          "id": "careersource-florida",
          "title": "CareerSource Florida career centers",
          "text": "Florida's network of local career centers helps with job searches, training and résumés, online, by phone or by appointment.",
          "link": {
            "title": "CareerSource Florida: Career Services",
            "url": "https://careersourceflorida.com/career-services/"
          }
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Education: Registered Apprenticeship Programs",
          "url": "https://www.fldoe.org/academics/career-adult-edu/apprenticeship-programs/"
        },
        {
          "title": "CareerSource Florida: Career Services",
          "url": "https://careersourceflorida.com/career-services/"
        }
      ]
    },
    {
      "key": "job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "US",
      "title": "Official places to look for jobs",
      "summary": "Free job searches run by the government, and how to spot a fake job.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "usajobs",
          "title": "USAJOBS",
          "text": "The federal government's official job site. Applying for a federal job is always free.",
          "link": {
            "title": "USAJOBS: the federal government's official employment site",
            "url": "https://www.usajobs.gov/"
          },
          "fallback": "If the link doesn't open, search for USAJOBS and check that the address ends in .gov."
        },
        {
          "id": "careeronestop-job-finder",
          "title": "CareerOneStop Job Finder",
          "text": "A job search from CareerOneStop, sponsored by the U.S. Department of Labor. Postings come from employers and state job banks, are checked by the National Labor Exchange, and link to where you apply.",
          "link": {
            "title": "CareerOneStop: Job Finder",
            "url": "https://www.careeronestop.org/Toolkit/Jobs/find-jobs.aspx"
          },
          "fallback": "If the link doesn't open, go to careeronestop.org and choose Jobs, then Job Finder."
        },
        {
          "id": "job-scams",
          "title": "Signs of a job scam",
          "text": "Honest employers never ask you to pay to get a job. If someone sends you a check and asks you to keep part and send the rest back, it is a scam: the check will bounce and you will owe the bank.",
          "link": {
            "title": "FTC Consumer Advice: Job Scams",
            "url": "https://consumer.ftc.gov/articles/job-scams"
          },
          "fallback": "If the link doesn't open, search for job scams on consumer.ftc.gov, the Federal Trade Commission's site."
        }
      ],
      "sources": [
        {
          "title": "USAJOBS: the federal government's official employment site",
          "url": "https://www.usajobs.gov/"
        },
        {
          "title": "CareerOneStop: Job Finder",
          "url": "https://www.careeronestop.org/Toolkit/Jobs/find-jobs.aspx"
        },
        {
          "title": "FTC Consumer Advice: Job Scams",
          "url": "https://consumer.ftc.gov/articles/job-scams"
        }
      ]
    },
    {
      "key": "florida-job-sites",
      "revision": 1,
      "topic": "jobs",
      "region": "FL",
      "title": "Jobs in Florida",
      "summary": "Florida's own job site and career centers.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "employ-florida",
          "title": "Employ Florida",
          "text": "Florida's online job and career help, run by FloridaCommerce and CareerSource Florida with about 100 career centers around the state.",
          "link": {
            "title": "Employ Florida",
            "url": "https://www.employflorida.com/"
          },
          "fallback": "If the link doesn't open, search for Employ Florida, or call 1-800-438-4128."
        }
      ],
      "sources": [
        {
          "title": "Employ Florida",
          "url": "https://www.employflorida.com/"
        }
      ]
    },
    {
      "key": "entrance-tests",
      "revision": 1,
      "topic": "school",
      "region": "US",
      "title": "Tests to get in",
      "summary": "Each school says which tests it wants, and many colleges don't require the SAT or ACT. Check the school's own admission page first.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "ged",
          "title": "The GED test",
          "text": "If you didn't finish high school, the GED earns a high school equivalency diploma. It has four subjects (math, science, social studies, and reasoning through language arts) that you can take together or one at a time at an official test center. A free account on the official site has study help and lets you schedule.",
          "link": {
            "title": "GED: the official site of the GED test",
            "url": "https://www.ged.com/"
          },
          "fallback": "If the link doesn't open, search for the official GED site, ged.com."
        },
        {
          "id": "sat",
          "title": "The SAT",
          "text": "A college admissions test from College Board. Eligible students can take it with a fee waiver; the SAT site explains who qualifies.",
          "link": {
            "title": "College Board: The SAT",
            "url": "https://satsuite.collegeboard.org/sat"
          },
          "fallback": "If the link doesn't open, go to collegeboard.org and choose the SAT."
        },
        {
          "id": "act",
          "title": "The ACT",
          "text": "A college admissions test in English, math and reading, with optional science and writing. ACT has a fee waiver program based on where you live and your household income.",
          "link": {
            "title": "ACT: The ACT test for students",
            "url": "https://www.act.org/content/act/en/products-and-services/the-act.html"
          },
          "fallback": "If the link doesn't open, go to act.org and choose The ACT."
        },
        {
          "id": "accuplacer",
          "title": "ACCUPLACER placement tests",
          "text": "Some colleges use ACCUPLACER to place you in the right first courses, for example in math or writing. Ask your college whether you need it; the official site has practice.",
          "link": {
            "title": "College Board: ACCUPLACER for students",
            "url": "https://accuplacer.collegeboard.org/students"
          },
          "fallback": "If the link doesn't open, go to collegeboard.org and search for ACCUPLACER."
        },
        {
          "id": "health-program-tests",
          "title": "Nursing and health program tests",
          "text": "Some nursing and health programs ask for an entrance test, such as the ATI TEAS, which you can take at a school, a testing center or online with a remote proctor. Your program tells you which test it wants and the score it needs.",
          "link": {
            "title": "ATI: the ATI TEAS exam",
            "url": "https://www.atitesting.com/teas"
          },
          "fallback": "If the link doesn't open, ask the program's admissions office which entrance test it uses."
        }
      ],
      "sources": [
        {
          "title": "GED: the official site of the GED test",
          "url": "https://www.ged.com/"
        },
        {
          "title": "College Board: The SAT",
          "url": "https://satsuite.collegeboard.org/sat"
        },
        {
          "title": "ACT: The ACT test for students",
          "url": "https://www.act.org/content/act/en/products-and-services/the-act.html"
        },
        {
          "title": "College Board: ACCUPLACER for students",
          "url": "https://accuplacer.collegeboard.org/students"
        },
        {
          "title": "ATI: the ATI TEAS exam",
          "url": "https://www.atitesting.com/teas"
        }
      ]
    },
    {
      "key": "florida-school",
      "revision": 1,
      "topic": "school",
      "region": "FL",
      "title": "Finishing high school as an adult in Florida",
      "summary": "Florida's free and low-cost adult education programs.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-adult-education",
          "title": "Adult education in Florida",
          "text": "Florida's adult education programs are for people 16 or older who are not in school and don't have a high school diploma. They include GED preparation, and adult learners can earn a high school diploma or its equivalent by passing the GED tests.",
          "link": {
            "title": "Florida Department of Education: Adult Education",
            "url": "https://www.fldoe.org/academics/career-adult-edu/adult-edu/"
          },
          "fallback": "If the link doesn't open, go to fldoe.org and search for Adult Education."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Education: Adult Education",
          "url": "https://www.fldoe.org/academics/career-adult-edu/adult-edu/"
        }
      ]
    },
    {
      "key": "licence-after-exam",
      "revision": 1,
      "topic": "licences",
      "region": "US",
      "title": "After you pass: getting the licence",
      "summary": "Passing the exam is usually not the last step. Here is what normally comes next, and where to find your state's rules.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "license-finder",
          "title": "Find what your licence needs",
          "text": "Licence rules differ by state. CareerOneStop's License Finder searches by job, licence name or the state agency in charge.",
          "link": {
            "title": "CareerOneStop: License Finder",
            "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
          },
          "fallback": "If the link doesn't open, search for the name of your job with your state and the words licensing board."
        },
        {
          "id": "apply-to-the-board",
          "title": "Apply to the state board",
          "text": "You normally apply to the state board or agency for the licence, pay its fee and wait for approval before you work. The board's own site lists the steps; check that its address ends in .gov."
        },
        {
          "id": "background-check",
          "title": "Background checks and fingerprints",
          "text": "Many licences, especially in health care, need a background check with fingerprints taken at an approved place."
        },
        {
          "id": "keep-it-current",
          "title": "Keep it current",
          "text": "Most licences must be renewed, and many need continuing education hours before you renew. Note your renewal date somewhere you will see it."
        }
      ],
      "sources": [
        {
          "title": "CareerOneStop: License Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
        },
        {
          "title": "Florida Board of Nursing: Licensing",
          "url": "https://floridasnursing.gov/licensing/"
        }
      ]
    },
    {
      "key": "florida-licences",
      "revision": 1,
      "topic": "licences",
      "region": "FL",
      "title": "Licences in Florida",
      "summary": "Florida's licensing agencies, and what the nursing board says about timing.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "florida-dbpr",
          "title": "Trade and business licences (DBPR)",
          "text": "The Florida Department of Business and Professional Regulation licenses many trades and professions, such as real estate, cosmetology and barbers. Some of them apply and manage their licence online in its MyDBPR portal.",
          "link": {
            "title": "Florida Department of Business and Professional Regulation",
            "url": "https://www2.myfloridalicense.com/"
          },
          "fallback": "If the link doesn't open, search for Florida DBPR and check that the address is myfloridalicense.com."
        },
        {
          "id": "florida-health-licences",
          "title": "Health care licences",
          "text": "The Florida Department of Health's Medical Quality Assurance site is where health care practitioners apply for a licence, check their application and renew. Continuing education is checked when you renew.",
          "link": {
            "title": "FL HealthSource: Florida Department of Health, Medical Quality Assurance",
            "url": "https://flhealthsource.gov/"
          },
          "fallback": "If the link doesn't open, search for FL HealthSource."
        },
        {
          "id": "florida-health-screening",
          "title": "Background screening for health care",
          "text": "Since 1 July 2025, most health care practitioners need a background screening with Livescan fingerprints when they first apply and when they renew. It is done at an approved Livescan provider.",
          "link": {
            "title": "FL HealthSource: Initiate a Screening",
            "url": "https://www.flhealthsource.gov/background-screening/"
          },
          "fallback": "If the link doesn't open, go to flhealthsource.gov and search for background screening."
        },
        {
          "id": "florida-nursing",
          "title": "Nursing licences",
          "text": "The Florida Board of Nursing says an application can take two to six months and recommends that you don't accept a nursing job until you are licensed. Nursing licences are renewed every two years.",
          "link": {
            "title": "Florida Board of Nursing: Licensing",
            "url": "https://floridasnursing.gov/licensing/"
          },
          "fallback": "If the link doesn't open, search for Florida Board of Nursing licensing."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of Business and Professional Regulation",
          "url": "https://www2.myfloridalicense.com/"
        },
        {
          "title": "FL HealthSource: Florida Department of Health, Medical Quality Assurance",
          "url": "https://flhealthsource.gov/"
        },
        {
          "title": "FL HealthSource: Initiate a Screening",
          "url": "https://www.flhealthsource.gov/background-screening/"
        },
        {
          "title": "Florida Board of Nursing: Licensing",
          "url": "https://floridasnursing.gov/licensing/"
        }
      ]
    },
    {
      "key": "start-a-business",
      "revision": 1,
      "topic": "business",
      "region": "US",
      "title": "Starting a business: the official steps",
      "summary": "Free official guides and free advice. You never need to pay anyone for forms the government gives you free.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sba-launch",
          "title": "The SBA's launch steps",
          "text": "The U.S. Small Business Administration's guide covers each step: choose a location, a business structure and a name, register, get tax ID numbers, apply for licences and permits, and open a business bank account and get insurance.",
          "link": {
            "title": "U.S. Small Business Administration: Launch your business",
            "url": "https://www.sba.gov/counseling/launch-your-business/"
          },
          "fallback": "If the link doesn't open, go to sba.gov and search for launch your business."
        },
        {
          "id": "ein",
          "title": "A tax number (EIN) is free",
          "text": "Get an Employer Identification Number from the IRS online, free. You never have to pay for one; watch out for websites that charge.",
          "link": {
            "title": "IRS: Get an employer identification number",
            "url": "https://www.irs.gov/businesses/small-businesses-self-employed/get-an-employer-identification-number"
          },
          "fallback": "If the link doesn't open, go to irs.gov and search for EIN."
        },
        {
          "id": "score",
          "title": "A free mentor (SCORE)",
          "text": "SCORE matches you with a free volunteer business mentor near you and runs free online workshops.",
          "link": {
            "title": "SCORE: Free business mentoring",
            "url": "https://www.score.org/"
          },
          "fallback": "If the link doesn't open, search for SCORE business mentoring."
        },
        {
          "id": "sbdc",
          "title": "Free advice near you (SBDC)",
          "text": "Small Business Development Centers give free one-to-one advice and low-cost training. Find yours by ZIP code or state.",
          "link": {
            "title": "America's SBDC: Find your SBDC",
            "url": "https://americassbdc.org/find-your-sbdc/"
          },
          "fallback": "If the link doesn't open, search for small business development center with your state."
        },
        {
          "id": "business-offer-scams",
          "title": "Business offer scams",
          "text": "Be wary of offers that promise guaranteed income or a proven system, rush you to decide, keep asking for more money, or are more about recruiting people than selling something.",
          "link": {
            "title": "FTC Consumer Advice: When a business offer or coaching program is a scam",
            "url": "https://consumer.ftc.gov/articles/when-business-offer-or-coaching-program-scam"
          },
          "fallback": "If the link doesn't open, search for business offer scams on consumer.ftc.gov."
        }
      ],
      "sources": [
        {
          "title": "U.S. Small Business Administration: Launch your business",
          "url": "https://www.sba.gov/counseling/launch-your-business/"
        },
        {
          "title": "IRS: Get an employer identification number",
          "url": "https://www.irs.gov/businesses/small-businesses-self-employed/get-an-employer-identification-number"
        },
        {
          "title": "SCORE: Free business mentoring",
          "url": "https://www.score.org/"
        },
        {
          "title": "America's SBDC: Find your SBDC",
          "url": "https://americassbdc.org/find-your-sbdc/"
        },
        {
          "title": "FTC Consumer Advice: When a business offer or coaching program is a scam",
          "url": "https://consumer.ftc.gov/articles/when-business-offer-or-coaching-program-scam"
        }
      ]
    },
    {
      "key": "florida-business",
      "revision": 1,
      "topic": "business",
      "region": "FL",
      "title": "Starting a business in Florida",
      "summary": "Where Florida businesses register, and free help in every county.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sunbiz",
          "title": "Register your business (Sunbiz)",
          "text": "The Florida Department of State's Division of Corporations, known as Sunbiz, is where you form a Florida LLC or corporation, register a fictitious (trade) name and file the yearly annual report.",
          "link": {
            "title": "Florida Department of State: Division of Corporations (Sunbiz)",
            "url": "https://dos.fl.gov/sunbiz/"
          },
          "fallback": "If the link doesn't open, search for Sunbiz and check that the address ends in fl.gov."
        },
        {
          "id": "florida-sales-tax",
          "title": "Sales tax registration",
          "text": "If you will sell taxable goods or services, register with the Florida Department of Revenue as a sales tax dealer before you start. You can apply online.",
          "link": {
            "title": "Florida Department of Revenue: Account Registration",
            "url": "https://floridarevenue.com/taxes/eservices/Pages/registration.aspx"
          },
          "fallback": "If the link doesn't open, go to floridarevenue.com and search for registration."
        },
        {
          "id": "florida-sbdc",
          "title": "Florida SBDC Network",
          "text": "No-cost, confidential business advice from more than 40 offices covering all 67 Florida counties.",
          "link": {
            "title": "Florida SBDC Network",
            "url": "https://floridasbdc.org/"
          },
          "fallback": "If the link doesn't open, search for Florida SBDC."
        }
      ],
      "sources": [
        {
          "title": "Florida Department of State: Division of Corporations (Sunbiz)",
          "url": "https://dos.fl.gov/sunbiz/"
        },
        {
          "title": "Florida Department of Revenue: Account Registration",
          "url": "https://floridarevenue.com/taxes/eservices/Pages/registration.aspx"
        },
        {
          "title": "Florida SBDC Network",
          "url": "https://floridasbdc.org/"
        }
      ]
    },
    {
      "key": "find-your-people",
      "revision": 1,
      "topic": "hobbies",
      "region": "US",
      "title": "Find people who do it",
      "summary": "Clubs, leagues, classes and events, for fun or for competing.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "national-governing-bodies",
          "title": "Your sport's national body",
          "text": "Each Olympic and Paralympic sport in the U.S. has a national governing body in charge of training, competition and development, such as USA Swimming or USA Basketball. Their sites are a good place to look for clubs and competitions. The U.S. Olympic & Paralympic Committee keeps the list.",
          "link": {
            "title": "USOPC: National Governing Bodies & USOPC Managed Sports",
            "url": "https://www.usopc.org/NGB-IMS"
          },
          "fallback": "If the link doesn't open, search for USA and the name of your sport."
        },
        {
          "id": "parks-and-recreation",
          "title": "Parks and recreation near you",
          "text": "City and county parks and recreation departments often run leagues, classes and events for adults and young people. Search for your city or county with the words parks and recreation."
        },
        {
          "id": "public-library",
          "title": "Your public library",
          "text": "Libraries often host free clubs, classes and events for hobbies such as games, crafts, writing and music. Ask at the desk or look at your library's events page."
        },
        {
          "id": "special-olympics",
          "title": "Special Olympics",
          "text": "Year-round sports training and competition for people with intellectual disabilities, with a finder for your local program.",
          "link": {
            "title": "Special Olympics: Find Special Olympics near you",
            "url": "https://www.specialolympics.org/programs"
          },
          "fallback": "If the link doesn't open, search for Special Olympics with your state."
        },
        {
          "id": "four-h",
          "title": "4-H, for young people",
          "text": "Clubs and activities for young people, run through each county's Extension office. Find yours by state and county.",
          "link": {
            "title": "4-H: Find your local 4-H",
            "url": "https://4-h.org/about/find/"
          },
          "fallback": "If the link doesn't open, search for 4-H with your county."
        }
      ],
      "sources": [
        {
          "title": "USOPC: National Governing Bodies & USOPC Managed Sports",
          "url": "https://www.usopc.org/NGB-IMS"
        },
        {
          "title": "Special Olympics: Find Special Olympics near you",
          "url": "https://www.specialolympics.org/programs"
        },
        {
          "title": "4-H: Find your local 4-H",
          "url": "https://4-h.org/about/find/"
        }
      ]
    },
    {
      "key": "florida-hobbies",
      "revision": 1,
      "topic": "hobbies",
      "region": "FL",
      "title": "Sports and the arts in Florida",
      "summary": "Statewide events and the state's arts office.",
      "volatility_class": "V3",
      "check_by": "2027-06-30",
      "entries": [
        {
          "id": "sunshine-state-games",
          "title": "Sunshine State Games",
          "text": "Florida's amateur Olympic-style sports events, run by the Florida Sports Foundation, in sports such as archery, swimming and table tennis.",
          "link": {
            "title": "Sunshine State Games",
            "url": "https://www.sunshinestategames.com/"
          },
          "fallback": "If the link doesn't open, search for Sunshine State Games Florida."
        },
        {
          "id": "florida-arts",
          "title": "Florida Division of Arts and Culture",
          "text": "The state's arts office: grants, arts education and news about arts and culture around Florida.",
          "link": {
            "title": "Florida Department of State: Division of Arts and Culture",
            "url": "https://dos.fl.gov/cultural/"
          },
          "fallback": "If the link doesn't open, search for Florida Division of Arts and Culture."
        }
      ],
      "sources": [
        {
          "title": "Sunshine State Games",
          "url": "https://www.sunshinestategames.com/"
        },
        {
          "title": "Florida Department of State: Division of Arts and Culture",
          "url": "https://dos.fl.gov/cultural/"
        }
      ]
    }
  ]
}
$manifest$::jsonb);

-- content/checklists/readiness_checklists.json
SELECT public.publish_readiness_checklists($manifest$
{
  "schema_version": 1,
  "about": "Readiness checklists (next-steps plan NS-1). Learner-facing text: needs the owner's approval before the switch learning.readiness_checklists is turned on. Published by the migration that calls public.publish_readiness_checklists with this exact JSON; validate with python tool/verify_readiness_checklists.py.",
  "check": {
    "checked_at": "2026-12-10",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each item compared with the official page it cites on 2026-12-08; items with no source are general advice and say so. The FAFSA checklist's dates, offered for reminders, were checked again on studentaid.gov on 2026-12-10."
  },
  "checklists": [
    {
      "key": "starting-a-job",
      "revision": 1,
      "title": "Starting a new job",
      "summary": "What to bring and know before your first day of work.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license",
        "course"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "id-and-work-permission",
          "text": "Bring proof of who you are and that you may work in the US: one document from List A (such as a US passport or a Permanent Resident Card), or one from List B (such as a driver's licence or state ID card) plus one from List C (such as a Social Security card or a certified birth certificate).",
          "why": "Every new employee fills in Form I-9. Your employer has to see the original documents within 3 business days of your first day of paid work.",
          "sources": [
            {
              "title": "USCIS: Form I-9 Acceptable Documents",
              "url": "https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents"
            },
            {
              "title": "USCIS: Completing Section 2 of Form I-9",
              "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-2-employer-review-and-attestation"
            }
          ]
        },
        {
          "id": "form-i9-section-1",
          "text": "Fill in Section 1 of Form I-9 by your first day of paid work.",
          "why": "That is the legal deadline. You can fill it in any time after you accept the job offer.",
          "sources": [
            {
              "title": "USCIS: Completing Section 1 of Form I-9",
              "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-1-employee-information-and-attestation"
            }
          ]
        },
        {
          "id": "hours-14-15",
          "text": "If you are 14 or 15: no more than 3 hours on a school day or 18 hours in a school week, and only between 7 a.m. and 7 p.m. (until 9 p.m. from 1 June to Labor Day).",
          "why": "These are the federal limits for workers aged 14 and 15.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor YouthRules: ages 14 and 15",
              "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-14-15"
            }
          ]
        },
        {
          "id": "jobs-16-17",
          "text": "If you are 16 or 17: you can work any hours, but not in jobs the government lists as hazardous, such as driving for work, using a forklift, roofing or using a power-driven meat slicer.",
          "why": "Hazardous jobs are off-limits until 18.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor YouthRules: ages 16 and 17",
              "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-16-17"
            },
            {
              "title": "U.S. Department of Labor: jobs off-limits for workers under 18",
              "url": "https://www.dol.gov/agencies/whd/child-labor/what-jobs-are-off-limits"
            }
          ]
        },
        {
          "id": "state-youth-rules",
          "text": "Check your state's rules for workers under 18 as well.",
          "why": "Where a state's rule is stricter than the federal rule, the state rule applies.",
          "only_if": "under_18",
          "sources": [
            {
              "title": "U.S. Department of Labor: state child labor standards",
              "url": "https://www.dol.gov/agencies/whd/state/child-labor"
            }
          ]
        },
        {
          "id": "licence-if-needed",
          "text": "If the job needs a state licence, make sure you have it before you start.",
          "why": "Some jobs, such as nursing or real estate, need a licence. If your goal has a licence checklist, it lists the steps.",
          "sources": [
            {
              "title": "CareerOneStop License Finder",
              "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "USCIS: Form I-9 Acceptable Documents",
          "url": "https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents"
        },
        {
          "title": "USCIS: Completing Section 2 of Form I-9",
          "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-2-employer-review-and-attestation"
        },
        {
          "title": "USCIS: Completing Section 1 of Form I-9",
          "url": "https://www.uscis.gov/i-9-central/completing-form-i-9/completing-section-1-employee-information-and-attestation"
        },
        {
          "title": "U.S. Department of Labor YouthRules: ages 14 and 15",
          "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-14-15"
        },
        {
          "title": "U.S. Department of Labor YouthRules: ages 16 and 17",
          "url": "https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-16-17"
        },
        {
          "title": "U.S. Department of Labor: jobs off-limits for workers under 18",
          "url": "https://www.dol.gov/agencies/whd/child-labor/what-jobs-are-off-limits"
        },
        {
          "title": "U.S. Department of Labor: state child labor standards",
          "url": "https://www.dol.gov/agencies/whd/state/child-labor"
        },
        {
          "title": "CareerOneStop License Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-licenses.aspx"
        }
      ]
    },
    {
      "key": "applying-for-a-job",
      "revision": 1,
      "title": "Applying for a job",
      "summary": "What to have ready before you apply.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license",
        "course"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "resume",
          "text": "A résumé with your contact details, experience, education and skills. Read it through for spelling mistakes before you send it.",
          "why": "In a study, recruiters were less likely to invite someone to interview when their résumé had spelling mistakes.",
          "sources": [
            {
              "title": "Sterkens et al. 2023, PLOS ONE: spelling errors in resumes",
              "url": "https://doi.org/10.1371/journal.pone.0283280"
            }
          ]
        },
        {
          "id": "save-posting",
          "text": "Save a copy of the job posting.",
          "why": "Postings are often taken down. You will want it again to prepare for the interview."
        },
        {
          "id": "meet-requirements",
          "text": "For each requirement the posting marks as required, make sure your résumé says plainly how you meet it.",
          "why": "Many employers use software that filters applications on their stated requirements before a person reads them.",
          "sources": [
            {
              "title": "Harvard Business School Working Knowledge: Hidden Workers (2021)",
              "url": "https://hbswk.hbs.edu/item/how-to-tap-the-talent-automated-hr-platforms-miss"
            }
          ]
        },
        {
          "id": "references",
          "text": "Ask two or three people whether they are happy to be a reference before you give their names.",
          "why": "A reference who expects the call gives a better answer."
        },
        {
          "id": "background-checks",
          "text": "Know your rights on background checks: an employer needs your written permission first, and if a report is used against you, you get a copy of it.",
          "why": "This is federal law (the Fair Credit Reporting Act).",
          "sources": [
            {
              "title": "FTC: Employer Background Checks and Your Rights",
              "url": "https://consumer.ftc.gov/articles/employer-background-checks-and-your-rights"
            }
          ]
        },
        {
          "id": "scams",
          "text": "Never pay to get a job, and never send money back from a cheque an employer sent you.",
          "why": "Honest employers never ask you to pay. These are signs of a scam.",
          "sources": [
            {
              "title": "FTC: Job Scams",
              "url": "https://consumer.ftc.gov/articles/job-scams"
            }
          ]
        },
        {
          "id": "free-help",
          "text": "Free help with résumés, job search and training is available at American Job Centers.",
          "why": "There are about 2,300 of them across the country.",
          "sources": [
            {
              "title": "CareerOneStop American Job Center Finder",
              "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
            }
          ]
        },
        {
          "id": "federal-two-pages",
          "text": "Applying for a federal job on USAJOBS: keep your résumé to two pages or fewer.",
          "why": "Federal agencies only accept résumés of up to two pages.",
          "only_if": "federal_job",
          "sources": [
            {
              "title": "OPM: two-page limit on federal resumes",
              "url": "https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Sterkens et al. 2023, PLOS ONE: spelling errors in resumes",
          "url": "https://doi.org/10.1371/journal.pone.0283280"
        },
        {
          "title": "Harvard Business School Working Knowledge: Hidden Workers (2021)",
          "url": "https://hbswk.hbs.edu/item/how-to-tap-the-talent-automated-hr-platforms-miss"
        },
        {
          "title": "FTC: Employer Background Checks and Your Rights",
          "url": "https://consumer.ftc.gov/articles/employer-background-checks-and-your-rights"
        },
        {
          "title": "FTC: Job Scams",
          "url": "https://consumer.ftc.gov/articles/job-scams"
        },
        {
          "title": "CareerOneStop American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        },
        {
          "title": "OPM: two-page limit on federal resumes",
          "url": "https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length"
        }
      ]
    },
    {
      "key": "applying-to-college",
      "revision": 1,
      "title": "Applying to college (first year)",
      "summary": "What a first-year college application usually asks for.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "transcript",
          "text": "Ask your school counsellor to send your high school transcript.",
          "why": "Counsellors send the school report and transcripts to colleges.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "activities",
          "text": "List your activities and any honours or awards.",
          "why": "The application asks for them.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "testing",
          "text": "Check each college's testing rules: some want SAT or ACT scores, and many are test-optional.",
          "why": "Every college sets its own testing requirements.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "recommendations",
          "text": "Check how many recommendations each college wants, and ask the people writing them early.",
          "why": "Every college chooses its own recommendation requirements.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "essays",
          "text": "Check whether each college wants a personal essay or extra short answers.",
          "why": "The essay can be optional or required, depending on the college.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "parent-information",
          "text": "Have your parent's or guardian's information ready.",
          "why": "The application asks for it.",
          "sources": [
            {
              "title": "Common App: first-year students",
              "url": "https://www.commonapp.org/apply/first-year-students"
            }
          ]
        },
        {
          "id": "deadlines",
          "text": "Write down each college's application deadline.",
          "why": "Each college sets its own dates."
        },
        {
          "id": "fafsa",
          "text": "Fill in the FAFSA to apply for financial aid (there is a separate checklist for it).",
          "why": "Colleges and states use the FAFSA to award their own aid, not just federal aid.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Common App: first-year students",
          "url": "https://www.commonapp.org/apply/first-year-students"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ]
    },
    {
      "key": "fafsa",
      "revision": 2,
      "title": "The FAFSA (federal student aid)",
      "summary": "Applying for federal student aid for the 2027–28 school year.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-09-30",
      "items": [
        {
          "id": "account",
          "text": "Create a StudentAid.gov account. A parent or spouse who has to add information needs their own account.",
          "why": "You need an account to start, see or submit the form.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "keep-login-private",
          "text": "Never share your account login with anyone, including people who offer to help.",
          "why": "Only you and your family should fill in your FAFSA.",
          "sources": [
            {
              "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
              "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
            }
          ]
        },
        {
          "id": "free-and-official",
          "text": "Use only the official .gov website. The FAFSA is free: a site that asks you to pay is the wrong site.",
          "why": "There is no fee to fill in the FAFSA.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "right-year",
          "text": "For school between 1 July 2027 and 30 June 2028, fill in the 2027–28 form. It asks for 2025 tax information.",
          "why": "Each year's form covers one school year.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "tax-consent",
          "text": "Everyone who adds information to the form must agree to bring in their federal tax information from the IRS.",
          "why": "Without that agreement, the student cannot get federal student aid.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "documents-nearby",
          "text": "Keep these nearby in case the form asks: tax returns, records of child support received, current bank balances, and the value of any investments, business or farm.",
          "why": "Most people can bring their tax information straight in, but the form tells you when it needs a document. Keep your records; don't mail them.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "list-schools",
          "text": "Add every school you are applying to (up to 20 on the online form).",
          "why": "The schools you add receive your FAFSA information and use it to work out your aid.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        },
        {
          "id": "deadlines",
          "text": "Note the deadlines. The federal deadline for 2027–28 is 30 June 2028, but states and schools set earlier ones. Florida's is 15 May 2027 (date processed). Some aid runs out, so apply early.",
          "why": "Missing a state or school deadline can mean missing aid.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ],
          "dates": [
            {
              "title": "Florida FAFSA deadline for 2027–28 aid",
              "date": "2027-05-15"
            },
            {
              "title": "Federal FAFSA deadline for 2027–28",
              "date": "2028-06-30"
            }
          ]
        },
        {
          "id": "check-email",
          "text": "Check your email, including the spam folder, for messages from the U.S. Department of Education or your school.",
          "why": "That is how they tell you what happens next.",
          "sources": [
            {
              "title": "StudentAid.gov: Filling Out the FAFSA Form",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: Filling Out the FAFSA Form",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/filling-out"
        },
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        }
      ]
    },
    {
      "key": "applying-for-a-scholarship",
      "revision": 1,
      "title": "Applying for a scholarship",
      "summary": "What to check before and while you apply.",
      "suggested_for": [
        "academic_program"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "read-who-can-apply",
          "text": "Save the scholarship's official page and read who can apply.",
          "why": "Every scholarship sets its own rules."
        },
        {
          "id": "deadline",
          "text": "Write down the deadline, and check the sponsor's own page again just before you apply.",
          "why": "Details can change."
        },
        {
          "id": "fafsa-first",
          "text": "Fill in the FAFSA first.",
          "why": "States and colleges use FAFSA information to award their own grants and scholarships.",
          "sources": [
            {
              "title": "StudentAid.gov: FAFSA Application Deadlines",
              "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
            }
          ]
        },
        {
          "id": "gather-materials",
          "text": "Gather what it asks for. Often that is an essay, one or two recommendations and a transcript.",
          "why": "Asking early gives the people writing recommendations time."
        },
        {
          "id": "never-pay",
          "text": "Never pay to apply. No one can guarantee you a scholarship.",
          "why": "These are the warning signs of a scam.",
          "sources": [
            {
              "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
              "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
            }
          ]
        },
        {
          "id": "free-finders",
          "text": "Search for free: the CareerOneStop Scholarship Finder, and your school's financial aid office.",
          "why": "Both are free to use.",
          "sources": [
            {
              "title": "CareerOneStop Scholarship Finder",
              "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "StudentAid.gov: FAFSA Application Deadlines",
          "url": "https://studentaid.gov/apply-for-aid/fafsa/fafsa-deadlines"
        },
        {
          "title": "FTC: How To Avoid Scholarship and Financial Aid Scams",
          "url": "https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams"
        },
        {
          "title": "CareerOneStop Scholarship Finder",
          "url": "https://www.careeronestop.org/Toolkit/Training/find-scholarships.aspx"
        }
      ]
    },
    {
      "key": "training-or-apprenticeship",
      "revision": 1,
      "title": "Starting a training program or apprenticeship",
      "summary": "Finding a program and checking you can start.",
      "suggested_for": [
        "career",
        "certification",
        "professional_license"
      ],
      "volatility_class": "V3",
      "check_by": "2027-06-08",
      "items": [
        {
          "id": "find-programs",
          "text": "Find registered apprenticeships near you on the Apprenticeship Finder.",
          "why": "It lists programs by job and place.",
          "sources": [
            {
              "title": "Apprenticeship.gov: Apprenticeship Finder",
              "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
            }
          ]
        },
        {
          "id": "minimum-age",
          "text": "Check the age limit. Registered apprenticeships can start at 16, and a sponsor can set a higher minimum.",
          "why": "Federal rules set 16 as the lowest starting age.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        },
        {
          "id": "entry-requirements",
          "text": "Read the program's entry requirements.",
          "why": "Each sponsor sets its own minimum qualifications.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        },
        {
          "id": "help-paying",
          "text": "Ask your nearest American Job Center about training and help paying for it.",
          "why": "They help people find training and answer employment questions.",
          "sources": [
            {
              "title": "CareerOneStop American Job Center Finder",
              "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
            }
          ]
        },
        {
          "id": "keep-agreement",
          "text": "If you are accepted, keep a copy of the written apprenticeship agreement you sign.",
          "why": "Every registered apprentice works under a written agreement.",
          "sources": [
            {
              "title": "29 CFR 29.5: Standards of apprenticeship",
              "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
            }
          ]
        }
      ],
      "sources": [
        {
          "title": "Apprenticeship.gov: Apprenticeship Finder",
          "url": "https://www.apprenticeship.gov/apprenticeship-job-finder"
        },
        {
          "title": "29 CFR 29.5: Standards of apprenticeship",
          "url": "https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5"
        },
        {
          "title": "CareerOneStop American Job Center Finder",
          "url": "https://www.careeronestop.org/LocalHelp/AmericanJobCenters/find-american-job-centers.aspx"
        }
      ]
    }
  ]
}
$manifest$::jsonb);
