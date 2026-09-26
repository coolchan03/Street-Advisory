# F104 Overnight Portable Self-Preparation and Stability Audit

## Scope

F104 changes the Super Comprehensive Overnight portable lane from a passive prerequisite check into a bounded recovery/certification workflow. The objective is to make a valid portable appliance when that can be done safely, preserve exact evidence when it cannot, and keep independent certification work running instead of losing an overnight window to one portable prerequisite.

Internal package/revision identity intentionally remains `AUTO-REMEDIATED-F83-PORTABLE`; F104 is the repair-release label.

## Recovery ladder

The new `tools/PREPARE-STREET-PORTABLE-OVERNIGHT.ps1` owns portable preparation as one structured stage.

1. Resolve the intended root. An existing uniquely identifiable portable appliance may be resolved automatically. A brand-new destination is never guessed; the operator must provide `-PortableRoot`.
2. If a trusted existing identity is present, run U5 control-layer repair with bounded retry, then U4 certification.
3. If the fast path is insufficient, escalate to the transactional U1 full refresh/create path using bundled runtimes, active Ollama models, OpenClaw state, and the verified OpenClaw backup contract.
4. Run U3 full verification after U1. Downstream repair/startup is not trusted if U3 fails.
5. Re-prove the portable identity, run U5 again, and then run U4 again.
6. A successful escalation is recorded as recovery/WARN. Earlier failed attempts remain in the nested attempt log for diagnosis but do not become a false permanent certification failure after the appliance is actually recovered.

## Failure containment

Each preparation child receives its own stdout/stderr files and a bounded deadline. Heartbeats show that a long U1/U3 operation is still controlled. If a child exceeds its deadline, F104 invokes the existing Street-owned process-tree cleanup, waits for exit, and independently checks that the process is gone. If containment cannot be confirmed, `containmentSafe` becomes false and no further portable mutation is attempted.

Retries are limited and classification-aware. Deterministic safety failures such as wrong-instance/destination contracts, missing required prior verification, active-workflow boundaries, or sensitive-state prerequisites are not blindly retried. Transient timeout/device/I/O-style failures may receive the bounded retry allowed by the stage.

The preparation stage itself is capped by the overnight controller's portable-preparation budget, so repeated repair attempts cannot consume the entire overnight run without an explicit terminal result.

## Skip and continuation policy

`10Y-PORTABLE-PREPARATION` is now required portable evidence and runs before identity admission and exact production startup.

- If `10Y` and `10Z` establish a trustworthy portable appliance, `10A-PORTABLE-PRODUCTION-STARTUP` runs normally.
- If preparation fails, exact production startup is skipped rather than producing a misleading secondary failure against an unready appliance.
- If an exact portable identity can still be proven, broad `10P-PORTABLE-INITIAL` diagnostics continue even after preparation failure so the overnight report can expose additional safe blockers.
- If no trustworthy portable identity exists, identity-dependent portable stages are skipped with a reason instead of touching an unknown device.
- The regular lane and other independent evidence continue under the existing evidence-first overnight policy.
- Final summary output exposes `portablePreparationRequirements`, populated from the structured preparation report, so the next operator action is explicit.

A skipped required portable stage still prevents a false overall PASS. Skipping is diagnostic containment, not certification success.

## Resume behavior

A resumable overnight run may now begin with no portable identity and later bind the exact identity created/recovered by `10Y`. Once a run has a nonblank portable identity, the existing fail-closed mismatch rule remains: a different appliance cannot silently take over the resumed run.

## Regression coverage

`tests/test_v25_2_f104_overnight_portable_self_preparation.py` checks the following contracts:

- structured/bounded preparation and actionable requirements;
- fast U5/U4 before U1/U3/post-rebuild U5/U4 escalation;
- no generic drive enumeration/guessing for a new target;
- owned-process containment after timeouts;
- controller ordering (`10Y` before identity and production startup);
- diagnostic continuation versus unsafe production-startup skipping;
- required evidence/summary requirement reporting; and
- safe resume binding when identity did not exist at the start of the run.

Focused F104 plus prior overnight/portable fault-containment regressions passed before sealing. The full suite is rerun after package manifest, checksum set, and human-readable source bundle regeneration, and then rerun from a fresh extraction of the final ZIP.

## Physical-run expectation

Software regression can prove orchestration, static contracts, package closure, and simulated failure handling, but it cannot reproduce a real Windows/exFAT/USB hardware run in the build environment. The physical overnight run remains the final validation of host-specific USB timing, Windows process behavior, and actual OpenClaw/Ollama startup. F104 is designed so that a physical failure yields preserved attempt logs and an explicit prerequisite instead of a silent stall or an opaque cascade.
