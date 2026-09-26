# Street Advisory F101 — F100 Deep Audit Closure

## Scope

F101 is a zero-trust audit of the F100 portable diagnostic / failed-stage retest workflow. The audit reviewed the actual F100 ZIP, its F99→F100 delta, cross-file PowerShell/BAT contracts, failure-receipt lifecycle, identity/write boundaries, secret handling, timeout containment, operator text, release inventories, and the complete packaged regression suite. It intentionally does not claim native Windows/USB certification from the Linux build host.

## Release-blocking findings closed

1. **Long diagnostic timeouts were incompatible with the shared child runner.** F100 requested 1,200–7,200 second stage bounds while `Invoke-StreetPortableCommandCapture` accepted at most 900 seconds. F101 raises the shared validated bound to 14,400 seconds and regression-checks the controller/helper contract.
2. **A retest identity failure could still mirror a receipt to the currently attached USB.** F101 separates root discovery from exact appliance trust and allows USB mirroring only after package/root/instance proof and, in retest mode, successful reconciliation with the imported receipt.
3. **Resolved failures could remain active.** A successful diagnostic/retest now removes `LAST-FAILED-RECEIPT.json`; an unresolved run writes it.
4. **Failure evidence could preserve secrets.** F101 loads Street's established diagnostic redactor after package trust, applies a conservative fallback before that point, centrally redacts receipt details, and redacts captured child stdout/stderr before persistence.
5. **Retry success could be mislabeled as automatic repair.** F101 introduces `RECOVERED_ON_RETRY`; `FIXED_AUTOMATICALLY` is reserved for a stage whose explicit automatic-repair path was used.
6. **The diagnostic evidence root did not prove writability.** Candidate LOCALAPPDATA/TEMP roots now require a create/write/delete probe before selection.
7. **The retest launcher had duplicate pause ownership.** The BAT now invokes the controller with `-NoPause` and remains the sole console pause owner.
8. **Timed-out child evidence was discarded.** The shared runner now waits boundedly for asynchronous stdout/stderr completion after identity-safe cleanup and preserves completed output with the timeout marker.
9. **Timed-out child containment was not positively confirmed.** The shared runner exposes `ContainmentUnresolved`; the portable diagnostic records `UNSAFE_STOP` and marks later selected child stages `NOT_TESTED` rather than contaminating their evidence.

## TDD evidence

`tests/test_v25_2_f101_f100_deep_audit_closure.py` contains 12 focused regression checks. Each newly discovered contract was introduced red against the F100 behavior before the minimal production correction. The F101 regression is included in both the Diet high-risk gate and Super overnight recent-Windows gate.

## Preserved safety boundaries

- Package trust and exact portable appliance identity remain fail-closed before authoritative USB mutation.
- Unknown retest stage IDs remain fail-closed.
- Street never gains authority to broadly terminate unrelated Ollama/OpenClaw processes.
- F100's failed-stage retest architecture is retained; this release hardens its implementation rather than replacing it.
- Internal package identity intentionally remains `AUTO-REMEDIATED-F83-PORTABLE`.

## Native boundary

No Windows PowerShell/CMD runtime or physical removable media exists on the build host. Offline parsing, static contracts, Python regressions, checksums, source reproduction, and ZIP round-trip can be certified here; Windows-native process/USB behavior still requires the operator run.
