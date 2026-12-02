# MKT-103 and MKT-204: voluntary support and the support summary

**Status (2026-12-02):** built and tested. **Switched OFF.** The switch `support.donations` is OFF and not release-ready, the Edge Function has not been deployed, no payment page is set, and no payment account exists. **None of it has been run against a real Stripe account.**

**In production since 2026-12-02: the database part only** (migrations `20261203030000` and `20261203060000`, carried by a guarded deploy of everything pending on `main`). Checked that day as a guest, with the public key the web app ships: `get_support_link` answered `{"enabled": false}`; `support_record_event`, `admin_support_summary`, `admin_support_ledger` and the three cost functions answered 401 permission denied; the tables are not reachable through the API (404). Not checked in production: anything signed in as a learner or as an admin.

While the switch is OFF a learner sees nothing new. An admin sees one new icon in the Cost & Observability console, leading to a screen that says support is switched off and nothing is recorded.

## What it does when switched on

1. Settings shows one entry, **Support LearningApp**. It opens a payment page hosted by Stripe, outside the app. Nothing asks for money anywhere else: not in Learn, Library, Progress or a study session, and there is no prompt or reminder.
2. LearningApp never sees a card, name, email or address. Stripe collects them on its own page.
3. After a payment, refund or dispute, Stripe calls the Edge Function `support-webhook`. The function checks Stripe's signature and records the amount, currency, time and Stripe's ids.
4. An admin reads the totals at `/admin/support`.

Contributing unlocks nothing. The entry's text says it is a voluntary contribution, not a charitable donation, and not tax-deductible. Keep that wording unless a legally eligible charity receives the money.

## Parts

| Part | File |
|---|---|
| Tables, switch checks, record and summary functions | `supabase/migrations/20261203030000_mkt_103_support_ledger.sql` |
| Signature check and event mapping | `supabase/functions/support-webhook/stripe.ts` |
| Request handling | `supabase/functions/support-webhook/handler.ts`, `index.ts` |
| Settings entry | `lib/widgets/support/support_link_tile.dart`, `lib/providers/support_provider.dart` |
| Admin screen | `lib/screens/governance/support_summary_screen.dart` (`/admin/support`) |
| Cost entry on the admin screen | `supabase/migrations/20261203060000_mkt_204_operating_cost_entry.sql`, `lib/widgets/support/operating_costs_card.dart` |

## The switch

`support.donations` is checked in the database, which is the authority:

- `get_support_link` returns no address while OFF, or while no payment page is set.
- `support_record_event` records nothing while OFF and answers `feature_off`. The function then answers Stripe with 503, and Stripe retries later, so a short switch-off loses no record. Stripe's documentation (read 2026-12-02) says it retries for up to three days in live mode, and three times over a few hours in a sandbox. A longer switch-off does lose records: compare with Stripe's own list afterwards.
- The app asks for the link only when the public snapshot says the switch is on. OFF means no request at all.

The switch is seeded `enabled = false, release_ready = false`. The admin panel cannot turn on a key that is not release-ready, so going live needs a reviewed migration as well. This change alters neither value.

**Switching OFF hides the link and stops recording. It does not cancel anyone's recurring payment and does not refund anyone.** Do both in Stripe.

### Feature control record (FLAG-010)

| | |
|---|---|
| Key | `support.donations` (existing, kind `release`) |
| Depends on | Stripe Payment Links and webhooks; Supabase Edge Functions; `get_site_feature_snapshot` |
| Owner | The site owner. Refunds, cancellations and disputes are handled in Stripe |
| Safe OFF | No link, no request from the app, nothing recorded; earlier records stay readable by admins |
| Privacy | No personal data stored. The ledger has no user column. The function reads only amount, currency, time, ids and whether the event is live |
| Cost | No monthly fee. Stripe takes its fee from each payment. One function call per Stripe event |
| Release evidence | The three test files below; one real test-mode payment and refund before going live |

## What is recorded

| Stripe event | Recorded as |
|---|---|
| `charge.succeeded` (paid and captured) | payment |
| `charge.refunded` | refund. Stripe sends the running total for the charge; only the increase is added, so partial refunds are not counted twice |
| `charge.dispute.funds_withdrawn` | money taken back by a dispute |
| `charge.dispute.funds_reinstated` | money returned after a dispute |
| `customer.subscription.created` / `.deleted` | a recurring contribution started or ended (count only) |

Every other event is acknowledged and ignored. `checkout.session.completed`, `payment_intent.succeeded` and `invoice.paid` are ignored on purpose: each describes a payment that `charge.succeeded` already reports.

