# Color System Guidelines

*Moved on 2026-12-06 from `docs/design/COLOR_SYSTEM_GUIDELINES.md`; older documents may still cite that path.*

Created: 2026-08-01

## Purpose
Keep UI color usage consistent, accessible, and easy to maintain.

## Rules
- Prefer `Theme.of(context).colorScheme` for neutral and structural UI colors.
- Prefer `Theme.of(context).extension<SemanticColors>()` for semantic states:
  - `success`, `warning`, `danger`, `info` and their `on*` colors.
- Avoid introducing new hardcoded `Colors.*` values in screens/widgets for status UI.
- Reuse `DesignTokens` helpers for category/tag color handling.
- If a component needs custom brand colors (badges, achievements), centralize mapping in one place.

- Pairs must meet WCAG 2.2 AA (4.5:1 text, 3:1 control boundaries). `test/theme/contrast_audit_test.dart` enforces this for theme tokens; see [`../accessibility/contrast-audit.md`](../accessibility/contrast-audit.md).
- Never signal state (correct/incorrect, success/error) by color alone: `success` and `danger` are nearly indistinguishable in grayscale and for red–green color vision deficiency. Add an icon or text.

## Buttons

- A filled button uses the theme's accent colour (`colorScheme.primary`) with `onPrimary` text, **in both themes** (§7.1). It must be the most noticeable control on the screen.
- The theme sets no colours on `filledButtonTheme`, because that theme also styles `FilledButton.tonal`. Until v1.8 the dark theme forced every filled button to grey `#232530`, so the main button on Learn looked disabled. `test/theme/reading_path_colors_test.dart` checks filled = `primary` and tonal ≠ `primary` in both themes.
- Tonal buttons (`FilledButton.tonal`) are for a second choice of equal size, such as **Help me figure it out** on the zero state.

## Colour for sections and tracks

No section or track has its own colour yet. When one gets one:

- Always pair the colour with an icon and words. Never let colour alone say which section you're in.
- Don't reuse a status colour (`success`, `warning`, `danger`, `info`) for a section. Two current clashes to avoid: dark-theme cyan `#4FC3F7` is only 1.11:1 from `info` `#64B5F6`, and the dark warm accent `_darkTertiary` is the same `#FFB74D` as `warning`.
- Tell sections apart by **lightness** as well as hue, so they still differ in grayscale and for colour-blind learners. Purple next to blue fails this for many people.

### Reading path

The reading card on Learn (§5.1A) is a separate path and should look like one, not like more of the same cyan app. Built in v1.8 as the `ReadingPathColors` theme extension (`lib/theme/reading_path_colors.dart`); `test/theme/reading_path_colors_test.dart` checks every pair below.

| Role | Light theme | Dark theme |
|---|---|---|
| Card background | `#F3E9D2` cream paper | `#2A2118` deep warm brown |
| Card border | `#8A6A3A` (4.8:1 vs page) | `#C9A66B` (8.4:1 vs page) |
| Text | `#1F1A12` (14.3:1) | `#F3E9D2` (13.1:1) |
| Secondary text | `#4A3F2E` (8.5:1) | `#D9CBB0` (9.9:1) |
| Start button | `#82603A` mid brown, white label (5.7:1) | `#CFB78C` muted tan, `#1F1A12` label (8.9:1) |

- It stays distinct in grayscale and for colour-blind learners, and it suggests reading.
- Dark mode doesn't reuse the cream card: at 15.4:1 against the dark page it would glare.
- The Start button (since v1.25 the card's big book picture) stands out from the card no more than the main button stands out from the page: light 4.7:1 vs 4.8:1. The dark Start button is a muted tan about as bright as the app's main button (relative luminance 0.49 vs 0.47). A bright cream one in dark mode, and a dark brown one (8.5:1) in light mode, drew the eye before the main choices did ([decision log](../history/decision-log.md) I5, I6). `reading_path_colors_test.dart` checks this in both themes.
- Still to do: check both themes in the running app with a colour-vision simulator (open item 3 in [`../accessibility/contrast-audit.md`](../accessibility/contrast-audit.md)).
- Read them with `ReadingPathColors.of(context)`, never as hard-coded `Color(...)` in a widget.

## Allowed Exceptions
- One-off decorative illustrations or celebratory effects where semantic meaning is not implied.
- Existing legacy UI not touched by the current PR (migrate incrementally).

## Migration Pattern
1. Replace hardcoded status colors with semantic colors.
2. Replace hardcoded neutral greys with `colorScheme.onSurfaceVariant`/container roles.
3. Keep behavior and layout unchanged while migrating color sources.
