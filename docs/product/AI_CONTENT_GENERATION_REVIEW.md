# AI content generation: how good is it, and what to build next

Review of 2026-12-11. Scope: every prompt that asks an AI to write learning content, the checks on what comes back, and what would be needed to have the Claude API (paid from the Max credit, `docs/product/CLAUDE_MANAGED_AI_PLAN.md`) build reusable content for the app: fields, careers, courses, lessons, skills, links, mapping, and the material before and after a lesson.

Nothing here changes the app. The proposals at the end need the owner's choices (§6). Follow-ups:
- `docs/engineering/CLAUDE_API_GUIDE.md`: how to use the API, from the live docs.
- `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md`: the build plan.

## 1. Verdict

There are three different things that "generate content" in this repository, and they are not equally good.

| Layer | Where | Quality | Used today |
|---|---|---|---|
| **A. Learner's one lesson** | `lib/services/content_generation/manual_prompt_builder.dart` (pack `micro_lesson_v2`), parsed by `la_gen_parser.dart`. Free AI (Claude or Gemini) and copy-paste both use it | Well engineered, narrow: one private lesson, at most 5 ideas, 3 kinds of item | Yes |
| **B. Older copy-paste prompts** | `lib/services/ai_prompt_service.dart` (phased plan → terms → concepts → questions → self-review; quick generate; **course and career outlines**), `lib/services/ai/curriculum_generator.dart` (source-grounded items) | Reasonable prompts, but the course and career prompts and the grounded generator have **no callers** | Phased and quick generate only |
| **C. Offline authoring by AI coding sessions** | `tool/generate_clep_*_course.py`, `tool/curriculum_clep_*`, `content/practice/`, `content/held_out/`, `content/bridges/`, the Python checkers | Strong: official blueprints, citations, original items, blind review by a different model, SymPy answer checks, held-out separation, link and freshness checks | Yes, but by hand in a Claude Code session, not by the API |

In short, the **quality system already exists (layer C)**, but it is a manual process. The **API path (layer A)** can only make one small private lesson. It cannot build a course, a field or a career, and it makes nothing before or after a lesson. Nothing it makes can be reused.

## 2. Scorecard

| Question | Today | Why |
|---|---|---|
| Is one AI-written lesson good? | **Fair to good** | Good rules for questions (plausible wrong options, no "all of the above", one key, explain the tempting wrong answer). The app owns every ID, the parser is strict, weak items are sent back with notes, and the order is set by a fixed composer. Weak points: no source text to work from ("if unsure, leave it out" is the only accuracy guard), 600-character fields, three item kinds only, and nothing checks facts after the reply |
| Can it build a whole course, field, career or skill? | **No (API); yes (by hand)** | `generateCourseStructurePrompt` and `generateCareerPathPrompt` exist but nothing calls them, and there is no step that expands an outline into lessons. The CLEP courses were built by coding sessions with the full manifest schema |
| Links | **Correctly none from AI; curated list only** | The lesson prompt forbids links, which is right, because models make up URLs. Links come only from reviewed records (`data/external_resources/`, `data/resource_maps/`, Bridges, checklists, the directory), checked by `tool/verify_external_resources.py` and weekly by `tool/check_external_links.py`. Gap: nothing finds new links where the list is thin |
| Mapping to areas | **Not for AI lessons** | An AI lesson's ideas are codes for that job only (`C1`…`C5`) and are never tied to catalog concepts, objectives, prerequisites or `canonical_concept`. So they can't count toward readiness, can't be found by the Reuse Gate, and can't be linked to Bridges, hints or resources. The manifests built by hand map well |
| Before and after learning | **Hand-made only** | Before: Bridges (11), diagnostics, `needs_first`, held-out checks. After: checklists, next steps, résumé lines, "put it to use", review scheduling. No prompt makes any of these |
| Reuse and rights | **Not possible yet** | Lessons are saved private and unreviewed. The saved lesson doesn't record which provider, model or prompt pack wrote it (the "written by" label shows on screen and isn't stored). Free AI can fall back to Gemini, whose output should not join a shared catalog without its own review of Google's terms |
| Easy to upgrade? | **Partly** | The pack has an id (`micro_lesson_v2`), but the prompt text is compiled into the web app, so every change needs a web release. There is no set of test topics with scores to show a new prompt or model is better. The Claude system prompt is three generic sentences |

