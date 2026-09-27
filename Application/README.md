# Street Advisory v25.1

## FINAL-CANDIDATE-F6-PORTABLE

F6 keeps the F3 Learner/Judge/Manager learning core frozen, retains F4's fully self-contained Windows USB design and F5's transactional create/refresh repair, and fixes the Windows PowerShell argument-forwarding boundary so U1 reliably passes `-Destination`, `-RefreshExisting`, runtime/model/state switches, and `-ActiveModelsOnly` to the exporter.

## Fully portable flash-drive workflow

Use `STREET-PORTABLE.bat` from the clean package root:

1. **U1 - Create / refresh fully portable Street Advisory.** Select the intended USB root. F5 builds into a unique sibling staging directory, completes manifest/integrity/model/runtime verification there, then atomically promotes the verified build. A recognized existing portable root is moved aside only during final promotion and is restored if promotion fails. An incomplete F4/F5 root can be repaired in place; an unrelated non-empty folder is refused.
2. **U3 - Verify portable copy.** Full immutable SHA-256 verification plus required runtime/model/state declarations. If `portable-runtime.json` is absent, U3 now distinguishes `INCOMPLETE_PORTABLE_EXPORT` from `NOT_A_STREET_PORTABLE_ROOT`.
3. **U4 - Portability certification test.** Non-learning probes of bundled Ollama, Node, Python, and OpenClaw plus model-store/recovery-backup checks and a scratch hybrid-state round trip.
4. Launch `START-STREET-PORTABLE.bat` only after U3 and U4 pass.

If a new U1 build fails, the prior requested destination remains unchanged and only the unique staging directory is removed. Mutable Street/OpenClaw paths embedded while staging are rebased to the requested final portable root, not the temporary build path.

A fully portable Windows copy contains Street Advisory, `Runtime\Ollama`, `Runtime\OpenClaw`, `Runtime\Node`, `Runtime\Python`, selected `OllamaModels`, Street durable data, private `OpenClawState`, and a verified OpenClaw backup. The bundled launcher sets `OLLAMA_MODELS` to the portable `OllamaModels` store. Routine **U2/K** sync is knowledge-only and does not recopy giant runtime/model data.

Hybrid mutable-state safety remains as in F4: immutable runtimes/models stay on USB; mutable Street/OpenClaw state is staged locally under `%LOCALAPPDATA%\StreetAdvisoryPortableSessions\<portableInstanceId>` and journal-committed back on clean exit.

The Raspberry Pi target remains `100.96.212.65`; Pi exchange is knowledge-only in this Windows package.

---

# Street Advisory v25.1
**FINAL-CANDIDATE-F3 focused-native repair built from the stable R7 learning core**



**FINAL-CANDIDATE-F3 operator finalization:** This candidate deliberately freezes the stable R7 learning/evidence/review core and changes the operator shell around it. The everyday dashboard is now learning-focused and uses only the generic role names **Learner**, **Judge**, and **Manager**. Health/testing/repair/model tools moved to `STREET-SYSTEM-TOOLS.bat`; portable/USB/Pi work moved to `STREET-PORTABLE.bat`. Live work now keeps a workflow elapsed clock and last-progress age after a model response completes, P/R/Z/Q are supervised for the full child-workflow lifetime, source exhaustion publishes replacement-question/cooldown progress, Learner/Judge/Manager work reports open in a titled terminal viewer; system/test/diagnostic reports use the normal external file viewer, idle heartbeat state is reported as `IDLE`, and successful startup repairs are summarized as `STARTUP SELF-REPAIR: READY` rather than as warnings. The Pi SSH target is seeded as `100.96.212.65` in portable settings. F3 passed the target-Windows FAST focused exam on September 13, 2026; F4 now implements the standalone USB appliance layer while preserving the F3 learning core.

**FINAL-CANDIDATE-F3 focused-native repair:** F3 preserves the F2/R7 learning core and corrects the exact Windows FAST-focused failures observed on September 13, 2026. The Operator native fixture no longer assigns to PowerShell's read-only automatic `$Host`; the Manager transport fixture now expects the controller's transport-specific `routing-transport-deferred` state; the v25.1 hardening checks verify the actual Web/PDF transient branches structurally instead of with brittle character-distance regexes. Only Learner/Judge/Manager work reports use the terminal-native viewer. Focused/system/diagnostic/certification reports open through the normal external viewer. F2's bounded OpenClaw diagnostics and FAST/LIVE separation remain intact.


**Focused-test contract for this candidate:** `TEST-STREET-FOCUSED.bat` runs `FinalCandidateFast`. It is intentionally **non-live**: no DeepSeek inference, live OpenClaw chat, Managed-Web certification, long-context run, or overnight soak. It runs the source gate, offline operator checks, the 31-case native Evolution/resume suite, the broad non-live Python regression inventory, the **41-case isolated reliability-chaos certification**, and v25.1 runtime hardening. Normal target time is roughly **2-5 minutes** on the intended Windows host; more than about **10 minutes** should be treated as abnormally slow. The previous expensive live failed-domain gate remains available separately through `TEST-STREET-LIVE-FOCUSED.bat` or System Tools and is not the default test.

**v25.1 R7 dashboard report-accounting repair:** The main dashboard now distinguishes managed Web cycles from the full set of learner reports. Learner-only SL/SW reports are reconstructed read-only from the durable Street-only review backlog using their preserved source provenance, including reports later promoted into the archive. `MANAGED Web` remains the managed-controller count; the new `REPORTS` row shows `Web total` and `solo`, and `WORKLOAD Learner made` now reflects managed PDF/Web plus solo Web output instead of duplicating the managed count. Existing learning, evidence, URL retirement, Judge/Manager review, and promotion behavior is unchanged.

**v25.1 R6 semantic-rejection continuity repair:** Learner-only web mode (SL) now treats a controller-preserved `SEMANTIC_REJECTED` result the same way managed option 2 already does: the rejected report is not promoted, the topic rotates, state is saved, and the event does not consume the ordinary consecutive-failure budget. This prevents three validly sourced-but-rejected memos from terminating SL or repeatedly retrying the same question. Genuine unknown/runtime failures still retain the bounded three-strike stop. Evidence thresholds, permanent canonical URL-once retirement, Judge/Manager authority, and promotion gates are unchanged.

**v25.1 R5 startup parameter-binding hotfix:** Target-Windows startup correctly rejected R4 before execution with `SOURCE_INVALID_NAMED_PARAMETER` because `RuntimeTelemetry.ps1` passed `-ContainToParent` to `Start-StreetPowerShellFile`, whose public parameter contract does not declare that switch. The helper already delegates to `Start-StreetHostProcess ... -ContainToParent`, so R5 removes the invalid caller switch while preserving the intended kill-on-close Job Object containment. The Windows hardening probe and Python regression now validate containment at the helper implementation and explicitly reject the invalid caller form. All R4 bounded cleanup escape behavior remains otherwise unchanged.

**v25.1 R4 bounded OpenClaw cleanup escape:** Target-Windows R3 evidence showed that the new non-poisoning OpenClaw recovery could remain alive forever while printing a cleanup-pending line every 10 seconds. R4 closes that availability gap. OpenClaw utility runners use Street's kill-on-close owned-child Job Object through the shared PowerShell-file launcher (R5 corrects R4's invalid explicit caller switch); the identity-safe cleanup chain adds a native `TerminateProcess` fallback after `taskkill`, `Stop-Process`, and CIM; and bounded startup/runtime recovery escalates from three fast attempts through a safety-checked Job Object recycle into a quiet degraded retry cadence instead of an infinite fast loop. Job recycle is refused while a coordinated inference, monitored live operation, or non-quarantined OpenClaw utility is active. Dashboard/SL/PL recovery polls Z/Q while waiting, and option 2/SL/PL host-runtime recovery stays outside learning failure streaks. The focused gate includes a 100-consecutive-pending regression proving fast recovery is bounded and degraded retry is reached without changing evidence, Judge, Manager, or URL-once semantics.

