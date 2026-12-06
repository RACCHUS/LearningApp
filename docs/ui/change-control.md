# UI architecture — Changing these rules

Part of the [UI architecture baseline](README.md). Covers §14 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 14. Changing these rules

*(Rewritten in v1.8, 2026-12-06. The owner's direction: the UI is not locked; it changes whenever a real concern or improvement turns up. The old "four grounds, otherwise no" rule made agents argue against good changes instead of making them.)*

These files describe how the app's UI works **today** and the reasons behind it. They are the current design, not a contract. Change them when you find something better.

**Good reasons to change a rule** (any one is enough):

- The owner asks for it.
- A learner problem, seen or reported, or one you can show from the screen itself (for example, the main button doesn't look like the main button).
- Accessibility, safety or privacy.
- The rule is wrong about the app or about the evidence it cites.
- A better design that serves the five principles in [principles.md](principles.md) more fully than the current rule.

**Not a reason by itself:** a different taste with no stated benefit to the learner, or reversing a recent decision without new information. Read the decision's reason in [history/decision-log.md](history/decision-log.md) first. If you still think it's wrong, say why.

**How to change one:**

1. Change the topic file and the code in the same PR, so the docs never describe something the app doesn't do. If the code comes later, mark the new rule **Planned — not built yet** until it lands.
2. Add an entry to [history/decision-log.md](history/decision-log.md): what changed and why, in two or three sentences.
3. Update [acceptance-checklist.md](acceptance-checklist.md) if a checklist item changed.
4. Bump the version in [README.md](README.md) when the change is visible to learners.

**For agents:** a rule here is never a reason to refuse or water down something the owner asked for. If a request conflicts with a rule, say which rule and why it was made, suggest the change to it, and carry on. Don't ask for a formal amendment first.
