# Feature switches: switching off, switching back on, and the drill (FLAG-008)

How to stop a feature in a hurry, how to bring it back, and the record of the practice run.

## What a switch does

Each switchable feature has a row in the registry (`private.site_feature_controls`). A feature runs only when its row is both `enabled` and `release_ready`.

- **`enabled`** is the switch. An admin changes it at `/admin/features`, with a reason of at least 8 characters. Every change is written to an audit trail with who, when and why.
- **`release_ready`** is set only by a reviewed migration. The panel cannot change it, so a feature whose code has merged but has not been approved cannot be switched on by accident.

The server checks the switch at the point where the feature would do something: inside the database function or at the top of the Edge Function. The app also hides the feature, but that is a courtesy. Switching OFF takes effect on the next request; no deploy is needed.

## Switching a feature off in an emergency

Work down this list and stop at the first step that works.

1. **The panel.** Sign in as an admin, open `/admin/features`, switch the feature off and give the reason. Then check: do the thing the feature does, and see it refused.
2. **The panel is unreachable, the database is reachable.** The owner runs this in the Supabase SQL editor, replacing the key:

   ```sql
   update private.site_feature_controls
      set enabled = false, revision = revision + 1, updated_at = now()
    where feature_key = 'ai.managed';
   ```

   This writes no audit row, so write the incident note (below) the same day. Use it only to switch OFF. Switching ON always goes through the panel.
3. **The database is unreachable.** The server gates cannot be asked, and features that need the database are already stopped. The app treats a registry it cannot read as everything OFF. What can still run is anything outside the database, so stop it at its provider:

   | Feature | Where to stop it |
   |---|---|
   | Free AI (`ai.managed`) | Delete or restrict the Gemini key in Google AI Studio |
   | Claude for free AI (`ai.managed_claude`) | In the Claude Console, disable the `learningapp-supabase` key (LearningApp workspace), or set the workspace spend limit to $0 |
   | Claude content builder (`ai.claude_content_builder`), all Claude uses (`ai.claude`) | The builder refuses on its own when it cannot reach the database. To be certain, delete the Edge Function `claude-builder`, or disable the key in the Claude Console as above |
   | Study reminders (`learning.study_reminders`) | Pause the scheduler job that calls `send-study-reminders` |
   | Public MCP (`mcp.remote`), support webhook (`support.donations`) | Delete the deployed Edge Function in the Supabase dashboard |
   | Excel workbook check (`learning.excel_workbook_check`) | It refuses on its own when it cannot reach the database. To be certain, delete the Edge Function `excel-workbook-check` in the Supabase dashboard |
   | Public guides site | `firebase hosting:disable --site learningapp-guides -f` (see `public_site/EMERGENCY_ROLLBACK_RUNBOOK.md`) |
   | The whole app | Roll back or disable Firebase Hosting for the app |

4. **Money already in motion is not stopped by a switch.** Switching `support.donations` off hides the link and stops recording. It does not cancel a recurring payment or refund anyone: do that in Stripe. Switching `marketing.paid_acquisition` off does not pause a campaign in an advertising account: pause it there.

## Switching back on

1. Fix or understand the cause first, and write it in the incident note.
2. Switch on in the panel with a reason that names the incident.
3. Make one real request and check it works.
4. Watch the feature's own counter for an hour (for example the free-AI daily count, or the MCP usage meter).
5. If anything looks wrong, switch off again. There is no penalty for switching off twice.

Two admins acting at once cannot undo each other by mistake: the panel sends the revision it last saw, and the server refuses a change made from an older view.

## Incident note

Keep it short, in the repository or the owner's own notes:

- What was switched off, when, and by which route (panel, SQL, provider).
- What was seen that led to it.
- What was checked afterwards to confirm it stopped.
- What happened to anything already in motion (payments, queued jobs).
- When it was switched back on, and what was checked.

## The drill

`tool/drills/feature_switch_drill.sql` runs the steps above against a database, using the same functions the panel and the server gates use, inside a transaction that is rolled back. It leaves nothing behind. It uses free AI (`ai.managed`) as the feature, because its gate refuses or admits in one call and no AI provider is contacted.

```
docker exec -i supabase_db_LearningApp psql -U postgres -d postgres -At < tool/drills/feature_switch_drill.sql
```

The line before the final `ROLLBACK` says `DRILL PASS` or `DRILL FAIL`.

CI runs the drill on its own throwaway database for every pull request (the database job in `.github/workflows/flutter-ci.yml`), so a change that breaks a step fails there.

### Record: 2026-12-02, local database

Run by an AI assistant on the developer's local Supabase database. **Not run in production.**

```
1. OFF: a request is refused before any provider call: expected off, got off  [ok]
2. a learner cannot switch a feature on: expected refused, got refused  [ok]
3. admin switches ON with a reason: expected true, got true  [ok]
4. ON: one request is admitted: expected true, got true  [ok]
4. ON: the snapshot the app reads says enabled: expected true, got true  [ok]
5. admin switches OFF with a reason: expected false, got false  [ok]
6. a stale panel cannot undo the switch-off: expected refused, got refused  [ok]
7. an unready feature cannot be switched on: expected refused, got refused  [ok]
8. after OFF: the next request is refused: expected off, got off  [ok]
8. after OFF: the snapshot says disabled: expected false, got false  [ok]
9. audit rows for the drill, with reasons: expected 2, got 2  [ok]
10. break-glass SQL OFF: the next request is refused: expected off, got off  [ok]
DRILL PASS: 12 of 12 checks
```

### What the drill did not cover

- **Production.** Changing a production switch needs an admin sign-in or the owner in the SQL editor, and neither was used. A production drill is the owner's to run: switch a low-risk feature off and on at `/admin/features` and confirm the audit entry appears.
- **The panel's screen.** The drill calls the panel's server function directly. The screen has its own widget tests.
- **How quickly an open browser tab notices.** The server refuses at once. A tab that is already open keeps showing the feature until it next reads the registry, and gets a refusal if used.
- **Step 3 (database unreachable) and the provider-side steps.** They are written down, not rehearsed. The public guides site's switch-off was rehearsed separately on 2026-12-02 (`public_site/EMERGENCY_ROLLBACK_RUNBOOK.md`).
- **Edge Function caches.** The public MCP function remembers "on" for up to 30 seconds; its database gate still refuses immediately.
