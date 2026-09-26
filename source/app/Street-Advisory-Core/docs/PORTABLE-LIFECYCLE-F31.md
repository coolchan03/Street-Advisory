# Street Advisory F31 Portable Lifecycle and Failure-Guardrail Audit

## Contract

F31 treats the flash drive as the authoritative portable appliance. Application code, bundled runtimes, model store, Street knowledge/learning state, OpenClaw persistent state, recovery metadata, and diagnostics required for continuity travel with the USB. A Windows host supplies compute, memory, networking, and ordinary operating-system services; host-local files must never be required for the next portable launch. U2/K remains the deliberate knowledge-exchange path. The Learner/Judge/Manager core is frozen for F31; this release hardens only portable lifecycle, recovery, certification, synchronization, and operator truthfulness.

Every stage below has an invariant that must be true before the next stage may proceed. At least three independent failure modes are listed for every stage, with a corresponding guardrail.

## Stage 1: Extract and verify the release package
**Invariant:** the extracted F31 package exactly matches its signed-by-hash package manifest before it can modify a USB.

- Failure mode 1: the ZIP is truncated or corrupted. **Guardrail 1:** verify the published ZIP SHA-256 and then every immutable payload entry before U5/U4.
- Failure mode 2: extraction mixes F31 with files from an older release. **Guardrail 2:** require one current package revision and reject missing, hash-mismatched, or unexpected immutable payload files.
- Failure mode 3: the user runs from inside a ZIP viewer or partial virtual extraction. **Guardrail 3:** require the package root, manifest, tools, and application tree to exist as normal files before launch.
- Failure mode 4: a stale launcher is paired with a newer core. **Guardrail 4:** package verification happens before portable-root discovery or writes.
- Failure mode 5: the manifest names a rooted, parent-escaping, or duplicate payload path. **Guardrail 5:** package verification rejects rooted paths, path escape outside the core root, and duplicate entries before target discovery.

## Stage 2: Discover and identify the target portable appliance
**Invariant:** exactly one intended Street portable root is identified, or an explicitly supplied root is valid, before diagnostics or repair files are written.

- Failure mode 1: multiple Street USBs/copies are connected. **Guardrail 1:** identity-only scan must fail with MULTIPLE_STREET_PORTABLE_ROOTS instead of choosing the first drive letter.
- Failure mode 2: STREET_PORTABLE_ROOT points at a wrong or stale folder. **Guardrail 2:** an explicit invalid override fails with INVALID_STREET_PORTABLE_ROOT; it never falls back silently to another drive.
- Failure mode 3: a fixed disk happens to contain a similarly named folder. **Guardrail 3:** require portable manifest, instance identity, integrity metadata, Application tree, and portable launcher contract.
- Failure mode 4: the root or state path is a junction/reparse point. **Guardrail 4:** reject reparse-point roots and enforce path containment before writes.
- Failure mode 5: mutable diagnostic or coordination directories are junctions/reparse points even though the root itself is ordinary. **Guardrail 5:** identity/pre-write checks also reject reparse-point StreetAdvisoryData, OpenClawState, PortableDiagnostics, and .portable-runtime boundaries.

## Stage 3: Recover interrupted lifecycle transactions
**Invariant:** no prior U1/U5/OpenClaw-config transaction is left ambiguous before new mutation begins.

- Failure mode 1: power loss occurred during U1 directory promotion. **Guardrail 1:** durable same-volume promotion journal records old root, staged root, preserved state, and commit phase; startup/refresh repairs or rolls back deterministically.
- Failure mode 2: U5 died after patching only part of the control layer. **Guardrail 2:** U5 recovery journal plus byte-for-byte backup restores the prior verified control closure before attempting another repair.
- Failure mode 3: OpenClaw config commit was interrupted. **Guardrail 3:** config-commit journal compares authoritative/candidate hash and either finalizes or atomically restores the backup.
- Failure mode 4: a legacy F27 host-staged session may contain learning. **Guardrail 4:** one-time migration fails closed if ownership/staged data cannot be proven; it does not silently discard possible learning.

## Stage 4: U1 create or refresh the portable appliance
**Invariant:** a new appliance is fully staged before promotion; a refresh changes software/assets while preserving existing USB-authoritative knowledge/OpenClaw state.

