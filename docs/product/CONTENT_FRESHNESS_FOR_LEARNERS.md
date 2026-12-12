# Content freshness learners can see

**Status:** Plan, 2026-12-06. The owner made four decisions the same day ([Part 1](#part-1-owner-decisions-2026-12-06)). FR-1 to FR-5 are built (2026-12-07, [Part 7](#part-7-build-steps)). The owner turned on `content.freshness_labels` and `content.freshness_reports` on 2026-12-07 (migration `20261213180000`, after the web release that carries them). FR-6, telling reporters what happened, is built (2026-12-07). [Part 3](#part-3-what-already-exists) lists what existed before.
**Why:** A learning app is only as trustworthy as its facts. Exam rules, licence requirements, software menus and wage figures change. Learners should be able to see, on anything that states a fact, **when it was last checked, who or what checked it, what it was checked against, and when it is due for a re-check**. When something is overdue they still see it, with a clear note. There has to be a working way to get it updated.

---

## Part 1. Owner decisions, 2026-12-06

| # | Question | Decision |
|---|---|---|
| 1 | Should fact content carry dates? | **Yes.** Every fact-bearing item has dates, including when it was last reviewed. This goes into our plans. |
| 2 | When something passes its check-by date, should it be hidden? | **No. Learners still see it**, with a clear "due for a re-check" note and a link to the official source. "They have the info; that is what matters." |
| 3 | Should learners see who checked it? | **Yes, always**: an AI, a person, the owner, an automatic source comparison, whoever it was. Never present an AI check as a person's. |
| 4 | Can guests report "this looks out of date"? | The owner was unsure and left it to Claude. **Decision: yes.** Guests pick a reason from a short list, with no free text and a daily limit. Signed-in learners may add a short note and an https link. This keeps moderation small and the flag open to everyone. |

**A separate case:** decision 2 is about content that is *old*, not content that is known to be *wrong*. A practice check that a moderator has upheld as wrong is still pulled from scoring and shown as "being corrected" (`learning.check_disputes`, already built). A fact we have confirmed is wrong is fixed through a new version, the same as today.

## Part 2. The dates and labels

Each fact-bearing item carries:

| Field | Meaning | Example |
|---|---|---|
| **Source edition** | Which version of the official source it follows | "CLEP College Algebra guide, 2026" |
| **Last checked** | When someone or something last confirmed it is still true. A check does not have to change anything | 2 Dec 2026 |
| **Checked by** | `ai` (which model and method), `person` (their role: owner, verified educator), or `automatic` (a script compared it with the source) | "an AI assistant" |
| **Checked against** | The source used for the check, linked where it is public | the issuer's official page |
| **Last changed** | When the learner-visible content last changed (its version date) | 14 Nov 2026 |
| **Check by** | When the next check is due, from its freshness class | 2 Sep 2027 |
| **Result** | `confirmed`, `changed` (a new version followed) or `could_not_confirm` | confirmed |

### What learners see

Two short states, quiet on purpose, shown where the fact is shown (goal page, lesson footer, FAQ answer, official-link card, exam rules card, wage card). Learn itself stays free of extra prompts.

- **Current:** "Checked 2 Dec 2026 by an AI assistant against the College Board CLEP guide (2026)." Tapping it opens the details: source edition, last changed, check-by date, and the history of checks.
- **Overdue** (past check-by, or the source has changed upstream): "Due for a re-check since 2 Sep 2027. Shown so you still have it — confirm with the official source →". This uses a visible, non-alarming colour. It is never a red error, and the content stays.
- **Could not confirm:** "We could not confirm this on 3 Mar 2027. Check the official source →". The same rule applies: shown, never hidden.
- **Approval:** where the owner also approved it, the label says so, as the guides site does ("Approved for publication by the site owner").
- **Offline:** content saved on the device shows the dates it has, worded as "as of this copy". The app does not claim a newer check it can't see.

The wording for each checker follows `review_note()` in `tool/build_public_site.py`: "an AI assistant" or "a person"; for a person, their role; for a script, "an automatic comparison with [source]".

### Freshness classes

These reuse the existing classes (`private.target_version_freshness`) and extend them to items that are not courses:

| Class | Re-check after | Used for |
|---|---|---|
| V0 timeless | 36 months | algebra, reading, psychology basics |
| V1 slow | 24 months | general courses |
| V2 software/UI | 9 months | Excel, Word, PowerPoint, Google Sheets |
| V3 regulated/official | tied to the source's next release, required | exam rules, licence requirements, regulated FAQ answers |
| Links | 6 months for content; a monthly automatic reachability check | official issuer and regulator pages |
| Yearly data | the publisher's next yearly release | wage and job-demand numbers ([CHOOSING_GOALS_AND_AFTER_LEARNING.md](CHOOSING_GOALS_AND_AFTER_LEARNING.md)); item kind `labor_data_release` since GJ-4 (migration `20261213630000`), check-by = the next BLS release date |
| V4 fast-moving | not authored as lessons; linked instead | unchanged |

## Part 3. What already exists

| Piece | Where | Learners see it? |
|---|---|---|
| Course check-by dates and freshness class; daily `raise_due_curriculum_refresh_items`; source-change reports | `supabase/migrations/20261122010000_curriculum_freshness.sql`, `.github/workflows/curriculum-freshness.yml`, `tool/check_open_source_versions.py` | **No.** The table is private, and raising an item "changes nothing learners see" |
| Owner review list | `lib/screens/governance/curriculum_freshness_screen.dart` | Admin only |
| Source fetch date in course manifests | all 12 `content/*.yaml` have `retrieved_at` | No |
| Freshness class in the manifest file | only 6 of 12 (Excel, Sheets, Word, PowerPoint, both OpenStax books). **In production, 20 of 26 published versions had no check-by date at all**, including both CLEP courses and every seeded exam and certification, so the daily job never raised them (found 2026-12-07; fixed by FR-1's backfill) | No |
| Release fetch date of taxonomy sources | `ProvenanceInspectorSheet` in the lesson reader | **Yes** ("Retrieved: …") |
| Official issuer/regulator links: `verified_at` | `catalog_verified_destinations` | No. The card says only "Reviewed issuer source" |
| Exam rule lists: `effectiveFrom`, `sourceCheckedAt`, revision | `lib/models/assessment_engine/exam_reference_manifest.dart` | Revision number only, with no date |
| Built-in FAQ answers (36, some regulated, such as Florida CNA renewal) | `lib/data/seed_faqs_catalog.dart` | Source text only. All share one placeholder date (2026-10-31); none has a check-by date or is on the review list |
| **First real check of the regulated FAQ answers (2026-12-06)** | `data/seed_faqs/seed_faqs_manifest.json`, migration `20261213090000_seed_faq_official_checks.sql` | All 24 regulated answers (OSHA, EPA, Florida licensing) were compared with the official rule or statute. **22 were wrong or incomplete and were corrected** (for example the cosmetology CE hours, confined-space toxic limits stated as fixed ppm figures, heat guidance presented as law, invented course breakdowns); 2 were confirmed. Each check names its sources, and the 18 FAQs also published from the database were corrected there. `tool/verify_content_freshness.py` now fails if the database seed falls out of step with the manifest |
| Bundled lessons (7) | `assets/lessons/` | No dates at all |
| Guides site pages | `public_site/content/pages.json` → `review_note()` | **Yes:** who checked, when, and owner approval. No check-by date |
| Who-checked precedent | `reviewer_kind` `ai`/`human` + `reviewer_model` (`20261124030000_held_out_ai_review.sql`) | n/a |
| Learner reports | `learning.check_disputes` (practice checks, signed in); `content.refresh_proposals` (community lessons, signed in); community "It is out of date" reason | Partly; both switches were created default OFF |

**In short:** the owner-side mechanism exists for courses. What is missing is (a) dates on FAQs, bundled lessons and parts of the manifests, (b) a record of a check that changes nothing, with who did it, (c) anything shown to learners, and (d) a report button on official content.

Help topics describe the app itself and change with the code, so they are out of scope; tests keep them true.

## Part 4. How updating works

1. **Something raises an item on the review list.** A check-by date passes (existing daily job). The publisher releases a new edition (existing source check, extended to exam rules and links). A link stops answering (new monthly check). Or a learner reports it (new, Part 5).
2. **Claude checks it against the official source** and records the check: date, checker, source, result. Checks for the same item are combined into one.
3. **If the source still agrees:** record `confirmed`. "Last checked" and "check by" move forward, and **no new version** is made, because a check is not an edit.
4. **If it changed:** Claude prepares the correction as a new version (course, FAQ answer, link or rule list) through the existing import paths. The owner says yes to the production run, as with textbook imports today. After publishing, the result is `changed`, and the item shows the new "last changed" date.
5. **If it can't be confirmed** (the source is gone, or it's ambiguous): record `could_not_confirm`. Learners see that, and the item stays on the list.
6. **Reporting back:** someone who reported it sees what happened in plain words ("Checked: still correct" / "Updated" / "We couldn't confirm it").

A person (the owner or a verified educator) can also check an item. The label then says so. Both kinds of check can exist for one item; the label shows the latest, and the history shows all of them.

## Part 5. "This looks out of date"

- **Where:** in the details of any dated item, and on lesson and FAQ footers.
- **Guests:** pick one reason: *the official source says something different*, *a link doesn't work*, *the screen or menu looks different now*, *something else*. No free text, a daily limit per guest, and no account needed.
- **Signed in:** the same reasons, plus an optional short note (moderated like Q&A) and an optional https link.
- **Where reports go:** onto the same review list. Several reports on one item count as one item, with the number of reports shown.
- **Not analytics:** these are content reports, stored as content reports. They add nothing to the analytics notice.

## Part 6. Keeping it from slipping: a CI guard

Extend the existing validators so that a fact-bearing item can't merge without its dates:

- **Course manifests:** `volatility_class` is required in the file, not only in the database, and V3 also needs `review_by`. This fixes the 6 manifests that lacked them.
- **FAQ answers:** each needs a source edition, last checked, checked by, check by and class. The shared placeholder date goes.
- **Bundled lessons:** each needs the same fields in its JSON.
- **Exam rule lists and links:** already dated in the database. The guard checks that the learner-facing read returns the dates.
- **Wage/job data:** an "as of" release and a check-by date, required from the first row.

## Part 7. Build steps

| Step | What | Size | Status |
|---|---|---|---|
| **FR-1** | Data: a content-check record (append-only: item, version, checked at, checker kind/label/model, method, sources, result) and a public read of the latest check and check-by date per published item. Backfill from what exists (`retrieved_at`, `verified_at`, `sourceCheckedAt`, guides-site reviews) | M | **Built** (migration `20261213080000_content_checks.sql`): `record_content_check` (service role), `get_content_freshness` behind `content.freshness_labels` (OFF), backfilled check-by dates for every published version and one check per official link and licence pathway |
| **FR-2** | Fill the gaps in content: dates and classes for the 37 FAQ answers, the 7 bundled lessons and the 6 manifests; then the CI guard (Part 6) | M | **Built**: 36 FAQ answers and 6 bundled lessons dated (the plan first said 37 and 7: the extra FAQ was a miscount and the 7th lesson file is practice data, not facts); 6 manifests classed, including both CLEP generators; `tool/verify_content_freshness.py` in CI |
| **FR-2b** | First real check of the 24 regulated FAQ answers against the official text; correct the wrong ones in the app and in the database | S | **Built** (2026-12-06): 22 corrected, 2 confirmed; next checks due between 2027-03-31 and 2027-12-31 |
| **FR-3** | Learner labels: one shared widget showing the current/overdue/could-not-confirm states and a details sheet, on goal page, lesson footer, FAQ, official-link card and exam rules card. Update the UI rules in `docs/ui/` in the same PR | M | **Built** (2026-12-07), switch still off: `lib/widgets/content/freshness_label.dart` on the goal page's curriculum version card, the reviewed issuer source card, the licence preparation checklist, a reviewed exam reference list and built-in FAQ answers; rules in `docs/ui/visual/freshness-labels.md`. **Not on the lesson footer yet:** the 6 bundled lessons have no recorded check, so the line would only say "not checked"; add it with their first check |
| **FR-4** | Review list: add the reasons `link_broken` and `learner_report` and the result states; a monthly link check; extend the source check to exam rules | S–M | **Built** (migration `20261213110000_content_review_list.sql`): the owner's review list now holds official links, licence pathways and exam rule lists as well as course versions, with the new reasons, a report count (used by FR-5) and the latest check's result; recording a check resolves an item, and *could not confirm* keeps it on the list. The daily job also raises links, pathways and exam rule lists past their check-by date (`raise_due_content_review_items`). Monthly `tool/check_official_links.py` (`.github/workflows/official-link-check.yml`) raises `link_broken` only for links clearly gone twice in a row (404/410, no such host, refused, bad certificate); sites that only refuse scripts are listed as unsure. For exam rules this is the source check: no publisher offers a release feed like OpenStax, so their check-by date and link are what is watched (production has no published exam rule list yet) |
| **FR-5** | "This looks out of date" for guests and signed-in learners (Part 5) | M | **Built** (migration `20261213120000_content_freshness_reports.sql`), switch `content.freshness_reports` off: `report_content_out_of_date` for visitors, guests and signed-in learners; a button in the freshness details sheet (so it also needs the labels switch). Visitors and guests send a reason only; signed-in learners may add a 500-character note and an https link, which only staff see. Limits: 10 a day per account, 50 a day in total from visitors with no session (no IP address or device id is stored); the same account reporting the same item within a day counts once. Reports land on the review list as one `learner_report` item per item with a count, and the owner screen shows the latest reasons and notes. A reporter's account deletion deletes their reports. Built-in FAQ answers can be reported (`seed_faq`). The lesson footer still waits for the lessons' first check |
| **FR-6** | Report-back to whoever reported (Part 4, step 6) | S | **Built** (migration `20261213200000_content_report_back.sql`, behind `content.freshness_reports`): `report_content_out_of_date` now returns the report's id, which the app keeps on the device; `get_my_content_reports` answers guests and signed-in learners by account and visitors by those ids (visitor reports only). The answer is the latest recorded check made after the report (confirmed, changed, could not confirm, with when and who), else staff resolving or dismissing the review item, else waiting. Learners see it once as a snackbar on the next app open, in Settings → Things you reported, and in the item's details sheet. Notes, links and staff notes are never returned. Built-in FAQ answers have no recorded checks, so their reporters hear back when staff resolve or dismiss the item |

**Feature controls (FLAG-010):** `content.freshness_labels` covers FR-3. It is read-only, has no cost and is low risk, so it can be turned on once its release evidence is in. `content.freshness_reports` covers FR-5. It writes from guests, so it defaults **OFF** until the review list handles it. With the labels switch off, learners see today's screens, and the dates are still recorded. **Both switches ON since 2026-12-07** (owner: "Turn both on"; migration `20261213180000_activate_content_freshness.sql`, one audit row each). Turning either off again goes through the admin feature controls and keeps every check and report.

**Verification:** walk each label as a guest and signed in, in the real build, including an item pushed past its check-by date on a local stack. Confirm an overdue item is still readable with its note. Confirm a guest report lands on the review list.

**Fixed 2026-12-08:** a read rule from 2026-10 hid a licence pathway once its source check was more than 180 days old, and a later recorded check never reset that date. Migration `20261213240000` removes that rule, so an overdue pathway stays visible with its note. Nothing had been hidden yet: the first would have gone on 2027-04-10. Publishing a new revision still needs a source check from the last 180 days.

## Part 8. Risks

| Risk | Answer |
|---|---|
| Labels everywhere become noise | One quiet line, only on items that state facts; details on tap; nothing on Learn |
| "Checked by an AI" lowers trust | Being honest about who checked builds more trust than hiding it. A person's check is labelled as such when it happens, and the guides site already does this |
| "Checked" read as a guarantee | The details say what it was checked *against*, and the overdue and could-not-confirm states always point to the official source |
| A slow review list leaves many items overdue | They stay readable (decision 2). The owner list sorts regulated items first |
| Guest reports used as spam | Reasons only, no text, a daily limit, and repeated reports count as one item |

