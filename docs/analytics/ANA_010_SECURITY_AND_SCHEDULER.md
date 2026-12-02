# ANA-010 — Database security and scheduler prerequisites

**Status:** Done in the repository 2026-12-02 (migration `20261202010000`). Two settings remain for the owner in the Supabase dashboard; see [Owner actions](#owner-actions). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-010.

The baseline is the Supabase security advisor run against production on 2026-12-02, plus read-only catalogue queries.

## Advisor findings and decisions

| Finding | Before | Decision | After |
|---|---|---|---|
| SECURITY DEFINER views (ERROR) | 2 | Fixed: invoker views over column-scoped definer functions | 0 |
| Function with mutable `search_path` | 10 | Fixed: pinned | 0 |
| GraphQL schema visible to `anon` / `authenticated` | 93 / 133 | Fixed: `pg_graphql` dropped (unused) | 0 / 0 |
| Trigger functions executable by browser roles | 15 | Fixed: EXECUTE revoked | 0 |
| SECURITY DEFINER callable by `anon` | 30 | 5 were triggers (fixed above); 25 reviewed and intended, see below | 25 |
| SECURITY DEFINER callable by `authenticated` | 159 | App RPC surface; each checks its caller; covered by the [security matrix](../testing/DATABASE_SECURITY_MATRIX.md) | 152 |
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

### The 25 definer functions `anon` can still call

These were reviewed one by one in production on 2026-12-02. None writes on behalf of a signed-out caller.

- **Row-level-security helpers.** Policies on tables `anon` may read call them, so `anon` must keep EXECUTE: `is_lesson_visible`, `is_target_visible`, `is_target_version_visible`, `is_target_reviewer`, `has_historical_target_version_access` (ignores any user id that is not the caller's own), `exm03_has_protected_binding`.
- **Public catalogue and content reads:** `search_catalog`, `get_site_feature_snapshot` (feature flags before sign-in), `get_coverage_matrix`, `get_cross_target_shared_concepts`, `get_target_crosswalk_occupations`, `get_target_objective_readiness`, `get_target_readiness_coverage`, `get_target_study_estimates`, `list_published_contributions`, `lesson_replacement`, `find_rescue_candidates` (feature-gated; public lessons or the caller's own), `resolve_canonical_concept` and `resolve_taxonomy_lineage` (read-only), `resolve_scope`, `quarantined_check_items` (content ids of upheld disputes, no user data), `get_assessment_questions_for_taking` (no answer keys).
- **Identity-checked:** `get_learner_summary` raises `42501` without a signed-in caller. `grade_assessment_items` and `grade_and_record_assessment_items` grade from server keys and record only for the caller (grading pgTAP suites).

### Admin checks

`private.is_admin()` is true only when `moderation_roles` holds `admin` for `auth.uid()`. `public.is_admin()` wraps it. Neither is executable by `anon`. It is used by 27 functions and 12 policies, and none of those functions is callable by `anon`. Only an admin can write `moderation_roles`: the INSERT, UPDATE and DELETE policies all require `private.is_admin()`. Production has one admin and no anonymous account holding any role.

## Scheduler (`pg_cron`)

The plan assumed `pg_cron` was available but not installed. In fact it **is installed** in production (`pg_catalog`, v1.6), and has been since the study-reminder work ([STUDY_REMINDERS_WEB_PUSH.md](../deployment/STUDY_REMINDERS_WEB_PUSH.md)). One job, `send-study-reminders`, runs every 5 minutes: 576 successful runs in the last two days and no failures. Browser roles have no access to the `cron` schema.

**Decision:** analytics adds no cron jobs.

- The daily rollup refreshes when an admin reads it ([ANA-107](ANA_107_DAILY_ROLLUP.md)).
- Raw-event retention runs from `.github/workflows/analytics-retention.yml` once the owner activates collection ([ANA-103 runbook](ANA_103_ACTIVATION_AND_RETENTION_RUNBOOK.md)). Its purge rolls each day up before deleting.
- Nothing is collected today, so a schedule would run empty. If collection is activated, scheduling `analytics.purge_expired_product_events()` daily through `pg_cron` is a reasonable replacement for the workflow. It would need a new migration through the guarded path.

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
   - the guarded deploy dry run (parity 197/197 or later);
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