- Failure mode 1: destination lacks enough space for staged payload plus reserve. **Guardrail 1:** calculate required bytes/largest file and reject before expensive copy or destructive promotion.
- Failure mode 2: FAT32 cannot hold a model blob. **Guardrail 2:** refuse FAT32 when any required file exceeds its per-file limit; never format or erase the drive automatically.
- Failure mode 3: a refresh overwrites portable-only learning with laptop state. **Guardrail 3:** existing StreetAdvisoryData/OpenClawState/diagnostics/sync state are moved intact into the staged appliance; host state is not substituted during refresh.
- Failure mode 4: USB removal/crash occurs between old-root rename and new-root activation. **Guardrail 4:** durable promotion journal and retained rollback root permit deterministic next-run recovery.

## Stage 5: U3 full immutable verification
**Invariant:** every immutable payload byte is inventoried and verified, while legitimate mutable state is explicitly outside the immutable set.

- Failure mode 1: model/runtime/application byte corruption. **Guardrail 1:** full SHA-256 inventory verification with length checks.
- Failure mode 2: an unexpected immutable file is injected or left from a mixed release. **Guardrail 2:** inventory-completeness walk rejects uninventoried immutable payload.
- Failure mode 3: normal startup diagnostics make U3 fail. **Guardrail 3:** StreetAdvisoryData, OpenClawState, PortableDiagnostics, SyncConflicts, sync-reports, and .portable-runtime are explicitly mutable/excluded.
- Failure mode 4: inventory paths escape the portable root. **Guardrail 4:** normalize relative paths, reject rooted/parent traversal, and reject reparse ancestors.

## Stage 6: U5 journaled control-layer upgrade
**Invariant:** every startup-control dependency modified by the current package is installed as one recoverable verified delta chained to a prior U3 receipt.

- Failure mode 1: power loss after some control files are replaced. **Guardrail 1:** backup and portable-launch-repair-journal are written before the first replacement; next U5 rolls back unless commit completed.
- Failure mode 2: source package itself is corrupt. **Guardrail 2:** the one-click package verification runs before U5, and U5 re-hashes installed bytes against exact package sources.
- Failure mode 3: U5 patches only a launcher while a dependent library changed. **Guardrail 3:** Get-StreetPortableLaunchControlClosure defines and U4 attests the complete startup control dependency closure, including Gateway runner and portable libraries.
- Failure mode 4: prior U3 receipt belongs to another portable instance or inventory. **Guardrail 4:** instance ID and inventory SHA must match before controlled-delta repair.

## Stage 7: U4 fast certification of the actual USB
**Invariant:** the post-U5 appliance is internally consistent and executable enough to attempt a live boot without repeating the full U3 hash.

- Failure mode 1: launch-control bytes differ from current package. **Guardrail 1:** compare every closure file against the current certification package and inventory.
- Failure mode 2: Ollama model manifest references missing blobs. **Guardrail 2:** verify model-store manifest/blob closure and required deepseek tag.
- Failure mode 3: runtime executables are missing/broken. **Guardrail 3:** bounded Ollama/Node/Python/OpenClaw version probes.
- Failure mode 4: authoritative state is read-only or redirected. **Guardrail 4:** direct USB write/read/delete probes plus contained non-reparse state-root checks.
- Failure mode 5: damaged USB-resident verification code participates in grading itself. **Guardrail 5:** U4 must run from the extracted current F31 package, loads trusted package verifier libraries first, and only then attests the USB control closure.

## Stage 8: Process and port preflight
**Invariant:** Street starts only when required private ports are available and no unidentified process is terminated on the host.

- Failure mode 1: standard installed Ollama conflicts with Street. **Guardrail 1:** identify process executable path and stop only known installed/portable Ollama locations.
- Failure mode 2: an unrelated process happens to be named ollama. **Guardrail 2:** UNKNOWN_OLLAMA_PROCESS blocks startup; Street refuses name-only termination.
- Failure mode 3: ports 11434/11435 remain occupied after known cleanup. **Guardrail 3:** bounded wait and fail closed instead of killing an unknown owner.
- Failure mode 4: port 18790 is owned by an unknown Gateway/service. **Guardrail 4:** fail with PORT_IN_USE; never terminate an unidentified Gateway owner.

## Stage 9: USB health and resource preflight
**Invariant:** authoritative state roots are writable, contained, non-reparse, and have a safe free-space reserve.

- Failure mode 1: USB becomes read-only. **Guardrail 1:** write/read/delete probe each authoritative root before model work.
- Failure mode 2: USB is nearly full and learning later exhausts it. **Guardrail 2:** require at least a 2 GiB runtime reserve (with a hard minimum floor) before launch.
- Failure mode 3: state directory points through a junction outside the USB. **Guardrail 3:** Assert-StreetPortableAuthoritativeStateRoots rejects reparse/path escape.
- Failure mode 4: drive disappears between discovery and preflight. **Guardrail 4:** filesystem operations fail before services start and the durable diagnostic records the stage.

