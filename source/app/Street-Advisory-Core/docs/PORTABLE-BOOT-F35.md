# F35 Portable Boot and OpenClaw Configuration Design

## Purpose

F35 replaces the incremental F30-F34 OpenClaw compatibility patch chain with one small, explicit, testable configuration boundary and revalidates the surrounding portable lifecycle.

## Root cause

The failing F34 Windows run reached runtime-policy preparation after successful package verification, USB identity, U5, U4, USB-authoritative state binding, Ollama readiness, and managed-context refresh. It then reported a repeated path such as `agents.defaults.imageModel.fallbacks.value.value.value.value.value`. That is evidence that transport/serialization artifacts were being recursively treated as semantic configuration. Adding another `{value, Count}` case would continue the same failure mode.

## Clean configuration pipeline

1. Copy the authoritative USB OpenClaw config into an isolated per-launch candidate.
2. Run `OpenClawConfigCompatibility.ps1` once. It first strips only exact `{value, Count}` transport shells iteratively (maximum depth 16); `Count` must be non-negative but is transport metadata, not semantic list length. The unwrapped value is then canonicalized only if it matches a deterministic semantic form. Unknown security-policy shapes fail closed. Malformed optional image/PDF selector debris may be removed because the field is optional; no replacement model is invented here.
3. Apply Street-owned model/runtime/agent policy through `OpenClawConfigMutation.ps1` / `AgentContextProfile.ps1`.
4. Re-run compatibility in idempotence-check mode. The second pass must produce byte-equivalent canonical JSON.
5. Run the bundled OpenClaw config validator with the shared 120-second budget inside the 150-second supervised policy worker.
6. Only validated bytes may enter the journaled atomic authoritative-config commit.
7. Gateway cannot start until that commit succeeds.

There is no recursive `{value, Count}` transport-wrapper interpretation in F35 production code. Exact transport shells are removed by a bounded iterative unwrapping stage before any OpenClaw schema decision, which prevents `value.value...` chains from being mistaken for progressively deeper semantic configuration.

## Upgrade boundary

U5 and U4 consume the same layout-derived operational closure rather than separate filename lists. The closure covers portable launch wrappers plus application PowerShell/BAT code, libraries/tools, managed agent guides/skills, and small immutable runtime-data defaults. It excludes Ollama model blobs, bundled runtime binaries, Street/OpenClaw mutable state, portable diagnostics, and `.portable-runtime` coordination data.

An older appliance may legitimately lack a newly introduced F35 application/control file. U5 may add it only when both the old target and old inventory record are absent. A target/inventory XOR state is ambiguous and fails closed. The U5 journal records whether each file existed before promotion so rollback restores old files and removes newly added files.

## Startup liveness and truthfulness

- Package verification is a focused read-only PowerShell module rather than an embedded BAT program. It rejects any extracted reparse point before payload hashing so a junction/symlink cannot escape the package while retaining a contained-looking path.
- Before the first diagnostic write, startup rejects an existing `PortableDiagnostics` reparse point; the full path-containment/reparse guard runs again after trusted libraries are loaded.
- USB discovery is read-only and supports ready fixed/removable Windows drives, not only D: through Z:.
- U5 reports inventory indexing, closure validation, backup, patch, and post-patch phases.
- Drive relocation is a named visible phase and rebases each mutable state tree once.
- Ollama readiness: 45 seconds with progress.
- Managed context: 20-second parent; READY is set only on success.
- OpenClaw policy: 120-second validator / 150-second parent with worker-phase reporting.
- Gateway: 125-second parent with worker-phase reporting.
- Dashboard first menu: 30-second handshake.
- Terminal failure diagnostics preserve the causal phase rather than reporting `cleanup` just because cleanup ran last.

## Clean shutdown

Startup deletes any prior `PortableDiagnostics\SAFE-TO-REMOVE.txt`. A new marker is written only after the dashboard exits with code 0, owned Gateway/Ollama cleanup succeeds, and the USB session closes normally. Absence of the marker means there is no clean-session evidence. The marker instructs the operator to use Windows Eject/Safely Remove Hardware before unplugging; it does not claim to replace the Windows device-removal operation.

## Acceptance sequence

Offline audit can prove package and source invariants only. Native acceptance is:

package verify → unique USB identity → U5 → U4 → USB-authoritative bind → relocation if required → private Ollama → managed context → canonical/idempotent candidate → bundled OpenClaw validation → atomic config commit → private Gateway → runtime handoff → dashboard first-menu → governed learning → clean shutdown marker.

Physical continuity is then: move the USB to a second compatible Windows PC, launch from the new drive/root, verify the learned information is present, and optionally use U2/K for a governed merge back to the laptop installation.
