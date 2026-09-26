# Street Advisory F38 Portable Boot and Recovery Guide

## Recovering the current interrupted F37 USB

1. Leave the USB's `.portable-runtime` repair journal/backups intact.
2. Reconnect the same USB directly to a stable Windows USB port and let Windows finish mounting/unlocking it.
3. Extract F38 to a short local path such as `C:\StreetF38\`.
4. Run `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F38 package, not from inside the ZIP.
5. F38 verifies its own package and natively parses all packaged PowerShell before any USB write.
6. It proves the USB identity and captures `portableInstanceId`.
7. U5 sees the interrupted F37 journal, relocates its recovery backup if the drive letter changed, restores the prior verified control layer, and verifies the restored inventory before beginning F38's delta.
8. U5 validates the full control closure but writes only changed bytes.
9. U4 certifies the installed USB, then Street proceeds through host preparation and startup.

Do not manually delete the F37 journal/backups unless a later diagnostic explicitly says they are unrecoverable; they are the evidence F38 uses to restore the interrupted transaction.

## If the USB disappears again during U5

F38 waits a bounded period for the same portable instance to remount. If it returns, U5 discards pre-mutation staging or rolls back a begun mutation, then returns a special recovery code. The one-click launcher re-resolves the new drive letter and retries once.

If the drive vanishes a second time, F38 stops. Repeated media disappearance is treated as unstable hardware/power rather than something software should brute-force with repeated writes.

## Expected startup order

1. F38 package hash/manifest/reparse-point verification.
2. Native Windows PowerShell parse of every packaged `.ps1`.
3. Portable root + instance identity proof.
4. Interrupted-U5 recovery if present.
5. Delta-only U5 install/attestation.
6. U4 portable certification.
7. Ownership-safe Ollama/port preparation.
8. USB launcher host readiness, RAM/context gate, relocation, executable probes, local AI/OpenClaw/dashboard.


## Readiness and host policy retained from F36/F37

- `LOCAL AI READY` and `INTERNET RESEARCH READY` are reported independently.
- NTFS is preferred; exFAT is permitted with a durability warning; FAT32 is not accepted for full mutable portable mode.
- Host RAM/context ceilings remain enforced.
- AppLocker/WDAC/SmartScreen/Defender/antivirus restrictions are surfaced by named executable probes; F38 does not bypass them.
- OpenClaw recovery snapshots remain separate from the immutable baseline backup.
- `SAFE-TO-REMOVE` is written only after the existing clean-shutdown/recovery sequence completes.

## After reaching the dashboard

Run a normal clean shutdown and wait for `PortableDiagnostics\SAFE-TO-REMOVE.txt` before Windows Eject. Then continue the physical Computer A -> Computer B -> Computer A acceptance sequence documented by `TEST-STREET-PORTABLE-CONTINUITY.ps1`.

## Storage recommendation

The F38 software changes reduce small-file write amplification, but a portable AI with OpenClaw and persistent learning remains a write-heavy workload. NTFS on a high-endurance USB 3.x SSD or quality flash device is preferred. Avoid flaky hubs and connectors.
