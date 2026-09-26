# Street Advisory F58 - OpenClaw Deep-Path Headroom Repair

Revision: `AUTO-REMEDIATED-F58-PORTABLE`

## Field failure reproduced

The real F57 Windows/USB run passed package verification, exact portable identity, U5 repair, U4 certification, process/port checks, removable-media preflight, and the F57 PSDrive repair. OpenClaw local-cache staging then progressed past 1,700 copied files and failed closed on this existing Caine archive artifact:

`agents\caine\session-sqlite-import-archive\agent_caine_dashboard-chat-05f90bcb262c47e78824b6cf4acb069c.af0fcac1-844d-4e79-9ff3-dd1ec99fac3d.jsonl.imported-1788637980629`

Under the F57 host cache root reported by Windows, its full destination path was 255 characters. Street's 248-character atomic path guard correctly rejected it.

## Root cause

F56 compacted the OpenClaw session leaf and working-state leaf, but the host-local root still consumed the full 32-hex portable instance id under `%LOCALAPPDATA%`. That was sufficient for the earlier 265-character migration artifact but left too little headroom for a different historical archive filename.

This is a Street-owned staging-prefix problem, not a reason to weaken the path guard or rename OpenClaw's data.

## F58 remediation

1. `Get-StreetPortableLocalSessionBase` now prefers the writable user profile and creates `SA\i-<8-hex-token>` rather than `AppData\Local\SA\<32-hex-instance-id>`.
2. The 8-hex token is only a path-compaction token. Full `portableInstanceId` and full session identity remain authoritative in USB coordination state and OpenClaw owner records.
3. `Get-StreetPortableF57LocalSessionBase` preserves recovery compatibility with interrupted F12-F57 AppData-local sessions.
4. `Assert-StreetPortableLocalSessionPath` accepts only the current F58 root, the exact F57-compatible root, or the older historical root.
5. `Remove-StreetPortableAbandonedOpenClawCaches` scans all three roots but requires the bounded owner record to match the full portable instance id, full session id, and current host before deletion.
6. `Assert-StreetPortableOpenClawCacheCopyPathBudget` scans the source tree before payload copying and validates both each destination file and the fixed atomic-sibling envelope against the same conservative path guard.
7. `Assert-StreetPortablePathLength` remains at 248 characters. No long-path bypass, reparse relaxation, or unbounded path API was introduced.

## Exact path-budget proof

Using the values from the real Windows log:

- F57 path length: **255** characters.
- F58 equivalent path length: **219** characters.
- Remaining headroom: **29** characters beneath the 248-character guard.

The atomic sibling for that leaf is much shorter because it is created in the containing archive directory rather than by appending to the long filename.

## Compatibility and failure behavior

A genuine future path that still exceeds the guard fails before the cache copy begins. Existing F57/legacy local sessions remain recoverable. A cache owned by another portable instance or host is not scavenged. The USB remains authoritative between sessions, and the F56 compact USB commit staging remains unchanged.

## Certification boundary

This repair is software/package-testable on the build host, but the exact Windows PowerShell/OpenClaw/USB behavior still requires the real physical run. Stage 5, Stage 6, and `TEST-STREET-PORTABLE-CERTIFICATION.bat` remain the hardware certification gates.
