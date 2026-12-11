# Claude API guide for LearningApp

How this app should use the Claude API. Facts come from Anthropic's live docs, read on **2026-12-11** (the sources are in §12). Prices and limits change: re-check the linked page before relying on a number, and update this guide when you do.

Related:
- `docs/product/CLAUDE_MANAGED_AI_PLAN.md`: free AI on Claude, with spend limits.
- `docs/product/MANAGED_AI_FREE_TIER.md`: the runbook.
- `docs/product/AI_CONTENT_GENERATION_REVIEW.md`: what our prompts can and can't do.
- `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md`: the plan for building reusable content.

## 1. Ground rules for this app

1. **The key stays on the server.** `ANTHROPIC_API_KEY` is an Edge Function secret, set with `tool/set_anthropic_secret.ps1`. Never put it in the Flutter bundle, `.env`, the repo, a log or a chat. To check that it works, call Anthropic from inside Supabase; never paste it again.
2. **Money is capped in three places.**
   - **The app ceiling:** `private.ai_claude_settings.cycle_ceiling_micros`, $80 a cycle. It is enforced before each call.
   - **The Console limits:** $80 on the LearningApp workspace and $100 on the organization.
   - **The credit itself:** $100 of Max credit each cycle, with auto-reload off.

   Anything new that spends money must go through the app ledger and ceiling too, not rely on the Console alone. Every use is tagged in the ledger.
3. **Every Claude use has its own switch, off by default, under a master switch.** The method used today stays available whatever the switches say (`docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md` §3A).
4. **Every call goes through the official SDK** (`npm:@anthropic-ai/sdk` in Deno, `anthropic` in Python tools), never a raw `fetch`.
5. **Switches are real gates.** A Claude feature is off by default, refuses on the server when off, and has a test proving no request is built when off.
6. **Store counts, never content, in usage records.** Generated content that we keep goes into reviewed content files, with its provenance (§9).

## 2. Models and prices

| Model | Id | Input / output, per million tokens | Cache read | Batch input / output | Default effort | Use it for |
|---|---|---|---|---|---|---|
| Sonnet 5.5 | `claude-sonnet-5-5` | $2 / $10 | $0.10 | $1 / $5 | `high` | Writing lessons and items, free AI (our default) |
| Haiku 5.5 | `claude-haiku-5-5` | $0.10 / $0.50 for prompts up to 100k tokens ($0.50 / $2.50 above) | $0.01 | $0.05 / $0.25 | `medium` | High-volume checks: classifying, tagging, mapping, blind answering of simple items |
| Opus 5.5 | `claude-opus-5-5` | $4 / $20 | $0.20 | $2 / $10 | `medium` | Blueprints, hard subjects, final reviews |
| Fable 5.2 | `claude-fable-5-2` | $8 / $40 | $0.20 | $4 / $20 | `high` | Not needed now |

Notes:
- All of these have a 1M-token context and up to 128K output tokens. Retirement is not before late 2027.
- Output costs 5× input, so long replies, not long prompts, drive cost.
- Haiku 5.5 counts the same text as roughly 30% more tokens than older models.
- Haiku 5.5 costs 5× more above 100k prompt tokens, so keep its prompts short.
- The prices table `private.ai_claude_prices` must match this table. Change both in the same migration.

**Choosing:**
- For checkable, high-volume work, try Haiku first. For writing, use Sonnet. Use Opus where Sonnet's evaluation scores fall short (§10).
- Compare models by **cost per accepted item**, not per token.

## 3. Thinking, effort and `max_tokens`

- **Effort** (`output_config.effort`: `low`, `medium`, `high`, `xhigh`, `max`) is the main quality and cost dial. It affects all tokens, thinking included.
- **Thinking.** Sonnet 5.5, Haiku 5.5 and Opus 5.5 think adaptively by default.
  - **Sonnet 5.5:** turn up-front thinking off with `thinking: {type: "between_tools"}`, at `high` effort or below. `"disabled"` returns 400.
  - **Haiku 5.5:** use `thinking: {type: "disabled"}`, at `high` effort or below.
  - **Opus 5.5:** thinking can't be turned off.
  - Thinking is billed as output and counts toward `max_tokens`. On these models thinking text is hidden by default (`display: "omitted"`).
