# Street Advisory v25.2 PRETEST-HARDENED / F53 Whole-Program Audit

Status: **PASS - SOFTWARE/PACKAGE**

Native Windows + physical USB certification: **PENDING OPERATOR RUN**

## Audit method

F53 is a pre-physical-test hardening revision of F52, not a feature expansion. The audit inventories every shipped file, machine-scans the complete textual/code surface, compiles/parses supported source formats where this Linux build host can do so, runs the complete historical regression corpus, and manually reviews every high-risk match around destructive file operations, process ownership, state mutation, path/identity trust, recovery journals, waits/timeouts, and fallback behavior. This is intentionally stronger and more honest than claiming a human literally eyeballed every one of roughly 150,000 shipped text lines.

The untouched F52 baseline passed **1328/1328** pytest cases. After the hardening changes and new regressions, the pre-seal F53 tree reached **1380 PASS / 6 expected seal-only failures / 1386 total**. The six expected reds are only the not-yet-regenerated manifest and whole-program plain-text source bundle. Historical standalone regressions are **10/10 PASS** and the PowerShell parser/recovery guard is **3/3 PASS** before sealing.

## Confirmed F52 defects corrected before physical testing

1. Upgrade restore could erase an untouched current state item if the first move-to-rollback operation failed before a rollback copy existed. F53 adds a durable per-item phase journal, exact owned transaction paths, conditional cleanup, and deterministic next-run repair.
2. Whole-program restore points used direct overwrites and deleted the transaction backup directory even when automatic rollback itself failed. F53 hash-verifies backups, activates/rolls back atomically, verifies committed hashes, and preserves manual recovery material when rollback cannot be proven complete.
3. Several recovery/cleanup journals proved containment but not exact transaction/session ownership. F53 binds stage, rollback, hybrid session, OpenClaw cache/commit/config-backup paths to exact Street-generated leaf identities before recursive mutation.
4. U1 refresh could reach mutable replacement while pending session/cache/commit recovery still existed. F53 repairs USB-contained upgrade-restore state and refuses refresh while host/session recovery markers or private-port activity remain.
5. Stage 5 physical evidence was portable-instance-bound but not exact-build-bound. F53 also binds it to release version, package revision, and portable-integrity SHA, so a control-layer refresh invalidates stale A->B->A proof.
6. Several authoritative state writers retained weaker non-atomic fallbacks. F53 makes authoritative decision/state persistence fail closed when the atomic writer is unavailable instead of silently changing durability semantics.

## Three-layer mitigation matrix

| Failure class | Layer 1 - prevent | Layer 2 - detect/contain | Layer 3 - recover/degrade safely |
|---|---|---|---|
| Interrupted upgrade restore | verified snapshot + clean/quiescent restore boundary | durable phase/item journal + exact stage/rollback leaf identity | next-run deterministic repair; ambiguous state fails closed and keeps recovery material |
| Interrupted U1 promotion | sibling staging + pre-mutation checks | promotion journal + exact appliance/transaction path identity | rollback tree retained until final integrity proof; recovery refuses ambiguity |
| Torn/power-loss writes | required atomic sibling-temp persistence for authoritative state | hash/readback verification and durable journals | prior copy/snapshot/journal repair on next launch; fail closed if writer unavailable |
| Low disk during snapshots | measure exact mutable snapshot payload | require payload + 64 MiB margin + 2 GiB free reserve | keep five newest verified snapshots; prune only older verified copies, never active restore target |
| USB move/disconnect | portableInstanceId, no trusted drive-letter identity | path/reparse/session identity checks + USB identity watchdogs | bounded reacquire/retry where safe; otherwise rollback/refuse and require clean remount |
| Stale/foreign process | owned PID plus creation/start identity | process-tree/port checks and private-port ownership verification | unload/owned termination/escalation plus independent port/PID quiescence proof |
| OpenClaw/plugin breakage | controlled provisioning separate from boot | runtime inspect + targeted plugin quarantine | session-only core OpenClaw fallback; local AI remains available |
| Search/provider outage | diversified provider portfolio | per-provider circuit breaker with cooldown/half-open states | learner waits/resumes same pending question; no fake report/knowledge, source exhaustion stays distinct |
| Corrupt settings/config | atomic persistence | schema/parse validation; corrupt copy preserved | regenerate safe defaults where valid or fail closed with explicit diagnostic |
| Stale physical certification | portable instance identity | releaseVersion + packageRevision + portable-integrity SHA | force Stage 5 recertification for the current build |
| Foreign/stale local cache | portableInstanceId + session ID + current host owner record | exact `oc-<sessionId>`/session leaf binding and root containment | scoped cleanup only for proven Street-owned cache; foreign/ambiguous material preserved |
| U1 after crash | clean private-port/session preflight | pending recovery markers block refresh | USB-contained restore repair first; host-local recovery must complete through normal launcher |
| Unknown/ambiguous recovery state | no speculative mutation | exact schema/path/identity/phase checks | fail closed, preserve evidence/recovery copies, surface manual recovery path |
| Normal restore-point failure | pre-restore safety point + hash-verified transaction backup | atomic activation + committed SHA verification | atomic rollback; transaction backup retained if rollback fails |
| Authoritative learner/review/policy state writes | required atomic writer | backup/durable flags + schema/readback contracts where applicable | refuse mutation rather than fall back to weaker persistence |

## Code-quality decision

Several mature PowerShell modules are large. F53 does **not** cosmetically split those modules before physical certification because broad refactoring would increase change surface without addressing a demonstrated failure. The hardening instead removes unsafe alternate persistence/cleanup behaviors at the boundaries that matter. Post-certification modularization remains technical debt, not a pre-test blocker.

## Physical boundary

No Linux/offline audit can guarantee every conceivable hardware, Windows policy, antivirus, USB-controller, power-loss, or third-party service failure. Unknown or contradictory state is therefore deliberately handled by fail-closed behavior and retained recovery evidence rather than guessed repair. Native Windows + real USB Stage 5, Stage 6, and final portable certification remain required before calling the appliance physically certified.

Final sealed-tree, exact-ZIP, manifest/source-index, file-count, and hash evidence is appended only after those artifacts pass.


## Final software/package evidence

- Untouched F52 baseline: **1328/1328 pytest PASS**.
- F53 pre-seal after hardening: **1380 PASS / 6 expected seal-only failures / 1386 total**.
- First complete audit-pending sealed F53 candidate after evidence-count correction: **1386/1386 pytest PASS**.
- Historical standalone regression programs: **10/10 PASS**.
- PowerShell parser/recovery guards: **3/3 PASS**.
- Core manifest payload: **455 files**.
- Whole-program normal-text source index: **471 files excluding the source bundle itself**.
- Packaged source counts: **144 PowerShell / 186 Python / 24 JSON / 23 BAT**.
- Pre-final-seal line-oriented scan: **154,833 textual/code lines including the generated source copy; 76,451 excluding that generated duplication; ~55,013 runtime-oriented lines outside tests/docs/READMEs**.
- All Python compiled on Python 3.13; all 24 JSON files parsed; all 23 BAT files used CRLF and no UTF-8 BOM.
- Mechanical high-risk scan findings were manually triaged. The sole `Invoke-Expression` text hit is a self-test prohibition pattern, and fixed-drive hits are test/migration fixtures rather than current drive-letter identity assumptions.

The PASS above is software/package evidence only. Native Windows PowerShell 5.1, bundled Ollama/OpenClaw execution, physical USB disconnect/remount behavior, actual Computer A -> B -> A continuity, and the final portable certification BAT remain operator-run acceptance gates.
