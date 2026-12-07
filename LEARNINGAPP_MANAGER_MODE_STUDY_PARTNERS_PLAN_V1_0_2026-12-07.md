# LearningApp — Manager mode Phase 8: study partners

## Implementation Plan — v1.0 (2026-12-07)

**Status:** accepted under the owner's standing delegation ("all your calls"); the owner asked on 2026-12-07 to start phases 4, 5, 6 and 8 in parallel. Built in #569 (SP-1 and SP-2). The switch stayed **OFF** in production until report and block were live **and** the owner said yes in chat; **ON since 2026-12-07** (owner: "Approve all four"; migration `20261213190000`, after the web release with #569).
**Baseline:** `origin/main` at `5f394897`, newest migration `20261213110000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) §2.5, Part 3 row 8, Part 4 decision 8 ("wanted, kept last: adults only, opt-in per course, no private messages at first, report and block from the first day"). Builds on the Phase 2 plan [LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md](LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md) and its migration `20261213070000_manager_mode_foundation.sql`. Changes none of the owner's decisions.
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy path; default-OFF switch with a real server gate (AGENTS.md FLAG-010); three navigation destinations, nothing new on Learn; no badges; no analytics beyond the existing notice kinds and no notice version bump.

---

## 1. What Phase 8 delivers

An adult with an account can, from **Progress → People → Study partners**:

1. Say "I'd like a study partner" for one goal or course they are learning, under a first name they choose for this.
2. Be suggested **one** other adult who asked for the same goal or course. Both see only the other's first name and the course, and each says yes or no.
3. Once both said yes, see their partner's first name, the course, and how many of the last 7 days the partner studied that course. Send one of four fixed encouragements ("cheers").
4. Leave the partnership, stop looking, and (SP-2) report or block their partner, at any time, without the other person's agreement.

That is all. No messages, no free text between partners, no contact details, no photo, no location, no list of who is looking, no count of how many are looking.

**Doc §2.5 says matched people "can share progress or meet through the existing (switched-off) Community Q&A".** Community Q&A stays off and out of scope; the fixed cheers are the only contact. Private messages, if ever, are a later phase with its own plan.

## 2. Safety rules (all checked on the server, every call)

| Rule | How |
|---|---|
| **Adults only, both sides** | `private.partner_eligible(user)`: a signed-in, non-guest account whose stated age band (`private.manager_age_band`) is `adult`. `unknown`, `teen` and `too_young` are refused on every function, and an ineligible account can never be suggested, matched or shown. A teenager's People screen shows no Study partners section at all. |
| **Child profiles never** | Phase 5's child profiles are not adults by construction. SP-1 adds a test that an account without an adult age statement is invisible to matching; when Phase 5 merges, `partner_eligible` is extended (CREATE OR REPLACE in the next Phase 8 migration) with Phase 5's own "is a child profile" check, and a test for it. |
| **Age cannot be changed to get in** | A trigger on `private.manager_age_statements` refuses a change of birth year or month while the person has any study-partner row (as Phase 2 fixes it inside a group). Restating as under 13 deletes the statement, and a trigger then deletes every study-partner row of that person. |
| **Opt-in per course, off by default** | Nothing exists for a person until they ask, per goal or course. Stopping deletes the request and any pairing on that course. |
| **Small pool, no directory** | One partner per course; at most 3 courses at a time; a suggestion is one person, picked by the server; no function returns a list or a count of people looking. |
| **No contact details, no open messaging** | The first name is 1–20 letters with at most one space, hyphens or apostrophes inside it, and nothing else: no digits (including look-alike digit and letter forms), no `@`, no `.`, no symbols, checked on the server. The only thing one partner can send the other is one of four fixed cheers, at most 3 a day per partnership. |
| **Report and block from day one** | Reuses Phase 4's report and block (§7). The switch is not turned on before they are live. |
| **Leaving deletes the pairing** | Leave, decline, stop looking, block, account deletion: the pairing row and its cheers are deleted. Only an ids-only "not again" row remains (§3), so the two are never suggested to each other again; it is deleted with either account. |
| **Stale people are not suggested** | Only people who opened Study partners in the last 14 days are suggested, so nobody is paired with someone who has gone. |
| **Enumeration** | Saying no to a suggestion is capped at 5 per 30 days per person, so nobody can page through the pool to collect first names. |
| **No analytics, no notice change** | No new product events, no notice wording, no version bump. |
| **No cost** | Database rows only: no email, no push, no AI. Nobody is notified outside the app; a suggestion waits until the person opens People. |

## 3. Data model

All tables in `private`, row-level security on, every privilege revoked from `anon` and `authenticated`; every read and write through a `SECURITY DEFINER` function (the Phase 2 pattern). Every column naming a person has a foreign key to `auth.users` **ON DELETE CASCADE**, so account erasure (ANA-007) needs no new exception.

| Table | Holds | Notes |
|---|---|---|
| `partner_profiles` | `user_id` (PK), `first_name` (1–20, checked as §2), `last_seen_at`, `created_at` | One per person who ever asked. Deleted when their last request goes |
| `partner_requests` | `user_id`, `root_type` (`target` · `course`), `root_id`, `requested_at` | "I'd like a partner for this". PK (`user_id`, `root_type`, `root_id`). Max 3 per person. The item must be public (`private.manager_item_public`) |
| `partner_pairings` | `id`, `root_type`, `root_id`, `user_a`, `user_b` (`user_a < user_b`), `a_accepted_at`, `b_accepted_at`, `proposed_at`, `started_at` | A suggestion (`started_at` null) or a partnership. A person is in at most one pairing per course. A suggestion not accepted by both within 7 days lapses and is deleted at the next write |
| `partner_cheers` | `id`, `pairing_id` (→ pairing, CASCADE), `from_user`, `kind` (`good_luck` · `studied_today` · `well_done` · `keep_going`), `created_at`, `seen_at` | The only contact. No free text |
| `partner_not_again` | `user_a`, `user_b` (`user_a < user_b`), `ended_by`, `reason` (`declined` · `left` · `stopped` · `lapsed`; SP-2 adds `blocked`), `created_at` | Written on decline, leave, stop looking with a partner, a lapsed suggestion, and block. Ids only. Keeps the pair from being suggested again; `ended_by`, `reason` and `created_at` count declines for the cap |

Switch row in `private.site_feature_controls`: `people.study_partners`, `enabled false`, `maturity experimental`, `release_ready false`.

## 4. Server functions

Every public function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon`, granted to `authenticated`, and starts with `private.manager_require_caller()` (switch `people.manager_mode`, signed in, not a guest; the ANA-010 audit recognises it), then `private.partner_check(caller, adult_only)`: switch `people.study_partners`, then `private.partner_eligible` — all refusals `42501`. Bad input `22023`; machine messages `P0001`.

