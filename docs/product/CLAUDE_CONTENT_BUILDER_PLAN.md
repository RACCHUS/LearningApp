# Claude content builder: plan v0.1

Status: **draft plan, 2026-12-11. Nothing built.** The owner's open choices are in §9.

Pilot: **CLEP College Mathematics** (`clep-college-mathematics`), chosen 2026-12-11.

Background:
- `docs/product/AI_CONTENT_GENERATION_REVIEW.md`: why our current prompts can't build courses.
- `docs/engineering/CLAUDE_API_GUIDE.md`: how to use the API.

## 1. Goal

Have the Claude API build reusable content for the app, whole courses and fields included. The material before and after each lesson, links, mapping and simulations are part of it. The quality bar is the one the hand-built CLEP courses already meet.

Content is **generated once and kept**. Later runs only fix or extend what needs it.

## 2. Principles

1. **The owner runs it; learners don't.** Shared content only comes from builds the owner starts. Learners' free-AI lessons stay private.
2. **One content format.** Output goes into `content/schema/curriculum_manifest.schema.json` and the existing practice, held-out, Bridge and resource files. No new parallel format.
3. **The same checks as hand-built content.**
   - The existing Python checkers run unchanged.
   - A blind review by a separate model.
   - SymPy for math.
   - Separate held-out checks.
   - Link checks.
   - `review_by` dates.
4. **Generate once, fix only what fails** (§5).
5. **Everything lands as a PR.** Nothing goes live without CI and the owner's approval, then the normal guarded deploy.
6. **Spending is capped before Anthropic's limits.** There is a builder budget separate from the learners' $80 free-AI ceiling.

## 3. Where it runs (owner choice, §9.1)

**Recommended:** a GitHub Actions workflow started by hand (`workflow_dispatch`), in a protected environment that the owner approves in chat, as for production runs today.
- It uses a **separate Console workspace, "LearningApp builder", with its own key and its own spend limit** (for example $10 a month). Anthropic then enforces the builder budget, apart from free AI's $80.
- The owner sets the key once with `gh secret set ANTHROPIC_BUILDER_KEY`, which reads it hidden from the terminal. I write the steps; the owner never pastes it into chat.
- Each run ends by opening a PR with the generated files. CI checks it like any content change.
- Batches take minutes to hours, so the workflow submits the batch, saves its id, and a second run (or a scheduled poll) collects the results.

**Alternatives:**
- An admin-only Edge Function using the existing key. It shares the $80 workspace limit and is harder to turn into a PR.
- A local script. It needs the key on this computer, which the owner doesn't want.

## 4. Pipeline

Each stage writes files under `content/builds/<slug>/`. Each records a **fingerprint**, the hash of its inputs, prompt pack version and model, and is skipped when the fingerprint hasn't changed.

| Stage | Model and effort | In | Out | Checks |
|---|---|---|---|---|
| 1. Blueprint | Opus 5.5, `medium`, web fetch of the official outline | Official outline URL(s) | `blueprint.yaml`: domains, weights summing to 1, objectives with citations | Weights sum; every objective cites the official page; **owner approves before stage 2** |
| 2. Concept map | Sonnet 5.5, `medium` | Blueprint + all existing concept slugs (from `content/*.yaml`) | `concept_map.yaml`: reused slugs, proposed new concepts, prerequisites | Every reused slug exists; no cycles; every objective has at least 1 concept; new concepts flagged for review |
| 3. Lessons | Sonnet 5.5, `low` (failures retried at `high`), Batch, cached prefix | Blueprint, concept map, source excerpts (fact codes) | Lessons in the 10-element pattern + worked example + summary | Manifest schema, fact codes valid, reading level, length |
| 4. Practice and held-out items | Sonnet 5.5 writes; Haiku 5.5 or Opus 5.5 answers blind | Lessons, concepts | `content/practice/<slug>.yaml`, `content/held_out/<slug>.yaml` (written in a separate run) | `verify_practice_items.py`, `verify_held_out_items.py`, SymPy, blind answers agree, no reuse across practice and held-out |
| 5. Before and after | Sonnet 5.5, `low` | Concept map, lessons | Prerequisite checks for `needs_first`, Bridge drafts for missing prerequisites, diagnostic sample, flashcards, "put it to use" task, next-step links by slug | Bridge rules (`content/bridges/README.md`), templates only for Bridge checks, slugs exist |
| 6. Links | Sonnet 5.5 with web search (`allowed_domains` = approved publishers) and web fetch | Objectives with fewer than 1 good resource | `data/external_resources/*.yaml` and `data/resource_maps/*` with `review_status: pending` | `verify_external_resources.py`, `check_external_links.py`, owner or AI review |
| 7. Simulations | Sonnet 5.5, `low` | Template schema (§6) + objectives | Scenario files for built templates | Per-template validator + SymPy |
| 8. Assemble | none (a script) | All of the above | `content/<slug>.yaml` via a generator script like `tool/generate_clep_*_course.py` | Full CI, then the PR |

