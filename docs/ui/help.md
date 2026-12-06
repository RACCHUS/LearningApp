# UI architecture — Help

Part of the [UI architecture baseline](README.md). Covers §5.8 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.8 HELP (F2)

Help is a **searchable utility surface**, not a destination and not onboarding.

- Entry point: `HelpAction` (`Icons.help_outline`) in Learn, Library, and Progress app bars, **top right, immediately before** `AccountActions` (G2). Do not omit it from the active Learn app bar.
- Available signed in, signed out, and offline.
- Mobile: near-full-height modal bottom sheet. Wide screens: modal panel/dialog, max 560dp.
- The first control is `Search help`.
- v1 search is deterministic and local over typed help topics (title, aliases/keywords, summary, body). No AI or network dependency is required.
- Initial categories: Getting started; Studying; Practice & exams; Progress; Goals & motivation; Creating content; Account & settings.
- **How learning works here** (`how-learning-works`, v1.8, I1) is a Getting started topic: five short steps on choosing, practising, reviewing and seeing what you know. The zero state opens Help straight at it (`showHelpCenter(context, initialTopicId: ...)`). It replaces the feature tour that F1 removed, and it never opens by itself.
- Topics may expose direct actions such as `Open Library`, `Open Settings`, `Open Motivation settings`, or `Open Progress`.
- Help never mutates learner state merely by opening or searching.
- Help never displays badges, urgency, unread counts, or proactive attention cues.

The concrete topic model, initial query mappings, responsive behavior and acceptance tests are set out in `docs/ui/specs/first-run-zero-state-help.md`.
