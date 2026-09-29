# Street Advisory v25.2 F59 - OpenClaw Exact-Tree Short-Slot Repair Audit

Revision: `AUTO-REMEDIATED-F59-PORTABLE`

## Physical evidence that triggered F59

The real Windows/USB F58 run successfully completed package verification, USB identity proof, U5 control-layer repair, U4 portable certification, port/process preparation, removable-media readiness, and relocation. F58 then correctly stopped before copying the OpenClaw cache because one existing Caine import-archive file would have produced a 252-character host path while Street's conservative portable limit is 248 characters.

Observed F58 destination:

`C:\Users\alice\SA\i-01234567\oc-7d9cd82a3bad46eb\O\agents\caine\session-sqlite-import-archive\agent_caine_explicit_model-run-4f054582-b4ab-4307-a744-094ff74074a9.model-run-4f054582-b4ab-4307-a744-094ff74074a9.trajectory-path.json.imported-1788637976918`

Observed length: **252 characters**.

The OpenClaw relative path and filename are valid existing state and must not be renamed merely to satisfy Street's staging implementation.

## Root cause

F58 shortened the local cache substantially, but still spent path budget on Street-owned instance and session directory names. The physical log demonstrated that an individual existing OpenClaw filename can consume nearly the entire remaining Windows portable-path envelope.

The correct simplification is to shorten Street-owned staging roots further, not to weaken the guard and not to rewrite OpenClaw's authoritative tree.

## F59 remediation

### 1. Exact-tree host cache slot

Fresh F59 sessions use one exact short per-user cache slot:

`%USERPROFILE%\SO\O`

For the exact F58 failure, the equivalent F59 host path is **221 characters**. The original OpenClaw relative path is preserved byte-for-byte.

The short path is not an ownership authority. `owner.json` and the USB active-session marker retain and validate the full 128-bit `portableInstanceId`, full 128-bit session id, host name, owner PID, and owner process start time.

An existing short slot is never blindly reused or deleted. A live matching owner blocks startup. An ambiguous/mismatched owner fails closed. An abandoned matching cache can be removed only after bounded owner parsing, exact identity checks, and the normal recursive-delete containment/reparse guard.

### 2. Exact short USB commit slots

F59 replaces long Street-generated commit directory names with two exact portable-root transaction slots:

- `.ocn` - next/prepared OpenClaw tree
- `.ocp` - previous authoritative OpenClaw tree during activation

For the exact physical relative path, the `.ocn` destination is **225 characters**. The OpenClaw filename is unchanged.

The slots themselves are not trusted as ownership proof. The bounded commit journal binds the full portable instance id and session id and allowlists the exact `.ocn`/`.ocp` names.

### 3. Journal-before-copy crash boundary

F59 writes the authoritative commit journal with phase `preparing` **before** creating/populating `.ocn`.

If power/media/process loss occurs during copy and the authoritative `OpenClawState` still exists, next-start repair may delete only the exact journal-owned `.ocn` tree after the standard safe-recursive-delete checks. It does not guess at other directories.

After a complete verified copy, the journal advances to `prepared`. Activation remains recoverable and rollback retains the previous tree until the committed target has been validated.

### 4. Provider-independent lexical path construction

F57 proved that high-volume PowerShell provider path construction can transiently report a real removable drive letter as absent. F59 therefore uses `System.IO.Path.Combine` / `System.IO.Path.GetDirectoryName` for the new short commit helpers and per-file copy destination construction. This removes unnecessary PSDrive resolution from the F59 path-building hot path while actual file I/O and portable identity checks remain fail-closed.

### 5. Pre-copy path-budget proof remains in force

F58's whole-tree destination scan is retained. Before payload copying starts, every non-transient destination file and its fixed atomic-sibling envelope are checked against the existing 248-character portable limit. A future impossible path therefore fails before a multi-minute copy rather than after partial staging.

### 6. Legacy recovery is preserved

F59 continues to recognize verified F58/F57/F56/F55 local-cache and USB commit layouts for interrupted-session recovery. Legacy material is never accepted solely by directory name; the existing bounded identity/journal checks remain required.

## Three-layer mitigation matrix

| Failure vector | Layer 1 - active prevention | Layer 2 - independent check | Layer 3 - safe fallback |
| --- | --- | --- | --- |
| Host cache path exhaustion | fixed `%USERPROFILE%\SO\O` Street staging root | pre-copy 248-character whole-tree + atomic-sibling budget | reject before payload copy; preserve USB source |
| USB commit path exhaustion | exact `.ocn` / `.ocp` transaction roots | same whole-tree path-budget scan for `.ocn` | leave authoritative `OpenClawState` unchanged |
| Short-name collision | never reuse occupied slot | full owner/journal identity, PID/start-time and host validation | fail closed; preserve ambiguous material |
| Crash during `.ocn` population | journal phase `preparing` before copy | authoritative target must still exist; exact path allowlist | remove only verified `.ocn`, retain target |
| Crash during activation | journal phases `prepared`/`activated` | target/next/previous state-machine checks + `openclaw.json` validation | restore verified prior tree or preserve evidence |
| Removable-drive provider race | `System.IO.Path` lexical construction | full USB `portableInstanceId` remains authoritative | bounded reacquire/fail closed on real ambiguity |
| OpenClaw filename integrity | no filename/path rewriting | copied relative path remains exact and SHA-verified | abort transaction rather than mutate logical names |
| Path safety regression | retain 248-character guard | targeted regression reproduces physical 252-character path | refuse before mutation |

## Exact physical-case path budget

- F58 observed host path: **252**
- F59 equivalent host path: **221**
- F59 `.ocn` USB staging path: **225**
- Street portable guard: **248**
- F59 host headroom for the observed file: **27 characters**
- F59 USB staging headroom for the observed file: **23 characters**

No part of the original Caine/OpenClaw relative filename is shortened, hashed, aliased, or renamed.

## Verification scope

The release gate includes the exact physical-path regression, F56 path-budget regressions, F57 removable-drive provider regressions, F58 deep-path/preflight regressions, F59 short-slot ownership/commit/crash regressions, the whole historical pytest corpus, the standalone historical regression programs, exact manifest/SHA verification, UTF-8/JSON/Python/BAT hygiene, ZIP traversal/case/symlink checks, and a complete rerun from a brand-new extraction of the public ZIP.

Native Windows PowerShell and the physical USB/Ollama/OpenClaw environment are not present on the build host, so the real Windows run remains the final physical evidence gate.
