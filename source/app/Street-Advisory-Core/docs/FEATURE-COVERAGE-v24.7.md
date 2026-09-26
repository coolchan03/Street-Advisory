# Street Advisory v24.7 Feature / Reliability Coverage

| Area | v24.7 control | Required overnight evidence |
|---|---|---|
| PowerShell syntax | Pre-import parser gate across all PS1/PSM1 | `00-V24.7-SOURCE-GATE`, `90-FINAL-SOURCE-GATE` |
| Startup regression | Fixed `LearningLoop.ps1` reconciliation call; reconciliation failure visible | source gate + Python regressions + runtime hardening |
| Corrupt/rollback critical state | validated primary/backup recovery, generation anti-rollback, quarantine | `04N-V24.7-RELIABILITY-CHAOS` |
| Accepted work growth | immutable sharded accepted-work store; hot reports capped at 256 | `04P`, `04O` |
| Retirement history growth | append-only hash chain + verified head + sharded canonical marker index | `04P`, `04O`, chaos |
| Torn retirement tail | bounded tail recovery; complete parseable unterminated record fails closed | chaos + runtime hardening |
| Operator/unattended logs | automatic rollover/retention | `04P`, soak diagnostics |
| Diagnostic memory | seek-based bounded tail instead of full `ReadToEnd()` of large logs | `04P` |
| Diagnostic disk growth | generated diagnostic retention + stable `LATEST.json` | `04P`, `09`, `92` |
| Planned sleeps | heartbeat refresh and stop polling during waits | runtime hardening + soak runtime |
| Windows process trees | PID/start identity + owned tree termination | runtime hardening + runtime readiness |
| Linux/Raspberry Pi process trees | `ps` PPID snapshot, descendant-first termination, PID identity | runtime hardening; real Pi still required |
| Process handles | detached launch API disposes local Process objects; monitored processes disposed | `04O`, `04P` |
| Memory pressure | percentage-based adaptive thresholds with safe floors/caps | `04P` |
| Disk pressure | existing LOW/CRITICAL resource guard | chaos + runtime readiness |
| Provider outages | per-provider circuit breaker and recovery | chaos + live stages |
| Poisoned work | exact repeated failure quarantine | chaos |
| Dependency drift | runtime fingerprint revalidation | chaos/runtime readiness |
| Structured telemetry | JSON schema + OpenMetrics text | `04P`, diagnostics |
| Storage/backup boundary | durable vs machine/runtime/cache/log/diagnostic domains | Python regressions + runtime hardening |
| Web source governance | permanent URL-once retirement, evidence/source gates | managed WebOnly + evolution + endurance |
| Learner/Judge/Manager | independent routing, fail-closed ambiguity, correction/rejection | evolution + managed WebOnly + live self-test |
| PDF learning | checkpoint/review pipeline | portable rehearsal + PDF runtime stage |
| Finance arithmetic | deterministic structured finance/provenance | Python regressions + release audit |
| Portability | portable sync/rehearsal plus EDGE-LITE contracts | `04B`, Python; real Pi external |
| OpenClaw/Ollama | installed schema, live chat, model identity/context/topology | `04C`, `05`, `06`, `07`, `08`, `91` |
| 30-day degradation proxy | accelerated high-cycle state/ledger/resource slope/plateau analysis | `04O-V24.7-ACCELERATED-ENDURANCE` |
| Real long soak | repeated live self-test/runtime/diagnostics; periodic chat/Web/long-context | overnight SOAK cycles |
| Physical power loss | not safe to automate in normal exam | external/manual hardware gate |
| Real Pi thermals/SD card | not reproducible on target Windows | external real Raspberry Pi gate |

A PASS from the overnight exam requires every required stage and every required coverage ID to be present and successful. Missing evidence blocks post-exam automatic WebOnly learning.
