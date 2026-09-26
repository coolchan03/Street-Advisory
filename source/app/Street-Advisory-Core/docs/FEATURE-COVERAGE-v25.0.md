# Street Advisory v25.0 Feature / Reliability Coverage




## R8 web live-screen and fresh-source rescue coverage

| Area | v25.0 R8 coverage |
|---|---|
| OpenClaw utility live screen | Interactive OpenClaw preflight, web-search and web-fetch utility work redraws one `STREET ADVISORY - LIVE WORK` screen through `Show-StreetOpenClawUtilityLiveScreen` instead of appending one console line per stage/refresh. |
| Model-state clarity | The utility screen explicitly states that OpenClaw evidence collection is active and DeepSeek is not expected until the fresh-evidence minimum has been met, preventing search time from being mistaken for a hung model turn. |
| Redirected/noninteractive safety | Utility/stage display retains line-oriented best-effort output when a real interactive console is unavailable; R6 console-failure containment and durable logs remain authoritative. |
| Saturated URL rescue | Source-class rescue queries are derived from the current research question before broader secondary queries, reducing repeated rediscovery of already-retired generic pricing URLs. |
| Evidence policy unchanged | Canonical completed URLs remain permanently retired; at least three fresh distinct evidence hosts are still required before synthesis. Source exhaustion remains source-limited and does not invoke DeepSeek or fabricate a report. |
| Certification | `SlProcessConsoleRepair` includes the R6 process-console, R7 model live-screen, and R8 web-live/source-rescue regressions; the R8 regression is also in the full Operator Python set. |

## R7 live status-screen restoration coverage

| Area | v25.0 R7 coverage |
|---|---|
| Root cause | Normal dashboard child stdout is no longer routed through the PowerShell object pipeline when the parent console is genuinely interactive; the child therefore does not falsely report redirected output. |
| Single-screen live work | The existing `Show-StreetRuntimeLiveScreen` / `Clear-Host` path is reachable again during ordinary dashboard model turns, so periodic refreshes replace the screen rather than append `[AI STATUS]` blocks. |
| R6 safety retained | Redirected/noninteractive parents still use durable best-effort child-output forwarding, preserving the R6 Win32 0xE9 containment behavior. |
| Process boundary | Interactive children still run as a separate PowerShell process via `System.Diagnostics.ProcessStartInfo`; no second window is created and numeric exit status remains authoritative. |
| Certification | `SlProcessConsoleRepair` runs both R6 process-console recovery and R7 live-status regressions; the R7 regression is also included in the full Operator Python set. |

## R6 SL/process-console recovery coverage

| Area | v25.0 R6 coverage |
| --- | --- |
| Windows owned utility cleanup | `taskkill.exe` remains the first tree-kill path; if it fails and the captured process identity still matches, R6 falls back to start-time-checked `Stop-Process` for captured descendants/root. |
| Cleanup quarantine | Still-live owned utility PIDs plus start times are persisted and retried. PID reuse is treated as no longer owned; unrelated processes are never killed. |
| Utility-tree admission | A surviving cleanup quarantine blocks creation of another bounded OpenClaw utility tree until identity-safe cleanup resolves. |
| Web/SL console resilience | Web result rows and SL logs commit durable operator evidence before best-effort console output; Win32 console failures cannot terminate the workflow. |
| Option 2 console resilience | Unattended controller logs are durable-first; live runtime screen/line rendering swallows display-only console errors. |
| Child PowerShell forwarding | Child stdout/stderr is forwarded through best-effort console rendering rather than `Out-Host`, so a detached/broken console cannot tear down the child execution path. |
| Focused repair iteration | `TEST-STREET-FOCUSED.bat` runs `SlProcessConsoleRepair`: source gate plus the R6 SL/process-console regression only. |

## R5 manager-routing recovery coverage

| Area | v25.0 R5 coverage |
|---|---|
| Routing visibility | Production decision/gate routing helpers and the zero-visible routing retry use a 1024-token visibility ceiling. |
| Layered Caine route recovery | Controller deterministic parse -> Caine self-normalization of Caine's preserved review -> Louis routing-text extraction of Caine's preserved review only. |
| No synthetic Manager FAIL | Contradictory/unresolved route returns `UNKNOWN` / `ROUTING UNCLEAR`; no PASS or substantive FAIL is invented. |
| Deferred routing persistence | `pendingManagerRoutingReviewPath` plus stable task ID preserves the exact Caine review for a later routing-only retry. |
| Failure taxonomy | `PERIODIC_CAINE_ROUTING_*` maps to `REVIEW_ROUTING`; it does not increment the learning failure streak or enter terminal semantic handling. |
| Genuine Manager safety | Explicit substantive Caine FAIL remains `TERMINAL_SEMANTIC` and immediately stops the controller. |
| Focused repair iteration | `TEST-STREET-FOCUSED.bat` runs `ManagerRoutingRepair`: source gate plus the R5 routing recovery, R3 routing visibility, and v24.6 reliability regression contracts only. |

## R4 overnight-abort repair coverage

