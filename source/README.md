# Street Advisory AI v25.9-F144 - Resource-Safe Certification

F144 is the next maintenance build. It preserves the established v25.9 runtime,
agent, model, portable-manifest, and durable-state compatibility identity.

## New in F144

- Adds an independent `BuildRevision=F144` and `DisplayVersion=v25.9-F144` to the release profile without rewriting historical v25.9 schemas or prior portable inventory identifiers.
- Adds `-ReadinessOnly` to the v20.7-to-v25.9 upgrade rehearsal. It checks scratch disk capacity **before** creating temporary clones, writing models, or changing any state. Full runs use the same fail-fast disk gate (20 GB conservative default).
- Adds `-ReadinessOnly` to the long-context retest. It inspects model/profile configuration, active runner context and available memory without generating a model response. Actual 50K runtime and 10K+ prompt-token processing remain **pending** until separately proven.
- Retains the independently writable fast-clone optimization from F143/d999a83; hard links to original learning data are prohibited.
- Preserves the verified source fixes, local SearXNG web search, three-agent chat authentication, and Judge truth parsing.

The F144 readiness reports on the developer machine showed 15.86 GB free on C:
(below the 20 GB full-upgrade gate), 50K context configured, and no active 50K
runner at preflight. These are resource limitations, not successful portable or
50K runtime certifications. The damaged P: exFAT drive must not be used as a
scratch/export destination until its filesystem has been recovered and verified.

## F144 non-destructive diagnostics

Run these from the local source checkout; neither starts an overnight soak,
creates another installation, or copies Ollama models:

- `powershell.exe -NoProfile -File .\app\Street-Advisory-Core\tools\RUN-STREET-UPGRADE-REHEARSAL.ps1 -ReadinessOnly -NonInteractive -JsonReportPath $env:TEMP\Street-F144-upgrade-readiness.json`
- `powershell.exe -NoProfile -File .\app\Street-Advisory-Core\RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1 -ReadinessOnly -NoPause -JsonReportPath $env:TEMP\Street-F144-long-context-readiness.json`

Exit code 2 means certification is still pending. A clean preflight, including
the presence of a 50K runner, never substitutes for actual live verification.

## Previous F128 startup guidance

## Run this now

1. `RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat` reruns only the newest matching failed quick-certification stage for the same portable appliance.
2. For the current failure it reruns Stage 08 only. F127 gives the private Gateway one normal attempt plus one bounded retry **only** for recognized transient startup failures.
3. If the focused retest passes, run `RUN-STREET-QUICK-CERTIFICATION.bat`. The full quick gate now also proves the real interactive dashboard can initialize, render its first menu, publish the nonce/PID handshake, and exit cleanly in smoke mode.
4. After the full quick gate passes, run `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` on the intended Windows/exFAT USB setup.

## Normal use

- Portable USB start: `START-STREET-PORTABLE-ONECLICK.bat`
- Installed/local start: `START-STREET-ADVISORY.bat`
- Stop: `STOP-STREET-ADVISORY.bat`
- Portable diagnostics/recovery: `STREET-PORTABLE.bat`

The USB remains the authoritative portable state. Host-local OpenClaw session data, temporary files, and working caches are disposable and must not become the durable knowledge authority.

## Three-agent architecture

Street is the learning/advisory agent, Louis is the judge/reviewer, and Caine is the manager/governor. Focused Stage 08 intentionally proves only the failing private Gateway + Street closure. Full quick/overnight certification still verifies Street, Louis, and Caine.


## F128 physical-retest closure

F128 fixes the next real Stage 08 failure observed on a 15.8-GiB Windows host with only 0.6 GiB free physical memory. F127 inherited an older F46 startup rule that hard-failed below 2 GiB free, even though the newer v25.1-R2 reliability kernel intentionally treats LOW memory as advisory and reserves hard refusal for the adaptive CRITICAL tier. F128 aligns those policies: LOW memory continues at a 16K context cap with an explicit warning and top-memory-consumer diagnostic; CRITICAL memory gets a short bounded re-measure window and then still fails closed if it does not recover. The private Ollama child is explicitly constrained to the enforced portable context with one parallel request and one loaded model. Focused Stage 08 now installs `HostProfile.ps1` as part of the repair closure, so the USB cannot accidentally keep executing the old F127 memory gate.

## F127 hardening

F127 keeps the F126 `$Host` source-gate repair and hardens the remaining real-machine failure surfaces without changing the storage or agent architecture:

- focused retest history is bound to the same `portableInstanceId` when available, with a one-generation legacy same-root fallback for older F125/F126 summaries that did not record the instance ID;
- the observed private Gateway `gateway-controller-start` stall now emits readiness-phase progress plus bounded stdout/stderr/process evidence instead of looking frozen;
- focused Stage 08 allows exactly one retry only for recognized transient Gateway startup failures, while port collisions, permission/configuration errors, missing executables, and other deterministic failures still fail immediately;
- Gateway port-collision diagnostics report the listener PID/process/path when Windows exposes them;
- startup prints RAM/commit/runtime admission information before model/Gateway work;
- full production certification continues through the exact dashboard first-menu initialization path using an automatic smoke-mode exit, so certification can no longer pass while the normal dashboard initialization is broken.

The latest physical F126 failure was a Gateway startup timeout at `gateway-controller-start` after 210 seconds. F127 shortens the focused per-attempt ceiling, records inner readiness diagnostics, and reserves time for one clean transient-only retry plus the Street inference proof.

Control identity: `v25.9-F128`. Quick harness: `F128`.
