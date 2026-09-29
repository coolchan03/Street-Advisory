# Street Advisory F62 OpenClaw Extended-File I/O + Downstream Cleanup Audit

Revision: `AUTO-REMEDIATED-F62-PORTABLE`

## Physical evidence that drove F62

The real F61 Windows run passed package parsing, portable identity, U5, U4, process/port preparation, recovery preflight, and short local-cache selection. Startup then found an existing Caine `session-sqlite-import-archive` file whose exact local-cache path is **264 visible characters**. F61 still rejected that leaf at the classic 259-character file ceiling before its already-present Unicode long-path copy/hash primitives could operate.

The same relative leaf also exceeds 259 characters in the short `.ocn` USB transaction tree. Renaming it would alter OpenClaw/Caine state identity, so F62 preserves the exact relative tree.

## F62 remediation

- The 248-character **directory** creation ceiling is unchanged.
- Ordinary Street atomic files still use the 259-character classic file ceiling.
- Exact-tree OpenClaw payload files get a separate bounded extended-file ceiling of 512 characters. Because every destination parent must still fit 248 and every filesystem component is limited to 255, 512 is a tight upper bound rather than an unbounded long-path policy.
- OpenClaw cache and `.ocn` payload bytes are staged through `CopyFileW` extended-length Unicode paths and verified through the long-path-safe SHA-256 reader. Long payload targets are never passed to .NET `File.Move` / `File.Replace`.
- Per-file scratch names remain short/classic-path-safe. Cache and `.ocn` are whole-tree transactions, so a crash during a direct native payload copy leaves only disposable journal-owned staging.
- Long file cleanup uses `DeleteFileW`; recursive cache/transaction cleanup validates the complete tree first, rejects reparses, deletes file leaves through the native extended path, then removes validated directories deepest-first.
- Current and legacy OpenClaw recovery paths use the same long-path-safe recursive cleanup primitive.
- Atomic sibling construction now uses `System.IO.Path` lexical construction rather than PowerShell provider resolution.

## Downstream audit

The remediation was traced across startup staging, JSON relocation transforms, cache hashing, OpenClaw runtime binding, shutdown staging, `.ocn/.ocp` activation/rollback, post-commit cleanup, explicit abort cleanup, abandoned-cache scavenging, interrupted `preparing` cleanup, invalid-activation rollback, Stage 3 round-trip behavior, Stage 6 fingerprint/recovery behavior, and final certification dependencies.

The existing OpenClaw files were originally produced by the Windows/OpenClaw environment and remain byte/name preserving; Street changes only its own I/O path handling. No machine-wide `LongPathsEnabled` registry modification is required.

## Fail-closed model

1. **Prevention:** destination parents remain <=248; extended leaves are bounded to 512 and filename components to 255; target staging trees must be new/empty.
2. **Independent verification:** every staged file is SHA-256 verified after native copy; full tree identity/reparse checks run before destructive cleanup.
3. **Recovery:** startup cache and `.ocn` are journal/owner-bound disposable staging; interrupted copies are removed with long-path-safe deletion, while authoritative `OpenClawState` is retained or restored from `.ocp` according to the existing commit state machine.

Physical Windows/USB execution remains the authoritative hardware gate. The one-click launcher still parses all PowerShell before U5 modifies the USB.
