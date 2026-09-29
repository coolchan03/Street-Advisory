# Street Advisory v23.0 implementation and audit

## Status

**Audit candidate; native Windows/live certification is still required.** v23.0 is a runtime-hardening release built on the v22.9 feature set. It addresses the reproduced managed-learning failure in which ordinary `python.exe` received the Windows `py`-launcher-only `-3` option.

The original v22.9 archive is not modified. This audit does not claim zero defects, professional expertise, live model accuracy, physical USB/Pi certification, or successful OpenClaw/Ollama operation on every host.

## Release-blocking repair

### Runtime-proven Python resolution

`lib/HostAdapter.ps1` now owns Python discovery. It probes the exact executable/argument combination through `System.Diagnostics.ProcessStartInfo`, requires Python 3.10+, records `sys.executable`, and prefers that directly callable interpreter path. It no longer decides whether `-3` is valid from the command name or filename.

The resolver explicitly probes **plain invocation first** and a `-3` fallback second. Those probe modes are represented explicitly rather than as nested empty arrays, avoiding PowerShell array-flattening semantics that could otherwise skip the plain probe. `LearningLoop.ps1` and the upgrade rehearsal delegate to this central resolver.

### Governed-learning transport preflight

Before the unattended managed loop acquires its learning lock or begins a Learner cycle, `Test-StreetEvolutionTransport` creates an isolated temporary governed-learning store and performs a real `learning_ledger.py` request/response transaction. Failure is reported before model/web work starts; the scratch store is removed afterward.

### Deterministic failures stop immediately

Python prerequisite errors, governed-learning transport startup/response failures, the reproduced `Unknown option: -3` signature, and equivalent deterministic configuration failures are classified as non-retryable. The controller preserves state and stops instead of sleeping and repeating an identical cycle three times.

## Test/release hardening

- Python 3.10+ is documented as a core managed-learning dependency.
- The native Evolution suite contains 27 cases, including a direct check that an ordinary resolved Python interpreter rejects the launcher-only `-3` option.
- The default focused Operator gate now runs the v23.0 runtime-hardening Python suite in addition to the retained v22.8/v22.9 guards.
- User-facing stale v22.5 release labels were removed from current test/runtime paths.
- Python discovery duplicated in LearningLoop and the upgrade rehearsal now delegates to HostAdapter.
- Compiled `*.pyc`, `__pycache__`, and the development-only `docs/superpowers/plans` tree are excluded from the release candidate.
- The package manifest and SHA-256 inventory are regenerated only after final verification.

## Verification performed in this environment

All 34 packaged Python regression scripts completed successfully, reporting 640 tests/checks. All 41 Python sources compile through Python's parser without generating bytecode. All packaged JSON documents parse. All four shell scripts pass `bash -n`. BAT files are normalized and checked for CRLF before packaging. The final ZIP and one-file text transport are independently re-verified against the frozen package bytes.

PowerShell itself is not installed in this Linux execution environment, so the native Windows PowerShell 5.1 / PowerShell 7 suites cannot be executed here. The package contains the native gate and the v23.0-specific regression, but **Windows `TEST-STREET-FOCUSED.bat` remains mandatory before unattended use**. A normal WebOnly cycle should then be observed on the target Windows host.

## Preserved behavior

v23.0 does not intentionally change the 1,080 built-in research-question bank, adaptive 32K standard / 50K extended context policy, Learner/Judge/Manager review architecture, URL retirement rule, portable/sync trust boundaries, independent review cadence, model/provider selection, or user knowledge. The runtime repair is intended to make the already-governed learning transport dependable rather than loosen its gates.

## Additional audit observations

The largest PowerShell modules remain large (`RUN-STREET-SELF-TEST.ps1`, `RuntimeTelemetry.ps1`, and `LearningLoop.ps1`), and the codebase still contains many defensive silent `catch {}` probes. Splitting those modules and converting important silent catches into structured diagnostics would improve maintainability, but doing that inside this runtime repair would create unnecessary release risk. Treat it as a later refactor with dedicated native tests.

The most important remaining boundary is environmental, not a known source failure: run the focused native gate on the same Windows host/interpreter configuration that produced the original `Unknown option: -3` error. That test is the proof the Linux/static checks cannot provide.