**v25.1 R3 OpenClaw utility cleanup recovery:** R3 repairs the target-Windows deadlock where an owned OpenClaw/DuckDuckGo utility process survived cleanup after `taskkill.exe` returned `-1073741502` / `0xC0000142`, leaving `OPENCLAW_UTILITY_CLEANUP_PENDING` quarantined indefinitely and blocking later model work. Cleanup now retries with PID-start-time identity checks, `taskkill`, `Stop-Process`, and an identity-checked CIM `Win32_Process.Terminate` fallback; quarantine records preserve process/parent/path/attempt diagnostics and self-clear once the exact owned process is gone. `OPENCLAW_UTILITY_CLEANUP_PENDING` and Windows DLL-initialization failures are transient host/runtime conditions: continuous option 2, SL, and PL recovery waits do not consume learning failure streaks, while one-shot certification still exposes unresolved recovery. Dashboard deferred synchronization also retries transient exceptions thrown during agent discovery. The focused v25.1 gate includes the exact R3 cleanup regression plus current hardening cases.

**v25.1 R2 low-RAM continuity repair:** Warning-level low physical RAM is now advisory rather than a model-admission stop. Street continues working below the former ~2 GiB gate; safe extended turns downshift from 50K to 32K when the estimated packet fits, while packets that genuinely require extended context keep it. Only extreme memory pressure (approximately the 256 MiB emergency tier, adaptive downward on smaller hosts) pauses new model turns. SL and PL now preserve state and retry transient memory/disk pressure without incrementing their three-strike failure counter. The focused v25.1 gate includes the R2 memory-continuity regression and current hardening cases.

**v25.1 R1 overnight reliability root-cause repair:** The September 10-11 v25.0 R8 eight-hour certification completed 15 soak cycles but failed 33 stage rows because a small set of defects repeated across the soak. v25.1 repairs those roots: Manager routing transport is distinct from substantive Caine FAIL; the malformed deferred-routing chaos assertion is fixed; Quick Caine always releases an acquired inference slot even when the post-acquisition topology check throws; runtime topology classification can prove a live parent without granting broader cleanup authority; safely blocked Street/Louis model-quality misses are WARN while unsafe acceptance remains FAIL; unsupported scope/staffing causality is rejected; OpenClaw zero-output chat failures now preserve rich transport diagnostics; Managed WebOnly writes structured evidence from `finally`; and the overnight parent verifies inference/process quiescence after every live child stage. The current hardening stage is `04P-V25.1-RUNTIME-HARDENING` using `tools/TEST-STREET-V25.1-HARDENING.ps1`. At the original v25.1 R1 stage, `TEST-STREET-FOCUSED.bat` launched `V251OvernightRepair` to exercise every repaired overnight failure family. In the current FINAL-CANDIDATE line, the normal focused BAT instead launches the bounded non-live `FinalCandidateFast`; `V251OvernightRepair` is available only through the explicitly labeled live-focused path. Permanent URL-once retirement, the three-fresh-distinct-host Web evidence minimum, fail-closed promotion, and single-inference ownership are unchanged.

**v25.0 R8 web-live-screen + fresh-source rescue hardening:** The target-Windows R7 SL retest showed that the single-screen repair was incomplete: DeepSeek model turns could redraw in place, but OpenClaw preflight/search/fetch utility phases still used line-oriented console messages. Because strict fresh-evidence admission can stop a topic before synthesis, an exhausted-source run could therefore look like a scrolling log and never reach the model screen at all. R8 gives bounded OpenClaw web utility work its own `Clear-Host` live-work renderer, with Z/Q controls, elapsed/timeout status, and an explicit notice that DeepSeek is not expected until the fresh-evidence minimum is satisfied. R8 also changes source-class rescue discovery to derive those rescue queries from the current question instead of repeatedly falling back to generic rate/realization searches. Permanent canonical URL-once retirement and the minimum of three fresh distinct evidence hosts are unchanged; if no safe fresh evidence exists, Street still does not fabricate a report or invoke DeepSeek. `TEST-STREET-FOCUSED.bat` remains pinned to `SlProcessConsoleRepair`, now covering the R6 process/console repair, R7 model-screen repair, and R8 web-utility/source-rescue regression.

**v25.0 R7 live status-screen restoration:** R6 correctly made console rendering non-authoritative, but its dashboard child forwarding also routed normal interactive child stdout through the PowerShell object pipeline. That made `[Console]::IsOutputRedirected` true inside the child, so `RuntimeTelemetry` intentionally selected its line-oriented `[AI STATUS]` fallback; every 30-second refresh therefore appeared as another block in a running log instead of one refreshed screen. R7 separates interactive presentation from failure-tolerant redirected execution: a healthy dashboard console launches the child through an attached `System.Diagnostics.Process` with stdin/stdout/stderr left unredirected, while redirected/noninteractive callers retain R6's best-effort forwarding path. The existing `Clear-Host` live renderer, timing/health/watchdogs, R/Z/Q controls, durable operator log, and R6 0xE9 containment are preserved. `TEST-STREET-FOCUSED.bat` still uses `SlProcessConsoleRepair`, now covering both the R6 process/console regression and the R7 live-screen regression.


**v25.0 R6 SL/OpenClaw process-console recovery hardening:** the September 10 target-Windows R4 learner-only Web loop exposed a second long-run failure family independent of Manager routing: an owned OpenClaw web utility descendant survived bounded cleanup after `taskkill.exe` failed to initialize, followed immediately by Windows console error `0xE9` (`No process is on the other end of the pipe`). R6 keeps the R5 Manager-routing repair and adds identity-safe Windows `Stop-Process` fallback using PID start time, persistent quarantine/retry for any still-live owned utility process, refusal to stack new utility trees while cleanup remains pending, durable-log-first best-effort console rendering in Web Research/SL/option 2, and console-tolerant child PowerShell forwarding. Source/evidence gates, model admission, URL-once retirement, Judge behavior, and genuine Caine terminal FAIL behavior are unchanged. `TEST-STREET-FOCUSED.bat` runs only `SlProcessConsoleRepair` (source gate + this regression); no live model/web/Gateway/soak calls are made.

**v25.0 R5 manager-routing recovery hardening:** the September 10 target-Windows R4 WebOnly run reached a preserved periodic Caine manager review but its bounded routing-only completion remained ambiguous. R4 correctly logged that no approval was inferred and that this was not a substantive systemic finding, then incorrectly classified the same event as `TERMINAL_SEMANTIC` and stopped the unattended controller. R5 separates review-routing ambiguity from substantive Manager rejection. It raises routing visibility to 1024 tokens, deterministically parses Caine's preserved review first, allows one Caine self-normalization and then Louis strictly as a routing-text extractor over Caine's preserved review, and requires contradictory routing to remain `ROUTING UNCLEAR` rather than fabricating FAIL. If all routing layers remain unresolved, the preserved review/task pointer is saved and only routing is retried after the normal controller delay without incrementing the learning failure streak. A genuine substantive Caine FAIL remains immediately terminal. `TEST-STREET-FOCUSED.bat` runs only `ManagerRoutingRepair` (source gate + the routing-recovery regression set); no live model, web, Gateway, or soak work is performed.

**v25.0 R4 overnight-controller resilience hardening:** the September 9-10 target-Windows R3 overnight exam passed the v25.0 source gate, installed-schema policy, Python regressions, discovery/curriculum, release audit, Web stability, all 41 reliability-chaos cases, accelerated endurance, and all 15 runtime-hardening cases, but it aborted in `05-FULL-LIVE-SELF-TEST` after Win32 console error `0xE9` (`No process is on the other end of the pipe`). The self-test had already committed successful result rows before `Write-Host` failed, causing duplicate false FAIL rows; the overnight parent then misclassified its own console/logging exception as `CERTIFICATION_STATE_UNWRITABLE` even though durable stage evidence existed. R4 makes self-test console output best-effort, writes the durable overnight log before console output, separates stage/state persistence from presentation failures, removes runtime-topology execution from the explicitly static `-SkipLiveChecks` preflight while preserving the later live topology guard, and corrects the Evolution transport-failure fixture to set the transport flag expected by R3's more precise routing classifier. `TEST-STREET-FOCUSED.bat` runs only `OvernightAbortRepair` (source gate + static/sandbox preflight + Evolution resume fixture + R4 console/persistence regressions); it makes no live model calls and does not replace the full overnight exam.

