# F72 Upstream Portable OpenClaw Foundation Audit

## Purpose
F72 replaces Street Advisory's normal OpenClaw host-cache/stage/sync architecture with the operator-selected MIT-licensed `techjarves/OpenClaw-USB-Portable` project, pinned to `8c8d1e09db616bb82604401d90185f930e097353`.

Street retains its already-certified Node 24/OpenClaw/Ollama runtime payload and its own agent/governance/dashboard code. It no longer mirrors the authoritative OpenClaw tree into `%USERPROFILE%\SO\O` for normal operation.

## Upstream code actually used
The runtime-generated OpenClaw bridge executes the vendored OpenClaw-USB-Portable `bin/portable-env.ps1`. The vendored file is byte-for-byte Git blob `45aa03681b04b5176addae1b2b07734b4eed1cdd` from the pinned commit and SHA-256 `0c926dc922f953a0ef4ce0fe540a003e41ad804c3c77d13aa437754ca69e724c`. F72 verifies that SHA again immediately before generating the child wrapper. That upstream script relocates OpenClaw HOME, USERPROFILE, APPDATA, LOCALAPPDATA, XDG paths, TEMP/TMP, workspace, npm prefix/cache, and portable environment data to the USB.

After the unchanged upstream script executes inside the child wrapper, Street verifies its portable root/HOME/USERPROFILE/TEMP/TMP postconditions and then applies only these integration bindings:
- `OPENCLAW_STATE_DIR` -> existing authoritative `<USB>\OpenClawState`.
- `OPENCLAW_CONFIG_PATH` -> Street's inherited isolated config when one exists, otherwise `<USB>\OpenClawState\openclaw.json`.
- PATH -> Street's already-certified portable Node/OpenClaw runtime.

Street does not invoke OpenClaw-USB-Portable's download/install/update path during normal launch; it keeps the Node/OpenClaw binaries already certified by Street's portable manifest.

## Normal lifecycle after F72
1. Prove USB identity and portableInstanceId.
2. If an F71 retained host cache exists, migrate it to the USB once using the legacy transaction code, then delete the old host cache.
3. Open the USB-authoritative state session.
4. Execute OpenClaw through the upstream portable environment wrapper with state directly in `OpenClawState`.
5. Run Street/Ollama/OpenClaw/dashboard without a host OpenClaw state mirror.
6. Stop owned processes, clear/verify upstream USB TEMP/TMP, complete the USB state session, and delete/verify Street's small host TEMP sandbox.
7. Write SAFE-TO-REMOVE.

There is no normal 5,000-file USB->PC OpenClaw state copy and no normal PC->USB OpenClaw sync-back or failed-session snapshot.

## Downstream audit
- Upstream dependency surface: only `techjarves/OpenClaw-USB-Portable` is vendored/executed; the unnecessary second portability reference was removed during the final F72 audit.
- Recursive cleanup: upstream USB TEMP and per-launch runtime trees are reparse-safe before recursive deletion.

- `START-STREET-PORTABLE.ps1`: USB-direct upstream wrapper; no local-cache start/complete/abort calls.
- Stage 3: validates OpenClaw config/plugins against USB state through the upstream wrapper and proves no legacy host cache was created.
- Stage 4: runs core local-AI/OpenClaw proof through the same wrapper.
- Plugin setup: uses the same USB-direct wrapper.
- Runtime telemetry, dashboard, and web-research children inherit `STREET_ADVISORY_PORTABLE_OPENCLAW_PATH`, which is the upstream wrapper.
- Stage 5: already fingerprints authoritative USB OpenClaw config/state.
- Stage 6: current USB-direct mode is checked read-only; legacy `.ocn/.ocp` and cache torture remains only to certify one-time migration/recovery compatibility.
- Final certification: rejects legacy host cache/scratch and requires the upstream USB TEMP/TMP directory to be empty after Stage 3/4.
- U5/U4 closure: `third_party/` is now a derived operational dependency folder, so the vendored upstream files are copied, hashed, and certified on the actual USB.

## Host cleanup
OpenClaw's own child TEMP/TMP is redirected to the USB by the upstream project. Street's orchestration workers continue to use one identity-bound host TEMP sandbox. On quiescent cleanup that sandbox is deleted and verified absent. `%USERPROFILE%\SO\O` is not created by F72 normal operation.

## exFAT boundary
The authoritative state is designed to run directly on the existing exFAT USB. Current OpenClaw itself publishes generated `plugin-skills` on Windows using junctions and treats publication failure as a warning. F72 does not patch OpenClaw upstream code to hide this filesystem behavior. The physical Windows/exFAT run is therefore the authority for optional generated plugin-skill publication. Failure of that generated surface must not redirect authoritative state back to a host mirror; Street's existing plugin degradation/core-only handling remains bounded and fail-closed.

## Development verification policy
Per operator direction, F72 uses the faster development gate: targeted integration regressions, one full historical suite pass, targeted corrections for obsolete architecture assertions, one package-integrity verification, then physical Windows testing. The full 1,500+ suite is not repeatedly rerun after each seal-only metadata edit.

## Final software-audit results
The operator-selected upstream portability foundation is not merely referenced: F72 executes the pinned vendored `bin/portable-env.ps1` in every normal OpenClaw child wrapper, verifies its SHA-256 immediately before wrapper generation, and verifies the expected portable-root/HOME/USERPROFILE/TEMP/TMP redirections after that upstream script returns. Street then binds the existing USB `OpenClawState` and its already-certified bundled runtime without invoking upstream download/update/install behavior.

The one complete historical pytest pass was intentionally run once under the faster development policy: **1584 cases, 1579 passed, 5 findings**. The findings were audited individually rather than hidden by repeated whole-suite runs:
- two real F72 implementation defects were found and fixed: a PowerShell `$HOME` automatic-variable collision and a generated-wrapper quoting/structural-delimiter defect;
- the core README exact first-line release contract and the F72 verification payload count were corrected;
- one F36 assertion that required the superseded clean-shutdown host-cache snapshot architecture was replaced with the equivalent USB-direct safety property (owned-runtime quiescence, upstream USB-temp cleanup, USB session completion, and SAFE-TO-REMOVE ordering).

The five affected tests then passed **5/5**. The corrected dedicated F72 integration regression passed **15/15**. The ten independent historical regression programs passed **10/10**; the cumulative `v21_stage3_regressions.py` program ended **101 PASS / 0 FAIL**. The 1500+ suite was not rerun after targeted corrections, in accordance with the operator-approved non-redundant development workflow.

## Current/downstream conclusion
Software inspection supports this lifecycle:
1. existing F71 retained host cache, if any, is migrated once and deleted;
2. all normal OpenClaw state is read/written directly in the USB `OpenClawState` tree;
3. the operator-selected upstream script supplies the child HOME/USERPROFILE/AppData/XDG/TEMP/npm/workspace environment on USB;
4. Street supplies its pinned Node/OpenClaw runtime, private ports, Ollama/model policy, agent governance, dashboard, and certification around that environment;
5. normal operation does not create the `%USERPROFILE%\SO\O` mirror or perform full-tree startup/sync-back copies;
6. shutdown proves owned-process quiescence, empties/verifies upstream USB temp, completes the USB state session, deletes/verifies Street host scratch, then permits SAFE-TO-REMOVE.

Native Windows PowerShell 5.1 and the real exFAT USB remain the final physical certification boundary. In particular, OpenClaw-generated Windows junction behavior under `plugin-skills` cannot be truthfully certified from this Linux container; the launcher remains fail-closed rather than reverting authoritative state to a host mirror.