| Area | v25.0 R4 coverage |
|---|---|
| Console failure containment | `RUN-STREET-SELF-TEST.ps1` records the deterministic result first and sends presentation through a best-effort console helper; a detached/broken console cannot manufacture a second FAIL row. |
| Durable overnight evidence | `Write-OvernightLine` persists to the run log before best-effort console output; controller-stage state/result persistence is isolated from presentation errors. |
| Static versus live runtime boundary | `-SkipLiveChecks` does not execute the runtime/model topology command; the actual live certification/runtime stages still enforce safe Ollama topology. |
| Evolution routing fixture | The offline transport-failure stub explicitly marks `TransportFailure=true`, so the R3 classifier is tested with the scenario the fixture names. |
| Focused repair iteration | `TEST-STREET-FOCUSED.bat` runs `OvernightAbortRepair`: source gate, static/sandbox self-test, Evolution resume retest, and the R4 console/persistence regression. No live model call or soak is performed. |

## R3 routing visibility coverage

| Capability | v25.0 R3 evidence |
|---|---|
| Louis/Caine routing visibility | Production decision-only/gate-only helpers receive a 512-token visibility budget instead of the former 128-token cap. |
| Fail-closed routing | Unusable Judge routing still becomes REVISE and unusable Manager routing still becomes FAIL; no approval is inferred. |
| Routing diagnostics | Truncated, zero-visible, transport, and other unusable model completions are distinguished in controller evidence. |
| Manager terminal safety | A genuine periodic Caine systemic FAIL remains terminal; the operator log includes a bounded review excerpt and preserved review path. |
| Focused repair iteration | `TEST-STREET-FOCUSED.bat` runs `RoutingRepair`: source gate plus the routing visibility/review-routing regression set only. |


| Area | v25.0 control | Required evidence |
|---|---|---|
| Source-contract inline parameter compatibility | Contract collector includes both `FunctionDefinitionAst.Parameters` and body `ParamBlock.Parameters`; native fixture proves valid inline calls pass and invalid names fail | source gate + v25.0 hardening |
| PowerShell DLR/source safety | Parser + generic `List[T]` DLR gate + internal named-parameter AST contracts + PS5.1 source compatibility | `00-V25.0-SOURCE-GATE`, `90-FINAL-SOURCE-GATE` |
| RoleRunner resource contract | Real `Get-StreetMemoryHealth` return contract; no invalid `-StateBase` call | v25.0 hardening + focused Python |
| Model admission | LOW memory/disk bounded wait; CRITICAL refusal; recovery hysteresis | `04P-V25.0-RUNTIME-HARDENING`, managed WebOnly, diagnostics |
| Resource-pressure loop behavior | `RESOURCE_PRESSURE` does not consume learning failure streak | v25.0 hardening + option-2 live loop |
| Permanent URL retirement | append-only hash chain + sharded markers + complete-marker reconstruction + fail-closed loss detection | `04N-V25.0-RELIABILITY-CHAOS`, managed WebOnly |
| Legacy retirement consistency | R3 hot-history migration + durable index exclusion + pre-inference revalidation retained | chaos + managed WebOnly |
| Read-only state observability | retirement status snapshot performs no authoritative repair writes | v25.0 hardening + support bundle |
| Controller exclusivity | lifetime named mutex; status probes kernel mutex when metadata is missing/stale | v25.0 hardening + runtime readiness |
| Process-handle longevity | scalar snapshots + deterministic disposal in repeated status paths | `04O-V25.0-ACCELERATED-ENDURANCE` |
| Street-owned child containment | Windows Job Object kill-on-parent-close for owned children only | v25.0 hardening + runtime/cleanup tests |
| Shared Ollama ownership | user/shared Ollama excluded from owned-child Job Object | runtime/model topology tests |
| Provider throttling/outage | typed `RATE_LIMITED` / `TIMEOUT` / `UNAVAILABLE` / transport circuit evidence | option-2 WebOnly + support bundle/diagnostics |
| Exact focused certification | exact requested/returned Python test identity matching, no magic pass count | `TEST-STREET-FOCUSED.bat` |
| Failure taxonomy | resource pressure, state corruption, source-limited/provider failures have distinct controller responses | chaos + v25.0 hardening |
| Web report artifact chain | accepted Street report + exact evidence + Judge + durability + Manager when due | `05B-MANAGED-WEBONLY-END-TO-END` or PASS soak WebOnly |
| One-file handoff | summaries, stage evidence, managed-Web evidence and `RESOURCE-ADMISSION.json` | `SUPPORT-BUNDLE.zip` |
| Runtime identity evidence | PS/OpenClaw/Ollama/model identity preserved in support bundle | final/aborted overnight bundle |
| 30-day degradation proxy | repeated real heartbeat/status/process/Web-state health paths plus state/ledger/resource slope/plateau checks | `04O-V25.0-ACCELERATED-ENDURANCE` |
| Real soak | repeated live self-test/runtime/diagnostics, periodic chat/Web/long-context | overnight SOAK cycles |
| Raspberry Pi EDGE-LITE | static/profile/transport contracts retained | Python + optional Pi preview; real device external |
| Physical power loss / storage failure | cannot be safely proved by normal software exam | external/manual hardware gate |

A PASS still requires the accepted managed-Web report chain; source-limited or rejected research attempts remain diagnostic evidence and cannot satisfy accepted-learning coverage.

## R2 endurance baseline coverage

| Capability | v25.0 R2 evidence |
|---|---|
| Accelerated endurance runtime-file plateau | `TEST-STREET-ENDURANCE.ps1` primes and validates the bounded controller heartbeat before baseline sampling; the existing trend analyzer and 20% plateau band remain unchanged. |
| Focused repair iteration | `TEST-STREET-FOCUSED.bat` runs `EnduranceRepair`, which executes the source gate and accelerated endurance only; already-passed R1 repair domains are not repeated. |
