# Street Advisory v24.5 Feature / Requirement Coverage

| Requirement / area | v24.5 behavior | Offline evidence | Windows / live evidence still required |
|---|---|---|---|
| Single provider blip | Healthy responses dominate -> provider WARN + source-limited/rotation, not global infrastructure retry | v24.5 regression | Option 2 with provider challenge if encountered |
| Material search-provider impairment | Failures material relative to healthy responses -> `TRANSIENT_INFRASTRUCTURE` | v24.5 regression + v24.4 scheduling tests | Provider outage/challenge if encountered |
| Zero-host discovery efficiency | One rescue query only; no evidence-rule relaxation | v24.5 regression | Option-2 zero-host topic |
| One/two-host discovery | Up to three rescue queries remain available to reach hard 3-host minimum | v24.5 regression | Option-2 near-threshold topic |
| Search diversity telemetry | Logs canonical URL count and distinct host count separately | v24.5 regression | Ordinary WebOnly log |
| Judge routing completion transport | Failed routing-only completion + fail-closed -> `REVISE`; never ACCEPT | v24.4/v24.5 regression + native Evolution case | Focused Evolution / option 2 |
| Manager routing completion transport | Failed routing-only completion + fail-closed -> `FAIL`; never PASS | v24.4 regression + native Evolution case | Focused Evolution / Manager-due cycle |
| Full reviewer transport | Substantive Judge/Manager turn failure remains a real failure | review-routing cumulative suites | Live reviewer failure if encountered |
| Structured web outcome taxonomy | `SUCCESS`, `SOURCE_LIMITED`, `TRANSIENT_INFRASTRUCTURE`, `SEMANTIC_REJECTED`, `STOPPED`, `FAILURE` | v24.4/v24.5 suites | Ordinary option 2 |
| Semantic rejection | One bounded Learner repair, then preserve/reject/rotate; no promotion/failure-streak burn | v24.4/v24.5 regression | Live rejected memo if encountered |
| Source exhaustion | `SOURCE_POOL_EXHAUSTED` remains safe rotation; >=3 fresh distinct hosts required | v22.1/v22.3/v24.4/v24.5 suites | Live source-limited topic |
| Completed URL retirement | Completed canonical URLs remain retired; no weakening for retry | discovery/source-limited suites | Live source history observation |
| Exact managed-Web certification | Safe non-commit outcomes = WARN/inconclusive; final coverage still requires real PASS | v24.2-v24.5 suites | Required `05B`/managed-Web soak PASS |
| v24.3 overnight Windows repairs | generic-list safety, empty-root array, read-only Schema, bounded CIM retained | v24.3+ cumulative suites | Fresh Windows focused + overnight |
| Installed Schema policy | Read-only/bounded validation | v24.3 suite | `04C-INSTALLED-SCHEMA-POLICY` |
| Python resolver | Runtime-proven resolver centralized in HostAdapter; governed-learning preflight retained | v22.8/v23/v24 cumulative suites | Focused + option 2 |
| Learner/Judge/Manager independence | Separate work/state and conservative routing | routing/evolution/methodology suites | Managed Web / live self-test |
| Natural/lenient model output | Controller normalizes prose; strict core model JSON not required | routing/evolution suites | Live model turns |
| Resume/checkpoint safety | Discovery/Learner work not repeated after reviewer trouble | work-journal/stability suites | Interrupted/resumed live work if encountered |
| Overnight stage containment | Independent failures preserved; unsafe state-store failure alone aborts | v24.2-v24.5 suites | Actual overnight run |
| Overnight required coverage | Capability ledger + stage evidence required | stability/post-exam suites | `SUMMARY.json` / coverage ledger |
| Failure support bundle | Summary, coverage, problem logs, controller crash evidence | stability suite | Inspect `SUPPORT-BUNDLE.zip` |
| Evidence/source fidelity | >=3 distinct hosts, preserved source material, reviewed promotion | discovery/source-limited suites | Live WebOnly |
| Web efficiency | early stop + adaptive rescue budget + no repeat full cycle for semantic reject | v24.1/v24.4/v24.5 suites | Live web logs |
| PDF provenance | Preserved page/section provenance and reviewed promotion | cumulative PDF suites | Representative PDF/live self-test |
| Deterministic finance | Controller/Python arithmetic; incomplete aggregate remains UNKNOWN | structured-finance/synthetic suites | SD with sanitized data |
| Law-firm pricing objective | 1,080 protected built-in questions + objective/school/reporting | objective/discovery/evolution suites | Subject-matter review |
| Methodology / feedback | scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve; feedback untrusted | methodology/advisory suites | FB + Manager review |
| Diagnostic privacy | Private/shareable outputs; quoted secret/profile redaction | v24.1+ audit/runtime suites | `D` / overnight diagnostics |
| Cleanup safety | Protected/reparse fail-stop; locked normal candidate skip; scalable collections | cleanup/audit suites | Representative cleanup |
| One workflow / one inference | Atomic workflow/model-slot ownership + bounded watchdogs | lock/telemetry suites | Concurrent-use observation |
| Adaptive context | STANDARD32K / EXTENDED50K desktop tiers | adaptive-context suites | long-context/runtime stages |
| Default local model | `deepseek` / `deepseek:latest`; replacement explicit/qualified | release/runtime suites | `F` / ModelPreview |
| Portable Windows | Private runtime/model/state, integrity, conflict-preserving sync | upgrade/portability suites | Physical USB/second PC optional |
| EDGE-LITE / Pi | Isolated ARM64 profile; no false desktop-cert claim | edge-lite suite | Physical Pi optional |
| Current operator terminology | Current workflow/status copy prefers Learner/Judge/Manager; compatibility IDs retained | v24.5 regression | Ordinary dashboard logs |
| Physical USB second host | Not simulated as hardware truth | synthetic portability only | **NOT_TESTED unless hardware supplied** |
| Real Pi write/recall | Profile/transport contracts only | edge/bridge suites | **NOT_TESTED unless Pi configured** |
| Power-loss/reboot | State/resume logic only | source/offline tests | **NOT_TESTED external destructive test** |
