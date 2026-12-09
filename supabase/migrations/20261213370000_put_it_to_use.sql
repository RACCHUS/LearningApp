-- Put it to use (next steps plan NS-9 and NS-10, LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md
-- §14; owner decisions 2026-12-09): one place, for people who have finished or nearly finished
-- learning something, here or elsewhere, to use it, and a private list of what they have learned.
--
-- 1. Two switches, seeded OFF and not release-ready:
--    * learning.put_it_to_use: the page, the Learn link and the new directory topics below.
--    * learning.learned_items: "What I've learned", kept in the account of a signed-in learner.
-- 2. Pathway directory: five more topics (jobs, school, licences, business, hobbies) and an
--    optional "fallback" line per entry ("If the link doesn't open, ..."). The new topics are read
--    only while BOTH content.pathway_directory and learning.put_it_to_use are on; paying and
--    training are unchanged. The validator and the read are the versions of 20261213320000 with
--    those changes and nothing else.
-- 3. Publishes the directory again with ten new sections (content/pathways/pathway_directory.json;
--    python tool/verify_content_freshness.py keeps the two identical). The six existing sections
--    are unchanged, so public.publish_pathway_directory skips them.
-- 4. public.learner_learned_items: what a learner says they learned (title, kind, where, when,
--    finished or not). SELF-REPORT: no readiness, coverage or evidence function reads it. Only
--    the owner reads it (RLS); writes go through two RPCs that need a signed-in account (not a
--    guest, not a child's profile) and the switch. Deleting needs neither the switch nor anything
--    else, so turning the switch off keeps the learner's right to remove it. Removed with the
--    account (ON DELETE CASCADE). No analytics. Guests keep the same list in the browser.
-- Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.put_it_to_use', 'Put it to use', 'Learning', 'release', false, 'experimental', false,
  'One page for using what you learned: jobs, getting into school, licences, starting a business, hobbies and sport, helping others, and a copyable prompt for any AI. Learn shows a link to it, and Library a row. Off: the page is empty, the links are hidden and the server does not return the new directory topics'),
 ('learning.learned_items', 'What you learned (list)', 'Learning', 'release', false, 'experimental', false,
  'A private list of what a learner says they learned, here or elsewhere (certificate, licence, degree, course, exam, skill, hobby). Kept in the account when signed in, in the browser for guests; never counts toward readiness. Off: hidden, writes refused; saved rows stay and can still be deleted')
ON CONFLICT (feature_key) DO NOTHING;

-- 2. Directory topics and the fallback line.
ALTER TABLE private.pathway_directory_versions DROP CONSTRAINT IF EXISTS pathway_directory_versions_topic_check;
ALTER TABLE private.pathway_directory_versions ADD CONSTRAINT pathway_directory_versions_topic_check
  CHECK (topic IN ('paying', 'training', 'licences', 'jobs', 'school', 'business', 'hobbies'));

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
    IF EXISTS (SELECT 1 FROM jsonb_object_keys(e) AS k WHERE k NOT IN ('id', 'title', 'text', 'link', 'fallback')) THEN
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
  END LOOP;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION private.pathway_directory_entries_valid(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_pathway_directory(p_topic text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_put_to_use boolean;
BEGIN
  IF NOT private.site_feature_enabled('content.pathway_directory') THEN
    RETURN '[]'::jsonb;
  END IF;
  IF p_topic IS NOT NULL
     AND p_topic NOT IN ('paying', 'training', 'licences', 'jobs', 'school', 'business', 'hobbies') THEN
    RAISE EXCEPTION 'unknown_topic' USING ERRCODE = '22023';
  END IF;
  v_put_to_use := private.site_feature_enabled('learning.put_it_to_use');
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
             'id', d.id,
             'key', d.section_key,
             'revision', d.revision,
             'topic', d.topic,
             'region', d.region,
             'title', d.title,
             'summary', d.summary,
             'entries', d.entries,
             'sources', d.sources)
           ORDER BY d.position, d.section_key)
      FROM private.pathway_directory_versions d
     WHERE d.publication_status = 'published'
       AND (p_topic IS NULL OR d.topic = p_topic)
       AND (d.topic IN ('paying', 'training') OR v_put_to_use)), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.get_pathway_directory(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pathway_directory(text) TO anon, authenticated;

-- 4. What I've learned.
CREATE TABLE IF NOT EXISTS public.learner_learned_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 2 AND 120),
  kind text NOT NULL DEFAULT 'other'
    CHECK (kind IN ('certificate', 'licence', 'degree', 'course', 'exam', 'skill', 'hobby', 'other')),
  place text CHECK (place IS NULL OR char_length(btrim(place)) BETWEEN 1 AND 120),
  -- The first day of the month the learner gave, or null.
  finished_on date CHECK (finished_on IS NULL OR (extract(day FROM finished_on) = 1
                          AND finished_on BETWEEN DATE '1940-01-01' AND DATE '2100-12-01')),
  status text NOT NULL DEFAULT 'finished' CHECK (status IN ('finished', 'almost', 'learning')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS learner_learned_items_owner ON public.learner_learned_items (user_id, created_at);
ALTER TABLE public.learner_learned_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY learner_learned_items_select ON public.learner_learned_items
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));
REVOKE ALL ON TABLE public.learner_learned_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.learner_learned_items TO authenticated;

