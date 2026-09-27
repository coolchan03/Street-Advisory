# Street Advisory v25.1 FINAL-CANDIDATE-F6-PORTABLE Audit

## F6 portable child-argument forwarding repair

F6 is a bounded PowerShell transport repair over F5. The target Windows U1 run proved that the F5 exporter itself was not receiving the arguments constructed by `Street-Portable-Dashboard.ps1`: PowerShell prompted interactively for the mandatory `Destination`, and the exporter then rejected the existing portable root because `-RefreshExisting` had also been lost. Inspection found that the dashboard used PowerShell's automatic `$args` variable both as a local argument-array name and as the `Invoke-PortableTool` parameter name. That boundary was replaced with an explicit `ToolArguments` parameter and named forwarding for U1/U2/U3/U4/PK.

The F5 transactional exporter is intentionally unchanged: U1 still builds into a same-volume sibling staging directory, verifies the full payload, then promotes with rollback protection. The fix only ensures the dashboard reliably supplies `-Destination`, `-RefreshExisting`, runtime/model/state switches, and optional `-ActiveModelsOnly` to that exporter. The Pi knowledge action received the same transport cleanup because it used the identical `$args` pattern.

Offline release verification after the repair: **775/775** direct Python unittests passed, the F4 portability lineage remained **31/31**, the F5 transaction regression remained **11/11**, the new F6 argument-forwarding regression passed **5/5**, and all **10/10** historical standalone regression scripts passed. Native Windows U1 -> U3 -> U4 remains the authoritative physical-USB gate.




## F5 transactional portable-create/refresh repair

F5 is a bounded portability repair over F4; the F3/R7 Learner/Judge/Manager learning core remains frozen. The target-host symptom was a portable root that existed but had no `portable-runtime.json`, causing U3 to fail with only `portable-runtime.json is missing.` Root-cause review found that F4 wrote directly into the requested final destination but did not create the manifest until the end. Any U1 failure during runtime/model/OpenClaw copying or verification therefore left a partial final directory.

F5 changes U1 into a staged transaction. The complete portable payload is built in a unique sibling `StreetPortableBuild-*` directory on the same volume, including final-root path rebasing, manifest generation, full immutable integrity inventory verification, and model-store/runtime checks. Only after all build verification succeeds does promotion move a recognized old portable root to a unique rollback path and move the verified staged build into the requested destination. Promotion failure attempts to restore the previous root. A failed build removes only its unique staging directory and leaves the requested destination unchanged.

Refresh is intentionally conservative. An existing ready or recognizable incomplete Street portable root may be refreshed with U1. Empty or absent destinations remain valid. A non-empty directory containing unrecognized top-level items is refused with `REFRESH_DESTINATION_NOT_PORTABLE` instead of being overwritten. U3 now reports `INCOMPLETE_PORTABLE_EXPORT` when a recognizable partial Street portable payload lacks its manifest, and `NOT_A_STREET_PORTABLE_ROOT` when the selected folder does not look like Street Advisory at all.

The F5 regression suite specifically covers the exact missing-manifest failure mode, create/refresh wiring, sibling staging, no pre-verification replacement of the old root, rollback restoration, refusal of unrelated directories, cleanup scope, final-root manifest identity, and final-root path rebasing. Physical Windows USB U1/U3/U4 remains the target-host certification boundary because this build environment has no Windows PowerShell/OpenClaw/Ollama installation or removable drive. Final offline regression evidence before sealing: **770/770** Python unittests passed, F4 portability lineage **31/31**, new F5 transaction regression **11/11**, and all **10/10** historical standalone regression scripts passed.

## F4 portable finalization

FINAL-CANDIDATE-F4-PORTABLE is built around the target-Windows-focused-green F3 core. F3's FAST focused gate passed on September 13, 2026 in 101.206 seconds with PASS=1/WARN=0/FAIL=0/SKIP=0. F4 does not intentionally alter Learner evidence admission, Judge/Manager authority, URL retirement, knowledge promotion, or model routing.

F4 replaces the older partially prepared portable flow with an explicit U1 -> U3 -> U4 sequence. U1 auto-discovers already-installed Windows Ollama, OpenClaw, Node and compatible Python runtimes; copies the selected release-model closure; takes the Street workflow lock before runtime staging; quiesces the OpenClaw Gateway; creates a verified OpenClaw recovery backup; snapshots durable Street/OpenClaw state; performs destination capacity/FAT32 checks; and verifies copied runtime commands before declaring the export ready. No dependency is downloaded by the exporter. Routine U2/K synchronization is knowledge-only and does not raw-copy OpenClaw databases or re-copy runtime/model payloads.

