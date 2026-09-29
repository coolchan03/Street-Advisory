# Street Advisory F80 Diet Comprehensive Certification Audit

## Purpose

F80 adds a budgeted approximately three-hour certification path intended for iterative Windows/USB diagnosis. It is not a shortened copy of the historical overnight runner. Its primary design rule is production-path equivalence for critical startup behavior: representative component tests may supplement the real path, but they may not substitute for it.

The change is motivated by a physical Windows failure in F79 where normal portable startup reached the real OpenClaw runtime-policy validation path and `openclaw config validate` exceeded its bounded 240-second timeout. Earlier overnight Stage 4 certification reconstructed the core boot path and assumed that mandatory policy validation had already succeeded; therefore it could pass without exercising the exact production sequence that later failed.

## New operator entry point

Root launcher:

`RUN-STREET-DIET-COMPREHENSIVE.bat`

Core controller:

`app\Street-Advisory-Core\RUN-STREET-DIET-COMPREHENSIVE.ps1`

Defaults:

- `-Hours 3`
- `-Mode Both`
- accepted modes: `Regular`, `Portable`, `Both`
- accepted time budget: 1.5 through 4.5 hours
- approximately 12 minutes are reserved for final readiness/source/package rechecks

The controller is deadline-driven. It does not sleep simply to consume three hours. Mandatory evidence runs first; optional expensive evidence starts only if enough wall-clock budget remains.

## Exact portable production-path certification

`tools\START-STREET-PORTABLE.ps1` now accepts `-CertificationMode`.

This switch does not create a second startup implementation. It follows the normal production path through:

1. portable identity and host-readiness protections;
2. private portable Ollama preparation and generation proof;
3. managed context preparation;
4. `INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1`;
5. transactional validated-config commit;
6. real OpenClaw Gateway startup/readiness;
7. runtime handoff and web canary;
8. one real Street agent turn requiring `STREET_PORTABLE_CERT_OK`;
9. the existing normal cleanup/safe-removal path.

Certification mode skips only the interactive dashboard launch. Normal startup is unchanged unless `-CertificationMode` is explicitly supplied.

The diet controller additionally requires the USB startup diagnostic to prove both `status=PASS` and `certificationMode=true`. Exit code zero alone is insufficient evidence. The optional repeat startup, when budget permits, uses the same evidence requirement.

## Mandatory high-value funnel

The Both-mode mandatory path includes:

- D00 sealed package verification;
- D01 PowerShell/source gate;
- D09 portable root/media identity;
- D10 current portable control-layer repair/handoff preparation;
- D11 U4 portable certification;
- D12 host/process preflight;
- D13 exact USB handoff attestation;
- D14 exact production portable startup in certification mode;
- D15 quick portable follow-up/cleanup evidence;
- D20 broad static self-test;
- D21 curated high-risk Python regressions covering recent portability/runtime releases;
- D22 evolution/resume certification;
- D30 fresh live Street/Louis/Caine/web/PDF self-test;
- D40 reliability/chaos certification;
- D90 final runtime readiness;
- D91 final source gate;
- D92 final sealed-package verification.

## Budgeted optional evidence

When sufficient time remains, the controller can additionally run:

- complete packaged Python regressions;
- runtime hardening;
- managed WebOnly end-to-end certification;
- OpenClaw live chat;
- long-context certification;
- a second exact production portable startup to prove repeatability and cleanup.

An omitted optional stage is recorded as `NOT_RUN_TIME_BUDGET`; it is not silently treated as a pass.

## Admission and process safety

The diet exam refuses to begin if Street already has a legitimate workflow owner or active inference/model topology. It reports workflow PID/mode/start evidence or inference slot/runner evidence instead of killing active work.

Every child PowerShell is launched with `-NonInteractive`, separate stdout/stderr logs, a bounded stage deadline, and Street Job Object containment. If launch/containment setup fails after a child was created, the controller explicitly stops that child before returning failure. Timeout cleanup uses Street's identity-aware owned-process tree cleanup with a direct process kill only as a fallback.

## Diagnostics

Each run writes under the local Street certification area:

- `RUN.log`
- per-stage `stdout.log` and `stderr.log`
- `SUMMARY.json`
- `SUMMARY.txt`
- `FAILURES.txt`
- `LATEST.txt`
- support ZIP when `Compress-Archive` is available

The portable production-start stage also surfaces the USB startup diagnostic. This is intended to distinguish a genuine OpenClaw validation rejection from a timeout, Gateway/readiness failure, canary failure, or cleanup failure.

## External boundaries

The diet exam intentionally does not claim to certify:

- a real Computer A -> Computer B -> Computer A physical continuity transfer;
- destructive physical power-loss/reboot recovery.

Those remain `NOT_TESTED_EXTERNAL` until actually performed.

## Build-host limitation

The F80 build/audit environment does not contain Windows PowerShell 5.1 or `pwsh`. Therefore the build host cannot execute the real Windows PowerShell parser, removable-media APIs, bundled Ollama/OpenClaw binaries, Defender/AppLocker behavior, or the physical USB controller. Offline contracts and regression tests verify source structure and downstream invariants; the first real F80 Windows diet run is the native integration authority.

## Audit conclusion

The F80 diet architecture closes the specific production-path-equivalence gap that allowed the F79 policy-validator timeout to escape earlier overnight certification. It favors one exact production startup proof plus broad high-value regular tests over repeated approximations of startup. The exam is intended to produce a compact, actionable failure inventory within roughly three hours so subsequent repairs can be based on native Windows evidence rather than another full overnight cycle.
