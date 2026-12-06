# Agent & Developer Guidelines: Model Context Protocol (MCP) & Workflows

This document outlines the architecture, development standards, and Model Context Protocol (MCP) tooling available for AI agents and developers working on **LearningApp**.

---

## 🤖 Available MCP Servers

The following Model Context Protocol (MCP) servers are configured in the user/workspace configuration (`~/.gemini/config/mcp_config.json`) and available for agentic pair programming, browser inspection, and automated testing:

### 1. `chrome-devtools` (`chrome-devtools-mcp`)
- **Configuration**: Launches `chrome-devtools-mcp@latest` with `--categoryPwa=true --isolated`.
- **Primary Use Cases**:
  - **Console & Error Inspection**: Retrieve browser errors, warnings, and unhandled exceptions using `list_console_messages` and `get_console_message`.
  - **Network Monitoring**: Inspect network calls, Supabase REST/auth payloads, and asset fetching via `list_network_requests`.
  - **PWA & Performance Audits**: Perform Lighthouse audits (`lighthouse_audit`) and analyze Core Web Vitals (LCP, CLS, INP) or performance traces (`performance_start_trace`, `performance_analyze_insight`).
  - **JavaScript Evaluation & DOM State**: Execute expressions in the running web context with `evaluate_script` and inspect layout/DOM with `take_snapshot`.
  - **Page Navigation**: Navigate, reload, and manage pages with `navigate_page`, `list_pages`, and `close_page`.

### 2. `playwright` (`@playwright/mcp`)
- **Configuration**: Launches `@playwright/mcp@latest` with `--browser=chrome`.
- **Primary Use Cases**:
  - **End-to-End User Flow Automation**: Simulate learner actions such as clicking navigation rail items, opening the Help dialog, browsing the catalog, or working through flashcard/quiz sessions.
  - **Browser Actions**: Interactively drive browser sessions via `browser_click`, `browser_type`, `browser_fill_form`, `browser_press_key`, and `browser_hover`.
  - **Tab & Session Management**: Manage tabs with `browser_tabs` and navigate URLs with `browser_navigate`.
  - **Visual & DOM Verification**: Inspect accessibility trees and interactive elements with `browser_snapshot`, or capture rendered state with `browser_take_screenshot`.

---

## 🚀 How AI Agents & Developers Should Use MCP Tools

When tasked with debugging UI issues, testing new web features, or verifying responsive layouts:

1. **Serve the Application**:
   - Run the Flutter web client:
     ```bash
     flutter run -d chrome
     ```
   - Or test a release build served locally:
     ```bash
     flutter build web --release
     ```

2. **Verify in Browser via MCP**:
   - Use `chrome-devtools` (`list_pages`, `navigate_page`) to attach to the dev server or open the local web build.
   - Check for runtime errors, missing asset 404s, or Supabase connection issues using `list_console_messages` and `list_network_requests`.
   - Use `playwright` (`browser_click`, `browser_snapshot`) to simulate multi-step workflows like goal creation, library search, and study sessions.

3. **Validate PWA & Responsiveness**:
   - Test responsive breakpoints (e.g. NavigationRail on $\ge$900dp vs bottom navigation bar on smaller viewports).
   - Use `chrome-devtools` with `emulate` or `resize_page` to verify desktop, tablet, and mobile layouts.

---

## 📁 Repository Layout & Cleanup Conventions

- Put reusable Flutter UI in `lib/widgets/`; group feature-specific widgets in subfolders. Do not recreate the retired `lib/components/` directory.
- Keep route-level screens in `lib/screens/`, state in `lib/providers/`, domain/backend logic in `lib/services/`, and models in `lib/models/`.
- Keep curriculum manifests in `content/`, reviewed source/catalog manifests in `data/`, bundled lesson content in `assets/lessons/`, and developer utilities in `tool/`.
- Flutter tests belong in `test/`; Python validator tests belong in `tool/tests/`; database tests belong in `supabase/tests/`.
- Current documentation lives in `README.md`, the architecture documents, and organized `docs/` sections. `docs/history/` and `docs/history/LEGACY_SDD.md` are archival—not current behavior or policy.
- Do not commit generated Flutter build output, local Supabase CLI metadata (`supabase/.temp/`), or unused assets. Confirm references and CI coverage before removing source files.

