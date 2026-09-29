# Street Advisory F39 Startup Truth and OpenClaw Recovery Audit

## Scope

F39 is a bounded repair on top of F38. It does not redesign the USB-authoritative state model, U5 transaction recovery, model routing, Learner/Judge/Manager governance, or evidence policy. It fixes startup error truthfulness, early deterministic OpenClaw compatibility normalization, and recovery-snapshot behavior.

## Real F38 target-Windows evidence

The F38 run proved the earlier removable-media work:

- package verification passed with native PowerShell parsing of 120 files;
- the interrupted F37 U5 transaction rolled back successfully;
- U5 validated 151 control files and changed only 6;
- U4 passed 13/13;
- ownership-safe host preparation passed;
- D: -> E: relocation completed for Street and OpenClaw state;
- bundled executable probes passed;
- the destination host passed the 50K context admission tier.

The run then printed `Portable startup: preparing isolated OpenClaw configuration...` and entered cleanup. Cleanup attempted `New-StreetPortableOpenClawRecoverySnapshot` with reason `clean-shutdown`, even though startup had not reached the dashboard. OpenClaw rejected the historical `openclaw.json` for backup/workspace discovery. The cleanup throw replaced the primary startup exception, so the operator saw only the secondary recovery-snapshot failure.

## Root cause

F38 had two coupled logic defects:

1. `clean-shutdown` snapshot creation was gated only on service-cleanup state, not on successful completion of the portable dashboard/session.
2. the inner startup catch rethrew the causal exception, but the `finally` block could throw a cleanup exception. In PowerShell/.NET exception flow, a new throw from `finally` replaces the exception already in flight.

A third hardening opportunity was also present: deterministic legacy OpenClaw schema normalization existed in the later policy worker, but the isolated candidate was already being touched for path/gateway/channel/model mutation before that canonicalization boundary.

## F39 repair

### Primary exception cannot be masked

The launcher records the primary startup exception object before cleanup. Cleanup still reports every secondary failure, but when a primary exception is already in flight it emits cleanup problems as warnings and does not throw over the causal exception. The outer diagnostic therefore records the actual failing startup phase and message.

### Clean-shutdown means clean shutdown

A dedicated `portableSessionCompletedNormally` flag becomes true only after the dashboard exits successfully. The rotating OpenClaw snapshot marked `clean-shutdown` is attempted only when that flag is true. A pre-dashboard or failed session retains prior verified recovery snapshots and still performs USB/session cleanup where safe.

### Earlier deterministic legacy normalization

Immediately after reading the USB OpenClaw config into the isolated in-memory candidate, F39 runs the existing deterministic `Repair-StreetOpenClawLegacySchemaShapes -RemoveInvalidOptionalSelectors` boundary before path rebasing and gateway/channel/model mutation. Ambiguous/security-sensitive shapes remain fail-closed, and the exact bundled OpenClaw validator is still authoritative before commit/Gateway launch.

### Verified no-workspace backup fallback

For a genuinely clean shutdown, the primary rotating recovery snapshot still uses OpenClaw `backup create --verify --json`. If that full backup fails, F39 retries once with OpenClaw's documented `--no-include-workspace` mode. A successful fallback is metadata schema 2 with `backupMode=openclaw-no-workspace`, `workspaceIncluded=false`, and the original full-backup failure recorded in `primaryFailure`. It is not mislabeled as a full recovery archive.

If both verified OpenClaw backup attempts fail during a normal clean shutdown, the existing strict recovery gate still prevents a false `SAFE-TO-REMOVE` marker.

## Existing protections retained

- F38 delta-only U5, durable verified same-volume writes, portableInstanceId-bound journal, legacy F37 journal recovery, and one bounded same-appliance retry.
- F37 native Windows PowerShell parser gate before U5.
- F36 ownership-aware Ollama cleanup, named executable probes, RAM/context admission, NTFS preference/exFAT warning/FAT32 rejection, and LOCAL AI vs INTERNET RESEARCH readiness.
- F35 USB-authoritative mutable state, relocation, package/control closure, and truthful startup-phase diagnostics.
- Three-deep rotating OpenClaw recovery ring and immutable baseline backup.
- D: -> E: relocation formatter regression fix.
- Computer A -> Computer B -> Computer A accepted-learning continuity tooling.

## Audit boundary

This Linux build environment can re-run the full Python/static/package suite and inspect PowerShell structurally, but it cannot execute Windows PowerShell 5.1/OpenClaw/Ollama against the operator's USB. The F39 one-click verifier will again use Windows PowerShell's native parser before U5. The next target-Windows run is expected to reveal the actual primary OpenClaw startup error if any remains; that error can no longer be hidden by recovery cleanup.