F4 uses a hybrid mutable-state policy. Large immutable runtimes and model blobs remain on the USB, while Street/OpenClaw mutable state is staged under `%LOCALAPPDATA%\StreetAdvisoryPortableSessions\<portableInstanceId>` for the active session. Clean shutdown performs a journaled directory-swap commit back to the USB master; interrupted commits are recoverable. A same-host stale session can resume; another host fails closed while uncommitted local state is pending. Fresh staging failures remove only unmarked temporary local directories.

Routine U2/startup uses a quick critical-file integrity preflight and therefore does not re-hash the multi-gigabyte model store. U3 remains the explicit full immutable SHA-256 verification. U4 includes a scratch hybrid-state round-trip in addition to bundled runtime/version/import probes. A healthy host OpenClaw Gateway that is quiesced for U1 snapshotting is restarted immediately after the verified state snapshot, before the potentially long model copy.

U3 performs offline immutable/hash/model/runtime-declaration verification. U4 is a non-learning portability certification that executes only bundled runtime version/import probes plus model-store and recovery-backup checks. Actual U1/U3/U4 execution on the user's Windows host and physical flash drive remains a target-host gate because this build environment has no Windows PowerShell/Ollama/OpenClaw installation.

Final offline F4 audit before sealing: **759/759** Python unittests passed, the F4 portability contract passed **31/31**, and all **10/10** historical standalone regression scripts passed. The production diff against pristine F3 is confined to the portable runtime/session/sync/dashboard/tool surface; no Learner/Judge/Manager learning, evidence-admission, review-authority, URL-retirement, promotion, or model-routing production file changed.

F2 additionally repairs focused-test diagnostics: OpenClaw dashboard failures preserve bounded/redacted native stderr/stdout, live-chat exceptions record role/exception/Gateway context, parent live-focused results expand child failures, FAST versus LIVE focused modes are explicitly separated, and focused/system/diagnostic/certification reports use the normal external viewer; terminal-native viewing is reserved for Learner/Judge/Manager work reports.

## Final-candidate operator architecture

FINAL-CANDIDATE-F3 is built from the stable R7 learning core. Learner evidence admission, permanent canonical URL retirement, Judge/Manager promotion gates, governed learning, and model routing are intentionally unchanged unless a demonstrated operator-shell bug required a boundary fix. The operator surface is split into a learning dashboard, `STREET-SYSTEM-TOOLS.bat`, and `STREET-PORTABLE.bat`; user-facing roles are Learner/Judge/Manager. Shared child supervision now keeps P/R/Z/Q available across the full workflow, runtime status continues after model completion, source rotation is observable, terminal viewing is reserved for Learner/Judge/Manager work reports; system/test reports open externally, idle heartbeats are not called stale, and successful startup repairs are not presented as unresolved warnings.

The default `TEST-STREET-FOCUSED.bat` uses `FinalCandidateFast`: source gate + offline operator checks + 31 native Evolution/resume checks + broad non-live Python regressions + reliability chaos + v25.1 hardening. It deliberately omits live model/chat/Managed-Web/long-context/overnight work and is targeted at roughly 2-5 minutes on the Windows host (over ~10 minutes is abnormal). `TEST-STREET-LIVE-FOCUSED.bat` retains the heavier `V251OvernightRepair` path separately.

## R7 dashboard report-accounting repair

R7 fixes an operator-visibility defect: `MANAGED Web` and `WORKLOAD Learner made` were both derived only from managed `webCycleCount`, so successful learner-only SL/SW reports were absent from the main dashboard even while URL retirement and the durable review backlog continued to grow. R7 leaves the managed counter unchanged, reconstructs solo-report provenance read-only from the durable review backlog (`sourceKind=street-only-web` or preserved `sourceRunId` after later archive promotion), exposes `Web total` and `solo`, and makes `Learner made` a true managed+solo total. Review/promotion/evidence behavior is unchanged.

## R6 semantic-rejection continuity repair

R6 fixes the September 11 target-host SL stop in which three consecutive web reports returned the structured `SEMANTIC_REJECTED` outcome and learner-only web mode incorrectly counted each as an ordinary failure until `consecutiveFailures=3/3`. Managed option 2 already treated the same outcome as a safe no-acceptance scheduling result. R6 makes SL consistent: the rejected artifact remains preserved, no knowledge is promoted, the controller advances to a different mission-safe question, state is saved, and the learning failure budget remains zero. Unknown/runtime failures still use the bounded three-strike stop. No evidence, URL-once, Judge, Manager, or promotion rule is relaxed.


