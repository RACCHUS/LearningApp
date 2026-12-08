# ANA-010 — Database security and scheduler prerequisites

**Status:** Migration `20261202010000` deployed 2026-12-02. Migration `20261202020000` closes a draft-visibility leak found while re-checking the audit; see [the correction](#correction-draft-visibility-leak). Migration `20261202030000` closes the smaller gaps found by [reading all 149 functions signed-in users can call](#the-149-definer-functions-signed-in-users-can-call). Two settings remain for the owner in the Supabase dashboard; see [Owner actions](#owner-actions). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-010.

The baseline is the Supabase security advisor run against production on 2026-12-02, plus read-only catalogue queries.

## Advisor findings and decisions

| Finding | Before | Decision | After |
|---|---|---|---|
| SECURITY DEFINER views (ERROR) | 2 | Fixed: invoker views over column-scoped definer functions | 0 |
| Function with mutable `search_path` | 10 | Fixed: pinned | 0 |
| GraphQL schema visible to `anon` / `authenticated` | 93 / 133 | Fixed: `pg_graphql` dropped (unused) | 0 / 0 |
| Trigger functions executable by browser roles | 15 | Fixed: EXECUTE revoked | 0 |
| SECURITY DEFINER callable by `anon` | 30 | 5 were triggers (fixed above); 3 now run with the caller's rights; 22 reviewed, see below | 22 |
| SECURITY DEFINER callable by `authenticated` | 159 | 7 triggers and 3 lookups fixed. The rest is the app's RPC surface: [every body was read](#the-149-definer-functions-signed-in-users-can-call), and 4 were tightened | 149 |
| RLS on, no policy (INFO) | 31 | Intended: deny-all tables reached only through definer functions or `service_role` | 31 |
| Anonymous sign-in policies | 121 | Intended: guests are a product feature. Admin paths need an admin role, which no anonymous account holds; analytics needs an eligible, non-anonymous account | 121 |
| Postgres `17.4.1.064` has security patches | 1 | Owner action: upgrade plan below | — |
| Email OTP expiry over 1 hour | 1 | Owner action: set to 3600 s (local `config.toml` already changed) | — |
| Leaked-password protection off | 1 | Not adopted: it needs the paid Pro plan, and the project runs at zero cost (D-16) | 1 |

### SECURITY DEFINER views

Both views exist to show the public slice of tables browsers cannot read in full. A plain `security_invoker` switch would have emptied them:

- `public_educator_verifications`: current verified credentials of active educators, without `credential_reference` or `verified_by`. It shows nothing while `educator_profiles_public_enabled` is off.
- `skill_leaderboard`: verified skill levels of learners who opted in with `show_on_leaderboards`.

Each view is now `security_invoker = true` and selects from a SECURITY DEFINER function in the `api` schema: `api.public_educator_verifications_rows()` and `api.skill_leaderboard_rows()`. Those functions have an empty `search_path` and are not granted to `PUBLIC`. `api` is not an exposed PostgREST schema, so they are not RPCs. Names, columns and rows are unchanged, so the client code is untouched. pgTAP checks the same rows, the hidden columns, and that the base tables stay closed.

### Pinned `search_path`

Ten functions are pinned to `public, extensions, pg_temp`. That is the default resolution without `"$user"`, with `pg_temp` last. One of them, `resolve_taxonomy_lineage`, is SECURITY DEFINER and callable by `anon`, which made it the one with real hijack exposure.

`is_protected_simulation_item` guards the `assessment_items` read policy. Pinning stops Postgres inlining it, which costs about 3 µs per row checked: a full local scan of 526 rows went from 2.5 to 4.2 ms. Practice queries read a handful of items by index, so this was accepted.

### Trigger functions

Trigger functions cannot be called directly. EXECUTE is checked only when a trigger is created, so firing is unaffected. pgTAP proves that an `updated_at` trigger still fires on a learner's write and that the guest lesson limit (a definer trigger) still refuses the sixth lesson. The structural test fails if any trigger function in `public` becomes browser-executable again.

### GraphQL

The app never calls `/graphql/v1`, and production `pg_stat_statements` records no GraphQL query. Dropping `pg_graphql` removes the discoverability findings entirely. Row-level security had already kept their data private. Supabase's event trigger installs a placeholder that answers "pg_graphql extension is not enabled". Re-enable with `CREATE EXTENSION pg_graphql` if it is ever needed.

### Correction: draft-visibility leak

The first version of this document said all 25 definer functions left open to `anon` had been reviewed one by one and were intended. That was wrong: several had been judged by name. Reading every body on 2026-12-02 found functions that ran with owner rights and skipped the visibility rules. Migration `20261202020000` fixes them.

| Function | What it revealed | Fix |
|---|---|---|
| `search_catalog` | Title and description of every target, private drafts included, with no id needed | Runs with the caller's rights |
| `resolve_scope` | Outline of a private or unreleased version by slug or id; title of a private lesson by id | Runs with the caller's rights |
| `resolve_canonical_concept` | Inactive concepts by slug or name | Runs with the caller's rights |
| `get_coverage_matrix` | Objective titles of a private target that has a published version | Checks `private.target_version_content_readable` |
| `get_target_objective_readiness`, `get_target_readiness_coverage`, `get_target_study_estimates` | The same for a target with `is_public` set but still a draft, and for **any** version to any signed-in user | Same check |
| `find_rescue_candidates` | Titles of lessons marked public under a private target | Same check, and candidates need a published public target |

**Exposure in production:** one private draft target, created by a user on 2026-10-16. Its title and description could be found through `search_catalog`, and its single outline item through `resolve_scope`. Production had no private lessons and no unpublished versions. The two functions date from `20261106010000`. The app calls neither; whether anyone else called them was not established.

`private.target_version_content_readable(version)` allows published and retired versions of public, non-draft targets. Otherwise it allows the owner, a reviewer of a review-ready version, a learner enrolled in a retired version, an admin and `service_role`.

### The 22 definer functions `anon` can still call

All bodies were read in production on 2026-12-02. None writes on behalf of a signed-out caller.

- **Row-level-security helpers.** Policies on tables `anon` may read call them, so `anon` must keep EXECUTE: `is_lesson_visible`, `is_target_visible`, `is_target_version_visible`, `is_target_reviewer`, `has_historical_target_version_access` (ignores any user id that is not the caller's own), `exm03_has_protected_binding`.
- **Visibility-checked content reads:** `get_cross_target_shared_concepts`, `get_target_crosswalk_occupations`, and the five in the table above that keep definer rights.
- **Public by nature:** `get_site_feature_snapshot` (feature flags before sign-in), `list_published_contributions` (published only, feature-gated), `resolve_taxonomy_lineage` (official classification history), `quarantined_check_items` (content ids of upheld disputes, no user data), `lesson_replacement` (returns only the id of a lesson marked public in a published version), `get_assessment_questions_for_taking` (question text and options of active assessments, not the answer column), `get_content_freshness` (check dates, checker and sources of published, publicly visible items; feature-gated; added 2026-12-07), `get_readiness_checklists` (published checklist templates, no user data; gated by `learning.readiness_checklists`; added 2026-12-08).
- **Identity-checked:** `get_learner_summary` raises `42501` without a signed-in caller. `grade_assessment_items` and `grade_and_record_assessment_items` grade visible items from server keys, return the key only after an answer, and record only for a consenting signed-in caller.
- **Added after this audit (MKT-105, migration `20261203010000`, not in production yet):** `mcp_public_call`, the front door of the public read-only MCP pilot. Open to `anon` and `service_role`, not to `authenticated`, so the signed-in count below is unchanged. It refuses every call while `mcp.remote` is OFF. When ON it returns only published, source-backed catalog rows, and it is the one function in this list that writes for a signed-out caller: its own rate and usage counters, nothing else (`docs/implementation/MKT_105_PUBLIC_MCP_PILOT.md`).

### The 149 definer functions signed-in users can call

Guests are signed-in users to the database, so this list is also what a guest can call. The 150th, `delete_my_account` (ANA-007), came later and deletes only the caller's own account. All 149 bodies were read on 2026-12-02, along with the private helpers that decide who the caller is and whose rows change. Local and production definitions had the same hash, so reading one was reading the other.

**Added after this audit (MKT-205, migration `20261203050000`, not in production yet):** `mcp_personal_call`, the front door of the signed-in read-only MCP pilot. It is granted to `authenticated` only and takes no user argument: it reads `auth.uid()`, refuses every call while any of `ai.external_mcp`, `mcp.remote` or `mcp.personal_read` is OFF, and otherwise requires a session that belongs to an OAuth client the person approved and has not revoked. It returns only that person's own counts and goal names, and writes only its own rate and usage counters (`docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md`). A token Supabase's OAuth server issues to an outside client is an ordinary `authenticated` token, so every function in this list would be callable with it. Migration `20261209020000` (not in production yet) closes that: the REST layer's pre-request function `api_guard.pre_request` refuses such a token on every request except a call to `mcp_personal_call`, and restrictive policies refuse it in storage and realtime. That document records what was tested and what still has to be checked before the OAuth server is enabled.

**Result:** no function lets one person read or change another person's data, and none gives a learner or guest staff powers.

- **22** are also open to `anon` and are covered above.
- **42** are for staff (admin or moderator). Each refuses a guest and a plain learner with `42501`; the test calls all 42 as both.
- **85** act for the caller. Most read or write rows keyed to `auth.uid()`. Those that take a user id refuse any other id. Those that change a target version refuse anyone but its owner. The rest read shared content, or write to shared boards, where proposals and reports are rate-limited.

Migration `20261202030000` closes five gaps:

| Where | What was possible | Fix |
|---|---|---|
| `get_target_readiness_v2` | With the id of a hidden version, anyone signed in could read how many core concepts it has. It also returned concept names the caller had recorded evidence for | Checks `private.target_version_content_readable`, like the other readiness functions |
| `reset_my_progress` | With its id, the title of a draft flagged `is_public` | Drafts count only for their owner |
| `get_exam_reference_drill_practice` | Practice prompts of an exam taken down after its manifest was published | Same rule as the manifest's read policy |
| `submit_moderation_report` | A report description of any length | At most 1,000 characters (the app's form allows 500) |
| `check_attempt_client_dml` (trigger on `assessment_attempts`) | Inserting an attempt that starts in the future, so a timed result could still count as verified after the limit | A start later than now becomes now |

**Exposure in production:** on 2026-12-02 production had one hidden version, no drafts flagged public, no drill prompts, no timed assessments, no attempts and no reports. Only the first gap could have shown anything, and it needed that version's id.

Accepted as they are:

- **Guests can vote** on community questions and the wanted board, and can propose or report. Limits are per account, and one person can open several guest accounts. Staff decide what is published; votes change only the counts shown and the order.
- **`record_events` trusts the learner's own score** and has no batch limit. It writes only the caller's rows, which feed that learner's own estimates and, if they opted in, the item statistics staff review. Held-out checks are graded by the server.
- **Some functions say whether an id exists** before refusing the caller. Ids are random UUIDs and the answer carries no content.

### Admin checks

`private.is_admin()` is true only when `moderation_roles` holds `admin` for `auth.uid()`. `public.is_admin()` wraps it. Neither is executable by `anon`. It is used by 27 functions and 12 policies, and none of those functions is callable by `anon`. Only an admin can write `moderation_roles`: the INSERT, UPDATE and DELETE policies all require `private.is_admin()`. Production has one admin and no anonymous account holding any role.

## Scheduler (`pg_cron`)

The plan assumed `pg_cron` was available but not installed. In fact it **is installed** in production (`pg_catalog`, v1.6), and has been since the study-reminder work ([STUDY_REMINDERS_WEB_PUSH.md](../deployment/STUDY_REMINDERS_WEB_PUSH.md)). One job, `send-study-reminders`, runs every 5 minutes: 576 successful runs in the last two days and no failures. Browser roles have no access to the `cron` schema.

**Decision (changed 2026-12-04):** analytics has two cron jobs, the 90-day clean-up and the daily checks.

- `purge-expired-analytics` runs `analytics.run_retention()` every day at 05:20 UTC (migration `20261209010000`). It deletes product and prompt-quality events past 90 days, rolls each day up first, fails if anything is left, and notes when it finished. The Operations report shows that time.
- It replaces `.github/workflows/analytics-retention.yml`, which never ran. That job needed a database password stored in GitHub, and it asked for a certificate check without supplying the certificate. The database job needs no password, and nothing leaves the database.
- It was first planned for when collection starts. It runs now, on empty tables, so that it is known to work before anyone can opt in.
- `check-analytics` runs `analytics.run_daily_checks()` at 05:40 UTC (migration `20261212030000`). It refreshes the daily totals and checks that everything adds up ([ANA-403](ANA_403_DAILY_CHECKS.md)).

## Owner actions

These are the only steps that need the Supabase dashboard. Everything else is in the migration.

### 1. Postgres upgrade (maintenance plan)

Production runs `supabase-postgres-17.4.1.064`. The local stack already runs Postgres 17.6 with the full migration chain and pgTAP suite applied, which is evidence the schema works on a newer image.

1. **Before**, I run:
   - the guarded deploy dry run, to confirm 0 pending migrations;
   - a logical dump (`supabase db dump`, schema and data) to a file outside the repository;
   - a record of the `cron.job` definition and the current advisor counts.
2. **Upgrade:** Dashboard → Project Settings → Infrastructure → upgrade. The project is unavailable for a few minutes; the database is small.
3. **After**, I run:
   - the guarded deploy dry run (parity 199/199 or later);
   - the advisor again;
   - a check that `cron.job` is still active and its runs succeed;
   - a web smoke test as a guest and signed in.

**Rollback:** an in-place upgrade cannot be downgraded. The rollback is restoring the pre-upgrade dump into the project or a new one. That is why the dump comes first.

### 2. Email OTP expiry

Dashboard → Authentication → Providers (Sign In) → Email → **Email OTP Expiration: 3600**. The current value is 86400 (24 h). The new value makes confirmation and magic links expire after 1 hour, the Supabase default and recommendation. Local `supabase/config.toml` now matches.

## Tests

`supabase/tests/ana_010_security_advisor_hardening_test.sql` (24 assertions):
- generic guards: no definer views in `public`, no unpinned `search_path` in `public`, no browser-executable trigger functions, no `pg_graphql`;
- the same view rows and columns for signed-out and signed-in callers;
- base tables still closed;
- triggers and the guest lesson limit still enforced.

Three mutations were each caught: a view set back to definer, a trigger function re-granted, and the educator filter loosened.

`supabase/tests/ana_010_catalog_scope_visibility_test.sql` (36 assertions) calls every function in the correction table as a signed-out visitor, another learner and the owner. It checks that private drafts stay hidden, and that public content, retired public versions and the owner's own drafts still work. Six mutations were caught, including a check that always refuses.

`supabase/tests/ana_010_signed_in_definer_audit_test.sql` (28 assertions) covers the signed-in audit:
- a standing guard: any new definer function that signed-in users can call must look at the caller, or be added to the list of reviewed exceptions in that test;
- all 42 staff functions refused for a guest and for a learner;
- functions that take a user id or a target version refused for anyone else;
- the gaps above closed, with public content, retired public versions and the owner's own drafts still working.

The drill function is checked in `exam_reference_drill_presentation_delivery_test.sql`. Eight mutations were caught, including a check that always refuses and a new function with no caller check.

The guard only checks that a function mentions the caller, not that the check is right. A new function still needs its own test.
