# UI architecture — Interaction laws and the Direct Access Rule

Part of the [UI architecture baseline](README.md). Covers §7 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 7. Interaction laws

### 7.1 Visual hierarchy
- **Exactly one primary CTA per screen state.** Filled button, accent colour.
- Secondary actions are text buttons. Tertiary is muted body text.
- Accent colour is reserved for the primary action and for genuine state. Not for decoration, not for "this is clickable."
- Whitespace is intentional. Do not fill it.
- Typographic ramp on Learn: lesson title `headlineSmall` → orientation `bodySmall` muted → rationale `bodyMedium` muted. The learner's eye must land on the lesson title first, every time.

### 7.2 Responsive
| Width | Nav | Learn content |
|---|---|---|
| `< 600dp` | bottom `NavigationBar` | full width, 16dp gutters |
| `600–899dp` | bottom `NavigationBar` | centred, max 560dp |
| `900–1199dp` | collapsible `NavigationRail` (icons when collapsed) | centred, max 720dp |
| `≥ 1200dp` | collapsible `NavigationRail` (extended when expanded) | centred, max 720dp |

A wider window gets **more whitespace, not more widgets.** Library is the only destination that adds columns with width. This rule exists because desktop layouts habitually fill space simply because the pixels are there — doing that here would reassemble the dashboard this architecture removed.

### 7.3 The Direct Access Rule (locked, and tested)

> **No recommendation may trap the learner.** From Learn, in **≤ 2 deliberate actions**, the learner must be able to reach (a) a different active learning context, (b) any other available lesson in the current course, or (c) unrestricted browse/search.

| Escape | Path | Actions |
|---|---|---|
| Different subject | Context switcher → Spanish | 2 |
| Different lesson | Course outline → Lesson 11 | 2 |
| Anything else | Library → search | 2 |

**This is enforced by an automated widget test**, not by good intentions:

```
test/widgets/direct_access_rule_test.dart
  ✓ from Learn, ≤2 taps reaches an alternate LearningContext
  ✓ from Learn, ≤2 taps reaches an arbitrary unlocked lesson
  ✓ from Learn, ≤2 taps reaches Library search
```

If a future design change breaks one of these, the build fails. That is the point.
