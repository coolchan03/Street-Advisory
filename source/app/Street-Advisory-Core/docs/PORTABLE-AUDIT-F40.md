# Street Advisory F40 End-to-End Portable Audit

## Scope

F40 audits the live portable lifecycle from the first double-click through safe removal and next-host remount. The objective is not to add more patch layers indiscriminately. It is to reduce duplicated startup machinery, make every non-interactive wait bounded, keep every authoritative mutation behind a proved precondition/recovery boundary, and make the causal failure survive cleanup.

Learner/Judge/Manager governance, evidence admission, model routing, and the mature learning/reliability kernel are intentionally not rewritten. Those paths already have atomic/journaled writes, disk/memory guards, provider timeouts/circuit breakers, heartbeat/stale-lock recovery, interrupted-commit recovery, and chaos coverage.

## Real F39 Windows evidence

The F39 run proved:

- package/hash verification and native PowerShell parse gate;
- U5 delta repair and U4 13/13 certification;
- ownership-safe host preparation;
- exFAT detection and writable USB state;
- current-root relocation state at `E:\Street Advisory`;
- portable Ollama/OpenClaw/Node/Python probes;
- destination-host 15.8 GiB RAM admission at the 50K ceiling;
- primary-error preservation during failed startup cleanup.

It then failed during isolated OpenClaw configuration preparation because `openclaw.json` still contained a Street-owned workspace path under the proven prior root `D:\Street Advisory\OpenClawState\workspace`. The path-containment guard correctly refused the old D: path while the authoritative state root was E:.

## Root cause of the D: -> E: failure

The generic portable relocation engine intentionally excludes `openclaw.json` because the file can contain credentials, tokens, provider configuration, and unrelated external values. That exclusion is correct. The missing component was a dedicated config-aware migration for the small set of OpenClaw filesystem fields that Street is allowed to own.

F40 keeps the generic exclusion. It remembers a bounded history of proven portable roots and migrates only supported path fields when the existing value is actually rooted under one of those proven old roots. Final workspace/agentDir containment remains strict. External values are not rewritten.

## Simplifications

### Static workers and one bounded parent

F39 generated three PowerShell worker scripts at runtime for context refresh, runtime policy, and Gateway startup. F40 ships those workers as static package files and routes them through one `PortableWorker.ps1` runner. The result is less duplicated launch/poll/timeout code, fewer runtime strings to reason about, and native Windows parse coverage before U5 writes to the USB.

The shared runner registers workers with Street's kill-on-parent-close Job Object and uses the owned-process-tree shutdown path on timeout or exceptional exit. Worker descendants cannot be intentionally left behind by a failed wrapper.

### Reuse bounded probes

The startup path no longer repeats Ollama/OpenClaw version commands directly after the bounded executable preflight. The remaining Python dependency probe uses the same bounded command-capture path.

### One lifecycle contract

`PORTABLE-FAILURE-MATRIX-F40.md` is mechanically checked against the startup phases. Each lifecycle boundary records its precondition, mutation, external dependency, time bound, diagnostic, and recovery rule.

## Additional hardening found during audit

- USB identity is rechecked during long workers and the live dashboard. Identity loss/change is fail-closed.
- Dashboard code-75 restarts are capped at three rather than looping forever.
- U5 proves a conservative transaction-space budget before creating its journal/backup.
- Recovery refuses ambiguous cloned appliances with the same `portableInstanceId` rather than choosing the first drive.
- Network shares are refused for authoritative mutable portable mode.
- Generic HTTPS failure becomes internet readiness `UNKNOWN`, not a false hard `BLOCKED`; an implausible local clock remains a real block for TLS-dependent research.
- The external one-click launcher verifies Windows PowerShell and a writable `%TEMP%` before depending on either.
- Package verification rejects excessively deep extraction paths before U5.
- Recovery snapshot capacity is checked before backup; long backup operations emit progress; failed promotions remove the new attempt; prune failures are visible.
- On a clean shutdown, OpenClaw full verified backup remains preferred, then verified `--no-include-workspace`. If native archive publication still fails after writers are stopped, Street can create a staged per-file-hash-verified offline `OpenClawState` directory and commit `COMPLETE.json` durably last.
- Cleanup cannot overwrite the primary startup/session exception.
- `SAFE-TO-REMOVE` is a durable Street write and exists only after successful owned-service cleanup, required recovery, and session-marker cleanup.

## OpenClaw-specific compatibility boundaries

F40's dedicated path migrator covers the documented Street-owned filesystem fields used on the portable path, including workspace/agentDir and the supported cwd/repoRoot/worktreeRoot/sandbox/ACP cwd locations, only when rooted beneath a proven prior Street root.

OpenClaw also supports JSON5 configuration. Street does not implement a second home-grown JSON5 parser for a credential-bearing file. If strict JSON parsing fails, F40 asks bundled OpenClaw to validate the file with a bounded read-only probe. If OpenClaw accepts it as JSON5, Street fails before mutation with `OPENCLAW_CONFIG_JSON5_PORTABLE_MUTATION_UNSUPPORTED` rather than stripping comments or guessing at a lossy round trip.

Existing OpenClaw managed worktrees can retain recorded absolute paths even if a default worktree root changes. Before Gateway startup, F40 performs a bounded read-only worktree listing when available. A positively identified reference under a proven old portable root is `OPENCLAW_MANAGED_WORKTREE_STALE_PORTABLE_PATH`. Street does not edit OpenClaw registry/SQLite state.

## What software still cannot guarantee

No application can make a physically disconnected USB writable or override AppLocker, WDAC, antivirus/Defender policy, BitLocker unlock requirements, removable-media write policy, a failing USB controller/cable/hub, or arbitrary third-party defects. F40's contract is to detect those boundaries where possible, avoid destructive guessing, preserve causal diagnostics, recover only where there is a proved journal/identity, and never issue a false safe-removal marker.

The final physical acceptance test remains Computer A -> accepted learning -> clean shutdown/eject -> Computer B -> prove A learning -> new accepted learning -> clean shutdown/eject -> Computer A -> prove both learning records.
## Final offline verification

The finalized F40 source tree is sealed and then re-tested. Offline verification covers 1,137 Python regression cases across 128 packaged test files, including 43 F40-specific hardening cases. The live portable startup orchestrator is reduced from 661 lines in F39 to 543 lines in F40; shared worker launch/timeout/process-tree behavior now lives in one 111-line `PortableWorker.ps1`, and the three static workers total 76 lines.

The core attestation contains 376 payload files. All 124 packaged PowerShell files remain inside the package-level native parse gate on Windows. The human-readable source bundle is ordinary UTF-8 text and is regenerated from the final sealed bytes. Native Windows PowerShell/OpenClaw/Ollama execution, actual removable-media electrical behavior, endpoint security policy, and physical Computer A -> Computer B -> Computer A continuity remain target-host acceptance boundaries rather than offline claims.
