# Street Advisory F35 Portable Lifecycle and Failure-Guardrail Audit

## Portable contract

F35 treats the flash drive as the authoritative Street Advisory appliance. Application/control code, bundled runtimes, Ollama models, managed agent guidance, Street knowledge and governed-learning state, OpenClaw persistent state, recovery metadata, and portable diagnostics travel with the drive. A compatible Windows host supplies CPU/GPU/RAM/network and ordinary operating-system services, but nothing left on that host is required for the next portable launch. Normal portable startup supports one persistence architecture only: `usb-authoritative-mutable-state`. The historical F27 host-staging design remains only as a one-time recovery input so possible uncommitted learning is not abandoned.

Each stage below has an invariant that must be proven before the next stage proceeds. The list is a systematic set of foreseeable failures rather than a claim that every physically possible hardware failure can be predicted. Every stage contains at least four independent failure modes and a corresponding program guardrail.

## Stage 1: Extract and verify the release package
**Invariant:** the extracted F35 package is a single internally consistent release before any USB write occurs.

- Failure mode 1: the ZIP/download is truncated or corrupted. **Guardrail 1:** publish a ZIP SHA-256; the one-click flow also hashes every declared payload file before target discovery.
- Failure mode 2: extraction is mixed with an older/newer release. **Guardrail 2:** `VERIFY-STREET-RELEASE-PACKAGE.ps1` requires the exact F35 package revision and rejects unexpected payload files.
- Failure mode 3: the manifest contains duplicate, rooted, or `..`-escaping paths. **Guardrail 3:** the verifier rejects unsafe or duplicate manifest paths before reading a USB.
- Failure mode 4: `PACKAGE-MANIFEST.json` and `SHA256SUMS.txt` disagree. **Guardrail 4:** the focused verifier requires the two independent inventory sets to contain the same paths and hashes.
- Failure mode 5: a payload file is missing, length-changed, or hash-changed. **Guardrail 5:** size and SHA-256 are checked for every payload entry; package failure exits before portable-root discovery.
- Failure mode 6: the user runs a partial/virtual extraction. **Guardrail 6:** required tools/core files must exist as normal files and complete closure verification must pass.

## Stage 2: Discover and prove the intended portable appliance
**Invariant:** exactly one valid Street appliance is selected before diagnostics or repair writes begin.

- Failure mode 1: Windows assigns A:, B:, or a nontraditional drive letter. **Guardrail 1:** enumerate ready local fixed/removable drives via `DriveInfo` instead of hard-coding D: through Z:.
- Failure mode 2: two valid Street USBs/copies are attached. **Guardrail 2:** fail with `MULTIPLE_STREET_PORTABLE_ROOTS`; never pick the first candidate.
- Failure mode 3: `STREET_PORTABLE_ROOT` points to the wrong folder. **Guardrail 3:** an explicitly supplied invalid root fails with `INVALID_STREET_PORTABLE_ROOT`; no silent fallback occurs.
- Failure mode 4: a similarly named folder exists on another local drive. **Guardrail 4:** require the portable manifest, instance identity, integrity metadata, application tree, and launch contract—not merely the folder name.
- Failure mode 5: root/state/coordination paths are junctions or reparse points. **Guardrail 5:** identity/pre-write checks reject reparse-point boundaries and path escape.
- Failure mode 6: a candidate exists but is rejected. **Guardrail 6:** print the read-only rejection reason instead of collapsing all failures into “not found.”

## Stage 3: Recover interrupted prior transactions
**Invariant:** no unresolved U1, U5, or OpenClaw-config transaction is ambiguous before a new mutation starts.

- Failure mode 1: power was lost during U1 root promotion. **Guardrail 1:** durable same-volume promotion journal records staged root, prior root, state-preservation phase, and activation state; next U1 deterministically finalizes or rolls back.
- Failure mode 2: U5 stopped after only some application/control files were replaced. **Guardrail 2:** backup plus `portable-launch-repair-journal.json` is written before mutation; next U5 restores prior bytes unless commit was proven.
- Failure mode 3: F35 adds a new application/control file that did not exist in the older inventory. **Guardrail 3:** additive U5 records whether each file existed before; rollback removes newly introduced files and restores old files.
- Failure mode 4: OpenClaw config commit was interrupted. **Guardrail 4:** config-commit journal, backup hash, candidate hash, and atomic replacement let startup finalize or restore deterministically.
- Failure mode 5: a recovery journal belongs to another portable root/instance. **Guardrail 5:** root/instance identity mismatch fails closed instead of guessing.

