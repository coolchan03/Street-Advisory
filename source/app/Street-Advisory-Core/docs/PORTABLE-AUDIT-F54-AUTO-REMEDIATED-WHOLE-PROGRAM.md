# Street Advisory v25.2 F54 AUTO-REMEDIATED Whole-Program Audit

**Revision:** `AUTO-REMEDIATED-F54-PORTABLE`  
**Software/package status:** PASS after final sealed-byte whole-program verification.  
**Physical certification:** required on real Windows hosts and the actual removable USB appliance.

## Audit method

The complete shipped text/code surface was machine-scanned. High-risk runtime boundaries were then manually inspected: initialization dependencies, JSON/state validation, path construction, recursive deletion, process termination, network timeouts, authoritative writes, recovery journals, rollback, cleanup evidence, removable-media identity, certification evidence, and resource limits. Tests/docs/generated source were separated from runtime code so raw pattern counts were not mistaken for production defects.

This is not represented as a literal human eyeballing of every comment line. It is a complete line-oriented/static scan plus targeted manual review of every high-risk match and the control/data paths that reach it.

## Diagnostic report

### 1. Initialization and configuration

- **Dependency drift / partial module load.** Primary: authoritative-state modules require their atomic/path dependencies. Secondary: missing capability fails before mutation and preserves recovery state. Simplification: one required capability path replaces weaker per-call fallbacks.
- **Stale or foreign recovery identity.** Primary: recovery/certification records bind to portable instance and current release/integrity identity. Secondary: exact transaction/session naming and reparse checks reject ambiguous state. Simplification: shared identity helpers replace ad-hoc string checks.

### 2. Input and validation

- **Contained path but wrong Street-owned object.** Primary: validate parent containment plus exact leaf/session/transaction identity. Secondary: reject reparse traversal and preserve ambiguous material. Simplification: centralized destructive-operation helpers.
- **Malformed or oversized input/state.** Primary: strict JSON/schema/property allowlists and bounded file/field sizes. Secondary: preserve corrupt authoritative files or refuse mutation. Simplification: bounded native file/JSON operations rather than custom parsers.

### 3. Core execution and logic

- **Transaction rollback after a partially completed first move.** Primary: per-item journal phases and allowlisted item identities. Secondary: hash/readback checks and retained rollback material. Simplification: explicit phase state replaces exception-based guessing.
- **Long-running/no-progress work.** Primary: bounded timeouts/watchdogs. Secondary: provider circuit breakers, cooldowns, resumable pending work and visible WAITING/DEGRADED states. Simplification: one state machine rather than repeated blind retries.

### 4. I/O and integration

- **Torn authoritative writes.** Primary: durable atomic temp/replace. Secondary: parse/hash/readback verification and previous/recovery copy. Simplification: authoritative state no longer has a plain-write fallback personality.
- **Foreign external process/port/cache.** Primary: PID/start-time/executable/state-root identity. Secondary: private ports, exact cache/session identity and independent post-stop verification. Simplification: shared ownership checks instead of component-specific guesses.

### 5. Teardown and error recovery

- **Cleanup destroys the only recovery copy.** Primary: recovery/rollback material is retained until rollback is independently proven. Secondary: durable cleanup-pending/transaction journal and deterministic next-start repair. Simplification: cleanup is an explicit verified phase, not unconditional finally-block destruction.
- **Premature PASS / SAFE-TO-REMOVE.** Primary: central quiescence checks. Secondary: independent process, port, cache and journal verification immediately before certification. Simplification: one safety predicate is reused by shutdown/certification paths.

## Evidence-backed F54 remediations

1. Upgrade-restore recovery rejects unknown, duplicate or incomplete item identities before path construction or mutation.
2. U5 launcher-repair recovery requires exact closure membership and exact Street launcher-repair backup identity.
3. Runtime coordination state requires AtomicFiles; owned temp cleanup requires system-temp containment, exact `SA-Util-*`/`SA-Mon-*` identity and reparse protection.
4. Knowledge lifecycle/transfer authoritative state requires atomic persistence; knowledge-transfer scratch cleanup requires exact Street temp identity.
5. Portable recovery staging/pruning validates exact recovery-archive identity before recursive deletion.
6. Controller-lock metadata uses one durable atomic persistence path.
7. Caine command requests are capped at 64 KiB before parsing; free-form fields are bounded; result persistence is atomic-only.
8. Portable session recovery binds USB runtime/session and local hybrid/OpenClaw cache paths to exact session/portable-instance identity.
9. Street School pruning accepts only exact Street run-name format plus direct-child/reparse safeguards.
10. OpenClaw cleanup uncertainty must persist durable cleanup evidence; failure to record uncertainty is itself a failure.
11. Utility cleanup quarantine persistence no longer swallows atomic-write failure; if the durable quarantine record cannot be written, cleanup uncertainty propagates as a failure instead of disappearing.