**v25.0 R3 routing-visibility hardening:** the R2 Windows WebOnly soak proved the URL-once migration/index, source-limited rotation, resource-pressure admission, and repeated accepted-cycle commit paths, but also exposed repeated Louis decision-only completion failures. Production decision/gate helpers were still capped at 128 output tokens even though the package's own certified routing extractor already required 512 tokens so DeepSeek can finish internal reasoning and emit the tiny visible route. R3 makes 512 tokens the production routing visibility budget, preserves fail-closed REVISE/FAIL behavior, gives Louis the same 512-token retry budget on a zero-visible response, and records whether a failed completion was truncated, empty, transport-level, or another unusable model result. A genuine unambiguous periodic Caine FAIL still stops safely; R3 does not convert a substantive Manager rejection into approval. When Caine does stop, the operator error now includes a bounded review excerpt plus the preserved review path. `TEST-STREET-FOCUSED.bat` runs only `RoutingRepair` (source gate + routing regression contracts) for this repair package.

**v25.0 R2 endurance-baseline correction:** the R1 Windows focused repair gate passed every prerequisite domain except accelerated endurance. The endurance harness was mixing two lifecycle phases: runtime-file samples were zero before health probing, then the health probe legitimately created the single bounded `runtime/controller-heartbeat.json` file. The analyzer therefore saw a normal 0-to-1 initialization transition as non-plateau growth. R2 primes and validates that bounded heartbeat artifact before the first endurance sample, preserving the existing 20% plateau threshold so real runtime-file growth still fails. For this repair package `TEST-STREET-FOCUSED.bat` runs only `EnduranceRepair` (source gate + accelerated endurance); the broader `OvernightRepair` stage remains available through the PowerShell focused runner.

**v25.0 overnight-repair release:** v25.0 promotes the repaired v24.9 R1 reliability kernel after the first comprehensive overnight exam exposed prerequisite-stage defects. `tools/TEST-STREET-FOCUSED.ps1` retains the evidence-first `OvernightRepair` stage for the full failed-domain set. The R2 BAT entry point is intentionally narrower and runs `EnduranceRepair` only, because R1 already passed the other repaired domains on the target Windows host. After the R2 endurance gate passes, run dashboard option 2, then rerun the overnight exam.

**v25.0 R1 focused-gate correction:** the first v25.0 focused run passed 152 static checks and isolated two fixture defects. The learning-lock self-test now follows the kernel-mutex-authoritative contract and always releases a successfully recovered corrupt-metadata lock; the URL-once self-test now places history plus its fixed-name retirement sidecars inside one unique temporary directory. `OvernightRepair` is also evidence-first: it executes all failed-domain substages and aggregates their failures instead of stopping at the first static failure.


**Inherited v24.9 R1 startup-gate correction:** the first v24.9 package exposed two Windows-native validation issues before the dashboard could open: the internal named-parameter source gate did not collect inline function parameters, and the managed-web certification script contained one missing closing parenthesis. That v24.9 R1 correction is retained in v25.0: the validator is fixed rather than disabled, the real `-Reference`/GPU-assessment call-site mismatches remain corrected, and native regression fixtures prove valid inline parameters are accepted while a deliberately invalid named parameter is rejected.

**v25.0 reliability-kernel release:** this release promotes the v24.9 R1 reliability kernel plus the first overnight-exam repair set. It is intended to run the failed-domain focused retest first, then dashboard option-2 **WebOnly learning loop**, then the super-comprehensive overnight certification. v25.0 keeps v24.8 R3's DLR and URL-once repairs while adding model resource admission, fail-closed retirement-store reconstruction, structured failure classes, deterministic process-handle cleanup, owned-child Windows Job Object containment, exact certification result-set accounting, internal PowerShell named-parameter source contracts, and stronger 30-day endurance/resource evidence. Shared or user-managed Ollama is deliberately not placed in the kill-on-parent Job Object.

Recommended order on Windows:

1. Run `TEST-STREET-FOCUSED.bat`.
2. Start `START-STREET-ADVISORY.bat` and run dashboard option **2** long enough to exercise the WebOnly learning loop repeatedly.
3. If the loop remains stable, run `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -NoPostPassWebLearning`.
4. Upload the resulting `SUPPORT-BUNDLE.zip`; v25.1 includes `RESOURCE-ADMISSION.json` alongside the summaries, stage evidence, problem logs, and managed-web chain.

The v25.1 overnight required reliability stages are `00-V25.1-SOURCE-GATE`, `04N-V25.1-RELIABILITY-CHAOS`, `04O-V25.1-ACCELERATED-ENDURANCE`, `04P-V25.1-RUNTIME-HARDENING`, and `90-FINAL-SOURCE-GATE`. The default final-candidate FAST gate requests **35 Python regression suites** and validates the exact returned test identities rather than a hard-coded pass count. The isolated reliability-chaos tool currently contains **41 cases**.

**Historical v24.8 R3 foundation:** legacy/hot Web-retirement reconciliation, comprehensive managed-Web artifact certification, and the one-file support-bundle handoff remain retained in v25.0.

**DLR + long-run reliability candidate: target-Windows live re-certification is still required.** v24.8 builds on v24.7 and directly repairs the Windows PowerShell `PSEnumerableBinder.MaybeDebase` startup crash caused by generic `List[T]` values crossing bare `@(...)` array-subexpression boundaries. It adds a permanent source-gate regression for that defect class, holds the workflow kernel mutex for the controller lifetime, guarantees owned native-child cleanup, streams retirement-ledger recovery, bounds the redundant hot Web-history JSON while preserving the append-only retirement index as permanent authority, and exposes non-silent prompt telemetry with generation TPS. Evidence quality, URL-once governance, Learner/Judge/Manager independence, and fail-closed review routing remain unchanged.

## One-shot comprehensive Windows certification

For the strongest single test-and-upload cycle, run:

```text
RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -NoPostPassWebLearning
```

The default certification window is 8 hours. The exam executes the normal source/static/runtime/recovery/endurance/live checks and also runs the exact isolated **WebOnly** controller path used by dashboard option 2. An accepted web cycle is not certified merely because the controller exits successfully: the exam revalidates the accepted Street report and normalized record, exact source manifest/URL provenance, Louis/Judge decision, accepted-work record, knowledge capsule/catalog/state, durable Web knowledge view, and the Caine/Manager artifact when due. If the live cycle is source-limited or safely rejected instead of accepted, that evidence remains diagnostic but does **not** satisfy the required accepted-web coverage gate.

At final completion—or on a contained abort—the run creates `SUPPORT-BUNDLE.zip` under its overnight run directory when Windows `Compress-Archive` is available. **Upload that one ZIP to ChatGPT.** It contains `SUMMARY.txt`, `SUMMARY.json`, coverage/stage results, bounded problem logs, overnight state/log evidence, and the isolated managed-web evidence bundle. If ZIP creation fails, upload the `SUPPORT-BUNDLE` folder plus `SUMMARY.txt` and `SUMMARY.json`.

## Start safely

Stop any older Street Advisory workflow, keep the previous application folder as rollback material, and back up the shared Street/OpenClaw data before changing versions. Extract v25.1 to a new application folder. Do **not** resume an unattended or overnight process created by an older payload; v25.1 has new routing, slot-teardown, topology, live-certification, and structured-evidence semantics and must start a fresh controller/exam fingerprint.

Run **`TEST-STREET-FOCUSED.bat`** first. In FINAL-CANDIDATE-F3 it launches **`FinalCandidateFast`**, a bounded non-live gate covering source integrity, the offline operator shell, all 31 native Evolution/resume cases, broad non-live Python regressions, reliability chaos, and v25.1 runtime hardening. It does **not** run DeepSeek, OpenClaw chat, Managed WebOnly, long-context, or the overnight soak. Use `STREET-SYSTEM-TOOLS.bat` only when you deliberately want the heavier live/full/overnight tests. F3 already passed the target-Windows FAST focused gate. For F4, rerun the FAST focused gate once, then use `STREET-PORTABLE.bat`: U1 create -> U3 verify -> U4 portability certification -> launch from the flash drive.

The normal Windows model route remains `deepseek` / `deepseek:latest`, with adaptive STANDARD32K / EXTENDED50K context. Python 3.10+ remains a core managed-learning dependency. The 1,080 built-in law-firm-pricing/profitability questions remain unchanged.


## R3 Web retirement consistency repair

