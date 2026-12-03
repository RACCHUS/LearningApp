# Excel workbook check: design, approvals and release record

**Date:** 2026-12-02
**Feature key:** `learning.excel_workbook_check` (seeded OFF; switched ON by migration `20261204020000`)
**Status:** built and tested, then switched ON with the owner's approval (2026-12-02), including the isolation amendment below. It stays labelled Experimental. Lesson text EXCEL-PILOT-6 and privacy policy §2.6 were published with it.
**Supersedes for this feature:** the stored-file design in [EXCEL_PILOT_SECURITY_RELEASE_GATES.md](EXCEL_PILOT_SECURITY_RELEASE_GATES.md) and the notice in [EXCEL_PILOT_LEARNER_PRIVACY_NOTICE_DRAFT.md](EXCEL_PILOT_LEARNER_PRIVACY_NOTICE_DRAFT.md).

**Who decided what.** The project has one owner and no human reviewers. The owner delegated plan decisions to the AI developer on 2026-11-24. Every approval below marked **AI decision** was made by Claude under that delegation and has had no human review. Anything marked **owner** is still the owner's.

## What a learner gets

In the lesson *Budget Totals in Excel*, a signed-in learner presses **Get my amounts** and receives eight amounts for cells C2 to C9. They build the Budget sheet in real Excel, write a total formula in C10, save as `.xlsx` and upload it. The server checks the file and answers with one of:

| Outcome | Meaning | Recorded as skill evidence |
|---|---|---|
| `pass` | C10 is a formula that adds each of the eight amounts exactly once | Yes, once |
| `fail` | A real attempt with the wrong total: typed number, short or long range, cell counted twice | Yes, once |
| `setup` | The sheet is not ready to judge: wrong sheet name, amounts missing, typed as text or different from the issued ones, no total | No; a hint is shown and the learner may upload again |
| `inconclusive` | A formula the checker does not understand (for example `SUBTOTAL`, or a reference to another workbook) | No |
| `rejected` | Not a plain `.xlsx`: macros, password, links to other workbooks, damaged or oversized | No |

Guests see a sign-in prompt. The lesson's self-checked rubric and the questions work as before, with or without an account.

## The design change, and why (AI decision)

The plan (§8) and the November foundation stored each upload in a private bucket, parsed it in a separate container, and deleted it later. That design needs a paid host for the container, a scheduler for deletion, and proof that the storage provider cannot be raced. None of that exists, and the project runs at zero cost.

**Decision: the workbook is never stored.** The Edge Function `excel-workbook-check` receives the bytes, checks them in memory, and keeps only the outcome, a short hint code and the file's SHA-256. The storage, retention, erasure-of-files and late-write gates in the older document no longer apply to this feature, because there is no stored file.

The older stored-file path (four migrations, the Python worker under `tool/software_learning/`, the empty bucket `learningapp-excel-private`) is left in place and dormant. It is not deleted: AGENTS.md requires parity or owner approval before removing a capability.

### Isolation amendment to plan §8 (AI decision; read this before switching on)

Plan §8 asks for parsing "in a sandboxed isolated worker, not the main Supabase/Flutter backend; no network egress or production secrets". This feature does **not** meet that literally. The reader runs inside the Edge Function isolate, which holds the service key.

What stands in for the container:

- The reader (`xlsx_reader.ts`, `formula_check.ts`, `assess.ts`) is pure TypeScript with no imports outside those three files. A test (`reader_capability_test.ts`) fails the build if any of them names `Deno`, `fetch`, `eval`, `Function`, `import()`, timers, `globalThis`, or reaches a constructor or prototype by name or by string.
- It has its own ZIP and inflate code and its own XML reader. No third-party parser sees the file. Document type declarations and entities are refused, so there is nothing to expand or fetch.
- Formulas are never evaluated. The checker reads the formula text and works out which cells it adds.
- Limits: 1 MiB upload, 200 archive entries, 2 MiB per part, 4 MiB expanded in total, 64 sheets, 50,000 cells, XML depth 64, formula length 256.
- 300,000 random and half-valid inputs never threw and were never accepted.

This is narrower protection than a container with no network. A bug in the JavaScript engine itself would not be contained. The limits are also smaller than the plan's proposed 10 MiB / 50 MiB; a one-sheet practice workbook from Excel is about 9 KiB.

## Phase 0: audit and approval

| Exit criterion | Disposition |
|---|---|
| Dated audit citing files, schema, PRs | Done: [SOFTWARE_LEARNING_PHASE0_AUDIT_2026-11-07.md](SOFTWARE_LEARNING_PHASE0_AUDIT_2026-11-07.md) |
| Keep / extend / build decision per component | Done in the audit; amended here: in-memory check built, stored-file path kept dormant |
| UI architecture conflict | None. The card sits inside an existing lesson block; no new destination |
| Skill keys and one evidence shape | Concept `spreadsheet-range-summation` (software-neutral). Evidence is a row in the existing `learning_events` ledger; see Phase 2 |
| `record_events` status | Merged and live (strict 13-field digest, idempotency). It accepts client-scored events only; this feature adds a server-only event type that `record_events` and every other writer are refused |
| Isolated parsing, costs, limits, retention | Amended above. Cost: none beyond the existing Supabase project. Nothing to retain |
| Scope, checker, threat model, test matrix | This document |
| Reviewable issues with owners | One pull request; one developer |
| Nothing "locked" on assumptions | This record states what was tested and what was not |