A repeated event is recorded once (Stripe's event id is unique in the ledger). Test-mode events are stored but never added to any total. Currencies are never added together.

## What is not recorded

- **Stripe's fees.** They are not in these events. No figure on the admin screen is what reached the bank; the screen says so.
- Dispute fees, payouts to the bank, and tax.
- Who paid. There is no way to thank, list or contact a contributor from LearningApp.
- Sponsor or paid-link income (nothing is connected).

## Recorded costs

An admin types costs in on the same screen, `/admin/support`, under **Recorded costs**: the month, a category, the amount, the currency and an optional note. The summary then shows each month's support less its recorded costs.

- **Nothing checks a figure against a bank statement or an invoice.** The screen says so. The figures are what an admin typed.
- An entry is never edited. A mistaken one is removed with a reason of at least 8 characters: the totals stop counting it, and the entry and the reason are kept in `private.operating_cost_removed`. Then the right figure is added as a new entry.
- The server refuses anyone who is not an admin, a month after next month or before 2024, an unknown category, an amount of 0, and an amount above 1,000,000.00 (a guard against a slipped decimal point).
- No person is stored with an entry or a removal.
- Cost entry does not depend on the `support.donations` switch. It is admin-only bookkeeping: no learner sees it and it calls no outside service.

Files: `supabase/migrations/20261203060000_mkt_204_operating_cost_entry.sql`, `lib/widgets/support/operating_costs_card.dart`. The table is empty.

## Limits to know

- **Use a Stripe account, or at least a webhook endpoint, that receives only LearningApp support payments.** Every captured charge the endpoint reports is counted as support.
- Only Stripe is supported. Another provider needs its own function and a new allowed value in the ledger.
- The payment page must be a Stripe payment link. The database refuses any other address, and the app checks again. `https://buy.stripe.com/...` is the host Stripe's documentation names (read 2026-12-02). `https://donate.stripe.com/...` is also accepted, from memory of Stripe's pay-what-you-want links; the documentation read for this work does not mention it. A payment link on a custom domain is refused and would need a migration to allow.
- The function holds one signing secret. Stripe gives test mode and live mode different secrets, so testing in test mode means setting the test secret first and replacing it with the live one afterwards.
- The signature scheme, retry periods, event names and charge fields were checked against Stripe's documentation on 2026-12-02. Recheck before going live.
- Whether a payment is one-time or recurring is not stored per payment; only starts and cancellations are counted.
- A refund that arrives while the switch is off is not recorded unless Stripe is still retrying when it comes back on.

## Tests

| Proves | Where |
|---|---|
| OFF returns no link and records nothing; enabled without release-ready is still OFF; kill switch | `supabase/tests/support_ledger_test.sql` |
| Guests and learners cannot record or read; only admins read the summary and ledger | same |
| Replay recorded once; partial refunds; test-mode and second-currency handling; cost rows; link host rule | same |
| Signature per Stripe's documented scheme; wrong secret, altered body, stale timestamp, malformed header refused | `supabase/functions/support-webhook/webhook_test.ts` |
| Nothing personal kept or logged; ignored event types; no database call before the signature holds or without a secret | same |
| Settings entry absent while OFF, no server request while OFF, only Stripe addresses accepted | `test/widgets/support/support_link_tile_test.dart` |
| Admin screen figures, currencies apart, the fees caveat | `test/screens/governance/support_summary_screen_test.dart` |
| Only admins record, list and remove costs; bad input refused; a removed entry leaves the totals and stays in the record | `supabase/tests/operating_cost_entry_test.sql` |
| The cost form sends cents, catches a bad month, currency or amount before any request, and shows a server refusal | `test/widgets/support/operating_costs_card_test.dart` |

All run in CI.

**Walked end to end on 2026-12-02** on a throwaway copy of the local database: the function's own code, a real REST layer and the real database functions, with requests signed by a made-up secret. Switched off, a signed payment got 503 and no row was written. Switched on in the copy: a payment was recorded, the same event again was not recorded twice, a wrong secret got 400, refunds of 200 and then a running total of 500 were stored as 200 and 300, an ignored event type was acknowledged without a row, a guest received the payment page address, and a guest calling the record function directly was refused.

**Not tested:** a real Stripe event, a function deployed on Supabase, the entry inside the full Settings screen in a browser, and the cost form in a browser against a real database (its server functions and its screen were tested separately).

## Going live (owner decisions; not part of this change)

1. Decide who legally receives the money and what the terms and refund policy say (plan §16). Open the Stripe account. This needs the owner's identity and bank details.
2. In Stripe, create a payment link and a webhook endpoint for `https://<project-ref>.supabase.co/functions/v1/support-webhook` with the six events in the table above.
3. The migration is already in production (2026-12-02). Nothing to do for this step.
4. Set the signing secret and deploy the function:
   ```
   supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_... --project-ref <project-ref>
   supabase functions deploy support-webhook --project-ref <project-ref>
   ```
5. Set the payment page, as the owner in the SQL editor:
   ```sql
   update private.support_settings set checkout_url = 'https://buy.stripe.com/...';
   ```
6. Merge and deploy a reviewed one-line migration that sets `release_ready = true` for `support.donations`, and update the second assertion of the pgTAP file, which pins the current state.
7. Switch `support.donations` on in `/admin/features`.
8. In Stripe test mode, with the test endpoint's signing secret set, make one payment and refund it. Check `/admin/support` shows them as test events and adds them to no total. Then set the live secret and repeat with one small live payment.
9. To stop: switch `support.donations` off, then handle recurring payments in Stripe.
