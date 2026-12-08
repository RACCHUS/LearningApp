# ANA-007 — Who analytics may include, and what deleting an account erases

**Status:** Operating policy for LearningApp, written 2026-12-02 by the AI that builds the app, under the owner's standing delegation. It is not legal advice and has had no legal review. The [privacy policy](../legal/PRIVACY_POLICY.md) is still a draft. Migrations: `20261202040000` (erasure), `20261203020000` (self-service), `20261203045000` (switched on). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-007.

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

1. Only the owner marks an account, and only on the server: **Admin → Product Analytics → Who can opt in** (since 2026-12-05). It calls `set_product_analytics_eligibility`, which checks on every call that the caller is a signed-in administrator, takes one registered account by email, never a guest, and refuses to allow anyone unless the administrator confirms the person is an adult. Each change is logged in `private.product_analytics_eligibility_changes` by account ID, never by email. Taking it back fires the trigger below.
2. The person must have told the owner they are 18 or older and that the account is their own. Never infer age from an email address, a goal, study activity or anything the person can edit.
3. When in doubt, the answer is no. Nothing in the app depends on being eligible.
4. A guest who registers starts as not reviewed.
5. Including minors or school accounts would need its own privacy review, including parental or institutional consent, before any account is marked.

As of 2026-12-05 no account is eligible, no consent exists, and no product event has been stored.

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
| Product and prompt-quality events | 90 days, or until consent is withdrawn or the account is deleted | Deleted every day at 05:20 UTC by `analytics.run_retention()`, scheduled in the database (migration `20261209010000`). Check "Last daily clean-up" in the Operations report before marking the first account eligible |
| Daily rollup | No limit. It holds counts per day, no account IDs, and small groups are hidden when read | Counts already computed are not recalculated after a deletion |
| Unsent events on the device | 7 days, at most 100 | Enforced in the app |
| Study progress and everything the person makes | As long as the account exists | — |
| Guest accounts | No automatic expiry | 24 guest accounts exist in production. They hold no email address |
| Children's profiles | Until the parent deletes them, or 12 months with no use by the child or the parent | Deleted every day at 05:40 UTC by `private.run_child_profile_retention()` where pg_cron runs |
| School classes (switch `people.schools`, off) | Until the class is deleted, the student leaves, the school's agreement ends, or 12 months with no use | Classes unused for 12 months, agreements past their end date and requests with no agreement after 90 days are handled every day at 05:50 UTC by `private.run_school_retention()` where pg_cron runs |
| School agreements | Kept after the school ends, with no student data | The people who asked, recorded and ended it are removed when their accounts are deleted. How long to keep the record is a question for the lawyer (plan §2 q11) |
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
- Manager mode (People in Progress): the stated birth month, group memberships, what the person shared and with which courses, parent links in both directions, approvals given or received, invitations made or used, suggestions and notes sent or received, replies to notes sent or received, blocks made or received, the moderator's copies of reported messages the person wrote or reported, the audit rows that name the person, and (Phase 3) organisation staff places, staff invitations made or used, organisation audit rows that name the person and suggestions they made to a whole group (migrations `20261213070000`, `20261213130000`, `20261213210000`). A report the person filed stays in the moderation queue without their id, like every report. A group passes to its longest-standing adult member, and a group with no adult left is deleted. An organisation passes to its longest-standing staff member, and one with no staff left is deleted with its teams; a team's ownership passes to one of its staff helpers.
- Study partners (Manager mode Phase 8): the first name chosen for partners, requests, suggestions and partnerships in both directions, cheers sent or received, the ids-only rows that stop two people being suggested to each other again, an administrator's bar, and the moderator's copy of who was reported when the person was reported (migration `20261213170000`). A study-partner report the person filed stays in the moderation queue without their id, like every report.
- Children's profiles (switch `people.child_profiles`, off; migration `20261213150000`): deleting a parent's account deletes every profile they made and every child account under it, with everything in those accounts. A parent can delete one profile the same way (a sign-in in the last 15 minutes, typed `DELETE`). A child's account deleted on its own removes its profile. Profiles nobody used for 12 months, and codes for profiles never started, are deleted by a daily job.
- Schools (switch `people.schools`, off behind a legal-review latch; migration `20261213230000`): a student's class places, and the suggestions and notes teachers sent them in a class; a teacher's staff places, class places and the codes they made. A school passes to its longest-standing staff member, and one with no staff left is deleted with its classes. The school's agreement row stays with the people's IDs removed (`requested_by`, `recorded_by`, `ended_by` are `SET NULL`); it names the school and its signatory, not the students.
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

- **Backups** taken before the deletion still contain the account.
- **Other devices** the person used keep their local copy until the site's data is cleared there.
- **Supabase's platform logs** (API and database requests) can contain the account ID. Supabase expires them.
- **Supabase's Auth log** (`auth.audit_log_entries`) keeps sign-in records with the email address and has no expiry here. A deletion from Settings removes them. After a deletion in the dashboard the operator removes them (step 4 below), because that deletion is itself logged.

