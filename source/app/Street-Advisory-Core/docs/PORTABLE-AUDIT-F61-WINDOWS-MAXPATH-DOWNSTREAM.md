# Street Advisory F61 Windows MAX_PATH + Downstream Certification Audit

Revision: `AUTO-REMEDIATED-F61-PORTABLE`

## Physical evidence that drove F61

The real F60 Windows run passed package parsing, USB identity, U5, U4, host preparation, and portable startup preflight. It then rejected an OpenClaw cache destination file at 249 visible characters because the same 248-character ceiling was being used for both directory creation and file leaves.

The exact observed relative OpenClaw path produces these F61 budget facts:

- F60/F61 host cache target under `%USERPROFILE%\SO\O`: 249 characters.
- authoritative USB source under `E:\Street Advisory\OpenClawState`: 262 characters.
- transaction target under `E:\Street Advisory\.ocn`: 253 characters.

This exposed two separate requirements: file leaves need the classic 259-visible-character MAX_PATH budget, while existing authoritative source files beyond classic MAX_PATH require explicit Unicode long-path I/O.

## F61 remediation

1. `Assert-StreetPortablePathLength` remains the conservative 248-character directory budget.
2. `Assert-StreetPortableFilePathLength` uses a 259-visible-character classic file budget.
3. OpenClaw full-tree preflight validates directories and file leaves separately and budgets every atomic rollback sibling before any payload copy begins.
4. `CopyFileW` with an explicit extended-length path reads exact bytes from authoritative USB files beyond classic MAX_PATH without changing names or requiring a global `LongPathsEnabled` policy.
5. JSON rebase logic reads the short destination temporary file after the native exact copy instead of reopening an over-MAX_PATH USB source.
6. Atomic file targets and atomic sibling files use the file budget while parent directories continue to use the directory budget.
7. Long authoritative-file SHA-256 uses `CreateFileW` plus streaming SHA-256, so Stage 6 can fingerprint the real USB tree even when a source file is longer than 259 characters.
8. The current `.ocn/.ocp` transaction layout is now explicitly exercised by Stage 6 in preparing, forward-commit, rollback, ambiguous, and prepared-payload-missing crash states. Legacy F55-F58 commit recovery tests remain.

## Downstream audit

### Startup / local staging

- authoritative `OpenClawState` remains on USB;
- all source names are preserved exactly;
- full-tree path-budget validation happens before copy;
- source files beyond 259 are read with Unicode Win32 I/O;
- local destination files must fit 259 and all destination directories must fit 248;
- all atomic rollback sibling paths are preflighted;
- source JSON is transformed only after exact bytes exist in a short destination temp.

### Live OpenClaw runtime

OpenClaw still receives an exact-tree local state root. No reversible-name mapping layer was introduced, so plugins, agents, Caine session archives, and OpenClaw itself do not need to understand Street-specific filename aliases.

### Shutdown / USB commit

- `.ocn` and `.ocp` keep transaction paths short;
- the physical F60 file is 253 characters under `.ocn`, inside the 259 file budget;
- the transaction journal is durable before `.ocn` population;
- `preparing`, `prepared`, and `activated` phases are fail-closed;
- `.ocp` rollback remains available until activation is verified;
- activation is a directory rename, so the final authoritative tree may contain a >259 file without requiring that file to be reopened by the rename operation.

### Stage 3

Stage 3 invokes the real `Start-StreetPortableOpenClawLocalSession` and `Complete-StreetPortableOpenClawLocalSession`, performs OpenClaw probes, writes a canary into the local state, commits it back to USB, verifies its SHA, and requires local-cache deletion. It therefore exercises the current long-source staging and short-slot commit path on the physical appliance.

### Stage 5

Stage 5 binds cross-host evidence to the portable instance and hashes the short `OpenClawState\openclaw.json` identity surface. It does not recursively hash the long Caine archive tree and therefore does not reintroduce the old `Get-FileHash` MAX_PATH dependency.

### Stage 6

Stage 6 now fingerprints long authoritative OpenClaw files with the long-path-safe SHA primitive. It also tests the current schema-v2 short-slot state machine in five crash states in addition to legacy commit recovery, upgrade-restore recovery, foreign-instance rejection, abandoned-cache cleanup, quiescence faults, safe-removal evidence, and continuity-chain integrity.

### Final certification

The final certification invokes Stage 2, Stage 3, Stage 4, and Stage 6. The path-sensitive runtime round trip is therefore exercised by Stage 3 and the long authoritative tree/recovery state machine is independently exercised by Stage 6.

## Fail-closed properties retained

- The 248-character directory limit was not weakened.
- The 259-character file limit is not treated as permission for arbitrary long destination paths.
- Existing >259 authoritative USB files are read through explicit native long-path I/O; their names are never changed.
- Full portable/session identities remain authoritative; short filesystem slots are not identities.
- Reparse/symlink protections remain mandatory.
- Foreign/ambiguous recovery evidence is preserved and rejected rather than guessed.
- No machine-wide registry or Windows policy change is required.

## Verification status

The final numerical seal is recorded in `docs/VERIFICATION-v25.2.json`, `PACKAGE-MANIFEST.json`, and `SHA256SUMS.txt`. The authoritative final gate is a fresh extraction of the public F61 ZIP followed by the complete pytest corpus, historical standalone regression programs, manifest/source reproduction checks, and package hygiene checks.

Windows PowerShell 5.1 and the physical USB remain the final host-specific execution boundary. The one-click launcher parses all shipped PowerShell before any U5 write, so a parser failure remains pre-write fail-closed.
