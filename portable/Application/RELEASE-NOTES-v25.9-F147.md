# Street Advisory v25.9-F147 — November 20, 2026
Maintains v25.9 portable data schemas and the P: drive-only deployment.

## Failure baseline
The F146 eight-hour exam on Nov 20 completed with 98 PASS / 3 FAIL / 10 WARN / 1 SKIP (112 stages).
- P3-05: legacy R5 replay loaded only two calibration functions; it omitted the new label/flag dependencies.
- S01-4: a bounded 240-second OpenClaw policy-validation utility stalled; the one-shot learner correctly refused to proceed under unverified policy.
- P5-01: PowerShell JSON integrity scanning exceeded its 20-minute deadline after earlier successful scans.

## F147 repairs
1. R5 test extracts the real routing and error-flag functions from current sources, instead of evaluating incomplete fragments. Existing R5 scenarios remain.
2. Transient policy-validation *timeout only* becomes a recoverable host-runtime condition; never treats schema rejection as success. The exam retains the associated one-shot work as WARN and later soaks can retry. It never promotes knowledge from a failed cycle.
3. JSON checker now uses bundled P: Python 3 stdlib and preserves the complete 16 MiB-per-file, all four data roots, wrapper, nested-array and unreadable checks. It refuses symlinks; invalid data still fails. The old checker is backed up under PortableDiagnostics.
4. New F147 focused fixture checks malformed JSON, nested arrays, wrappers, recent vs stale bounded-timeout records and invalid-runtime-policy rejection.
5. Updated comprehensive exam fingerprints the current LearningLoop and adds P1-11 F147 replay. Existing Louis/Caine, real learning, gateway, seals and recovery checks remain.

## Important limits
- Model judgment can still be wrong; deterministic arithmetic checks remain blocking where applicable.
- A temporary OpenClaw validation timeout is not a clean learning pass; it remains visible as a warning and work is preserved.
- Repeated clean but unproductive learning cycles and OpenClaw utility handle warnings are separate operational concerns, not fabricated successful knowledge commits.
- Only new live exam stage logs can certify this build; the prior F146 report cannot.
