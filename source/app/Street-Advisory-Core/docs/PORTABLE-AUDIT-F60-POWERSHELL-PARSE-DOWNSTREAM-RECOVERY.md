# Street Advisory F60 PowerShell Parse + Downstream Recovery Audit

Revision: `AUTO-REMEDIATED-F60-PORTABLE`

## Physical evidence

The real F59 Windows launch stopped before any USB write with `PACKAGE_POWERSHELL_PARSE_ERROR` in `lib\PortableOpenClawCache.ps1`: Windows PowerShell reported that a value expression was required after `-and`. The offending F59 cleanup branch used a bare `Test-Path` command after the boolean operator.

## Root cause and parser repair

F59 contained `if(-not $rootShort -and Test-Path -LiteralPath $commitRoot -PathType Container)`. In PowerShell, a command invocation used as a boolean operand must be grouped as an expression. F60 uses `if((-not $rootShort) -and (Test-Path -LiteralPath $commitRoot -PathType Container))`. Related unary boolean operands in the same state machine were parenthesized for clarity.

A new regression scans every shipped `.ps1` file for the same boolean-operator/bare-command parameter shape. The real Windows package verifier still performs the authoritative `System.Management.Automation.Language.Parser::ParseFile` pass before any USB write.

## Downstream audit

The audit traced `Start-StreetPortableOpenClawLocalSession` -> local exact-tree copy -> runtime ownership -> `Complete-StreetPortableOpenClawLocalSession` -> `.ocn/.ocp` commit -> `Repair-StreetPortableInterruptedOpenClawCommit` -> local cleanup -> next-start recovery, plus explicit abort handling.

### Finding 1: post-commit deletion interruption

After USB commit, F59 changed the active marker to `usb-committed` and recursively deleted the local cache. A crash could remove `.street-openclaw-cache.json` or the entire local root before the active USB marker was removed. The next startup required the owner record before checking whether the committed cache still existed, which could wedge startup after a successful authoritative commit.

F60 treats the USB `usb-committed` marker as the durable post-commit cleanup authority. It first validates the marker-bound path/session/portable identity without requiring the owner record. If the local tree remains and its owner file remains, the owner is also verified. Cleanup is then idempotent; an already-missing tree is accepted and the marker is removed.

### Finding 2: interrupted fresh-session abort

F59 could begin recursive deletion during `Abort-StreetPortableOpenClawLocalSession` while the active marker still said `active`. A crash during deletion could leave a partial cache whose owner record was gone, causing the next startup to reject the state without a deterministic recovery branch.

F60 atomically persists `phase=aborting` before any abort deletion. Startup recognizes only non-resumed aborts, validates the marker-bound path, optionally re-verifies the owner when present, safely deletes any remainder, and then clears the marker. Resumed sessions remain non-discardable.

### Finding 3: provider-dependent downstream path construction

F57 established that PowerShell's PSDrive provider can transiently disagree with the mounted USB. F59 removed `Join-Path` from its high-volume copy target construction but still used it for current OpenClaw coordination/commit paths. F60 uses `System.IO.Path.Combine/GetFullPath` for the current coordination marker, commit journal, `OpenClawState`, and short-slot paths where only lexical construction is needed. Actual filesystem existence/read/write checks remain fail-closed.

## Crash-state matrix

- crash before commit journal: no authoritative USB mutation; local cache/active marker preserve session state;
- crash during `.ocn` copy while journal is `preparing`: old `OpenClawState` remains authoritative; next start deletes only exact `.ocn`;
- crash after copy before `prepared`: same deterministic rollback to old authoritative target;
- crash after target -> `.ocp`: journal plus exact `.ocn/.ocp` identities finish activation;
- crash after `.ocn` -> target before journal `activated`: target is validated and `.ocp` retained until activation is proven;
- crash after activation before `.ocp` deletion: next repair validates target and deletes only exact prior slot;
- crash after USB commit before/during local deletion: `usb-committed` marker finishes local cleanup even if owner file is already gone;
- crash during fresh abort: `aborting` marker finishes deletion; resumed sessions are never silently discarded.

## Preserved boundaries

- 248-character Windows portable-path guard unchanged;
- original OpenClaw relative filenames unchanged;
- `%USERPROFILE%\SO\O` host short slot unchanged;
- `.ocn/.ocp` short USB commit slots unchanged;
- full 128-bit session and portable-instance identity remains authoritative;
- F55-F58 cache/commit recovery compatibility retained;
- unknown/ambiguous occupied short slots fail closed;
- recursive deletion still requires containment and reparse-safe ownership checks.

## Certification boundary

Linux/offline tests can validate source structure, state-machine invariants, hashes, package shape, and regression behavior. The authoritative PowerShell AST parse for the delivered package is still executed by `VERIFY-STREET-RELEASE-PACKAGE.ps1` on Windows before any USB write. Physical Stage 5/6 and final portable certification remain required.
