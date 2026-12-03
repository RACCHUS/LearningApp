# MKT-302: paid search preparation and the spend ceiling

**Status (2026-12-02):** built and tested. **Switched OFF, and never run against an advertising account or a real spend export.** The switch `marketing.paid_acquisition` is OFF and not release-ready. The approved budget is 0 and no campaign is planned. No advertising account exists.

**In production since 2026-12-02: the spend ceiling only** (migration `20261203040000`, carried by a guarded deploy of everything pending on `main`). Checked that day as a guest, with the public key the web app ships: `paid_acquisition_admit` answered 401 permission denied and the two tables are not reachable through the API (404). Nothing calls the function.

Nothing here can spend money. Nothing here holds advertiser credentials or contacts an advertiser.

## Read this first: what the ceiling cannot do

**The spend ceiling does not control an advertising account.** A campaign switched on in Google Ads spends what that account allows, whatever LearningApp's switch or ceiling says. The controls that do stop it are all at the provider, and all are the owner's:

- every campaign created paused;
- an account spending limit, and a daily budget on each campaign;
- an end date on each campaign;
- a look at the billing page before and after.

The sheet this tool writes repeats these at the top.

## Parts

| Part | File | What it does |
|---|---|---|
| Campaign plan | `public_site/content/paid_acquisition.json` | The approved total and the campaigns. Ships empty, with a total of 0 |
| Checker, sheet, report | `tool/paid_acquisition_plan.py` | Offline. Standard library only |
| Spend ceiling | `supabase/migrations/20261203040000_mkt_302_paid_acquisition_guard.sql` | The one function any future LearningApp code would have to ask before spending. Ceiling 0 |

### The checker

```
python tool/paid_acquisition_plan.py check
python tool/paid_acquisition_plan.py sheet --out build/paid-acquisition-sheet.md
python tool/paid_acquisition_plan.py report --spend spend.csv
```

`check` runs in CI and refuses a plan that breaks any of these:

- **Budget.** The approved total starts at 0. A total above 0 needs `approved_by_owner: true`, a date, and a note of where the owner said so. The planned total (daily budget times days, all campaigns) may not exceed it. An AI assistant never sets `approved_by_owner`.
- **Paused.** Every campaign is written with `status: "paused"`. Switching one on is done by the owner in the ad account.
- **Landing page.** A published, owner-approved page of the public site, of type home, guide or roadmap.
- **Targeting.** Search keywords only. No remarketing, no audience lists, no demographic targeting, under-18s excluded, and no wording aimed at children or school pupils.
- **Ad text.** No promise of passing, no claim to be official or endorsed, and the search-ad length limits (3 to 15 headlines of 30 characters, 2 to 4 descriptions of 90).
- **Length.** At most 90 days.

`sheet` writes a page the owner copies into the ad account by hand. `report` adds up a file with the columns `date,campaign_id,cost_minor,clicks,impressions`, compares it with the plan, and exits with an error when spend is over the approved total. The report counts clicks, not learners: a click is not someone who studied.

### The spend ceiling

`public.paid_acquisition_admit(key, amount, currency, purpose)` is callable by the service role only. It refuses while the switch is OFF, refuses another currency, and refuses any amount that would take the recorded total above `private.paid_acquisition_settings.max_spend_minor`. That value is 0, so it refuses everything. A repeated request with the same key is counted once.

**Nothing calls this function today.** It exists so that any later code that buys advertising has one place it must ask first.

## Feature control record (FLAG-010)

| | |
|---|---|
| Key | `marketing.paid_acquisition` (existing) |
| Depends on | Nothing while OFF. Later: an advertising account, which is outside LearningApp |
| Owner | The site owner. Campaigns, budgets and billing are handled in the ad account |
| Safe OFF | `paid_acquisition_admit` refuses and writes nothing. The checker and sheet still run; they are offline |
| Privacy | No personal data. No tracking parameters are added to landing-page addresses. No conversion tracking is built |
| Cost | None while the ceiling is 0. Advertising is the only item in the marketing plan that spends money |
| Release evidence | The two test files below |

## Tests

| Proves | Where |
|---|---|
| OFF refuses and writes nothing; enabled without release-ready is still OFF; switching OFF refuses at once | `supabase/tests/paid_acquisition_guard_test.sql` (22 checks) |
| Guests and learners cannot ask to spend or read the tables | same |
| A zero ceiling refuses the smallest amount; one unit over is refused; exactly to the ceiling is admitted; a retry is counted once; another currency is refused | same |
| The shipped plan is empty with a zero budget; a budget needs the owner's dated approval; paused only; landing-page, targeting, wording and length rules | `tool/tests/test_paid_acquisition_plan.py` (25 tests) |
| The tool imports nothing that can reach a network and names no credential | same |
| Sheet content; report totals, overspend and unplanned campaigns | same |

Both run in CI.

**Not tested:** anything in a real advertising account, a real spend export (the column names are this tool's own, not Google's), and whether Google accepts the ad text. Google's current length limits and policies were not rechecked for this work: check them before writing a real campaign.

## Not built

- Any connection to an advertising account. Campaigns are typed in by hand from the sheet.
- Conversion tracking. The private conversion model ([MKT-104](../analytics/MKT_104_FIRST_STEPS.md)) shows how many opted-in people start within seven days of choosing a goal. It does not record where anyone came from, so it cannot say whether a click became a learner.
- A screen in the app. The plan, sheet and report are files and commands.

## Going live (owner decisions; not part of this change)

1. Decide a total budget and say so in chat. That is recorded in the plan file with the date.
2. Approve the campaign text. Run `check`, then `sheet`.
3. Open the advertising account. This needs the owner's identity and a payment method.
4. In the account, set the spending limit to the approved total, create each campaign paused with its daily budget and end date, and check the billing page.
5. Switch a campaign on in the account. Export or type up spend weekly and run `report`.
6. To stop: pause the campaign in the account. LearningApp's switch does not do this.

The switch and the database ceiling stay as they are through all of this, because no LearningApp code spends. They would change, by a reviewed migration, only if code that buys advertising were ever written.
