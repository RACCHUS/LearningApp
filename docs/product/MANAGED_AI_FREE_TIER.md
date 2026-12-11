# Free AI (Gemini free tier): runbook

**What learners see:** in *Create with your AI chat*, signed-in learners get **Generate with free AI** above *Copy prompt*.
- The first time, they confirm they are 18 or older.
- The reply goes through the same checks, quality tips and redo flow as a pasted reply.
- The screen shows how many free requests they have left today.
- When the free allowance runs out, the button turns off and says so. Copy and paste and *Use your own API key* keep working.

Switch: `ai.managed`. It is **off**, and `release_ready` is true, so the owner can turn it on in the admin panel.

## How it stays free and safe

| Rule | Where |
|---|---|
| The Gemini key never reaches the browser | Secret `GEMINI_API_KEY` in the Edge Function `managed-ai-generate` |
| $0 ceiling | Use a key from a Google AI Studio project **without billing**. Google then stops at the free quota instead of charging |
| Switch off means zero calls | `public.ai_managed_admit` refuses before any provider call |
| Signed-in learners only | The function checks the user's JWT |
| Not for outside assistants (MKT-205) | A token issued to an outside OAuth client is refused with 403 before anything is counted (`supabase/functions/_shared/outside_client.ts`) |
| Per-learner cap (default 10 a day) | `private.ai_managed_settings.per_user_daily_limit` |
| Shared cap (default 200 a day) | `shared_daily_limit`. Reaching it pauses free AI for everyone until the next reset |
| Gemini says the daily quota is used up | `429 RESOURCE_EXHAUSTED` with a per-day quota pauses free AI until the next **midnight Pacific**, when Gemini resets daily quotas |
| Short per-minute limits | Refunded and retried once in the app (wait of 30 s or less) |
| Failed calls don't count | Anything other than a quota stop is refunded |
| No content stored | Only daily counts are stored. Prompts and replies are never logged |

Keep the shared cap a little below your project's real free requests-per-day for the model (shown in AI Studio's rate-limit page), so learners see the friendly pause before Google's hard stop.

## Turn it on (owner)

1. In Google AI Studio, create an API key in a project with **no billing account** linked.
2. Set the secret:
   ```
   supabase secrets set GEMINI_API_KEY=... --project-ref xzvkdwebtbxlrxagtzlv
   ```
   Optionally set `GEMINI_MODEL` (default `gemini-flash-latest`).
3. Deploy the function:
   ```
   supabase functions deploy managed-ai-generate --project-ref xzvkdwebtbxlrxagtzlv
   ```
4. Deploy migration `20261120010000` with the guarded deploy (`dart run tool/guarded_supabase_deploy.dart`).
5. Optionally tune the caps. For example:
   ```sql
   update private.ai_managed_settings set shared_daily_limit = 150;
   ```
   Do this through a reviewed migration, or as the owner in the SQL editor.
6. Turn `ai.managed` on in the admin panel. Turn it off there to stop free AI at once.

## Google's terms (read 2026-11-19; recheck before turning on)

- The Gemini API terms require users to be 18 or older, and forbid use in a service directed at, or likely to be accessed by, people under 18. The app asks every learner to confirm they are 18+ before the first use. Whether the app as a whole meets the "likely to be accessed" test is the owner's call.
- On the free tier, Google may have people review prompts and use them to improve its products. The app warns learners not to include personal details.
- The free tier is not for users in the EEA, Switzerland or the UK, and Google describes the API as for developers, "not for consumer use". These are business risks the owner accepts by turning this on.

## Claude (Anthropic), paid from the Max API credit

Switch: `ai.managed_claude` (needs `ai.managed` too). It is **off**. Plan and decisions: `docs/product/CLAUDE_MANAGED_AI_PLAN.md`.

With both switches on, free AI asks **Claude Sonnet 5.5** first and Gemini only when Claude can't answer (`private.ai_claude_settings.provider_order`). Learners see the same button. The first-use notice names Anthropic, and each reply says which AI wrote it.

| Rule | Where |
|---|---|
| The key never reaches the browser | Secret `ANTHROPIC_API_KEY`, set with `tool/set_anthropic_secret.ps1` (hidden input) |
| No real money | The key is in the *LearningApp* workspace of the Console organization that receives the Max credit ($100 each cycle). That organization has auto-reload off, and requests stop when the credit runs out |
| Switch off means zero calls | `public.ai_claude_reserve` refuses before any request, and the function never builds an Anthropic request (`providers.ts`) |
| Spend ceiling, $80 a credit cycle | `cycle_ceiling_micros`. The worst case is reserved before each call and the real usage settled after, so parallel calls can't pass it. When it is reached, Claude pauses until the next cycle and Gemini answers if it is set up |
| Cycle follows the credit | The Max plan renews on the 24th, and the app cycle starts on the 25th, UTC (`cycle_anchor_day`) |
| Credit or spend limit used up at Anthropic | "Credit balance is too low", a Console spend limit (organization or workspace, 400), a billing problem (402) or the tier's monthly cap (`enforced_spend_limit_reached`) pauses Claude for 6 hours, then the next request tries again. A refused request costs nothing |
| Per-learner Claude cap (default 5 a day) | `per_user_daily_limit` in `private.ai_claude_settings`, counted in `private.ai_managed_usage.claude_requests`, inside the existing 10-a-day free-AI cap |
| Children never reach Claude | `ai_claude_reserve` refuses child profiles, as `ai_managed_admit` does |
| What is stored | One `public.usage_events` row per call: models, token totals, cost. Never prompts or replies |
| Model and effort | `model` (Sonnet 5.5, Haiku 5.5 or Opus 5.5) and `effort` (low by default) in `private.ai_claude_settings`; no deploy needed to change them |

**See the spend** (as an administrator, in the SQL editor or the app's database client): `select public.ai_claude_admin_summary();` gives the switch, model, cycle, ceiling, spent, in flight and any pause.

**Change a setting**, for example a $50 ceiling or Haiku: through a reviewed migration, or as the owner in the SQL editor:
```sql
update private.ai_claude_settings set cycle_ceiling_micros = 50000000, updated_at = now();
update private.ai_claude_settings set model = 'claude-haiku-5-5', updated_at = now();
```

**Replace the key:** create a new key in the LearningApp workspace, run `tool/set_anthropic_secret.ps1`, then delete the old key in the Console.

**Turn it on (owner's yes needed):**
1. Deploy the migration with the guarded deploy and the function with `supabase functions deploy managed-ai-generate`.
2. Turn `ai.managed`, `ai.managed_claude` and the master switch `ai.claude` on in `/admin/features`. `ai.claude` covers every Claude use: free AI needs it since 2026-12-11 (migration `20261213580000`).
3. Make one real request yourself, and check that `ai_claude_admin_summary` shows its cost (a few cents). If anything looks wrong, switch `ai.managed_claude` off.

To stop it at once, turn `ai.managed_claude` off; Gemini keeps working. Turning `ai.claude` off stops every Claude use, the content builder included. Without the database: disable the key in the Console.
