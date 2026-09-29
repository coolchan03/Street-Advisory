# F27 Portable Boot Audit and Recovery Guide

## Scope

F27 keeps the v25.1 Learner/Judge/Manager core frozen. The change is limited to Windows portable startup, isolated OpenClaw config repair/validation, worker supervision, mutable-state cleanup/recovery, release controls, and regression coverage.

## Root causes proven from F24-F26 target-host evidence

1. F24 reached private Ollama readiness, then encountered a non-array `agents.defaults.modelPolicy.allow`. The launcher continued far enough to spend the Gateway deadline even though model work was blocked.
2. F25 proved the same field could be a `PSCustomObject`/legacy map, not only a scalar or array.
3. F26 moved past that boundary and exposed a second schema assumption: `models.providers.ollama.models` could also be a non-array legacy object shape.
4. Source audit found an independent deterministic timeout defect: `Test-StreetOpenClawCandidateConfig` has `[ValidateRange(30,300)]`, while F26 invoked it with `-TimeoutSeconds 10` and killed the entire policy worker after 15 seconds. Even a fully repaired catalog could not satisfy that contract.
5. The F26 launcher always attempted full mutable-state commit in `finally` when cleanup succeeded. After a pre-dashboard startup failure, this could copy/rebase large Street/OpenClaw trees with no console progress. On the supplied F26 run the session was `RECOVERED PRIOR SESSION`, making that silent preservation copy a direct explanation for the reported frozen-looking console.

## F27 design invariants

- Only the isolated portable candidate receives compatibility migration.
- Deterministic legacy restrictions/catalog entries are preserved.
- Ambiguous portable-only model catalog/allowlist state may narrow to the required Street model; it never broadens model access.
- Outside explicit portable repair scope, ambiguous migration fails closed.
- The bundled OpenClaw validator remains authoritative before Gateway start.
- A parent deadline must always exceed the deadline given to the child operation it supervises.
- Every long child stage must expose PID, current phase, liveness/progress, elapsed time, and a hard deadline.
- A fresh failed startup must not rewrite the USB master just because a local scratch copy exists.
- A recovered prior session must not be discarded because it may contain operator work; preservation must be visible.
- Cleanup only stops processes Street can prove it owns.

## F27 supervision deadlines

| Stage | Child/operation deadline | Parent deadline | Progress evidence |
|---|---:|---:|---|
| Private Ollama readiness | loopback polls | 45 s | console readiness heartbeat |
| Managed agent context | worker internal work | 20 s | `context-sync-progress.json` + PID/phase |
| OpenClaw candidate validation | 30 s | 45 s | `policy-sync-progress.json` + normalize/validate phases |
| Private Gateway controller | 120 s controller | 125 s | `gateway-start-progress.json` + PID/phase/health |
| Loopback handoff | 3 s per endpoint | bounded | direct probe error |
| Dashboard first menu | child startup | 30 s | ready-file handshake |

## Target-host pass criteria

A target laptop passes F27 portable boot only when all of the following occur in one run:

1. F27 package verification PASS.
2. U5 controlled launch repair PASS.
3. U4 certification PASS with zero failures.
4. Required ports clear.
5. USB/local write preflight PASS.
6. Private Ollama becomes ready with `deepseek:latest`.
7. Managed context completes or is explicitly deferred by its bounded policy without blocking safe startup.
8. OpenClaw runtime policy candidate normalizes and validates successfully within the F27 30/45-second contract.
9. Private Gateway starts and loopback handoff passes.
10. Dashboard first-menu handoff is confirmed within 30 seconds.
11. Normal exit stops only owned services.
12. Mutable state commits visibly and cleanly to USB, or a fresh pre-dashboard failed run explicitly reports that scratch was discarded without rewriting USB.
13. `portable-startup\LATEST.json` ends PASS for a clean session or FAIL with a concrete phase/error for a failed session. No indefinite silent wait is acceptable.

## Native limitation of this offline audit

The release workspace used for F27 does not provide Windows PowerShell 5.1 and cannot attach the physical USB. Python/static/source/package tests can prove regression contracts and package integrity, but they cannot certify Windows process ownership, OpenClaw CLI execution, actual Ollama model loading, USB controller behavior, antivirus policy, or the final dashboard handshake. Those remain explicit target-host gates rather than being represented as offline PASS results.
