# Street Advisory F100 Portable Diagnostic / Failed-Stage Retest Audit

## Purpose
F100 separates repair iteration from final certification. The one-click portable launcher now tries to make useful progress after ordinary failures, captures all still-safe portable failures in one receipt, and supports a later failed-only retest. Package trust and exact USB identity remain fail-closed safety gates.

## Safety model
- Package/source verification failure: `UNSAFE_STOP`; no USB writes.
- Portable-root or instance-identity failure: `UNSAFE_STOP`; no USB writes.
- Known ordinary post-identity failures: record evidence, continue only independent/safe checks.
- Unknown focused-retest target: fail closed rather than silently skip.
- Process cleanup continues to use existing Street-owned identity-safe controls; no broad process termination was added.
- The diagnostic loop cannot replace final certification.

## One-click diagnostic continuation
`START-STREET-PORTABLE-ONECLICK.bat` retains its normal U5/U4/host/handoff/startup sequence. If a post-identity launch-critical stage fails, it invokes `tools/RUN-STREET-PORTABLE-DIAGNOSTIC.ps1` with the exact proven portable root and instance ID. The diagnostic controller performs every still-safe portable check, writes a structured failure bank, and can return a single recovery-ready code to retry the normal launch once. The batch launcher bounds this recovery path so it cannot loop forever.

## Failure bank
The controller writes `PORTABLE-FAILURES-LATEST.json` and `.txt` beneath Street-owned host diagnostic storage and mirrors the current receipt to USB portable diagnostics when safe. Rows classify outcomes as `PASS`, `FIXED_AUTOMATICALLY`, `FAIL_CONTINUE_SAFE`, `BLOCKED_UPSTREAM`, `UNSAFE_STOP`, or `NOT_TESTED` and preserve stage ID, failure detail, exit/timeout data, child stdout/stderr paths, repair result, prerequisites, and suggested retest.

## Failed-only retest
`RETEST-LAST-PORTABLE-FAILURES.bat` calls the same controller with `-RetestLastFailures`. The controller always re-proves package/root/instance safety fresh, ignores stale safety-gate failures from the imported receipt, maps only supported unresolved portable targets, expands their explicit prerequisites, and fails closed on unknown future stage IDs. General AI/web/PDF/long-context lanes are intentionally not rerun here.

## Final certification
The focused repair loop is deliberately not a certification shortcut. After the failure bank is empty, `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` remains the final broad functional, portability, and soak regression gate.

## Test evidence
- F100 regression: 8/8 PASS after red-first development.
- Focused one-click/portable compatibility matrix: 168/168 PASS.
- Whole-program pre-seal run: 1882 PASS with exactly the two expected stale inventory/source-bundle failures.
- Native Windows/USB execution is still required to prove the new continuation/retest behavior on the physical appliance.