| Function | Does |
|---|---|
| `get_my_study_partners()` | My first name; my requests, each with its state (`looking` · `suggested` · `partnered`); for a suggestion: their first name, the course title, whether I and they said yes; for a partnership: their first name, the course, days they studied that course in the last 7 days, cheers from them in the last 14 days. Updates my `last_seen_at`. Callable by any signed-in account while the switches are on: for anyone not eligible it returns `{"available": false}` and nothing else, so the app can hide the section without an error |
| `request_study_partner(root_type, root_id, first_name)` | Creates or updates my profile and request, then tries to match (§5) |
| `find_study_partner(root_type, root_id)` | "Look again": tries to match for a request that is `looking` |
| `answer_study_partner(pairing, accept)` | Yes: records my yes; both yes starts the partnership. No: deletes the suggestion, writes "not again", both go back to looking. Refused with `too_many_declines` past the cap |
| `leave_study_partner(pairing)` | Deletes the partnership and its cheers; writes "not again"; my request stays and goes back to `looking` only if I choose "Look again" |
| `stop_study_partner_request(root_type, root_id)` | Deletes my request and any suggestion or partnership on that course (writing "not again" for a partnership); deletes my profile when no request is left |
| `send_study_partner_cheer(pairing, kind)` | One fixed cheer to my partner; at most 3 a day from me per partnership |
| `mark_study_partner_cheers_seen(ids)` | Mine only |

**Partner activity** counts only the shared course: for a course, its lessons (`course_lessons` → `lesson_concepts`, `learner_activity_progress`); for a goal, its published versions' curriculum nodes and lessons — the same joins as Phase 2's `manager_scope_concepts` / `manager_scope_content`, written as `private.partner_course_concepts(root_type, root_id)` and `private.partner_course_content(root_type, root_id)`. Only **days studied in the last 7** is returned: no last-studied time, no lessons, no concepts, no scores.