## Stage 4: U1 create or refresh the portable appliance
**Invariant:** a new appliance is fully staged before activation; a refresh changes software/assets without replacing USB-authoritative knowledge/OpenClaw state.

- Failure mode 1: insufficient capacity for payload plus safety reserve. **Guardrail 1:** calculate required bytes/largest-file constraints before destructive promotion.
- Failure mode 2: filesystem cannot hold a required large blob (for example FAT32). **Guardrail 2:** reject incompatible capacity/file-size conditions; never auto-format/erase the drive.
- Failure mode 3: refresh overwrites learning acquired only on the USB. **Guardrail 3:** existing authoritative `StreetAdvisoryData`, `OpenClawState`, diagnostics/sync state are preserved from the USB; host state is not substituted during refresh.
- Failure mode 4: live portable Street is using the drive. **Guardrail 4:** existing launcher lock blocks refresh rather than racing active learning/writes.
- Failure mode 5: crash occurs between prior-root move and new-root activation. **Guardrail 5:** promotion journal retains the rollback root and preserved authoritative state until activation is proven.

## Stage 5: U3 full immutable verification
**Invariant:** every immutable appliance byte is inventoried and verified; legitimate mutable state is explicitly excluded.

- Failure mode 1: model/runtime/application bytes are corrupted. **Guardrail 1:** full length + SHA-256 inventory verification.
- Failure mode 2: mixed-release or injected immutable file is present. **Guardrail 2:** completeness walk rejects uninventoried immutable payload.
- Failure mode 3: normal diagnostics/state writes appear as corruption. **Guardrail 3:** `StreetAdvisoryData`, `OpenClawState`, `PortableDiagnostics`, `SyncConflicts`, sync reports, and `.portable-runtime` are explicit mutable boundaries.
- Failure mode 4: inventory contains rooted/traversal/duplicate paths. **Guardrail 4:** structure validation normalizes and rejects unsafe/duplicate relative paths.
- Failure mode 5: inventory itself is changed after verification. **Guardrail 5:** receipt binds portable instance ID to inventory SHA-256; U5/U4 require that chain.

## Stage 6: U5 journaled application/control upgrade
**Invariant:** the current F35 operational application closure is installed as one recoverable verified delta chained to a prior U3 receipt.

- Failure mode 1: U5 previously looked frozen on a large inventory. **Guardrail 1:** build one case-insensitive inventory index and report indexing/validation/patch progress at bounded intervals.
- Failure mode 2: a changed dependency is omitted from a hand-maintained list. **Guardrail 2:** `Get-StreetPortableLaunchControlClosure` derives the operational closure from package layout: root wrappers, application PowerShell/BAT code, libraries/tools, agent guides/skills, and immutable runtime data.
- Failure mode 3: a new F35 control file is absent from both old USB and old inventory. **Guardrail 3:** add it transactionally and add the attested record to the inventory.
- Failure mode 4: a file exists without an inventory record, or vice versa. **Guardrail 4:** reject the half-known state; never infer which copy is trustworthy.
- Failure mode 5: backup fails before mutation. **Guardrail 5:** remove the partial backup and stop with an explicit “no control file was changed” error.
- Failure mode 6: power/process loss occurs during patching. **Guardrail 6:** journal + backup restore old files and remove newly added files on the next U5.
- Failure mode 7: PowerShell DLR collection binding becomes fragile. **Guardrail 7:** F35 boot-control collections use simple PowerShell arrays where list features are unnecessary.

## Stage 7: U4 certify the actual USB
**Invariant:** the post-U5 appliance is consistent and executable enough for live startup without repeating the full U3 hash pass.

- Failure mode 1: USB application/control bytes differ from current F35 package. **Guardrail 1:** U4 uses the same derived closure as U5 and compares every installed file against trusted package source bytes.
- Failure mode 2: damaged USB verifier grades itself. **Guardrail 2:** certification is launched from extracted F35 and loads trusted package libraries before attesting USB bytes.
- Failure mode 3: Ollama model manifests reference missing blobs/tag. **Guardrail 3:** model manifest/blob closure plus required model-tag check.
- Failure mode 4: bundled runtime is missing/non-executable. **Guardrail 4:** bounded Ollama, Node, Python/PyMuPDF, and OpenClaw version probes.
- Failure mode 5: authoritative state is read-only, redirected, or almost full. **Guardrail 5:** contained non-reparse state roots, direct write/read/delete probes, and 2 GiB runtime reserve check.

## Stage 8: Clear only known process/port conflicts
**Invariant:** Street obtains its private ports without terminating an unidentified host process.

