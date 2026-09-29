# Street Advisory F129 - Host Removal Wipe Guardian

## Purpose

F129 closes the one host-residue gap that survived the F114 per-run work-session design:
a drive that is **physically removed before a clean shutdown** left this appliance's
disposable OpenClaw session and host TEMP scratch in `%LOCALAPPDATA%\StreetAdvisoryAI\work`
until Street was next launched **on that same computer**. On a borrowed or public PC that
next launch may never happen, so the residue could persist indefinitely.

F129 adds a resident guardian that removes that residue within seconds of removal, using
the existing ownership-gated scavengers. It changes no storage or agent architecture and
adds no new deletion logic.

## What "wipe" means here

The guardian removes **only this appliance's own disposable host residue**:

- `%LOCALAPPDATA%\StreetAdvisoryAI\work\O\s-xxxxxxxx` - per-run disposable OpenClaw sessions.
- `%LOCALAPPDATA%\StreetAdvisoryAI\work\T\t-xxxxxxxx` - per-run host TEMP scratch.
- Legacy `%TEMP%\StreetAdvisoryPortable-*` host temp sessions from earlier builds.

Every deletion is performed by the shipped, already-audited helpers
(`Remove-StreetPortableAbandonedEphemeralOpenClawSessions`,
`Remove-StreetPortableAbandonedShortHostTempSessions`,
`Remove-StreetPortableAbandonedHostTempSessions`), so all existing safety invariants
still hold: each leaf is deleted only when its `owner.json` proves **this**
`portableInstanceId` and the owning process is provably gone; every recursive delete is
path-contained and reparse-guarded; and ambiguous, ownerless-non-empty, or other-owner
content is preserved. The durable `StreetAdvisoryData` intelligence store on the USB is
never touched, and no user directory is ever claimed.

## Mechanism

1. **Load functions into host RAM.** `START-STREET-PORTABLE.ps1` spawns
   `Application/lib/WATCH-STREET-HOST-REMOVAL.ps1` as a hidden host process right after the
   disposable OpenClaw session and host TEMP sandbox are created. The guardian dot-sources
   the same ordered library closure the launcher uses (through
   `PortableEphemeralOpenClaw.ps1`). Because a program cannot execute from a drive that has
   already been removed, all logic it needs is resident in host memory before removal.
2. **Watch the identity sentinel.** After startup the guardian touches the USB only to read
   `portable-runtime.json`. The read failing, or its `portableInstanceId` changing, is the
   removal signal.
3. **Classify removal vs. clean exit.** Removal is checked *before* launcher liveness, so a
   yank is always treated as removal. If instead the launcher process simply exits with the
   drive still present (normal shutdown, or a crash whose own cleanup ran), the guardian
   performs one safe ownership-gated scavenge pass and stands down.
4. **Wipe on removal.** On confirmed removal the guardian re-runs the scavengers until this
   appliance's owned residue is gone, bounded by a deadline that only exists to wait out
   child file handles closing after the drive left.

The launcher edit is a single guarded spawn; it is skipped in `-CertificationMode` so it
cannot perturb Stage-99 tracked-child quiescence checks, and any spawn failure is non-fatal.

## Guarantee and honest limitation

- **Guaranteed:** on a clean shutdown the existing cleanup removes the residue and writes
  `SAFE-TO-REMOVE.txt`; on the *next* launch on a host the scavenge removes any prior
  provably-owned residue. These backstops are unchanged.
- **Added by F129:** if the drive is pulled while Street is running and the host stays
  powered on, the resident guardian removes this appliance's host residue within seconds.
- **Cannot be guaranteed (physics):** if the host is powered off at the same instant as
  removal, or the guardian process is force-killed, the residue is not removed until the
  next launch on that host. No design can run cleanup code from a drive that is already
  gone; the next-launch scavenge is the deterministic backstop for that case.

## Certification

This build was authored where Windows PowerShell 5.1 and the physical exFAT appliance are
not available, so it must be certified on the real appliance:

1. Re-run the release export / inventory so `WATCH-STREET-HOST-REMOVAL.ps1`, the new Stage 7
   test, and the modified launcher are attested in `PACKAGE-MANIFEST.json` and
   `SHA256SUMS.txt` (the verifier rejects unlisted files).
2. `TEST-STREET-STAGE7-HOST-REMOVAL-WIPE.bat` - proves owned residue is wiped and unproven
   content is preserved (self-contained; uses a throwaway `LOCALAPPDATA` sandbox).
3. `RUN-STREET-QUICK-CERTIFICATION.bat` - proves the launcher still starts, reaches the
   dashboard first menu, and exits cleanly with the guardian resident.
4. A physical pull test: start Street, remove the drive mid-session, and confirm
   `%LOCALAPPDATA%\StreetAdvisoryAI\work\O` and `...\work\T` no longer contain this
   appliance's leaves a few seconds later.

Control identity: `v25.9-F129`.
