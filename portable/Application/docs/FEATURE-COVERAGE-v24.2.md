# Street Advisory v24.2 Feature / Requirement Coverage

| Requirement / area | v24.2 behavior | Offline evidence | Overnight / target-machine evidence |
|---|---|---|---|
| Learner/Judge/Manager independence | Separate role/state boundaries; ambiguity cannot approve | routing/evolution/methodology regressions | Exact managed WebOnly + live self-test |
| Ambiguous Judge | One bounded completion; unresolved -> `REVISE` | v24 routing + cumulative guards | Evolution/native on Windows |
| Ambiguous Manager | Unresolved -> `FAIL` | v24 routing + cumulative guards | Evolution/native on Windows |
| Natural/lenient model output | Controller normalizes prose; no strict core model JSON | routing/evolution suites | Live model turns |
| Exact option-2 WebOnly | Real unattended `WebOnly -Once` with isolated certification home | v24.2 stability source guards | Required stage `05B`; periodic managed-Web soak |
| Web failure recovery | deterministic stop; transient/unknown bounded retry; source-limited nonfailure rotation | v24.2 + source-limited/work-journal suites | Ordinary option 2 + exact overnight stage |
| Resume/checkpoint safety | hash/fingerprint-bound reuse; Learner/discovery not repeated after reviewer failure | work-journal/overnight repair suites | Resume an interrupted exam if needed |
| Overnight stage crash containment | controller-side child-result exceptions become persisted FAIL rows; unsafe evidence-store failure aborts | v24.2 stability guards | Actual overnight fault evidence |
| Overnight required coverage | capability ledger required in addition to stage exit/count checks | v24.2 stability + post-exam handoff | `SUMMARY.json` / `coverage.json` |
| Failure handoff bundle | summary, coverage, failures/warnings, stage JSON, problem log tails, optional ZIP, crash report | v24.2 source guards | Inspect/upload `SUPPORT-BUNDLE.zip` |
| Soak diversity | self-test/runtime/diagnostics every cycle; chat /2; managed Web /3; long context /8 | v24.2 stability guards | Overnight run |
| Deadline handling | optional repetitions omitted when no time; required initial coverage remains mandatory | v24.2 guard | Short/normal overnight windows |
| Evidence/source fidelity | >=3 distinct hosts; exact completed-URL retirement; source-limited fail closed | discovery/source-limited suites | Exact managed Web / live web |
| Web efficiency | dual engine, rescue only as needed, early stop when preferred target already met | v24.1 + discovery suites | Live web logs |
| PDF provenance | preserved section/page provenance and reviewed promotion | cumulative PDF suites | Full live self-test / representative PDF |
| Deterministic finance | controller/Python arithmetic; missing/incomplete remains UNKNOWN | structured-finance/synthetic suites | SD with sanitized data |
| Law-firm pricing objective | 1,080 built-in questions + objective/school/reporting layer | cumulative objective/school suites | Subject-matter review |
| Methodology/feedback | scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve; feedback untrusted | methodology/advisory suites | FB + Manager review |
| Diagnostic privacy | private + shareable outputs, quoted secret/profile redaction | v24.1 hardening/runtime diagnostics | `D` / overnight diagnostics |
| Cleanup safety | protected roots/reparse abort; List/HashSet scaling; locked candidate skip | cleanup/hardening suites | `J` representative cleanup |
| Python transport | runtime-proven interpreter + governed-learning request/response preflight | v22.8/v23/v24 suites | Focused Operator / exact WebOnly |
| One workflow / one inference | atomic ownership and bounded watchdogs retained | lock/telemetry suites | Concurrent-use observation |
| Adaptive context | desktop STANDARD32K / EXTENDED50K; bounded output and hard ceilings | adaptive-context suites | long-context + runtime stages |
| Default local model | `deepseek` / `deepseek:latest`; qualified alternatives explicit | release/runtime suites | `F` / ModelPreview |
| Portable Windows | private runtime/model/state, integrity, two-way preview/conflict preservation | upgrade/portability suites | physical USB/second PC optional |
| EDGE-LITE / Pi | isolated ARM64 profile; no false desktop-cert claim | edge-lite suite | physical Pi optional |
| Post-exam learning handoff | requires exact current run/release PASS, no fail/skip/missing stage/coverage, valid soak evidence | post-exam handoff suite | Overnight report-then-learn |
| Physical USB second host | not simulated as real hardware | synthetic portability only | **NOT_TESTED unless hardware supplied** |
| Real Pi write/recall | not simulated as hardware truth | profile/transport contracts only | **NOT_TESTED unless Pi configured** |
| Power-loss/reboot | not destructively simulated | resume-state source/offline tests | **NOT_TESTED external destructive test** |
