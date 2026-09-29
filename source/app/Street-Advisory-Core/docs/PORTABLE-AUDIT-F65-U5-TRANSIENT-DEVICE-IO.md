# Street Advisory F65 - U5 Transient Removable-Device I/O Recovery Audit

## Physical F64 evidence

The Windows F64 one-click run passed package verification and portable identity resolution, then entered U5. During the read-only 175-file operational-control validation pass, `Get-FileHash` failed while reading `Application/agent-guides/CAINE-MANAGER-REVIEW.md` with Windows reporting `A device which does not exist was specified.` The one-click launcher subsequently reported that the portable drive was not mounted.

No U5 repair backup/journal or control-file mutation had started at the failure point.

## F65 remediation

1. The one-click launcher passes the already-proven `portableInstanceId` into U5 as `-ExpectedPortableInstanceId`.
2. U5 verifies the mounted manifest still reports that exact identity before any repair transaction can begin.
3. The entire read-only inventory/control validation and transaction-capacity preflight is protected by a bounded three-attempt read retry.
4. Only recognized transient removable-device I/O failures are retried while the exact portable identity remains live.
5. If the exact identity disappears, U5 waits for that same `portableInstanceId` to remount for the existing bounded recovery window, then exits with code 85.
6. The one-click launcher re-resolves the exact instance at its current drive letter and retries U5 exactly once.
7. A second disappearance fails closed; Street never loops indefinitely against unstable removable media.
8. Existing backup-phase and post-mutation journal/rollback recovery remain unchanged and exact-instance-bound.
9. Interrupted-repair recovery now receives the expected instance identity when one-click supplied it.
10. Deterministic identity mismatch is never treated as a transient I/O failure.

## Safety properties

- Pre-mutation device loss cannot cause a write against a stale drive letter.
- A different USB receiving the prior drive letter cannot satisfy recovery.
- More than one mounted root exposing the same instance identity remains an ambiguity failure.
- Hash mismatch/corruption remains a deterministic failure rather than being hidden by retry.
- The retry is bounded: up to three read-only validation attempts inside one U5 process, one one-click U5 restart after exact-instance reacquisition, then fail closed.
- Existing U5 transaction rollback remains authoritative after mutation begins.

## Verification status

F65 regression coverage includes the observed Windows error string, expected-instance binding, pre-mutation bounded retry, exact-instance reacquisition, code-85 handoff, deterministic identity-mismatch refusal, and preservation of the existing post-mutation rollback path.

Native Windows/USB certification remains an operator hardware gate.
