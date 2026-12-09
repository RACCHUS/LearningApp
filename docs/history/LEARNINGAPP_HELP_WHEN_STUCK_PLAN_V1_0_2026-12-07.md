# LearningApp — Help when stuck (Phase 6)

> **Archived 2026-12-09.** Built and live: hints and the catch-up after a break, both switches (`learning.hints`, `learning.return_catch_up`) ON in production since 2026-12-07 (migration `20261213190000`). Current UI rules live in `docs/ui/`; code owners in `docs/engineering/CODEBASE_MAP.md`. The migration `20261213160000_help_when_stuck.sql` cites this plan by file name.

## Implementation Plan — v1.0 (2026-12-07)

**Scope:** Phase 6 of `docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md` (Part 3), also listed in `LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md` §12: **hints on practice items** and **a gentle catch-up after a break**. The reasons are in the same doc, Part 1 (1.2 "Where a struggling learner still feels judged", 1.3 "What is missing").

**Owner rules that apply:** engineering calls, merges and guarded deploys are delegated. New learner-facing wording and turning a switch ON in production need the owner's yes in chat. Both new switches stayed **OFF** in production until the owner's yes ("Approve all four", 2026-12-07); since then both are **ON** (migration `20261213190000`), after the independent review of the hint map (`content/hints/reviews/2026-12-07/`). UI rules in `docs/ui/` change with the code (change-control entry when Learn's next action changes).

**Not in this phase:** hints written by AI at runtime (paid, and not reviewed); hints on review cards, diagnostics, practice exams, held-out checks or reference drills; any streak, reminder or notification change; the Phase 0 wording fixes in `session_results_screen.dart` and `answer_feedback.dart` (other work owns those files; this phase does not touch them).

---

## 1. What a learner gets

1. **Hints.** On a practice question inside a lesson, a quiet **Show a hint** button under the question, before answering. It opens up to two steps, one at a time: **A reminder** (how the idea works) and **A worked example** (the same idea with different numbers). Neither step ever shows this question's answer or its explanation. A question with no hint content shows no button.
2. **Catch-up after a break.** When someone comes back after a week or more away and many reviews are waiting, Learn offers **a short catch-up of at most 10 reviews** instead of the whole pile, with a plain welcome back. The rest stay scheduled and come back in the following days, again 10 at a time, for up to a week after the return. No count of days away, no "overdue", no streak talk.

## 2. Where hints come from

**Only reviewed content already bundled with the app. No AI, no new teaching text.**

- The source is the **Bridge library** (`content/bridges/*.bridge.json`): short prerequisite lessons, written independently, every block citing a listed source, arithmetic checked in CI (`test/models/bridge_lesson_test.dart`). Each Bridge has `teach` blocks (the method) and `examples` blocks (worked examples).
- A new bundled file, **`content/hints/practice_hints.json`**, maps a practice question to **existing Bridge blocks**: one `teach` block for step 1 and, optionally, one `examples` block for step 2. It holds references only (`bridge_id`, `block_id`), never prose, so it adds no claim that was not already reviewed.
- **Matching a question at runtime.** Lesson questions are database rows with UUIDs; the practice key (`pa1e-pr-6-3-a`) is not stored. The map therefore keys each entry by a **fingerprint of the question's prompt**: SHA-256 of the prompt with surrounding whitespace trimmed and the importer's "Answer with a number." line removed. If the prompt is ever edited, the fingerprint stops matching and the hint disappears: it fails closed, never onto the wrong question.
- **Coverage in v1:** the practice questions in `content/practice/` whose idea a Bridge teaches: percent questions in Prealgebra chapter 6 and exponent, scientific-notation, square-root, order-of-operations and fraction questions in College Algebra chapter 1. Questions no Bridge covers (CLEP Psychology, most Word/PowerPoint items) get no entry and show no hint.
- **CI (`test/models/practice_hints_test.dart`, `tool/tests/test_practice_hints.py`):** every entry names an existing Bridge and block of the right kind; every fingerprint matches an **approved** item in `content/practice/*.yaml`; no fingerprint matches a held-out item in `content/held_out/`; a worked example never contains the question's correct value as a number; no entry is duplicated. A small tool `tool/practice_hints.py --check` recomputes fingerprints.
- **Review:** the map is AI-drafted (it chooses which reviewed block fits a question). Before the switch goes ON, an independent AI review of the map (different model, D-16) checks each pairing; its record goes in `content/hints/reviews/`. A mismatched reminder is low-risk (it is still correct teaching) but would be confusing, so the review is required, not optional.

## 3. Where hints show, and where they never do

| Surface | Hints | Why |
|---|---|---|
| Lesson practice (`RichLessonReader` → `AssessmentItemRenderer`) | **Yes**, when the switch is on and the question has an entry | Practice only. These answers already never record progress or mastery (`onPracticeAnswered` contract) |
| Diagnostics (`diagnostic_assessment_screen.dart`) | **Never** | Readiness evidence, held-out checks |
| Practice exams (`mock_exam_screen.dart`, `isExamMode`) | **Never** | Timed, scored as an exam |
| Held-out checks | **Never** | Stored with no lesson (`20261124020000`), so they cannot reach lesson practice; CI also refuses a hint whose fingerprint matches a held-out item |
| Reference drills, review cards, Bridge checks, parametric practice | **Never** in v1 | Server-recorded evidence or self-graded retrieval |

Enforcement in code, not only by convention:

- `AssessmentItemRenderer` takes an optional `hint` (`PracticeHint?`). Only `RichLessonReader` passes one. With `isExamMode: true` the renderer ignores any hint (asserted in debug, tested).
- The hint is looked up by the reader, so a screen that does not ask for hints cannot show one.
- Hint text is bundled and public; nothing about the answer key moves. Server grading (`grade_assessment_items`) is unchanged and still the only place hidden keys are read.

## 4. How a hinted answer counts

**Decision:** an answer given after opening a hint is graded and shown as right or wrong as usual, but it is **never a first-try answer**. In detail:

1. **On screen:** normal feedback. Opening a hint is not marked, scolded or scored down. The hint stays open after answering.
2. **Lesson help suggestions (gap evidence):** a hinted answer is **left out** of `lessonPracticeAttemptsProvider`, neither right nor wrong. Counting it as right would hide a gap; counting it as wrong would make "you missed…" untrue. The help the learner asked for is already the Bridge the suggestion would offer.
3. **First-answer log (ANA-202, opted-in adults only):** the app sends `"hinted": true` with the response. `grade_and_record_assessment_items` then **does not log** it in `private.item_response_log`, and records a **hint mark** for that person and question (`private.item_hint_marks`). Any later answer by that person to that question is not logged either, because it is no longer a first answer (the rule the ANA-202 migration asked for before any "show answer" feature). Reports that read the log (faulty questions, learning change, first steps, speed, comparisons) see only independent first answers and need no change.
4. **Mastery, readiness, FSRS scheduling, XP:** unaffected, because lesson practice never fed them and hints appear nowhere that does. XP is per finished lesson, not per answer.
5. **Trust model:** the flag is sent by the client. A client that hides it is no worse than today (every answer counts as first). A client that sends it only removes its own data. Grading security does not depend on it.

**Analytics notice:** a hint mark is a detail of a first answer ("whether it was a first try"), inside the existing **first answers** kind. No new event, no new kind, **the notice version stays `kinds-2026-12-05`**. Marks exist only for people who opted in, are deleted when they opt out (a new trigger beside `trg_forget_item_responses`) and with the account (foreign key cascade), and appear in `export_my_scored_answers` as `hint_before_first_answer` rows so the export stays complete. `docs/analytics/ANA_202_LEARNING_CHANGE.md` and `ANA_101_PRODUCT_EVENT_DICTIONARY.md` get a short note.

## 5. Catch-up after a break

Built on the existing next-action engine (`lib/services/next_action_engine.dart`); precedence order is unchanged. The catch-up only **caps the review batch and changes the words** in the slots where reviews already appear.

**Rules (pure function `ReturnCatchUpPolicy`, `lib/services/return_catch_up_policy.dart`):**

| Rule | Value | Why |
|---|---|---|
| A break | Last study **7 or more days** ago | Missing a day does not harm habits (Lally et al. 2010); a week is when backlogs pile up |
| Last study | Latest of: any review's `lastReviewedAt`, the active context's resume pointer `updatedAt`, any context's `lastActiveAt` | All on the device; a guest and a signed-in learner behave the same |
| Applies when | More than **10** reviews are due in the active context | Below that, the normal batch is already short |
| Batch | At most **10**, the ones most likely forgotten first (lowest current retrievability, then oldest due date) | Rescue what is slipping first |
| Window | From the first visit after the break, for **7 days**, while more than 10 are due | "The rest can wait" is only honest if the next days really offer the next 10 |
| Stored | `returnStartedOn` per learner, on the device (`SharedPreferences`), nothing on the server | No new data |

**Where it shows (only while the switch is on and the window is open):**

- **Review as the primary action** (case 4 `PrioritizedReview`, case 5 `ReviewOnly`): the `ReviewActivity` holds the capped list, so the card reads "10 concepts · ~4 min", and the rationale is the welcome-back line.
- **The secondary review prompt** under a lesson: the catch-up line and the capped list (`/review?contextId=…&concepts=…`).
- Reinforcement (case 3) keeps its own line; after a break it offers at most the first 10 concepts it would have shown (found in the browser walk: 12 missed concepts came back as one batch).
- Unchanged: Continue (case 2), a parent's suggestion (2a), starting the next lesson (the learner's forward choice still leads), and every rule in `docs/ui/next-action-engine.md` §5.2.1 (no red, no urgency, emphasis does not scale with backlog).

