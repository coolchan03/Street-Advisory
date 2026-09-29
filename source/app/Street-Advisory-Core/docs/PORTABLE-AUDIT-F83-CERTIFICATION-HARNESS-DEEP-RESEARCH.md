# Street Advisory F83 Certification Harness Deep-Research Closure

## Scope

F83 applies the deep audit to both `RUN-STREET-DIET-COMPREHENSIVE.ps1` and `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1`, including their BAT launchers, portable production-startup proof, soak logic, support-bundle handling, handoff requirements, and failure semantics.

## Native-Windows defects closed

The September 19 F82 Diet run correctly refused admission while a legitimate `Unattended-WebOnly` workflow owner remained active. The secondary D98 failure was a harness defect: the support helper tried to archive the live run directory, including its own open `stages\D98-SUPPORT-BUNDLE\stderr.log`. F83 creates the Diet archive entry-by-entry, excludes the D98 stage directory, opens readable evidence with explicit file sharing, records skipped diagnostic files, and atomically promotes only a completed temporary ZIP. Support packaging never replaces the primary certification result.

Admission refusal is now explicitly `BLOCKED` with controller exit code 4 instead of being reported as a controller crash. An optional Diet stage may be omitted for time, but once an optional stage actually executes, `FAIL` or `TIMEOUT` prevents overall PASS.

## Super Comprehensive corrections

Super admission now occurs before portable-root resolution or identity access. Bootstrap/source-validation/library initialization is protected by an outer emergency receipt boundary, and the core BAT owns the visible console/pause while the PowerShell controller remains unattended.

The exact production-startup helper also streams child output live while retaining only a bounded eight-line diagnostic tail, so a verbose child cannot grow the certification controller's in-memory transcript without bound.

Portable certification now has two mandatory and intentionally different stages:

- `10A-PORTABLE-PRODUCTION-STARTUP`: verifies current USB control bytes, host readiness and handoff, then executes the actual USB `START-STREET-PORTABLE.ps1 -CertificationMode` and requires trusted `PortableDiagnostics\startup\LATEST.json` evidence with `certificationMode=true` and `status=PASS`.
- `10P-PORTABLE-INITIAL`: retains the broader component, recovery and known-failure catalog. It is not accepted as a substitute for the production startup state machine.

Regular and Portable soak prerequisites are independent. Failure of one lane no longer suppresses useful soak evidence from the other lane, while final certification still fails whenever required evidence is failed or missing.

The Super support ZIP uses .NET compression on its already-static staging directory, with an input-size bound and temporary-file promotion. It does not require the optional `Microsoft.PowerShell.Archive` module.

## Preserved safety contracts

- A live workflow/inference owner is never killed automatically by certification.
- Exact PID/process ownership, bounded cleanup, fail-closed coordination parsing, atomic status/progress writes, and package immutability remain in force.
- Coverage distinguishes exercised failure from clean coverage.
- OpenClaw validation timeout remains distinct from genuine validator rejection in the production portable startup path.
- External second-host USB continuity, destructive power-loss/reboot recovery, and real Raspberry Pi write/recall remain `NOT_TESTED_EXTERNAL` until physically performed.

## Verification boundary

Offline package/regression verification cannot replace native Windows PowerShell 5.1, Windows Job Object/file-lock behavior, Defender/AV timing, removable-media behavior, real Ollama/OpenClaw, or a physical USB appliance. A native Windows rerun remains required after the sealed F83 package is produced.

## Final offline verification target

The deterministic F83 release seal is required to reproduce all of the following on the exact shipped bytes before packaging:

- deep-research certification-harness contract: **11/11 PASS**;
- focused Diet/Super/portable lineage: **182/182 PASS**;
- complete packaged `test_*.py` module inventory: **1,763/1,763 PASS**;
- historical standalone regression programs: **10/10 PASS**, with the final historical aggregate ending **PASS=101 FAIL=0**;
- package payload inventory: **534** core payload files;
- human-readable source index: **553** other shipped files;
- shipped file total including the source bundle: **554** files;
- offline source inventory: **152 PowerShell**, **224 Python**, **25 JSON**, and **26 BAT** files.

These counts describe offline/package evidence only. Native Windows PowerShell 5.1 and physical USB execution remain the authoritative next gate.
