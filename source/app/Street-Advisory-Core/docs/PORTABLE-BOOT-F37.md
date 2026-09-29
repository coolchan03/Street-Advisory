# Street Advisory F37 Portable Boot and Acceptance Guide

## Normal upgrade/start

1. Extract `Street-Advisory-Windows-v25.1-FINAL-CANDIDATE-F37-PORTABLE.zip` to a short normal Windows path such as `C:\StreetF37\`.
2. Connect the existing Street USB and let Windows finish mounting/unlocking it.
3. Double-click `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F37 package.
4. The launcher verifies the F37 manifest/checksums and rejects unexpected/reparse-point payloads before writing.
5. Windows PowerShell natively parses every packaged `.ps1`; `PACKAGE_POWERSHELL_PARSE_ERROR` stops immediately before U5 if any syntax error exists.
6. The launcher proves the intended USB identity, runs U5, runs U4, clears only recognized Ollama conflicts, checks ports, and launches the USB copy.
7. The USB launcher repeats ownership-safe host preparation, checks host readiness, probes each bundled executable, enforces the host context ceiling, performs any D: -> E: (or other drive-letter) relocation, then starts Ollama/OpenClaw/dashboard.

Do not launch the batch file from inside a ZIP viewer.

If the USB currently contains F36 and failed at `PortableRecovery.ps1`, do not direct-launch that F36 USB again first. Run the extracted F37 `START-STREET-PORTABLE-ONECLICK.bat`; trusted F37 U5 repairs the control layer before F37 startup.

## Expected readiness display

F37 deliberately separates:

- `LOCAL AI READY` - local portable runtime/model/gateway prerequisites are healthy.
- `INTERNET RESEARCH READY` - bounded generic HTTPS access is currently available for web-dependent work.

`LOCAL AI READY` with `INTERNET RESEARCH` unavailable is a valid offline/local state. Web research will stop with `INTERNET_RESEARCH_NOT_READY`; local chat/learning paths that do not require the internet remain available.

Startup detail is written under `PortableDiagnostics\startup\`, including `LATEST.txt`, `HOST-READINESS-LATEST.json`, and `EXECUTABLE-READINESS-LATEST.json` when executable probes complete.

## Host compatibility rules

- RAM: full Windows portable mode requires at least 8 GiB detected physical RAM. Windows tries bounded CIM first and the built-in .NET `Microsoft.VisualBasic.Devices.ComputerInfo` fallback before declaring RAM unknown.
- Context: 8-<12 GiB => 16K ceiling; 12-<15.5 GiB => 32K ceiling; detected >=15.5 GiB (nominal 16-GB-class) => 50K ceiling.
- Filesystem: NTFS preferred; exFAT allowed with a durability warning; FAT32 is not accepted for full mutable portable operation.
- Security: Street does not bypass AppLocker, WDAC, SmartScreen, Defender, antivirus, BitLocker, or corporate removable-media controls.
- Paths: keep the USB root shallow and extract upgrades near the filesystem root rather than under deeply nested OneDrive/Downloads trees.
- Storage: high-endurance USB flash or, preferably, a USB 3.x external SSD is better than a low-endurance thumb drive for frequent small OpenClaw/learning writes.

## Clean shutdown

Exit Street normally. F37 stops its owned gateway/model processes, creates and verifies the rotating OpenClaw recovery snapshot, cleans per-launch runtime state, clears the active-session marker, then writes:

`PortableDiagnostics\SAFE-TO-REMOVE.txt`

Only after that marker appears should Windows Eject be used. The marker is advisory evidence of Street's clean shutdown; it cannot guarantee that Windows or a third-party process has no open handle.

## OpenClaw recovery

The original verified export backup remains at the root of `OpenClawBackup`. F37 adds a separate verified three-snapshot ring under:

`OpenClawBackup\Recovery\`

A new snapshot is verified before promotion and before pruning the oldest recovery member. Model and runtime payloads are never included in this ring.

If startup reports that the prior active-session marker remains, treat the previous shutdown/removal as interrupted. Keep the USB connected and let startup verification/recovery diagnostics complete rather than deleting recovery evidence manually.

## Physical Computer A -> Computer B -> Computer A proof

This is the final portability acceptance sequence; the offline build cannot substitute for it.

### Computer A

1. Reach the dashboard with F37.
2. Complete one learning event that is accepted into governed learning.
3. Run from the USB Application tools folder:
   `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\TEST-STREET-PORTABLE-CONTINUITY.ps1 -Action Record -HostLabel Computer-A`
4. Exit Street normally, wait for SAFE-TO-REMOVE, then use Windows Eject.

### Computer B

1. Connect/unlock the same USB and launch Street directly from the USB (the F37 USB launcher now performs safe host preparation itself).
2. Verify continuity:
   `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\TEST-STREET-PORTABLE-CONTINUITY.ps1 -Action Verify`
3. Prove the Computer A learning is visible in Street.
4. Complete a second accepted learning event.
5. Record again with `-Action Record -HostLabel Computer-B`.
6. Exit normally, wait for SAFE-TO-REMOVE, then Eject.

### Return to Computer A

1. Launch F37 from the same USB.
2. Run `TEST-STREET-PORTABLE-CONTINUITY.ps1 -Action Verify`.
3. Verify Street can retrieve/use both accepted-learning results.
4. Save the continuity output and `PortableDiagnostics\startup` logs as the physical certification evidence.

A PASS here proves the accepted-work files referenced by the continuity chain survived the moves unchanged; the ledger does not duplicate or replace Street knowledge.
