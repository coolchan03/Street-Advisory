# Street Advisory v25.2 - F102 F101 Re-Audit Closure

## Scope

F102 is a second zero-trust audit of the final F101 ZIP. It does not assume that F101's green software suite proves the new portable diagnostic / failed-stage retest workflow correct. The re-audit re-extracted F101, reran the full suite, then manually traced receipt selection, identity trust, failure-bank lifecycle, one-click retry behavior, timeout containment, PowerShell array syntax, BAT control flow, package sealing, and operator-facing text.

Internal compatibility identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

## Additional F101 defects found and closed

1. **Wrong-media retest could replace the actionable failure pointer.** A retest safety failure could write a new `LAST-FAILED-RECEIPT.json` before the imported receipt was reconciled to the exact portable instance. F102 preserves the prior actionable pointer until retest selection is trusted and never mirrors retest evidence to USB before exact identity reconciliation.
2. **`NOT_TESTED` child stages were lost from failed-only retest selection.** After an `UNSAFE_STOP`, later child stages intentionally do not execute. F101 did not carry those skipped stages into the next retest. F102 includes real child `NOT_TESTED` rows in `failureTargets` and retest selection while excluding the P00-P03 safety/meta rows.
3. **A new failure after the single automatic one-click retry could escape final collection.** F102 keeps the automatic launch retry budget at one, but performs one final diagnostic collection sweep when the retry fails at a new stage.
4. **Launch-ready residual failures were not distinguished from a clean recovery.** F102 uses exit 10 for clean launch-ready recovery and exit 11 when launch-critical prerequisites are healthy but non-critical portable failures remain. One-click may make its single launch retry, but a normal close with residual failures returns nonzero and directs the operator to the failed-only retest.
5. **Timeout containment only positively checked the root child.** F102 snapshots owned descendants before cleanup and requires identity-safe confirmation that captured descendants are gone. Cleanup exceptions, unknown descendant identity, or a surviving descendant force `ContainmentUnresolved` and therefore `UNSAFE_STOP`.
6. **Child invocation exceptions could reference evidence files that were never created.** F102 writes bounded redacted stderr evidence even when the shared child helper itself throws.
7. **A clean retest bookkeeping row could become a fake failure target.** P00-P03 safety/meta rows are excluded from actionable `failureTargets` even when their status is `NOT_TESTED`.
8. **Second-collection clean recovery wording was misleading.** If the automatic launch retry was already consumed and the final collection is clean, F102 tells the operator to rerun one-click fresh; it does not claim an update is required.
9. **F102 gate registration initially introduced a PowerShell array separator defect.** The re-audit's own regression caught the missing comma between F101 and F102 regression filenames in both Diet arrays and the Super recent-Windows array before sealing. The arrays are now explicitly comma-delimited and regression-protected.

## Test-first evidence

- Initial F102 regression set: **7/7 RED** against the untouched F101 behavior.
- Additional lifecycle/containment/meta-row/operator regressions were added as the re-audit continued.
- Final dedicated F102 regression file: **14/14 PASS** after the fixes.
- The PowerShell gate-separator test was observed RED before the comma repair and PASS afterward.
- F79-F102 portability/certification lineage: **228/228 PASS** before sealing.
- Whole-program pre-seal: **1908 PASS**, with only the two expected stale release-seal tests failing before manifest/source regeneration.

## Independent static checks before sealing

The re-audit separately checks Windows BAT CRLF/no-BOM format and labels/gotos, stale current-release operator labels, PowerShell automatic-variable assignment hazards in changed files, F101/F102 regression-array separators, diagnostic/runtime timeout-range compatibility, transient Python cache artifacts, common operator typo patterns, and relative path depth. These checks reported no remaining issue before the final release seal.

## Native boundary

This build environment does not provide Windows PowerShell 5.1, `cmd.exe`, the physical removable USB appliance, Ollama, or OpenClaw. F102 therefore requires another real Windows/USB run before native behavior can be called physically certified. The software audit is designed to make any remaining native failure produce preserved, identity-safe, actionable evidence rather than silently losing or overwriting the prior failure bank.