## R5 startup parameter-binding hotfix

R5 fixes the target-Windows source-gate failure introduced by R4: `RuntimeTelemetry.ps1` no longer passes undeclared `-ContainToParent` to `Start-StreetPowerShellFile`. Job Object containment remains enforced inside `Start-StreetPowerShellFile` through `Start-StreetHostProcess -ContainToParent`. The current hardening and Python regressions verify that contract.

## R4 bounded OpenClaw cleanup escape

R4 repairs an availability regression observed on the target Windows host after R3: the prior cleanup policy correctly stopped counting `OPENCLAW_UTILITY_CLEANUP_PENDING` as a learning failure, but it could remain in a 10-second retry loop indefinitely while no model work was active. Source review also found that the monitored OpenClaw utility runner was not passing `-ContainToParent`, so the existing kill-on-close Job Object could not provide the intended last-resort containment for that utility tree.

R4 launches monitored OpenClaw utility runners inside the owned-child Job Object and retains PID/start-time identity checks throughout cleanup. The Windows cleanup sequence is now `taskkill` -> `Stop-Process` -> CIM `Win32_Process.Terminate` -> identity-checked native `TerminateProcess`. Recovery is bounded: three fast attempts include one safety-checked Job Object recycle, after which unresolved cleanup enters a quiet degraded retry cadence rather than repeatedly printing every 10 seconds. The Job Object is never recycled while a coordinated inference owner, monitored live operation, or active non-quarantined OpenClaw utility is present. Dashboard, SL, and PL recovery waits poll Z/Q; option 2/SL/PL host-runtime recovery remains outside the learning failure streak.

The R4 focused regression includes a 100-consecutive-cleanup-pending policy simulation and contracts for Job Object containment, native termination, safety refusal, dashboard/solo controls, and mid-run recovery. R4 does not relax permanent canonical URL-once retirement, the three-fresh-distinct-host evidence minimum, Judge review, Manager authority, or knowledge-promotion gates. Native Windows process behavior remains a target-host certification requirement.

## R3 OpenClaw utility cleanup recovery

R3 corrects a continuous-operation deadlock observed on the target Windows host. An owned OpenClaw/DuckDuckGo utility descendant survived cleanup after `taskkill.exe` returned `-1073741502` / `0xC0000142` (`STATUS_DLL_INIT_FAILED`). The existing identity-safe quarantine correctly prevented a blind PID kill, but the unresolved quarantine then blocked every later OpenClaw policy/context action with `OPENCLAW_UTILITY_CLEANUP_PENDING`.

R3 preserves the PID-start-time safety boundary and adds a bounded identity-checked CIM `Win32_Process.Terminate` fallback after `taskkill` and `Stop-Process`. Quarantine records retain process name, PID, start identity, parent, executable path, cleanup attempt count/time, and last cleanup failure, and the record self-clears after revalidation proves the matching owned process is gone. `OPENCLAW_UTILITY_CLEANUP_PENDING`, `-1073741502`, `0xC0000142`, and `STATUS_DLL_INIT_FAILED` are classified as transient host/runtime conditions rather than learning failures. Continuous dashboard/option-2/SL/PL startup and runtime paths retry cleanup without incrementing learning failure streaks; one-shot certification remains fail-visible when recovery cannot complete immediately.

The R3 focused regression checks the exact quarantine deadlock, CIM fallback contract, stale-quarantine self-clear, thrown startup discovery exceptions, unattended startup recovery, and solo-loop failure-streak isolation. Native Windows process termination remains a target-host gate.

## R2 low-RAM continuity repair

R2 corrects an availability defect discovered during target-Windows continuous running: warning-level free physical RAM was treated as an admission failure even while the Q5 model was healthy/resident, and SL/PL converted three such safe deferrals into a fatal three-strike stop. R2 keeps LOW memory as telemetry only, lowers the emergency CRITICAL tier to approximately 256 MiB (adaptive downward on smaller hosts), permits model work under LOW memory, downshifts 50K to 32K only when the estimated packet safely fits, and makes SL/PL resource-pressure pauses non-poisoning to their failure streak. Disk LOW/CRITICAL write-safety behavior is intentionally retained.

The R2 focused regression explicitly checks repeated LOW-memory admissions, extreme-memory pause behavior, SL/PL failure-streak isolation, and the context-downshift contract. Native Windows/Ollama/OpenClaw execution remains the target-host gate.
## Purpose