R3 repairs a split-state failure discovered on a real option-2 run: a completed URL could still exist in the bounded hot `web-source-history.json` while being absent from the newer retirement ledger/index. Discovery consulted only the durable index, but final commit consulted both layers, so an old completed URL could be selected, synthesized for several minutes, and then rejected only at commit. R3 preserves the strict URL-once policy but reconciles those layers before research.

- Legacy/hot completed rows are promoted into the append-only retirement ledger and hashed marker index before discovery.
- Source-history status counts unindexed blocked hot rows, so a missing ledger migration cannot misleadingly display `0` retired URLs.
- Discovery checks both current hot blocked history and a freshly read retirement index instead of relying only on a startup snapshot.
- The selected evidence set is revalidated immediately before model inference; a URL retired during discovery is removed before DeepSeek time is spent.
- A final narrow commit race is classified as `SOURCE_POOL_EXHAUSTED` / source-limited rotation rather than a generic controller failure, while the validated report artifact remains preserved for diagnostics.
- Reliability chaos contains the exact regression case `legacy-hot-history-retirement-migration`.

## v24.8 DLR and 30-day reliability hardening

- **PowerShell DLR crash is a release-gate failure now:** `SourceValidation.ps1` discovers generic `System.Collections.Generic.List[T]` declarations and rejects a same-scope bare `@($list)` before startup. Validator results themselves cross the boundary with `.ToArray()`.
- **All confirmed generic-list binder hazards were removed:** production learning/state/retirement paths and packaged hardening/endurance tests no longer depend on PowerShell dynamic debasing of `List[T]`.
- **Controller ownership is kernel-backed for the full lifecycle:** the named mutex remains held until `Exit-StreetControllerLock`; the JSON lock file is metadata, not the synchronization authority. An abandoned owner can therefore be recovered by the OS mutex rather than being permanently deadlocked by a torn metadata file.
- **Owned native children cannot escape exception cleanup:** direct-console children are stopped only when Street can prove ownership, and their `Process` handles are disposed in an outer `finally`. Shared/user-managed Ollama ownership rules are unchanged.
- **Retirement recovery is streaming:** JSONL records are verified line-by-line with sequence/hash-chain checks instead of materializing the complete ledger during index rebuild.
- **Permanent URL-once state stays durable while hot JSON stays bounded:** `web-source-history.json` is a bounded recent cache (default 512 rows); the append-only retirement ledger plus hashed marker index remains authoritative for all completed URLs.
- **Prompt telemetry is observable:** telemetry write failures warn instead of disappearing in an empty catch, and records include generation tokens/second plus the per-turn OpenClaw session key.
- **v24.8 regression wiring:** the default Operator gate now includes `test_v24_8_dlr_reliability.py`, and the overnight exam uses `04N-V24.8-RELIABILITY-CHAOS`, `04O-V24.8-ACCELERATED-ENDURANCE`, and `04P-V24.8-RUNTIME-HARDENING`.

The build environment used to assemble this package does not provide Windows PowerShell 5.1, so the package intentionally remains a **target-Windows re-certification candidate** until `TEST-STREET-FOCUSED.bat`, dashboard startup/source gate, broad `T`, and the super-comprehensive overnight exam pass on the Windows host.

## v24.8 Reliability + Comprehensive Web Certification

- **Validated state recovery:** learning state, reliability state and Web source-history snapshots use validated primary/backup recovery. Corrupt primaries are quarantined; a valid backup is restored durably and revalidated. If both copies are bad, Street fails closed instead of inventing state. Unsupported newer schemas never silently downgrade.
- **URL-once survives stale backups:** permanent Web retirements are also written to an append-only, sequence-numbered, SHA-256 chained retirement ledger. After snapshot recovery, newer valid ledger entries are replayed so an older `.bak` cannot make completed URLs look unused. A torn final physical record can be quarantined only after the preceding chain proves valid; a parseable tampered record fails closed.
- **Durable critical writes:** critical state writes use write-through file streams, explicit flush-to-disk, atomic replacement and read-after-write verification. Ordinary logs keep their cheaper append path.
- **Cross-file reconciliation and idempotent commits:** accepted Web work gets a deterministic commit ID. Restart reconciliation deduplicates accepted records, repairs derived counters/indexes from authoritative work, and completes only missing derived steps; conflicting authoritative records fail closed.
- **Disk and memory protection:** reliability preflight classifies storage and physical-memory headroom. Critical pressure refuses a new expensive operation while preserving state. Low memory can downgrade an otherwise safe 50K turn to 32K when the packet fits; a truly extended packet is deferred rather than silently truncated or allowed to provoke an OS-level failure.
- **Sleep/clock recovery:** controller heartbeat combines process identity, wall-clock observations and monotonic elapsed time. Large suspend/forward gaps or backward clock jumps trigger bounded lock/checkpoint/runtime/resource revalidation instead of timeout inflation or catch-up storms.
- **Provider circuit breakers:** repeated provider-specific transport failures temporarily cool only that provider. Healthy providers may continue, but the strict three-fresh-distinct-host rule never changes. Success closes the circuit; irrelevant content and ordinary source exhaustion do not count as transport failures.
- **Adaptive source-exhaustion cooldown:** repeated `SOURCE_LIMITED` outcomes lengthen only the next research interval up to a bounded cap. An accepted reviewed Web cycle resets the streak immediately.
- **Controller heartbeat:** the dashboard can distinguish `ACTIVE`, `SLOW/BUSY`, `SUSPENDED/RECOVERING`, `STALE`, and `UNKNOWN` without taking over workflow-lock ownership.
- **Runtime-drift detection:** long controllers fingerprint the actual Python/OpenClaw/Ollama/model-profile/learner/objective environment. Material drift pauses at a safe boundary and revalidates instead of silently continuing one run under two runtimes.
- **Poisoned-work quarantine:** the same work ID hitting the same normalized failure repeatedly is preserved and rotated after a bounded limit. Ordinary source limitation and legitimate Judge `REVISE` / Manager `FAIL` decisions are not mislabeled as poison.
- **State-machine rejection safety:** a Web memo may be semantically rejected before reaching `learner-complete`; `reserved -> rejected` is now an explicit safe terminal transition, preventing the historical `Invalid work transition reserved -> rejected` controller crash.
- **Manager routing failure provenance:** a routing-only Manager transport/ambiguity failure is logged and classified separately from a genuine substantive Manager `FAIL`; only a genuine non-defaulted Manager decision is labeled a systemic coaching problem.
- **Bounded disposable-log retention:** cleanup may prune only old unattended-run/diagnostic artifacts outside the retained recent set. It never targets accepted knowledge, critical state, source history, retirement ledger, checkpoints, or reliability state.
- **Required reliability certification:** broad `T` and the super-comprehensive overnight exam both execute the isolated reliability-chaos tool on Windows. Overnight stage **`04N-V24.8-RELIABILITY-CHAOS`** is required capability evidence; it cannot be skipped and still produce overall PASS.

### OpenClaw chat/session history

v24.8 intentionally **does not automatically delete OpenClaw chat sessions**. OpenClaw session/transcript lifecycle is separate from Street Advisory's accepted knowledge, agent workspaces, learning state, capsules, source history, and retirement ledger. Because deletion is destructive, any dashboard chat-maintenance feature should be a separate dry-run-first operator command using OpenClaw's supported session lifecycle—not part of automatic reliability cleanup.

No finite automated exam can reproduce every physical failure. v24.8 deterministically exercises the program-level recovery contracts, while real sudden power loss at arbitrary disk-write points, failing storage hardware, Windows kernel/GPU-driver crashes, router/ISP loss, and forced OS update/reboot remain external/manual hardware gates. The recovery design is intended to survive those classes where possible without pretending they were physically induced in this build environment.

## v24.5 Web stability repair

