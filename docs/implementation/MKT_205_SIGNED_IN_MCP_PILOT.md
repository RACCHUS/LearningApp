# MKT-205: signed-in read-only MCP pilot

**Status (2026-12-02):** built and tested as far as it can be without a sign-in server. **Switched OFF and not deployed.** The three switches `ai.external_mcp`, `mcp.remote` and `mcp.personal_read` are OFF and not release-ready. The migration has not been applied to production, the Edge Function has not been deployed, and Supabase's OAuth 2.1 server is disabled in production (checked 2026-12-02: its discovery address answers "OAuth server is disabled"). No Flutter code was added.

**It cannot go live yet.** Two things are not built and one is not tested; see [Before going live](#before-going-live).

This is the second MCP pilot. The first (`MKT_105_PUBLIC_MCP_PILOT.md`) serves public catalog data to anyone. This one lets a learner connect an outside AI assistant to their own account, so the assistant can answer "what am I studying, how much have I done, what is due?".

## What it serves

| Tool | Returns | Limit |
|---|---|---|
| `list_my_goals` | The learner's goals: the name they gave it, its kind, start and last-used dates, archived or not, and the catalog entry it follows (slug, title, version) when that entry is published | 20 goals, names cut at 120 characters |
| `get_my_progress_summary` | Counts: days and minutes active in the last 7 and 30 days, lessons completed, how many concepts sit in each practice band, reviews scheduled, due and completed | One small object |
| `list_my_due_reviews` | How many reviews are due now and in the next 0 to 30 days, by kind of item, with the earliest due dates | Counts only |

Everything is the caller's own. No tool takes an argument that names a person or a row.

## What it never serves

- Another learner's data, by any route.
- Questions, answer options, answer keys, explanations, or the text of a review card. Due reviews are counted, never listed.
- Protected exam items or item statistics.
- A readiness score, a grade, a pass mark or anything presented as an exam result. The practice bands are counts of concepts, labelled as practice activity.
- Email addresses, internal ids, `metadata` columns.
- Writes. The only rows it creates are its own counters. `mcp.write_review` is untouched and nothing here writes study data.

The tools the Phase 0 audit called `get_learner_state` and `get_due_items` are replaced by these three, which return less. `submit_review`, `propose_item_fix`, `explain_item` and `compute_item_analytics` do not exist here.

## How it is built

| Part | File |
|---|---|
| Database gate, identity checks, limits, meter and reads | `supabase/migrations/20261203050000_mkt_205_signed_in_mcp_pilot.sql` |
| Access-token verification | `supabase/functions/mcp-personal/auth.ts` |
| Protocol handling, 401 challenge, sign-in document | `supabase/functions/mcp-personal/protocol.ts` |
| Tool definitions and the output allowlist | `supabase/functions/mcp-personal/tools.ts` |
| Database client | `supabase/functions/mcp-personal/backend.ts` |
| Entry point | `supabase/functions/mcp-personal/index.ts` |
| Local stand-in for host testing | `tool/mcp_personal/local_compat_server.ts` |

Hosting is a Supabase Edge Function inside the existing project. It reads `SUPABASE_URL` and `SUPABASE_ANON_KEY`, which the platform provides, and optionally `MCP_PERSONAL_PUBLIC_URL` and `MCP_ALLOWED_ORIGINS`. It needs no secret and never reads the privileged key; a test fails if the source mentions it.

The protocol code is a separate copy of the public pilot's, on purpose: a change to the public endpoint cannot alter what the signed-in one accepts. The cost is that a protocol fix has to be made twice.

## Order of checks

Each step happens before anything later is touched.

1. **Browser origin.** Only listed origins (none by default).
2. **The sign-in document** (`/.well-known/oauth-protected-resource` under the endpoint's address). Public and the same for everyone.
3. **The access token.** Missing, malformed, expired, wrongly signed, from another issuer, or not issued to an OAuth client: HTTP 401 with a `WWW-Authenticate` challenge and an empty body. No database call has happened, the switches have not been read, and the request body has not been read.
4. **The switches.** Any of the three OFF: HTTP 503 `This service is switched off.` for every method, including the handshake and the tool list.
5. **The protocol**, then the tool.
6. **The database front door** `public.mcp_personal_call`, which repeats the switch check, then checks the caller's session and approval, the limits, and reads.

A caller with no token therefore gets 401, not 503, even while the pilot is OFF. That follows the rule "401 before any database call": reading the switches is a database call. It reveals that the endpoint exists and nothing else.

## The switches

All three must be on and release-ready: `ai.external_mcp` (parent of anything that touches learner data), `mcp.remote` (the endpoint kill switch, shared with the public pilot) and `mcp.personal_read`.

- **Database (the authority).** The first statement of `mcp_personal_call` checks all three with `private.site_feature_enabled`. While any is OFF it returns `feature_off` before it looks at who is calling and before it reads or writes anything. The test proves this for each key on its own, in both OFF forms (disabled, and enabled but not release-ready).
- **Edge Function.** Reads the three keys from the public feature snapshot with the anonymous key, cached for 30 seconds. When it knows the pilot is OFF it does not call the database front door at all.

Switching any one OFF stops tool calls at once. Switching ON takes up to 30 seconds to reach the function. This PR changes no switch. `mcp.remote` is shared: switching it OFF stops both pilots; switching it ON for the public pilot does not start this one.

### Feature control record (FLAG-010)

| | |
|---|---|
| Keys | `ai.external_mcp`, `mcp.remote`, `mcp.personal_read` (all existing; all OFF, not release-ready) |
| Depends on | Supabase Auth OAuth 2.1 server (disabled), the project's asymmetric signing keys (present), Edge Functions, the REST layer, `get_site_feature_snapshot`, and the tables `learning_contexts`, `learner_activity_progress`, `user_concept_state`, `review_items`, `auth.sessions`, `auth.oauth_consents`, `auth.oauth_clients` |
| Safe OFF | 503 from the function; `feature_off` from the database with no read or write |
| Privacy | A learner's own goal names and study counts leave LearningApp for an AI host the learner chose. Stored: call counters per person (kept two days, deleted with the account) and totals per day with no person in them. Nothing is logged about the person, the token, the arguments or the result |
| Cost | No model inference. Function invocations, database reads and network bytes, capped per day. People who sign in through the OAuth server count as monthly active users like any other sign-in |
| Release evidence | The two test files below; a host completing sign-in; the checks in [Before going live](#before-going-live) |

## Who may call

Identity is `auth.uid()`: the user id inside the verified token. Nothing else is consulted. Extra claims, headers, body fields and arguments that name someone else are ignored or refused, and the tests try each.

The database front door then requires, on every call:

| Check | Refusal |
|---|---|
| The token names an OAuth client (`client_id`) | `oauth_client_required`: an ordinary app session cannot use the tools |
| The token's session still exists in `auth.sessions`, belongs to this person and has not ended | `session_ended` |
| That session was created for an OAuth client (`oauth_client_id`), whatever the token claims | `oauth_client_required` |
| The person's approval of that client exists in `auth.oauth_consents` and is not revoked, and the client is not deleted | `access_revoked` |
| The account is not a guest | `guest_not_supported` |

**Revocation.** Supabase's documentation says revoking a client's access invalidates its sessions and refresh tokens at once, and does not say an access token already issued stops working (it is valid for up to an hour). Because the front door looks the session and the approval up on every call, a revoked approval or an ended session stops the next tool call, not the next hour's. The function turns these refusals into 401 so the host sends the person to sign in again.

**Guests are refused.** A guest account has no way to sign in on another device, so there is nothing for a consent screen to authenticate. Supabase's documentation does not say whether a guest can approve an OAuth client; the database refuses guests whatever the answer is. A guest who wants this registers first.

**Row-level security.** `mcp_personal_call` runs with owner rights, because it must read Auth's tables and its own counters. Row-level security therefore does not apply inside it. The isolation is the `user_id = <token's user>` filter in each of the three reads, which no argument can influence, and `supabase/tests/mcp_personal_read_pilot_test.sql` proves it with two learners. The read functions themselves cannot be called by any API role.

## Sign-in (OAuth 2.1)

Read on 2026-12-02 from Supabase's documentation (OAuth 2.1 server, MCP authentication, token security, signing keys) and the MCP specification's authorization pages (2026-07-28, 2025-11-25, 2025-06-18).

What Supabase Auth provides once the owner enables it (it is in beta, on all plans, no extra charge):

- Authorization server at `https://<project-ref>.supabase.co/auth/v1`, with discovery at `/.well-known/oauth-authorization-server/auth/v1`, authorization code with PKCE, and refresh tokens.
- Access tokens that are ordinary Supabase tokens (`role` and `aud` are `authenticated`) plus a `client_id` claim. Lifetime one hour by default.
- Scopes `openid`, `email`, `profile`, `phone` only. **Custom scopes are not supported**, and the documentation says scopes do not limit API access; row-level security does.
- A consent screen that **the app must build** at a path the owner configures, calling `getAuthorizationDetails`, `approveAuthorization` and `denyAuthorization`.
- `getUserGrants` and `revokeGrant` for a "connected apps" screen.

What this endpoint does, as the resource server:

- **No token:** `401` with `WWW-Authenticate: Bearer resource_metadata="<endpoint>/.well-known/oauth-protected-resource"`.
- **Unacceptable token:** the same, plus `error="invalid_token"`.
- **The sign-in document** at that address: `resource`, `authorization_servers` (this project's Auth), `bearer_methods_supported: ["header"]`, `resource_name`. No `scopes_supported` and no `scope` in the challenge, because no scope controls anything here.
- **Token checks**, without calling the database: signature against the project's published keys (ES256 or RS256; never `none` or the shared-secret HS256), issuer, audience `authenticated`, expiry, role `authenticated`, a user id, a session id and a `client_id`. Keys are cached for ten minutes and re-read at most once a minute. If the keys cannot be read, the answer is 503 and nothing is accepted. Production already publishes an ES256 key.
- **Tokens are read from the `Authorization` header only.** A token in the address, a cookie or the `apikey` header is ignored.

Three things differ from what the specification assumes, all because of how Supabase issues tokens:

- **The standard well-known address cannot be served.** The specification's fallback address is on the site root (`/.well-known/oauth-protected-resource/functions/v1/mcp-personal`), which an Edge Function does not control. The document is served under the function's own address and the 401 challenge points to it. The specification tells a host to use the address from the challenge when there is one. A host that ignores the challenge will not find it.
- **Tokens are not bound to this endpoint.** The specification asks a server to check that a token was issued for it (the `resource` parameter, RFC 8707). Supabase does not document that parameter and issues every token for the audience `authenticated`. This endpoint checks issuer, audience and that the token belongs to an approved OAuth client session, which is the most the token allows. See the first item under [Before going live](#before-going-live).
- **The function calls the database with the person's own token.** The specification forbids passing a host's token on to a different service. Here the database is the same project that issued the token and is the audience named in it; it is how row ownership is established without a privileged key. Nothing else receives the token.

## Before going live

In order. The first is a security gate for the whole project, not only for this endpoint.

1. **Confine outside clients' tokens. Not built.** A token Supabase issues to an outside client is an ordinary signed-in token for that learner. The day the OAuth server is enabled, any client a learner approves can call the whole API as that learner: read and write their study data, and call every function a signed-in user can (150 or so; see `docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md`), limited only by row-level security. "Read-only, three tools" would then be true of this endpoint and false of the token. `delete_my_account` already refuses such tokens; nothing else does. Before enabling the OAuth server, add and review one of:
   - a request guard for the REST layer (`pgrst.db_pre_request`) that refuses any token carrying `client_id` unless the request is `rpc/mcp_personal_call`, plus restrictive policies for the storage buckets and a check of the realtime channel, which the guard does not cover; or
   - a custom access-token hook that gives such tokens a database role with no rights except this one function. Supabase's hook documentation lists only `anon` and `authenticated` as role values, so this may not be allowed; it was not tried.

   Either changes how every API request is handled, so it was left out of a change that is meant to do nothing while OFF. It needs its own tests against a running Auth server.
2. **The approval screen. Not built.** A page in the app at the configured path where a signed-in learner sees which assistant is asking and what it will be able to read, and can approve or refuse. Wording to keep: what is shared (goal names and study counts), what is not (questions, answers, other people), that it is optional and nothing in the app depends on it, and how to disconnect. Refusing must be as easy as approving. Whether the Flutter Supabase library exposes the three consent calls was not checked. The page text needs the owner's approval.
3. **A "connected assistants" screen** in Settings to list and revoke approvals (`getUserGrants`, `revokeGrant`). Without it a learner cannot disconnect an assistant themselves.
4. **Decide how hosts register.** Supabase offers manual client registration and optional dynamic registration. The 2026-07-28 specification deprecates dynamic registration in favour of client-identifier documents, which Supabase's documentation does not mention. Manual registration means one client per host, created by the owner. Dynamic registration lets any software register itself.
5. **Owner steps in the Supabase dashboard** (none done; this work must not do them): Authentication → OAuth Server → enable, set the authorization path, choose dynamic registration on or off; check the Site URL; create a client under OAuth Apps if registering by hand.
6. **Test against a running Auth server**, locally first (`[auth.oauth_server]` in `supabase/config.toml`, not changed here): a host completes sign-in; a token it receives passes the checks above; revoking the approval stops the next call; the session and approval rows look as this code expects.
7. Apply the migration with the guarded path, deploy the function (`supabase functions deploy mcp-personal`), check it answers 401 without a token and 503 with one.
8. A reviewed migration setting `release_ready` for the three keys, updating the first assertion of the pgTAP file, which pins the OFF state; then the switches in `/admin/features`.
9. The privacy notice must say that a learner can connect an outside assistant and what it receives.

## Limits and the meter

Defaults live in `private.mcp_personal_settings` (one row):

| Limit | Default |
|---|---|
| Calls per person per minute | 20 |
| Calls per person per UTC day | 200 |
| Calls from everyone per UTC day | 2,000 |
| Result bytes from everyone per UTC day | 20 MB |
| Request body | 16 KB |
| One result | 16 KB |

The per-person limit is keyed on the user id from the token, so it cannot be dodged by changing address. Only admitted calls count toward the shared ceilings; a signed-in person without an approved client is refused and rate-limited but cannot use up the pilot's daily budget for others.

The windows table holds a user id, a window start and a count, for two days. The meter, `private.mcp_personal_usage_daily`, holds calls and bytes per day, tool and outcome, and no person. Read it in the SQL editor:

```sql
select usage_day, tool, outcome, calls, bytes_out
  from private.mcp_personal_usage_daily
 order by usage_day desc, tool, outcome;

-- People who called today.
select count(*) from private.mcp_personal_rate_windows
 where window_kind = 'day' and window_start = date_trunc('day', now() at time zone 'utc') at time zone 'utc';
```

There is no admin screen for the meter. Compare the ceilings with the hosting plan's allowances before switching on; they were not re-checked for this work.

## Account deletion

`private.mcp_personal_rate_windows.user_id` references `auth.users` with `ON DELETE CASCADE`, so the erasure path from ANA-007 removes a person's rows with the account. The test deletes an account through `public.delete_my_account` and checks the rows are gone, that the meter is unchanged (it never held a person), and that a token outliving the account reads nothing and cannot create a counter. ANA-007's standing guard ("every column that names a person has a foreign key") passes with the new table.

## Errors

| Situation | What the caller sees |
|---|---|
| No token, or a token that is not acceptable | HTTP 401 with the challenge, empty body |
| Session ended, approval revoked, client deleted, account deleted | HTTP 401 with `error="invalid_token"` |
| Any switch OFF | HTTP 503, `This service is switched off.` |
| Signing keys cannot be read | HTTP 503, `Sign-in cannot be checked right now. Try again later.` |
| Guest account | A tool error saying guests are not supported |
| Over a limit | A tool error: `Too many requests. Try again in N seconds.` or the daily-limit message |
| Bad arguments, including any that name a person | A tool error naming the allowed arguments |
| Unknown tool | JSON-RPC error `-32602` |
| Database failure | A tool error: `Your study data is temporarily unavailable. Try again later.` |

Why a token was refused is never told to the caller. Database error text never leaves the server.

## Connecting a host

Nothing below works until the pilot is live. Do not publish these instructions before then.

| Host | State | Notes |
|---|---|---|
| Claude Code 2.0.65 (Windows) | **Partly tested, 2026-12-02** | With a token supplied as a header it connects (`✓ Connected`) and completes the 2025-06-18 handshake. Without a token, its health check receives the 401 and reports `✗ Failed to connect`; it did not fetch the sign-in document during that check. **Sign-in through OAuth was not tested** (there is no authorization server to test against) |
| Claude desktop app and claude.ai connectors | Untested | |
| ChatGPT connectors | Untested | |
| Cursor, VS Code and other editors | Untested | |

Expected command once live, untested end to end:

```bash
claude mcp add --transport http learningapp-my-study https://<project-ref>.supabase.co/functions/v1/mcp-personal
```

then `/mcp` inside Claude Code to sign in.

## Compatibility record

The endpoint speaks MCP 2026-07-28 (stateless) and the 2025-03-26, 2025-06-18 and 2025-11-25 handshake on one URL, like the public pilot. Every request must carry the token. It uses no sampling, resources, prompts, sessions or server-sent events. `GET` and `DELETE` return 405, except `GET` on the sign-in document.

| Check | How | Result (2026-12-02) |
|---|---|---|
| 2026-07-28 request shapes, headers, error codes; `cacheScope: private` | `protocol_test.ts`, written from the published specification | Pass |
| Legacy handshake, all three revisions | `protocol_test.ts` | Pass |
| 401 challenge and sign-in document, as the 2025-06-18 and later authorization pages describe | `protocol_test.ts`; `curl` against the stand-in | Pass |
| Claude Code 2.0.65 connects with a header token | `claude mcp add --header`, `claude mcp list` against the stand-in | `✓ Connected` |
| Claude Code 2.0.65 without a token | `claude mcp list` against the stand-in | 401 received; reported as failed to connect; no sign-in attempted by the health check |
| Tool calls on real rows through a REST layer | The stand-in in database mode, in front of a temporary PostgREST on a copy of the local database with the three switches on in the copy only; tokens signed with a test key, rows written by hand to stand for Supabase's session and approval records | Pass: learners A and B each got only their own goals, summary and due counts from all three tools; an app-session token and a revoked approval got 401 `invalid_token`; an argument naming another person was refused; the 21st call in a minute was refused; the meter held counts only |
| A host signing in through Supabase's OAuth server | Not run | The OAuth server is disabled everywhere |
| A token issued by Supabase's OAuth server passing these checks | Not run | Token contents are taken from Supabase's documentation |
| Revoking in Supabase and seeing the next call refused | Not run | The database check is tested with rows written by the test |
| The deployed function on Supabase | Not run | Nothing is deployed |

## Trying it locally

```bash
deno run --allow-net=127.0.0.1 --allow-env tool/mcp_personal/local_compat_server.ts
```

It prints a test token for a synthetic learner, valid for that run only, and serves synthetic answers. Set `MCP_LOCAL_SWITCH=off` to see the refusal. There is no sign-in page in the stand-in. It listens on 127.0.0.1 only and refuses a database address that is not on this machine.

## Tests

| Proves | Where |
|---|---|
| Refused while each of the three switches is OFF on its own, in both OFF forms, with nothing written and the caller not looked at; kill switch | `supabase/tests/mcp_personal_read_pilot_test.sql` (78 checks) |
| App sessions, forged `client_id`, unknown, ended and borrowed sessions, revoked approval, deleted client and guests are refused with a code and nothing else | same |
| Learner A's results contain only A's rows and B's only B's; claims naming B change nothing; every argument naming a person or row is refused; no card text, id, email or score-like field in any result; exact field lists | same |
| Per-person minute and daily limits, shared call and byte ceilings, housekeeping, counters only | same |
| Counters are removed when the account is deleted through `delete_my_account` | same |
| 401 before the switches or the database are touched, for a missing token and 22 kinds of bad token | `supabase/functions/mcp-personal/protocol_test.ts` (32 tests) |
| Refused while OFF for every method of both eras; each switch alone keeps it off; zero database calls when OFF | same |
| The person's token is the only identity sent; no tool has an argument that could name a person; fields outside the allowlist never leave; errors and logs leak nothing; no privileged key | same |

Both run in CI (`verify-database` runs the pgTAP file; `verify` runs the Deno tests).

## Known limits

- Everything about Supabase's OAuth tokens, sessions and consent rows comes from its documentation and from the shape of the Auth tables, not from a running OAuth server. If a real token lacks `session_id` or `client_id`, or a session row lacks its client, every call is refused: it fails closed, and the pilot would not work until the check is corrected.
- One admission at a time: each call briefly locks the settings row. Fine at pilot volume.
- The summary is for the whole account, not per goal.
- Dates are UTC days.
- No admin screen for the meter or the limits.
