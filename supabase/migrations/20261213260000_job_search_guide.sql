-- Next steps NS-2: the "Getting the job" lesson, behind learning.job_search_guide
-- (default OFF). Plan: LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md,
-- sections 6 and 8.
--
-- The lesson is not bundled with the app: a bundled copy would ignore the
-- switch. It lives only here, and the switch publishes or hides its row.
--
--   1. The switch, seeded OFF.
--   2. private.lesson_feature_gates: which ownerless lessons follow which switch.
--      Not readable by learners.
--   3. A gated lesson's row is 'public' only while its switch is on
--      (enabled AND release_ready, as private.site_feature_enabled reads it),
--      and 'private' otherwise. Every read path already honours visibility:
--      the lessons, terms, questions and concepts policies, is_lesson_visible,
--      and the SECURITY DEFINER functions that look only at public lessons
--      (rescue suggestions, Manager-mode items, lesson replacement). So while
--      the switch is off the catalog row and the content are refused
--      everywhere, for guests and signed-in learners alike.
--        - A trigger on private.site_feature_controls re-syncs a switch's
--          lessons whenever the switch changes (Admin -> Features).
--        - A trigger on public.lessons keeps a gated row's visibility in step
--          with its switch on any other write, so it cannot be published by
--          hand while the switch is off.
--   4. lessons_ownerless_public_check required every ownerless lesson to be
--      public. It now also allows an ownerless private row, and a trigger
--      refuses such a row (with the same error) unless it is gated, so no
--      other ownerless lesson can be hidden or orphaned.
--   5. The emoji columns the baseline declares on lessons, terms and concepts.
--      Production's tables predate the baseline (create table if not exists), so
--      they never got them, and this migration's first push failed there on
--      2026-12-08 and rolled back. Edited once, before it was ever applied in
--      production, with the owner's approval. Adding a nullable column is a
--      no-op where it already exists (local stacks, CI, self-host).
--   6. The lesson itself, generated from content/gated_lessons/getting_the_job.json
--      by tool/gated_lessons.py (CI checks they match). Rows have fixed ids, so a
--      later correction keeps learners' practice history attached. The row is
--      first inserted public inside this transaction (nobody can see it before
--      commit), then gated, and the sync makes it private while the switch is off.
--
-- Turning the switch off hides the lesson again and deletes nothing.

-- 1. The switch ---------------------------------------------------------------

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.job_search_guide', 'Getting the job (lesson in Next steps)', 'Learning', 'release', false, 'experimental', false,
  'The Getting the job lesson: job-search tips with evidence labels and sources, interview practice and scam spotting. While off the lesson row is private, so its catalog entry and content are refused to everyone')
ON CONFLICT (feature_key) DO NOTHING;

-- 2. Which lessons follow which switch -----------------------------------------

CREATE TABLE private.lesson_feature_gates (
  lesson_id uuid PRIMARY KEY REFERENCES public.lessons(id) ON DELETE CASCADE,
  feature_key text NOT NULL REFERENCES private.site_feature_controls(feature_key) ON DELETE RESTRICT
);
CREATE INDEX lesson_feature_gates_feature_key_idx ON private.lesson_feature_gates (feature_key);
ALTER TABLE private.lesson_feature_gates ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lesson_feature_gates FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON private.lesson_feature_gates TO service_role;

COMMENT ON TABLE private.lesson_feature_gates IS
  'Ownerless lessons that are published only while a site feature switch is on (NS-2). Service role only.';

-- 3. Keep each gated lesson's visibility in step with its switch ---------------

