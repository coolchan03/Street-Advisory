# Street Advisory v25.0 Reliability-Kernel Audit



## R8 OpenClaw web live-screen and fresh-source rescue correction

The R7 target-Windows SL retest exposed two coupled operator-visible behaviors. First, R7 restored the redraw-in-place renderer for actual DeepSeek model turns, but the bounded OpenClaw utility path used during preflight, `web_search`, and `web_fetch` still printed line-oriented `[OPENCLAW]`/stage messages. A source-limited topic can terminate before any model inference is admitted, so this left the entire run looking like a scrolling log even though the later model renderer was correct. R8 adds a dedicated interactive `Show-StreetOpenClawUtilityLiveScreen` path and routes compact web stages through it. It clears/redraws the same live-work surface, shows elapsed/timeout budget and Z/Q controls, and explicitly identifies evidence collection as pre-model work. Redirected/noninteractive execution keeps the existing best-effort line fallback.

Second, the attached source-limited run showed repeated generic rescue searches after hundreds of canonical URLs had already been permanently retired. The safety gate itself was behaving as designed: synthesis is not allowed until at least three fresh distinct hosts survive relevance and URL-once filtering. R8 does not relax that gate. Instead, source-class rescue formulations (`survey benchmark methodology`, `bar association practice report`, `empirical academic research`) are now appended to a question-derived search base before generic secondary searches. This gives each rotated curiosity question a better chance to reach genuinely fresh evidence without re-enabling any completed URL. If the pool is still exhausted, the result remains `SOURCE_POOL_EXHAUSTED` / source-limited and DeepSeek is not called.

The focused `SlProcessConsoleRepair` stage now carries the R8 regression alongside the R6 and R7 regressions. URL retirement, three-host evidence minimum, source validation, model admission, Judge/Manager authority, and fail-closed behavior remain unchanged.

## R7 interactive live-status console correction

R6's console-failure containment exposed a presentation regression in ordinary dashboard runs. `Invoke-StreetPowerShellFile` forwarded child stdout/stderr through a PowerShell pipeline so display failures could be dropped safely. That also made the child see `[Console]::IsOutputRedirected = $true`. `Test-StreetRuntimeInteractiveScreen` therefore correctly refused the redraw-in-place renderer and `Write-StreetRuntimeConsoleLine` emitted the line-oriented `[AI STATUS]` fallback every 30 seconds, producing the reported running-log effect.

R7 fixes the boundary instead of weakening the telemetry predicate. When the parent dashboard has a healthy interactive console, `Invoke-StreetPowerShellFile` now starts the child with `System.Diagnostics.ProcessStartInfo`, `UseShellExecute = false`, `CreateNoWindow = false`, and all three standard streams explicitly unredirected. The child remains a separate PowerShell process but inherits the real console, so the existing `Clear-Host` live renderer updates one screen in place. When the parent itself is redirected/noninteractive, the R6 best-effort forwarding pipeline remains in force, preserving console-pipe failure containment and durable-first logging.

The focused `SlProcessConsoleRepair` gate now runs both `test_v25_0_sl_process_console_recovery.py` and `test_v25_0_live_status_console_repair.py`; the latter is also part of the full Operator Python regression set. No source-quality, URL-retirement, memory admission, model-routing, Judge/Manager, or watchdog semantics are changed.


## R6 SL/OpenClaw process-console recovery correction

A target-Windows learner-only Web run exposed a repeatable long-duration lifecycle fault: a bounded OpenClaw web utility child could leave an owned descendant alive when Windows `taskkill.exe` itself failed to initialize, and the next display-only console write could raise Win32 `0xE9` (`No process is on the other end of the pipe`) and terminate the Web child/SL controller. R6 fixes the failure at both boundaries. Windows tree cleanup now falls back to start-time-identity-checked `Stop-Process`; any still-live owned utility identities are persisted as cleanup quarantine and retried before later utility work. While quarantine remains unresolved, new utility trees are not stacked. Web Research, learner-only SL, unattended option 2, child-script output forwarding, and the high-frequency runtime status screen treat console rendering as best-effort after durable log/state writes. A console failure therefore cannot erase diagnostics or turn a recoverable provider/process-cleanup condition into a workflow crash.