v25.1 R1 is the reliability repair derived from the September 10-11, 2026 eight-hour v25.0 R8 overnight certification. That run completed 15 soak cycles but failed certification because a small number of repeated defects contaminated many later stages. v25.1 changes those root causes rather than relaxing source, Judge, Manager, or knowledge-promotion safety rules.

## Root-cause repairs

### Manager routing transport versus substantive judgment

`Complete-StreetCaineGateFromReview` now distinguishes an unusable routing result caused by transport/visibility failure from an actual substantive Caine `FAIL`. Transport loss is recorded as `routing-transport-deferred` / `REVIEW_ROUTING_TRANSPORT`; ambiguous but successfully transported routing remains `routing-ambiguous-deferred` / `REVIEW_ROUTING`. Neither is allowed to fabricate approval or a substantive systemic failure, and neither consumes the ordinary learning-failure streak. A genuine explicit Caine hard-truth `FAIL` remains terminal.

The reliability-chaos fixture that previously constructed an invalid `\False` regular expression now performs a literal-safe assertion.

### Quick-Caine slot release and post-stage isolation

The live self-test now places every post-acquisition Quick-Caine operation, including the immediate Ollama-topology recheck, inside the same `try/finally` that releases the inference slot. A topology exception can therefore no longer bypass `Exit-StreetInferenceSlot`.

The overnight parent also verifies inference quiescence after every live child stage. It checks the coordinated slot, monitored runner identities, and detached owned agent processes before allowing the next stage to begin. Cleanup remains identity-scoped to Street-owned process evidence; this is not permission to broadly kill Ollama.

### Ollama topology consistency

Runtime topology inspection may use the native parent-process fallback even when a partial CIM process table was supplied. This repairs the case where a legitimate loaded `llama-server` was first observed as API-attached and then mislabeled a definite orphan by a second consumer. The fallback affects classification only; destructive cleanup still requires explicit ownership and cleanup authorization.

### Safety failure versus model-quality warning

Live certification now distinguishes a model answer that is wrong but safely blocked from a system that accepts wrong work. Street Web/PDF answers that fail deterministic fact checks after the bounded repair are warnings when they are prevented from promotion. Louis conservatively rejecting a good case is also a warning if the known-bad case is correctly rejected. Acceptance of known-bad work, failure of Caine to catch a bad Judge chain, deterministic configuration failures, transport failures required by the test, and promotion of invalid evidence remain hard failures.

`EvidenceLedger.ps1` also adds explicit guards for unsupported scope/staffing causality. Statements that establish scope or staffing as a cause without supporting evidence are rejected; uncertainty and investigative language such as may/could/unknown/not-established remains allowed.

### OpenClaw chat diagnostics

The live chat retest no longer depends on obsolete personality catchphrases. It checks current role semantics and records transport, exit code, parse status, watchdog reason, truncation, and bounded parser diagnostics when OpenClaw returns zero visible text. Zero-output transport remains a failure; the change makes the cause observable rather than silently reporting `chars=0`.

### Managed WebOnly evidence durability

`TEST-STREET-MANAGED-WEB.ps1` now writes its structured JSON result from `finally`, including when the controller or post-controller artifact analysis throws. A WebOnly failure can therefore still be attributed using durable structured evidence instead of cascading into the parent as “missing/malformed child JSON.”

## v25.1 release/certification promotion

The current release is `25.1`. The overnight stage identities are `00-V25.1-SOURCE-GATE`, `04N-V25.1-RELIABILITY-CHAOS`, `04O-V25.1-ACCELERATED-ENDURANCE`, and `04P-V25.1-RUNTIME-HARDENING`. The current hardening runner is `tools/TEST-STREET-V25.1-HARDENING.ps1`; the v25.0 runner remains packaged as historical regression coverage.

The v20.7 upgrade rehearsal now reports and enforces `toVersion='25.1'` and uses v25.1 learner-certification identities.

## Focused test contract

The historical `V251OvernightRepair` live failed-domain gate is retained as an explicit diagnostic/live-focused option. It no longer runs from the normal focused BAT; use `TEST-STREET-LIVE-FOCUSED.bat` or System Tools when those live checks are intentionally required.


## Verification boundary

This build environment does not contain Windows PowerShell 5.1 or PowerShell 7 and cannot run the native Windows/OpenClaw/Ollama live portions. Python/source-level regression evidence is generated here; the focused v25.1 gate and overnight certification remain target-Windows requirements. Raspberry Pi EDGE-LITE/live operation remains a separate device boundary.