## Defense-in-depth matrix

| Failure class | Primary prevention | Independent detection/containment | Recovery/degraded path |
|---|---|---|---|
| Torn/corrupt authoritative state | atomic durable replace | parse/schema/hash/readback | preserved previous copy/journal/snapshot |
| Corrupt/malicious recovery path | parent containment | exact leaf/session/transaction allowlist + no reparse | fail closed and preserve ambiguous material |
| Process/port conflict | private ports | PID + start-time + executable/state identity | bounded owned shutdown + independent PID/port proof |
| USB disconnect/drive change | portableInstanceId, never drive letter | media identity checks at mutation boundaries | bounded same-instance reacquire; otherwise refuse writes |
| Crash mid-transaction | durable phase journal | idempotent phase validation | deterministic repair; retain material on ambiguity |
| Disk exhaustion | payload sizing | margin + reserve checks | retain newest verified snapshots; prune only older verified copies |
| Search outage/rate limit | provider diversity | per-provider circuit breaker/cooldown | preserve pending question; wait/resume without fake knowledge |
| Plugin failure | controlled provisioning | runtime inspect/quarantine | core-only OpenClaw/local-AI degradation |
| Oversized/malformed input | schema/property allowlist | 64 KiB/field/resource bounds where applicable | fail closed before mutation |
| Stale portability evidence | portable instance identity | revision + integrity binding | require Stage 5 recertification after control-layer change |
| Corrupt cache/recovery marker | exact host/session IDs | containment + exact identity + reparse checks | preserve, quarantine or deterministic repair |
| Cleanup uncertainty | owned cleanup helpers | durable `cleanupPending` / post-delete proof | withhold SAFE-TO-REMOVE and retry/recover next start |
| Upgrade/restore failure | verified snapshots | per-item phase journal + hash verification | atomic activation and retained rollback recovery material |
| Controller overlap | kernel mutex | durable owner metadata/start-time validation | reject concurrent owner; recover stale owner only when proven |
| Secret/diagnostic exposure | key material excluded/redacted | bounded diagnostic/source handling | diagnostics remain non-authoritative |
| Liveness/hangs | explicit network/model timeouts | watchdog/progress/health state | bounded retry, cooldown or explicit degraded failure |
| Command bridge abuse | exact command/property allowlist | request/field size limits | refuse before command execution; atomically persist result |

## KISS / code-quality conclusion

Large mature modules were not broadly split merely to make the code look newer. The audit simplifies critical boundaries instead: removes weak persistence fallbacks, centralizes ownership checks, bounds inputs, and makes recovery phases explicit. Broad pre-hardware refactoring would increase regression risk without an evidence-backed reliability benefit.

## Final evidence

- Final sealed source tree: **1,413 / 1,413 pytest cases PASS**.
- Standalone historical regression programs: **10 / 10 PASS**.
- Dedicated PowerShell parser/recovery guards: **3 / 3 PASS**.
- Core manifest payload closure: **462 / 462** exact size/SHA rows.
- Normal-text whole-program source index: **478 / 478** other shipped files.
- Static inventory: **144 PowerShell**, **192 Python**, **24 JSON**, **23 BAT** files.
- Line-oriented audit surface excluding the generated source duplicate: **77,156 text/code lines**; approximately **55,220 runtime-oriented lines** outside tests/docs/README material.
- All production web/API calls found by the static scan have explicit timeouts.
- No production `Invoke-Expression` execution was found; the only textual hit is a guard/test rejecting it.
- Software/package PASS does **not** replace real Windows/USB Stage 5, Stage 6 and final portable certification.

Final hashes for the public ZIP/source/audit are recorded in the external handoff after fresh-ZIP verification.