- Search infrastructure is considered materially impaired only when failed normalized search attempts are at least as numerous as healthy normalized responses. A single provider bot challenge among many healthy responses is logged as degraded diversity; if evidence is still below three fresh hosts, the outcome is source-limited rather than an unnecessary infrastructure retry.
- Initial discovery with **zero** fresh hosts gets one alternate rescue query. Initial discovery with **one or two** fresh hosts keeps the full three-query rescue budget because the hard three-host evidence minimum is plausibly reachable. No model call or evidence-rule relaxation is introduced by rescue.
- Search diversity telemetry reports `freshCanonicalUrls` and `freshDistinctHosts` separately so candidate-count and evidence-host warnings cannot be confused.
- The v24.4 safety behavior remains: routing-only Judge transport failure -> `REVISE`; routing-only Manager transport failure -> `FAIL`; semantic rejection preserves/rejects/rotates; source exhaustion remains safe rotation; material infrastructure impairment gets one persisted same-question retry then rotation.
- Current operator copy uses Learner/Judge/Manager names while historical compatibility IDs and schemas remain unchanged.
- `test_v24_5_web_stability.py` is included in the default Operator gate and as explicit overnight stage `04M-V24.5-WEB-STABILITY`.

Do **not** resume an unattended or overnight run from an older payload with v24.5. Start a fresh focused gate and new run so state/result fingerprints belong to one exact payload.

## v24.4 Web loop repair

v24.4 hardens the managed WebOnly loop using the production failures captured from dashboard option 2. The repair changes retry semantics without weakening research or review gates:

- A routing-only Judge completion transport failure now fails closed to **REVISE** when `-FailClosed` is active. A routing-only Manager completion transport failure fails closed to **FAIL**. Neither path can infer ACCEPT/PASS, and the preserved review/prose remains auditable. Full reviewer-turn transport failures remain real failures; only the small routing-completion boundary receives this conservative default.
- The web child result pointer exports an explicit `outcomeClass`: `SUCCESS`, `SOURCE_LIMITED`, `TRANSIENT_INFRASTRUCTURE`, `SEMANTIC_REJECTED`, `STOPPED`, or `FAILURE`. The parent no longer has to reverse-engineer retry policy from prose.
- A memo that still fails the production substance/provenance validator after its one bounded Learner repair is `SEMANTIC_REJECTED`: the rejected report/evidence are preserved, no knowledge is promoted, the topic advances, and the controller consecutive-failure streak is not incremented.
- `WEB_SEARCH_INFRASTRUCTURE` is `TRANSIENT_INFRASTRUCTURE`. The current question receives at most one persisted same-question infrastructure retry; a second infrastructure outcome cancels that reserved work and rotates to another question without blaming or weakening source history.
- `SOURCE_POOL_EXHAUSTED` remains `SOURCE_LIMITED`. Street still requires at least three fresh distinct hosts, completed URLs remain retired, and evidence rules are never relaxed merely to keep the loop moving.
- The default focused Operator gate includes `test_v24_4_web_loop_repair.py`; native Evolution adds transport-failure fail-closed cases and now requires **31** native cases.

Do **not** resume a v24.2/v24.3 unattended or overnight run with v24.4. Start a fresh focused gate and new run so state/result fingerprints belong to one exact payload.

## v24.3 Windows overnight repair

The first real v24.2 overnight exam on Windows found exactly the kind of target-machine failures the certification system is intended to surface. v24.3 repairs them rather than weakening the exam:

- Windows PowerShell 5.1 generic `List[object]` values are converted with `.ToArray()` only while they are still generic lists; the overnight coverage ledger no longer uses the `@($genericList)` binding pattern that crashed final summary generation. The same audit was applied to the other flagged list sites in diagnostics, Python discovery and cleanup.
- Atomic JSON writing explicitly preserves an empty root collection as `[]`, including the Windows PowerShell behavior exercised by the native release audit.
- The focused `Schema` stage is now read-only. It validates the installed config/model/timeout policy without calling the full context-sync mutation/restart path, and CIM process enumeration has an operation timeout so monitoring cannot hang indefinitely behind WMI. The overnight outer ceiling for this read-only stage is reduced to 10 minutes.
- Static self-test assertions now match the current neutral Learner/Judge/Manager architecture, Quick Manager naming, centralized Python resolver, and full 50-command main dashboard switch. Nested chat/menu switches are no longer mistaken for duplicate main dashboard choices.
- The default focused Operator gate includes `test_v24_3_overnight_windows_repair.py`, so these Windows findings become permanent preflight regressions.

Do **not** resume the old v24.2 overnight run with v24.3. Start a fresh focused test and then a fresh v24.3 overnight run so every result belongs to one exact payload fingerprint.

## v24.2 overnight and managed-WebOnly stability

The super-comprehensive overnight exam now certifies the **actual dashboard option-2 controller path**, not merely its pieces. `05B-MANAGED-WEBONLY-END-TO-END` runs one isolated `WebOnly -Once` cycle using real OpenClaw/Ollama/model routing while redirecting Street state, source history and logs to the exam run folder. Production learning state is not used. Source-limited evidence is recorded as inconclusive `WARN`, never fabricated as a managed-Web pass; a required managed-Web capability is covered only by a real PASS.

The WebOnly loop classifies deterministic configuration failures, transient infrastructure failures, terminal semantic failures and bounded unknown failures before deciding whether a retry is useful. Completed discovery/Learner work remains journaled so Judge/Manager trouble resumes from the earliest unfinished stage rather than browsing again. Deterministic failures stop immediately; transient/unknown failures retain the existing bounded consecutive-failure ceiling.

Each overnight child stage is independently contained. A child/process failure or a controller-side result-processing exception becomes persisted stage evidence and later independent stages continue when safe. Only inability to preserve certification state is allowed to abort the whole controller. On interruption, `-Resume` reuses only fingerprint-matching trustworthy evidence; runtime/schema checks and the exact managed-Web stage are deliberately fresh. Optional repeated soak stages that simply do not fit before the requested deadline are omitted rather than misreported as certification `SKIP`.

The final report contains a required capability coverage ledger covering package/Python/native PowerShell, schema/provider, Ollama/model/context/topology, real web search/fetch, exact managed WebOnly, source governance, review routing, resume checkpoints, PDF/regular learning, question governance, deterministic finance, feedback/reporting, diagnostics/privacy, cleanup, portability/sync, model qualification, runtime controls, long context, live chat, EDGE-LITE contracts and final handoff. Physical second-host USB, destructive reboot/power-loss and real Pi write/recall remain explicitly `NOT_TESTED` external hardware gates. Missing required capability evidence fails certification even if every executed child returned zero.

Every completed or aborted exam writes `SUMMARY.txt`, `SUMMARY.json`, stage JSON, coverage, failed/warning log tails and a **`SUPPORT-BUNDLE`**. When `Compress-Archive` is available, `SUPPORT-BUNDLE.zip` is produced for easy upload. `CRASH.txt` is included when the overnight controller itself aborts. Bundle compression is convenience-only and cannot decide PASS/FAIL.

## New operator commands

The main grid now has **WORKLOAD** and **Q BANK** rows. WORKLOAD reports completed Learner/Judge work and actual pending Judge/Manager tasks; it does **not** treat every report not individually seen by Manager as Manager debt. Q BANK shows approved additions, pending Judge/Manager proposal gates, and pending peer leads.

| Command | Action |
|---|---|
| **QB** | Inspect question proposals, approval status and peer leads. A asks Learner for a batch and reviews it; R reviews pending proposals; E asks Learner to revise a proposal; D disables an addition without deleting history; P investigates one peer lead locally. Model actions require an idle workflow. |
| **V** | Read-only recent reports/context, pending web stages, question origins, approval/peer counts, Judge coverage paths and review assurance. Report numbers open Learner files; J1-J5 open Judge files. |
| **EV** | Opt-in live synthetic calculation/evidence-use assessment. Uses fictional randomized facts, preserves answers separately, never ingests them as learning, and does not certify expertise. |
| **AC** | Choose Learner/Judge/Manager, then talk through the existing terminal chat or open that agent in OpenClaw Web. Direct human chat keeps the agent chat style; controller work remains personality-neutral. |
| **OC** | Open the current OpenClaw Control UI using `openclaw dashboard --json` / `browserUrl`; no port or credential is hard-coded or printed by Street Advisory. |

## The growing question bank

The original **1,080 questions are byte-for-byte unchanged**. New proposals live in the current learner's `learning/evolution/ledger.json`, never in package or agent configuration files. The active bank is the packaged curriculum plus valid approved additions.

