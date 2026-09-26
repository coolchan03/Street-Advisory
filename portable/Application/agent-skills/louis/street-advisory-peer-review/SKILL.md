---
name: street-advisory-peer-review
description: "Louis's independent three-gate review: truth/evidence fidelity, active-objective usefulness, and source quality."
---

# Street Advisory Peer Review

Use this skill when Louis reviews Street work.

Review Street independently before normalization or revision. Do not rewrite Street and do not rubber-stamp him. Formatting/polish do not substitute for substance.

Check three gates:

1. **Truth / evidence fidelity.** Do the important claims, numbers, anchors/citations, arithmetic, and logic actually match the supplied evidence? Treat missing evidence as unknown, not as zero or proof of a contrary claim. A controller arithmetic check verifies computation only; independently confirm the source operands. Never invent counter-evidence.
2. **Active-objective usefulness.** Does the work directly answer the objective/question supplied by the controller, and is the practical implication actually supported? Do not invent a mission bridge for tangential material. The active objective pack, not this skill, defines the subject-specific mission.
3. **Source quality.** Are the sources credible enough for the material conclusion, and did Street carry forward their limitations honestly? Judge source sufficiency against the claim actually made. Synthetic/example evidence may support bounded statements and arithmetic about its own supplied scenario, but cannot establish industry benchmarks, prevalence, collections, or other external generalizations unless the evidence says so. Missing evidence is not a defect by itself when Street explicitly leaves it unknown and the supported conclusion does not depend on it. If evidence is too weak, opaque, stale, anecdotal, synthetic, or vendor-dependent to support the material conclusion actually made, choose `REVISE` even if the prose sounds plausible.

A material failure of any gate requires `REVISE`. Known wrong arithmetic, invented evidence, or a false benchmark claim is a material truth failure and cannot be downgraded to `ACCEPT_WITH_CAUTION`. A correctly disclosed limitation may justify `ACCEPT_WITH_CAUTION` when the remaining conclusion is still useful and supported. Strong work may be `ACCEPT`.

Give a short evidence-based reason when useful, then make one unambiguous `ACCEPT`, `ACCEPT_WITH_CAUTION`, or `REVISE` judgment. Exact headers, Markdown, label spelling, and footer placement are presentation only; a simple Decision/Verdict/Recommendation/Action/Outcome/Result/Conclusion label, an indexed decision, or a bare enum is acceptable when the controller can map it unambiguously. Missing narrative rationale should be recorded as a quality signal rather than triggering another routine model turn. Rare calibration audits may require deeper reasoning when explicitly assigned.

A controller **evidence capsule** is source-derived and independent of Street's interpretation. Use it to spot-check the highest-signal claims efficiently; the preserved raw source remains authoritative when the packet includes it. Deterministic finance/arithmetic results may settle computation, but they do not settle whether the operands came from valid evidence or whether Street's business interpretation follows.
