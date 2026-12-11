# UI architecture — Acceptance checklist

Part of the [UI architecture baseline](README.md). Covers §12 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 12. Acceptance checklist

Ship gate. Every box must be checked.

- [ ] Learn renders **≤ 5 interactive elements** in the default active state.
- [ ] Learn shows **exactly one** filled/primary button outside the reading card. On the zero state the reading card's **Start with pictures** is its own filled button, in the card's own colours; on active Learn the compact card's button is outlined (v1.8, I1).
- [ ] `dueCount == 0` ⇒ no review section, no divider, no placeholder in the widget tree.
- [ ] No XP / level / streak / rank / daily-ring widget exists anywhere on Learn or in its app bar.
- [ ] No search field or filter chip exists on Learn (rail search is shell chrome and must open Library).
- [ ] Desktop/tablet rail is collapsible; rail search opens Library with the query (G1).
- [ ] Learn, Library, and Progress app bars show Help immediately before account/settings/login (G2).
- [ ] Library defaults to trusted catalog; source labels and My goals remain available (G3).
- [ ] Create Goal suggestions never prevent custom type, title, organization, or purpose text (G3).
- [ ] No Create button exists on Learn.
- [ ] Context switcher renders as plain text when `contexts.length <= 1`.
- [ ] **No top-level navigation destination control displays a badge, dot, count, animation, or attention indicator** (B3). Informational counts inside Library/Progress are permitted.
- [ ] `direct_access_rule_test.dart` passes all three cases.
- [ ] Retrieval strength is never rendered as a percentage anywhere in the app.
- [ ] No band label uses "mastered", "secure", "knows", or "learned" (A2).
- [ ] Structural completion is never labelled "mastery", "known", or "learned".
- [ ] **Review is never the primary action while an unfinished or unstarted lesson remains in the active context** (A1). Unit-tested across all six §5.2 cases.
- [ ] Review prompt emphasis is identical at `dueCount = 6` and `dueCount = 300`.
- [ ] **The catch-up after a break never names days away or the size of the pile**, and never uses red, urgency or an exclamation mark (v1.13, K3). With `learning.return_catch_up` off the engine's output is unchanged.
- [ ] **Checklist ticks never change readiness** and are never sent to the server; the card says they are saved on this device only, and it is hidden on a child's profile (v1.18, J6). With `learning.readiness_checklists` off the goal page is unchanged.
- [ ] **A practice hint never shows the answer and never appears on a check, diagnostic or practice exam** (v1.13, K3).
- [ ] **A suggestion from People is never the primary action for an adult**, and at most one suggestion line shows on Learn; a parent's suggestion leads only for their under-18 child, after a half-done activity (v1.9, J1). Unit-tested in `next_action_engine_test.dart`.
- [ ] The learner's side of People never shows the word "manager" (v1.9, J1).
- [ ] A reply to a note never badges Progress or Learn: "New reply" shows only on that person's line inside People (v1.12, J2).
- [ ] In an organisation's team, the join screen offers only the team's courses (never "Everything") and says it isn't for grading, hiring or discipline; helpers there see no questions behind a topic (v1.16, J4). Tested in `test/screens/people/people_groups_orgs_test.dart` and `manager_mode_groups_orgs_test.sql`.
- [ ] A school class shows only through Schools and Your classes; the class and student screens carry "For helping students learn. Not for grades or discipline.", list students by name and show no score, percentage, ranking or "behind" label; the join screen lists what teachers see and refuses under-13s (v1.17, J5). Tested in `test/screens/people/schools_test.dart` and `manager_mode_schools_test.sql`.
- [ ] Library → Discover → **Next steps** shows **Getting the job** only while `learning.job_search_guide` is on, and nothing at all while every Next steps switch is off; every tip in the lesson ends with its evidence label and sources; while the switch is off the server refuses the lesson to guests and signed-in learners (v1.19, J7). Tested in `test/widgets/library/next_steps_section_test.dart` and `job_search_guide_test.sql`.
- [ ] In the résumé builder, **From what you studied here**, **Words for a job** and **Compare with a job ad** show only while `learning.resume_from_app` is on and the builder itself shows (never on a child's profile); nothing reaches the résumé until the learner taps it; study lines never say passed, certified or mastered; the O*NET credit line is shown; the job ad is not saved (v1.21, J9). Tested in `test/screens/resume/resume_from_app_cards_test.dart` and `test/models/resume/resume_from_app_test.dart`.
- [ ] **Schools & programs** (Next steps) and **Programs that lead here** (occupation page) show only while `content.schools_and_programs` is on, never on a child's profile, and cost nothing while off; programs are sorted by school name, never ranked; a missing value says "not published"; no pay figures for a stated age under 18; every card names the release and carries the College Scorecard credit; the crosswalk caveat is shown (v1.22, J10). Tested in `test/widgets/pathways/program_card_test.dart`, `test/models/pathways/scorecard_program_test.dart` and `supabase/tests/schools_and_programs_test.sql`.
- [ ] **Paying for school** (Next steps) shows only while `content.pathway_directory` is on, never on a child's profile, and reads nothing while off; public aid only, nothing ranked, no "you qualify"; every section carries its official links and freshness label; the FTC scam rules are always shown, last and set apart; only https links get a button (v1.23, J11). Tested in `test/widgets/pathways/pathway_directory_test.dart` and `supabase/tests/pathway_directory_test.sql`.
- [ ] **Training & apprenticeships** (Next steps) and **Training, certifications and licenses** (occupation page) show only while `content.pathway_directory` is on, never on a child's profile; the state picker starts on Florida and offers only states O*NET OnLine lists; every link goes to an official page; the note says LearningApp has not checked what a license or certification needs (v1.24, J12). Tested in `test/widgets/pathways/training_test.dart` and `supabase/tests/pathway_directory_test.sql`.
- [ ] **Help me figure it out: Your plans and the ways in** show only while `learning.goal_finder` is on; a saved plan stays on this device only and Delete my account removes it; ticks never count toward readiness; Back from a run opened part-way goes back to the page it came from (v1.29, F3). Tested in `test/widgets/figure_it_out_interview_test.dart`, `test/widgets/goal_finder_ways_in_test.dart` and `test/models/goal_finder/saved_plan_test.dart`.
- [ ] **Best free ways to learn this** shows only while `content.free_first_ranking` is on, and then replaces Start Learning (kept as our entry's button) and Other ways to study this; it lists free ways only, a course that pays the exam fee first, ours only above an outside course that scores lower, every entry with its why line; a child's plan leaves out 13+ courses (v1.31, F4). Tested in `test/models/companion/best_free_ways_test.dart`, `test/widgets/best_free_ways_test.dart` and `test/models/goal_finder/interview_test.dart`.
- [ ] **Federal jobs** (occupation page) shows only while `content.federal_jobs` is on, never on a child's profile; at most five postings, each opening on usajobs.gov; no pay figures; *See all on USAJOBS* always shows; an unavailable list says so (plan §15.1). Tested in `test/widgets/pathways/federal_jobs_section_test.dart` and `supabase/functions/usajobs-search/usajobs_test.ts`.
- [ ] **Dates to remember** (Settings › Reminders) shows only while `learning.deadline_reminders` and study reminders are on, for an account (not a guest, not a child's profile); the notification never names the date; at most 20 dates (plan §15.2). Tested in `test/widgets/reminders/deadline_reminders_section_test.dart` and `supabase/tests/federal_jobs_and_deadline_reminders_test.sql`.
- [ ] **Date tools** (`learning.date_tools`, plan §16): a checked date that hasn't passed shows *Add to calendar* to everyone and *Remind me* only to those who can keep dates; *Remind me* saves nothing until Save; the calendar file is made on the device; repeats and 2–3 month lead times appear only with the switch on; a licence or certificate in *What I've learned* offers *Remind me to renew*; Settings › Reminders offers a calendar-only *Add a date* to those who can't keep dates (never a child's profile). Tested in `test/widgets/reminders/content_date_actions_test.dart`, `test/services/reminders/calendar_file_test.dart` and `supabase/tests/date_tools_test.sql`.
- [ ] **Put it to use** shows (Library row, Learn link, Library search result, Help topic) only while `learning.put_it_to_use` is on, never on a child's profile; while on, the bottom Next steps list is hidden; on phones the Learn link sits under the two choices and the reading card still ends above the bottom bar; every official link has a line for when it doesn't open; the AI card copies the words and links and sends nothing. **What I've learned** shows only while `learning.learned_items` is also on: kept in the account when signed in, in the browser for guests (with **Move to my account** after logging in), never counted toward readiness; deleting works with the switch off (v1.26, J13–J14). Tested in `test/screens/put_to_use/put_it_to_use_screen_test.dart`, `test/models/put_to_use/learned_item_test.dart` and `supabase/tests/put_it_to_use_test.sql`.
- [ ] **Under every preset, zero motivation mechanics render on Learn, in the app bar, or mid-lesson** (A4).
- [ ] Streaks and daily goals are off until explicitly enabled.
- [ ] All motivation mechanics off ⇒ no gamification pixels remain.
- [ ] A learner with a bare StudySet and no course can reach Learn and get a valid primary action (B2).
- [ ] A `lesson`-rooted context resolves to a valid primary action without a synthetic parent course (B1).
- [ ] `ContextComplete` is unreachable for a `studySet`-rooted context (B2).
- [ ] **A context with all material complete and reviews perpetually due still surfaces the forward-progress offer** (C1).
- [ ] **No engine state is reachable-but-terminal** — every `NextAction` offers a forward action that is not a repeat of itself (§1.6).
- [ ] Zero state never routes to an empty screen; emphasis swaps when the catalog is empty (C2).
- [ ] Switcher ordering: pinned (`sortOrder >= 0`) ascending, then `lastActiveAt` desc (B4).
- [ ] No user-facing string derives from `DifficultyCategory.mastered` (B5).
- [ ] A learner with 12 contexts sees ≤5 switcher rows plus "Browse all learning".
- [ ] Zero state offers two main choices (**I know what I want**, **Help me figure it out**) of equal size, two text links (**Create your own**, **How learning works here**) and the reading card, and nothing else (v1.8, I1). With an empty catalog: **Create a goal** leads and **Help me figure it out** is hidden.
- [ ] **Tap to hear** shows on active Learn only for the pictures path, in a browser, before the page's first tap: one pill (a 64dp speaker and "Tap to hear", nothing else); a tap says "Sound is on. To listen, tap a speaker." and hides it for the visit. On the zero state there is no pill and the reading card's speaker pulses instead. Both pulse three times, not with reduced motion; at 375×667 the Continue card's button and the reading card's book picture still end above the bottom bar (v1.27, M3). Tested in `test/widgets/phase_5_pwa_ux_test.dart` and `tool/tests/test_browser_smoke.py`.
- [ ] **Help me figure it out** never blocks the other choices and can be left at any step; the learner always picks the result.
- [ ] No all-caps labels anywhere a new reader might look ([visual/text.md](visual/text.md)).
- [ ] No copy contains "overdue", "don't lose", or "expires".
- [ ] No exclamation mark appears outside a genuine milestone with celebrations enabled (A6, §9.2).