Nothing returns a person's account id to the other side; pairings are addressed by pairing id only.

## 5. Matching

Run inside `request_study_partner` and `find_study_partner`, for one request of mine that is `looking`:

1. Lapsed suggestions (older than 7 days, not both yes) are deleted first.
2. Candidates: other people with a request for the same `root_type` and `root_id`; `partner_eligible`; `last_seen_at` within 14 days; not in a suggestion or partnership on that course; no "not again" row with me; (SP-2) no block either way.
3. Pick the one who asked longest ago (`requested_at`). Matching takes one transaction lock per course, so two people asking at once cannot both take the same person.
4. Create the suggestion. Nobody is told by email or push; each sees it the next time they open People.
5. No candidate: the request stays `looking`. The next adult who asks for that course will be matched with the person waiting longest.

Never returned: who else is looking, how many, or why someone was not suggested.

## 6. Screens

Inside the existing People screen (`/progress/people`), one new section, **Study partners**, at the end, only for a stated adult while the switch is on and `get_my_study_partners` says `available`. No new route; nothing on Learn; nothing badges Progress. It lives in its own widget (`lib/widgets/people/study_partners_section.dart`) so the People screen gains one line.

| Part | What |
|---|---|
| Section | One line explaining it; each request with its state; a suggestion with **Say yes** / **No thanks**; a partner with their week, cheers received, **Send a cheer** and **Leave**; **Look again** and **Stop looking**; (SP-2) **Report** and **Block**; **Find a study partner** while fewer than 3 requests |
| Find a study partner dialog | Choose one of my goals or courses (from my learning contexts, goals and courses only), my first name for partners, and what the partner will see — before anything is created |

