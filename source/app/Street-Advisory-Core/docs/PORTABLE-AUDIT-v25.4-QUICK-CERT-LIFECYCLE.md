# Street Advisory v25.4 Quick-Certification Lifecycle Audit

## Scope

v25.4 is a focused lifecycle-hardening release on top of the v25.3 simplified portable runtime. It addresses the first physical v25.3 quick-certification failure and the observed inability to immediately delete the extracted package after the visible console was closed.

## Confirmed v25.3 defects

1. `RUN-STREET-v25.3-QUICK-CERTIFICATION.bat` contained a plain prose line beginning with `Default` instead of `echo Default`, so `cmd.exe` attempted to execute `Default` as a command.
2. The quick controller read `.Revision` from `Get-StreetAdvisoryReleaseProfile`, but the release profile had no `Revision` property. The package verifier therefore received an empty mandatory `ExpectedRevision` argument and failed before testing the runtime.
3. A failed package/source stage was recorded but its return value was discarded. The controller continued launching later headless stages after the hard prerequisite had already failed.
4. Headless child PowerShell processes were not registered with Street's existing `KILL_ON_JOB_CLOSE` Windows Job Object. If the operator closed the visible console while a child was still running, the hidden child could survive with its working directory inside the extracted package, leaving Windows to report the package as in use.
5. The portable-root resolver had blocking stdout/stderr reads and no explicit hard timeout/owned-process containment.
6. The batch wrapper and PowerShell controller both owned a pause, creating an unnecessary double-pause path.

## v25.4 remediation

- Operator-facing release identity is `25.4`; portable appliance compatibility identity remains `AUTO-REMEDIATED-F83-PORTABLE`.
- `ReleaseProfile.ps1` now exposes `CompatibilityRevision`, and the quick controller refuses a blank compatibility revision before launching any certification stage.
- The batch budget sentence is emitted with `echo` and is no longer parsed as a command.
- Stage `01-PACKAGE-AND-SOURCE-GATE` is a hard prerequisite. If it fails, every later stage is explicitly recorded `SKIP` and no additional certification child is launched.
- Every headless child started by quick certification, including the portable-root resolver, is registered with Street's Windows kill-on-parent-close Job Object when available and is also tracked by PID + process start time for identity-safe explicit cleanup.
- Timeout cleanup uses the existing process-tree terminator. If owned-process death cannot be proven, the controller enters containment quarantine and refuses later process-sensitive stages.
- Final cleanup walks every tracked child, verifies that the original process identity is no longer alive, recycles the kill-on-close Job Object, and records `99-OWNED-PROCESS-CLEANUP` in the summary.
- The portable-root resolver now uses asynchronous output drains, a bounded timeout, owned-process registration, and final cleanup.
- The core batch wrapper passes `-NoPause` to PowerShell and owns exactly one visible pause.
- The v25.3 launcher remains only as a compatibility forwarder to v25.4.

## Static/operator-shell audit

All shipped `.bat` files were scanned for suspicious unprefixed prose lines. No additional command/prose confusion analogous to the v25.3 `Default` bug was found. `subst` and redirection lines surfaced by the heuristic were valid commands.

## Regression coverage added

`tests/test_v25_4_quick_launcher_cleanup.py` asserts:

- the default-budget line is echoed;
- compatibility revision is present and nonblank;
- the package gate is fail-fast;
- every quick-cert child path uses owned-child registration;
- timeout containment quarantine exists;
- the portable resolver is bounded/asynchronous/owned;
- only one interactive pause is owned by the batch path;
- v25.4 is the current launcher while v25.3 forwards;
- summaries expose containment and cleanup state.

The physical Windows/exFAT behavior that cannot be reproduced in this build environment remains the final quick-certification gate. A successful v25.4 quick run must end with `99-OWNED-PROCESS-CLEANUP` PASS before another overnight certification is justified.