Learner proposes up to eight questions with practical purpose/evidence angles. Deterministic mission/novelty checks run first. Judge then Manager independently review them. Both must approve the exact version and payload hash; a revision clears both approvals. Reject, revise, ambiguity, timeout or missing output never means approval. Existing approvals survive restarts with their raw review evidence; disabled or conflicting proposals are not selected. Approval means worth investigating, not that an answer is true.

Managed loops schedule optional proposal maintenance between cycles, at most daily. Up to one requested revision and seven new questions, or eight new questions, fit the daily batch. Pending review and peer-lead work have six-hour backoff. At most three automatic versions are attempted for one proposal. This does not change the independent 24h Judge / 72h Manager deep-review schedule. Failed optional maintenance does not invalidate already committed research. SL and PL do not invoke the new reviewers.

Set `STREET_ADVISORY_GOVERNED_LEARNING=off` before launching to disable automatic optional curriculum/peer maintenance while keeping ordinary research and explicit QB actions. This is a feature rollback, not a database rollback. The existing bank continues to work if the extension is empty, unavailable or corrupt; damaged extension data is not treated as approved.

## Resuming work rather than repeating it

Managed web work is reserved in `learning/work-journal` before discovery. A saved successful child pointer or hash-checked Learner checkpoint is reused. The earliest unfinished stage resumes: Learner complete -> Judge -> optional mandatory peer Manager -> capsule -> indexed commit. A failed reviewer no longer requires fresh browsing or throws away completed Learner work.

A Judge request to revise permits one bounded correction using the same evidence. The corrected report gets a new file before the journal advances; the original remains intact. A second substantive rejection is preserved as rejected, not accepted knowledge. IDs prevent counter increments and knowledge append duplication on replay. Terminal journal history prevents stale no-deletion sync copies from reviving completed jobs.

This applies to **new managed jobs**, not automatic reconstruction of old ambiguous artifacts or a new state machine for SL. Old successful reports stay readable. Hash checks detect accidental file changes; they are not protection from a privileged local administrator deliberately rewriting the whole database.

## Pi notes and own-USB sync

KS still transports reviewed references and explicit peer outbox notes. A received note remains an untrusted lead. Local processing selects an existing built-in research question, gathers fresh local evidence from at least three hosts, then requires Learner, Judge and Manager before accepting the derived finding. The note is linked to that chain. The original peer claim is not thereby endorsed.

Arbitrary note/model text is not sent as a public search query: only the selected pre-existing bank question is used. Exact source receipt hashes and learner scope are checked. An unmatched, unsupported or rejected note is deferred/rejected rather than force-promoted. A pending peer job resumes through the managed loop before new peer research begins.

PS merges the extension through a dedicated scope/authority-aware merge, not raw overwrite. Own portable replicas can retain compatible approval histories; unrelated authorities contribute proposals, not local approvals. Conflicting decisions are preserved and disabled from selection. Peer completed outcomes merge without re-promoting the same lead; conflicts remain explicit. This is atomic per local record/store, not a transaction spanning two machines. Both copies must be idle; there is no remote-account or model-weight synchronization change.

## Street Advisory methodology and outcome loop

v24.1 makes the operating methodology a controller-visible contract rather than prompt folklore. The packaged `data/methodology.default.json` defines the ordered stages **scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve** and the allowed evidence classes: firm financial data, client feedback, market trends, industry reports, web/PDF evidence, and observed firm outcomes. `agent-guides/STREET-METHODOLOGY.md` gives the corresponding human-readable procedure.

The controller owns numeric calculations and provenance normalization. Learner/Street interprets the bounded evidence and must move from description to a decision-oriented finding and actionable recommendation; Judge/Louis independently tests evidence, logic and uncertainty; Manager/Caine governs final promotion/coaching. Missing data remains `UNKNOWN`, synthetic `SA-P...` exercises can never become market evidence, and raw client/operator feedback can never directly promote knowledge.

Executive briefs now receive a stable `SA-RPT-...` report ID, executive summary, decision snapshot, action plan, evidence matrix, optional revenue waterfall, uncertainty/limits, and outcome-tracking section. Use **FB** to record client/operator feedback or observed outcomes against that report ID. Feedback is stored in a bounded controller ledger and summarized for the next Manager review; it is treated as untrusted data rather than instructions, and it is evidence for calibration/coaching, not an approval signal. New feedback can make the periodic Manager review due even when the normal new-work threshold has not yet been reached.

This closes the learning loop without letting the system train itself from its own prose: collect real evidence -> compute deterministically -> independent review -> act -> record outcome -> Manager recalibration -> existing measured `PROMOTE` / `TRIAL` / `RETAIN_CURRENT` / `RETIRE` coaching process.

## v24.1 diagnostics, cleanup and structured advisory outputs

`D`/diagnostic collection now keeps a full private diagnostic and emits separate shareable Markdown/JSON companions that redact Windows user-profile paths in addition to existing token/secret redaction. Runtime health reports configured, requested and actually loaded context values and flags disagreement. Prompt-efficiency telemetry is summarized by agent and recent diagnostic snapshots can report bounded deltas instead of only point-in-time state.

Old-junk cleanup keeps the efficient non-pipeline `foreach` byte counter and all protected-root/reparse-point safety checks. Version cleanup is driven by `data/cleanup-policy.json` with an N/current-retention policy rather than an ever-growing hard-coded version list. An ordinary locked/access-denied candidate is logged and skipped so other safe candidates can still be cleaned; an unsafe path still aborts. Cleanup keeps TXT compatibility and also writes JSON/Markdown results.

`SD` ingests sanitized CSV financial data through deterministic controller arithmetic (`tools/structured_finance.py`). Missing inputs remain unknown; invalid/duplicate inputs fail closed; synthetic school rows are excluded from aggregates. `ER` renders an Executive Brief from normalized finance or knowledge records, including a revenue waterfall when the required facts exist and an Evidence Matrix. `SA-P...` synthetic identifiers remain available internally for audit/grading but are stripped from client-facing reports and are never presented as external benchmarks.

## EDGE-LITE / Raspberry Pi profile

`START-STREET-EDGE-LITE.sh` (PowerShell 7) enables an **opt-in** Linux/ARM64 profile with an isolated data home, smaller context/time budgets and a separate local-model profile. It does not change the Windows default alias/model or pretend the desktop 32K/50K certification applies to Raspberry Pi. The host profiler reports acceleration/runtime class and recommends EDGE-LITE for Raspberry Pi; the launcher can initialize the isolated profile without pulling a model, or explicitly pull the configured edge model when requested. Device thermals, actual throughput and live Pi inference remain hardware-specific certification work.

## Evidence, measurements and storage

New web work preserves `source-coverage.json`; Judge reviews preserve `judge-coverage.json`. PDF sections get source/page coverage records. Coverage reports hashes and exact matched/omitted spans of **already preserved text**, not proof that the original remote document or PDF was completely extracted, understood or memorized. Routine Judge reviews are labeled **routine-evidence-spot-check**, not all-claims verification.

Adaptive 32K/50K limits and output budgets remain. Numeric/table-heavy and non-ASCII packets now receive conservative heuristic estimates. There is still no exact model tokenizer or guarantee that every over-budget chapter is split automatically. Genuine oversize packets fail closed instead of silently shrinking. Measured Ollama counts/timings, learner scope, release and estimate method are recorded when available.

Completed jobs get individual `learning/catalog/web/<work-id>.json` entries and historical reports record question origin from this version forward. Repeated view content is not rewritten unnecessarily. The existing state file still contains a report list; this is not a full database migration.

The operator log remains `<STREET_ADVISORY_HOME>/logs/LATEST.txt`, normally `%LOCALAPPDATA%/StreetAdvisoryAI/logs/LATEST.txt`. It rolls over at 10 MiB under the append mutex. Generated archives are retained for up to 30 files/30 days; prompt telemetry rolls at 4 MiB. Machine-only environment settings `STREET_ADVISORY_LOG_MAX_MB`, `STREET_ADVISORY_LOG_ARCHIVES`, `STREET_ADVISORY_LOG_DAYS` control operator retention. Only generated log archives are pruned: source evidence, reports and accepted capsules are never retention targets. Pruning happens on rollover, not a daily background service. Existing log viewers may need reopening after rollover.

## Overnight and release checks

