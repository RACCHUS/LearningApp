# Text style

Part of the [UI architecture baseline](../README.md). Added in v1.8 (2026-12-06), entry I1 in [`../history/decision-log.md`](../history/decision-log.md).

Many learners are new or weak readers. These rules keep words easy to recognise.

- **Sentence case for every label, button and heading.** Write "Learn to read and write", not "Learn To Read And Write" or "LEARN TO READ AND WRITE".
- **No all-caps text**, including small section labels, button text and badges. Capitals hide the shape of a word, which new readers rely on. Flutter doesn't capitalise button text by itself, so don't type labels in capitals or call `toUpperCase()`.
- **No jargon labels for learner groups.** Don't call a path "accessible", "remedial" or "low literacy". Name what it does ("Learn to read and write").
- **Plain words for buttons**: say what happens ("Start with pictures"), not what the feature is called.
- **On the pictures path, words are labels, not instructions** (v1.25, [research](../accessibility/non-reader-research.md)). Each screen has at most one short label per picture, for helpers and people who read a little; the instructions are spoken. Never name the problem ("no reading needed", "can't read", "beginner", a reading level).
- Copy rules for urgency, exclamation marks and mastery words are in [`../next-action-engine.md`](../next-action-engine.md), [`../gamification.md`](../gamification.md) §9.2 and [`../measurement.md`](../measurement.md).

`test/widgets/learn_zero_state_v18_test.dart` fails if any word of four or more letters on the Learn zero state is in capitals, or if "accessible" appears there. v1.8 removed the old "ACCESSIBLE LEARNING TRACK" label and "HEAR HOW TO START" button.
