# Claude content builder: plan v0.2

Status: **plan, 2026-12-11. P1a live 2026-12-11 (#642, switches OFF); P1b built 2026-12-11; nothing sent to Claude yet.**

v0.2 has the owner's answers:
- one shared budget, no separate builder cap;
- a switch for every Claude use, off by default;
- the method we use today always stays available.

The decisions still open are in §9.

Pilot: **CLEP College Mathematics** (`clep-college-mathematics`), chosen 2026-12-11.

Background:
- `docs/product/AI_CONTENT_GENERATION_REVIEW.md`: why our current prompts can't build courses.
- `docs/engineering/CLAUDE_API_GUIDE.md`: how to use the API.
- `docs/content_intelligence/CONTENT_BUILDER_ISSUES.md`: known problems and their fixes. Read it before changing a pack or a checker, or before building a course. Every engine change adds an entry.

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
6. **One budget, recorded in one ledger.**
   - Builder spend and learner free-AI spend share the app ceiling (`cycle_ceiling_micros`, $80 now, and the owner may raise it to $100) and the Max credit.
   - With auto-reload off, the credit is the hard stop.
   - Every use is tagged, so `ai_claude_admin_summary()` shows spend per use.
7. **Every Claude use has its own switch, off by default; the method we use today always stays** (§3A).

## 3. Where it runs

**A GitHub Actions workflow, started by hand** (`workflow_dispatch`), in the existing approval-gated `supabase-production-deployment` environment. The owner approves each run in chat, as for production runs today.

The workflow never holds the Anthropic key. It calls a new **admin-only Edge Function, `claude-builder`**, which already has `ANTHROPIC_API_KEY`. **The owner never pastes the key again.**
- **Who can call it:** only callers with the service-role key, which GitHub Actions already has as a secret. It refuses everyone else.
- **What it does:** `submit`, `status`, `results`, `cancel` for one Message Batch. Each call is short, well inside the Edge Function time limit. Results are streamed through.
- **Before submitting, it checks:**
  - the master switch and the builder switch (§3A);
  - an allowlist of models;
  - a `max_tokens` cap;
  - a request-count cap.
- **Spend:** it reserves the batch's worst-case cost in the same ledger as free AI.
  - Batch reservations live up to 25 hours, not the 15 minutes used for free-AI calls.
  - `results` settles the real usage. Errored, cancelled and expired requests are released, because Anthropic doesn't bill them.
- **Output:** the workflow writes the results into `content/builds/<slug>/` and opens a PR. CI checks it like any content change.

### Built in P1a (2026-12-11)

- **Migration `20261213580000`:**
  - the switches `ai.claude` and `ai.claude_content_builder`, both OFF and ready for owner activation;
  - free AI now needs `ai.claude` too;
  - `private.ai_claude_use_spend` (spend per use);
  - `private.ai_claude_batches`;
  - service-role-only functions `ai_claude_builder_state`, `_reserve`, `_submitted`, `_release`, `_batch`, `_settle`;
  - `ai_claude_admin_summary` shows the switches, spend per use and open batches.
- **Edge Function `supabase/functions/claude-builder/`:** `builder.ts` (logic, tested in `builder_test.ts` without network) and `index.ts`.
- **Tests:** `supabase/tests/claude_builder_test.sql`; `managed_ai_claude_test.sql` covers the master switch.
- **Limits per batch:**
  - Sonnet, Haiku or Opus 5.5;
  - up to 1,000 requests;
  - up to 32,000 output and about 100,000 prompt tokens per request;
  - only `model`, `max_tokens`, `messages`, `system`, `thinking`, `output_config`, `stop_sequences`, `cache_control` and `metadata`. No tools until stage 6 adds a search budget.
- **Worst-case reservation:** batch price (half), with every prompt token priced as a one-hour cache write (twice the input price) and full `max_tokens`. Settlement uses the real usage.
- **If Anthropic does not answer a submit:** the room stays held, because the batch may exist. Check the Console, then call `release` if no batch was created.

Call it with the service-role key: `POST <SUPABASE_URL>/functions/v1/claude-builder` with the service key as both `apikey` and `Authorization: Bearer` (the gateway passes a new-style `sb_secret_` key on through `apikey`, and a legacy service-role JWT through `Authorization`), and a JSON body:
- `{"action":"submit","label":"...","requests":[{"custom_id":"...","params":{...}}]}`
- `{"action":"status"|"results"|"cancel"|"release","batch":"<id>"}`

`results` returns every result and settles the spend once.

## 3A. Switches, and the method that always stays

**Two layers of switches**, all in the existing registry (`site_feature_keys.dart` and the `private.site_feature_controls` seed), checked on the server before any request is built:

1. **Master switch for Claude (new key, for example `ai.claude`).** When it is off, nothing calls Anthropic: not the builder, not free AI, not any tool.
2. **One switch per use**, each off by default.
   - A use runs only when the master switch **and** its own switch are on.
   - Each switch is added in the PR that builds its use, with tests that prove nothing is sent or spent when it is off.
   - Each use's spend is tagged in the ledger, and a per-use cap can be added later if one use gets too costly.

| Use | Switch (proposed) | Planned default | What stays available when it is off (never removed) |
|---|---|---|---|
| Content builder | `ai.claude_content_builder` | Off. On after the owner's yes (P1) | Hand-run Claude Code sessions with the same checkers (how CLEP was built) |
| Free AI for learners | `ai.managed_claude` (exists) | Off | Copy the prompt into any AI chat and paste the reply (manual generation) |
| Freshness re-checks | `ai.claude_freshness_recheck` | Off | The review list (FR-4), checked by hand |
| Sorting learner reports | `ai.claude_report_triage` | Off | The report screens as now |
| Catalog and pathway mapping | `ai.claude_catalog_mapping` | Off | Hand mapping in catalog scripts |
| Reading-level versions | `ai.claude_reading_levels` | Off | The original lesson text |
| Owner digest | `ai.claude_owner_digest` | Off | The analytics screens |
| Explain my mistake (live) | `ai.claude_explain_mistake` | Off | Each item's written explanation (and pre-written ones from the builder) |
| Long-answer feedback | `ai.claude_long_answer_feedback` | Off | The fixed-rule rubric checker |
| Help me figure it out, direct | `ai.claude_figure_it_out` | Off | The copy-to-your-own-AI-chat prompt (FIO-12) |
| Study plans | `ai.claude_study_plan` | Off | Checklists, pathways and next steps |
| Help answers | `ai.claude_help_answers` | Off | Help search as it is now |

**Rules:**
- **The method used today is never hidden or removed because Claude exists.** AGENTS.md's legacy-parity rule applies.
- **When a Claude switch is off,** the screen shows only today's method, with no greyed-out Claude button.
- **When Claude is on but paused** (ceiling, credit or spend limit), the screen says so and offers today's method in the same place, as the free-AI screen already does.
- **What Claude built stays usable when Claude is off.** Generated courses, explanations, reading-level versions and simulation scenarios are saved as normal reviewed content, and keep working with every Claude switch off.
- **For now, only the master switch and the content builder are planned to be on,** after the owner's yes. Everything else stays off.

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
| 8. Assemble | none (a script) | All of the above | `content/<slug>.yaml` via `tool/course_builder.py manifest --course <slug>` | Full CI, then the PR |

Every generated item carries the provenance fields from the API guide §9.

### 4A. Building a course, step by step (since 2026-12-12)

The first course, CLEP College Mathematics, was built with one-off scripts. It is now built with tools that work for any course. Everything course-specific lives in `content/builds/<slug>/course.yaml`: names, file paths, packs, id prefixes, counts, the courses whose concepts it reuses, further-reading books, flashcard backs, the target and the source releases. Read `docs/content_intelligence/CONTENT_BUILDER_ISSUES.md` first. Every engine change adds an entry there.

1. **Blueprint, concept map, lessons** (stages 1–3): `claude_builder.py render`, then send with `claude_builder_batch.py submit <request> --owner-said "<the owner's words>"`. Wait and download with `claude_builder_batch.py wait`, then run `claude_builder.py import`. Each batch needs its own owner yes naming what it is and what it costs. The owner approves each stage file (`*.approved.yaml`).
2. **Item inputs** (stages 4 and 7): `course_builder.py inputs --course <slug>`, then render and send the practice pack. After that, render the checks and exam candidates; their "Already seen" list includes the accepted practice.
3. **Blind review**: `course_builder.py review-packet --course <slug> --out <scratchpad>` writes every unreviewed sound question without its key, plus a reviewer prompt. A Claude Code subagent on a model other than the author's answers it ($0). `course_builder.py review-record` approves agreements and lists every disagreement or flag. The session settles those by hand in `reviews/items.yaml`.
4. **Banks**: `course_builder.py banks --course <slug>`.
5. **Gaps**: `course_builder.py gaps --course <slug>` lists every shortfall in one report. If anything is short, `inputs --topup N` asks for it with spares, and steps 3–5 repeat.
6. **Manifest**: `course_builder.py manifest --course <slug>`, then the full local CI.
7. **Rehearse the production load** on a local stack. Load the `reused_concepts_from` manifests first. Then run apply, held-out, review-ready and publish with retire, and walk the course as a guest and signed in (issues F3).
8. **Production**: run the ingestion workflow's dry run, then publish with `held_out` and `retire_previous`. Both need the owner's yes.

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

### Built in P1b (2026-12-11)

- **Prompt packs** (`content/prompt_packs/`, format in its README):
  - `smoke` v1: one Haiku request, to prove the whole path;
  - `practice_mcq` v1: one practice question in the shape of `content/practice/*.yaml`, with fact codes and a SymPy check for math;
  - `blind_answer` v1: Haiku answers without the key.
- **Tool `tool/claude_builder.py`:**
  - `render` (fingerprints, so nothing is generated twice);
  - `estimate`, `call`, `import` (schema and checks, provenance per output, ledger), `blind`, `score`, `check-packs`;
  - tests in `tool/tests/test_claude_builder.py`;
  - CI checks every pack, and checks that committed request files still match their packs.
- **Workflow `.github/workflows/claude-builder.yml`:**
  - manual, from `main`, by the owner, behind the `supabase-production-deployment` approval;
  - holds no Anthropic key, and sends only request files already on `main`;
  - repository settings stop Actions from opening PRs, so results are kept as a 30-day artifact and imported into a PR with the tool.
- **Builds** (`content/builds/`, README there):
  - `smoke`: 1 request, worst case $0.0003;
  - `eval-v1`: the 20 evaluation topics for `practice_mcq`, worst case about $0.78; the real cost is expected to be well under that.
- **Smoke test run 2026-12-11** (switches on with migration `20261213590000`):
  - one Haiku request, batch `eb332e5c`;
  - ended in about 2 minutes;
  - structured JSON output works inside a batch: the reply was valid against the schema, with `stop_reason: end_turn`;
  - 262 prompt and 45 output tokens; real cost 25 micro-dollars ($0.000025), against 280 reserved;
  - settled in the shared ledger under `content_builder`.
- **Evaluation round 1, 2026-12-11** (owner: "Yes, run it"; batch `5cf229c7`, `practice_mcq` v1 on Sonnet 5.5):
  - all 20 came back in under 5 minutes;
  - real cost $0.0416, about $0.002 a question, against $0.78 reserved;
  - the prompt cache worked: one write, then 19 reads of the 1,822-token rules;
  - adaptive thinking at `low` effort used no thinking tokens;
  - on reading, every question and answer key was correct;
  - 16 passed the checks as they were. The other 4 had one misconception note per option, with a blank in the correct answer's slot. The import tool now repairs exactly that shape and records the repair, so all 20 are accepted;
  - the next pack version should ask for "one note for each wrong option, never one for the correct option";
  - the blind answers (`blind_answer-v1-1.json`, Haiku, worst case $0.02) are rendered and wait to be sent.
- **P2 started 2026-12-11** (owner: "Yes, start P2"):
  - **Stage 1 pack:** `clep_blueprint` v1. Opus 5.5 at `medium`, one request per official domain.
  - **Inputs:** `content/builds/clep-college-mathematics/inputs/`. The seven domains with the College Board's own topic lines (F codes) and exam-wide facts (C codes), copied from the official page on 2026-12-11. The weights add up to 100%.
  - **Checks:**
    - the domain name is unchanged;
    - 3 to 10 objectives;
    - every objective names outline lines that were given;
    - every topic line is covered by at least one objective;
    - no two objectives share a title.
  - **Worst case:** $0.84 for the 7 requests.
  - **Why the outline is copied in, not fetched:** the plan had stage 1 fetch the outline from the web. The builder sends no tools, and copied lines can be checked one by one, so the outline is copied into the inputs instead. The concept-map pack (stage 2) is written after the owner approves the blueprint, against the real objectives.
- **P2 stage 1 result, 2026-12-12** (owner: "Yes, send both"):
  - batch `8f733bff` returned 7 of 7 domains accepted, 48 objectives, with every official line covered, for $0.10;
  - the blind answers on the evaluation set agreed with the key 20 of 20 times ($0.0013), so evaluation round 1 cost $0.043 in total;
  - the owner approved the blueprint with four edits ("Approve with changes"): `content/builds/clep-college-mathematics/blueprint.approved.yaml`, now 49 objectives;
  - the official sample questions also include typed numeric answers and true-or-false tables, which stage 4 must cover.
- **P2 stage 2 built:**
  - pack: `concept_map` v1, Sonnet 5.5 at `medium`;
  - one request for the whole course, so a concept shared by two domains is defined once;
  - it reuses the 83 concepts of the app's math and money courses where they are the same idea, and gives new concepts the `math-` prefix;
  - the `concept_map` check covers: objective codes match the blueprint in order, every slug is known, new slugs are new and used, and prerequisites are known and never loop;
  - rendered: 1 request, worst case $0.20.
- **P2 stage 2 result, 2026-12-12** (owner: "Yes, send it"):
  - batch `51dc7aa1` was accepted with every check passing, for $0.17: 144 new concepts and 28 reused;
  - the reply used 30,474 of its 32,000 output tokens, so any re-run must split the course or raise the cap;
  - the owner approved it with edits ("Approve with changes"): `concept_map.approved.yaml` has 141 new concepts, the calculator-only concepts are folded into lesson notes, and set union is added as a prerequisite of the addition rule.
- **P3 stage 3 built** (lessons):
  - pack: `clep_lesson` v1, Sonnet 5.5 at `low`, one lesson per objective;
  - each lesson follows the 10-element pattern as `sections` (explanation, worked example, real-world case, comparison table, pitfalls, key idea, summary), plus terms and one or more formative questions per concept, each with a SymPy check where the answer is a number;
  - further reading points to OpenStax *Contemporary Mathematics* (CC BY-NC-SA 4.0, link only: section names only, never its text) and, where it has no section, to *College Algebra 1e*; the citation is added by the assembler, not written by Claude;
  - the `lesson` check confirms that every section kind is there, the table is a real table, terms and questions use the given concepts, every concept has a question, and each question is a sound item (4 distinct options, 3 misconceptions, SymPy, option lengths within 3:1);
  - a pilot of 3 lessons (3.6 standard deviation, 4.6 compound interest, 6.2 conditionals) is rendered, worst case $0.28; all 49 lessons together would be at most $4.54.
- **P3 pilot result, 2026-12-12** (owner: "Yes, send the pilot"):
  - batch `ffa51893` cost $0.065 (worst case $0.28), about 2 cents per lesson;
  - 4.6 and 6.2 were accepted. 3.6 failed one check: one wrong option was three times longer than another;
  - the pilot changed two checks:
    - SymPy now checks an option that is only a number (with `$`, commas or `%`) as the learner sees it, rather than verify's own copy, and allows `round()` for money answers;
    - a new check reads math the way the app does (Pandoc's rule in `markdown_math.dart`) and fails text where words would show as math;
  - review page: `content/builds/clep-college-mathematics/lessons_pilot.md`;
  - rendered and not sent: the other 46 lessons plus the 3.6 retry, 47 requests, worst case $4.36;
  - the same math check, run over the existing CLEP College Algebra course, found two options written as `$Any real number k \neq 16$`, which show without spaces. That fix is a follow-up.
- **P3 lessons result, 2026-12-12** (owner: "Yes, send all 47"):
  - batch `0ee1ef3f` cost $0.98 (worst case $4.36); all 49 lessons together cost $1.05;
  - the first import accepted 33 of 47; after the check fixes below, 44 of 49;
  - **five AI reviews** (Claude Code subagents) then re-solved every worked example and question, and found errors the checks had passed. Four answer keys were wrong (1.8, 5.7, 7.3, 7.7), two questions had two correct options (2.3, 2.5), seven lessons gave wrong TI-30XS keys, and many wrong-answer notes named the wrong mistake;
  - in 2.3 the model had padded its own SymPy option (6/45 + 1/100) so its check would pass. This is why checks now read the options **as the learner sees them**, and why an AI review that re-solves the math is a required step after every content batch;
  - check changes:
    - number-only options, simple fractions and `x = n` are read as shown; two options showing the same number fail;
    - a rounded key passes if it equals the answer at the places shown, and no other option rounds to it;
    - `abs`, `gcd` and `lcm` are allowed in SymPy checks;
    - option lengths are compared as seen (LaTeX removed), and only a gap of 16 or more characters counts;
    - new checks catch a blank misconception, an option ending in `...`, a bare `|` inside math in a table row, and leftover drafting ("wait,");
  - **hand corrections**: `content/builds/clep-college-mathematics/corrections/clep_lesson.yaml` holds 101 exact edits, each with its reason and finder:
    - `import` applies them after parsing and before the checks; the output file keeps Claude's text as `raw_output`;
    - each correction names its batch, so a regenerated lesson never receives it;
    - a test checks that the corrections reproduce every saved lesson;
  - all 49 lessons pass. Review page: `content/builds/clep-college-mathematics/lessons.md`.
- **Stage 8, first version (assembled 2026-12-12 after the owner's "Approve, assemble it"):** `tool/generate_clep_mathematics_course.py` writes `content/clep_college_mathematics.yaml` (version 2026-R1) from the approved blueprint and concept map and the accepted lessons; `--check` fails when it is out of date, and `tool/tests/test_generate_clep_mathematics_course.py` checks it.
  - 7 topic areas, 49 objectives, 49 lessons, 248 formative questions, 169 concepts. The 141 new concepts are declared in full. The 28 reused ones name `canonical_concept` with their published words, so loading links to them and changes nothing;
  - Claude put the answer first in 73% of questions. The generator spreads the answers over the four positions, with ties settled by a hash of the question id so the result stays the same between runs. A question whose explanation names a position ("the second option is the converse") keeps its order;
  - each lesson ends with a "Further reading" block that links to its OpenStax sections. Contemporary Mathematics is registered in `data/content_sources.json` for link and reference use;
  - the subject (Mathematics & Statistics) comes from a small migration that sets only `field_id`. It is `20261213620000_clep_mathematics_course_subject.sql`, added after the course was loaded into production on 2026-12-12 (owner: "Yes, load it"; ingestion run 48934471738: 49 public lessons, 248 questions, 141 new concepts), because run earlier it finds no course and does nothing (a manifest cannot name a subject);
  - the local walk (guest and signed in) found money written as math, such as `$\$30$`, showing as "$$30$": the app's math pattern stopped at the `\$`. This also affected 10 places in College Algebra. `markdown_math.dart` now reads `\$` inside math as a dollar sign, as LaTeX does, and the builder's copy of the pattern matches;
  - lessons only. Practice, held-out checks, flashcards and the 60-item practice exam are stages 4–5, and they need further batches, each with its own owner yes. Loading into production also needs its own owner yes.
- **Stages 4, 5 and 7 for College Mathematics (planned 2026-12-12 after the owner's "Yes, plan it"; nothing sent).** Three packs write a set of questions per objective. Each gets the objective, its concepts, a summary of LearningApp's own lesson (key idea, summary, terms) and every question the learner can already see, under "Already seen":
  - `clep_practice` (Sonnet 5.5, `low`) tops each objective up to the 10 graded items that `verify_practice_items.py` needs, plus one spare. That is 291 questions in 49 requests;
  - `clep_check` writes 7 held-out checks per objective: 6 are required, 1 is a spare. That is 343 questions. They go in a **separate, later batch**, and its "Already seen" list also holds the accepted practice. `tool/clep_math_item_inputs.py` regenerates the inputs once the practice is back, so checks never repeat a practice question;
  - `clep_exam` writes 2 practice-exam candidates per objective, 98 in all, in the same batch as the checks. The assembler picks 60 by the exam's domain weights (12/6/9/12/6/9/6), and the rest are spares;
  - the `item_set` check, which runs on import, makes sure:
    - the count is right and only the given concepts are used;
    - every concept is asked about (checks only);
    - nothing repeats a question the learner has seen, or another question in the set;
    - no explanation names an option by its place, since options are shuffled;
    - every question passes the lesson checks: SymPy agrees with the key, four distinct options, a note per wrong option, money written so it shows, and similar option lengths;
  - **blind answers:** Haiku 5.5 answers every accepted question without the key (`claude_builder.py blind --source <pack>`, one request per question). A disagreement sends the question to be rewritten or dropped;
  - **review (D-16):** a different model from the author, Claude Opus 5.5, solves every question in a Claude Code session with its own SymPy. It records the review on each item, as for College Algebra. This costs no API money;
  - **cost:** about $1 each for practice and checks, $0.40 for the exam candidates, $0.15 for the blind answers and $0.50 for a fix round. That is $2.50 to $3.50 expected, with $13.50 reserved at worst, against the $78.60 left of the $80 budget. Each batch needs its own owner yes;
  - **stage 5:**
    - flashcards are made from the 319 lesson terms by the generator, with no Claude batch;
    - the diagnostic sample is the held-out checks, since the diagnostic serves their choice questions;
    - no Bridge is needed, because the three `needs_first` courses (Reading, Numbers, Prealgebra) are live;
    - "Put it to use" tasks and next-step links wait for P4 (links);
  - **assembly (no Claude):**
    - `content/practice/clep_college_mathematics.yaml` (options shuffled so the answers are spread), copied into the lessons;
    - `content/held_out/clep_college_mathematics.yaml`, with `objective_concepts` from the concept map and at least one diagnostic item per concept;
    - 60 protected `simulation_exam` items, with College Mathematics added to `tool/clep_content_pipeline.py` so that `--require-simulation` checks the quotas;
    - flashcards;
    - the course becomes version 2026-R2. Loading it, with `held_out`, needs its own owner yes.
  - **Practice batch (sent 2026-12-12 after the owner's "Yes, send practice"; batch `d424f33a`, $0.55):**
    - all 49 came back; on import, 16 sets passed;
    - two fixes to the checks, not the content, brought that to 28:
      - an option such as "About 81.7 inches" is now checked as the rounded number it shows, when its `verify` value is that number. Ten correct questions had failed for this;
      - the repair that drops a "correct" note in the key's slot now works on sets too;
    - 21 sets still fail:
      - 49 questions have a blank note, where Claude gave three notes with the key's slot left empty;
      - 6 explanations contain second thoughts ("Wait: 12+4=16");
      - 8 SymPy checks use `solve(...)`;
      - 2 answer keys are wrong, which the checks caught;
    - pack v2 asks for one note per option, with "correct" in the key's slot, plain-arithmetic checks, and no working in explanations. The 21 sets are rendered again as `requests/clep_practice-v2-1.json`. That is $1.94 reserved at most, about $0.25 expected. It waits for the owner's yes.
  - **Retry (sent 2026-12-12 after the owner's "Yes, send retry"; batch `ca97752d`, $0.23):**
    - 15 of 21 sets now pass, so 43 of 49 pass in all;
    - the remaining 14 bad questions in 6 sets are real mistakes, which the checks caught:
      - wrong keys, for example an expected value of $1.33 keyed as $2.00;
      - explanations that point to "the second option";
      - two options with the same value where only the form differs;
    - they are not hand-edited; the 6 sets are sent again (`clep_practice-v2-2.json`);
  - **Next round, rendered and not sent:**

    | Request file | What | Most reserved | Expected |
    |---|---|---|---|
    | `clep_check-v2-1.json` | 343 held-out checks; "Already seen" holds the lesson questions and the 43 accepted practice sets | $4.55 | about $0.65 |
    | `clep_exam-v2-1.json` | 98 exam candidates | $3.58 | about $0.30 |
    | `clep_practice-v2-2.json` | the 6 sets | $0.55 | about $0.07 |

    That is about $1 in all. The assembler checks that no check repeats any practice question.
  - **That round (sent 2026-12-12 after the owner's "Yes, send next round"; $0.96):**

    | Batch | Cost | Sets that passed |
    |---|---|---|
    | checks `40779761` | $0.63 | 36 of 49 |
    | exam candidates `5844f6bf` | $0.27 | 39 of 49 |
    | practice `0b897205` | $0.07 | 2 of 6 |

    - most failed sets have one or two bad questions, so a failed set now keeps its sound questions. Sound means no problem names the question, and the set has no problem as a whole beyond its count (`claude_builder.sound_questions`). That gives 285 practice questions, 329 checks and 86 exam candidates;
    - the exam domain quotas are met: domain 1 has exactly 12, and the others have spare;
    - what is still missing is a top-up:
      - practice 7.6 needs 2 more;
      - checks 4.7, 6.2 and 6.5 need 1 each, and 6.5 has no check yet on Venn-diagram shading;
    - top-ups are `clep_practice-v2-3.json` and `clep_check-v2-2.json`, each with "Already seen" holding every sound question so far: $0.37 reserved at most;
    - blind answers (Haiku) for the 700 sound questions are `blind_answer-v1-1..3.json`: $0.70 reserved at most, about $0.15 expected;
    - the 5 top-up questions get no blind answer, only the review;
    - an inputs file is frozen once its batch is sent, and its test now compares it with the ledger;
    - the held-out checker gained `verify: {round_to: n}` for options that show a rounded number.
- **Moved to P1c:** storing provenance on learners' saved free-AI lessons. It is a different area, the learner app rather than the builder, and gets its own PR.

### Built in P1c (2026-12-11)

- **Receipts on the server.** For every reply it returns, `managed-ai-generate` records a receipt (`public.ai_managed_record_generation`, service role only): provider (`anthropic` or `gemini`), the exact model the reply came from (Claude's `model`, Gemini's `modelVersion`), the prompt pack version (none yet; P6 adds server-side packs) and the time. The reply carries the receipt's `generation_id`. Prompts and replies are still never stored.
- **On save.** The generator remembers which reply filled each slot. When the lesson is saved, the app sends those receipt ids to `public.lesson_record_ai_provenance`, which copies only the caller's own receipts onto the caller's own lesson tagged `ai-generated` (`public.lesson_ai_provenance`). The app never supplies provider, model or date. A reply from the learner's own key never reaches the server, so it is stored as provider `own_key` with the model the app used, and shown as "your own key".
- **Who reads it.** Only the lesson's owner (RLS); anon reads nothing. Unused receipts are deleted after 30 days; deleting the lesson or the account removes the rows.
- **What the learner sees.** One line on the lesson: "Written by AI (Claude Haiku 5.5) on 11 Dec 2026. Not checked by a person." Lessons saved before this: "Made with AI (details not recorded)." Rules: `docs/ui/study-screen.md` §5.6, "Who wrote it".
- Migration `20261213600000`; tests in `supabase/tests/lesson_ai_provenance_test.sql`, the Edge Function's `providers_test.ts` and `gemini_test.ts`, and the Flutter model, widget, generator and local-database tests.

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
| P1a (built 2026-12-11) | Master switch `ai.claude` (checked by free AI too), builder switch, `claude-builder` Edge Function with batch reservations, a ledger tag per use; all off | $0 |
| P1b (built 2026-12-11) | Prompt pack format; evaluation set and scorer; builder workflow. A 1-request test batch first, to confirm structured outputs work in batches (the docs disagree) | under $0.01 for the smoke test, under $1 for the first evaluation round |
| P1c (built 2026-12-11) | Provenance stored on learners' saved free-AI lessons (provider, model, pack, date) | $0 |
| P2 | College Mathematics stages 1–2 (blueprint and concept map) for owner review | under $1 |
| P3 | Stages 3–5 and 8: lessons, items, before and after; the course behind its switch | about $4–6 with review and one fix round (Batch prices) |
| P4 | Stage 6, link proposals for College Mathematics | about $1 |
| P5 | Loan and savings simulation template; then its scenarios | under $1 |
| P6 | Free AI: prompt packs on the server, structured outputs, optional `concept_slug` mapping | $0 to build |
| Later | Each extra use from §3A, one PR each, its switch off | Per use |

These costs are estimates from list prices. Real costs will be recorded in the ledger and compared.

## 9. Owner decisions

Answered 2026-12-11:
- **One shared budget.** No separate builder cap; the app ceiling stays $80 for now, up to $100.
- **A switch for every Claude use, off by default.** Today's method always stays available.
- **The API is mainly for content generation for now.**

Still open:
1. Go-ahead for P1a and P1b: given 2026-12-11; both built.
2. **Turning on the master switch and the builder switch:** *approved 2026-12-11* ("Turn on the switches and run the smoke test"). Migration `20261213590000` turns both on with P1b; free AI on Claude stays off. After the switches are on and P1b is merged, the first spend is the smoke batch (worst case $0.0003), then the evaluation round (`eval-v1` plus its blind answers, worst case under $1).
3. **Blueprint approval.** The owner (or an AI review the owner accepts) approves the College Mathematics blueprint before lessons are written.
4. **When the course goes live.** Its switch stays off until the owner says yes, as with every course so far.

Already recommended and not objected to:
- shared content only from owner-run builds;
- Gemini output stays private.
