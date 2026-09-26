# Street Advisory F37 Portable Resilience Audit

## Scope and invariant

F37 hardens the existing F35 USB-authoritative portable appliance. It does not change Learner/Judge/Manager evidence admission, review, promotion, personality, or model-routing semantics. Portable mutable Street and OpenClaw state remains on the USB; host-local staging is not reintroduced.

## F36 -> F37 native PowerShell parser failure

The real F36 Windows launch failed before Street could enter recovery setup because `Application\lib\PortableRecovery.ps1` contained this malformed guard shape:

`if(-not(Get-Command Invoke-StreetPortableCommandCapture ...){ ... }`

The inner `Get-Command` expression closed, but the outer `if(...)` condition did not. Windows PowerShell therefore reported `Unexpected token '{'` and `Missing closing ')'` while dot-sourcing the recovery library.

F37 fixes the source to close both parentheses before the script block. The repair was developed test-first: the F37 regression suite first reproduced the malformed same-line guard and failed, then passed only after the missing `)` was restored.

F37 also closes the release-process gap that allowed F36 to ship:

- Offline tests now scan every packaged `.ps1` for balanced structural delimiters outside strings/comments/here-strings.
- A focused same-line `Get-Command` guard regression catches the exact F36 failure shape.
- `VERIFY-STREET-RELEASE-PACKAGE.ps1` now invokes `[System.Management.Automation.Language.Parser]::ParseFile` on every packaged `.ps1` after manifest/hash/unexpected-file validation but before package verification succeeds.
- One-click package verification runs before U5, so a future PowerShell parser error stops before the USB control layer is modified.
- The native parser gate is read-only and does not execute the parsed source.

## Root-cause repair from the real F35 run

The real D: -> E: launch reached relocation and failed inside `Rebase-StreetPortableSyncTreeForDestination`. The state-path rewrite itself was not the failing operation. The progress reporter called `.ToString('hh\\:mm\\:ss')`; in a PowerShell single-quoted string that passed the wrong custom `TimeSpan` format to .NET and raised `FormatException` when relocation progress first rendered. F37 changes both relocation elapsed-time formatters to the working `hh\:mm\:ss` form and adds a regression test that forces the progress path. A package-wide scan found no second copy of that invalid format.

## Portability risk matrix

### 1. Installed or already-running Ollama

Mitigations:
- Both launch paths call the same ownership-aware host-preparation library.
- Only Ollama-family processes whose executable path is under the bundled runtime or a recognized installed Ollama root may be stopped.
- Unknown Ollama processes fail with `UNKNOWN_OLLAMA_PROCESS`; they are never killed by name alone.
- Ports 11434, 11435, and 18790 are proven free before private services start; unknown owners remain fail-closed.

### 2. Weak or unknown hardware

Mitigations:
- Full Windows portable mode fails below 8 GiB detected RAM or when RAM cannot be measured reliably; Windows tries bounded CIM first and the built-in .NET `Microsoft.VisualBasic.Devices.ComputerInfo` as an independent fallback before declaring RAM unknown.
- 8-<12 GiB hosts are capped at 16K context; 12-<15.5 GiB at 32K; detected >=15.5 GiB is treated as nominal 16-GB-class and may use the existing 50K ceiling.
- `AdaptiveContext.ps1` consumes the host ceiling and refuses packets that exceed it instead of silently truncating evidence.
- The destination host profile is saved with the portable runtime diagnostics.

### 3. Filesystem durability

Mitigations:
- NTFS is explicitly preferred.
- exFAT is allowed with a visible durability warning.
- FAT32 blocks full portable mutable operation.
- Street never formats or silently converts the user's drive.
- Existing atomic/durable writes, journals, verified recovery snapshots, and SAFE-TO-REMOVE ordering reduce damage from interruption.

### 4. Unexpected OpenClaw state loss

Mitigations:
- The original verified OpenClaw export archive remains the immutable baseline.
- Clean shutdown creates a new OpenClaw backup with OpenClaw's own `--verify` contract.
- Verification sidecars are staged and promoted first; the archive moves into the recovery ring last as the commit marker, then is SHA256-verified again before older recovery snapshots are pruned.
- The newest three verified recovery snapshots are retained under `OpenClawBackup\Recovery`.
- An active-session marker survives interrupted shutdown so the next boot reports that the previous run was not clean.

### 5. Windows security policy / antivirus

