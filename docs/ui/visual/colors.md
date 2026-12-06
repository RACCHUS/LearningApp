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
- **Known bug, not fixed yet:** the dark theme sets every `FilledButton` to `_darkSurfaceContainerHigh` (`#232530`, `lib/theme/app_theme.dart`), so the main button on Learn looks like a disabled chip. Fix it in the theme, not per screen, and re-run `test/theme/contrast_audit_test.dart`.
- Tonal buttons (`FilledButton.tonal`) are for a second choice of equal size, such as **Help me figure it out** on the zero state.

## Colour for sections and tracks

No section or track has its own colour yet. When one gets one:

- Always pair the colour with an icon and words. Never let colour alone say which section you're in.
- Don't reuse a status colour (`success`, `warning`, `danger`, `info`) for a section. Two current clashes to avoid: dark-theme cyan `#4FC3F7` is only 1.11:1 from `info` `#64B5F6`, and the dark warm accent `_darkTertiary` is the same `#FFB74D` as `warning`.
- Tell sections apart by **lightness** as well as hue, so they still differ in grayscale and for colour-blind learners. Purple next to blue fails this for many people.

### Reading path

The reading card on Learn (§5.1A) is a separate path and should look like one, not like more of the same cyan app. *Proposed in v1.8, not built yet.*

| Role | Light theme | Contrast |
|---|---|---|
| Card background ("paper") | `#F3E9D2` | — |
| Text on the card | `#1F1A12` | 14.3:1 |
| Start button | `#5B3A12` with white text | 10.2:1 |

- It stays distinct in grayscale and for colour-blind learners, and it suggests reading.
- **Dark theme: decide when building.** The same cream card is 15.4:1 against the dark background and may glare. Check it in the running app, including with a colour-vision simulator (open item 3 in [`../accessibility/contrast-audit.md`](../accessibility/contrast-audit.md)). A deep warm-brown card with a cream border and cream text is the fallback.
- Put the new colours in `SemanticColors` or a theme extension, not as hard-coded `Color(...)` in the widget.

## Allowed Exceptions
- One-off decorative illustrations or celebratory effects where semantic meaning is not implied.
- Existing legacy UI not touched by the current PR (migrate incrementally).

## Migration Pattern
1. Replace hardcoded status colors with semantic colors.
2. Replace hardcoded neutral greys with `colorScheme.onSurfaceVariant`/container roles.
3. Keep behavior and layout unchanged while migrating color sources.
