# Street Advisory F81 Diet Harness Survivability Audit

## Scope

F81 is a narrow reliability correction on the F80 Diet Comprehensive certification. It does not change the three-hour coverage plan or the exact production-path portable startup certification. It hardens the certification harness itself so controller/bootstrap/reporting failures cannot silently make the operator window disappear.

## Root causes closed

F80 had multiple independent console/finalization hazards: the parent controller was launched `-NonInteractive` while later calling `Read-Host`; the BAT immediately exited after PowerShell returned; source validation/library/runtime bootstrap occurred before crash protection; support ZIP creation was synchronous and silent; summary generation could fail inside finalization without an emergency fallback; and the monitor synchronously read the USB heartbeat before printing its own liveness line.

F81 closes each class without weakening child isolation or the certification workload.

## F81 changes

- Root `RUN-STREET-DIET-COMPREHENSIVE.bat` prints an immediate visible banner and controller path before PowerShell bootstrap.
- The top-level controller is no longer launched with `-NonInteractive`; child certification processes remain `-NonInteractive`.
- BAT owns the final pause, captures and prints the controller exit code, honors `-NoPause`, and displays `CRASH-LATEST.txt` on failure.
- A bootstrap crash path and `BOOTSTRAP-LATEST.txt` are established before source validation. Source gate, library imports, PowerShell discovery, Street-home resolution, and run-directory creation are inside a bootstrap `try/catch`.
- `Write-DietEmergencyReceipt` writes last stage, controller exit code, exception message, run root, RUN.log, SUMMARY.txt, and FAILURES.txt paths using only basic PowerShell/.NET facilities.
- Final summary generation is nested behind emergency fallbacks. JSON/report/support-bundle failure cannot suppress the final operator screen.
- Support bundle generation moved to `tools/CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1`, is size-capped, runs in a separately bounded child, and is announced before compression.
- Parent heartbeats are printed before optional activity lookup. The liveness loop no longer synchronously reads the USB heartbeat/device under test; host-local redirected stdout is used only after the heartbeat has already been emitted.
- The Diet controller no longer assigns to PowerShell automatic `$args`.
- Root Diet BAT is CRLF/no-BOM for Windows CMD.

## Failure behavior

A runtime/bootstrap failure writes a persistent crash receipt when possible and prints its path. A parser error in the controller cannot be caught by controller code, so BAT remains visible, prints the native PowerShell error and exit code, and pauses unless `-NoPause` was explicitly requested.

A support-bundle timeout or oversize condition is non-fatal: the run directory, summary, failures ledger, and stage logs remain authoritative.

## Verification contract

F81 adds `tests/test_v25_2_f81_diet_harness_survivability.py`. The test was first run against F80 and failed on every survivability contract. After implementation it verifies visible BAT ownership, no parent `-NonInteractive`/`Read-Host` contradiction, bootstrap crash capture, emergency finalization, bounded out-of-process support bundling, heartbeat ordering, no synchronous USB heartbeat reads, crash receipt evidence, Windows CRLF, automatic-variable hygiene, and F81 release sealing.

The build host does not provide Windows PowerShell 5.1 or `pwsh`, so native double-click/PowerShell behavior remains a physical Windows authority. F81 is designed so that if that native run fails, the console and crash evidence remain available instead of disappearing.