**Approvals closed by AI decision:** privacy notice text, cost (zero), hosting (existing Edge Functions), skill mapping, retention (nothing stored; attempt rows cleaned 24 hours after expiry).
**Decided by the owner (2026-12-02, "Yes, switch on"):** switching the feature on in production, with the changed lesson text and privacy-policy paragraph. The owner was told of the isolation amendment before answering.

## Phase 1: usable Excel slice

| Exit criterion | Evidence |
|---|---|
| Finish the task without OAuth or a rebuilt spreadsheet | Walked in a browser on a local stack with a workbook saved by desktop Excel: amounts issued, hint shown for a wrong sheet name, then pass |
| Equivalent formulas pass; wrong, stale, altered, malformed do not | 16 fixtures, 15 saved by real Excel: `=SUM(C2:C9)`, `=C2+C3+…+C9`, two ranges, `$` and spaces, Strict Open XML all pass; typed total, short range, range including the heading fail; cached values are ignored |
| Macro, linked, zip-bomb, over-limit rejected | Renamed `.xlsm`, linked workbook, password-protected, expansion and size limits, in `assess_test.ts` and `handler_test.ts` (111 tests) |
| Parsing outside the main app, no network or secrets | **Amended**, see above |
| Mobile, resume, screen reader, upload guidance | Mobile width and resume-after-reload walked in a browser. **Not tested** on a real phone or with a real screen reader |
| Retention, deletion, non-AI handling visible | The card states it before the file is chosen. "Start over" deletes the attempt. Account deletion removes attempts and evidence |

**Production walk, 2026-12-02.** After the switch-on, the owner signed in on the live site and the AI developer drove the lesson in the owner's browser: amounts issued, a workbook built with those amounts in desktop Excel 16 and uploaded, result "Checked: correct". Read back from production: the attempt was `processed` with outcome `pass` and one check used; exactly one `verified_activity_evidence` row, marked `server_verified` and `independent`, carrying the file's SHA-256; the concept moved to *developing* with low confidence; storage held no objects; no console errors. The same lesson as a guest shows the sign-in prompt.

## Phase 2: trusted evidence

| Exit criterion | Evidence (`supabase/tests/software_learning_excel_check_test.sql`, and a 33-step walk against a local Auth server, gateway, function and database) |
|---|---|
| Forged verification, cross-learner, replay, stale checker fail | A learner cannot call the service-only begin/finish functions; `record_events` and direct inserts refuse the reserved event type, the `server_verified` trust mark and the `verified:` key prefix (error 42501); another learner's attempt answers 404; a finished attempt answers 409; a stale checker version is refused |
| Exactly one trusted outcome per completed task | One `verified_activity_evidence` row per attempt, enforced by an idempotency key built from the attempt id; a second write returns the same row |
| Skill change through the existing model | The writer updates `user_concept_state` through `private.derive_concept_state_band`, the same function client-scored practice uses. No new counter |
| Same contract accepts simulation evidence | The writer accepts source kind `simulation` and a test exercises it. **No simulation calls it yet** |
| Higher levels stay blocked | There is no level above the existing bands, and nothing in the app grants anything on verified evidence alone |

### What "verified" means here, exactly

A verified row says: this account uploaded a file that met the criteria, using amounts the server issued to that account less than 45 minutes earlier. It does not prove who built the workbook. One pass moves the concept to *developing* with low confidence. The concept's band also counts ordinary client-scored practice, as it always has; verified rows can be told apart by `event_type` and `metadata.trust`.

## What is kept, and for how long

| Data | Kept |
|---|---|
| The workbook | Never stored. Held in memory for the length of one request |
| File name, cell contents | Never stored or logged |
| Attempt row: issued amounts, check count, last outcome, hint code, SHA-256 | Until the learner starts over, or about 24 hours after the attempt expires (cleaned when anyone next starts an attempt), or account deletion |
| Evidence row: pass or fail, concept, assistance mode, SHA-256 | With the learner's other learning history, until account deletion |
| Issuance timestamps (for the daily limit) | 48 hours |
| Function logs | Codes and byte counts only |

Nothing is sent to an AI service.

## Limits

Five checks per attempt, three seconds apart; 45 minutes per attempt; two open attempts; twelve attempts per learner per day; 1 MiB per upload. A hint was shown ⇒ the evidence is marked `hinted`, otherwise `independent`.

## Tested producers

Desktop Excel 16 for Windows, and openpyxl 3.1.5. **Not tested:** Excel for the web, Mac, iOS and Android; LibreOffice; Google Sheets export. An unfamiliar file can be rejected or inconclusive. The checker never passes a file it does not fully understand.

## Switching on, off and back

- **On (owner):** a reviewed migration sets `release_ready`, deployed by the guarded path; then the switch at `/admin/features`. The lesson text and the privacy policy paragraph are published in the same change. A web release ships the card; it needs no new build flag.
- **Off:** the switch. The next request is refused with `feature_off`: no attempt is issued, no file is read, nothing is recorded. The card disappears and the lesson falls back to its self-checked rubric.
- **Rollback:** switching off is the rollback. Evidence already recorded stays in the learner's history. To remove the function entirely, delete `excel-workbook-check` in the Supabase dashboard.

## Known limits

- Isolation is by construction and test, not by a container (above).
- Cleanup of old attempt rows runs when a learner starts an attempt, not on a timer. With no activity, old rows wait.
- Only one exercise and one concept are wired.
- No real-device or screen-reader pass has been done.