The normal overnight BAT opens the consolidated results in Notepad and starts production WebOnly **only after complete passing required stage and coverage evidence**. Failure, interruption, missing capability coverage or absent evidence blocks auto-learning. The current required set includes `00-V25.1-SOURCE-GATE`, `04L-EVOLUTION-RESUME`, `04N-V25.1-RELIABILITY-CHAOS`, `04O-V25.1-ACCELERATED-ENDURANCE`, `04P-V25.1-RUNTIME-HARDENING`, `05B-MANAGED-WEBONLY-END-TO-END`, and `90-FINAL-SOURCE-GATE` alongside the release audit, live chat, long-context, diagnostics and final runtime checks. Soak cycles repeat live self-test/runtime/diagnostics, add chat every second cycle, exact isolated managed WebOnly every third cycle when the time budget permits, and long-context every eighth cycle. Do not resume an exam from an older release; v25.1 resume evidence remains payload-fingerprint bound.

`.github/workflows/native-release-gate.yml` now runs the pre-import source parser first under both Windows PowerShell 5.1 and PowerShell 7, then the native offline checks and Python transport testing when the project is placed in a GitHub repository. It was not executed here and cannot establish live OpenClaw/Ollama/USB/Pi readiness by itself. No cloud credentials or service installation is added.

See **`docs/AUDIT-v25.1.md`**, **`docs/VERIFICATION-v25.1.json`**, and **`docs/FEATURE-COVERAGE-v25.1.md`** for the current implemented boundaries and remaining verification. Historical audit files remain for traceability. Physical USB/Pi operation, exact tokenizer support, complete chapter recall and professional answer quality are not certified. No finite audit can prove freedom from every possible bug.

---

## Retained v22.3 discovery and curriculum behavior

The discovery, curriculum, model and review behavior below is retained from v22.3/v22.4. The v23.0 runtime repair and v24.2 cumulative hardening retain the neutral presentation defaults and do not change the discovery policy below.

To run a different focused stage explicitly, call the PowerShell runner directly, for example `powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\tools\TEST-STREET-FOCUSED.ps1 -Stage Discovery -Force`. FINAL-CANDIDATE-F3 deliberately pins the normal `TEST-STREET-FOCUSED.bat` entry point to `FinalCandidateFast`; the heavier `V251OvernightRepair` gate remains available through `TEST-STREET-LIVE-FOCUSED.bat` and System Tools when live re-certification is actually needed. Older narrow stages remain available for diagnosis.

## Discovery repair

- Up to **six unique queries** remain available: three initial formulations, then up to three rescue formulations only when fewer than three fresh distinct hosts have been found. At most twelve calls use the existing two providers; rescue stops once the minimum is met. It does not chase the preferred six-source target indefinitely.
- Topic-matched search rules are ranked by question overlap instead of always preferring broad rate/benchmark language. Twenty-nine practical topic rules are added without removing the original rules.
- Source-candidate screening normalizes word forms such as budget/budgeting and budget-versus-actual/variance. It still requires legal-domain context plus shared meaningful topic terms, including an economic term for the pricing objective. This is a screening heuristic, not proof that a source or claim is correct. The final evidence and Louis/Caine gates remain required.
- Multiple result pages on one host survive extraction so an already-retired first page cannot hide a fresh second page. Final evidence still contains distinct hosts; retired URLs are never re-enabled.
- Search exhaustion remains nonfatal and is now logged as **No report produced; topic rotation saved**, not as a successful report commit.

No LLM query-planning turn is added. Only the existing controller performs source discovery; Street reasons over the collected evidence afterward. Search failures still cannot produce a fabricated report.

## Expanded practical question bank

The default objective now contains **1,080 unique questions**: the original 180 preserved in their existing order plus 900 new assignments in 36 practical tracks. Examples cover fee quotations, annual rate proposals, discount decisions, fixed-fee scope, staffing, budgets, collections, e-billing, procurement, practice-specific matters, and fee-governance questions.

Read **`docs/PRACTICAL-QUESTION-BANK.md`** for the full 900-question addition, organization and reference basis. These are research assignments, not preloaded facts or proof of expertise. Jurisdiction-dependent professional duties require applicable current authority; firm-specific recommendations require firm data. The question bank does not override any evidence rule.

The packaged objective bank ceiling is 1,500 questions. Separately stored, same-version Judge-and-Manager-approved additions extend the active union without modifying that packaged objective; the extension has a bounded 10,000-proposal store. The 60/30/10 seed/follow-up/underexplored selector weights remain unchanged. Objective validation and novelty reference preparation are performed once per seed-selection operation rather than repeatedly loading the objective file for each comparison. No process-global objective cache is introduced, so changing learners does not reuse another learner's curriculum.

Existing reports, active question cooldowns and URL retirement history are preserved. The default objective is extended; custom objectives are not overwritten.

## Audit and limits

Historical `docs/AUDIT-v24.8.md`, `docs/FEATURE-COVERAGE-v24.8.md`, and `docs/VERIFICATION-v24.8.json` describe the prior v24.8 release; the current v25.1 boundaries are in `docs/AUDIT-v25.1.md`, `docs/FEATURE-COVERAGE-v25.1.md`, and `docs/VERIFICATION-v25.1.json`. The overnight suite retains discovery coverage and now requires `04J-POST-EXAM-HANDOFF`; the Windows overnight launcher now opens the exam summary and hands off to WebOnly only after complete PASS evidence. There is no reason to rerun all older live migration/model tests as a first step for this release.

## Adaptive 32K / 50K context

The model/provider remains configured for a **50,000-token maximum**. v22.2 changes only the per-turn direct Ollama allocation for automated role work:

- **STANDARD32K** — 32,000 tokens for ordinary packets.
- **EXTENDED50K** — 50,000 tokens for packets that need more headroom or for explicitly consequential/long workflows.

Before launching a direct Street/Louis/Caine turn, the controller estimates the complete system+user packet, includes the role's maximum output allowance, and reserves **4,096 tokens** for tokenizer variance/headroom. It escalates to 50K when estimated required context exceeds **24,000 tokens**, when the workflow marks the turn complex/extended, or for long/deep-audit/final-book sessions. If the estimated requirement exceeds the guarded **46,000-token** packet ceiling, the turn fails closed and tells the calling workflow to split/reduce the controller-supplied packet without discarding provenance. The selector does **not** truncate prompts to fit 32K.

`PreferredContextTokens=50000` remains the configured OpenClaw/model-catalog ceiling. Quick-chat paths retain their separate profile. The adaptive policy is for automated/controller role work and does not weaken the 50K long-context certification.

Actual per-turn telemetry is appended to:

```text
%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\prompt-efficiency.jsonl
```

v22.2 adds `selectedContextTokens`, `contextTier`, `estimatedRequiredTokens`, `contextReason`, and `actualContextUtilizationPct` alongside Ollama's actual `promptEvalCount` / output-token measurements.

## Difficult web questions

The v22.1 normal web path is intentionally unchanged for ordinary questions:

```text
minimum 3 distinct hosts / preferred 4 / maximum 5
model-facing evidence cap 4,500 chars per source
```

A deterministic complexity check can mark a genuinely multi-factor question extended before evidence collection. That path keeps the **same minimum of 3** but may seek:

```text
preferred 6 distinct hosts / maximum 7
model-facing evidence cap 6,000 chars per source
EXTENDED50K context hint
```

The final packet-size selector still inspects the actual assembled prompt, so large source text can independently escalate a turn to 50K. Canonical URL-once retirement, real-source provenance, and SOURCE_LIMITED rotation are unchanged. The retained v22.3 discovery policy changes candidate screening as described above; final report/reviewer validation is retained.

## Dense PDF / chapter study

PDF semantic section boundaries remain capped at **18 pages**, while the per-section source-text allowance is increased to **120,000 characters** so a dense chapter/section can be read more completely when safe. Small PDF packets remain 32K; dense packets automatically escalate to 50K from their actual assembled size. A packet that cannot fit the guarded 50K budget is refused rather than silently clipped, so the calling workflow must split or reduce it while preserving exact page provenance. This estimate is not an exact tokenizer guarantee, and automatic recovery from every over-budget packet is not certified.

This gives Street more opportunity to close-read a full chapter in one turn, but it is not literal neural-weight memorization. Durable recall still comes from the preserved Street checkpoint, Louis/Caine review, accepted knowledge capsules, and later retrieval.

