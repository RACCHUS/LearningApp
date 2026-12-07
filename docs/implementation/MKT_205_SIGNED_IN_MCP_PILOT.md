# MKT-205: signed-in read-only MCP pilot

**Status (2026-12-06):** built, **switched OFF, refusing every request.** The three switches `ai.external_mcp`, `mcp.remote` and `mcp.personal_read` are OFF and not release-ready. Both migrations are in production: the front door refuses, and the rule that [confines an outside assistant's token](#confining-an-outside-clients-token) has been active since 2026-12-03. The `mcp-personal` Edge Function has not been deployed; the two other functions' refusals have been since 2026-12-06. Supabase's OAuth 2.1 server is disabled in production (checked again 2026-12-06: its discovery address answers "OAuth server is disabled"), so no such token can exist there.

**The two app screens are built (2026-12-03) and off:** [approve and disconnect](#the-app-screens). The whole path was walked with them on a local stack running production's Auth version, with a script as the assistant. No real AI host has signed in yet. What is left is in [Before going live](#before-going-live).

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
| Token confinement: request guard, storage and realtime policies, the front door's guard check | `supabase/migrations/20261209020000_mkt_205_outside_client_confinement.sql` |
| Refusal of outside clients in functions that use the privileged key (`managed-ai-generate`, `excel-workbook-check`) | `supabase/functions/_shared/outside_client.ts` |
| Access-token verification | `supabase/functions/mcp-personal/auth.ts` |
| Protocol handling, 401 challenge, sign-in document | `supabase/functions/mcp-personal/protocol.ts` |
| Tool definitions and the output allowlist | `supabase/functions/mcp-personal/tools.ts` |
| Database client | `supabase/functions/mcp-personal/backend.ts` |
| Entry point | `supabase/functions/mcp-personal/index.ts` |
| Local stand-in for host testing | `tool/mcp_personal/local_compat_server.ts` |
| Page Supabase sends people to; passes the request id on to the app | `web/connect-assistant.html` |
| Approval screen, list and disconnect screen | `lib/screens/settings/connect_assistant_screen.dart`, `connected_assistants_screen.dart` |
| Calls to Supabase Auth's consent endpoints; whether the feature is on | `lib/services/account/outside_assistant_service.dart`, `lib/providers/outside_assistant_provider.dart` |

Hosting is a Supabase Edge Function inside the existing project. It reads `SUPABASE_URL` and `SUPABASE_ANON_KEY`, which the platform provides, and optionally `MCP_PERSONAL_PUBLIC_URL` and `MCP_ALLOWED_ORIGINS`. It needs no secret and never reads the privileged key; a test fails if the source mentions it.

The protocol code is a separate copy of the public pilot's, on purpose: a change to the public endpoint cannot alter what the signed-in one accepts. The cost is that a protocol fix has to be made twice.

## Order of checks

Each step happens before anything later is touched.

1. **Browser origin.** Only listed origins (none by default).
2. **The sign-in document** (`/.well-known/oauth-protected-resource` under the endpoint's address). Public and the same for everyone.
3. **The access token.** Missing, malformed, expired, wrongly signed, from another issuer, or not issued to an OAuth client: HTTP 401 with a `WWW-Authenticate` challenge and an empty body. No database call has happened, the switches have not been read, and the request body has not been read.
4. **The switches.** Any of the three OFF: HTTP 503 `This service is switched off.` for every method, including the handshake and the tool list.
5. **The protocol**, then the tool.
6. **The request guard** `api_guard.pre_request`, which the REST layer runs before every request. It lets this one call through and marks it.
7. **The database front door** `public.mcp_personal_call`, which repeats the switch check, requires the guard's mark, then checks the caller's session and approval, the limits, and reads.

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

## The app screens

Off while any of the three switches is off. The app calls Supabase Auth directly (`/oauth/authorizations/{id}`, `…/consent`, `/user/oauth/grants`), because the Flutter library this app uses (`gotrue` 2.13.0) does not have those calls.

**Approval, `/#/connect-assistant`.** Supabase sends the person to the Site URL plus a configured path. The app's routes live after the `#`, so that path must be `/connect-assistant.html`, a small page that moves the request id behind the `#` and drops everything else.

- Reading a request ties it to the account that reads it. So nothing is asked of Auth until the switches are on and a registered person is signed in. Signed out, as a guest, switched off or with a broken link, the screen says so and that nothing was shared.
- It shows the name the assistant gave itself with the words "LearningApp has not checked who runs it", the place the person goes back to, the account, what it could read and what it could not. The name is stripped of characters that hide or reorder text. No picture is loaded from the assistant.
- *Do not connect* and *Connect* are the same kind of button, with refusing first.
- When no answer arrives after a decision, the screen says it does not know and points to the list. It never reports a lost answer as a refusal.
- Someone approved before goes straight back, as Auth decides.
- It opens only `https` addresses, `http` on this computer, and app addresses; never `javascript:`, `data:` or a file.

**Connected assistants, `/#/settings/connected-assistants`.** Lists what the person approved, with the date, and disconnects after a question. The Settings entry shows to registered people while the switches are on. The screen itself ignores the switches, so an approval can always be taken back.

**Text for the owner to approve before this goes live.** It is in the two screens as `assistantCanRead`, `assistantCannot` and the sentences around them. The list says the assistant could read the person's email address, and the name and picture from their Google sign-in, because Auth gives an approved client those whatever this endpoint returns.

Two limits:

- A person who was not signed in has to start again from their assistant after signing in. Google sign-in leaves the page and returns to the start of the app, and a request lasts about ten minutes.
- If the switches are turned off after people have connected assistants, the tools stop, but an approved client can still read the email address from Auth, and the Settings entry is hidden. Turn off the OAuth server in the dashboard as well.

### Walked on 2026-12-03

On a separate throwaway local stack with Auth 2.199.0 (production's version on 2026-12-02), an ES256 signing key like production's, the OAuth server on, all migrations and the three switches on in that database only. The release web build was served with the production security headers. A script played the assistant: it registered itself and used authorization code with PKCE. The stack was deleted afterwards; production was not touched.

| Step | Result |
|---|---|
| Signed out, then as a guest | Told to sign in first; no request to Auth |
| Signed in, *Do not connect* | The assistant got `access_denied`; no approval and no session were created |
| Signed in, *Connect* | The assistant got a code and exchanged it for a token with `client_id` |
| The token on the real `mcp-personal` function (run with Deno on this machine) | All three tools answered. This account had no study, so the answers were empty; real rows were checked on 2026-12-02 |
| The token elsewhere | Reading a table 403. Changing the password, changing the email, adding a second factor and listing approvals: 403, "OAuth client access tokens are not allowed to access this endpoint". Storage lists nothing. Reading `/user` works and shows the email, as the approval screen says |
| Approved before | Straight back to the assistant |
| *Disconnect* in the app | The list is empty; the next tool call 401; refreshing the token refused; `/user` refused |
| Switches off | "Switched off"; no request to Auth; no Settings entry |

## Confining an outside client's token

A token Supabase issues to an outside client is an ordinary signed-in token for that learner, with one extra claim, `client_id`. Supabase has no custom scopes and says scopes do not limit API access. Without a rule, any client a learner approves could call the whole API as that learner: read and write their study data, and call every function a signed-in user can (150 or so; see `docs/analytics/ANA_010_SECURITY_AND_SCHEDULER.md`). "Read-only, three tools" would be true of this endpoint and false of the token.

Migration `20261209020000` adds the rule. It has been in production since 2026-12-03 and changes no switch. A token counts as an outside client's when its `client_id` claim is present and is not null or empty. Every other token (app sessions, guests, the anonymous key, the service key) is untouched. The rule has no switch of its own: it applies whether the pilot is on or off, so a token is never less confined than the pilot is live.

| Where the token could be used | What refuses it | Tested with |
|---|---|---|
| Tables, views, functions and GraphQL (the REST layer) | `api_guard.pre_request`, registered as the REST layer's pre-request function (`pgrst.db_pre_request` on role `authenticator`). HTTP 403 unless the request is `POST /rpc/mcp_personal_call` | pgTAP; a real token through the local gateway |
| Storage | Restrictive policy `outside_client_refused` on `storage.objects`, `storage.buckets` and the upload-bookkeeping tables | pgTAP; a real token through the local Storage API |
| Realtime private channels | The same restrictive policy on `realtime.messages` | pgTAP; a real token through the local Realtime service |
| Realtime database changes | Nothing is published to realtime (checked locally and in production, 2026-12-02). A test fails if a table is published without the policy | pgTAP |
| Free AI generation (`managed-ai-generate`) and the Excel workbook check (`excel-workbook-check`), the two functions that identify a learner by token and then act with the privileged key | Each function refuses the token (403 `outside_client_not_allowed`) before looking anything up | Deno tests; the helper on a real token |
| Account deletion | `delete_my_account` already refused such tokens; the guard now refuses the request first | pgTAP (ANA-007) |

The front door depends on the guard: `mcp_personal_call` answers `guard_not_active` unless the guard ran for that request. If the setting is ever removed, or an API is configured not to read settings from the database, the pilot stops working instead of running unconfined.

### Why this approach

Read on 2026-12-02: Supabase's pages on the OAuth 2.1 server, token security, securing the API, the custom access-token hook, storage access control, realtime authorization and Postgres changes; and PostgREST 14's pages on transactions, configuration and errors.

- **A pre-request guard, not row-level policies on every table.** Supabase's token-security page restricts clients table by table with policies on `client_id`. That leaves the 150 functions open, most of which run with owner rights. One guard in front of the REST layer covers tables, functions and GraphQL, including ones added later.
- **Not an access-token hook that changes the role.** The hook's documented schema allows only `anon` and `authenticated` as the role. A hook is also switched on in the dashboard, so it can be absent without the database knowing, and it runs at every sign-in for every user: a faulty hook would stop everyone signing in.
- **Policies for storage and realtime.** Supabase's page says the pre-request function applies only to the Data API. Both services run a request as the token's role with its claims and decide by row-level security, so a restrictive policy there is the equivalent refusal.
- **The guard lives in its own schema, `api_guard`,** which the API does not expose. The REST layer calls it as the request's role, so `anon`, `authenticated` and `service_role` have `USAGE` and `EXECUTE`; a test fails if one is revoked, because every request from that role would then fail.

### What was run (2026-12-02)

On a separate throwaway local stack (its own database, gateway, REST layer, Auth 2.184.0 with the OAuth server enabled, Storage and Realtime), started from an empty database with every migration. The shared local database and production were not changed. The stack was deleted afterwards.

- **A real outside-client token.** A test host registered itself, a test learner approved it, and Supabase Auth issued the token. It carried `client_id`, `role: authenticated`, `session_id` and `scope`. A real app-session token and a real guest token had no `client_id` key at all.
- **REST layer, through the gateway.** The client token got 403 on a table read, insert, update and delete, on other functions including `delete_my_account`, on GraphQL and on the schema root. It got 200 on `POST /rpc/mcp_personal_call`. With the three switches on in that database only, all three tools answered, and `list_my_goals` returned the goal the learner had just created in the app session.
- **Ordinary sessions.** With the guard on, an app session and a guest each created their profile row and a goal, read it and renamed it; the rows were in the database afterwards. The anonymous key, the publishable key and the service key behaved as before.
- **Refresh and revoke.** A refreshed client token was still confined. After the learner revoked the approval, the next tool call was refused (`session_ended`) and the app session was unaffected.
- **Storage.** With a test bucket open to signed-in users, the app session uploaded, listed, downloaded and signed a link. The client token could not upload, saw no objects and no buckets, and could not download, sign or delete.
- **Realtime.** With a test policy allowing signed-in users, the app session joined a private channel; the client token was refused. Both were refused a database-changes subscription, because nothing is published.
- **Without the guard.** With the setting removed and the REST layer reloaded, the client token read a table (the gap this closes) and the front door answered `guard_not_active`. Putting the setting back restored the refusal without a restart.
- **Cost.** About 14 microseconds per ordinary request, measured in the database.
- **The whole database suite** on that stack: 133 files, 3,066 checks, all passing, in each of the four migration scenarios CI runs (incremental from `main`, hosted-ledger backfill, clean slate, after ingestion).

### Renumbered on 2026-12-03

The migration was written as `20261203070000`. While its pull request waited out a GitHub Actions outage, production moved on to `20261209010000`. The guarded deploy accepts only migrations newer than the live history, so the file, never merged and never applied anywhere, became `20261209020000`. Its SQL is the same except for that number in one comment. The Excel workbook check, which reached `main` in the same period, was given the refusal then.

### In production since 2026-12-03

Applied through the guarded deploy. The same walk as a guest ran before and after with the same results: public reads, guest sign-in, profile, saving, renaming and reading a goal, storage, and deleting the account. The guard runs for guest and signed-in requests, and the storage and realtime policies are there. There were no OAuth clients, approvals or sessions in production.

**On a shared local database:** `pgrst.db_pre_request` is set on the role `authenticator`, which belongs to the whole database server, not to one database. Applying this migration to a copy in the shared local server therefore leaves the setting behind for every other database on it, and that API fails at its next restart because `api_guard` is missing there. Use a separate stack, or afterwards run `ALTER ROLE authenticator RESET pgrst.db_pre_request;` on the shared one.

**The two functions' refusals, deployed 2026-12-06** from `main` at `3ba64f23`: `managed-ai-generate` and `excel-workbook-check` are each at version 2. Since their previous deploys the refusal was the only change to either. Before deploying, their Deno tests passed (125) and both type-checked. Production answered the same requests identically before and after: preflight 204; `managed-ai-generate` without a token 401 `not_signed_in`; `excel-workbook-check` with an empty body 400 `bad_request`. A forged token carrying `client_id` is refused by the gateway (401 `Invalid JWT`) before either function runs, so the refusal itself can only be seen with a real token. Production Auth reported v2.199.0 that day.

### What this does not cover

- **Supabase Auth's own endpoints.** These are not in the database's reach. On Auth 2.184.0 (the local version) the real client token changed the learner's password, enrolled a second factor and signed out every session. A changed password gives an ordinary, unconfined sign-in, so on that version the rule could be walked around. Supabase Auth 2.198.0 (2026-11-13) restricts OAuth client tokens to the OAuth endpoints and reading `/user` (its changelog and source). Production reported 2.199.0 on 2026-12-02. **Run against 2.199.0 on 2026-12-03:** a real client token was refused on the password, the email, a second factor and the list of approvals ([the walk](#walked-on-2026-12-03)). The OAuth server must not be enabled on an Auth version older than 2.198.0, including a self-hosted one.
- **The account's email.** An approved client can read the learner's email address and profile details from Auth (`/user`, `/oauth/userinfo`). That is what approving a client grants, whatever this endpoint returns. The approval screen and the privacy notice must say so.
- **Realtime public channels.** Any holder of the public key can join and send on a public channel, and so can a client token. The app sends nothing on them. Switching off "Allow public access" in the Realtime settings would close this; it is an owner setting and is not needed today.
- **Public storage buckets** are readable without any token. There are none.
- **A function added later** that takes a learner's token and then uses the privileged key must refuse outside clients itself with `isOutsideClientToken`. A Deno test finds such functions by their source and fails if one does not; a function that identifies learners in a way the test does not recognise would be missed.

### If the guard misbehaves

The guard runs on every API request, so a fault in it would affect the whole app. It reads three settings, writes nothing and touches no table. To remove it, a follow-up migration through the guarded path:

```sql
ALTER ROLE authenticator RESET pgrst.db_pre_request;
NOTIFY pgrst, 'reload config';
```

The REST layer picks the change up without a restart (run both ways on the throwaway stack). With the guard removed the front door refuses every call, so the pilot is off as well.

## Before going live

In order.

1. **Confine outside clients' tokens. In production since 2026-12-03; the two functions' refusals since 2026-12-06** (production Auth v2.199.0 that day). Still to do when the OAuth server is enabled: confirm production still runs Auth 2.198.0 or later. With the first real token there, repeat the 403 checks from [the walk](#walked-on-2026-12-03).
2. **The approval screen. Built 2026-12-03, off.** The owner approved its text on 2026-12-03, as shown in a screenshot of the screen. A change to that text needs a new approval. In the live app since the release of 2026-12-03, where it says connecting is switched off (checked signed out that day).
3. **The "Connected assistants" screen. Built 2026-12-03, off.** The owner approved its introduction and the disconnect question on 2026-12-03, and was told of the short status messages. In the same release.
4. **Decide how hosts register.** Supabase offers manual client registration and optional dynamic registration. The 2026-07-28 specification deprecates dynamic registration in favour of client-identifier documents, which Supabase's documentation does not mention. Manual registration means one client per host, created by the owner. Dynamic registration lets any software register itself.
5. **Owner steps in the Supabase dashboard** (none done; this work must not do them): Authentication → OAuth Server → enable, set the authorization path to `/connect-assistant.html`, choose dynamic registration on or off; check that the Site URL is the live app's address (Auth also refuses approvals sent from any other address that is not in the redirect list); create a client under OAuth Apps if registering by hand.
6. **Test against a running Auth server: done locally on 2026-12-03 with a script as the host.** Still to do: a real AI host signing in.
7. Deploy `mcp-personal` (`supabase functions deploy mcp-personal`; the other two functions' refusals are deployed), check `mcp-personal` answers 401 without a token and 503 with one.
8. A reviewed migration setting `release_ready` for the three keys, updating the first assertion of the pgTAP file, which pins the OFF state; then the switches in `/admin/features`.
9. The privacy notice must say that a learner can connect an outside assistant and what it receives. Done: the owner approved this text on 2026-12-03, and it is §2.7 of `docs/legal/PRIVACY_POLICY.md`:

   > **Outside AI assistants you connect**: if you connect an outside AI assistant to your account, it can read the names of your goals with their dates, counts of your study and of the reviews that are due, your email address, and the name and picture from your Google sign-in. It cannot read questions, your answers, notes or cards, or change anything. Nothing is shared unless you connect one. The company that runs the assistant handles what it reads under its own privacy policy. You can disconnect it at any time in Settings; that stops new reading and does not take back what it already has. We keep counts of its requests linked to your account for two days, and totals without you in them.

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
| Database failure, or the request guard is not active | A tool error: `Your study data is temporarily unavailable. Try again later.` |
| An outside client's token used anywhere else in the API | HTTP 403 from the REST layer; nothing from storage or realtime |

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
| A host signing in through Supabase's OAuth server | A script as the host, with the app's own screens, on Auth 2.199.0 ([the walk](#walked-on-2026-12-03)) | Pass. No real AI host has signed in |
| A token issued by Supabase's OAuth server passing the database checks | A throwaway local stack with Auth 2.184.0 and the OAuth server enabled; switches on in that database only | Pass: the session and approval rows were as the front door expects and all three tools answered. The Edge Function was not in this run: local Auth signed with a shared secret, which the function refuses by design. With an ES256 key on 2026-12-03 the function accepted the token and all three tools answered |
| Revoking in Supabase and seeing the next call refused | The same stack: the learner revoked the grant through Auth; again on 2026-12-03 with the app's *Disconnect* | Pass: the next call got `session_ended`, and 401 from the function |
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
| The guard is installed and every API role can run it; an outside client's token is refused on table reads and writes, other functions, GraphQL and the schema root, and passes only on the front door; app sessions, guests, the anonymous key and the service key pass everywhere; the front door refuses a call the guard did not see; storage and realtime policies refuse the token; nothing is published to realtime without the policy; no switch changed | `supabase/tests/mcp_outside_client_confinement_test.sql` (49 checks) |
| An outside client's token is recognised and no other; both functions that use the privileged key make the check | `supabase/functions/_shared/outside_client_test.ts` (6 tests) |
| The Excel workbook check refuses such a token before asking anyone | `supabase/functions/excel-workbook-check/handler_test.ts` |
| The app's calls to Auth, its refusals and lost answers; names and addresses made safe | `test/services/outside_assistant_service_test.dart` |
| The two screens: nothing sent while off, signed out, as a guest or with a bad link; approve, refuse, approved before, disconnect; a small screen with large text; the Settings entry | `test/screens/settings/outside_assistant_screens_test.dart` |
| The forwarding page passes on the request id and nothing else | `test/web/connect_assistant_test.js` |

All run in CI (`verify-database` runs the pgTAP files; `verify` runs the Deno and Flutter tests).

## Known limits

- Supabase's OAuth tokens, sessions and consent rows were checked against local OAuth servers on Auth 2.184.0 and 2.199.0, not in production. If a real token there lacks `session_id` or `client_id`, or a session row lacks its client, every call is refused: it fails closed, and the pilot would not work until the check is corrected.
- The front door is reachable only at `POST /rpc/mcp_personal_call` exactly as the REST layer reports the path. If a hosting change alters that path, the guard refuses the call: the pilot stops, nothing is exposed.
- One admission at a time: each call briefly locks the settings row. Fine at pilot volume.
- The summary is for the whole account, not per goal.
- Dates are UTC days.
- No admin screen for the meter or the limits.