The repair does not relax source quality, strict URL-once retirement, memory/disk admission, model identity, Judge/Manager review, or terminal handling of a genuine substantive Caine FAIL. The focused host gate is `SlProcessConsoleRepair`; it runs the source gate and `test_v25_0_sl_process_console_recovery.py` only.

## R5 periodic Manager routing recovery correction

The September 10 target-Windows R4 WebOnly run exposed a semantic-classification contradiction. Caine's substantive periodic manager review was preserved, but the routing-only completion remained ambiguous. The controller correctly stated that no approval was inferred and that the ambiguity was not a substantive systemic finding, yet `RUN-STREET-UNATTENDED.ps1` classified the event as `TERMINAL_SEMANTIC` and stopped the long-running controller. The same live run also showed that a 512-token decision-only ceiling can still be exhausted before DeepSeek emits a visible routing sentence.

R5 makes the review-routing path fail-safe rather than fail-terminal. Routing helpers receive a 1024-token visibility ceiling. Caine's preserved review is parsed mechanically first; if unresolved, Caine gets one routing-only self-normalization over that preserved text; if still unresolved, Louis may act only as a routing-text extractor over Caine's text, with no Street evidence and no authority to replace Caine's judgment. Contradictory routing must return `ROUTING UNCLEAR`, never a synthetic FAIL. If all three layers remain unresolved, the manager review path and stable task ID are persisted and the unattended controller retries only routing after its timed delay without incrementing the learning failure streak. No knowledge is promoted while routing is unresolved. A genuine explicit substantive Caine FAIL, including a controller-detected hard-truth failure in Caine's preserved review, remains `TERMINAL_SEMANTIC` and stops immediately.

The R5 regression set also updates the native Evolution and reliability-chaos contracts so old tests no longer require ambiguous Manager routing to be fabricated as FAIL. Judge ambiguity remains fail-closed to REVISE.

## R4 overnight controller and console resilience correction

The September 9-10 target-Windows R3 overnight exam progressed through the v25.0 reliability prerequisite stack and confirmed the earlier R2 endurance repair, R3 routing contracts, 41-case chaos suite, and 15-case runtime-hardening suite. It then aborted during `05-FULL-LIVE-SELF-TEST` when Windows reported Win32 `0xE9` (`No process is on the other end of the pipe`) while PowerShell queried/wrote console output. Investigation of the support bundle showed that successful self-test results were appended before `Write-Host`; when presentation failed, surrounding `try/catch` blocks added a second false FAIL for the same check. The overnight parent likewise grouped durable state persistence and console/report presentation in one catch, producing the misleading `CERTIFICATION_STATE_UNWRITABLE` label even though stage JSON had already been persisted.

R4 makes console presentation non-authoritative. Self-test output is best-effort and cannot change a recorded result. Overnight logging appends to the durable UTF-8 run log before attempting console output, and controller-stage failure persistence has a persistence-only error boundary so presentation failures cannot masquerade as state loss. The static `-SkipLiveChecks` self-test no longer executes `CHECK-STREET-RUNTIME.ps1`; transient Ollama topology remains enforced in the later live/runtime gates. The R3 Evolution transport stub is also corrected to set `TransportFailure=$true`, matching the classifier it is intended to exercise. No Caine semantic gate, URL-once rule, model-topology safety rule, or fail-closed approval behavior is weakened.

## R3 production routing visibility correction

The R2 target-Windows WebOnly run committed multiple accepted cycles and demonstrated strict URL retirement, source-limited continuation, and memory-pressure deferral, but repeatedly logged `Judge decision-only completion transport failed; fail-closed to REVISE`. Root cause inspection found a production/certification mismatch: ordinary decision/gate helpers were capped at 128 output tokens, while the certified routing extractor path already reserved 512 tokens because DeepSeek can consume a tiny output budget before emitting the visible route. R3 raises the production routing helper budget to 512, uses 512 for the bounded Louis visibility retry, and differentiates truncation, empty output, transport failure, and other unusable model results in preserved routing evidence. Fail-closed semantics are unchanged. The later periodic Caine `FAIL` is not automatically weakened: a genuine unambiguous systemic Manager failure remains terminal. R3 only adds a bounded manager-review excerpt to the operator failure so the reason is immediately diagnosable.


## R2 accelerated-endurance phase-baseline correction