### Deleting your own account (Settings)

**State: on**, by owner decision on 2026-12-02 (migration `20261203045000`). The server function `delete_my_account` (migration `20261203020000`) and the Settings screen are behind `account.self_service_deletion`. An administrator can turn it off in `/admin/features`. While it is off the server refuses and Settings shows nothing.

How it works:

1. Settings shows **Delete my account** to anyone with an account, guests included. The screen names the account and lists what is deleted, what is kept and what happens on the device.
2. The person types `DELETE`. The server checks the same word.
3. The server deletes the caller's own `auth.users` row. It takes no user ID, so there is no way to name another account. Everything above follows in the same transaction.
4. The app signs out, ends this browser's reminder subscription, and clears what it saved on the device.

Rules the server enforces, each with its own error:

| Rule | Why |
|---|---|
| A registered account signed in during the last 15 minutes, **in the session that is asking** | Someone who finds an unlocked browser cannot end the account. A recent sign-in on another device does not count |
| A guest needs only a live session | A guest cannot sign in again, so a time limit would make deletion impossible |
| Not with a token issued to a connected app (OAuth client) | An app that acts for the person should not be able to end their account |
| No files in the `learningapp-excel-private` bucket | Deleting the rows would orphan the file. The person is told to ask the operator, who follows the steps below |

Decisions:

- **The Auth log is erased too.** The function removes the person's rows from `auth.audit_log_entries`, `auth.flow_state` (sign-in attempts, which can hold provider tokens) and `auth.refresh_tokens`. None of them has a foreign key to the account. Keeping an email address in a log with no expiry would make "deleted" untrue. The cost is that nothing in the database shows later that the account existed.
- **No record of the deletion is written**, so the operator does not learn who left. That shapes the backup rules below.
- **On the device, everything goes unless it is listed as kept.** Kept: how the app looks and sounds, and data stored under a different account's ID. Work done while signed out is removed as well, because it cannot be told apart from the person's own. The list is in `lib/services/account/local_account_data.dart`.
- If no answer arrives, the app says that it does not know. Trying again is safe: an account that is already gone counts as deleted.

### Deleting an account for someone (operator)

Use this for an account with Excel files, when someone cannot sign in, or if the switch is off:

1. Confirm that the request comes from the account's own email address.
2. If the person used the Excel practice feature, delete their files in the `learningapp-excel-private` storage bucket first. The database refuses the deletion until they are gone, so that no file is orphaned.
3. In Supabase, open Authentication → Users, find the account and choose **Delete user**. Do not use the API's *soft delete* option (`should_soft_delete`): it keeps the row, so nothing below it is erased.
4. Remove the person from the Auth log, in the SQL editor, with their user ID:

   ```sql
   select private.purge_account_auth_traces('<user id>');
   ```

If the deletion fails, nothing was removed. The error names the table that refused it.

### Backups

- Keep no database dump longer than 30 days. People can delete their accounts without the operator knowing, so a dump cannot be cleaned on request.
- Restoring a dump brings deleted accounts back. Before replacing a database that can still be read, save its list of `auth.users` IDs. After the restore, delete every account that is in the dump but not in that list.

## Profiles for registered accounts

The review found two registered accounts without a `public.users` row. Both still exist, and neither has ever signed in: one is an email sign-up that was never confirmed, the other a Google account with no completed sign-in. The app creates the profile at first sign-in (`AuthNotifier._upsertUser`), so this is the expected state and not a failure. Both accounts that have signed in have a profile. No database trigger was added, because it would create profiles holding the email addresses of people who never finished signing up.

`public.users.id` now references `auth.users`, so a profile cannot outlive its account, and a token that is still valid after a deletion cannot create the profile again.

## Keeping this true

`supabase/tests/ana_007_account_erasure_test.sql` gives one account every kind of content, deletes it, and then searches **every table** in the app's schemas for its ID, its email address and its private text. It also fails when:

- a new foreign key to a person would block deletion;
- a new foreign key keeps its row (`ON DELETE SET NULL`) without having been reviewed and added to the table above; or
- a new column names a person without a foreign key.

The deletion was also run through the local Auth admin API, the same path the dashboard uses, for a registered account and a guest.

Self-service deletion has its own tests: `supabase/tests/ana_007_self_service_deletion_test.sql` (signed out, guest, registered, old sign-in, someone else's session, connected app, stored files, switched off), `test/services/account_deletion_service_test.dart` and `test/screens/settings/delete_account_screen_test.dart`. On 2026-12-02 it was also walked in a browser against the local stack, as a guest and as a registered account. Afterwards a search of every table in the app, `auth` and `storage` schemas found no row with the account's ID, nor with the email address of the registered account, and another account was unchanged.

A new key in the device's storage is removed by default. If it is stored per account, add its prefix to `LocalAccountData.accountKeyPrefixes`, or deleting one account also removes it for other accounts on that device. The screen's two lists (`deletedWithAccount`, `keptWithoutAccount`) repeat the tables above; change them together.
