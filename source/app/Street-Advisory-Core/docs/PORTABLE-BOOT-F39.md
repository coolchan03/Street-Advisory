# Street Advisory F39 Portable Boot Guide

## Run F39 on the current USB

1. Leave the existing USB state, `.portable-runtime`, `PortableDiagnostics`, Street knowledge, and OpenClaw state intact.
2. Use a stable direct Windows USB port and let the drive finish mounting/unlocking.
3. Extract F39 to a short local path such as `C:\StreetF39\`.
4. Run `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F39 folder, not from inside the ZIP.
5. F39 verifies its package and natively parses every packaged `.ps1` before any USB write.
6. U5 validates the full control closure and writes only byte-different F39 files.
7. U4 certifies the USB, then host preparation/startup proceeds.

## Expected startup behavior after the F38 failure

F39 preserves the same host/relocation work already proven by F38. During `openclaw-config`, deterministic legacy schema cleanup now runs on the isolated candidate before path/gateway/channel/model mutation.

If OpenClaw preparation still finds a real unsupported/unsafe historical configuration, F39 stops with the **original openclaw-config/runtime-policy error**. Cleanup may print a secondary warning, but it cannot replace the primary exception. This is intentional fail-closed behavior and gives an actionable diagnostic instead of another misleading cleanup failure.

A failed startup does **not** create a snapshot labeled `clean-shutdown`. Prior verified snapshots remain in `OpenClawBackup\Recovery`.

## Clean shutdown recovery behavior

After a successful dashboard session closes normally, F39 stops owned services and then creates a verified rotating OpenClaw recovery snapshot. Full backup is preferred. If OpenClaw refuses full backup because it cannot discover custom workspaces, F39 retries with `--no-include-workspace` and records that archive as degraded (`workspaceIncluded=false`).

`SAFE-TO-REMOVE` remains a strict clean-shutdown marker. If both verified snapshot modes fail on an otherwise normal session, F39 does not claim safe removal completion.

## Existing portability guidance

- NTFS remains preferred for this Windows-only mutable appliance; exFAT is supported with a durability warning.
- Keep using a high-endurance USB 3.x SSD/quality flash device and avoid flaky hubs/connectors.
- `LOCAL AI READY` and `INTERNET RESEARCH READY` remain independent.
- The RAM/context ceiling remains enforced.
- AppLocker/WDAC/SmartScreen/Defender/AV restrictions are diagnosed, never bypassed.
- Use Windows Eject/Safely Remove after a clean session and before unplugging.
- Continue the physical Computer A -> Computer B -> Computer A continuity test once F39 reaches the dashboard and completes a learning event, using `Application\tools\TEST-STREET-PORTABLE-CONTINUITY.ps1` (installed from `tools/TEST-STREET-PORTABLE-CONTINUITY.ps1`) to record/verify the accepted-learning continuity ledger.
