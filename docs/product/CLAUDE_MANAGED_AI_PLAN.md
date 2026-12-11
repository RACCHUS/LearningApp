# Claude for free AI: plan (v0.2, 2026-12-09)

Status: **built 2026-12-09, switch OFF.** Owner answers: $80 ceiling, Claude first, plan renews on the 24th (app cycle starts on the 25th, UTC). The key is set as a Supabase secret. Turning `ai.managed_claude` ON in production still needs the owner's yes. The runbook is in `docs/product/MANAGED_AI_FREE_TIER.md` (Claude section).
v0.2: paid from the owner's Claude Max monthly API credits (below).

## Paying with Claude Max API credits (checked 2026-12-09)

From Anthropic's page [API credits for Max, Ultra, and Team plans](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers) and the [credit terms](https://www.anthropic.com/legal/credit-terms):

- Max includes **$100 of Claude API credit each billing cycle**. Claim it on claude.ai → Settings → Billing → *API credits*: pick the Console organization and accept the credit terms. It is available after 7 days on the plan. The link to an organization can only be changed through support.
- It pays for the Claude API (what this plan uses), not for Claude Code or the Claude apps.
- **Credits that aren't used expire at the end of each billing cycle.** They do not carry over.
- **When the credits run out, API requests stop** ("Your credit balance is too low…") until the next cycle. Usage is never charged to the Max plan, and **no payment method is needed** in the Console. So an organization with no card and no auto-reload cannot spend real money: the provider itself stops at $0 extra, just as the no-billing Google project does for Gemini.
- Credits draw from one balance for the whole linked organization; a workspace spend limit caps one project.
- The credit terms say credits "may only be used by the holder of the Anthropic account". The app calls the API from the owner's account and key, and learners never get credits or a key. That is my reading, not a ruling: no page addresses apps used by other people either way.

