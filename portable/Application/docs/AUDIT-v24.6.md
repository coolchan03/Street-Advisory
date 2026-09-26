# Street Advisory v24.6 Audit

## Status

**Reliability Kernel implemented and source-audited from the v24.5 frozen baseline. Target-Windows PowerShell/OpenClaw/Ollama/GPU re-certification is still required.**

v24.6 is a controller/operating-system reliability release. It does not redesign Street's research intelligence or loosen evidence gates. Its purpose is to make long-running option-2 and overnight operation recover more safely from file corruption, stale backups, partial commits, sleep/clock changes, low resources, provider-specific outages, runtime drift, and repeated poisoned work.

No finite audit can prove freedom from every bug and no synthetic test can physically reproduce every hardware failure. The release therefore separates deterministic program-level recovery evidence from target-machine and destructive-hardware gates.

## Reliability changes

1. **Critical JSON recovery.** `ReliabilityGuard.ps1` provides validated primary/backup recovery. Corrupt primaries are quarantined; validated backups are restored through durable atomic writes and re-read. Both copies invalid => fail closed. Unsupported newer schemas are never silently downgraded.
2. **Versioned state.** Critical state includes monotonic generations so recovery can recognize rollback instead of treating any parseable backup as current truth.
3. **Append-only URL-retirement ledger.** Permanent source retirements are recorded as sequence-numbered, SHA-256 chained append-only records. The JSON history remains a fast snapshot, but recovery replays newer ledger entries so a stale backup cannot violate exact URL-once governance.
4. **Torn-tail versus tamper distinction.** Only a physically incomplete non-JSON final ledger tail can be quarantined/truncated after the preceding chain is proven valid. A parseable but chain-invalid/tampered record fails closed.
5. **Durable critical writes.** Critical writes use write-through, explicit flush-to-disk, atomic replace and exact readback. Diagnostic logs do not pay that cost.
6. **Cross-file reconciliation.** Accepted Web work is reconciled by stable work/capsule identity. Derived Web counters and recent commit IDs can be repaired from authoritative accepted records; conflicting authoritative records stop rather than being guessed through.
7. **Deterministic commit identity.** Accepted work receives a deterministic commit ID. Restart replay cannot double-promote one work item or increment its Web-cycle count twice.
8. **Disk/memory guard.** Preflight classifies storage and physical memory as healthy/low/critical. Critical pressure refuses new expensive work while preserving state. Low memory can safely select 32K only when required tokens fit; otherwise extended work is deferred.
9. **Time discontinuity handling.** Heartbeat/monotonic timing detects sleep/hibernate-sized forward gaps and backward wall-clock jumps. Street revalidates lock/checkpoint/runtime/resources and never launches a catch-up storm.
10. **Provider circuit breakers.** Repeated provider-specific transport failures open bounded cooldowns; successes close them. Source irrelevance/exhaustion does not poison provider health, and the three-host minimum remains unchanged.
11. **Source-limited cooldown.** Consecutive source-limited results only change scheduling pressure. Successful reviewed Web learning resets the streak.
12. **Runtime dependency fingerprint.** Long-running work fingerprints release, Python, OpenClaw, Ollama/model, learner and objective. Material drift forces safe-boundary revalidation.
13. **Heartbeat/liveness.** The dashboard distinguishes active, bounded-slow, recovery, stale and unknown controller state while leaving lock ownership in `ControllerLock.ps1`.
14. **Exact-failure quarantine.** Repeated identical failure fingerprints on one work item preserve evidence and rotate that item without promoting it or allowing it to shut down unrelated work. SOURCE_LIMITED and legitimate reviewer decisions are excluded.
15. **Semantic-rejection state safety.** A real-source memo may fail the substantive validator while its work journal is still `reserved`; `reserved -> rejected` is now a valid terminal transition, eliminating the production `Invalid work transition reserved -> rejected` crash without promoting the rejected work.
16. **Manager failure provenance.** Routing-only Manager transport/ambiguity failure is distinguished from a genuine substantive Manager `FAIL`; only the latter is labeled a systemic coaching failure. Deterministic configuration failures and genuine terminal Manager semantics remain non-quarantinable fail-closed classes.
17. **Bounded cleanup retention.** Old disposable unattended-run and diagnostic artifacts may be pruned through the existing protected-path cleanup flow; authoritative state, knowledge, checkpoints and retirement history are never cleanup targets.
18. **Required isolated chaos certification.** `tools/TEST-STREET-RELIABILITY-CHAOS.ps1` contains 29 certification-only failure scenarios and is required by focused/broad/overnight Windows gates. Production state mutation is prohibited by the test contract.