- Failure mode 1: standard installed Ollama conflicts. **Guardrail 1:** stop only executable paths proven to be known installed/portable Ollama locations.
- Failure mode 2: unrelated process happens to be named Ollama. **Guardrail 2:** `UNKNOWN_OLLAMA_PROCESS` blocks startup; name-only termination is forbidden.
- Failure mode 3: 11434/11435 remains occupied after known cleanup. **Guardrail 3:** bounded wait then fail; do not kill an unknown owner.
- Failure mode 4: OpenClaw Gateway port 18790 is held by an unidentified process. **Guardrail 4:** block with port-owner evidence rather than force-kill.
- Failure mode 5: prior Street-owned child is stale. **Guardrail 5:** ownership records use PID plus process start identity so stale/reused PIDs are not trusted.

## Stage 9: USB health/write/free-space preflight
**Invariant:** all authoritative and coordination roots are contained, non-reparse, writable, and have adequate reserve before services start.

- Failure mode 1: drive becomes read-only. **Guardrail 1:** write/read/delete probe before model work.
- Failure mode 2: drive is nearly full. **Guardrail 2:** require at least 2 GiB free (with hard floor) so logs/learning/OpenClaw writes do not immediately exhaust the drive.
- Failure mode 3: state path escapes through a junction/reparse point. **Guardrail 3:** authoritative-root assertion rejects containment/reparse violations.
- Failure mode 4: drive disappears after root discovery. **Guardrail 4:** preflight filesystem operations fail before services and record the causal diagnostic phase.
- Failure mode 5: current manifest still requests historical hybrid operation. **Guardrail 5:** normal F35 startup accepts only `usb-authoritative-mutable-state`; U5 is the explicit promotion boundary.
- Failure mode 6: `PortableDiagnostics` is a junction/reparse point before the general application libraries load. **Guardrail 6:** launcher performs an early read-only reparse check before deleting the prior safe-removal marker or creating the first diagnostic file; the later authoritative-root guard still rechecks the full mutable-root set.

## Stage 10: Relocate/rebase after drive-letter/root change
**Invariant:** moving the USB to a different compatible Windows computer/drive letter does not create a dependency on the old location.

- Failure mode 1: persisted portable-owned JSON contains old drive root or Windows separator text is misread as an escape-like multi-character token. **Guardrail 1:** derive root from launcher location, normalize with explicit platform separator characters, and rebase only scoped portable JSON paths.
- Failure mode 2: relocation scans thousands of files and appears frozen. **Guardrail 2:** explicit `portable-relocation` phase and periodic scan/candidate/change progress.
- Failure mode 3: every JSON file is parsed/rewritten unnecessarily. **Guardrail 3:** raw-text prefilter skips JSON that cannot contain the previous root; only candidates are parsed.
- Failure mode 4: duplicate rebasing changes the same state twice. **Guardrail 4:** one traversal per state tree; redundant second-pass config rebasing was removed.
- Failure mode 5: interruption occurs during relocation. **Guardrail 5:** atomic file replacements and location marker committed last make the same transformation retryable.

## Stage 11: Establish one launcher owner
**Invariant:** one process owns one portable instance and its child-service lifecycle.

- Failure mode 1: user launches Street twice. **Guardrail 1:** portable launcher lock/native ownership prevents concurrent launch.
- Failure mode 2: stale PID remains after crash. **Guardrail 2:** owner identity includes start ticks/creation identity; PID alone is insufficient.
- Failure mode 3: PID was reused by unrelated process. **Guardrail 3:** start identity mismatch marks stale rather than active.
- Failure mode 4: U2/K sync begins while Street is live. **Guardrail 4:** knowledge sync checks the exact `.portable-runtime/portable-launcher.lock.json` used by startup.
- Failure mode 5: stale lock cannot be proven dead. **Guardrail 5:** fail conservatively rather than racing an uncertain writer.

## Stage 12: Recover one-time F27 hybrid staged state
**Invariant:** possible uncommitted historical learning is recovered once or blocks explicitly; it never becomes a normal persistence mode again.

- Failure mode 1: legacy marker belongs to another host. **Guardrail 1:** host identity mismatch blocks and directs recovery on the original host.
- Failure mode 2: staged directory named in marker is missing. **Guardrail 2:** fail rather than assume USB copy is newer.
- Failure mode 3: old launcher owner is still alive. **Guardrail 3:** PID/start-identity check blocks concurrent migration.
- Failure mode 4: migration is interrupted. **Guardrail 4:** existing transactional state-commit recovery allows retry.
- Failure mode 5: historical hybrid policy remains after migration. **Guardrail 5:** U5 promotes manifest policy; normal F35 startup refuses hybrid mode.

