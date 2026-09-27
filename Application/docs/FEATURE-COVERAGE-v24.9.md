# Street Advisory v24.9 Feature / Reliability Coverage

| Area | v24.9 control | Required evidence |
|---|---|---|
| Source-contract inline parameter compatibility | Contract collector includes both `FunctionDefinitionAst.Parameters` and body `ParamBlock.Parameters`; native fixture proves valid inline calls pass and invalid names fail | source gate + v24.9 hardening |
| PowerShell DLR/source safety | Parser + generic `List[T]` DLR gate + internal named-parameter AST contracts + PS5.1 source compatibility | `00-V24.9-SOURCE-GATE`, `90-FINAL-SOURCE-GATE` |
| RoleRunner resource contract | Real `Get-StreetMemoryHealth` return contract; no invalid `-StateBase` call | v24.9 hardening + focused Python |
| Model admission | LOW memory/disk bounded wait; CRITICAL refusal; recovery hysteresis | `04P-V24.9-RUNTIME-HARDENING`, managed WebOnly, diagnostics |
| Resource-pressure loop behavior | `RESOURCE_PRESSURE` does not consume learning failure streak | v24.9 hardening + option-2 live loop |
| Permanent URL retirement | append-only hash chain + sharded markers + complete-marker reconstruction + fail-closed loss detection | `04N-V24.9-RELIABILITY-CHAOS`, managed WebOnly |
| Legacy retirement consistency | R3 hot-history migration + durable index exclusion + pre-inference revalidation retained | chaos + managed WebOnly |
| Read-only state observability | retirement status snapshot performs no authoritative repair writes | v24.9 hardening + support bundle |
| Controller exclusivity | lifetime named mutex; status probes kernel mutex when metadata is missing/stale | v24.9 hardening + runtime readiness |
| Process-handle longevity | scalar snapshots + deterministic disposal in repeated status paths | `04O-V24.9-ACCELERATED-ENDURANCE` |
| Street-owned child containment | Windows Job Object kill-on-parent-close for owned children only | v24.9 hardening + runtime/cleanup tests |
| Shared Ollama ownership | user/shared Ollama excluded from owned-child Job Object | runtime/model topology tests |
| Provider throttling/outage | typed `RATE_LIMITED` / `TIMEOUT` / `UNAVAILABLE` / transport circuit evidence | option-2 WebOnly + support bundle/diagnostics |
| Exact focused certification | exact requested/returned Python test identity matching, no magic pass count | `TEST-STREET-FOCUSED.bat` |
| Failure taxonomy | resource pressure, state corruption, source-limited/provider failures have distinct controller responses | chaos + v24.9 hardening |
| Web report artifact chain | accepted Street report + exact evidence + Judge + durability + Manager when due | `05B-MANAGED-WEBONLY-END-TO-END` or PASS soak WebOnly |
| One-file handoff | summaries, stage evidence, managed-Web evidence and `RESOURCE-ADMISSION.json` | `SUPPORT-BUNDLE.zip` |
| Runtime identity evidence | PS/OpenClaw/Ollama/model identity preserved in support bundle | final/aborted overnight bundle |
| 30-day degradation proxy | repeated real heartbeat/status/process/Web-state health paths plus state/ledger/resource slope/plateau checks | `04O-V24.9-ACCELERATED-ENDURANCE` |
| Real soak | repeated live self-test/runtime/diagnostics, periodic chat/Web/long-context | overnight SOAK cycles |
| Raspberry Pi EDGE-LITE | static/profile/transport contracts retained | Python + optional Pi preview; real device external |
| Physical power loss / storage failure | cannot be safely proved by normal software exam | external/manual hardware gate |

A PASS still requires the accepted managed-Web report chain; source-limited or rejected research attempts remain diagnostic evidence and cannot satisfy accepted-learning coverage.
