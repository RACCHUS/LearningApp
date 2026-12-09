# Portfolio review 2026-12-08 (ingestion plan v1.2, §17)

Decided by Claude (AI agent) under the owner's delegation ("It's all your calls", 2026-11-24). This is the second monthly portfolio review. It was run early, on the owner's request, instead of on 2026-12-31. The previous review is [PORTFOLIO_REVIEW_2026-11-30.md](PORTFOLIO_REVIEW_2026-11-30.md). Next review: **2027-01-08** (monthly for active work). Demand evidence stays quarterly, next **2027-02-28**. No recurring job is created; the review is run by hand.

## 1. Inputs

All production figures were read on 2026-12-08 with read-only queries, as a visitor would see them where a function applies.

- **Demand evidence** (`python tool/verify_research.py --report`): unchanged since the last review. No opportunity has 70% of its priority weight known, so **no priority score is usable for allocation**. As before, decisions rest on unmet need, reuse, capacity, quality and rights, never on an invented rank.
- **Learner evidence:** production has almost no learner activity.
  - 4 registered accounts.
  - 7 progress rows, 0 assessment attempts and 1 software-task attempt.
  - 0 analytics consents, and no account has been allowed to opt in yet.
  - The lesson comparison (`percent-summary-first`) is not started. Its switch is on, but it runs once, for 180 days at most. Starting it before anyone can take part would spend that window with nobody in it. The owner starts it on `/admin/analytics` once family members are allowed to opt in and have opted in.
  - There is still no outcome evidence for or against any slice.
- **Learner reports:** 0 content-freshness reports and 0 moderation reports.
- **Freshness** (`private.content_checks`, latest check per item): nothing is overdue. The earliest review dates are 2027-04-12 for the license pathways and the official links, and 2027-06-08 for the readiness checklists and the College Scorecard release.
- **Coverage** (`get_target_readiness_coverage` and `get_coverage_matrix`): every published course whose readiness can be shown has full coverage, with AI-reviewed held-out checks. Per objective:

| Course (published version) | Objectives | Graded practice | Worked examples | Held-out checks |
|---|---|---|---|---|
| CLEP College Algebra (2026-R5) | 20 | 5 each | 1 each | 6–10 |
| CLEP Introductory Psychology (2026-R6) | 25 | 4–8 | 1 each | 6+ |
| College Algebra 1e ch. 1 (OPENSTAX-EBC5BEB-R9) | 6 | 10 | 6+ | 6+ |
| Prealgebra 1e ch. 6 (OPENSTAX-EB2E29D-R9) | 5 | 10–15 | 7+ | 6+ |
| Excel fundamentals (EXCEL-PILOT-8) | 1 | 10 | 0 | 15 |
| Word fundamentals (WORD-PILOT-3) | 1 | 10 | 0 | 12 |
| PowerPoint fundamentals (POWERPOINT-PILOT-1) | 1 | 10 | 0 | 12 |
| Google Sheets fundamentals (SHEETS-PILOT-1) | 1 | 12 | 0 | 16 |

  The other 18 published targets (careers, certifications, exams, programmes) carry no objectives of their own, so their readiness stays hidden, as designed.
- **Capacity:** one owner, with AI building and reviewing, at zero spend (D-16). The costs are unchanged: each readiness objective needs about 6 held-out items plus an independent AI review, and each new practice item needs the same review.

## 2. What changed since 2026-11-30