- **`max_tokens`** is a hard cap on thinking plus text. A reply cut off at the cap is still billed and shows `stop_reason: "max_tokens"`.
- **Sampling parameters.** Sonnet 5.5 and Haiku 5.5 reject non-default `temperature` and `top_p`, and Sonnet 5.5 rejects forced `tool_choice`. Don't send them.
- **Our settings:**
  - **Free AI:** Sonnet 5.5, `effort: low`, adaptive thinking, `max_tokens` 8192.
  - **Course builder:** `medium` for blueprints and reviews, and `low` for routine items with a retry at `high` for items that fail a check. Anthropic measured about 40% less cost than running everything at `high`, at the same pass rate.

## 4. Getting JSON back: structured outputs

- **Use `output_config.format`** with `{type: "json_schema", schema: …}` for every request whose reply the app parses. Claude's reply then always matches the schema.
  - This replaces "reply with only this JSON".
  - Don't prefill the reply. Prefill isn't supported on current models.
- **The schema has limits.** Supported:
  - `type`, `enum`/`const` of simple values, `required`, `$ref`/`$defs`, `anyOf`/`allOf`;
  - `additionalProperties` set to `false` (required);
  - `minItems` of 0 or 1;
  - simple `pattern`s.

  **Not supported:** `minLength`/`maxLength`, `minimum`/`maximum`, `maxItems`, `oneOf`, recursion, and maps with arbitrary keys (use arrays of key/value objects).
  - Limits: 24 optional fields across the schemas of one request, and 16 fields using `anyOf`.
  - A schema that is too complex fails with 400.
  - **So keep our own validators.** Length limits, counts and answer checks stay in `la_gen_parser.dart` and the Python checkers.
- **The first request with a new schema is slower** while it compiles. Compiled schemas are cached for 24 hours after last use. Changing the schema also starts the prompt cache over.
- **Refusals and cut-offs may not match the schema.** Check `stop_reason` (`refusal`, `max_tokens`) before parsing.
- **Structured outputs and citations can't be combined** (400). See §6 for how we ground content anyway.
- **Gemini has its own JSON mode.** For requests that may fall back to Gemini, keep the parser tolerant, as `la_gen_parser.dart` is.

## 5. Prompt caching

- **Mark a cache point** with `cache_control: {type: "ephemeral"}` on a block, or set it once at the top level (automatic). Up to 4 breakpoints.
- **The cached part must be at least 512 tokens** on Sonnet 5.5, Haiku 5.5 and Opus 5.5. Shorter prefixes are silently not cached.
- **Prices:**
  - writing the cache costs 1.25× input (5-minute cache) or 2× (1-hour cache);
  - reading it costs 0.05× input on Sonnet 5.5 and Opus 5.5, and 0.1× on Haiku 5.5;
  - cached reads don't count toward the input-tokens-per-minute rate limit.
- **What starts the cache over:** a change of model, tools, system text, web search or citations on/off, thinking settings, top-level effort, or the output schema.
- **Layout for our prompts** (fixed parts first, changing parts last):
  1. the system prompt and writing rules;
  2. the output schema (sent as `output_config`);
  3. the course blueprint, concept list and sources (fixed for a whole course build);
  4. **cache point**;
  5. the one lesson or item being written.
- **Free AI today:** our prompt is short and different for every learner, so caching barely helps. The fixed rules could move into the system prompt to make a shared prefix of 512+ tokens. That's worth doing only once the volume is real.
- **Check it works** from `usage.cache_read_input_tokens`. In a warm loop it should be most of the input.

## 6. Grounding content in sources

**Why:** Anthropic's terms say outputs must be evaluated before use and facts checked independently. Grounding makes that checking possible.

**Option A: citations.**
- Send sources as `document` blocks (text or PDF) or `search_result` blocks, with `citations: {enabled: true}`. Claude then returns the exact cited spans, which aren't billed as output.
- Citations can't be combined with structured outputs.

**Option B: our own fact codes.** `la-gen/1.1` already supports `support: ["F2"]`.
- Give numbered source excerpts in the prompt.
- Ask for the fact codes each item relies on, inside the structured output.
- Then check the codes ourselves.

