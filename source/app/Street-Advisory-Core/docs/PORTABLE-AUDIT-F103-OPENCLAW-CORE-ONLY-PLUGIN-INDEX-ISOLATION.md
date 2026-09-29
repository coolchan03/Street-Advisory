# F103 Portable Audit - OpenClaw Core-Only Plugin-Index Isolation

## Scope

F103 is a targeted follow-up to the physical F102 one-click run on Windows/exFAT. The run passed package verification, appliance identity, U5 repair, U4 certification, USB state probes, portable Ollama startup, and local model inference. It then entered the existing OpenClaw core-only fallback after optional plugin inventory timed out, but the private Gateway never opened its listening port.

## Root cause

The failure was not a launch of the host-global OpenClaw executable. Street's launcher selected the bundled runtime under the portable appliance and generated its normal upstream-portable PowerShell bridge. The failing OpenClaw process nevertheless discovered persisted managed-plugin metadata for `searxng`. That metadata referenced a creator/host managed-project path, and the nested `openclaw` peer link in that project pointed at the host-global npm installation instead of the bundled USB runtime.

The existing core-only fallback set `plugins.enabled=false`, but OpenClaw 2026.9.2 could still encounter managed-plugin installation metadata during startup/validation. Therefore disabling plugin loading alone was insufficient to isolate the core Gateway from stale managed-plugin installation state.

## Runtime architecture clarified

Street uses two separate concepts that must not be conflated:

1. **Runtime executed by Street:** the certified Node/OpenClaw snapshot under the portable appliance's `Runtime/OpenClaw` tree, invoked through Street's generated portable PowerShell bridge.
2. **Portable-environment model/provenance:** the pinned `techjarves/OpenClaw-USB-Portable` GitHub project used as an environment/portability reference. It is not fetched or executed as the live OpenClaw runtime during normal Street startup.

The authoritative mutable OpenClaw state remains on USB. On exFAT, Street stages a disposable host-local working copy for SQLite/state operations and only commits it back after a successful, controlled shutdown path.

## F103 changes

### Reversible local-cache plugin-index guard

`lib/PortableOpenClawCache.ps1` now contains an embedded portable-Python helper used only against Street's verified host-local OpenClaw cache. The helper:

- requires the target state root to be inside the Street-owned local cache;
- requires the Python executable to be the bundled portable Python runtime;
- snapshots the exact managed-plugin index representation used by OpenClaw 2026.9.2 (`config_machine_state`, key `plugins.installedIndex`) and also supports the newer `installed_plugin_index` table layout;
- creates a crash-recovery marker before suppression;
- temporarily removes only the local working-cache index rows needed to prevent managed-plugin discovery;
- preserves and temporarily hides legacy plugin index files when present;
- temporarily renames the local generated `npm` tree so manifest fallback cannot re-discover the stale managed project;
- restores the original rows/files/tree exactly after OpenClaw/Ollama quiescence; and
- refuses restoration over unexpected concurrent changes, causing cleanup to fail closed rather than commit ambiguous state to USB.

### Core-only session hardening

`lib/PortableSession.ps1` still sets `plugins.enabled=false`. F103 additionally removes retired `plugins.installs` from the isolated session configuration and invokes the reversible local-cache guard only when a Street-owned exFAT working cache is active.

No `openclaw update repair`, `openclaw doctor`, plugin update, npm install, or other package-manager mutation is automatically run against authoritative USB state.

### Startup recovery and cleanup ordering

`tools/START-STREET-PORTABLE.ps1` restores any leftover F103 recovery marker before normal OpenClaw preflight. During cleanup it restores the guard only after child-process quiescence and before `Complete-StreetPortableOpenClawLocalSession` can commit local state to USB. A restore failure blocks that commit.

## Safety properties

- The new guard never directly edits the authoritative USB OpenClaw database/plugin tree.
- Exact pre-guard values are stored before suppression.
- An interrupted prior launch is recoverable on the next startup.
- Host-path contamination is isolated from core-only Gateway startup without deleting the user's plugin knowledge/state.
- Unexpected local mutation during the guard fails closed instead of being silently overwritten.
- The normal plugin-capable path is unchanged when core-only fallback is not required.

## Verification

A dedicated F103 regression extracts and executes the exact embedded helper against temporary SQLite databases representing both supported plugin-index layouts. It verifies exact round-trip restoration, local `npm` tree restoration, legacy-index restoration, path containment, startup/cleanup ordering, core-only configuration behavior, runtime/provenance separation, and fail-closed handling of unexpected index mutation.

The dedicated F103 regression passes 7/7. The focused F46/F89/F98/F102/F103 compatibility set passes 48/48. Before release resealing, the complete Python regression suite reached 1915 passes with only the two expected stale-seal checks failing (package manifest and human-readable full-source index). Those two checks are resolved by the F103 release reseal.

Native Windows PowerShell and a physical USB/OpenClaw launch are not available on this build host. The final F103 ZIP therefore still requires the normal Windows one-click physical run to certify the real OpenClaw 2026.9.2 Gateway behavior on the target machine.
