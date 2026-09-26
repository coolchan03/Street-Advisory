# Street Advisory v24.9 Reliability-Kernel Audit

## R1 Windows startup-gate correction

The first v24.9 archive reached the Windows source gate and failed before dashboard startup. The named-parameter contract collector only read body `param(...)` blocks and did not include inline function-definition parameters (`function Name([string]$Value){...}`), producing false positives across valid inline functions. The Windows parser also exposed a real missing closing parenthesis in `tools/TEST-STREET-MANAGED-WEB.ps1`. The same gate correctly surfaced two real `ConvertTo-StreetKnowledgePortableReference -Value` mismatches and one invalid `Get-StreetOllamaGpuRuntimeAssessment -MinimumContext` call. R1 collects both inline and body parameter forms, corrects the real call sites, fixes the parse error, and adds a native source-contract fixture that must accept valid inline parameters and reject a deliberately invalid named parameter. The source gate remains fail-closed.

## Release status

v24.9 is the reliability-kernel release built from v24.8 R3. It is intended to begin with the dashboard option-2 WebOnly learning loop and, after several successful live cycles on the target Windows host, run the super-comprehensive overnight certification.

The build environment used to assemble this package does **not** contain Windows PowerShell 5.1, OpenClaw, Ollama, or the target GPU runtime. Therefore v24.9 is an **offline-audited Windows live-certification candidate**, not a claim that the target-machine runtime has already passed. The Windows focused gate, WebOnly loop, and overnight exam remain authoritative.

## P0 contract repairs

### RoleRunner resource API

v24.8 R3 called `Get-StreetMemoryHealth -StateBase ...` even though that function has no `StateBase` parameter, then inspected a nonexistent `.Status` property instead of `.Classification`. v24.9 removes the invalid call and makes model start conditional on the shared resource-admission contract.

### Certification result identity

The focused Operator gate previously requested twenty test files while a stale current-release condition still expected nineteen passes. v24.9 no longer certifies by a magic pass count. It compares the exact requested test identities with the exact returned result identities, rejects missing/duplicate/unexpected results, and then requires every requested result to pass.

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

v24.9 keeps the strict URL-once governance from v24.8 R3 and adds loss recovery that fails closed.

- A missing/truncated retirement ledger is never silently treated as a new empty permanent history when nonzero head/meta/marker evidence exists.
- A complete, hash-valid, sequence-contiguous marker set can reconstruct the authoritative JSONL ledger.
- Missing middle markers, corrupt markers, duplicate sequence/URL records, hash-chain disagreement or unrecoverable claimed history throw `RETIREMENT_LEDGER_LOSS`.
- A genuinely clean sequence-0 installation remains valid and is not falsely quarantined.
- Status reads use a read-only retirement snapshot rather than repairing authoritative state as a side effect.
- The v24.8 R3 legacy-hot-history migration, dual-layer discovery exclusion and pre-inference source revalidation are retained.

Reliability chaos now explicitly covers missing-ledger reconstruction, missing/corrupt marker failure, valid-prefix restoration and clean-empty migration in addition to the R3 split-history reproduction.

## Workflow lock truthfulness

The lifecycle named mutex remains the synchronization authority. v24.9 adds a non-blocking mutex probe for status reporting: if metadata is absent/stale but the kernel mutex is busy, the dashboard reports a busy `UNKNOWN-MUTEX-OWNER` instead of incorrectly claiming `Workflow: FREE`.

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

The v24.9 required reliability stages include:

- `00-V24.9-SOURCE-GATE`
- `04N-V24.9-RELIABILITY-CHAOS`
- `04O-V24.9-ACCELERATED-ENDURANCE`
- `04P-V24.9-RUNTIME-HARDENING`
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
