# Federal jobs from USAJOBS (next steps NS-8): owner setup

**Status (2026-12-10):** built, switch `content.federal_jobs` **OFF**. It waits for
the owner's free USAJOBS key and the owner's yes on its words and privacy
sentence (plan `LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md` §15).
Until then the occupation page shows nothing new and the function refuses
every request without contacting USAJOBS.

## What it does

The occupation page shows up to five open federal jobs that anyone may apply
to, for the occupation's title, with a link to each posting and to the full
search on usajobs.gov. The `usajobs-search` Edge Function sends only the
career's name to USAJOBS, keeps only links to usajobs.gov, and stores nothing.
It uses no privileged Supabase key. Cost: none (USAJOBS is free; calls stay in
the Edge Function free tier; answers are cached 30 minutes).

## One-time setup (about 10 minutes)

1. **Request a key** at <https://developer.usajobs.gov/apirequest/> with the
   email address you want USAJOBS to contact. The key arrives by email. It is
   free; read the [terms](https://developer.usajobs.gov/guides/terms-of-service).
2. **Store it as function secrets** (never in `.env` or the app):
   ```powershell
   supabase secrets set USAJOBS_API_KEY=<the key> USAJOBS_USER_AGENT=<the email you registered with> --project-ref xzvkdwebtbxlrxagtzlv
   ```
   USAJOBS requires the registered email as the `User-Agent` header.
3. **Deploy the function** (from an up-to-date `main`):
   ```powershell
   supabase functions deploy usajobs-search --project-ref xzvkdwebtbxlrxagtzlv
   ```
   It is configured with `verify_jwt = false` in `supabase/config.toml`
   because guests may ask too; the switch is its gate.
4. **Check it while still off:** a POST with `{"keyword":"Registered nurse"}`
   answers `503 {"code":"off", ...}`.
5. **Turn on** `content.federal_jobs` (Admin → Features, or a reviewed
   activation migration through the guarded deploy), after the owner's yes on
   the words and privacy sentence. Open an occupation page (for example
   `/taxonomy/occupation/29-1141.00`) as a guest and signed in.

## Answers

| Answer | Meaning | What the learner sees |
|---|---|---|
| `200 {jobs, total, search_url}` | Listing | Up to five jobs and *See all on USAJOBS* |
| `503 off` | Switch off | Section hidden (the app checks the switch too) |
| `503 not_configured` | Secrets missing | "The federal job list isn't available here right now" and the link |
| `502 upstream` | USAJOBS refused or timed out (8 s) | Same as above |
| `400 bad_keyword` | Not a career name (2–80 letters, digits, spaces, `.,'&()/-`) | Same as above |

## Turning it off

Switch `content.federal_jobs` OFF. The next call is refused before USAJOBS is
contacted. To retire the key, `supabase secrets unset USAJOBS_API_KEY USAJOBS_USER_AGENT`.