What changes in the plan: Claude costs nothing beyond the Max plan the owner already pays for, as long as the organization has **no payment method and no auto-reload**. The app's own ceiling still applies, follows the **credit cycle** rather than the calendar month, and sits below $100, so the app never uses all the credit and something stays for other uses.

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
2. **Key location.** Edge Function secret `ANTHROPIC_API_KEY` only. Never in Flutter, `.env`, `.env.example` values, the repo, or logs. The owner creates it in a **LearningApp workspace** of the Console organization that receives the Max credits, sets that workspace's spend limit to the app ceiling, and sets the key with `supabase secrets set`. I never see or type it. Credits are linked (2026-12-09) to the owner's existing individual Console organization. It has a card on file, which Anthropic charges only for credit purchases, auto-reload and invoices. **Auto-reload is off**, and the Billing page says "API requests will stop when your balance runs out". So keep auto-reload off and buy no credits. The Max credit for this cycle shows $100, expiring 2026-12-24.
3. **Provider choice behind the existing path, not a replacement.** `managed-ai-generate` gains a provider step: Claude (new `claude.ts`, official `@anthropic-ai/sdk` via `npm:`) or Gemini (unchanged `gemini.ts`). The browser API, learner button, caps and refunds stay the same. A provider with no key is skipped.
4. **Gate.** New key `ai.managed_claude` in `site_feature_keys.dart` plus an additive `private.site_feature_controls` seed: kind `operational`, **OFF**, `release_ready` false until the walk below passes, depends on `ai.managed`. Server gate in SQL at the call boundary: a new service-role-only `public.ai_claude_reserve` refuses unless `ai.managed_claude` is on, the spend ceiling has room, and the learner is under their Claude cap. It runs after `ai_managed_admit`, so the sign-in, child-profile, outside-client and `ai.managed` checks come along unchanged. OFF path: the function never builds an Anthropic client, so zero calls and zero cost. `python3 tool/verify_feature_registry.py` stays green.
5. **Cost control** (reuses the existing tables; adds only a monthly ledger):
   - **Ceiling per credit cycle** in micro-dollars (`private.ai_claude_settings.cycle_ceiling_micros`, seeded **$0**, so even with the switch ON nothing is spent until the owner sets a number). The cycle starts on the day of the month the Max plan renews (`cycle_anchor_day`, a setting; the owner's plan renews on the **24th**, so 24) so the ledger matches when the credits refresh.
   - **Out of credit at Anthropic** ("credit balance is too low") is treated like Gemini's daily quota: Claude pauses for everyone until the next cycle starts, and the request is refunded or goes to Gemini.
   - **Reserve, then settle.** Before each call the worst case (40,000-char prompt and 8,192 output tokens, twice to cover a refusal fallback) is reserved under a row lock in `private.ai_claude_monthly`, so parallel requests cannot overshoot. After the call the real `usage` (summed over `usage.iterations`) is priced from a `private.ai_claude_prices` table and the reservation released. A failed call releases its reservation and refunds the request, as Gemini's path does.
   - **Per-learner:** the existing 10-a-day free-AI cap in `private.ai_managed_usage`, plus a new `claude_requests` column with a Claude cap (default **5 a day**). **Global:** the existing shared daily cap in `private.ai_managed_daily`, plus the monthly ceiling.
   - **Record:** one `public.usage_events` row per call (`service_type 'ai_tokens'`, provider `anthropic`, metadata = model, token counts, cost). Counts only, never prompts or replies. Admin analytics (ANA-108 AI card) gains "Claude spend this month / ceiling".
   - **Provider-side backstops:** the workspace spend limit, and the credit balance itself (no card, so requests stop when the credit runs out).
   - **Typical cost per lesson** (about 3k tokens in, 6k out): Sonnet 5.5 ≈ **$0.07**, Haiku 5.5 ≈ **$0.004**. An $80 ceiling is roughly 1,100 Sonnet lessons per cycle, far more than family and friends will use, so Sonnet stays the default.
6. **What learners see at a cap.** If Gemini is set up and has room, the request quietly goes to Gemini, and the reply is labelled with the provider that wrote it. Otherwise: *"Free AI has used this month's allowance. It comes back on {date the next cycle starts}. Copy and paste with any AI chat still works."* (new code `budget`, mapped in `ManagedAiFailure`). Per-learner Claude cap: same fallback, else the existing "used your free requests for today" text.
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
- **Real calls use the credit.** Testing against the real API needs the owner's key and a yes. Every test before that uses the stub; a short real check (a few lessons, well under $1 of credit) comes after.
- **Credits are a plan benefit that Anthropic can change.** If they stop, requests fail with "credit balance too low" and the app falls back or shows the allowance message; nothing is charged, because the organization has no card.
- **One balance per organization.** Anything else using the API in the linked organization draws from the same $100. The app ceiling and the workspace limit keep the app to its share.

## Owner decisions

1. **App ceiling per credit cycle.** My suggestion: **$80 of the $100**, which leaves $20 for anything else in the organization. The switch does nothing until this is above $0.
2. **Order of providers.** My suggestion: **Claude first**, with Gemini only when Claude's allowance or cap is used up. Credits that aren't used expire anyway, Claude writes better lessons, and Gemini has no key in production. The alternative is Gemini first, which only makes sense if you want to keep the credit for something else.
3. ~~Renewal day~~ Answered: the plan renews on the **24th** (next: 2026-12-24).

Yours, when ready, in this order:
1. Claim the credits (claude.ai → Settings → Billing → *API credits*) into a Console organization with **no payment method and no auto-reload**.
2. Create a *LearningApp* workspace with a spend limit and create a key in it.
3. Set the key yourself with `supabase secrets set ANTHROPIC_API_KEY=… --project-ref xzvkdwebtbxlrxagtzlv`.
4. Say yes to the short real check, then to turning `ai.managed`, `ai.managed_claude` and the master switch `ai.claude` ON in production (`ai.claude` added 2026-12-11).
