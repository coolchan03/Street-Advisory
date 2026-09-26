# Street Advisory v24.6 Feature / Requirement Coverage

| Requirement / area | v24.6 behavior | Offline evidence | Windows / live evidence still required |
|---|---|---|---|
| Critical state primary corrupt, backup valid | Quarantine primary, durable restore, revalidate | v24.6 regression | Focused reliability chaos |
| Critical state primary+backup corrupt | `STATE_UNRECOVERABLE`, fail closed | v24.6 regression | Focused reliability chaos |
| Unsupported newer state schema | No silent downgrade from backup | v24.6 regression/contracts | Upgrade edge if encountered |
| Web source-history rollback | Snapshot recovery + append-only retirement-ledger replay | v24.6 regression | Chaos + live source history |
| Retirement-ledger tamper | SHA/sequence-chain failure stops closed | v24.6 regression | Chaos |
| Torn final ledger write | Only incomplete final physical tail quarantined after valid prefix proof | v24.6 regression | Chaos |
| Critical write durability | Write-through + flush-to-disk + atomic replace + readback | source regression | Native Windows filesystem behavior |
| Cross-file accepted-state reconciliation | Dedupe stable work IDs; repair derived counts/commit IDs; conflict => fail closed | v24.6 regression | Restart/recovery if encountered |
| Accepted-work replay | Deterministic commit ID prevents double promotion/counter increment | v24.6 regression | Chaos/restart live |
| Disk pressure | LOW warns/defers optional work; CRITICAL refuses new expensive work | v24.6 regression | Injected chaos; real low-disk optional |
| Memory pressure | LOW can safely prefer 32K; critical/true-extended work defers | v24.6 regression | Live model pressure if encountered |
| Sleep/hibernate forward gap | Revalidate, no timeout inflation/catch-up storm | v24.6 regression | Laptop/desktop sleep test |
| Backward clock jump | Revalidate schedules/state, no duplicate catch-up | v24.6 regression | Optional manual clock/suspend test |
| Controller heartbeat | ACTIVE/SLOW-BUSY/RECOVERING/STALE/UNKNOWN without lock mutation | v24.6 regression | Dashboard live observation |
| Runtime dependency drift | Safe-boundary fingerprint revalidation | v24.6 regression | Change/restart dependency if encountered |
| Provider circuit breaker | Repeated provider transport failures cool only that provider; success closes | v24.6 regression | Live provider challenge/outage |
| Source-limited scheduling | Progressive bounded cooldown; success reset | v24.6 regression | Several source-limited live cycles |
| Poisoned work | Exact repeated fingerprint quarantines/rotates one work item | v24.6 regression | Live repeated failure if encountered |
| Minor provider blip | Healthy wave remains source-limited/degraded, not false global outage | v24.5+ regression | Live provider challenge if encountered |
| Material provider impairment | `TRANSIENT_INFRASTRUCTURE` bounded retry/rotation | v24.4-v24.6 regression | Live outage if encountered |
| Zero-host search efficiency | Reduced rescue budget retained | v24.5-v24.6 regression | Option-2 zero-host topic |
| Judge routing helper failure | Fail-closed `REVISE`, never ACCEPT | v24.4-v24.6 regression | Focused/native/live review |
| Manager routing helper failure | Fail-closed `FAIL`, never PASS | v24.4-v24.6 regression | Focused/native/live Manager cycle |
| Semantic rejection | One repair then preserve/reject/rotate, no promotion | cumulative Web suites | Live rejected memo if encountered |
| Semantic rejection while work is still reserved | `reserved -> rejected` is an explicit safe terminal transition; rejected evidence is preserved and never promoted | v24.6 regression + chaos | Live rejected memo if encountered |
| Manager routing transport vs substantive FAIL | Routing helper failure/ambiguity is distinct from genuine Manager systemic coaching FAIL | v24.6 regression + chaos | Live Manager routing failure if encountered |
| Source exhaustion | Safe rotation; hard >=3 fresh distinct hosts unchanged | cumulative discovery/Web suites | Live source-limited cycle |
| URL-once governance | Permanent retirement snapshot + authoritative append ledger | cumulative + v24.6 | Live history/ledger observation |
| Exact managed WebOnly certification | Required reviewed/accepted PASS still needed for capability coverage | v24.2-v24.6 wiring | Overnight `05B` PASS |
| Reliability chaos certification | 29 isolated cases; required overnight stage `04N` | v24.6 static regression/wiring | Actual Windows chaos PASS |
| Broad T reliability | Executes same isolated chaos tool | v24.6 regression/wiring | Broad T PASS |
| Overnight crash containment/resume | v24.2-v24.5 behavior retained + reliability preflight | cumulative suites | Fresh overnight run |
| Support bundle | Failure/warning evidence + recovery/quarantine/provider status, redacted/bounded | cumulative + v24.6 | Inspect bundle on Windows |
| Python runtime/transport | Runtime-proven Python 3.10+ resolver/preflight retained | cumulative suites | Focused/option 2 |
| Adaptive 32K/50K context | Existing policy + memory-pressure guard | cumulative + v24.6 | Long-context/runtime stages |
| Law-firm pricing objective | 1,080 protected unique built-in questions unchanged | objective/evolution regressions | Subject-matter review |
| Deterministic finance | Controller/Python arithmetic retained | structured-finance/synthetic suites | SD with sanitized data |
| Diagnostics/privacy | Reliability state bounded/redacted; credentials not dumped | v24.1-v24.6 suites | `D`/overnight diagnostics |
| Cleanup safety | Only bounded old disposable runs/diagnostics; authoritative state excluded | cleanup + v24.6 suites | Cleanup preview on Windows |
| Portable sync | Accepted knowledge remains separate from machine-local reliability/session state | portability suites | Physical USB/second host optional |
| OpenClaw session/chat cleanup | Not automatic in v24.6 ReliabilityGuard | static exclusion guard | Separate dry-run-first operator feature if desired |
| EDGE-LITE / Pi | Existing isolated ARM64 profile/contracts retained | edge-lite suite | Physical Pi optional |
| Physical power loss / failing storage | Recovery semantics designed for interrupted writes | synthetic chaos only | **NOT_TESTED destructive hardware gate** |
| Kernel/GPU-driver crash | Checkpoint/recovery semantics only | source/static | **NOT_TESTED external OS/hardware gate** |
| Router/ISP outage | Provider/transport failure handling | synthetic classification/circuit tests | Live outage if encountered |
| Forced Windows update/reboot | Resume/recovery semantics only | source/static | **NOT_TESTED destructive OS gate** |
