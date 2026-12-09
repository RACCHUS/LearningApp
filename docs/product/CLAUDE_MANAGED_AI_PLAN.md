# Claude for free AI: plan (v0.1, 2026-12-09)

Status: **plan, waiting for two owner answers (end of this page). Nothing built yet.**

## What exists today (surveyed 2026-12-09 on `main` 01686d69)

| Piece | Where | State in production |
|---|---|---|
| Free AI ("Generate with free AI" on *Create with your AI chat*) | Edge Function `managed-ai-generate` (Gemini, raw REST), admission in SQL (`20261120010000`, child check `20261213150000`) | Switch `ai.managed` **OFF**; no Gemini key set |
| Bring your own key | Browser-side `lib/services/ai/llm_client.dart` | `ai.byok` OFF **and** hard build latch `BYOK_RELEASE_APPROVED` |
| On-device key points | Chrome built-in model, `ai.local_experimental` | No server, no provider |
| Cost tables | `public.usage_quotas` / `public.usage_events` (ECO-00C, `20261021…`–`20261023…`); `private.ai_managed_settings/usage/daily` | Only the `ai_managed_*` tables sit in a live AI path |

So there is **one** server-side AI feature: lesson drafting from the create screen. Its reply already goes through the same structure checks as a pasted reply; it never grades anything.

## Decisions (mine, per "all your calls")

1. **Which feature, which model.** Claude drafts lessons in the existing free-AI flow. Model **Claude Sonnet 5.5** (`claude-sonnet-5-5`), effort `low`, adaptive thinking, `max_tokens` 8192 (same as Gemini; a reply cut at the cap is still returned and the app asks for the rest). Lessons are what learners study, so quality wins over the cheapest model. The model is a server setting with an allow-list (`claude-sonnet-5-5`, `claude-haiku-5-5`, `claude-opus-5-5`), so the owner can drop to **Haiku 5.5** (about 1/20 of the price, faster) without a deploy. No other feature calls Claude in this phase.
2. **Key location.** Edge Function secret `ANTHROPIC_API_KEY` only. Never in Flutter, `.env`, `.env.example` values, the repo, or logs. The owner creates it (ideally in a dedicated Console workspace) and sets it with `supabase secrets set`; I never see or type it.
3. **Provider choice behind the existing path, not a replacement.** `managed-ai-generate` gains a provider step: Claude (new `claude.ts`, official `@anthropic-ai/sdk` via `npm:`) or Gemini (unchanged `gemini.ts`). The browser API, learner button, caps and refunds stay the same. A provider with no key is skipped.
4. **Gate.** New key `ai.managed_claude` in `site_feature_keys.dart` plus an additive `private.site_feature_controls` seed: kind `operational`, **OFF**, `release_ready` false until the walk below passes, depends on `ai.managed`. Server gate in SQL at the call boundary: a new service-role-only `public.ai_claude_reserve` refuses unless `ai.managed_claude` is on, the spend ceiling has room, and the learner is under their Claude cap. It runs after `ai_managed_admit`, so the sign-in, child-profile, outside-client and `ai.managed` checks come along unchanged. OFF path: the function never builds an Anthropic client, so zero calls and zero cost. `python3 tool/verify_feature_registry.py` stays green.
5. **Cost control** (reuses the existing tables; adds only a monthly ledger):
   - **Monthly ceiling** in micro-dollars (`private.ai_claude_settings.monthly_ceiling_micros`, seeded **$0**, so even with the switch ON nothing is spent until the owner sets a number).
   - **Reserve, then settle.** Before each call the worst case (40,000-char prompt and 8,192 output tokens, twice to cover a refusal fallback) is reserved under a row lock in `private.ai_claude_monthly`, so parallel requests cannot overshoot. After the call the real `usage` (summed over `usage.iterations`) is priced from a `private.ai_claude_prices` table and the reservation released. A failed call releases its reservation and refunds the request, as Gemini's path does.
   - **Per-learner:** the existing 10-a-day free-AI cap in `private.ai_managed_usage`, plus a new `claude_requests` column with a Claude cap (default **3 a day**). **Global:** the existing shared daily cap in `private.ai_managed_daily`, plus the monthly ceiling.
   - **Record:** one `public.usage_events` row per call (`service_type 'ai_tokens'`, provider `anthropic`, metadata = model, token counts, cost). Counts only, never prompts or replies. Admin analytics (ANA-108 AI card) gains "Claude spend this month / ceiling".
   - **Provider-side backstop:** the owner sets the same monthly spend limit on the Anthropic Console workspace, which plays the role the no-billing Google project plays for Gemini.
   - **Typical cost per lesson** (about 3k tokens in, 6k out): Sonnet 5.5 ≈ **$0.07**, Haiku 5.5 ≈ **$0.004**. A $5 ceiling is roughly 70 Sonnet lessons or 1,200 Haiku lessons a month.
