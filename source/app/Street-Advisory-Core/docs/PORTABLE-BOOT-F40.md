# Street Advisory F40 Portable Boot Guide

## Run F40 on the current USB

1. Leave the USB's `.portable-runtime`, `PortableDiagnostics`, `StreetAdvisoryData`, `OpenClawState`, `OpenClawBackup`, and portable identity files intact.
2. Prefer a stable direct USB 3.x port. NTFS remains preferred for this Windows-only mutable appliance; exFAT is supported with additional recovery protection but has weaker filesystem journaling.
3. Extract F40 to a short local path such as `C:\StreetF40\`. Do not run from inside the ZIP.
4. Double-click `START-STREET-PORTABLE-ONECLICK.bat`.
5. Package hashes and every packaged PowerShell file are verified/parsed before U5 changes the USB.
6. U5 validates the whole operational closure and writes only byte-different files. It refuses insufficient transaction space or ambiguous cloned appliance identity before mutation.
7. U4 certifies the actual USB installation before normal startup.

## Expected behavior for the F39 D: -> E: failure

The F39 failure was a stale Street-owned OpenClaw path under `D:\Street Advisory` while the appliance was mounted at `E:\Street Advisory`. F40 keeps `openclaw.json` out of generic relocation, but during isolated config preparation it uses the proven prior-root history to migrate only supported Street-owned path fields to the current root before final containment checks.

The path guard is not weakened. An unrelated external workspace or an unsafe value still fails closed.

If an already-registered OpenClaw managed worktree still points at a proven old USB root, F40 names that condition before Gateway startup and does not edit OpenClaw's registry/database automatically.

## Readiness and waits

- LOCAL AI and INTERNET RESEARCH readiness are separate.
- Generic internet-probe failure is `UNKNOWN`; it does not incorrectly disable local AI.
- RAM/context admission remains enforced.
- Worker, validation, readiness, runtime handoff, and backup waits are bounded and/or show progress.
- Dashboard user interaction can remain open indefinitely, but the parent checks USB identity every second and allows at most three controlled restart requests.
- Known Ollama processes may be stopped; unknown process/port owners are never killed automatically.

## OpenClaw configuration format

Street's safe portable mutator requires strict JSON for a configuration it will rewrite. If bundled OpenClaw validates a file that PowerShell cannot parse as strict JSON, F40 reports the JSON5-specific boundary instead of implementing a second parser or silently removing authored comments while reserializing credentials.

## Clean shutdown and safe removal

After a normally completed dashboard session, Street stops owned writers before recovery capture. Recovery preference is:

1. OpenClaw verified full backup.
2. OpenClaw verified `--no-include-workspace` backup, recorded as degraded.
3. Street-owned offline stopped-state `OpenClawState` snapshot with per-file hashes and a durable completion marker written last.

If required recovery cannot be verified, `SAFE-TO-REMOVE` is not created. When the marker is present, still use Windows Eject/Safely Remove Hardware before unplugging.

## Physical portability acceptance

Once F40 reaches the dashboard:

1. On Computer A, perform one accepted learning event.
2. Close Street normally and require `SAFE-TO-REMOVE`.
3. Use Windows Eject and move the USB to Computer B.
4. Launch F40 directly from the portable appliance/control path and prove Computer A's learning remains.
5. Perform a genuinely new accepted learning event on Computer B.
6. Close normally, eject, and return to Computer A.
7. Prove both accepted-learning records remain using `Application\tools\TEST-STREET-PORTABLE-CONTINUITY.ps1`.

A physical A -> B -> A pass is the final evidence that host-independent state continuity works on the actual hardware; an offline build cannot simulate electrical disconnects or Windows endpoint policy.

## Host/filesystem boundary summary

OpenClaw recovery is verified before Street creates the safe-removal marker. NTFS is preferred; exFAT is supported with the stopped-state fallback above; FAT32 is not accepted for a full appliance whose model/state layout exceeds FAT32 limits. AppLocker, WDAC, Defender/antivirus, and other endpoint controls are diagnosed rather than bypassed. The enforced host context ceiling remains part of admission and prevents a weaker destination computer from silently attempting an oversized model context.
