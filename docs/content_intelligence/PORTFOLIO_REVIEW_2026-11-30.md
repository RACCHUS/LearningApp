# Portfolio review 2026-11-30 (ingestion plan v1.2, IN-9)

Decided by Claude (AI agent) under the owner's delegation ("It's all your calls", 2026-11-24). First portfolio review under plan §17. Next review: **2026-12-31** (run early on 2026-12-08: [PORTFOLIO_REVIEW_2026-12-08.md](PORTFOLIO_REVIEW_2026-12-08.md)) (monthly for active work; demand evidence quarterly, next 2027-02-28). No recurring job is created; the review is run by hand.

## 1. Inputs

- **Demand evidence** (`python tool/verify_research.py --report`): no opportunity has 70% of its priority weight known, so **no priority score is usable for allocation**. Demand itself is unmeasured or limited for every item; CLEP per-exam volumes are not published. Decisions below therefore rest on unmet need, reuse, capacity, quality and rights, which §14 IN-9 allows, never on an invented rank.
- **Pilot evidence** ([report](PILOT_EVIDENCE_REPORT_2026-11-30.md)): production has no learner activity yet (0 progress rows, 0 consenting accounts). Feasibility is shown by walk-throughs and the gates; there is no outcome evidence for or against any slice.
- **Capacity**: one owner, AI building and reviewing, zero spend (D-16). Each new readiness-contributing objective costs about 6 held-out items plus an independent AI review; a new target costs a review cycle of one to two working sessions.
- **Quality**: every published slice passed its tier's gates. Lesson prose of the CLEP and Excel courses is AI-written and now labelled "AI-written" in coverage views (not "Reviewed"); CLEP Psychology's prose also passed an independent AI factual review and re-review (#420).

## 2. Decisions

| Item | State after this review | Decision | Reason |
|---|---|---|---|
| College Algebra 1e ch. 1 (R9) | Published, readiness full (36 checks) | **Keep** | Faithful route of the pilot comparison; nothing open |
| Prealgebra 1e ch. 6 (R9) | Published, readiness full (30 checks) | **Keep** | Underserved-lane numeracy slice; nothing open |
| Excel fundamentals (EXCEL-PILOT-5) | Published, readiness full (6 checks), performance task | **Keep** | Second task family (software skill); V2 review due 2027-08-24 |
| CLEP College Algebra (2026-R2) | Published with 120 AI-reviewed checks: readiness shown | **Promote, then improve** | Now readiness-contributing (§8.5). Next: practice depth (3 graded + 2 formative items per objective against D-14's 10) and worked-example blocks (the coverage view's Example gap) |
| CLEP Introductory Psychology (2026) | Published as study material; readiness hidden | **Promote, then improve (next package)** | First non-math conceptual exam (T2). Next: 150 conceptual held-out checks (6 × 25 objectives) with an independent AI review, which turns its readiness on |
| Security+, BS Computer Science, Software Engineer manifests | Not ingested | **Defer** (`high_maintenance`) | Fast-changing credentials and broad programmes; revisit once two CLEP targets show learner use |
| Adult literacy foundations | Not ingested | **Defer** (`no_reliable_source`) | Only source is unlicensed and reference-only; environmental-sign vocabulary needs a safety review. Kept visible in `data/research/opportunities/adult-literacy-foundations.yaml` so the underserved need is not dropped |
| GED, English language learning, trades, healthcare | Research only | **No action** | No source or demand evidence yet; healthcare and licensing stay T3 (link or teaching-only until a person reviews) |

Order of the next work: **(1)** CLEP Psychology held-out checks, **(2)** CLEP College Algebra practice depth and worked examples, **(3)** the next portfolio review.

## 3. Sources and adapters

No new adapter is needed: every chosen next step uses original items on already-registered sources. The `openstax-archive` adapter (slice 6) stays the only importer. LibreTexts, Open Textbook Library and MIT OpenCourseWare remain **discover-only** in `data/research/sources/` until a selected opportunity needs them and their rights are verified. OpenStax `ai_transform` stays withdrawn (#443): no OpenStax text is given to an AI to produce content.

## 4. Maintenance and refresh

| What | When | How |
|---|---|---|
| Excel lesson (V2) | Review by 2027-08-24 | `/admin/freshness` |
| OpenStax pinned archive versions | Each quarterly review | Re-check `license.url` and version; a change opens a change proposal, never an automatic publish |
| College Board outlines (retrieved 2026-11-08) | Each quarterly review | Compare domain weights; a change opens a new target version |
| Learner signals and item statistics | Each monthly review | `/admin/learner-signals` and item statistics; flagged items open revision work (§16.4) |

## 5. Scaling decision (§16.3 criteria)

No unresolved critical rights, security, scoring or accuracy issue is known; coverage is coherent with honest gaps; the free tier is sufficient. But there is **no evidence yet that learners complete the learning**, because there are no learners. So the decision is to **extend bounded pilots only** (one target at a time, above), with **no mass ingestion** and no efficacy claims.
