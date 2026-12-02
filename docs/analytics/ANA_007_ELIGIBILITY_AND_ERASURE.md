# ANA-007 — Who analytics may include, and what deleting an account erases

**Status:** Operating policy for LearningApp, written 2026-12-02 by the AI that builds the app, under the owner's standing delegation. It is not legal advice and has had no legal review. The [privacy policy](../legal/PRIVACY_POLICY.md) is still a draft. Migration: `20261202040000`. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-007.

## Who optional analytics may include

Optional analytics means product events, prompt-quality sharing, and every report that depends on those consents.

| Account | Included? | How the server enforces it |
|---|---|---|
| Signed out | No | No RPC accepts events without a session |
| Guest (anonymous sign-in) | No | `auth.users.is_anonymous` must be false |
| Registered, not reviewed | No. This is the default for every new account | Needs `product_analytics_eligible: true` in `raw_app_meta_data` |
| Registered adult, reviewed by the owner, not opted in | No | Needs a consent row for the current policy version |
| Registered adult, reviewed by the owner, opted in | **Yes** | All of the above, plus the release latch |
| Under 18, or age unknown | No | Never mark the account eligible |
| Created, managed or paid for by a school or another institution | No | Never mark the account eligible |

Rules for marking an account eligible:

1. Only the owner marks an account, and only on the server. The app has no screen or RPC for it.
2. The person must have told the owner they are 18 or older and that the account is their own. Never infer age from an email address, a goal, study activity or anything the person can edit.
3. When in doubt, the answer is no. Nothing in the app depends on being eligible.
4. A guest who registers starts as not reviewed.
5. Including minors or school accounts would need its own privacy review, including parental or institutional consent, before any account is marked.

As of 2026-12-02 no account is eligible, no consent exists, and no product event has been stored.

### The server check uses trusted data

- Both facts are read from `auth.users` at the time of the call, not from the request. Browser-editable `raw_user_meta_data` is ignored. A stale token cannot carry an old status.
- If an account becomes ineligible, the trigger on `auth.users` revokes consent and deletes its events. Becoming eligible again does not restore consent.
- Guests are ordinary `authenticated` users to Postgres, so a role check alone never excludes them.

Tests: `ana_102_product_event_security_test.sql`, `ana_103_product_privacy_controls_test.sql`, `ana_103_product_release_latch_test.sql`.

### Small groups are hidden

Every report on learner behaviour hides a group of fewer than five people, on the server. That covers the product overview and daily rollup, prompt quality and pack signals, generated-lesson feedback, learner signals, companion outcomes, version comparison and question statistics.

`get_system_usage_telemetry` has no such floor. It is an operating-cost report (tokens, characters, seconds, storage and the number of accounts behind them) for administrators, with no per-person rows.

## How long things are kept

| Data | Kept for | State |
|---|---|---|
| Product and prompt-quality events | 90 days, or until consent is withdrawn or the account is deleted | The purge job exists but is off until the owner sets `ANALYTICS_RETENTION_ENABLED`. Turn it on before marking the first account eligible |
| Daily rollup | No limit. It holds counts per day, no account IDs, and small groups are hidden when read | Counts already computed are not recalculated after a deletion |
| Unsent events on the device | 7 days, at most 100 | Enforced in the app |
| Study progress and everything the person makes | As long as the account exists | — |
| Guest accounts | No automatic expiry | 24 guest accounts exist in production. They hold no email address |
| Reset undo records | Set by the reset feature (ANA-011), or until the account is deleted | — |

## What deleting an account does

Deleting the row in `auth.users` is the only step. A trigger removes the person's own work, and foreign keys remove the rest, in one transaction: either everything happens or nothing does.

Before this migration, three things were wrong:

- The profile (email and display name) and everything attached to it stayed in the database. Because emails are unique, the person could not have created a profile with the same address again.
- Private goals, lessons and cards stayed, without an owner.
- **Private flashcards became readable by everyone**, signed-out visitors included, because the read rule treated "no owner and no goal" as public. Production held no privately owned flashcards, so nobody was affected.

### Deleted

- The profile, sign-in identity and sessions.
- Progress, evidence, review schedule, XP, achievements, skill results, undo records, reminders and push subscriptions.
- Consents and analytics events.
- Private goals with all their versions and content, including versions the person had published inside a private goal.
- Lessons, cards, questions, passages, courses, study sets, word lists and career paths the person made, **including ones they had set to public themselves**. Sharing a link is not a licence for the app to keep the work.
- Contributions that are not published, with their review history.
- Outside resources and nominations, community questions, answers and votes, and the educator profile.
- Concepts the person added that nothing else uses.

### Kept, without the person

| What stays | Why |
|---|---|
| Goals that are official, approved or published, and the content inside them | Other learners study them |
| A published contribution (its snapshot, not the lesson) | The person licensed it under Creative Commons when contributing |
| Exam items with a reviewed reference binding | Their review record must stay intact |
| Concepts used by other content or by another learner's evidence | They are part of the shared graph |
| Reports, disputes, correction proposals and wanted topics sent to staff | Staff still need to act on them. The free text stays as written, so it could contain personal details the person typed |
| Usage amounts (`usage_events`) | Cost records. Account ID removed |
| Staff actions and audit trails | Account ID removed |
| `educator_verification_audits` | Append-only. It keeps the **account ID** of an educator or reviewer, with the credential type and issuer, but no name or email |

### Not covered by the database deletion

- **Supabase's Auth log** (`auth.audit_log_entries`) keeps sign-in records with the email address, and adds one for the deletion itself. Supabase writes it and it has no expiry here.
- **Backups** taken before the deletion still contain the account.
- **The person's own device** keeps its local copy until the site's data is cleared there.

### How to delete an account

There is no self-service button yet. When someone asks:

1. Confirm that the request comes from the account's own email address.
2. If the person used the Excel practice feature, delete their files in the `learningapp-excel-private` storage bucket first. The database refuses the deletion until they are gone, so that no file is orphaned.
3. In Supabase, open Authentication → Users, find the account and choose **Delete user**. Do not use the API's *soft delete* option (`should_soft_delete`): it keeps the row, so nothing below it is erased.
4. Remove the person from the Auth log, in the SQL editor, with their user ID:

   ```sql
   delete from auth.audit_log_entries
    where payload ->> 'actor_id' = '<user id>'
       or payload -> 'traits' ->> 'user_id' = '<user id>';
   ```

5. Delete database dumps that contain the account within 30 days. If one has to be restored before then, repeat the deletion.

If the deletion fails, nothing was removed. The error names the table that refused it.

## Profiles for registered accounts

The review found two registered accounts without a `public.users` row. Both still exist, and neither has ever signed in: one is an email sign-up that was never confirmed, the other a Google account with no completed sign-in. The app creates the profile at first sign-in (`AuthNotifier._upsertUser`), so this is the expected state and not a failure. Both accounts that have signed in have a profile. No database trigger was added, because it would create profiles holding the email addresses of people who never finished signing up.

`public.users.id` now references `auth.users`, so a profile cannot outlive its account, and a token that is still valid after a deletion cannot create the profile again.

## Keeping this true

`supabase/tests/ana_007_account_erasure_test.sql` gives one account every kind of content, deletes it, and then searches **every table** in the app's schemas for its ID, its email address and its private text. It also fails when:

- a new foreign key to a person would block deletion;
- a new foreign key keeps its row (`ON DELETE SET NULL`) without having been reviewed and added to the table above; or
- a new column names a person without a foreign key.

The deletion was also run through the local Auth admin API, the same path the dashboard uses, for a registered account and a guest.