Every generated item carries the provenance fields from the API guide §9.

## 5. Generate once, fix only what needs it

- **Ledger.** `content/builds/<slug>/ledger.json` lists each stage's fingerprint and each item's id, version, model, pack, date and review state.
- **Rerun.** A stage reruns only if its fingerprint changed. For example, if the College Board changes one objective, only that objective's lessons and items are rebuilt.
- **Fix queue.** An item enters the queue when:
  - it fails a checker;
  - the blind review disagrees with its key;
  - a learner reports it (`content.freshness_reports`);
  - its `review_by` date passes;
  - learner data shows it is far too easy or too hard (first-answer log, once there are enough answers).
- **Fix run.** One batch request per queued item gets the item and its specific problem, and returns a revised item with `version + 1`. The old version is kept in history.
- **Cost.** Fixes run in batches with the cached prefix, so a typical fix run costs cents.
- **Prompt or model upgrades.** First run the evaluation set (§7). Regenerate only the item kinds whose scores improve, and only after the owner agrees.

## 6. Simulations

The framework rule stands (`docs/product/simulation/SIMULATION_VIRTUAL_LEARNING_FRAMEWORK.md`): **the AI writes scenarios and data for simulation templates that we build and review, never code.**

- Each template is a native Flutter widget (tier T0), with a JSON schema for its scenarios and a validator.
- Learners only see templates when `learning.simulations` and the build flag are on.
- A simulation is learning evidence like any other item. It never creates its own mastery score.

Templates for College Mathematics, in order of value:

| Template | Learner does | Scenario data from Claude | Checked by |
|---|---|---|---|
| Loan and savings | Change the rate, term and payment; watch interest and balance | Story, starting values, 3–5 guided questions with exact answers | SymPy recomputes every answer |
| Probability lab | Roll dice, flip coins, draw cards many times; compare with theory | Experiment, number of trials, questions on expected vs observed | Exact probabilities from SymPy |
| Venn sets | Drag items into regions | Universe, sets, questions on unions, intersections and complements | Set operations recomputed |
| Truth tables | Fill in or build a table | Statements and connectives, questions on validity | Truth table recomputed |
| Data explorer | Move points; see mean, median and spread change | A small data set and questions | Statistics recomputed |

The first template (loan and savings) is its own PR: widget, schema, validator and tests. Scenario generation follows once it is merged.

## 7. Evaluation set (built before the pilot)

- **What it is:** 20 topics, of 4 kinds: math (checkable), conceptual (psychology-like), software (Excel-like) and a career. Each topic has the expected objectives and a few known-good items.
- **Scores:**
  - share of items passing the checkers;
  - blind-answer agreement;
  - share of lessons citing valid fact codes;
  - average fixes needed per item;
  - cost per accepted item.
- **When to use it:** run it in a batch before changing a prompt pack, model or effort, and record the scores next to the pack. Expected cost: a few dollars per full run.

## 8. Phases (one PR each, one GitHub check at a time)

| Phase | What | Rough API cost |
|---|---|---|
| P0 | This plan, the API guide, the content review, the spend-error fix (this PR) | $0 |
| P1 | Provenance stored on saved AI lessons; prompt pack format; evaluation set and runner; builder workflow skeleton (no calls until the key is set) | about $3 for the first evaluation run |
| P2 | College Mathematics stages 1–2 (blueprint and concept map) for owner review | under $1 |
| P3 | Stages 3–5 and 8: lessons, items, before and after; the course behind its switch | about $4–6 with review and one fix round (Batch prices) |
| P4 | Stage 6, link proposals for College Mathematics | about $1 |
| P5 | Loan and savings simulation template; then its scenarios | under $1 |
| P6 | Free AI: prompt packs on the server, structured outputs, optional `concept_slug` mapping | $0 to build |

These costs are estimates from list prices. Real costs will be recorded in the ledger and compared.

## 9. Owner decisions

1. **Where the builder runs.** Recommended: GitHub Actions with a separate "LearningApp builder" workspace, key and spend limit (§3).
2. **Builder budget.** Recommended: $10 a month on the builder workspace, inside the $100 Max credit. That leaves the learners' $80 untouched and $10 spare.
3. **Shared content only from owner-run builds** (recommended), not from learners' requests.
4. **Gemini output stays private** (recommended).
5. **Blueprint approval.** The owner (or an AI review the owner accepts) approves the College Mathematics blueprint before lessons are written.
6. **When the course goes live.** Its switch stays off until the owner says yes, as with every course so far.