-- A signed-in account (not a guest, not a child's profile) with the switch on, or an exception.
CREATE FUNCTION private.learned_items_writer()
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u WHERE u.id = v_user AND u.is_anonymous IS FALSE)
     OR private.is_child_profile(v_user) THEN
    RAISE EXCEPTION 'account_required' USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.learned_items') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  RETURN v_user;
END;
$$;
REVOKE ALL ON FUNCTION private.learned_items_writer() FROM PUBLIC, anon, authenticated;

-- Add (p_id null) or edit one of the caller's items. At most 50 per learner.
CREATE FUNCTION public.save_learned_item(
  p_title text,
  p_kind text DEFAULT 'other',
  p_place text DEFAULT NULL,
  p_finished_on date DEFAULT NULL,
  p_status text DEFAULT 'finished',
  p_id uuid DEFAULT NULL
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  c_max constant integer := 50;
  v_user uuid := private.learned_items_writer();
  v_id uuid;
  v_month date := CASE WHEN p_finished_on IS NULL THEN NULL
                       ELSE date_trunc('month', p_finished_on)::date END;
BEGIN
  IF p_id IS NOT NULL THEN
    UPDATE public.learner_learned_items i
       SET title = btrim(p_title),
           kind = coalesce(p_kind, 'other'),
           place = nullif(btrim(p_place), ''),
           finished_on = v_month,
           status = coalesce(p_status, 'finished'),
           updated_at = now()
     WHERE i.id = p_id AND i.user_id = v_user
    RETURNING i.id INTO v_id;
    IF v_id IS NULL THEN
      RAISE EXCEPTION 'item_not_found' USING ERRCODE = 'P0002';
    END IF;
    RETURN v_id;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('learner_learned_items'), hashtext(v_user::text));
  IF (SELECT count(*) FROM public.learner_learned_items i WHERE i.user_id = v_user) >= c_max THEN
    RAISE EXCEPTION 'item_limit' USING ERRCODE = '54000';
  END IF;
  INSERT INTO public.learner_learned_items (user_id, title, kind, place, finished_on, status)
  VALUES (v_user, btrim(p_title), coalesce(p_kind, 'other'), nullif(btrim(p_place), ''), v_month,
          coalesce(p_status, 'finished'))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- Deleting your own item never depends on the switch.
CREATE FUNCTION public.delete_learned_item(p_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_id uuid;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.learner_learned_items i
   WHERE i.id = p_id AND i.user_id = v_user
  RETURNING i.id INTO v_id;
  RETURN v_id IS NOT NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.save_learned_item(text, text, text, date, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_learned_item(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_learned_item(text, text, text, date, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_learned_item(uuid) TO authenticated;

-- 3. The directory, published again: content/pathways/pathway_directory.json.
SELECT public.publish_pathway_directory($manifest$
{
  "schema_version": 1,
  "about": "Pathway directory (next steps plan NS-6 and NS-7; Put it to use, NS-9): short, checked facts with official links. Learner-facing text: needs the owner's approval before the switch content.pathway_directory is turned on. Published by the migration that calls public.publish_pathway_directory with this exact JSON; validate with python tool/verify_content_freshness.py.",
  "check": {
    "checked_at": "2026-12-09",
    "checker_kind": "ai",
    "checker_label": "AI assistant",
    "method": "Each entry compared with the official page it links to: aid and training on 2026-12-08; jobs, tests to get in, licences, starting a business and hobbies on 2026-12-09 (usajobs.gov, careeronestop.org, the FTC, ged.com, College Board, ACT, ATI, fldoe.org, flhealthsource.gov, the Florida boards, sba.gov, irs.gov, sunbiz, usopc.org)."
  },
  "sections": [
    {
      "key": "federal-aid",
      "revision": 1,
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
          }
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
      "revision": 1,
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
          }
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
          }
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
      "revision": 1,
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
