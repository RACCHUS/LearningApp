# ANA-006 — Performance baseline

**Status:** Baseline captured 2026-12-01; two database fixes shipped with it. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §10 and §12, ANA-006.
**Measured against:** live site `https://learningapp-2ed8a.web.app` (build of `main` `7e093ddf`, bundle hash `1d9d4c88`), production database at migration `20261201010000`, and the local Docker stack for load.
**Re-run:** `node tool/web_performance_baseline.mjs --profile desktop|mobile --runs 3 [--warm]` and `python tool/supabase_load_baseline.py --api <local API URL> --users 20 --rounds 10 --concurrency 10`. The load script refuses any non-local URL.

Production had no real learner traffic on 2026-12-01 (0 rows in every learner table), so these are lab and synthetic numbers, not real-user (field) data. Use them as the reference point that later changes are compared against.

## 1. Web app (live site, headless Chrome)

Three cold-cache runs per profile, plus warm-cache runs on desktop. Each run loads `/#/learn` as a signed-out visitor, then clicks Library → Progress → Learn → Library → Progress with real input events.

| Metric | Desktop, cold | Desktop, warm | Mobile (slow 4G, 4× CPU), cold | Target (plan §10) |
|---|---|---|---|---|
| First contentful paint | 1.4 – 2.2 s | 1.4 – 1.5 s | 22.6 – 24.0 s | LCP ≤ 2.5 s |
| Largest contentful paint | not reported | not reported | not reported | ≤ 2.5 s |
| Cumulative layout shift | 0 | 0 | 0 | ≤ 0.1 |
| Total blocking time after FCP | 74 – 141 ms | 36 – 40 ms | 1.7 – 2.2 s | — |
| Longest task | 171 – 376 ms | 135 – 140 ms | 678 – 942 ms | — |
| Interaction latency (5 nav clicks) | 40 – 208 ms | 48 – 160 ms | 216 – 1,288 ms | INP ≤ 200 ms |
| Bytes on the wire | 4.87 MB, 46 requests | 2.18 MB, 43 requests | 4.87 MB | — |
| Supabase calls during load | 8 requests, 17 KB | 4 requests, 17 KB | 8 requests, 17 KB | — |
| JS heap after load / after clicks | 36 – 48 / 46 – 66 MB | 46 – 47 / 41 – 65 MB | 34 / 38 – 55 MB | — |

**What a cold load downloads (desktop):**

| File | Size |
|---|---|
| `main.dart.js` (Brotli) | 1.69 MB (7.9 MB decoded) |
| `canvaskit.wasm` (Brotli) | 1.51 MB (5.3 MB decoded) |
| Fallback fonts from `fonts.gstatic.com`: Noto Color Emoji chunks and Noto symbol/text faces, about 10 files | about 1.6 MB |
| Everything else (bootstrap, icons, manifests, KaTeX fonts, Supabase) | under 0.1 MB |

**Reading the numbers**

- **Desktop is healthy.** First paint is under 2.5 s, there is no layout shift, and every measured interaction except one (208 ms) is under the 200 ms INP target.
- **Slow mobile is not.** About 4.9 MB at 1.6 Mbps is about 24 s of transfer, which matches the measured first paint. With a 4× slower CPU, navigation clicks take 0.2 to 1.3 s. Real mid-range phones on good 4G sit between the two profiles.
- **LCP is never reported.** CanvasKit draws the whole UI into a `<canvas>`, which the LCP algorithm does not consider. Use first contentful paint (FCP) as the load metric for this app.
- **Headless artifacts, not user-facing:**
  - Headless Chrome shows the "You are offline" banner, because `connectivity_plus` sees no network information there. The visible browser does not.
  - Interaction timings from a hidden browser pane (1.6 s per click) were discarded, because background pages throttle painting.

**Opportunities, in order of payoff (not done here):**
1. **Fallback fonts (about 1.6 MB).** The first Learn screen uses emoji (🔤 👆 🖼️ 👂 🔊), so Flutter fetches Noto Color Emoji and symbol fonts on first load. Either replace those glyphs with Material icons on the first screen, or bundle a small subset font.
2. **`main.dart.js` (1.7 MB).** More deferred imports for screens not on the first route would shrink it.
3. **Repeat visits** already drop to 2.2 MB thanks to the browser cache. A service-worker precache would make repeat loads mostly offline.