- **CLEP College Algebra:**
  - Every check is linked to its concept (#514).
  - All 60 concepts are now covered (#517).
  - The "Applied Problem" sections now count as worked examples (`private.is_example_block`, migration `20261208020000`). Last review's "Example gap" is closed: each objective has one example.
- **CLEP Introductory Psychology:**
  - 150 held-out checks (2026-R2).
  - 62 section citations corrected (2026-R3).
  - Titles fixed (later versions).
- **Three new software courses** (software learning plan Phase 3): Word, PowerPoint and Google Sheets. Each has a self-checked performance task and full readiness.
- **Next steps after studying** (outside this plan, recorded here because it adds maintained facts): readiness checklists, the *Getting the job* lesson, the résumé builder, College Scorecard schools and programmes, and the paying-for-school and training directory. All of it is live since 2026-12-08, with review dates in `private.content_checks`.

## 3. Decisions

| Item | State after this review | Decision | Reason |
|---|---|---|---|
| CLEP College Algebra (2026-R5) | Readiness full; 5 graded practice items per objective | **Improve (next package)** | D-14 asks for 10 graded practice items per objective, and the gap is 5 per objective (100 items). Next: 100 original graded practice items, verified by `tool/verify_practice_items.py` and an independent AI review, published as a new version |
| CLEP Introductory Psychology (2026-R6) | Readiness full; 4–8 graded practice items per objective | **Improve (after Algebra)** | Bring every objective to 10 graded practice items under the same review. Conceptual items use the verifier's conceptual mode |
| College Algebra 1e ch. 1 (R9), Prealgebra 1e ch. 6 (R9) | Readiness full, practice at or above 10 | **Keep** | Nothing open |
| Excel fundamentals (EXCEL-PILOT-8) | Readiness full, performance task | **Keep** | V2 review due 2027-08-24 |
| Word, PowerPoint, Google Sheets (PILOT versions) | Published, readiness full, performance tasks | **Keep**; research records move from `create` to `improve` | They are built, so `create` was stale. The coverage view shows no worked-example block, because the step-by-step performance task plays that part. Add a worked example only if learner reports or item statistics show the need |
| Security+, BS Computer Science, Software Engineer manifests | Not ingested | **Defer** (`high_maintenance`) | Unchanged. Revisit once two CLEP targets show learner use, and there is still none |
| Adult literacy foundations | Not ingested | **Defer** (`no_reliable_source`) | Unchanged. It stays visible in `data/research/opportunities/adult-literacy-foundations.yaml` |
| GED, English language learning, trades, healthcare | Research only | **No action** | Still no source or demand evidence. Healthcare and licensing stay T3 |

Order of the next work:
1. CLEP College Algebra practice depth (5 → 10 per objective). **Built 2026-12-08 as version `2026-R6`.** It adds 100 original practice questions, 5 per objective, in `content/practice/clep_college_algebra.yaml`. They passed an independent AI review in three passes: the first approved 86 and rejected 14 as too close to existing items; the second approved all 14 replacements; the third approved the LaTeX rewrite of the explanations. The evidence is in `content/practice/reviews/2026-12-08/clep_college_algebra/`. `tool/generate_clep_algebra_course.py` copies approved items into each lesson's questions. **Published 2026-12-09** with *Controlled curriculum ingestion* from main at `dd5865c6` (RACCHUS/LearningApp#596): dry run 48236961620, publish run 48237103330 with the held-out file, and `2026-R5` retired. Read-only checks in production:
   - every one of the 20 objectives has 10 graded practice items and 6–10 held-out checks;
   - the version's 140 lesson questions match the committed manifest, with the same text, keys and option counts (hash `aad17172…`).
2. CLEP Introductory Psychology practice depth (to 10 per objective). **Built 2026-12-09 as version `2026-R7`.** It adds 105 original conceptual practice questions, 2–6 per objective as needed, in `content/practice/clep_introductory_psychology.yaml`. Each carries a `key_rationale` and cites the OpenStax 1e section it aligns with. The review was an independent AI review in two passes:
   - the first pass answered all 105 blind, matched every key and approved them all, with notes;
   - after the notes, 10 items were revised and key positions reshuffled, and the second pass reviewed those 10 and checked that the shuffle moved no key.

   The evidence is in `content/practice/reviews/2026-12-09/clep_introductory_psychology/`. `tool/generate_clep_psychology_course.py` copies approved items into each lesson's questions after the two formative ones. `tool/verify_practice_items.py` now also checks conceptual items for 8-word runs shared with held-out checks and for the key being the longest option in more than 40% of items.

   **Published 2026-12-09** with *Controlled curriculum ingestion* from main at `be046300` (RACCHUS/LearningApp#598): dry run 48245132354, then publish run 48245269872 with the held-out file, retiring `2026-R6`. Read-only checks in production:
   - `2026-R7` is the only published version;
   - every one of the 25 objectives has 10 graded practice items and 6 held-out checks;
   - the version's 155 lesson questions match the committed manifest, with the same text, keys and option counts (hash `522eb642…`).
3. The next portfolio review on 2027-01-08.

## 4. Sources and adapters

No change. Both chosen next steps use original items on already-registered sources. The `openstax-archive` adapter remains the only importer. LibreTexts, Open Textbook Library and MIT OpenCourseWare stay **discover-only**. OpenStax `ai_transform` stays withdrawn (#443).

The new next-steps data uses public-domain federal sources and does not go through this plan's importer:
- College Scorecard, imported through `tool/catalog_scorecard.py` with pinned SHA-256 checksums;
- the federal and Florida aid and training pages, published from `content/pathways/pathway_directory.json`.

## 5. Maintenance and refresh

| What | When | How |
|---|---|---|
| Excel lesson (V2) | Review by 2027-08-24 | `/admin/freshness` |
| License pathways and official links | Review by 2027-04-12 | `/admin/freshness` (latest AI checks in `private.content_checks`) |
| Readiness checklists | Review by 2027-06-08 | A new revision of `content/checklists/readiness_checklists.json` via a migration |
| Paying-for-school and training directory | Review by 2027-06-30 | A new revision of `content/pathways/pathway_directory.json` via a migration |
| College Scorecard release | Check for a newer release by 2027-06-08 | `catalog-scorecard-import.yml`. The official host refuses GitHub's runners, so stage the official files on a draft release (`staged_release`) |
| OpenStax pinned archive versions, College Board outlines | Each quarterly review (next 2027-02-28) | Unchanged from the last review: a change opens a change proposal or a new target version, never an automatic publish |
| Learner signals and item statistics | Each monthly review | `/admin/learner-signals` and item statistics. Empty while there are no learners |

## 6. Scaling decision (§16.3 criteria)

Unchanged. No unresolved critical rights, security, scoring or accuracy issue is known, and the free tier is sufficient. But there is still **no evidence that learners complete the learning**. So: **extend bounded pilots only** (the two practice-depth packages above), with **no mass ingestion** and no efficacy claims.
