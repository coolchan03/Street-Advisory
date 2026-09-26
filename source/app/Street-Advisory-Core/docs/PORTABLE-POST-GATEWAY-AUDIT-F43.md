# Street Advisory F43 Post-Gateway Failure Audit

Scope: everything after private OpenClaw Gateway readiness. This audit intentionally does not re-certify U5/U4, pre-Gateway relocation, or the frozen Learner/Judge/Manager policy kernel.

## 1. Runtime handoff: Gateway ready -> LOCAL AI READY

1. Failure: Gateway reports ready, then its health endpoint briefly races or resets before the parent handoff probe. Mitigation: F43 uses a bounded stabilization window with repeated short loopback probes instead of one one-shot probe.
2. Failure: Ollama remains alive but the required `deepseek:latest` tag is temporarily unavailable or the API is still stabilizing. Mitigation: the same bounded handoff loop rechecks `/api/tags` and refuses dashboard launch unless the required tag is present.
3. Failure: either service remains unhealthy for the entire stabilization window. Mitigation: fail closed with the last handoff-attempt detail; the dashboard is never opened and owned-service cleanup runs.

## 2. Dashboard process start

1. Failure: dashboard script is missing or replaced with a reparse point / unsafe path. Mitigation: package verification plus direct source existence/path checks prevent launch.
2. Failure: PowerShell child process fails to start. Mitigation: the parent requires a real child process object and throws before accepting readiness.
3. Failure: the USB disappears or changes after child start. Mitigation: the portable parent continues appliance-identity checks while waiting for first menu and throughout the interactive dashboard lifetime; mismatch kills the owned child tree and fails closed.

## 3. First-menu handoff

1. Failure: a stale `dashboard-first-menu.ready` file survives from a previous launch/restart. Mitigation: F43 requires stale-file removal to succeed before each attempt and generates a new cryptographic nonce.
2. Failure: another process or prior dashboard writes a plausible ready file. Mitigation: F43 readiness JSON must match the current nonce, child PID, and process-start UTC before the parent accepts it.
3. Failure: a partial/corrupt ready file is observed. Mitigation: dashboard writes readiness through Street's atomic JSON helper; the parent rejects malformed/unsupported/stale handshake records with `DASHBOARD_READY_HANDSHAKE_INVALID`.

## 4. Active dashboard and child workflows

1. Failure: a model/learning child hangs or ignores an operator stop. Mitigation: existing supervised child execution and owned-process-tree termination remain in force; global stop/pause/dashboard/quit requests have bounded grace windows.
2. Failure: repeated operator/workflow RESTART requests recurse forever or exhaust the PowerShell stack. Mitigation: F43 replaces recursive dashboard-child restart calls with an iterative maximum-three restart budget (`DASHBOARD_CHILD_RESTART_BUDGET_EXCEEDED`).
3. Failure: concurrent model workflows corrupt shared state. Mitigation: the existing workflow lock refuses competing model actions and the learning/reliability kernel keeps atomic/journaled writes, evidence ledgers, stale-lock recovery, disk/memory guards, provider watchdogs, and interrupted-commit recovery.

## 5. Dashboard exit -> owned-service cleanup

1. Failure: dashboard exits non-zero or exceeds its outer restart budget. Mitigation: session is not marked normal; clean-shutdown snapshot is skipped and primary error is preserved.
2. Failure: Gateway/Ollama PID identity was reused. Mitigation: cleanup compares recorded start identity and refuses to kill a different process.
3. Failure: a recorded owned process or private listener remains after stop. Mitigation: F43 performs a final runtime-quiescence gate for recorded Gateway/Ollama identities and ports 11435/18790. Failure blocks recovery-session completion and `SAFE-TO-REMOVE`.

## 6. Recovery snapshot

1. Failure: native OpenClaw backup cannot discover workspaces/config or cannot publish on the current filesystem. Mitigation: existing verified no-workspace fallback, then Street-owned stopped-state snapshot fallback with manifest/hash and completion marker last.
2. Failure: insufficient free space. Mitigation: existing snapshot-size/free-space admission fails before backup mutation.
3. Failure: snapshot promotion/hash verification or pruning fails. Mitigation: incomplete new artifacts are removed; verified prior snapshots remain; prune failures are surfaced and no false safe-removal marker is written while cleanup errors remain.

## 7. USB session/recovery marker cleanup

1. Failure: per-launch runtime/control files cannot be removed. Mitigation: cleanup error is retained; authoritative Street/OpenClaw state is not copied elsewhere and `SAFE-TO-REMOVE` is withheld.
2. Failure: interrupted-session marker cannot be cleared. Mitigation: next launch treats the prior session as interrupted and retains prior verified recovery snapshots.
3. Failure: cleanup itself errors after an earlier startup/session failure. Mitigation: cleanup error is secondary; the original causal phase/error is preserved for diagnosis.

## 8. SAFE-TO-REMOVE and next launch

1. Failure: old safe-removal evidence survives into a new run. Mitigation: startup deletes the prior marker with `ErrorAction Stop` before any new session is accepted.
2. Failure: marker is written before services really stop or cleanup finishes. Mitigation: F43's runtime-quiescence gate, recovery snapshot, USB-session cleanup, and recovery-marker cleanup all precede the durable marker write.
3. Failure: power/media loss occurs before the marker is durably committed. Mitigation: marker is written using Street's durable UTF-8 helper; absence of the marker means the next run follows interrupted-session recovery rather than assuming a clean shutdown.

## External boundaries Street cannot eliminate

Electrical disconnects, failing flash controllers, Windows removable-media power policy, endpoint security blocks, filesystem/controller corruption, and third-party OpenClaw/Ollama defects cannot be made impossible by Street. F43's contract is to keep writes bounded/atomic where possible, preserve the primary diagnostic, fail closed before unsafe continuation, and leave enough recovery evidence for the next run.
