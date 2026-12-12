# Prompt packs for the Claude content builder

A prompt pack is one versioned prompt for one kind of content. The builder renders a pack with each item's inputs into Message Batch requests, and checks each reply against the pack's output schema. Plan: `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md`. API rules: `docs/engineering/CLAUDE_API_GUIDE.md`.

## Format (`<id>.yaml`)

| Field | Meaning |
|---|---|
| `id` | Lowercase id, the file name without `.yaml` |
| `version` | Whole number. Raise it for **any** change to the prompt, schema, examples or model settings. Each kept output records the pack id and version |
| `kind` | What the pack makes, for example `practice_item`, `blind_answer`, `smoke` |
| `model` | `claude-sonnet-5-5`, `claude-haiku-5-5` or `claude-opus-5-5` (the builder allows only these) |
| `effort` | `low`, `medium` or `high` |
| `max_tokens` | Output cap per request, thinking included (at most 32,000) |
| `thinking` | `adaptive` (default) or `off` (Haiku only; Sonnet 5.5 rejects `disabled`) |
| `inputs` | Names every item must supply. Each is used as `{name}` in `task` |
| `system` | Fixed rules: who writes, for whom, and why. Same for every item, so it is cached |
| `examples` | Optional. Good and bad examples, each with a `label` and `text`, sent in `<example>` tags |
| `task` | The request for one item, with `{name}` placeholders. Put long material (facts) above the instruction |
| `output_schema` | JSON Schema for the reply, sent as structured output, so the reply always parses. Only what structured outputs support: no length or number limits, `additionalProperties: false` on every object |
| `checks` | Our own checks after parsing (the schema cannot express them). See `tool/claude_builder.py` |

## Rules

- **Say what to do and why.** No capitalised MUST or CRITICAL.
- **Facts come in numbered** (`F1`, `F2` ...) and the reply names the ones it relies on (`support`). Never paste text from link-only sources (see `content/bridges/README.md`).
- **The `system` text must be at least 512 tokens** (about 2,000 characters) to be cached. A shorter one works, but each request pays for it in full.
- **Old versions are never edited in place.** Copy the pack, raise `version`, and run the evaluation set (`content/evals/`) before using the new version for real content.
- **Outputs are drafts.** Nothing reaches learners until the checkers, a blind review and the owner's approval pass, as for hand-built content.
