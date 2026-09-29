# F105 Overnight Stability / Portability Hardening Audit

## Purpose

F105 converts the F104 failure/mitigation review into executable safeguards for the Super Comprehensive Overnight exam. The focus is unattended stability: preserve trustworthy evidence, keep unrelated lanes running when safe, aggressively recover the portable appliance, and fail closed when process ownership or portable-media identity cannot be proven.

The internal compatibility/package identity intentionally remains `AUTO-REMEDIATED-F83-PORTABLE`; F105 is the build/audit revision layered on that compatibility baseline.

## Implemented hardening

### Controller-wide containment quarantine

The outer overnight runner now records a persistent containment-quarantine state whenever a timed-out owned child cannot be proven dead or a live stage leaves Street-owned inference state non-quiescent. While that quarantine is active, later process-sensitive or state-mutating children are not launched. Only bounded read-only source/diagnostic collection is allowed. Resume restores the quarantine and clears it only after PID/start-time identity and inference quiescence prove the old process state is gone.

The Diet controller now has its own nested fail-closed containment state. An unresolved Diet child blocks further Diet process-sensitive stages while still allowing the final evidence/support-bundle path.

### Real Diet execution inside Super Comprehensive

`09D-DIET-COMPREHENSIVE` now runs the real `RUN-STREET-DIET-COMPREHENSIVE.ps1` under the overnight controller. A normal `Both` run gives that stage a bounded 1.5-hour Diet budget and passes the exact requested lane. Super Comprehensive coverage and required-stage accounting now require the real Diet controller; regression tests alone cannot satisfy that requirement.

After Diet, Regular/Both executes a fresh runtime readiness gate and Portable/Both executes a fresh portable checkpoint before the main soak proceeds.

### Portable self-preparation and identity revalidation

F104's recovery ladder remains: U5/U4 first, then transactional U1 full refresh/create, U3 full verification, and U5/U4 recertification if needed. F105 adds an identity/media boundary before each preparation attempt. When an existing `portableInstanceId` is known, the helper can reacquire the same appliance after a Windows drive-letter change, then rewrites child arguments to the newly proven root. Mutating preparation steps require media readiness, at least 2 GiB reserve, and a write/read/delete probe.

The outer overnight runner independently re-proves the exact `portableInstanceId` immediately before production startup, the portable Diet stage, each portable soak checkpoint, and final portable certification. If the same appliance moves to a new drive letter it is rebound by identity; a different/unproven drive is never substituted.

Diet independently re-proves the same media/instance boundary immediately before U5, U4, host preflight, handoff attestation, production startup, quick follow-up, repeat startup, and focused portable-recovery stages. Mutating Diet boundaries perform a durable write/read/delete probe and enforce the 2 GiB reserve.

### Resource admission and dependency-aware blocking

Live/model stages, portable-sensitive stages, and the real Diet stage pass a fresh bounded resource-admission gate before launch. Resource pressure becomes an explicit skipped/blocked reason rather than a late hang or misleading downstream failure.

Portable preparation retains failure-class-aware retry: transient media/I/O/timeout classes may retry within their budget, while deterministic identity/safety failures do not loop blindly. The main controller avoids generic retries for mutating/live stages; it relies on stage-specific recovery paths so a retry cannot accidentally duplicate an unsafe operation.

### Durable certification evidence

Diet's authoritative `SUMMARY.json`, latest summary pointers, human-readable summary, failure report, and latest pointer use Street's durable atomic write/read-back path rather than direct overwrite. This closes the interruption window that could otherwise leave a truncated final certification file.

The previously reproduced feedback-ledger lost-update race is closed with an OS-held cross-process lock around the complete read/append/ledger-write/summary-write/read-back transaction. The lock is automatically released on process death. F105 includes an executable concurrent-writer regression.

### Share-safe support bundles

The overnight support bundle performs a final shareability pass across staged text evidence: credentials/tokens and Windows user-profile names are redacted, non-text files and over-32-MiB text files are excluded, and `BUNDLE-MANIFEST.json` records sanitized file paths, sizes, SHA-256 values, and exclusions. The manifest is read back and every file is rehashed before ZIP creation; the finished ZIP is then reopened and checked for exact entries.

Diet now uses the same model. It stages only bounded text evidence, redacts it, writes a sanitized manifest, creates the ZIP atomically, reopens the final ZIP, rejects duplicate entries, and hashes each manifest-listed ZIP entry. Raw private evidence remains in the local run directory rather than being silently copied into the shareable archive.

## Regression evidence

F105 adds `tests/test_v25_2_f105_overnight_stability_portability_hardening.py`. It checks the controller quarantine, real Diet integration, portable identity rebound, preparation boundaries, nested Diet containment/boundaries, durable Diet summary writes, support-bundle redaction/manifests, resource admission, and registration in the high-risk recent-Windows gates.

The executable feedback concurrency regression starts 24 simultaneous writers and requires all 24 successful writes to survive in the ledger with a matching summary count.

Before release sealing, the full source suite produced 1,933 passing tests with only the two expected stale-package-seal failures. Those failures are resolved only by regenerating the manifest/checksum/full-source inventories after all F105 bytes are final.

## Physical validation boundary

This build environment does not provide Windows PowerShell 5.1, the physical exFAT Street USB, the bundled Windows Ollama/OpenClaw runtimes, a second Windows computer, or the Raspberry Pi. F105 therefore does not claim those physical conditions were executed here. The overnight exam is specifically hardened to exercise those paths on the real machine and to leave actionable PASS/WARN/FAIL/SKIP evidence instead of silently hanging or cascading failures.

A full Super Comprehensive PASS still does not synthesize the three external tests that inherently require hardware/environment changes: Computer A -> Computer B -> Computer A continuity, real Raspberry Pi write/recall, and destructive power-loss/reboot durability.