**Choice:**
- Use **B** for generation, so we keep structured outputs.
- Use **A** in a separate *review* call that asks "which sentence of the source supports this item?". An item with no supporting span fails.

**Source rights:** follow `content/bridges/README.md`. CC BY-NC-SA books such as OpenStax *Prealgebra 2e* are link-only, and their text must not be pasted into prompts. Official outlines and CC BY texts may be quoted for grounding, with credit.

## 7. Batches (half price, owner-run work)

- **Endpoint:** `POST /v1/messages/batches` with up to 100,000 requests or 256 MB.
  - Each request has a `custom_id` (1–64 characters from `[A-Za-z0-9_-]`) and normal `params`.
  - **Use our item ids as `custom_id`.** Results come back out of order.
- **Timing:** most batches finish within an hour. Anything not finished in 24 hours expires. Results are kept 29 days, so save them into the repo straight away.
- **Price:** 50% off every token, including cache reads and writes, so caching and batching stack. Use the 1-hour cache for batches, where cache hits are best-effort.
- **Works in batches:** thinking, tools, web search and web fetch. Structured outputs are listed as compatible on their own page.
- **Not in batches:** `fallbacks` (server-side fallback), streaming, `speed`. Drop `fallbacks` from batch requests.
- **Billing:** failed, cancelled and expired requests aren't billed.
- **Use batches for** course builds, fix runs, evaluations and blind reviews. **Never** for a learner waiting on screen.

## 8. Finding links: web search and web fetch

**Web search** (`web_search_20260209`, $10 per 1,000 searches plus tokens):
- Set `max_uses` to cap searches.
- Use `allowed_domains` *or* `blocked_domains`, not both.
- Results come back as cited `web_search_result` blocks.
- A failed search isn't billed.

**Web fetch** (`web_fetch_20260318`, tokens only):
- It can only fetch URLs that already appeared in the conversation: given by us, or found by search. Claude can't invent one and fetch it, which is a good safety property.
- No JavaScript-rendered pages. It handles text, HTML and PDF only.
- Use `max_content_tokens` to cap the size of a fetched page.

**Our rule:** these tools **propose** resources into `data/external_resources/` as `review_status: pending`. The existing checkers (`tool/verify_external_resources.py`, `tool/check_external_links.py`) and a review decide. A model-written URL never reaches a learner directly.

Prefer publishers already listed in `data/content_sources.json`, by passing them as `allowed_domains`.

## 9. Rights, privacy and provenance

**Ownership.** Under Anthropic's Commercial Terms the customer owns its Outputs and keeps its Inputs, and Anthropic may not train models on that content. Two limits apply:
- **Facts must be checked.** Outputs must be evaluated, and facts checked independently, before use.
- **No training other AI models.** The services may not be used to build competing products or to train competing AI models. Our generated content is for learners, not for selling as AI training data.

**Retention.** API inputs and outputs are deleted on Anthropic's side within 30 days by default. Files uploaded with the Files API stay until deleted. The Files API is not eligible for zero data retention.

**Learners' text.** Free-AI prompts contain what the learner typed. They stay private to that learner (§6 of the content review). Only owner-run builds create shared content.

**Provenance on every kept item:**
- provider and model;
- prompt pack id and version;
- date;
- sources;
- review state (who reviewed, human or AI, which model);
- `review_by` date.

The practice files already do this, for example `content/practice/clep_introductory_psychology.yaml`.

## 10. Prompts that work on current models

From Anthropic's prompting best practices, applied to our content work:

- **Say what to do and why.** "Wrong options must be mistakes a learner would really make, because a giveaway option teaches nothing" beats a capitalised MUST. Current models over-react to shouting; remove leftover "CRITICAL" lines rather than adding more.
- **Give 3–5 varied examples** in `<example>` tags. For us that means one good item per kind, plus one *bad* item labelled with what is wrong.
- **Use XML tags** for the parts: `<rules>`, `<blueprint>`, `<concepts>`, `<sources><source id="F1">…</source></sources>`, `<task>`. Put long material (sources, blueprint) **above** the task.
- **Separate calls for draft, review and fix**, so each step can be logged, checked and re-run on its own. This matches our generate-once, fix-only-what-failed approach.
- **Ask for a self-check against the criteria** ("before you finish, check each item against the rules"), but don't rely on it. Our checkers and a blind review decide.
- **If the model overthinks, lower effort** rather than adding instructions.
- **Keep prompts in versioned packs**, not scattered strings. Each pack has an id and version, its schema, its examples and its evaluation scores.

