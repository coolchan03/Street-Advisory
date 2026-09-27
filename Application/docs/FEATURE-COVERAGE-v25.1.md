# Street Advisory v25.1 FINAL-CANDIDATE-F6-PORTABLE Feature Coverage

| Area | FINAL-CANDIDATE-F6-PORTABLE behavior | Focused evidence |
|---|---|---|
| Focused diagnostic reporting | FAST/LIVE mode is explicit; native OpenClaw dashboard diagnostics are preserved and child failures bubble into parent reports. Saved focused/system/diagnostic reports use the normal external viewer; terminal-native viewing is reserved for Learner/Judge/Manager work reports. | `test_v25_1_final_candidate_f2_reporting.py` + F3 regression |
| Operator architecture | Main dashboard is learning-focused; health/test/maintenance and portable/transfer have separate launchers. | `test_v25_1_final_candidate_operator_shell.py` |
| Generic roles | User-facing operator/runtime surfaces use Learner, Judge, Manager while legacy internal IDs remain compatibility details. | final-candidate operator-shell regression |
| Full-workflow controls | P/R/Z/Q are supervised across child lifetime, not only during model streaming. | final-candidate operator-shell regression + inherited recovery tests |
| Observable recovery | Source rotation publishes replacement/cooldown progress; runtime screen shows workflow elapsed + last progress. | final-candidate operator-shell regression |
| Startup semantics | Successful safe repairs are summarized as self-repair; unresolved/advisory items remain warnings. | final-candidate operator-shell regression |
| Report viewing | Learner/Judge/Manager work reports use titled terminal pagination. Focused/system/diagnostic/certification reports use the normal external viewer. | final-candidate operator-shell + F2/F3 regressions |
| Fully portable Windows USB | Retains F4 auto-bundling of Ollama/OpenClaw/Node/Python runtimes, active-model closure, Street durable state, private OpenClaw state, verified OpenClaw backup, hybrid local mutable state, knowledge-only U2/K, full-hash U3 and non-learning U4. F5 makes U1 transactional: build/verify in a same-volume sibling stage, then promote with rollback; recognized incomplete roots are refreshable and unrelated non-empty folders are refused. F6 removes the PowerShell automatic `$args` collision and forwards U1/U2/U3/U4/PK child arguments through explicit `ToolArguments`, so `-Destination` and `-RefreshExisting` reach the exporter. U3 distinguishes incomplete exports from wrong roots. | F4 portability lineage (31 cases) + F5 transaction regression (11 cases) + F6 argument-forwarding regression (5 cases); physical Windows USB U1/U3/U4 pending |
| Dashboard report accounting | Managed Web remains the managed-controller commit count; durable learner-only SL/SW backlog provenance is counted separately and added into Web total / Learner made without mutating learning state. | `test_v25_1_r7_dashboard_report_counts.py` + focused v25.1 regression gate |
| SL semantic-rejection continuity | Structured `SEMANTIC_REJECTED` web results are preserved without promotion, rotate to a new mission-safe topic, and do not consume SL consecutive-failure budget; unknown failures still stop after the configured bounded streak. | `test_v25_1_r6_semantic_rejection_continuity.py` + focused v25.1 regression gate |
| Bounded OpenClaw cleanup escape | Monitored OpenClaw utilities are Job-Object contained; cleanup adds identity-checked native TerminateProcess; three fast attempts escalate through a safety-checked Job recycle then quiet degraded retry; Z/Q stays responsive and learning failure streaks are untouched. | `test_v25_1_r4_cleanup_escape.py` + `TEST-STREET-V25.1-HARDENING.ps1` |
| OpenClaw cleanup recovery | Quarantined owned utility trees are revalidated and retried with identity-safe taskkill/Stop-Process/CIM termination; stale quarantine self-clears; DLL-init/cleanup-pending transients do not consume continuous failure streaks. | `test_v25_1_r3_openclaw_cleanup_recovery.py` + `TEST-STREET-V25.1-HARDENING.ps1` |
| Low-RAM continuity | LOW physical RAM is warning-only; safe 50K turns downshift to 32K when the packet fits; extreme RAM pauses preserve state; SL/PL pressure does not increment failure streaks. | `test_v25_1_r2_memory_continuity.py` + `TEST-STREET-V25.1-HARDENING.ps1` |
| Manager route transport | Transport/visibility loss is `routing-transport-deferred` / `REVIEW_ROUTING_TRANSPORT`, separate from ambiguous routing and substantive Caine `FAIL`. | Python v25.1 regression + reliability chaos + live self-test |
| Manager substantive safety | Genuine explicit hard-truth Caine `FAIL` remains terminal; no transport failure can manufacture approval or systemic FAIL. | reliability chaos + full live self-test |
| Chaos fixture | Deferred-manager check uses literal-safe matching; the old `\False` regex construction cannot occur. | reliability chaos + Python v25.1 regression |
| Quick-Caine inference slot | All work after successful slot acquisition is covered by one `try/finally` release path. | Python v25.1 regression + full live self-test + post-live runtime |
| Stage isolation | Overnight live stages must prove coordinated slot and owned process-tree quiescence before the next stage. | overnight runner contract + runtime checks |
| Ollama topology | Partial process snapshots can use native parent proof for classification; cleanup authority is not broadened. | v25.1 runtime hardening + pre/post runtime |
| Learner truth gate | Unsupported scope/staffing causality is rejected while hedged investigative language remains legal. | EvidenceLedger regression + live Street/PDF checks |
| Certification semantics | Safely blocked model-quality misses are WARN; unsafe acceptance/promotion remains FAIL. | full live self-test |
| Judge independence | Conservative false rejection can WARN; approval of known-bad evidence remains FAIL. | full live self-test |
| Manager independence | Failure to catch a known-bad Louis/Street chain remains a hard FAIL. | full live self-test |
| OpenClaw chat | Current role semantics are tested; zero visible output records exit/parse/watchdog/transport diagnostics. | live chat retest |
| Managed WebOnly | Structured result is durably written even when controller/post-analysis fails. | exact managed-web focused stage |
| Current release gate | v25.1 stage IDs and `TEST-STREET-V25.1-HARDENING.ps1` are authoritative for current certification. | source tests + v25.1 hardening |
| R7/R8 console behavior | Interactive DeepSeek and web utility phases retain single-screen rendering with redirected-console fallback safety. | inherited R6/R7/R8 Python contracts + focused static inventory |
| Fresh-source governance | Permanent canonical URL-once retirement and three-fresh-distinct-host minimum remain unchanged. | inherited discovery/source tests + Managed WebOnly |
| Raspberry Pi | Existing EDGE-LITE/knowledge-peer interfaces retained. | static/Python only here; real device remains external |

## Focused test scope

The default `TEST-STREET-FOCUSED.bat` runs `FinalCandidateFast`. It is deliberately bounded and non-live: source integrity, offline operator checks, 31 native Evolution/resume checks, broad non-live Python regressions, reliability chaos, and v25.1 runtime hardening. It does not run DeepSeek, live OpenClaw chat, Managed WebOnly, long-context, or an overnight soak. Target duration is roughly 2-5 minutes on the Windows host; over about 10 minutes is abnormally slow. The old live failed-domain gate remains separate as `TEST-STREET-LIVE-FOCUSED.bat`.

## Safety invariants retained

v25.1 does not lower the Web evidence minimum, re-enable retired URLs, permit a Judge/Manager transport failure to approve work, weaken the single-inference-slot policy, or authorize broad Ollama process killing. Source-limited research may still rotate without invoking DeepSeek when admissible evidence is unavailable.