The R1 Windows focused repair run passed source/static validation, installed schema policy, targeted Python regressions, discovery/curriculum, all 41 reliability-chaos cases, and all 15 v25.0 runtime-hardening cases. Its sole remaining failure was `runtime_file_count_plateau=false` in accelerated endurance. Root cause was test-phase mixing rather than production growth: the first hot-state/ledger samples observed zero runtime files, while the later health-probe phase legitimately created one bounded `runtime/controller-heartbeat.json`. The unchanged plateau analyzer correctly rejected the mixed 0-to-1 series. R2 establishes and validates the heartbeat artifact before the first endurance sample so the runtime-file series measures post-initialization growth. The 20% plateau threshold is unchanged. `TEST-STREET-FOCUSED.bat` is narrowed for this repair to source gate plus accelerated endurance only.

## Inherited v24.9 R1 Windows startup-gate correction

The first v24.9 archive reached the Windows source gate and failed before dashboard startup. The named-parameter contract collector only read body `param(...)` blocks and did not include inline function-definition parameters (`function Name([string]$Value){...}`), producing false positives across valid inline functions. The Windows parser also exposed a real missing closing parenthesis in `tools/TEST-STREET-MANAGED-WEB.ps1`. The same gate correctly surfaced two real `ConvertTo-StreetKnowledgePortableReference -Value` mismatches and one invalid `Get-StreetOllamaGpuRuntimeAssessment -MinimumContext` call. The retained v24.9 R1 correction collects both inline and body parameter forms, corrects the real call sites, fixes the parse error, and adds a native source-contract fixture that must accept valid inline parameters and reject a deliberately invalid named parameter. The source gate remains fail-closed.

## Release status

v25.0 is the overnight-ready reliability release built from v24.9 R1, which itself retained the v24.8 R3 DLR/URL-once foundation. It is intended to begin with the dashboard option-2 WebOnly learning loop and, after several successful live cycles on the target Windows host, run the super-comprehensive overnight certification.

The build environment used to assemble this package does **not** contain Windows PowerShell 5.1, OpenClaw, Ollama, or the target GPU runtime. Therefore v25.0 is an **offline-audited Windows live-certification candidate**, not a claim that the target-machine runtime has already passed. The Windows focused gate, WebOnly loop, and overnight exam remain authoritative.

## P0 contract repairs

### RoleRunner resource API

v24.8 R3 called `Get-StreetMemoryHealth -StateBase ...` even though that function has no `StateBase` parameter, then inspected a nonexistent `.Status` property instead of `.Classification`. v25.0 removes the invalid call and makes model start conditional on the shared resource-admission contract.

### Certification result identity

The focused Operator gate previously requested twenty test files while a stale current-release condition still expected nineteen passes. v25.0 no longer certifies by a magic pass count. It compares the exact requested test identities with the exact returned result identities, rejects missing/duplicate/unexpected results, and then requires every requested result to pass.

### Internal PowerShell call contracts

`SourceValidation.ps1` now builds an AST catalogue of internal function parameter declarations and reports `SOURCE_INVALID_NAMED_PARAMETER` when an internal call uses a statically impossible named parameter. This complements the existing parser, DLR generic-list and Windows PowerShell 5.1 compatibility gates.

## Model resource admission

A new DeepSeek turn is not started merely because the host is above the old CRITICAL threshold.

- CRITICAL memory or disk pressure refuses a new model turn immediately.
- LOW memory or disk pressure enters a bounded wait instead of starting inference.
- Recovery requires hysteresis: configurable resume margin plus multiple healthy samples.
- Resource-pressure deferral is classified separately and does not consume the learning-cycle failure streak.
- The shared/user-managed Ollama server remains outside Street-owned kill-on-parent containment.

This directly addresses the observed live case where approximately 1.16 GB free RAM was reported as `MEMORY_LOW` but another 32K inference was still launched.

## Permanent Web-retirement durability

v25.0 keeps the strict URL-once governance from v24.8 R3 and adds loss recovery that fails closed.