**Draft wording** (each PR lists its strings for the owner's yes; nothing ships ON without it):

- Section: "Study partners"
- Explainer: "Learn alongside another adult taking the same course. You'll see each other's first name and how many days each of you studied this week. No messages and no contact details."
- Dialog: "Find a study partner", "Course", "Your first name for study partners", "Letters only, up to 20.", "Your partner will see your first name, this course, and how many of the last 7 days you studied it. Nothing else.", "Start looking"
- States: "Looking for a partner. They'll appear here when someone else on this course is looking too.", "Suggested partner: Sam", "Waiting for Sam to say yes.", "Say yes", "No thanks", "Look again", "Stop looking"
- Partner: "Sam · studied 3 of the last 7 days", "Send a cheer", cheers "Good luck this week", "I studied today", "Well done", "Keep going", "Sam sent: Well done"
- Leave: "Leave this partnership?", "Sam will stop seeing your week, and you won't be suggested to each other again.", "Leave"
- SP-2: "Report", "Block", "Block Sam? The partnership ends and you won't be suggested to each other again. Sam isn't told."

## 7. Report and block — dependency on Phase 4

Phase 4 (replies, session *mm-replies*) builds report and block for replies; there must be one system, not two. Proposed shared shape, sent to that session on 2026-12-07:

- **Block** is person-to-person: `private.people_blocks(blocker_id, blocked_id, created_at)`, both FKs CASCADE; `private.people_blocked_between(a, b)` true either way; `block_person(person, block)`.
- **Report** goes to the existing queue `public.moderation_reports` with a person target type, through a People report function that checks the reporter may know that person (`private.people_can_report(reporter, person)`).

Phase 8 follows whatever names Phase 4 merges. SP-2 then:

- extends matching (§5 step 2) and every read with `people_blocked_between`;
- extends `people_can_report` so a current partner or suggestion can be reported (pairings are addressed by pairing id; the server maps it to the person, so the app never holds the other's account id);
- blocking a partner deletes the pairing and writes "not again";
- an administrator can bar an account from study partners (`private.partner_barred`, `admin_bar_from_study_partners(user, barred)` behind `private.require_administrator()`), which deletes their requests and pairings; a barred account gets `available: false`;
- adds **Report** and **Block** to the partner and suggestion rows.

**Until SP-2 is merged and deployed, the switch is not turned on, and the owner is not asked to.**

## 8. Feature switch (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.study_partners` | Every function in §4 and the Study partners section | `private.manager_require_caller()` then `private.partner_check()` in every function | **OFF** |

Classification: owner = the owner; dependencies = `people.manager_mode`, stated age (Phase 2), the moderation queue and Phase 4's report and block; safe OFF fallback = section hidden, every function refuses, all rows kept untouched; privacy = an adult's chosen first name and days studied on one course, shown to one other adult both agreed to, nothing public, no analytics; cost = database rows only; release evidence = the pgTAP file, widget tests, and the walk in §10.

## 9. Tests

**pgTAP** (`supabase/tests/study_partners_test.sql`, synthetic, rolled back), one assertion per way round:

- Switch off (either switch): every function refuses `42501`, including for people with rows.
- Signed out and guests: refused.
- Teen, under-13 (no statement), and unknown age: `get` says unavailable; every write refuses; they are never matched even with a request row planted directly.
- Restating age: refused while any partner row exists; restating as under 13 deletes every partner row.
- First name: digits, look-alike digits, `@`, `.`, symbols, two spaces, empty, over 20 refused; accented and non-Latin letters accepted.
- Matching: two adults on one course are matched; a third adult on another course is not; the longest-waiting is chosen; nobody is in two pairings on one course; a stale person (last seen > 14 days) is not suggested; lapsed suggestions are cleared.
- Answers: both yes starts it; one no deletes it, writes "not again", and the pair is never suggested again; the decline cap holds.
- Reads: a suggestion shows only first name and course; activity only after both said yes and only for that course; a non-participant cannot read, answer, cheer or leave a pairing (same error as a made-up id).
- Leave and stop: delete the pairing and cheers; the other side loses every read at once.
- Cheers: only fixed kinds; daily cap; only the partner.
- Erasure: deleting either account removes requests, profile, pairings, cheers and "not again" rows.
- Privileges: no table readable by `anon` or `authenticated`; no function callable by `anon`.
- SP-2: a blocked pair is never matched; blocking ends the pairing; a partner can be reported and the report lands in `moderation_reports`; a barred account is unavailable.

**Flutter:** service parsing, provider, widget tests for the section (hidden when unavailable), the dialog's name check, each state, leave confirmation.

## 10. Walk-through (every PR with app changes)

On a throwaway local Supabase stack (own `project_id` and ports; never the shared stack on 55321/55322) with both switches on there, in a browser via Playwright: two adults ask for the same course and are suggested to each other; both say yes and see each other's week after studying; a third adult on another course stays looking; a stated teenager sees no Study partners section and is refused by the server; a guest is refused; leaving empties both views and the pair is not suggested again. Check the rows in the database at each step.

## 11. Pull requests

Each one: full local CI (every `jobs.verify` step, `flutter test`, pgTAP on the throwaway stack); with a migration, the self-host bundle and the security matrix regenerated; migration version per AGENTS.md (after `git fetch`, rename an unmerged file if a parallel session took a later one); removed strings grepped against `tool/tests/test_browser_smoke.py`; new learner-facing strings listed for the owner; auto-merge; after merge, the guarded deploy (`dart run tool/guarded_supabase_deploy.dart`, dry run first) from a fresh worktree detached at `origin/main`.

| PR | Contents | Waits on |
|---|---|---|
| **SP-0** | This plan | — |
| **SP-1** | Server (§3–§5, switch row OFF, age triggers, pgTAP) and app (§6 without Report/Block), switch key in Dart, codebase map, ANA-007 *Deleted* list | — |
| **SP-2** | Report, block and the administrator bar (§7), with tests and the two buttons | Phase 4's report and block merged |

*As built (2026-12-07):* Phase 4 merged (#567) before SP-1 did, so SP-1 and SP-2 went out as one pull request and one migration (`20261213170000_study_partners.sql`). Phase 4 merged no `people_can_report` helper and no person target type; the names used are `private.people_block` and `private.people_blocked_between`, a `study_partner` report target (the pairing id), `report_study_partner`, `block_study_partner`, `get_reported_study_partner` (moderators) and `admin_bar_from_study_partners`. A trigger on `private.people_blocks` ends the pairings of any two people blocked anywhere in Manager mode.

After SP-2 is deployed: the walk again, then the report to the owner with the wording and a request to switch on. Turning on is its own migration after the owner's yes.

## 12. Not in Phase 8

Free-text messages; groups of more than two partners; strangers as mentors (doc §2.5: needs vetting and safeguarding, a different product); partners for under-18s, ever; email or push about a suggestion; showing anything beyond days studied.