## Chaos coverage

The isolated chaos tool covers 29 cases: corrupt-primary recovery, newer-backup-generation recovery, unrecoverable dual corruption, retirement-ledger replay, corrupt-history + ledger replay, ledger tamper, atomic-write interruption, disk critical, memory critical, forward sleep gap, backward clock jump, stale lock/PID reuse, single-provider failure, provider circuit open/recovery, source-limited cooldown, runtime-fingerprint drift, heartbeat write failure/staleness, commit replay idempotency, poisoned-work quarantine, cooldown reset on success, semantic rejection from reserved state, Manager routing-transport distinction, genuine Manager substantive failure, cross-file mid-commit reconciliation, Judge routing fail-closed, Manager routing fail-closed, and support-bundle/diagnostic redaction.

Broad `T` invokes this same isolated tool on Windows. The super-comprehensive overnight exam adds required stage `04N-V24.6-RELIABILITY-CHAOS`, and the overnight capability ledger/handoff requires it to PASS.

## Existing safety contracts retained

- minimum three fresh distinct Web hosts;
- completed canonical URL retirement and source provenance;
- one bounded Learner substantive repair, then semantic rejection/rotation;
- Judge routing-only transport failure -> `REVISE`, never ACCEPT;
- Manager routing-only transport failure -> `FAIL`, never PASS;
- full reviewer-turn transport failure remains a real failure;
- independent Learner/Judge/Manager work and fail-closed promotion;
- one workflow/inference lane and owned-child watchdogs;
- checkpoint/resume and bounded 32K/50K context policy;
- controller-owned deterministic finance;
- 1,080 protected built-in law-firm pricing/profitability questions;
- portable/EDGE-LITE separation and no false Pi/USB certification.

## Comprehensive-exam assessment

The overnight exam now covers the normal program surface plus explicit failure-path recovery: package/release integrity, Python transport, native PowerShell/static guards, installed OpenClaw schema/provider policy, Ollama/model/context/topology, real Web search/fetch, exact managed WebOnly, source governance, reviewer routing, resume/checkpoints, PDF and regular learning, question governance, structured finance, feedback/reporting, diagnostics/privacy, cleanup, portability/sync, model qualification, runtime controls, long context, live chat, EDGE-LITE contracts, final handoff, diversified soak, support-bundle generation, and the required v24.6 reliability-chaos stage.

It is intentionally **not described as testing literally everything that can happen**. Safe deterministic tests cannot physically induce arbitrary power cuts, a dying SSD/controller, kernel/GPU-driver crashes, router/ISP failure, or a forced Windows update/reboot without risking the user's machine. The journaling/recovery semantics protect those classes, while physical destructive validation remains optional/manual.

## OpenClaw session/chat history boundary

Street Advisory's durable knowledge is not the same thing as OpenClaw dashboard session transcripts. v24.6 does not auto-delete sessions and portable sync does not merge machine-local reliability/session clutter into accepted knowledge. A future session-maintenance command should use OpenClaw's official dry-run/cleanup/delete lifecycle and must explicitly exclude Street workspaces, learning state, capsules, source history and retirement ledger.

## Offline verification boundary

This build environment cannot execute Windows PowerShell 5.1, the user's installed OpenClaw Gateway, Ollama/GPU inference, physical USB relocation, real Raspberry Pi behavior, or destructive power-loss/reboot tests. Source/static/cumulative regressions therefore do not constitute native Windows certification.

Required target-machine order:

1. extract v24.6 to a new folder and stop older controllers;
2. run `TEST-STREET-FOCUSED.bat` and require Operator + Evolution PASS, including the isolated 29-case reliability-chaos report;
3. run dashboard option 2 through several normal/source-limited/reviewer/provider outcomes;
4. run `F` and `D`;
5. run broad `T` and require the v24.6 reliability-chaos row to PASS;
6. start a fresh `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` exam;
7. inspect/upload `SUMMARY.txt`, `SUMMARY.json` and `SUPPORT-BUNDLE.zip` for any FAIL/WARN/ABORTED/confusing outcome.
