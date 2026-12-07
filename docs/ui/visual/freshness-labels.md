# Freshness labels: when a fact was checked

Part of the [UI architecture baseline](../README.md). Added in v1.10 (2026-12-07), entry K1 in [`../history/decision-log.md`](../history/decision-log.md). Plan: [`../../product/CONTENT_FRESHNESS_FOR_LEARNERS.md`](../../product/CONTENT_FRESHNESS_FOR_LEARNERS.md) (FR-3).

Anything that states a fact learners may rely on (exam rules, licence steps, regulated FAQ answers, a course's source edition, an official link) can carry **one quiet line** that says when it was last checked, who or what checked it, and against what. Tapping it opens the details.

## Rules

- **One shared widget.** Use `FreshnessLabel`, `ContentFreshnessLabel` or `SeedFaqFreshnessLabel` in `lib/widgets/content/freshness_label.dart`. Don't write a new date line by hand.
- **Only on items that state facts.** Today: the curriculum version card on the goal page, the reviewed issuer source card, the licence preparation checklist, a reviewed exam reference list, and built-in FAQ answers. Never on Learn, and never more than one line per item.
- **Overdue stays visible.** Past its check-by date, an item keeps its content and gets "Due for a re-check since …; shown so you still have it; confirm with the official source." (owner decision 2, 2026-12-06). Use the `info` colour with an icon, never `danger` and never a red error. "Could not confirm" uses `warning` with an icon. Colour is never the only signal: the words say the state.
- **Say who checked it, honestly.** "an AI assistant", "a person (their role)" or "an automatic comparison", following `review_note()` on the guides site. Never present an AI check as a person's. When the record only says an item was marked as checked, say that what it was compared with was not recorded.
- **Dates are calendar dates.** Show check dates as stored (`d MMM y`, e.g. "6 Dec 2026"); converting to local time would show the day before in the Americas.
- **The details sheet** shows status, last checked, checked by, how, the sources (opened directly, not through the official-link tracker), source edition, last changed and the next check date, and ends with: a check is not a guarantee; the official source has the final word.
- **Switch:** everything here is behind `content.freshness_labels` (default off). With it off, or while loading, or when the read fails, nothing is shown: no false "current".
- **Tap target:** the line is at least 48 dp tall and reads as one button to screen readers.

Tests: `test/widgets/content/freshness_label_test.dart`.