## Stage 10: Establish single launcher ownership
**Invariant:** one launcher owns one portable instance and its child services.

- Failure mode 1: Street is launched twice from the same USB. **Guardrail 1:** native mutex/portable launcher lock blocks concurrent ownership.
- Failure mode 2: stale PID metadata remains after a crash. **Guardrail 2:** creation-time identity distinguishes stale/reused PID from the original owner.
- Failure mode 3: PID was recycled by an unrelated process. **Guardrail 3:** PID plus start-ticks identity is required; PID alone is not accepted.
- Failure mode 4: knowledge sync starts while Street is live. **Guardrail 4:** U2/K checks the same .portable-runtime/portable-launcher.lock.json path used by the launcher.

## Stage 11: Drive-letter relocation and path rebasing
**Invariant:** moving the USB from D: to E:/F:/etc. does not create a dependency on the old drive letter.

- Failure mode 1: persisted paths still point to the prior drive letter. **Guardrail 1:** portable root is derived from launcher location and eligible portable state/config is rebased.
- Failure mode 2: relocation is interrupted midway. **Guardrail 2:** file replacements are atomic and the location marker is committed last, so the same old-to-new mapping can be retried.
- Failure mode 3: rebase would touch archival/deep-import evidence that should remain byte-for-byte. **Guardrail 3:** scoped rebasing excludes protected historical/import archives.
- Failure mode 4: a discovered path escapes the new root. **Guardrail 4:** containment checks reject unsafe relative/absolute paths.

## Stage 12: One-time legacy F27 staged-state migration
**Invariant:** possible uncommitted learning from the historical hybrid design is either safely recovered or explicitly blocks migration.

- Failure mode 1: marker belongs to another computer. **Guardrail 1:** host identity mismatch fails loudly and directs recovery on the original host.
- Failure mode 2: staged directory referenced by marker is missing. **Guardrail 2:** fail rather than assuming the USB copy is newer.
- Failure mode 3: old launcher is still alive. **Guardrail 3:** owner PID/start-ticks check blocks concurrent migration.
- Failure mode 4: migration is interrupted. **Guardrail 4:** existing portable recovery journal/atomic state operations allow retry without making host state a future dependency.

## Stage 13: Bind USB-authoritative Street/OpenClaw state
**Invariant:** all persistent Street/OpenClaw paths used by this launch resolve under the selected portable root.

- Failure mode 1: environment variables inherit host-local Street paths. **Guardrail 1:** launcher overwrites authoritative environment roots explicitly with USB locations.
- Failure mode 2: OpenClaw points at a host profile/config. **Guardrail 2:** OPENCLAW_STATE_DIR and candidate config path are rooted in the portable appliance/runtime workspace.
- Failure mode 3: state directory is absent. **Guardrail 3:** authoritative-state assertion requires both StreetAdvisoryData and OpenClawState directories before continuing.
- Failure mode 4: status hides where persistence occurs. **Guardrail 4:** console/diagnostic prints `Mutable state: USB AUTHORITATIVE` and exact Street/OpenClaw roots.

## Stage 14: Build, normalize, validate, and commit OpenClaw config
**Invariant:** authoritative openclaw.json is not changed by launch-time policy mutation until a complete isolated candidate passes bundled OpenClaw validation.

- Failure mode 1: legacy values use object forms where OpenClaw 2026.9.2 expects arrays. **Guardrail 1:** schema-aware canonicalizer converts only deterministic legacy forms; ambiguous data fails closed.
- Failure mode 2: imageModel or model-policy shape is invalid. **Guardrail 2:** normalize only supported selector/catalog/allowlist shapes and let bundled OpenClaw validation veto the candidate.
- Failure mode 3: policy worker hangs. **Guardrail 3:** 120-second validator inside a 150-second supervised parent with 5-second liveness/progress reporting.
- Failure mode 4: process/power failure during authoritative commit. **Guardrail 4:** config-commit journal, backup, hash comparison, and atomic replacement recover or finalize deterministically.

## Stage 15: Start private Ollama and prove model readiness
**Invariant:** Street owns a responsive private Ollama on 127.0.0.1:11435 with the required model visible before model-dependent stages run.

