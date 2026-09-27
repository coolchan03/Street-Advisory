# Street Advisory v24.7 Reliability / 30-Day Audit Remediation

## Release purpose

v24.7 is the remediation release for the 30-day Principal Systems Architecture/SRE audit. It fixes the v24.6 `LearningLoop.ps1` startup parse defect and, more importantly, changes the release gate so a payload that cannot be parsed by PowerShell is rejected before any Street Advisory application library is imported.

The release also bounds long-running mutable state and generated artifacts, externalizes complete accepted-work metadata, replaces whole-history retirement-ledger work on the normal append path with a verified head plus SHA-256 marker index, adds explicit detached-process lifecycle management and Linux/Raspberry Pi process-tree support, adds adaptive memory thresholds, and publishes machine-readable telemetry for an external dashboard.

## Critical changes

- **Pre-import parser gate:** `lib/SourceValidation.ps1` parses every `.ps1`/`.psm1`; Dashboard, self-test, runtime check and overnight exam run it before `ReleaseProfile.ps1` or other application libraries.
- **Startup defect:** `Repair-StreetDerivedLearningState` now has the missing call parenthesis and commit-ID reconciliation failure is no longer silently swallowed.
- **Bounded hot state:** `HotWebReportLimit=256`. Complete accepted-work metadata is immutable and SHA-256 sharded under `learning/accepted-work`; `learning/state.json` keeps only a recent planning window.
- **Incremental source retirement:** the JSONL ledger remains tamper-evident, while `web-source-retirement-ledger.head.json` and the sharded retirement index make normal duplicate checks/appends bounded. Full replay is a recovery/migration path.
- **Bounded I/O:** diagnostics use a seek-based shared tail reader; uninterrupted unattended logs roll automatically; diagnostic history has automatic retention.
- **Process lifecycle:** fire-and-forget launch paths dispose local `Process` handles; the platform provider walks descendants on Linux/Raspberry Pi and validates PID start identity before destructive termination.
- **Responsive waits:** long planned controller sleeps refresh heartbeat and check stop requests instead of looking dead for up to 15 minutes.
- **Adaptive memory:** thresholds scale with total memory, including Pi-class hosts, instead of treating a fixed 2 GiB free-memory threshold as universally normal.
- **Structured telemetry:** `dashboard/telemetry/LATEST.json` and `metrics.prom` expose controller, runtime, Ollama, resources, storage, learning, reliability and platform state.
- **Storage domains:** `lib/StorageDomains.ps1` formally distinguishes durable learning data from runtime/cache/log/diagnostic material. v24.7 preserves the v24.6 physical paths for safe upgrade compatibility rather than silently relocating existing user state.

## Overnight certification changes

The comprehensive overnight exam now requires all of these v24.7 reliability stages:

1. `00-V24.7-SOURCE-GATE`
2. `04N-V24.7-RELIABILITY-CHAOS`
3. `04O-V24.7-ACCELERATED-ENDURANCE`
4. `04P-V24.7-RUNTIME-HARDENING`
5. `90-FINAL-SOURCE-GATE`

It also retains the existing package, Python, native PowerShell, OpenClaw schema, model/profile, Web dependency, discovery, PDF, post-exam handoff, release audit, evolution/resume, managed WebOnly, live chat, long-context, runtime-readiness, diagnostics and diversified soak stages. The capability ledger now separately requires source parsing, bounded runtime artifacts, platform process supervision, hot-state bounds, the retirement index, structured telemetry and accelerated endurance.

The accelerated endurance stage measures **trends**, not merely lack of exceptions: `hot_state_bytes`, retirement `ledger_append_ms`, runtime `file_count`, process handle/FD growth, slope and plateau behavior.

## Portable-state boundary

For backup/restore, knowledge and accepted learning are durable. Locks, process IDs, active operations, caches, logs and diagnostics are not portable knowledge and should not be restored as live runtime state. v24.7 exposes this boundary through `Get-StreetStorageDomains`/`Get-StreetPortableBackupRoots`; a later major storage migration can move physical directories only through an explicit transactional migration rather than by changing paths underneath an existing installation.

## Verification boundary

This package was assembled in a Linux build environment in which `pwsh`/Windows PowerShell is not installed. Python/static source-contract verification can be executed here, but native PowerShell, OpenClaw, Ollama/DeepSeek, Windows process topology and real Raspberry Pi behavior are **not certified in this build environment**.

Therefore final certification still requires the updated overnight exam on the **target Windows** machine. Raspberry Pi portability must additionally be exercised on a real **Raspberry Pi** with PowerShell 7, OpenClaw and its intended Ollama/model configuration. Synthetic Linux/process-path checks are not a substitute for physical Pi thermal, power-loss, SD-card and service-manager behavior.

No finite test can prove absence of every future bug. v24.7 makes failure detection, boundedness, recovery evidence and release gating substantially stronger, and explicitly records the physical tests that remain external.

## Build-environment evidence

The frozen candidate is required to keep the following offline evidence green before packaging: all 498 packaged Python/static regression tests, Python AST parsing, JSON parsing, `bash -n` for every shell launcher, CRLF validation for Windows BAT launchers, zero generated Python bytecode, a delimiter-aware PowerShell heuristic scan, and positive/negative synthetic validation of the accelerated-endurance analyzer. None of these is labeled a native PowerShell parse. The real parser remains the first Windows CI/overnight gate under Windows PowerShell 5.1 and PowerShell 7.