## 3. Strengths worth keeping

- **Slots owned by the app** (`slot_plan.dart`): the model fills content and never invents IDs. An end sentinel catches cut-off replies.
- **A strict parser** with byte and field limits, a duplicate-option check, the answer index checked against the options, and fact codes (`support`) already supported but switched off.
- **Fix-and-retry**: weak items go back with the reason, and only the missing slots are asked again.
- **Reuse Gate first** (`reuse_gate.dart`): our lessons, Bridges and open textbook sections are offered before any AI call.
- **Layer C's review rules** (`docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md`):
  - a different model reviews, answering blind;
  - math is checked with SymPy;
  - original wording only, with sources cited for alignment;
  - held-out checks are never practice;
  - every item has a `review_by` date.
- **Rights discipline**: OpenStax CC BY-NC-SA books are link-only and never pasted.

## 4. Weaknesses, in order of cost to the app

1. **No path from outline to course.** The course and career prompts are unused, and nothing turns an outline into lessons, items and a manifest.
2. **Two content shapes.** AI lessons use `la-gen/1.1` (term, explanation, question), and real courses use `curriculum_manifest.schema.json` (sources, objectives, concepts with prerequisites, lessons with blocks, assessment items, flashcards, version mapping). AI output can't become catalog content without being rewritten.
3. **No grounding.** The fact-code (`support`) mechanism exists in the parser but the prompt says not to use it. `CurriculumGenerator` grounds on an excerpt but is locked behind BYOK and unused.
4. **No mapping.** AI lessons can't count toward readiness, can't be matched by the Reuse Gate or hints, and can't be linked to resources.
5. **Nothing before or after.** No prerequisite checks, worked examples, Bridges, flashcards, summaries, held-out checks or next steps are generated.
6. **No provenance stored.** Provider, model, pack and review state aren't on the saved lesson, so reuse would be guesswork.
7. **Prompts live in the client.** They are slow to change, can't use prompt caching across learners, and anyone can read them (acceptable, but an upgrade needs a release).
8. **No quality measurement.** There are no test topics, no scores, and no "is the new version better" check.
9. **Plain text only.** No formulas, tables, code or images, although the reader supports those blocks (`LessonBlockType`).

## 5. What to build (proposal)

The principle: **turn layer C into a server-side pipeline the API runs, with the same schema and the same checks.** Don't widen the learner's free-AI box into a course builder.

### 5.1 One content contract
Generate straight into the curriculum manifest shape, starting with a subset: objectives, concepts (slugs, prerequisites), lessons with blocks, assessment items, flashcards and citations. Keep `la-gen/1.1` for the learner's private lesson, but add an optional `concept_slug` field so a private lesson can be tied to a catalog concept when one matches.

### 5.2 Course or field builder (owner-run, not learner-run)
An Edge Function or a `tool/` script, run only by the owner, with these stages:

1. **Blueprint.** Input: the official outline or job standard (College Board, O*NET, a licensing body), with links. Output: domains, objectives and weights, each objective citing its source. Checked against the existing catalog for duplicates.
2. **Concept map.** The model gets the catalog's concept slugs and must reuse them, proposing new ones only where none fits. Each concept gets prerequisites. Validators check that every slug exists, the graph has no cycles, and every objective has concepts.
3. **Lessons.** One request per objective, using a fixed lesson pattern (the 10-element CLEP pattern: objective, terms, explanation, case, schema, misconceptions, check, rationales, citation), plus a worked example and a summary.
4. **Before and after** (§5.4).
5. **Independent review.** A different model, or the same model with no keys, answers every item blind. A disagreement means the item fails. Math goes through SymPy as now.
6. **Validators.** The existing Python checkers run unchanged: `verify_practice_items.py`, `verify_held_out_items.py`, `clep_content_pipeline.py` stages, `verify_external_resources.py`, the freshness check.
7. **Owner approval, then publish** through the normal manifest import and guarded deploy.

**Claude API settings for this work:**

