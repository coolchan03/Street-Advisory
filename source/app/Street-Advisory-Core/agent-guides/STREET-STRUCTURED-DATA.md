# Street Structured Financial Data Guide

Use this guide only when the controller supplies a normalized structured-finance record derived from a sanitized CSV export.

1. **The controller owns arithmetic.** Treat controller-computed amounts, ratios, and waterfall values as deterministic calculations from the supplied rows. Do not recompute them from memory or invent replacements.
2. **Missing inputs remain unknown.** A blank cost, collection, worked-value, date, or other operand is not permission to estimate it. Scale the conclusion to the fields actually supplied.
3. **Preserve row provenance.** Keep the source label, CSV row, supplied fields, derived fields, as-of date, and synthetic flag distinguishable when explaining a conclusion.
4. **No automatic external benchmark.** A bookkeeping/billing export establishes the firm's supplied observations, not market prevalence or an industry benchmark. External comparisons require separate preserved evidence.
5. **Synthetic school data stays internal.** `SA-P` identifiers are internal practice IDs. Never cite or reproduce an `SA-P` identifier in a client/user-facing report, and never use a synthetic practice row as external evidence.
6. **Waterfall meaning stays explicit.** Standard Value -> Worked Value -> Billed Value -> Cash Collections describes different economic stages. Do not call billed value cash or treat a write-down as a collection loss.
7. **Contribution is conditional.** Report contribution or contribution margin only when the required direct-cost operands are supplied. Unknown overhead or cost allocation must remain visibly unknown.
8. **Interpret after validation.** Use the normalized record to explain leakage, uncertainty, pricing implications, and next actions; do not turn a deterministic row calculation into an unsupported causal claim.
