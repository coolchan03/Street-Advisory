# Street Advisory F68 Portable Audit - Dashboard Handoff + Generated OpenClaw Link Recovery

## Triggering physical Windows evidence

The real F67 Windows/USB run passed package parsing, exact USB identity, U5, U4, host TEMP/TMP isolation, portable Ollama inference, managed-context refresh, required OpenClaw runtime-policy validation, private OpenClaw gateway startup, and local runtime handoff. The dashboard child remained alive but did not publish its first-menu handshake inside the previous 30-second budget. Cleanup then correctly attempted to capture a failed-session USB recovery snapshot before deleting the host OpenClaw cache, but the snapshot rejected `plugin-skills/browser-automation` because that generated OpenClaw publication surface was a link/reparse entry.

F68 treats these as two related downstream issues: a false dashboard-readiness deadline, and generated OpenClaw runtime surfaces that must never be followed as arbitrary links or persisted into the authoritative USB state.

## Remediation

### 1. Shared bounded dashboard readiness contract

`ReleaseProfile.ps1` now defines a 120-second portable dashboard first-menu readiness budget with a hard adaptive ceiling of 300 seconds. `START-STREET-PORTABLE.ps1` consumes that shared contract instead of a literal 30-second limit. The child process is still monitored and the handoff still fails closed if the menu handshake never arrives.

### 2. Generated OpenClaw surfaces are classified, not followed

`PortableRuntime.ps1` classifies `plugin-skills`, `npm`, and any `node_modules` subtree as generated runtime/publication surfaces. This classification does not authorize arbitrary links elsewhere. Any non-generated reparse/link encountered by portable snapshot/copy/delete logic remains an error.

### 3. Failed-session recovery snapshot is no-follow

`PortableRecovery.ps1` now walks the OpenClaw cache breadth-first without `-Recurse`, never traverses a reparse point, and excludes the generated runtime surfaces from the USB recovery snapshot. The snapshot manifest/COMPLETE record are schema v2 and durably record the excluded generated surfaces and count. Every persisted normal file remains copied with the long-path-safe primitive and source/destination SHA-256 verification.

### 4. Normal shutdown USB sync excludes generated surfaces

`PortableOpenClawCache.ps1` preflights and copies the exact persistent OpenClaw state while excluding the same generated runtime surfaces. They are rebuilt from installed/enabled plugin/runtime state and are not treated as authoritative USB mutable state. Unexpected links outside those known generated surfaces still stop the transaction.

### 5. Host cache deletion removes generated link objects without traversal

The OpenClaw cache cleanup path now validates the whole tree first, refuses unexpected reparses, and removes permitted generated link objects themselves without traversing their targets. Normal files use the long-path-safe deletion primitive and normal directories are removed deepest-first. Completion, abort, abandoned-cache cleanup, interrupted usb-committed cleanup, interrupted abort cleanup, and failed-session cleanup all use the same helper.

### 6. Downstream preservation

The F66 validation/gateway timing contract and F67 host TEMP/TMP cleanup remain unchanged. F68 specifically ensures that the same generated `plugin-skills` surface cannot break later successful `.ocn` sync-back or host cache deletion after the dashboard succeeds.

## Three-layer mitigation

| Failure class | Prevention | Independent check | Safe fallback |
|---|---|---|---|
| Dashboard false timeout | Shared 120s readiness budget | Child/process + handshake monitoring | Bounded failure at adaptive hard ceiling |
| Generated OpenClaw link during recovery | No-follow BFS + generated-surface classification | Excluded-surface manifest/count + SHA-verified persisted files | Preserve host cache if USB recovery cannot be proven |
| Generated OpenClaw link during sync-back | Exclude generated surfaces from `.ocn` payload | Exact persistent-state copy/hash checks | Abort journaled commit; authoritative USB state unchanged |
| Unexpected arbitrary link | Allowlist only generated surfaces | Full-tree preflight before mutation/delete | Fail closed; do not follow/delete target |
| Host cache cleanup | Whole-tree no-follow validation | Verify local root absent after delete | Block SAFE-TO-REMOVE on incomplete cleanup |

## Software verification target

F68 must pass the full historical pytest corpus, the complete F56-through-F68 physical-failure regression chain, the ten standalone historical regression programs, exact manifest/source reproduction, clean-package hygiene, and the same gates again from a fresh extraction of the exact public ZIP.

Physical Windows/USB certification remains an operator-run boundary. The software audit does not claim that the dashboard will render on hardware until the F68 physical run proves it.
