# UI architecture — Settings

Part of the [UI architecture baseline](README.md). Covers §5.7 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.7 SETTINGS

Customise **behaviour**, not layout. No drag-and-drop dashboard builder — that offloads design onto the user and guarantees an incoherent product.

**Learning**
- Default learning context
- Session length preference (items per session — wires up the existing unused `SettingsModel.studyBatchSize`)
- Review intensity: light / standard / thorough
- Course priority ordering

**Home**
- Show review prompt on Learn *(default on)*
- Show reinforcement line on Learn *(default on)*
- Density: comfortable / compact

**Motivation** — one choice in Settings → Motivation (`/settings/motivation`, also linked from Help), never asked up front (§9.1); adjustable per-mechanic at any time
- XP · Levels · Streaks · Celebrations · Daily goal

**Things you reported** — shown while `content.freshness_reports` is on (`/settings/content-reports`): each fact the learner said looked out of date and what happened to it ([visual/freshness-labels.md](visual/freshness-labels.md), v1.14).

With everything off, the learner gets exactly: *Continue · Course outline · Review*. With everything on they get levels and celebrations. **One learning engine, two skins.** No forked codepaths.