## Stage 13: Bind USB-authoritative state and portable runtimes
**Invariant:** persistent Street/OpenClaw paths and bundled runtime/model paths resolve to the selected USB; host-local Street state is not a continuity dependency.

- Failure mode 1: inherited environment variables point at host-local Street/OpenClaw. **Guardrail 1:** launcher overwrites `STREET_ADVISORY_HOME`, `OPENCLAW_STATE_DIR`, `OPENCLAW_CONFIG_PATH`, model/runtime roots with portable paths.
- Failure mode 2: OpenClaw persistent config is absent. **Guardrail 2:** require `OpenClawState\openclaw.json` before candidate preparation.
- Failure mode 3: selected bundled runtime is for incompatible OS/architecture. **Guardrail 3:** full portable mode requires matching Windows architecture and bundled runtime flags.
- Failure mode 4: operator cannot tell where state lives. **Guardrail 4:** console explicitly prints `Mutable state: USB AUTHORITATIVE` and exact Street/OpenClaw roots.
- Failure mode 5: Python PDF dependency is wrong. **Guardrail 5:** prefer `import pymupdf` during preflight, avoiding the obsolete/deprecation-warning probe.

## Stage 14: Build one canonical OpenClaw candidate, validate once, commit atomically
**Invariant:** launch-time compatibility and Street policy changes occur only in an isolated candidate; authoritative USB config changes only after compatibility is stable and bundled OpenClaw validates the candidate.

- Failure mode 1: historical PowerShell serialization created repeated `{value, Count}` wrappers. **Guardrail 1:** a bounded iterative transport stage strips only exact `value`+`Count` shells, allows at most 16 layers, requires a non-negative integer-like `Count`, and never treats `Count` as semantic list length. The unwrapped value is then interpreted once by the field schema.
- Failure mode 2: security-sensitive allow/deny arrays use an unknown object shape after transport cleanup. **Guardrail 2:** tool/provider/Gateway/plugin policy arrays remain fail-closed; only real arrays, scalar strings, numeric maps, boolean sets, or empty objects are deterministic. Malformed optional `imageModel`/`pdfModel` selectors may be removed only from the isolated candidate rather than guessed.
- Failure mode 3: canonicalization itself would mutate again on a second pass. **Guardrail 3:** serialize/round-trip/re-run compatibility and require byte-stable canonical JSON before OpenClaw validation.
- Failure mode 4: Street model/policy mutation produces invalid current OpenClaw schema. **Guardrail 4:** bundled `openclaw config validate` is the single schema authority before commit.
- Failure mode 5: validator hangs. **Guardrail 5:** 120-second validator inside a 150-second supervised parent, with five-second worker-phase/liveness reporting.
- Failure mode 6: power/process loss occurs while committing authoritative config. **Guardrail 6:** backup + commit journal + atomic replace recover/finalize deterministically.
- Failure mode 7: multiple code paths each “validate” differently. **Guardrail 7:** portable `AgentContextProfile` prepares the candidate; the launcher policy worker alone owns idempotence, bundled validation, and commit order.

## Stage 15: Start private Ollama and prove required model readiness
**Invariant:** Street owns a responsive private Ollama on 127.0.0.1:11435 with the configured model visible before model-dependent work.

- Failure mode 1: bundled `ollama.exe` cannot execute. **Guardrail 1:** U4/startup version execution check and explicit child-start error.
- Failure mode 2: cold startup is slow. **Guardrail 2:** 45-second readiness ceiling with five-second visible progress.
- Failure mode 3: server port opens but required model is missing. **Guardrail 3:** readiness requires required model tag, not merely a listening port.
- Failure mode 4: child dies after spawn. **Guardrail 4:** owned process identity plus readiness/runtime health checks expose failure.
- Failure mode 5: host recommendation is weaker than 50K ceiling. **Guardrail 5:** profile recommendation remains advisory; normal 32K and governed 50K escalation policy is not silently rewritten by host profiling.

## Stage 16: Refresh managed agent context truthfully
**Invariant:** READY means the bounded refresh completed; timeout/failure is DEFERRED and cannot be reported as launcher success.

- Failure mode 1: worker hangs. **Guardrail 1:** 20-second parent deadline plus owned child cleanup.
- Failure mode 2: worker exits unsuccessfully. **Guardrail 2:** `STREET_ADVISORY_PORTABLE_CONTEXT_READY=0` and DEFERRED status are preserved.
- Failure mode 3: stale environment from previous launch says ready. **Guardrail 3:** current launcher writes current result explicitly.
- Failure mode 4: deferred refresh makes dashboard unusable. **Guardrail 4:** dashboard may perform governed fallback refresh while retaining truthful launcher status.
- Failure mode 5: context assets are mixed-version after U5. **Guardrail 5:** managed agent guides/skills belong to the derived U5/U4 operational closure.