CREATE FUNCTION private.gated_lesson_visibility(p_lesson_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE WHEN private.site_feature_enabled(g.feature_key) THEN 'public' ELSE 'private' END
    FROM private.lesson_feature_gates AS g
   WHERE g.lesson_id = p_lesson_id;
$$;

CREATE FUNCTION private.sync_gated_lessons(p_feature_key text)
RETURNS integer
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_visibility text := CASE WHEN private.site_feature_enabled(p_feature_key) THEN 'public' ELSE 'private' END;
  v_count integer;
BEGIN
  UPDATE public.lessons AS l
     SET visibility = v_visibility
    FROM private.lesson_feature_gates AS g
   WHERE g.lesson_id = l.id
     AND g.feature_key = p_feature_key
     AND l.visibility IS DISTINCT FROM v_visibility;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;

CREATE FUNCTION private.sync_gated_lessons_on_switch()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.sync_gated_lessons(NEW.feature_key);
  RETURN NULL;
END;
$$;

CREATE TRIGGER sync_gated_lessons
  AFTER INSERT OR UPDATE OF enabled, release_ready ON private.site_feature_controls
  FOR EACH ROW EXECUTE FUNCTION private.sync_gated_lessons_on_switch();

-- Any other write to a gated row (an import, a hand edit) gets the visibility
-- its switch allows.
CREATE FUNCTION private.hold_gated_lesson_visibility()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_visibility text := private.gated_lesson_visibility(NEW.id);
BEGIN
  IF v_visibility IS NOT NULL THEN
    NEW.visibility := v_visibility;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER hold_gated_lesson_visibility
  BEFORE UPDATE OF visibility ON public.lessons
  FOR EACH ROW EXECUTE FUNCTION private.hold_gated_lesson_visibility();

REVOKE ALL ON FUNCTION private.gated_lesson_visibility(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.sync_gated_lessons(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.sync_gated_lessons_on_switch() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.hold_gated_lesson_visibility() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.sync_gated_lessons(text) TO service_role;

-- 4. An ownerless lesson is public, or private only while it is gated ----------

ALTER TABLE public.lessons DROP CONSTRAINT lessons_ownerless_public_check;
ALTER TABLE public.lessons ADD CONSTRAINT lessons_ownerless_public_check
  CHECK (user_id IS NOT NULL OR visibility IN ('public', 'private'));

-- Runs after hold_gated_lesson_visibility (triggers fire in name order), so it
-- sees the visibility the row will really have. Same error as the old check.
CREATE FUNCTION private.ownerless_private_lesson_is_gated()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NEW.user_id IS NULL AND NEW.visibility <> 'public'
     AND NOT EXISTS (SELECT 1 FROM private.lesson_feature_gates AS g WHERE g.lesson_id = NEW.id) THEN
    RAISE EXCEPTION 'new row for relation "lessons" violates check constraint "lessons_ownerless_public_check"'
      USING ERRCODE = '23514', CONSTRAINT = 'lessons_ownerless_public_check',
            DETAIL = 'An ownerless lesson is private only while a feature switch holds it (private.lesson_feature_gates).';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.ownerless_private_lesson_is_gated() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER ownerless_private_lesson_is_gated
  BEFORE INSERT OR UPDATE OF user_id, visibility ON public.lessons
  FOR EACH ROW EXECUTE FUNCTION private.ownerless_private_lesson_is_gated();

-- 5. Columns production is missing --------------------------------------------

ALTER TABLE public.lessons ADD COLUMN IF NOT EXISTS emoji text;
ALTER TABLE public.terms ADD COLUMN IF NOT EXISTS emoji text;
ALTER TABLE public.concepts ADD COLUMN IF NOT EXISTS emoji text;

-- 6. The lesson --------------------------------------------------------------

-- BEGIN gated lesson a5e00002-0000-4000-8000-000000000001
-- Generated by tool/gated_lessons.py from content/gated_lessons/getting_the_job.json. Do not edit by hand.
INSERT INTO public.lessons (id, title, description, tags, emoji, user_id, visibility, created_at, updated_at)
VALUES ('a5e00002-0000-4000-8000-000000000001', 'Getting the job', 'What research says helps you find a job, how to practise for interviews, and how to spot scams. Each tip says how strong its evidence is.',
  ARRAY['career', 'job-search', 'next-steps', 'interviews']::text[], '💼', NULL, 'public', (timestamptz '2026-12-08T00:00:00Z' + interval '0 seconds'), (timestamptz '2026-12-08T00:00:00Z' + interval '0 seconds'))
ON CONFLICT (id) DO UPDATE SET title = EXCLUDED.title, description = EXCLUDED.description,
  tags = EXCLUDED.tags, emoji = EXCLUDED.emoji, updated_at = now();
DELETE FROM public.concepts WHERE lesson_id = 'a5e00002-0000-4000-8000-000000000001' AND id <> ALL (ARRAY['a5e00002-0000-4000-8000-000000000101', 'a5e00002-0000-4000-8000-000000000102', 'a5e00002-0000-4000-8000-000000000103', 'a5e00002-0000-4000-8000-000000000104', 'a5e00002-0000-4000-8000-000000000105', 'a5e00002-0000-4000-8000-000000000106', 'a5e00002-0000-4000-8000-000000000107', 'a5e00002-0000-4000-8000-000000000108', 'a5e00002-0000-4000-8000-000000000109', 'a5e00002-0000-4000-8000-000000000110', 'a5e00002-0000-4000-8000-000000000111', 'a5e00002-0000-4000-8000-000000000112', 'a5e00002-0000-4000-8000-000000000113', 'a5e00002-0000-4000-8000-000000000114', 'a5e00002-0000-4000-8000-000000000115']::uuid[]);
INSERT INTO public.concepts (id, lesson_id, concept_text, example_text, emoji, user_id, order_index, created_at) VALUES
  ('a5e00002-0000-4000-8000-000000000101', 'a5e00002-0000-4000-8000-000000000001', 'Build skills and keep your motivation up', 'Across 47 job-search programs that were tested against a comparison group, people who took part were much more likely to find a job: their odds were 2.67 times higher. The parts that helped were learning search skills, presenting yourself well, believing you can do it, being proactive, setting goals and getting support from others. Programs helped only when they built both skills and motivation.

Evidence: strong (a review of 47 tested programs).
Source: Liu, Huang & Wang (2014), Psychological Bulletin.', '🧭', NULL, 0, (timestamptz '2026-12-08T00:00:00Z' + interval '1 seconds')),
  ('a5e00002-0000-4000-8000-000000000102', 'a5e00002-0000-4000-8000-000000000001', 'Search well, not just a lot', 'Spending more effort on the search goes with a few more interviews and offers, but the link is weak, and effort alone does not predict how good the job turns out to be. Searching well does: planning, looking for information on purpose, preparing for interviews and writing careful applications went with more interviews, more offers and better jobs.

Evidence: moderate (a large review of 378 samples, about 166,000 people, but it measures links, not causes, and only 3 to 10 studies measured how well people searched).
Source: Van Hooft, Kammeyer-Mueller, Wanberg, Kanfer & Basbug (2021), Journal of Applied Psychology.', '🎯', NULL, 1, (timestamptz '2026-12-08T00:00:00Z' + interval '2 seconds')),
  ('a5e00002-0000-4000-8000-000000000103', 'a5e00002-0000-4000-8000-000000000001', 'Tell people you know that you''re looking', 'At nine large firms, workers hired through an employee''s recommendation were 10-30% less likely to quit, and where applicant records were available, recommended applicants were more likely to be hired. In LinkedIn experiments that changed which new contacts the site suggested to over 20 million people, contacts you share only a few connections with led to the most job changes. That held in more digital industries; in less digital ones, close contacts helped more. So it makes sense to tell friends, and also former classmates, teachers and people you know a little, that you''re looking.

Evidence: moderate (the LinkedIn finding comes from large experiments; the referral finding comes from company records, not experiments, and neither tested telling people you''re looking).
Sources: Rajkumar, Saint-Jacques, Bojinov, Brynjolfsson & Aral (2022), Science; Burks, Cowgill, Hoffman & Housman (2015), Quarterly Journal of Economics.', '🤝', NULL, 2, (timestamptz '2026-12-08T00:00:00Z' + interval '3 seconds')),
  ('a5e00002-0000-4000-8000-000000000104', 'a5e00002-0000-4000-8000-000000000001', 'Search online as well', 'In a US survey of young adults in their mid-twenties in the late 2000s, unemployed people who looked for work online were out of work about 25% less time than similar people who didn''t. Going online helped most when it was used to contact friends and relatives, send résumés or applications, and read job ads.

Evidence: moderate (one survey study of young adults; it compares similar people rather than running an experiment).
Source: Kuhn & Mansour (2014), The Economic Journal.', '💻', NULL, 3, (timestamptz '2026-12-08T00:00:00Z' + interval '4 seconds')),
  ('a5e00002-0000-4000-8000-000000000105', 'a5e00002-0000-4000-8000-000000000001', 'Proofread before you send', 'When 445 recruiters in Belgium rated made-up résumés, two spelling errors cut the chance of an interview by 7.3 percentage points, and five errors cut it by 18.5. Recruiters read the errors as a sign of weaker ability, less care and weaker people skills. Read your résumé aloud, or ask someone else to check it.

Evidence: moderate (one experiment, with real recruiters but made-up résumés).
Source: Sterkens, Caers, De Couck, Van Driessche, Geamanu & Baert (2023), PLOS ONE.', '🔍', NULL, 4, (timestamptz '2026-12-08T00:00:00Z' + interval '5 seconds')),
  ('a5e00002-0000-4000-8000-000000000106', 'a5e00002-0000-4000-8000-000000000001', 'Show your skills with examples', 'Employers hiring recent college graduates look on résumés for signs of teamwork (85% of them in one 2026 survey), problem-solving and communication. Listing a skill is not enough: they want examples of when you used it. In the same organization''s 2026 survey, 70% of these employers said they use skills-based hiring for entry-level jobs. Instead of "team player", write what you did with others and how it turned out.

Evidence: moderate (surveys of what employers hiring graduates say, about 185 employers each).
Source: NACE Job Outlook 2026 and its Spring Update.', '🧩', NULL, 5, (timestamptz '2026-12-08T00:00:00Z' + interval '6 seconds')),
  ('a5e00002-0000-4000-8000-000000000107', 'a5e00002-0000-4000-8000-000000000001', 'Show plainly that you meet the stated requirements', 'More than 90% of employers surveyed in the US, the UK and Germany use software to filter or rank applicants before a person reads them. Some filters screen people out automatically: 48% filtered applicants for middle-skills jobs who had a gap of more than six months in their work history. Most employers said their process turns away people who could do the job but don''t match the exact criteria in the posting. So make it easy to see: for each requirement you truly meet, use the posting''s own words.

Evidence: moderate (a survey of 2,275 employers and 8,720 job seekers).
Source: Fuller, Raman, Sage-Gavin & Hines (2021), Hidden Workers: Untapped Talent, Harvard Business School and Accenture.', '📋', NULL, 6, (timestamptz '2026-12-08T00:00:00Z' + interval '7 seconds')),
  ('a5e00002-0000-4000-8000-000000000108', 'a5e00002-0000-4000-8000-000000000001', 'Practise answers for structured interviews', 'In a structured interview, everyone gets the same planned questions and answers are scored the same way. A large 2022 review found structured interviews were the best predictor of job performance among the common hiring methods it covered. Practice goes with higher scores: among 213 police and fire candidates in "what would you do" interviews, those who went to coaching, studied in groups or role-played scored higher, and better-organized answers went with higher scores. That study was not an experiment, so it can''t show that practice caused the higher scores.

Evidence: strong that structured interviews predict job performance (a large review); moderate that practice goes with higher scores (one study).
Sources: Sackett, Zhang, Berry & Lievens (2022), Journal of Applied Psychology; Maurer, Solamon, Andrews & Troxtel (2001), Journal of Applied Psychology.', '🎤', NULL, 7, (timestamptz '2026-12-08T00:00:00Z' + interval '8 seconds')),
  ('a5e00002-0000-4000-8000-000000000109', 'a5e00002-0000-4000-8000-000000000001', 'Shape answers as Situation, Task, Action, Result', 'A common way to organize an answer to "Tell me about a time...": the Situation, your Task, the Action you took and the Result. No study we found tests this shape itself. It is widely used because it keeps answers organized. In one study of "what would you do" interviews, better-organized answers went with higher scores, but that study did not test the STAR shape or "tell me about a time" questions.

Evidence: common practice (advice without its own research).', '⭐', NULL, 8, (timestamptz '2026-12-08T00:00:00Z' + interval '9 seconds')),
  ('a5e00002-0000-4000-8000-000000000110', 'a5e00002-0000-4000-8000-000000000001', 'Learning pays off more slowly than job-search help', 'Across more than 200 studies of government job programs, help with the search tended to work soon, while training had small effects at first and larger ones two to three years after it ended. Results for young people were less positive. Learning new skills is slow work too, so pair it with a good search now.

Evidence: strong (a review of over 200 program studies).
Source: Card, Kluve & Weber (2018), Journal of the European Economic Association.', '🌱', NULL, 9, (timestamptz '2026-12-08T00:00:00Z' + interval '10 seconds')),
  ('a5e00002-0000-4000-8000-000000000111', 'a5e00002-0000-4000-8000-000000000001', 'Never pay to get a job', 'Honest employers, including the federal government, never ask you to pay to get a job. If a "job" sends you a check to deposit and asks you to send part of the money on, it''s a fake-check scam. Receiving packages and reshipping them is never a real job. Report scams at ReportFraud.ftc.gov.

Evidence: official guidance.
Source: Federal Trade Commission, Job Scams.', '🚫', NULL, 10, (timestamptz '2026-12-08T00:00:00Z' + interval '11 seconds')),
  ('a5e00002-0000-4000-8000-000000000112', 'a5e00002-0000-4000-8000-000000000001', 'Background checks need your written permission', 'Before an employer gets a report about you from a background-check company, it must tell you in writing, in a separate document, and get your written permission. If it might turn you down because of the report, it must first give you a copy of the report and a summary of your rights, so you can point out anything wrong.

Evidence: official guidance (the Fair Credit Reporting Act).
Source: Federal Trade Commission, Employer Background Checks and Your Rights.', '📝', NULL, 11, (timestamptz '2026-12-08T00:00:00Z' + interval '12 seconds')),
  ('a5e00002-0000-4000-8000-000000000113', 'a5e00002-0000-4000-8000-000000000001', 'Federal jobs: a résumé of two pages at most', 'Since 27 September 2025, USAJOBS accepts résumés of no more than two pages for most federal jobs. If the only résumé you send is longer, you are not considered for that job.

Evidence: official rule.
Source: U.S. Office of Personnel Management, Agency Guidance on the Two-Page Limit on Resume Length.', '🏛️', NULL, 12, (timestamptz '2026-12-08T00:00:00Z' + interval '13 seconds')),
  ('a5e00002-0000-4000-8000-000000000114', 'a5e00002-0000-4000-8000-000000000001', 'Follow up and say thank you', 'A short thank-you note after an interview, and a polite follow-up if you haven''t heard back by the date they gave, are common courtesy. We found no good research showing that either one changes hiring decisions.

Evidence: common practice (no good research found).', '✉️', NULL, 13, (timestamptz '2026-12-08T00:00:00Z' + interval '14 seconds')),
  ('a5e00002-0000-4000-8000-000000000115', 'a5e00002-0000-4000-8000-000000000001', 'Help exists near you', 'About 2,300 American Job Centers across the US help people look for work and find training. Services vary, and some have eligibility rules, so ask your local center what it offers and whether anything costs money.

Evidence: official information.
Source: U.S. Department of Labor, American Job Centers.', '🏢', NULL, 14, (timestamptz '2026-12-08T00:00:00Z' + interval '15 seconds'))
ON CONFLICT (id) DO UPDATE SET concept_text = EXCLUDED.concept_text, example_text = EXCLUDED.example_text, emoji = EXCLUDED.emoji, order_index = EXCLUDED.order_index, updated_at = now();
DELETE FROM public.terms WHERE lesson_id = 'a5e00002-0000-4000-8000-000000000001' AND id <> ALL (ARRAY['a5e00002-0000-4000-8000-000000000201', 'a5e00002-0000-4000-8000-000000000202', 'a5e00002-0000-4000-8000-000000000203', 'a5e00002-0000-4000-8000-000000000204', 'a5e00002-0000-4000-8000-000000000205', 'a5e00002-0000-4000-8000-000000000206', 'a5e00002-0000-4000-8000-000000000207', 'a5e00002-0000-4000-8000-000000000208']::uuid[]);
INSERT INTO public.terms (id, lesson_id, term, definition, example, emoji, user_id, order_index, created_at) VALUES
  ('a5e00002-0000-4000-8000-000000000201', 'a5e00002-0000-4000-8000-000000000001', 'Structured interview', 'An interview where every candidate gets the same planned questions and the answers are scored the same way.', 'Every applicant is asked "Tell me about a time you handled an upset customer" and scored on the same scale.', '🎤', NULL, 0, (timestamptz '2026-12-08T00:00:00Z' + interval '1 seconds')),
  ('a5e00002-0000-4000-8000-000000000202', 'a5e00002-0000-4000-8000-000000000001', 'STAR answer', 'An answer shaped as Situation, Task, Action and Result.', 'Situation: our club''s fundraiser was a week away. Task: I ran sign-ups. Action: I made a shared sheet and texted reminders. Result: 30 volunteers came, twice as many as last year.', '⭐', NULL, 1, (timestamptz '2026-12-08T00:00:00Z' + interval '2 seconds')),
  ('a5e00002-0000-4000-8000-000000000203', 'a5e00002-0000-4000-8000-000000000001', 'Referral', 'When someone who works for an employer recommends you for a job there.', 'A friend''s older sister tells her manager about you and passes on your résumé.', '🤝', NULL, 2, (timestamptz '2026-12-08T00:00:00Z' + interval '3 seconds')),
  ('a5e00002-0000-4000-8000-000000000204', 'a5e00002-0000-4000-8000-000000000001', 'Applicant tracking system', 'Software employers use to collect applications and, often, to filter or rank them before a person reads them.', 'An application that doesn''t show a required certificate in the posting''s words may be ranked low before anyone reads it.', '🖥️', NULL, 3, (timestamptz '2026-12-08T00:00:00Z' + interval '4 seconds')),
  ('a5e00002-0000-4000-8000-000000000205', 'a5e00002-0000-4000-8000-000000000001', 'Fake-check scam', 'A "job" that sends you a check to deposit, then asks you to send part of the money on to someone else.', '"Deposit this $2,000 check and send $1,500 to our equipment supplier." Honest employers never do this.', '🚫', NULL, 4, (timestamptz '2026-12-08T00:00:00Z' + interval '5 seconds')),
  ('a5e00002-0000-4000-8000-000000000206', 'a5e00002-0000-4000-8000-000000000001', 'Rehearse: "Tell me about a time you worked with a team."', 'Say a true STAR story out loud: the situation, your part, what you did and how it turned out. School projects, sports, volunteering and family jobs all count.', 'Practise it aloud or with a friend. Aim for about a minute.', '🗣️', NULL, 5, (timestamptz '2026-12-08T00:00:00Z' + interval '6 seconds')),
  ('a5e00002-0000-4000-8000-000000000207', 'a5e00002-0000-4000-8000-000000000001', 'Rehearse: "Tell me about a time you solved a problem."', 'Say a true STAR story out loud: what went wrong, what you had to fix, the steps you took and the result. Say what you would do again.', 'Practise it aloud or with a friend. Aim for about a minute.', '🗣️', NULL, 6, (timestamptz '2026-12-08T00:00:00Z' + interval '7 seconds')),
  ('a5e00002-0000-4000-8000-000000000208', 'a5e00002-0000-4000-8000-000000000001', 'Rehearse: "Tell me about a mistake you made."', 'Pick a real, small mistake. Say what happened, how you put it right and what you do differently now.', 'Practise it aloud or with a friend. Aim for about a minute.', '🗣️', NULL, 7, (timestamptz '2026-12-08T00:00:00Z' + interval '8 seconds'))
ON CONFLICT (id) DO UPDATE SET term = EXCLUDED.term, definition = EXCLUDED.definition, example = EXCLUDED.example, emoji = EXCLUDED.emoji, order_index = EXCLUDED.order_index, updated_at = now();
DELETE FROM public.questions WHERE lesson_id = 'a5e00002-0000-4000-8000-000000000001' AND id <> ALL (ARRAY['a5e00002-0000-4000-8000-000000000301', 'a5e00002-0000-4000-8000-000000000302', 'a5e00002-0000-4000-8000-000000000303', 'a5e00002-0000-4000-8000-000000000304', 'a5e00002-0000-4000-8000-000000000305', 'a5e00002-0000-4000-8000-000000000306', 'a5e00002-0000-4000-8000-000000000307', 'a5e00002-0000-4000-8000-000000000308', 'a5e00002-0000-4000-8000-000000000309', 'a5e00002-0000-4000-8000-000000000310', 'a5e00002-0000-4000-8000-000000000311', 'a5e00002-0000-4000-8000-000000000312', 'a5e00002-0000-4000-8000-000000000313']::uuid[]);
INSERT INTO public.questions (id, lesson_id, question_text, options, correct_answer, type, explanation, user_id, order_index, created_at) VALUES
  ('a5e00002-0000-4000-8000-000000000301', 'a5e00002-0000-4000-8000-000000000001', 'An employer you''ve never met offers you a remote job, mails you a $2,000 check and asks you to deposit it and send $1,500 to their equipment supplier. What is this?', '["A signing bonus", "A fake-check scam", "A normal way to buy work equipment", "A background check"]'::jsonb, 1, 'mcq', 'No honest employer sends you a check and asks you to send part of the money on. That is a fake-check scam (FTC).', NULL, 0, (timestamptz '2026-12-08T00:00:00Z' + interval '1 seconds')),
  ('a5e00002-0000-4000-8000-000000000302', 'a5e00002-0000-4000-8000-000000000001', 'A website promises you a federal job if you pay a $95 placement fee. What should you do?', '["Pay, because government jobs are hard to get", "Pay only if they guarantee a refund", "Don''t pay: honest employers, including the federal government, never charge you to get a job", "Pay half now and half when you start"]'::jsonb, 2, 'mcq', 'The FTC says honest employers, including the federal government, never ask you to pay to get a job. Federal jobs are listed free on USAJOBS.', NULL, 1, (timestamptz '2026-12-08T00:00:00Z' + interval '2 seconds')),
  ('a5e00002-0000-4000-8000-000000000303', 'a5e00002-0000-4000-8000-000000000001', 'Which of these "jobs" does the FTC say is never a real job?', '["Receiving packages at home and reshipping them", "Stocking shelves on the night shift", "Tutoring younger students after school", "Answering phones at a clinic"]'::jsonb, 0, 'mcq', 'The FTC says reshipping goods is never a real job; it makes you part of a scam.', NULL, 2, (timestamptz '2026-12-08T00:00:00Z' + interval '3 seconds')),
  ('a5e00002-0000-4000-8000-000000000304', 'a5e00002-0000-4000-8000-000000000001', 'Which résumé line shows teamwork with an example?', '["Team player", "Excellent teamwork skills", "Planned a food drive with three classmates that collected 400 cans", "Works well with others"]'::jsonb, 2, 'mcq', 'Employers want examples, not just a list of skills (NACE). The food-drive line says what you did with others and how it turned out.', NULL, 3, (timestamptz '2026-12-08T00:00:00Z' + interval '4 seconds')),
  ('a5e00002-0000-4000-8000-000000000305', 'a5e00002-0000-4000-8000-000000000001', 'Which line best shows problem-solving?', '["Strong problem-solving skills", "Noticed orders were often late, set up a checklist with the team and cut late orders by half", "Problem solver", "Good at fixing things"]'::jsonb, 1, 'mcq', 'It names the problem, what you did and the result. A bare label doesn''t show the skill.', NULL, 4, (timestamptz '2026-12-08T00:00:00Z' + interval '5 seconds')),
  ('a5e00002-0000-4000-8000-000000000306', 'a5e00002-0000-4000-8000-000000000001', 'A posting asks for "customer service experience". You took orders at a café last summer. What is the best résumé line?', '["Café work", "Hard worker", "Food service", "Customer service: took orders and answered questions for about 100 café customers a day (summer 2026)"]'::jsonb, 3, 'mcq', 'Use the posting''s own words for a requirement you truly meet, with an example. Screening software and busy readers may miss "Café work".', NULL, 5, (timestamptz '2026-12-08T00:00:00Z' + interval '6 seconds')),
  ('a5e00002-0000-4000-8000-000000000307', 'a5e00002-0000-4000-8000-000000000001', 'In a STAR answer, what does the R stand for?', '["Reason", "Result", "Reference", "Role"]'::jsonb, 1, 'mcq', 'Situation, Task, Action, Result: end with how it turned out.', NULL, 6, (timestamptz '2026-12-08T00:00:00Z' + interval '7 seconds')),
  ('a5e00002-0000-4000-8000-000000000308', 'a5e00002-0000-4000-8000-000000000001', '"Tell me about a time you met a tight deadline." Which answer follows the STAR shape?', '["\"I''m always on time and I work well under pressure.\"", "\"Deadlines are important in every job.\"", "\"Our science project was due in two days and a teammate was sick. I took his part, we split the rest and stayed after school, and we handed it in on time and got a B+.\"", "\"I would make a plan and stick to it.\""]'::jsonb, 2, 'mcq', 'It gives the situation, the task, the actions and the result. The others are claims or guesses about the future, not a story.', NULL, 7, (timestamptz '2026-12-08T00:00:00Z' + interval '8 seconds')),
  ('a5e00002-0000-4000-8000-000000000309', 'a5e00002-0000-4000-8000-000000000001', 'Why practise interview answers out loud before the interview?', '["Interviewers want answers recited word for word", "In one study, practice went with better-organized answers and higher interview scores", "Practice lets you skip the questions you don''t like", "It isn''t useful: interviews can''t be prepared for"]'::jsonb, 1, 'mcq', 'In a study of 213 police and fire candidates, those who went to coaching, studied in groups or role-played scored higher, and better-organized answers went with higher scores (Maurer et al. 2001). It wasn''t an experiment, but practising costs little.', NULL, 8, (timestamptz '2026-12-08T00:00:00Z' + interval '9 seconds')),
  ('a5e00002-0000-4000-8000-000000000310', 'a5e00002-0000-4000-8000-000000000001', 'Which approach goes with more offers and better jobs?', '["Searching well: planning, preparing and writing careful applications", "Sending the same application to as many jobs as possible", "Waiting for employers to find you", "Applying only to jobs that list your exact past job title"]'::jsonb, 0, 'mcq', 'Effort alone is only weakly linked to offers and doesn''t predict job quality. Searching well went with more interviews, more offers and better jobs (Van Hooft et al. 2021).', NULL, 9, (timestamptz '2026-12-08T00:00:00Z' + interval '10 seconds')),
  ('a5e00002-0000-4000-8000-000000000311', 'a5e00002-0000-4000-8000-000000000001', 'Before an employer gets a report about you from a background-check company, what must it do?', '["Nothing: employers can check anyone", "Tell you in writing, in a separate document, and get your written permission", "Tell you only if the report finds something", "Ask your previous employer for permission"]'::jsonb, 1, 'mcq', 'Under the Fair Credit Reporting Act, the employer must tell you in writing, in a separate document, and get your written permission first (FTC).', NULL, 10, (timestamptz '2026-12-08T00:00:00Z' + interval '11 seconds')),
  ('a5e00002-0000-4000-8000-000000000312', 'a5e00002-0000-4000-8000-000000000001', 'You''re applying for a federal job on USAJOBS. How long can your résumé be?', '["One page", "Two pages at most", "Five pages at most", "Any length"]'::jsonb, 1, 'mcq', 'Since 27 September 2025, USAJOBS accepts résumés of no more than two pages for most federal jobs (OPM).', NULL, 11, (timestamptz '2026-12-08T00:00:00Z' + interval '12 seconds')),
  ('a5e00002-0000-4000-8000-000000000313', 'a5e00002-0000-4000-8000-000000000001', 'In LinkedIn experiments with over 20 million people, which contacts led to the most job changes?', '["Only your closest friends", "People you have never met", "Contacts you share only a few connections with", "Recruiters only"]'::jsonb, 2, 'mcq', 'Moderately weak ties, measured by shared connections, led to the most job changes, especially in more digital industries (Rajkumar et al. 2022).', NULL, 12, (timestamptz '2026-12-08T00:00:00Z' + interval '13 seconds'))
ON CONFLICT (id) DO UPDATE SET question_text = EXCLUDED.question_text, options = EXCLUDED.options, correct_answer = EXCLUDED.correct_answer, explanation = EXCLUDED.explanation, order_index = EXCLUDED.order_index, updated_at = now();
INSERT INTO private.lesson_feature_gates (lesson_id, feature_key) VALUES ('a5e00002-0000-4000-8000-000000000001', 'learning.job_search_guide')
ON CONFLICT (lesson_id) DO UPDATE SET feature_key = EXCLUDED.feature_key;
SELECT private.sync_gated_lessons('learning.job_search_guide');
-- END gated lesson a5e00002-0000-4000-8000-000000000001
