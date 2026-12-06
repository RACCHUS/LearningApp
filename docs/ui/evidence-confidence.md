# UI architecture — Evidence confidence

Part of the [UI architecture baseline](README.md). Covers Appendix of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### Appendix — evidence confidence

| Claim | Confidence | Basis |
|---|---|---|
| Retrieval practice and spacing improve durable retention | **Very high** | Roediger & Karpicke (2006); Cepeda et al. (2006); Dunlosky et al. (2013) rate both "high utility" |
| Immediate informative feedback beats delayed correctness-only | **High** | Feedback meta-analyses (Hattie & Timperley 2007 and successors) |
| Learner control: small effects, larger on motivation than learning; varies by control type | **Medium-high** | Karich, Burns & Maki (2014) and related reviews |
| Scaffolding must fade as expertise grows | **High** | Expertise-reversal effect (Kalyuga et al.) |
| Progressive disclosure improves learnability, efficiency, error rate | **High** | Nielsen; 30+ years of application-design practice |
| Gamification: small positive effect, heavily design-moderated | **Medium** | Sailer & Homner (2020) meta-analysis |
| Contingent extrinsic rewards can undermine intrinsic motivation | **Medium-high** | Deci, Koestner & Ryan (1999) |
| "Co-regulated learning" is interpersonal, not human–system | **High** (definitional) | Hadwin, Järvelä & Miller; contested extensions in recent HCI work |
| Personalised systems can offload regulation rather than build it | **Emerging** | Recent SRL/AIED commentary; treat as a design caution, not a finding |
| SM-2 repetition level is a *scheduling* signal, not a mastery measurement | **High** (definitional) | It encodes when to ask again; any mapping to "knowledge" is inference. Basis for A2 |
| Direct Access Rule · one-CTA rule · 3-destination split · §5.2 precedence order | **Heuristic** | Our design judgment |
| **§6.1 band cutoffs (0–1 / 2–3 / 4–5 / 6)** | **Heuristic** | Chosen for v1. No study produced these boundaries |
| **§6.1 confidence cutoffs (`totalReviews` 3/6, 60-day recency, 0.8 accuracy, `repetitionLevel >= 4`)** | **Heuristic** | Reasonable engineering defaults, computable from today's schema. Expected to move once retention data exists |
| Minimal/Standard preset composition (§9.1) | **Heuristic** | Informed by the reward/motivation evidence above; the specific split is judgment |