- Failure mode 1: portable ollama.exe cannot execute. **Guardrail 1:** bundled path/version preflight and child-start error reporting.
- Failure mode 2: cold model/runtime startup exceeds normal latency. **Guardrail 2:** 45-second bounded readiness loop with visible 5-second progress rather than apparent freeze.
- Failure mode 3: server starts but required model is absent. **Guardrail 3:** readiness requires the configured deepseek model tag, not merely an open port.
- Failure mode 4: server dies after launch. **Guardrail 4:** owned PID/process identity plus subsequent runtime/Gateway health checks surface failure rather than assuming startup success.

## Stage 16: Refresh managed agent context truthfully
**Invariant:** the handoff flag says READY only if the refresh completed; a timeout/failure is DEFERRED and must not masquerade as success.

- Failure mode 1: context worker hangs. **Guardrail 1:** 20-second parent deadline and owned child cleanup.
- Failure mode 2: worker exits unsuccessfully. **Guardrail 2:** contextRefreshReady stays false and STREET_ADVISORY_PORTABLE_CONTEXT_READY is `0`.
- Failure mode 3: stale prior environment says ready. **Guardrail 3:** launcher writes the current launch result explicitly and dashboard receives READY/DEFERRED status.
- Failure mode 4: deferred refresh blocks all recovery. **Guardrail 4:** dashboard may perform its governed fallback refresh while preserving truthful launcher status.

## Stage 17: Start and verify private OpenClaw Gateway
**Invariant:** Gateway starts only after validated config commit and must answer the private health/handoff checks within the bounded parent deadline.

- Failure mode 1: Gateway child crashes during startup. **Guardrail 1:** parent-supervised controller reports child exit and stops before dashboard handoff.
- Failure mode 2: Gateway hangs while process remains alive. **Guardrail 2:** 125-second parent deadline plus phase/liveness breadcrumbs; existence of a PID is not treated as progress.
- Failure mode 3: wrong process owns the port. **Guardrail 3:** preflight blocks unknown port owner and Gateway ownership identity is recorded after Street starts it.
- Failure mode 4: Gateway starts with invalid policy. **Guardrail 4:** impossible because bundled config validation and atomic commit are required first; policy failure stops before Gateway launch.

## Stage 18: Dashboard session, learning, and ongoing USB persistence
**Invariant:** dashboard work and governed learning persist to the USB source of truth; operational failures remain observable and recoverable.

- Failure mode 1: dashboard never reaches first-menu handoff. **Guardrail 1:** 30-second bounded handshake; launcher reports failure rather than declaring startup complete.
- Failure mode 2: model turn stalls. **Guardrail 2:** existing first-chunk/chunk-stall/total-turn watchdogs and live AI-status phase/timing reporting remain active.
- Failure mode 3: USB fills during learning/logging. **Guardrail 3:** startup reserve reduces risk; atomic file writers prevent partial authoritative replacement; write errors propagate rather than silently acknowledging learning.
- Failure mode 4: USB is unplugged mid-session. **Guardrail 4:** persistent writes fail visibly; authoritative state is never assumed to have been copied to a host fallback.

## Stage 19: Shutdown, safe removal, second-PC boot, and optional knowledge merge
**Invariant:** owned services stop, the USB already contains authoritative state, and knowledge exchange occurs only through an explicit guarded merge.

- Failure mode 1: Ollama/Gateway remains alive and holds the drive. **Guardrail 1:** cleanup targets only owned process identities and reports cleanup state before exit.
- Failure mode 2: user expects a giant copy-back and removes USB during it. **Guardrail 2:** F31 has no normal host-staging copy-back; console states that USB-authoritative state already resides on the drive.
- Failure mode 3: second PC assigns a different drive letter. **Guardrail 3:** Stage 11 relocation/root-derived paths make the appliance drive-letter independent.
- Failure mode 4: USB and laptop both gained different knowledge. **Guardrail 4:** U2/K preview/governed merge uses conflict preservation and refuses to run while the portable launcher lock is active.
- Failure mode 5: a merge is interrupted. **Guardrail 5:** sync journals/atomic replacement preserve recoverability; normal startup does not automatically perform knowledge merge.

## Final portable acceptance test

The decisive physical acceptance path is: certify an existing USB; boot it on Windows computer A; let Street complete a governed learning cycle; shut down normally; move the same USB to compatible computer B with a different drive letter; boot without relying on computer A; verify the learned knowledge is present; optionally return home and use U2/K preview/merge. Offline regression and archive audits cannot substitute for that hardware/Windows test, but every stage above is designed to fail loudly and preserve the authoritative USB state when its invariant cannot be proven.