## Stage 17: Start and verify private OpenClaw Gateway
**Invariant:** Gateway starts only after validated candidate commit and proves private readiness within its bounded parent deadline.

- Failure mode 1: Gateway process exits during startup. **Guardrail 1:** parent reports child exit and stops before dashboard handoff.
- Failure mode 2: process remains alive but never becomes ready. **Guardrail 2:** 125-second parent ceiling and phase/liveness breadcrumbs; PID existence is not success.
- Failure mode 3: another process owns Gateway port. **Guardrail 3:** Stage 8 blocks unknown port owner before launch.
- Failure mode 4: Gateway is launched against invalid/unverified policy. **Guardrail 4:** impossible in the intended flow because Stage 14 validation/commit is a hard prerequisite.
- Failure mode 5: owned Gateway survives a later startup failure. **Guardrail 5:** cleanup uses recorded ownership identity and reports cleanup errors rather than killing by name.

## Stage 18: Dashboard handoff, learning session, and ongoing USB persistence
**Invariant:** dashboard becomes operator-ready, governed learning persists directly to USB, and stalls/write failures remain visible.

- Failure mode 1: dashboard process starts but first menu never appears. **Guardrail 1:** 30-second first-menu handshake; startup does not report complete without it.
- Failure mode 2: model/controller turn stalls. **Guardrail 2:** existing first-chunk, chunk-stall, and total-turn watchdogs plus live AI-status timing/progress remain active.
- Failure mode 3: USB fills during learning/logging. **Guardrail 3:** startup reserve reduces risk; critical Street files use atomic/recoverable writes and errors propagate instead of acknowledging nonexistent persistence.
- Failure mode 4: USB is unplugged mid-session. **Guardrail 4:** writes fail visibly; no host-local fallback is treated as authoritative continuity.
- Failure mode 5: failure diagnostic is mislabeled as `cleanup`. **Guardrail 5:** launcher preserves the original causal phase before `finally` cleanup and restores it for terminal FAIL diagnostics.

## Stage 19: Clean shutdown, move to another PC, and optional knowledge merge
**Invariant:** Street-owned services stop, authoritative state already resides on USB, the drive can travel, and laptop exchange is explicit/governed.

- Failure mode 1: Gateway/Ollama remains alive and holds files. **Guardrail 1:** cleanup stops only owned process identities and reports incomplete cleanup as failure.
- Failure mode 2: operator expects a large host→USB copy-back. **Guardrail 2:** there is no normal staging/copy-back; console states that authoritative state already resides on USB and cleanup removes only per-launch control files.
- Failure mode 3: second PC assigns a different drive/root. **Guardrail 3:** Stage 2 discovery plus Stage 10 relocation/rebase are drive-letter independent.
- Failure mode 4: USB and laptop both accumulated knowledge. **Guardrail 4:** U2/K preview + governed merge preserves conflicts and never auto-syncs during startup.
- Failure mode 5: knowledge sync races a live portable launcher. **Guardrail 5:** exact launcher-lock interlock blocks sync.
- Failure mode 6: merge is interrupted. **Guardrail 6:** sync uses locks/atomic governed-knowledge operations and reports preserved conflicts; models/runtimes/raw OpenClaw DBs are not silently synchronized.
- Failure mode 7: an old clean-shutdown indicator survives into a new or failed session. **Guardrail 7:** startup deletes `PortableDiagnostics\SAFE-TO-REMOVE.txt`; it is recreated only after normal dashboard exit and successful owned-service/USB-session cleanup, and its text still requires Windows Eject/Safely Remove Hardware.

## Certification levels

F35 deliberately distinguishes three different evidence levels:

1. **Offline package audit:** archive/manifest/checksum closure, static/source checks, regressions, historical tests, code-scope audit, ZIP/TXT round-trip. This environment can prove this level.
2. **Native Windows startup certification:** actual Windows PowerShell 5.1 semantics, real `.bat` launch, real bundled Ollama/OpenClaw/Node/Python, U5/U4, config validation, Gateway, dashboard handoff. This must be proven on the target Windows machine.
3. **Physical portable continuity certification:** computer A launch → governed learning → clean shutdown → same USB on computer B (ideally different drive letter) → knowledge present → optional governed merge home. This is the decisive portability test.

A Level-1 PASS must never be described as if Levels 2 or 3 have already passed.