Mitigations:
- F37 bounded-probes Ollama, OpenClaw, Node, and Python individually before mutable service startup proceeds.
- A blocked runtime fails as `HOST_EXECUTABLE_BLOCKED` and names the exact executable path.
- The diagnostic explicitly states that Street will not bypass AppLocker, WDAC, SmartScreen, Defender, antivirus, or other host policy.
- U4 remains a separate runtime/package certification layer.

### 6. Long Windows paths

Mitigations:
- The USB root remains intentionally shallow (`<drive>:\Street Advisory`).
- Host readiness classifies portable-root path risk and blocks a path that is too deep for the supported legacy Windows/PowerShell stack.
- U5 upgrades application/control files in place on the shallow USB root; the extracted upgrade package is not required for normal operation after upgrade.
- Operator guidance recommends a short extraction location for upgrade packages.

### 7. Internet unavailable while local AI is healthy

Mitigations:
- Generic HTTPS readiness is bounded and reported separately from local runtime readiness.
- Dashboard shows `LOCAL AI` and `INTERNET` independently.
- Portable web research checks `STREET_ADVISORY_INTERNET_RESEARCH_READY` and fails fast with `INTERNET_RESEARCH_NOT_READY` while stating `LOCAL AI remains available`.
- An absent readiness variable on a normal non-portable installation preserves existing behavior.

### 8. Slow USB small-file behavior

Mitigations:
- Startup performs a bounded create/write/read/delete small-file latency probe under `.portable-runtime`.
- Severe latency is reported as a host/storage warning rather than a logical freeze.
- Existing long-operation progress and watchdog output remains active.
- The test does not benchmark or rewrite model blobs.

### 9. Sleep, selective suspend, flaky hub, or physical removal

Mitigations:
- A previous SAFE-TO-REMOVE marker is invalidated at the beginning of startup.
- An active-session marker identifies an interrupted prior run.
- Critical Street writes retain existing atomic/journal mechanisms.
- Clean shutdown stops owned services, creates/verifies recovery, completes session cleanup, and only then writes SAFE-TO-REMOVE.
- Street intentionally does not change Windows power policy; a stable direct USB 3.x connection or external SSD remains preferable.

### 10. Bad system clock

Mitigations:
- Implausible wall-clock years disable internet readiness and produce a host compatibility warning.
- Local AI remains independently available when other local checks pass.
- Monotonic stopwatches continue to drive bounded internal elapsed-time operations where used.
- HTTPS failure caused by clock/TLS problems is surfaced as internet-not-ready rather than a model failure.

### 11. Encryption/read-only/removable-drive restrictions

Mitigations:
- Existing portable startup performs real create/write/delete tests against USB root, Street state, and OpenClaw state before mutable work.
- Drive readiness/filesystem state is recorded in the F37 host-readiness diagnostic.
- F37 never attempts to unlock BitLocker or bypass read-only/corporate removable-media policy.
- Failure occurs before local services are treated as ready.

### 12. Final A -> B -> A portability proof

Mitigations:
- `TEST-STREET-PORTABLE-CONTINUITY.ps1` records a SHA256 fingerprint of the latest immutable `learning\accepted-work` record after an accepted learning event.
- Continuity records are hash chained through `previousRecordHash` and `recordHash`.
- Verification re-hashes the referenced accepted-work file in place; no knowledge is copied into the continuity ledger.
- The operator can record on Computer A, verify/record on Computer B after another accepted event, then verify both records when the USB returns to Computer A. `Record` refuses to append the same accepted-work record twice, so the B checkpoint requires a genuinely newer accepted-learning artifact.

## F37 offline verification evidence

- Full packaged Python regression suite: **1085 / 1085 PASS** across **117** `test_*.py` files.
- Current-release core payload before `PACKAGE-MANIFEST.json` / `SHA256SUMS.txt`: **354 files**.
- PowerShell files covered by the offline delimiter scan: **120**.
- F37 parser-safety regression cases: **3**.
- Current F37 package-audit cases: **6**.
- Development-only Superpowers plan/spec files shipped: **0**. Python cache artifacts shipped: **0**.
- `Street-Advisory-F37-FULL-SOURCE.txt` is plain UTF-8 text and indexes every other shipped file by SHA-256 and byte count before presenting its literal contents.
- U5 remains layout-derived across `Application/lib` and `Application/tools`, so the corrected recovery library and strengthened package verifier join the transactional upgrade/attestation closure automatically.

## Offline audit boundary

F37 can be statically and behaviorally audited in the build environment, including manifest/hash integrity and regression tests. Native PowerShell 5.1 execution, bundled Windows binaries, Windows security products, real USB behavior, and the physical Computer A / Computer B continuity sequence remain separate acceptance evidence and must not be claimed by the offline build alone.
