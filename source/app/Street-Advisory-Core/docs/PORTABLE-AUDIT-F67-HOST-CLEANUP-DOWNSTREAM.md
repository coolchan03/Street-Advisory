# Street Advisory v25.2 F67 — Host Cleanup + Downstream Audit

F67 is a downstream hardening release built from the sealed F66 package after an explicit audit of startup, OpenClaw validation/gateway handoff, dashboard lifecycle, shutdown/sync-back, interrupted recovery, Stage 3/4/5/6, final certification, and every host-local scratch surface used by the portable launcher.

## Findings fixed

1. F66 normal shutdown deleted the F59+ local OpenClaw cache, but a failed session after possible OpenClaw mutation intentionally retained `%USERPROFILE%\SO` on the computer. F67 first writes and verifies a `failed-session` OpenClaw snapshot on the USB, then deletes the host cache. If the USB snapshot cannot be proven, F67 fails closed and retains the host cache rather than destroying the only recovery copy.
2. Portable child workers used many independent `%TEMP%` scratch locations. F67 creates one identity-bound `StreetAdvisoryPortable-<session>` TEMP/TMP sandbox, redirects portable children into it, and deletes/verifies the whole sandbox after owned runtime quiescence.
3. Hard-crash temp recovery is identity-bound. A later launch removes stale host TEMP sandboxes only when the full portable instance, host, session id, owner PID/start identity, and exact generated leaf prove ownership. Corrupt/ambiguous records are preserved.
4. The one-click launcher now keeps its probe/root/instance files in one marked `StreetAdvisory-OneClick-*` directory and removes it before handoff and on handled failures. Old marked one-click directories are scavenged only after a stale age threshold.
5. Read-only compatibility-root validation no longer creates empty `SA\i-*` directories. Empty Street compatibility roots are pruned after owned-cache recovery.
6. Restore rollback material could previously be retained under host `%TEMP%` if rollback itself failed. During portable operation, F67 puts that exceptional manual-recovery transaction under USB-authoritative Street state (`restore-recovery-transactions`) and writes `RECOVERY.json`. Ordinary transaction scratch is deleted and verified.
7. Offline failed-session OpenClaw recovery snapshot cleanup uses the long-path-safe owned-tree remover so exact OpenClaw leaves beyond classic MAX_PATH do not prevent cleanup.
8. Final portable certification now rejects residual Street host scratch: current `%USERPROFILE%\SO`, current/legacy portable cache bases, `StreetAdvisoryPortable-*`, one-click scratch, `SA-Role/Util/Mon`, evolution scratch, or knowledge-transfer scratch.

## Downstream timeout/runtime audit

The F66 bounded OpenClaw validation contract is retained unchanged: mandatory config validation is 240 seconds; portable parent supervision adds 60 seconds; NORMAL gateway startup is 240 seconds internal / 270 seconds parent with existing adaptive hard ceilings. Stage 3 and Stage 4 consume the same release-profile validation budget. Timeouts remain fail-closed.

## Safety rule

Host cleanup never takes precedence over recoverability. A host cache containing potentially changed OpenClaw state is deleted only after a verified USB recovery snapshot exists. If runtime ownership/quiescence cannot be proven or the USB recovery copy cannot be verified, SAFE-TO-REMOVE is blocked and ambiguous host evidence is retained.
