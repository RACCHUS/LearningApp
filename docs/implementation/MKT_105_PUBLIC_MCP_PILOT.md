# MKT-105: public read-only MCP pilot

**Status (2026-12-02):** built, tested and **deployed switched OFF**. The migration and the Edge Function are in production, the feature switch `mcp.remote` is OFF and not release-ready, and the deployed endpoint refuses every request (see [Deployed switched OFF](#deployed-switched-off-2026-12-02)). Nothing in the app changes: no Flutter code was added.

MCP (Model Context Protocol) lets an AI assistant a person already uses call tools on another service. This pilot gives such an assistant three read-only lookups into LearningApp's public catalog. LearningApp runs no AI model for it and pays for none.

## What it serves

| Tool | Returns | Limit |
|---|---|---|
| `search_catalog` | Slug, title, category, issuer, jurisdiction, catalog version, a 300-character summary | 20 targets |
| `get_target_outline` | Domains and objectives in reading order: code, title, type, weight, importance, source citation | 100 entries |
| `get_target_sources` | Recorded sources: publisher, title, edition, link, licence, retrieval date | 20 sources |

A target is served only when all of these hold:

- it is published, public, and official or approved (the same rule as the `targets_read` policy);
- it has a published version (the newest published one is used; a version cannot be chosen);
- that version has a recorded web source, either on the version itself or as a `target_version` source mapping.

On the local database that is 3 of 20 published targets. The rest have no recorded source and are not listed. Production was not queried for this work.

## What it never serves

- Learner data of any kind. No tool takes a user, account or email argument.
- Questions, answer options, answer keys, explanations or item statistics.
- Readiness scores, grades, pass marks or anything that looks like evidence of learning.
- Drafts, unreleased versions, targets awaiting review, or targets without a source.
- `metadata` columns, descriptions of outline entries, reviewer notes, internal ids.
- Writes. The only rows it creates are its own counters.

The tools the Phase 0 audit (`MKT_002B_MCP_CAPABILITY_AUDIT.md`) marked `authenticated_read`, `conditional_write` or `never_external` do not exist on this endpoint. `get_exam_blueprint` and `validate_lesson` were marked `public_read` but are left out: the local version of the first returns passing scores and a raw `metadata` object, and the second accepts arbitrary content.

## How it is built

| Part | File |
|---|---|
| Database gate, limits, meter and reads | `supabase/migrations/20261203010000_mkt_105_public_mcp_pilot.sql` |
| Protocol handling | `supabase/functions/mcp-public/protocol.ts` |
| Tool definitions and the output allowlist | `supabase/functions/mcp-public/tools.ts` |
| Database client (anonymous key) | `supabase/functions/mcp-public/backend.ts` |
| Entry point | `supabase/functions/mcp-public/index.ts` |
| Local stand-in for host testing | `tool/mcp_public/local_compat_server.ts` |

Hosting is a Supabase Edge Function, inside the existing project. It reads `SUPABASE_URL` and `SUPABASE_ANON_KEY`, which the platform provides, and optionally `MCP_ALLOWED_ORIGINS`. It needs no secret and never reads the service-role key; a test fails if the source mentions it.

`verify_jwt` is off for this function (`supabase/config.toml`) because an AI host cannot attach a Supabase key. Nothing depends on who is calling.

## The switch

Two checks, and the database one is the authority.

1. **Edge Function.** Before answering any method, including the handshake and the tool list, it reads `mcp.remote` from the public feature snapshot. OFF returns HTTP 503 with `This service is switched off.` and reveals nothing else. The answer is cached for 30 seconds.
2. **Database.** `public.mcp_public_call` checks `private.site_feature_enabled('mcp.remote')` first on every tool call. While OFF it returns `feature_off` before it reads or writes anything. Calling the database function directly gains nothing.

Switching OFF stops tool calls at once (the database refuses, and the function remembers that). Switching ON takes up to 30 seconds to reach the function.

The parent key `ai.external_mcp` is not consulted. Its seed text reserves it for tools that touch learner data, and this endpoint has none; the signed-in pilot (MKT-205) should require both.

`mcp.remote` is seeded `enabled = false, release_ready = false`. The admin panel cannot switch on a key that is not release-ready, so going live needs a reviewed migration as well as the switch. This PR changes neither value.

### Feature control record (FLAG-010)

| | |
|---|---|
| Key | `mcp.remote` (existing, kind `kill_switch`) |
| Depends on | Supabase Edge Functions, the REST layer, `get_site_feature_snapshot`, the catalog and source tables |
| Safe OFF | 503 from the function; `feature_off` from the database with no read or write |
| Privacy | No personal data served. Stored: call counters, and a salted hash of the caller's network address kept for two days |
| Cost | No model inference. Function invocations, database reads and network bytes, capped per day |
| Release evidence | The two test files below; the compatibility record; a 503 check after deploy |

## Limits and the meter

Defaults live in `private.mcp_public_settings` (one row):

| Limit | Default |
|---|---|
| Calls per caller per minute | 20 |
| Calls per caller per UTC day | 200 |
| Calls from everyone per UTC day | 2,000 |
| Result bytes from everyone per UTC day | 40 MB |
| Request body | 16 KB |
| One result | 64 KB |

A caller is the network address (an IPv6 address counts as its /64). The function hashes it before it leaves the function; the database stores only a second hash made with a salt that changes every UTC day. No address, query or argument is stored or logged. Rate windows older than two days are deleted.

The per-caller limits can be dodged by someone who calls the database function directly with invented caller values. That is why the shared daily ceilings exist: they hold whatever the caller value is, and such a caller reaches only the same public rows.

Worst case at the defaults is about 60,000 tool calls and about 1.2 GB of counted result bytes a month. Each result is sent twice (as text and as structured content), so the network cost is roughly double the counted bytes. **Compare these with the hosting plan's current allowances before switching on;** they were not re-checked for this PR. A refused request still counts as one function invocation on the platform. To stop invocations entirely, delete the deployed function.

The meter is `private.mcp_public_usage_daily`: calls and bytes per day, tool and outcome (`ok`, `not_found`, `invalid_arguments`, `unknown_tool`, `rate_limited`, `over_budget`, `internal_error`). Read it in the SQL editor:

```sql
select usage_day, tool, outcome, calls, bytes_out
  from private.mcp_public_usage_daily
 order by usage_day desc, tool, outcome;

-- Distinct callers today (hashes are kept for two days).
select count(*) from private.mcp_public_rate_windows
 where window_kind = 'day' and window_start = date_trunc('day', now() at time zone 'utc') at time zone 'utc';
```

There is no admin screen for the meter yet.

## Errors

| Situation | What the caller sees |
|---|---|
| Switch OFF | HTTP 503, `This service is switched off.` |
| Over a limit | A tool error: `Too many requests. Try again in N seconds.` or the daily-limit message |
| Unknown or unserved target | A tool error, the same text in both cases |
| Bad arguments | A tool error naming the allowed arguments |
| Unknown tool | JSON-RPC error `-32602` |
| Database failure | A tool error: `The catalog is temporarily unavailable. Try again later.` |

Database error text, stack traces and connection details never leave the server. The database function catches its own failures and returns a fixed code.

## Connecting a host: Claude Code

This is the one host tested. Once the endpoint is live, a person adds it with:

```bash
claude mcp add --transport http learningapp-catalog https://<project-ref>.supabase.co/functions/v1/mcp-public
```

or, for a shared project, in `.mcp.json`:

```json
{
  "mcpServers": {
    "learningapp-catalog": {
      "type": "http",
      "url": "https://<project-ref>.supabase.co/functions/v1/mcp-public"
    }
  }
}
```

No key or sign-in is needed. `claude mcp list` should show `✓ Connected`. Then ask, for example, "Use learningapp-catalog to find the CLEP College Algebra outline and tell me which sources it cites."

Do not publish this page's instructions to learners until the endpoint is live.

## Compatibility record

The endpoint speaks two eras of the protocol on one URL:

- **MCP 2026-07-28**, the current revision: stateless, no handshake, `server/discover`, `tools/list`, `tools/call`, with the required `MCP-Protocol-Version`, `Mcp-Method` and `Mcp-Name` headers and per-request `_meta`.
- **2025-03-26, 2025-06-18 and 2025-11-25**: the `initialize` handshake. No session id is issued.

It does not use sampling, resources, prompts, sessions or server-sent events. `GET` and `DELETE` return 405.

| Check | How | Result (2026-12-02) |
|---|---|---|
| 2026-07-28 request shapes, headers, error codes | `protocol_test.ts`, written from the published specification | Pass |
| Legacy handshake, all three revisions | `protocol_test.ts` | Pass |
| Claude Code 2.0.65 (Windows) connects | `claude mcp add` then `claude mcp list` against the local stand-in | `✓ Connected`. It sent `initialize`, `notifications/initialized` at 2025-06-18, then a `GET` (405, expected) |
| Tool list and tool calls on real data | `curl` in both eras against the stand-in, a local REST layer and a copy of the local database with the switch on | Pass, including the 21st call in a minute being refused |
| A model inside Claude Code calling a tool | Not run | Needs a signed-in session |
| The deployed function on Supabase, switch OFF | `curl` as a guest, both eras, every tool | Refused: 503 every time (see [Deployed switched OFF](#deployed-switched-off-2026-12-02)) |
| The deployed function on Supabase, switch ON | Not run | The switch has never been on in production |

Only Claude Code 2.0.65 is claimed. Other hosts may work; none was tested. That version uses the legacy handshake; the 2026-07-28 path is covered by tests only.

## Trying it locally

```bash
deno run --allow-net=127.0.0.1 --allow-env tool/mcp_public/local_compat_server.ts
claude mcp add --transport http learningapp-local http://127.0.0.1:8787/
claude mcp list
```

The stand-in serves synthetic fixtures by default. Set `MCP_LOCAL_SWITCH=off` to see the refusal. It listens on 127.0.0.1 only and refuses a database address that is not on this machine.

## Tests

| Proves | Where |
|---|---|
| Refused while OFF, nothing written; enabled without release-ready is still OFF; kill switch | `supabase/tests/catalog_public_mcp_pilot_test.sql` |
| Draft, unsourced, pending, draft-version and bad-source targets are not served; no metadata, notes, answer text or ids in any result; exact field lists | same |
| Per-caller minute and daily limits, shared call and byte ceilings, hashed callers, housekeeping | same |
| Output bounds in SQL | same |
| Refused while OFF for every method of both eras; zero database calls when OFF | `supabase/functions/mcp-public/protocol_test.ts` |
| Fields outside the allowlist never leave; worst-case result under 64 KB; errors leak nothing; anonymous key only | same |

Both run in CI (`verify-database` runs the pgTAP file; `verify` runs the Deno tests).

## Deployed switched OFF (2026-12-02)

The migration reached production through the guarded deploy (202 of 202 applied). The function was deployed with `supabase functions deploy mcp-public` from the code on `main` at `67cbd6bd`, which is unchanged since the pilot merged. It is version 1, with the platform JWT check off as `supabase/config.toml` sets it. No switch was changed.

Checked afterwards as a guest, against `https://<project-ref>.supabase.co/functions/v1/mcp-public`:

| Call | Result |
|---|---|
| No key at all: `initialize`, `tools/list`, each of the three tools, and `server/discover` plus a tool call in the 2026-07-28 form | 503 every time, body only `This service is switched off.` |
| The same tool calls with the project's publishable key | 503, same body |
| `GET` | 405 |
| The database front door called directly as a guest, each tool | `{"ok": false, "code": "feature_off"}` |
| The private read functions and the meter, limit and settings tables through the API | 404: not reachable |
| Usage meter and rate windows afterwards | 0 rows, 0 calls |
| The four MCP switches afterwards | all OFF and not release-ready |

No response contained any catalog content. The function's own read of the switch returned 200 in the API log, so it refuses because the switch is OFF, not because its read failed.

Not checked: anything with the switch ON in production; a real AI host against the deployed address.

One thing to re-check before switching on: this project's legacy `anon` key is disabled (a request carrying it gets 401 from the platform), and the function reads `SUPABASE_ANON_KEY`. Its read worked on 2026-12-02. Supabase's documentation now names `SUPABASE_PUBLISHABLE_KEYS` as the variable to read; if the function's read ever starts failing it refuses everything, which is safe but would look like the switch being OFF.

## Going live (owner decision)

1. Done 2026-12-02: the migration was applied with the guarded path (`dart run tool/guarded_supabase_deploy.dart`).
2. Done 2026-12-02: the function was deployed (`supabase functions deploy mcp-public`).
3. Done 2026-12-02: it refuses; a `tools/list` request returns 503.
4. Merge and deploy a reviewed one-line migration that sets `release_ready = true` for `mcp.remote`, and update the first assertion of the pgTAP file, which pins the current OFF state.
5. Switch `mcp.remote` on in `/admin/features`.
6. Connect Claude Code as above, call each tool once, and read the meter.
7. To stop: switch `mcp.remote` off.

## Known limits

- The caller address comes from request headers set by the platform's edge. If a caller can forge them, the per-caller limits weaken and the shared ceilings still hold.
- One admission at a time: each call briefly locks the settings row. Fine at pilot volume, not designed for heavy traffic.
- No admin screen for the meter or the limits.
- Few targets qualify today because few have a recorded source. Recording sources for more targets widens the pilot without code changes.