## One operator log

The one human-facing workflow log is:

```text
%LOCALAPPDATA%\StreetAdvisoryAI\logs\LATEST.txt
```

Top-level controller, web, PDF, Street/Louis/Caine, runtime and dashboard events are tagged in that file. Detailed JSON, raw evidence, preserved reports, immutable knowledge capsules and certification artifacts still exist for audit/recovery, but they are **artifacts rather than competing operator logs**.

On a dashboard child failure, Street prints the exact primary-log path plus a `file:///...` URI and offers **[O] Open log**. The generic “review a diagnostic above” failure message remains removed.

## Dashboard process behavior

Normal foreground actions, including Option **2**, keep a separate PowerShell worker-process safety boundary but **inherit the existing console**. The old detached behavior that opened a second visible PowerShell window is not used for normal dashboard child execution.

Initialization remains fail-closed. v22.2 does not skip required runtime/configuration checks merely to make startup look faster, but redundant child work-context synchronization and fresh cached web-fetch capability proofs remain reusable where safe.

## Learner-only PDF loop

Dashboard **PL** is the learner-only PDF loop, parallel to **SL** for web:

```text
[PL] Learner-only PDF loop
```

PL:
- ingests stable PDF files from the existing learner document dropbox;
- preserves exact PDF/page provenance;
- lets Street study untouched sections continuously;
- writes normalized Street checkpoints with `status=awaiting-louis`;
- does **not** call Louis or Caine for review;
- does **not** create accepted-knowledge capsules;
- does **not** increment the accepted document-section count.

If a PDF has reliable bookmarks, they drive semantic planning. If semantic planning is still needed, PL assigns that bounded planning turn to the active learner itself; Caine is not called. The normal PDF/managed workflow later selects `awaiting-louis` sections, reuses the preserved Street checkpoint instead of making Street repeat the section, and begins at Louis. Existing Louis/Caine promotion rules remain authoritative before accepted knowledge is created.

The existing **1** PDF workflow remains the fully reviewed Street -> Louis -> Caine path.

## Learner-only web status wording

SL remains Street-only. A deterministic quality flag queued for future Louis review is logged as **Review queue / INFO** and does not imply Louis participated in the current run. A real evidence warning can still produce `PASS WITH WARNINGS`; for example, 3 distinct evidence hosts satisfies the minimum while the preferred target may be higher.

## Ollama topology and recovery

The v22 runtime architecture addresses the observed Windows state where the Ollama API was healthy but CIM process metadata temporarily reported `servers=0`, causing an attached runner to be misclassified as foreign/ambiguous.

Street cross-checks API health, CIM process metadata, exact parent PID, `Get-Process` fallback, and model-runner parentage. `API_HEALTHY_UNPROVEN_PROCESS` may permit a new model turn when there are no conflicting/foreign processes, but it grants **no permission to kill or restart that unproven process**. Model-only recovery may use `ollama stop <model>` against a responsive safe endpoint. Full server start/restart remains refused when a healthy endpoint exists but process ownership is unproven. Street never automatically kills a foreign/ambiguous process.

The normal one-inference-at-a-time lock, 30-minute task ceiling, OpenClaw provider/agent timeouts, Louis 24-hour deep audit, Caine 72-hour audit, and six-hour failed-review retry remain.

## Learner and Ollama model replacement

**A / AR** configure and roll back the active learner. Learner identity, objective, workspace and knowledge scope are profile-driven; replacement starts with isolated knowledge. Louis and Caine deliberately remain fixed independent roles.

**MQ / MR** qualify/apply and roll back an installed Ollama model. The provider remains Ollama by design. Qualification checks installed metadata, model identity/capability, configured **50K ceiling** and live smoke behavior before switching. A transaction journal and rollback alias protect interrupted model changes.

## Windows flash-drive portability and two-way sync

**PV** prepares a portable runtime/data copy with integrity inventory, private Street/OpenClaw state, optional portable runtimes and selected Ollama model closure. Runtime binaries must match the destination OS/architecture; no runtime, driver, model or dependency is silently downloaded.

Portable startup verifies integrity, rebases moved roots, uses private ports/state and owns only the processes it starts. It refuses broad machine-global Ollama recovery. A destination host recommendation below 50K is advisory: ordinary work can run at 32K, but the package preserves the configured 50K ceiling for extended turns.

**PS** performs preview-first two-way host/portable data synchronization while both copies are idle. Learner/objective mismatches are refused. Conflicts are preserved, deletion is not propagated automatically, state copies use expected hashes/atomic writes, and accepted knowledge uses the dedicated immutable-capsule merge. Credentials, machine profiles, runtime/model binaries and learner/model selection are not silently merged.

## Raspberry Pi / PC knowledge exchange

**KS** configures a learner-scoped local/shared/USB or SSH peer. PC -> Pi publishes reviewed non-retired reference snapshots. Pi -> PC collects only deliberately exported UTF-8 Markdown from the configured outbox. Inbound notes arrive unreviewed. v24.1 can map a note to an existing built-in question, conduct fresh local research and require a local Judge plus Manager before saving an accepted, linked finding. It does not copy the raw note into accepted knowledge or endorse all of its claims. Unsupported or unmatched notes remain deferred or rejected. Transport success is not proof of truth or model recall.

Full controller equivalence on Raspberry Pi remains a separate certification boundary; current Pi support is strongest as an independent knowledge peer plus the existing cross-platform host/runtime abstractions.

## Testing

`TEST-STREET-FOCUSED.bat` is the reusable targeted test. Dashboard `T` understands that an active standard automated turn may legitimately be **32K**, while the configured model ceiling remains **50K**. Native/offline and upgrade rehearsals verify the 32K standard / 50K extended defaults plus the existing 24h/72h/6h review cadence.

The overnight test retains web dependency, native, model, portability/sync, live role/chat, long-context and soak coverage and runs the packaged Python regression set, including the v22.2 adaptive-context contract.

No finite test can prove every imaginable failure. Physical USB/second-PC operation, actual Pi write/recall, abrupt power loss, vendor drivers and external plugin dependencies remain environment-dependent tests.

## Implementation/audit notes

v22.2 deliberately leaves v22.1's source rotation, same-console child runner, learner-only PDF checkpoint flow, Ollama ownership protections, Louis/Caine review cadence, and portable/sync trust boundaries unchanged. The adaptive selector is a shared pre-launch policy rather than a rewrite of those stable workflows.

Historical `RUN-STREET-LEGACY-REVIEW.ps1` remains only because preserved old state/recovery paths can still reference it; it is not normal routing.

See `docs/AUDIT-v25.1.md`, `docs/FEATURE-COVERAGE-v25.1.md`, and `docs/VERIFICATION-v25.1.json` for the current source/package checks and Windows/live boundaries that remain to be proven. Historical v23.0 audit records are retained for traceability.

## Compatibility history retained

### v20.8 Stage 1 learner modularity
Stage 1 learner modularity established the replaceable learner profile, compatibility role key, isolated learner knowledge scopes, and fixed independent Louis/Caine roles.

### v20.9 portable-first runtime
v20.9 established **portable-first** runtime selection. Prepared exports may carry `Runtime\Ollama` and `Runtime\OpenClaw` (plus optional Python/Node); a compatible installed host command is fallback only after the portable declaration is evaluated.

### Stage 3 Raspberry Pi / host abstraction
Stage 3 added the cross-platform HostAdapter, Linux launch helpers, two-way portable synchronization and Raspberry Pi knowledge-peer support. Full controller-equivalent operation on Raspberry Pi is not certified. Its implemented paths are explicit knowledge exchange and the existing Linux/runtime abstractions; actual SSH and recall still need device testing.

The old backlog reviewer remains **historical compatibility only**. Normal routing uses **current knowledge maintenance** and the current Louis/Caine time-based audit stack.

Modern OpenClaw `agents.entries` is supported alongside legacy agent collections. Street Advisory is **not pinned** to **OpenClaw v2026.9.1** or another exact OpenClaw build; installed schema/capability validation remains authoritative.

For support, `RUN-STREET-v21.0-CHANGES-RETEST.bat` remains the cumulative synthetic changes retest. Dashboard `T` is the broad current health check. `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` is the **final exhaustive certification within its declared coverage**.