## 🧭 Finding Code and Reading Efficiently

- Start with the relevant section of [docs/engineering/CODEBASE_MAP.md](docs/engineering/CODEBASE_MAP.md): owner, contract and tests per feature. Read that section, not the whole map.
- Read bounded line ranges of large files. Do not preload root master plans, `supabase/migrations/`, `content/`, `data/`, generated code or `docs/history/`.
- Exceptions: open them when the task is in that domain (UI rules: `docs/ui/README.md`, then only the topic file the task needs; schema, RLS, grading or flag gates: the relevant migrations; curriculum: `content/`). A default exclusion is never a ban.
- If you move or rename a map owner, update the map section in the same PR.

## 📋 Core Architectural Rules for Agents

- **Navigation Baseline**: Three primary destinations: **Learn**, **Library**, and **Progress**. See [docs/ui/navigation.md](docs/ui/navigation.md); the index of UI rules is [docs/ui/README.md](docs/ui/README.md).
- **Desktop/Tablet ($\ge$900dp)**: Collapsible `NavigationRail` with integrated Library search.
- **Chrome Requirement**: The searchable **Help** (`?`) control must always remain accessible in the top-right chrome.
- **Database Migrations**: Files in `supabase/migrations/` are **append-only**. Never rewrite or edit previously merged migrations.
  - **Migration Version Invariant**: Every production migration must retain the exact 14-digit version in its committed filename (e.g. `20261012000006`). Never generate or record alternate timestamp aliases.
  - **Choosing a New Migration's Version**: use the later of the current UTC time and the newest file in `supabase/migrations/` (fetch `origin/main` first), plus one step in the last six digits (e.g. after `20261213040000` comes `20261213050000`). The version only has to sort last: it is not the date the work was done, and since 2026-12 several files are dated ahead of the calendar. Never take today's date alone. CI refuses a new migration that is not newer than every migration on `main`. If two open PRs pick the same or out-of-order versions, the one merged second renames its own unmerged file before merging.
  - **Guarded Deployment Path**: Production migrations must be deployed exclusively through the guarded workflow:
    ```bash
    dart run tool/guarded_supabase_deploy.dart
    # Or in PowerShell:
    .\tool\guarded_supabase_deploy.ps1 -DryRun
    ```
  - **AI Agent Deployment Restrictions**: AI development agents (Antigravity, Copilot, Codex) must **never** apply production migration SQL through alternate tools, direct SQL execution, or bypass paths, and must never generate new timestamps for existing files.
  - **No Automatic or Silent Repair**: Never run `supabase migration repair` to force a preflight/postflight check to pass or mask a version discrepancy. Any version mismatch requires halting deployment and obtaining owner review with an evidence-backed decision plan.
- **Client Secrets**: Never place service-role keys or sensitive server credentials into `.env` or client bundles.
- **Analytics Notice**: The optional analytics notice names kinds of information (`lib/services/analytics/analytics_notice.dart`). A new event, value or report picks one of those kinds and leaves the notice and its version alone. Changing the version withdraws every opt-in and deletes every collected event, so do it only for something that fits no kind, with the owner's approval of the words, and batch such changes. See `docs/analytics/ANA_101_PRODUCT_EVENT_DICTIONARY.md`.

---

## Permanent Feature Controls and Legacy Parity (FLAG-010 / FLAG-016)

For any substantial new feature: add a stable key to `lib/models/governance/site_feature_keys.dart` and the reviewed, additive `private.site_feature_controls` seed, default new risky or cost-bearing functionality OFF, and classify its dependencies, owner, safe OFF fallback, privacy/cost impact, and release evidence. CI checks the registry manifest parity using `python3 tool/verify_feature_registry.py`.

A feature is **not controlled** merely because its name appears in the registry. Wire real server gates at the invocation/write/side-effect boundary, test bypass attempts and zero-cost OFF paths, and show unsupported controls as *planned—not yet connected*. Never weaken dedicated privacy/consent gates, grading security, OAuth ownership, or the independently hard-disabled BYOK release latch. Until reviewed, TEL Fast stays available with Experimental labeling, and existing functional capabilities must not be removed merely because they are legacy. Require replacement parity or explicit owner-approved obsolescence before deletion.

Feature registry migrations must use the guarded production path, never ad-hoc SQL. Production and build-time activation require independent owner approval.

