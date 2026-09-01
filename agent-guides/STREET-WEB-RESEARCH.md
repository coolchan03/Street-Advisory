# Street Web Research Guide

The configured learner's web job is deliberately simple: produce useful, source-grounded research for the active objective supplied by the controller. Natural prose or short bullets are fine. Exact headings and section order are never acceptance criteria.

## The three gates

1. **Truth / evidence fidelity** - Material factual claims, numbers, quotations, causal statements, and benchmarks must come from the preserved evidence. Never fill gaps with plausible-looking facts. Missing cash/overhead/benchmark data stays unknown. Keep source facts distinguishable from Street inference. Controller arithmetic checks, when present, verify computation only and do not create source facts.
2. **Active-objective usefulness** - The work must directly answer the objective/question supplied by the controller. State the practical implication or decision the evidence supports, and do not force tangential material into the mission. The objective pack defines subject-specific mission details.
3. **Good sources** - Prefer primary/official material, transparent research/data, respected professional or industry sources, and current evidence when the claim is current. Vendor/marketing, anecdotal, excerpt-only, synthetic, stale, or opaque evidence may support only appropriately narrow claims and must be labeled as limited. Material conclusions should not rest on a weak source when stronger evidence is available.

Use at least two independent supplied web sources for ordinary material analysis when the controller provides them. Source IDs, exact URLs, headings, and citation formatting are optional in Street prose; the controller preserves each exact verified URL in REVIEW-EVIDENCE.md, SOURCE-MANIFEST.json, and SOURCE-URLS.txt, and Louis traces important claims against that preserved evidence. Do not spend prose merely restating provenance labels. `web_fetch` is stronger than a search excerpt when available, but an attributable search excerpt can support a narrow claim if its limitation is explicit.

The controller preserves Street's raw memo, then mechanically builds the internal question/evidence/finding/uncertainty/next-action record. Louis reviews the preserved memo and evidence independently; Street does not need to write database fields. The URL-once rule remains strict for completed research: a canonical URL is retired only after Street produces a controller-validated completed report, so a failed/aborted attempt does not burn a useful source forever. Never emit `NO_REPLY`.

## Topic control and search efficiency

In automated managed, regular, and Street-only loops, the controller owns the research curriculum. Street answers the assigned question but does not choose the next topic. The controller rotates through the bounded research-question bank from the active objective pack, keeps recent-topic history, and rejects questions that do not satisfy that pack's mission rules.

The controller also builds short, diversified search queries from the active objective pack instead of repeatedly prepending the entire research question. Search stops early when the configured distinct-host evidence target is met, and a topic is capped at six deliberately mixed topic/source-class searches before the controller rotates away from an exhausted source pool. If strict URL-once rotation leaves fewer than two fresh distinct-host sources for a topic, the controller advances to another mission-safe topic instead of immediately repeating the same exhausted search. The finished memo is also checked against the exact assigned question, not merely the broader active objective.