6. **What learners see at a cap.** If Gemini is set up and has room, the request quietly goes to Gemini, and the reply is labelled with the provider that wrote it. Otherwise: *"Free AI has used this month's budget. It comes back on the 1st. Copy and paste and your own AI chat still work."* (new code `budget`, mapped in `ManagedAiFailure`). Per-learner Claude cap: same fallback, else the existing "used your free requests for today" text.
7. **Honesty and consent.** The first-use dialog names the provider actually used ("Anthropic's Claude" or "Google's Gemini"), keeps the 18+ confirmation and the "no personal details" warning, and says Anthropic does not train on API inputs by default and keeps them for a limited time (wording rechecked against Anthropic's terms before ON). The child-profile block is inherited. The analytics notice is untouched (no new events).
8. **API details.** Refusals: check `stop_reason` first; server-side `fallbacks: "default"` (beta `server-side-fallback-2026-07-01`); a refusal that still comes back maps to the existing `blocked` code. Rate limits (429) map to `rate_limited` (refunded); 401/403/404 to `misconfigured`; 5xx and `overloaded` to `provider_busy`. Streaming from Anthropic inside the function (`.stream().finalMessage()`), to stay within SDK timeouts. No prompt caching in v1: each prompt is a one-off, so there is nothing stable to reuse.
9. **Hard rules kept.** BYOK latch, `ai.byok`, privacy/consent gates and server grading are not touched. Adding Anthropic as a BYOK provider is out of scope.

## Build and test (one PR, batched)

- Migration `20261213360000_managed_ai_claude.sql` (version rule: newest on `main` is `20261213350000`): settings, prices, monthly ledger, `claude_requests` column, `ai_claude_reserve` / `ai_claude_settle` / `ai_claude_release` (service role only), status extension, registry seed.
- Edge Function: `claude.ts` + `claude_test.ts` (injected `fetch`, no network): success, refusal, 429, 401, overloaded, cut-off reply, OFF path makes no request.
- pgTAP `supabase/tests/managed_ai_claude_test.sql`: refused while OFF; refused at $0 ceiling; anon and authenticated cannot call reserve/settle/release; child profile refused; parallel reservations cannot pass the ceiling; settle cannot lower spend below what was recorded; per-learner cap.
- Flutter: failure code, provider label, dialog text; widget tests.
- Full local CI before push (every verify-job step, `flutter test`, `supabase test db`, regenerated security matrix and self-host bundle).
- Local walk as guest and signed in on a separate local stack, with the Edge Function pointed at a local stub Anthropic endpoint (`ANTHROPIC_BASE_URL`): see the `usage_events` and ledger rows land, the cap message appear, and nothing happen with the switch OFF.
- Deploy migration and function through `dart run tool/guarded_supabase_deploy.dart`; switch stays **OFF**.

## Risks

- **Edge Function time limit** (150 s on the free plan). A full 8k-token Sonnet reply may take close to that. If the local measurement is tight: stream the reply to the browser, or default to Haiku 5.5.
- **First real call costs money.** Testing against the real API needs the owner's key and yes; every test before that uses the stub.

## Owner decisions

1. **Monthly spend ceiling.** My suggestion: **$5 a month** (set here and on the Console workspace). The switch does nothing until this is above $0.
2. **Order of providers.** (a) **Claude first**, Gemini only when Claude's budget or cap is used up (better quality, and Anthropic's API terms are easier on privacy than Gemini's free tier), or (b) Gemini first, Claude only once Gemini's free daily quota is gone (spends the least). My suggestion: **(a)**, since Gemini has no key in production today anyway.

Also yours, later: creating the key and setting the secret, and turning `ai.managed` and `ai.managed_claude` ON in production.