- A missing/truncated retirement ledger is never silently treated as a new empty permanent history when nonzero head/meta/marker evidence exists.
- A complete, hash-valid, sequence-contiguous marker set can reconstruct the authoritative JSONL ledger.
- Missing middle markers, corrupt markers, duplicate sequence/URL records, hash-chain disagreement or unrecoverable claimed history throw `RETIREMENT_LEDGER_LOSS`.
- A genuinely clean sequence-0 installation remains valid and is not falsely quarantined.
- Status reads use a read-only retirement snapshot rather than repairing authoritative state as a side effect.
- The v24.8 R3 legacy-hot-history migration, dual-layer discovery exclusion and pre-inference source revalidation are retained.

Reliability chaos now explicitly covers missing-ledger reconstruction, missing/corrupt marker failure, valid-prefix restoration and clean-empty migration in addition to the R3 split-history reproduction.

## Workflow lock truthfulness

The lifecycle named mutex remains the synchronization authority. v25.0 adds a non-blocking mutex probe for status reporting: if metadata is absent/stale but the kernel mutex is busy, the dashboard reports a busy `UNKNOWN-MUTEX-OWNER` instead of incorrectly claiming `Workflow: FREE`.

## Process and child lifetime hardening

- High-frequency telemetry/status paths use scalar process snapshots and deterministically dispose `System.Diagnostics.Process` objects.
- Street-owned PowerShell/OpenClaw/Python child processes can be attached to a Windows Job Object configured with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`.
- Detached/shared processes, especially a user-managed Ollama server, are deliberately not attached to that Job Object.
- Accelerated endurance repeatedly exercises heartbeat, workflow/status, Web retirement status and process snapshots while sampling handle/private-memory behavior.

## Provider circuit evidence

Web search/fetch failures are classified before circuit registration. `429`/rate-limit evidence becomes `RATE_LIMITED`, timeouts become `TIMEOUT`, connection/service unavailability becomes `UNAVAILABLE`, and unknown transport failures remain `TRANSPORT_FAILURE`. Structured web-search evidence remains the safe fallback when direct fetch is temporarily impaired.

## Failure taxonomy

The unattended loop distinguishes at least `RESOURCE_PRESSURE`, `STATE_CORRUPTION`, source limitation, provider/runtime impairment and ordinary bounded failures. Resource pressure waits without burning the three-cycle learning failure streak. State corruption fails closed immediately rather than retrying the same deterministic corruption three times.

## Overnight / one-file evidence

The v25.0 required reliability stages include:

- `00-V25.0-SOURCE-GATE`
- `04N-V25.0-RELIABILITY-CHAOS`
- `04O-V25.0-ACCELERATED-ENDURANCE`
- `04P-V25.0-RUNTIME-HARDENING`
- `90-FINAL-SOURCE-GATE`

The support bundle includes `RESOURCE-ADMISSION.json` with current process, memory, disk, admission-policy, read-only retirement status, PowerShell version, Ollama base URI/version, OpenClaw version and active model profile. Managed-Web accepted-report evidence from v24.8 R2/R3 remains required for certification.

## Offline verification boundary

The final package is verified with Python regressions, source/static contract checks, manifest hashing and clean re-extraction. Windows PowerShell source parsing, named-mutex behavior, Job Object behavior, live OpenClaw/Ollama/model calls, GPU behavior and the actual overnight soak must still execute on the target Windows host.

## Recommended target-host order

1. Run `TEST-STREET-FOCUSED.bat`.
2. Start `START-STREET-ADVISORY.bat` and run dashboard option 2 WebOnly on loop first.
3. Confirm several cycles complete or defer safely under resource pressure without a growing failure streak.
4. Run `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -NoPostPassWebLearning`.
5. Upload the resulting `SUPPORT-BUNDLE.zip` for final incident/audit review.

No finite software test can prove immunity to every future model response, vendor outage, driver/GPU failure, abrupt power loss or physical storage failure.

## First v24.9 R1 overnight exam repair incorporated in v25.0

The first R1 overnight exam failed before live certification and provided the direct v25.0 repair list. v25.0 fixes the same-process re-entrant controller lock, the indexed generic-list process-tree DLR hazard, the endurance Python command-path invocation, the retirement-index Boolean assertion, stale current URL-once/static contracts, schema-probe bounding, current discovery guards, coverage-ledger stage identities, and Windows-native fixtures for the lock/DLR failure classes. The focused BAT defaults to `OvernightRepair` so these failed prerequisite domains can be rechecked without repeating an 8-hour soak.