| Setting | Why |
|---|---|
| Structured outputs (`output_config.format` with a JSON schema) | No parse failures. Replaces "reply with only this JSON" |
| Prompt caching on the fixed prefix (system rules, schema, the course blueprint) | Every lesson request in a course shares it, so repeated input costs a fraction |
| Batch API for whole-course runs | 50% off every token. Results within 24 hours, which is fine for owner-run builds |
| Sonnet 5.5 for writing; a different model (Opus 5.5 for hard subjects, Haiku 5.5 for cheap checks) for blind review | Separate author and reviewer, as in layer C |
| Adaptive thinking, effort `medium` for blueprints and reviews, `low` for routine lessons | Effort is the main quality and cost dial |

**Rough cost (estimate, Sonnet 5.5 list prices):** a lesson with items is about 5k tokens in and 10k out, so about $0.11 each. A 40-lesson course is about $4.40, plus about $2 for review, and about half that by Batch: **roughly $3 to $4 a course**. This would come from a separate owner budget, not the learners' $80 cycle (§6).

### 5.3 Links where the list is thin
Use Claude's web search and web fetch tools ($10 per 1,000 searches plus tokens) to **propose** resources for objectives with no good resource. Each proposal is written to `data/external_resources/` as `review_status: pending`, with the fetched page title, the publisher and the license as seen. The existing checkers and a review then decide. Never show a model-written URL to a learner directly. Prefer official and open publishers (the ones already in `data/content_sources.json`).

### 5.4 Before and after a lesson
Add generated kinds, each with its own checker:

| Before | After |
|---|---|
| Prerequisite check (2–3 items on `needs_first` concepts) | Flashcards for spaced review |
| Bridge draft for a missing prerequisite, following `content/bridges/README.md` rules (template checks only) | Held-out checks, written in a **separate run** and never shown as practice |
| Diagnostic items spread across objectives | Summary and "put it to use" task (the existing `performanceTask` block with a rubric) |
| | Next steps: links into checklists, pathways and resources, by slug only |

### 5.5 Provenance and reuse
Record on every generated item:
- provider and model;
- prompt pack id and version;
- date;
- source citations;
- review state.

Only Claude-written, reviewed and approved items may enter the shared catalog. Learners' private lessons stay private unless §6 says otherwise.

### 5.6 Upgrades without guesswork
- Move prompt packs server-side as versioned files: `supabase/functions/_shared/prompt_packs/` for learner requests, and `tool/` for owner builds.
- Keep a small evaluation set: 20 topics across math, a conceptual subject, software and a career. Score it with the existing checkers plus a blind-answer pass.
- Change a pack or model only when its scores are at least as good. Record the scores next to the pack.

### 5.7 Suggested order
1. Provenance on saved AI lessons, and turn on `support` fact codes when the learner pastes source text. (Small.)
2. Evaluation set and scores for `micro_lesson_v2` on Claude and Gemini. (Small; costs cents.)
3. Owner-run course builder, stages 1–3 and 5–7, for one new course as a pilot. Hard parts first: blueprint and mapping.
4. Before-and-after kinds (§5.4).
5. Link proposals (§5.3).
6. Server-side packs for free AI; structured outputs; caching.

## 6. Owner decisions needed

1. **Who may create shared content?** Recommended: only owner-run builds (§5.2). Learner-requested lessons stay private, because they start from what a learner typed.
   - Reusing them would need a notice change and a check that no personal details are in them.
2. **Budget for owner builds.** *Answered 2026-12-11:* one shared budget, the app ceiling ($80 now, up to $100), with every use tagged in the ledger. See `CLAUDE_CONTENT_BUILDER_PLAN.md` §2 and §3A.
3. **Gemini output:** keep it private-only (recommended), or review Google's terms before any reuse.
4. **First pilot course or field** for the builder. *Owner left the choice to Claude (2026-12-11):* **CLEP College Mathematics** (`clep-college-mathematics`, status `planned` in `data/catalog/clep_official_catalog_2026.json`). Why:
   - It has an official College Board outline, so the blueprint stage can be checked against it.
   - Its answers can be checked by SymPy, the strongest automatic check we have.
   - It overlaps the existing Prealgebra and College Algebra concepts, so it tests concept reuse rather than duplication.
   - Open CC BY math texts exist for links.
   - It earns real college credit for learners, which fits the free Modern States path already approved.
   - It is low-risk: no legal, medical or licensing advice.

Sources for API features: the Claude API reference bundled with Claude Code (structured outputs, prompt caching, Batch API, web search and web fetch tools, model prices for Sonnet 5.5, Haiku 5.5 and Opus 5.5), checked 2026-12-11.
