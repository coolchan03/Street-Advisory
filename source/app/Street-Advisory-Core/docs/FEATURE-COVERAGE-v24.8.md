# Street Advisory v24.8 Feature / Reliability Coverage

| Area | v24.8 control | Required overnight evidence |
|---|---|---|
| PowerShell DLR/source safety | Pre-import parser + AST DLR gate; generic `List[T]` values may not cross bare `@(...)` boundaries | `00-V24.8-SOURCE-GATE`, `90-FINAL-SOURCE-GATE` |
| Startup regression | `SourceValidation.ps1` returns explicit arrays and scans the tree for the `PSEnumerableBinder.MaybeDebase` defect class | source gate + Python regressions |
| Corrupt/rollback critical state | validated primary/backup recovery, generation anti-rollback, quarantine | `04N-V24.8-RELIABILITY-CHAOS` |
| Controller exclusivity | named kernel mutex is held for controller lifetime; JSON is metadata | source/runtime/reliability stages |
| Owned process cleanup | direct-console children are stopped/disposed in outer `finally`; shared Ollama is not blindly killed | `04P`, runtime readiness, endurance |
| Accepted work growth | immutable sharded accepted-work store; hot reports capped | `04P`, `04O` |
| Retirement history growth | append-only hash chain + verified head + sharded canonical marker index; streaming recovery | `04P`, `04O`, chaos |
| Web hot-history growth | bounded recent JSON cache; permanent URL-once authority remains retirement ledger/index | managed WebOnly + endurance |
| Legacy/hot retirement consistency | completed hot rows missing from the ledger are promoted before discovery; status counts unindexed blocks; evidence is rechecked before inference | chaos `legacy-hot-history-retirement-migration` + managed WebOnly |
| Web report artifact chain | accepted Street report/record is revalidated from preserved evidence | `05B-MANAGED-WEBONLY-END-TO-END` or a PASS soak WebOnly stage |
| Exact web provenance | source manifest, evidence ledger, URL list, accepted state and printed report URLs must agree | managed WebOnly accepted-cycle certification |
| Judge independence | Louis normalized review must be preserved and accepting before accepted state can certify | managed WebOnly accepted-cycle certification |
| Accepted knowledge durability | state, accepted-work record, capsule, catalog and `WEB-RESEARCH.md` must agree | managed WebOnly accepted-cycle certification |
| Manager gate | with `CaineEvery=1`, accepted work must preserve a valid Caine periodic-manager artifact | managed WebOnly accepted-cycle certification |
| One-file diagnostic handoff | final/aborted support ZIP contains summaries, coverage, stage evidence, bounded problem logs, run state/log and managed-web evidence | `SUPPORT-BUNDLE.zip` |
| Operator/unattended logs | automatic rollover/retention | `04P`, soak diagnostics |
| Structured telemetry | JSON/OpenMetrics plus prompt-generation TPS and session lineage | `04P`, diagnostics |
| Provider outages | per-provider circuit breaker and recovery | chaos + live stages |
| PDF learning | checkpoint/review pipeline | portable rehearsal + PDF runtime stage |
| Finance arithmetic | deterministic structured finance/provenance | Python regressions + release audit |
| Portability | portable sync/rehearsal plus EDGE-LITE contracts | `04B`, Python; real Pi external |
| OpenClaw/Ollama | installed schema, live chat, model identity/context/topology | `04C`, `05`, `06`, `07`, `08`, `91` |
| 30-day degradation proxy | accelerated state/ledger/resource slope/plateau analysis | `04O-V24.8-ACCELERATED-ENDURANCE` |
| Real long soak | repeated live self-test/runtime/diagnostics; periodic chat/Web/long-context | overnight SOAK cycles |
| Physical power loss | not safe to automate in normal exam | external/manual hardware gate |
| Real Pi thermals/SD card | not reproducible on target Windows | external real Raspberry Pi gate |

A final PASS requires every required stage and required coverage ID to be covered. In particular, source-limited/rejected WebOnly runs remain useful diagnostics but do not count as accepted-report-chain certification. No finite software exam can prove freedom from all future defects or physical-hardware failures.