**Change control:** `docs/ui/next-action-engine.md` gains §5.2.2 "Coming back after a break"; `docs/ui/history/decision-log.md` gains entry **K3** (K2 went to freshness reports, #564); `docs/ui/README.md` version bump; acceptance checklist line "catch-up never names days away or a total backlog in red or with urgency".

## 6. Switches (FLAG-010)

| Key | Default | Gate | Safe OFF | Privacy / cost |
|---|---|---|---|---|
| `learning.hints` | **OFF** | Client: `hintsEnabledProvider` hides the button. Server: no gate needed for showing bundled text; the `hinted` flag is honoured whatever the switch, because it can only remove data | No button; renderer and reader behave exactly as today | Hint marks only for opted-in adults; no cost |
| `learning.return_catch_up` | **OFF** | Client only: `returnCatchUpProvider` returns null, the engine gets no catch-up plan | Engine output identical to today (tested) | Device-local date; no cost |

Both are UI-only gates over bundled content and local state, like `learning.scratchpad`: there is no server side effect to guard except the hint flag, which only ever withholds a log row. Seeded OFF in one additive migration, with pgTAP proving they are OFF and that the snapshot reports them.

## 7. Server change (one migration)

`supabase/migrations/<next version>_help_when_stuck.sql`, version chosen per AGENTS.md after fetching `origin/main`:

1. Seed `learning.hints` and `learning.return_catch_up` OFF.
2. `private.item_hint_marks (item_id → assessment_items ON DELETE CASCADE, user_id → auth.users ON DELETE CASCADE, marked_at, PK (item_id, user_id))`, RLS on, no client grants.
3. `private.forget_item_hint_marks_on_consent_change()` and its trigger on `analytics.product_consents` (opt-out or delete clears marks).
4. `CREATE OR REPLACE public.grade_and_record_assessment_items`: grades exactly as before (`grade_assessment_items`, unchanged); for an opted-in caller, a response with `"hinted": true` writes a hint mark and no log row; a response for a question already marked writes no log row. Everything else as in `20261211010000`.
5. `CREATE OR REPLACE public.export_my_scored_answers`: also lists the caller's hint marks.

**pgTAP (`supabase/tests/help_when_stuck_test.sql`):** both switches OFF and in the snapshot; grading results identical with and without `hinted`; hinted answer of an opted-in user → mark, no log row; later unhinted answer → still no log row; un-hinted first answer → logged as before; not opted in → no mark, no row; opt-out deletes marks; export shows marks only for the caller; anon and authenticated cannot read the table; hidden keys still never returned for a non-visible item.

Then regenerate the self-host bundle and the pgTAP security matrix.

## 8. App changes

- `lib/models/governance/site_feature_keys.dart`: two keys.
- `lib/models/learning_support/practice_hint.dart` (model, fingerprint), `lib/services/learning_support/practice_hint_library.dart` (loads and validates the bundled map against the Bridge library; anything invalid is dropped), providers in `learning_support_controller_provider.dart`.
- `lib/widgets/assessment/practice_hint_panel.dart`: the button and the two steps. `AssessmentItemRenderer` shows it before answering when given a hint, sends `hinted: true` to grading and tells its caller (`onHintOpened`).
- `RichLessonReader`: looks up hints when the switch is on; a hinted item is not reported to `onPracticeAnswered`.
- `AssessmentGradingService.revealForResponse(…, hinted:)`.
- `ReturnCatchUpPolicy` (pure), `ReturnCatchUpStore` (device), `returnCatchUpProvider`; `ContextSnapshot.catchUp`; engine caps and words; `ReviewPrompt` catch-up line.
- `docs/engineering/CODEBASE_MAP.md`: a "Help when stuck" section.

## 9. Tests

- **Engine (pure):** with no catch-up plan every case is byte-for-byte today's output; with a plan, cases 4 and 5 carry the capped list and the welcome-back rationale; case 2, 2a, 3 and forward `StartActivity` unchanged; the secondary prompt rule unchanged.
- **Policy:** break boundaries (6 days 23 h → none; 7 days → yes), window expiry, ≤10 due → none, ordering by retrievability, null last-study → none.
- **Hints:** map validation (bad bridge, wrong block kind, duplicate); fingerprint normalisation; renderer shows the button only with a hint, never in exam mode, never after submitting if unopened; steps open in order; payload carries `hinted`; reader leaves hinted answers out of gap evidence; switch OFF → no button.
- **Copy guard:** no "overdue", "missed", "streak", "!" or day counts in catch-up strings; no answer value in hint text.
- **Python:** `tool/tests/test_practice_hints.py` (fingerprints, held-out disjointness, example numbers).
- **pgTAP:** §7.
- **Browser:** Playwright walk on a local build with both switches on in a throwaway local stack, signed in and as a guest: a hint opens on a lesson question; a diagnostic shows none; a learner with a week-old last review and a large backlog sees the catch-up line; switches off → no change.

## 10. Pull requests

1. **This plan** (docs only).
2. **Build** (one batched PR): migration, pgTAP, keys, hints (map, library, panel, renderer, reader), catch-up (policy, store, engine, prompt), docs/ui change control, codebase map, analytics notes. Full local CI, Playwright walk, every new string listed for the owner. Auto-merge on green; then the guarded deploy of the migration, switches still OFF.
3. **Map review** (content only, can follow the build): the independent AI review record for `content/hints/practice_hints.json`. Required before asking the owner to switch `learning.hints` ON.

## 11. Wording for the owner to approve

| Where | Text |
|---|---|
| Hint button | Show a hint |
| Step 1 heading | A reminder |
| Step 2 button | Show a worked example |
| Step 2 heading | A worked example |
| Under the steps | From the help lesson "{Bridge title}". |
| Catch-up rationale (Learn card) | Welcome back. Start with a short catch-up; the rest can wait for another day. |
| Catch-up review prompt | Welcome back. A short catch-up: {n} concepts · ~{m} min |

Nothing is switched on until the owner approves these words and asks for it.