## 2. Database

### Production (read-only, 2026-12-01)

| Item | Value |
|---|---|
| Postgres | 17.4 (aarch64) |
| Database size | 66 MB; largest tables are catalog data (`fields` 6 MB, `external_classification_nodes` 4 MB) |
| Connections | 16 of 60 |
| Cache hit ratio | 99.99 % (tables), 99.93 % (indexes) |
| Slowest learner-facing call | `save_study_reminder`: mean 552 ms, max 616 ms (4 calls). **Fixed below.** |
| Other learner/guest calls | Catalog and target RPCs: mean 42 – 74 ms, max 223 ms |
| Platform overhead | PostgREST schema-cache reloads: `pg_timezone_names` mean 314 ms × 165 calls, column introspection 214 ms × 165. They run on deploy/reload, not per user request. |

### Local load test (Docker on the dev machine)

Synthetic learners, each round: one `record_learner_progress` write plus five reads (the Progress tab rows, review items, learning contexts, the feature snapshot, reset history).

| Load | Requests | Throughput | Errors | p50 / p95 / p99 (worst call) |
|---|---|---|---|---|
| 20 learners × 10 rounds, 10 concurrent | 1,200 | 649 req/s | 0 | 16 / 58 / 184 ms (`record_learner_progress`) |
| 40 learners × 10 rounds, 40 concurrent | 2,400 | 994 req/s | 0 | 34 / 72 / 160 ms (`review_items`) |

Local hardware is not the production instance. Use these to compare changes against each other, not as production capacity.

## 3. Supabase performance advisor (production, 2026-12-01)

| Lint | Count | Action |
|---|---|---|
| `auth_rls_initplan` (WARN) | 123 | **Fixed:** migration `20261201020000` |
| `multiple_permissive_policies` (WARN) | 91 | Not changed. Merging policies changes how access is expressed, so each table needs its own review. |
| `unindexed_foreign_keys` (INFO) | 92 | Not changed. Per plan §10, index only query patterns we can justify; with no traffic there is no evidence yet. |
| `unused_index` (INFO) | 143 | Not changed. With no traffic every index looks unused; re-check once real usage exists. |
| `no_primary_key` (INFO) | 4 | Not changed |

### Fix 1: RLS policies evaluate `auth.uid()` once per query (`20261201020000`)

- **What changed:** 120 policies on 67 public tables called `auth.uid()` / `auth.role()` / `auth.jwt()` directly, so Postgres re-ran the call for every row it checked. Each now wraps the call as `(SELECT auth.uid())`, which the planner evaluates once.
- **Safe for production:** the statements were generated from local policy text, which I verified identical to production (md5 over all 204 public policy definitions).
- **Mechanical proof:**
  - after the migration, the same 204 policies exist;
  - 120 changed;
  - with the wrapper removed, each changed policy's text is identical to the original;
  - no unwrapped calls remain.
- **Guard:** `supabase/tests/ana_006_rls_initplan_test.sql` fails if a future migration adds a per-row `auth.*()` call.
- **Drift removed:** the other 3 warnings came from `lesson_texts_owner_delete/insert/update`. They exist only in production (no migration creates them) and duplicate `lesson_texts_owner_write`, so the migration drops them without changing access.

### Fix 2: `save_study_reminder` timezone check (`20261201030000`)

- **Cause:** the function validated the timezone against the `pg_timezone_names` view, which reads the zone files on every call.
- **Fix:** it now checks a cached copy (`private.known_timezones`, 1,194 names) first, and falls back to the view only when a name is missing from the cache. The set of accepted names is unchanged, and an invalid zone is still rejected.
- **Result:** locally, 54 ms → about 1 ms per call. Production measured 552 ms before.

## 4. Gaps

- **No field data yet.** Real-user INP/FCP needs consented product analytics (ANA-106) and real traffic.
- **Flutter frame timings** (raster/UI thread per frame) were not captured. That needs a profile-mode build and DevTools, not a release web build.
- **Memory** was measured as JS heap only. CanvasKit's wasm memory is not included.