## 11. Errors and limits

How our code handles each error (`supabase/functions/managed-ai-generate/claude.ts`):

| Error | Meaning | What our code does |
|---|---|---|
| 400 `invalid_request_error`, message "credit balance is too low" | The Max credit is used up | `credit_low`: pause Claude 6 hours (`ai_claude_record_credit_stop`); Gemini answers if set up |
| 400, a spend limit you set (organization or LearningApp workspace) | The Console limit is reached | Same as the line above. **Fixed 2026-12-11:** this was treated as "misconfigured" before |
| 402 `billing_error` | A billing or payment problem | Same as above. **Fixed 2026-12-11** |
| 429 with `error_code: enforced_spend_limit_reached` | The tier's monthly spend cap. There is no `retry-after` | Same as above. **Fixed 2026-12-11** |
| 429 `rate_limit_error` | Too many requests or tokens per minute | `rate_limited`, passing on `retry-after` |
| 401 / 403 / 404 / other 400 | Bad key, no access, unknown model or bad request | `misconfigured`: the owner fixes the setup |
| 500 `api_error`, 504, 529 `overloaded_error` | A problem on Anthropic's side | `provider_busy`: the reservation is refunded, then Gemini or a retry later |
| 200 with `stop_reason: "refusal"` | A safety classifier stopped the reply; it is billed | `blocked`, final (no retry on Gemini) |

Other things to know:
- **Retries.** The SDK retries twice by default, honouring `retry-after` and `x-should-retry`. Free AI sets `maxRetries: 0` because the server-side fallback and Gemini cover failures, and an Edge Function has a time limit. Batch and tool scripts can keep the default.
- **Request id.** Keep the `request-id` response header in logs for support questions. It is not content.
- **Rate limits** (Start tier, Sonnet 5.5 and Haiku 5.5): 4,000 requests, 2M input tokens and 400K output tokens a minute. Batches: 100,000 requests per batch. Far above our needs.
- **Spend reporting.** The Usage and Cost API needs an Admin key, which an individual Console account can't create until it sets up an organization. Use our own `public.usage_events` and `ai_claude_admin_summary()`, and compare with the Console's billing page.
- **Token counting** (`POST /v1/messages/count_tokens`) is free. It gives an estimate, and it doesn't accept server tools. Use it to size prompts before a big batch.

## 12. Sources (read 2026-12-11)

`platform.claude.com/docs/en/…`:
- **Models and costs:** `about-claude/models/overview`, `about-claude/pricing`, `about-claude/models/optimizing-for-cost-and-intelligence`
- **Thinking and effort:** `build-with-claude/effort`, `build-with-claude/thinking`, `build-with-claude/adaptive-thinking` (now titled "Steering thinking")
- **Request features:** `build-with-claude/structured-outputs`, `build-with-claude/prompt-caching`, `build-with-claude/batch-processing`, `build-with-claude/token-counting`, `build-with-claude/citations`, `build-with-claude/search-results`, `build-with-claude/files`
- **Tools:** `agents-and-tools/tool-use/web-search-tool`, `agents-and-tools/tool-use/web-fetch-tool`
- **API behaviour:** `api/errors`, `api/rate-limits`, `manage-claude/usage-cost-analytics-api`
- **Prompting:** `build-with-claude/prompt-engineering/claude-prompting-best-practices`

Terms and privacy: `anthropic.com/legal/commercial-terms` (effective 2025-06-17), and the Anthropic Privacy Center article "How long do you store my organization's data?" (dated 2026-07-01).

Some long pages were partly summarised by the fetching tool, not read word for word. Those points are:
- the limits on what schemas structured outputs accept;
- batch cache hit rates;
- the sampling-parameter rules.

Check them on the page before depending on them.
