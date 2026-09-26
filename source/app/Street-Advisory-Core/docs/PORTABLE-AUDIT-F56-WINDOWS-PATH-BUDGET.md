# Street Advisory v25.2 F56 Windows Path-Budget Repair Audit

Revision: `AUTO-REMEDIATED-F56-PORTABLE`

## Triggering physical-test failure

The first real F55 Windows/USB launch passed package verification, USB identity, U5 control-layer repair, U4 certification, runtime checks, process cleanup, port checks, portable filesystem/read-write preflight, internet research readiness, and OpenClaw cache staging until a pre-existing OpenClaw migration artifact was mapped into the host-local cache.

The failing destination was 265 characters long:

`C:\Users\coolc\AppData\Local\SA\<portableInstanceId>\oc-<32hexSessionId>\OpenClawState\workspace\openclaw-workspace-state.json.migrated.<sha256>.<guid>`

`Assert-StreetPortablePathLength` correctly rejected that destination at the conservative 248-character Windows portable limit. The guard was not the defect. The defect was F55 consuming unnecessary path budget in Street-owned transient cache and commit-staging components.

The same analysis showed that the later USB commit staging path (`.portable-runtime\openclaw-local-commit-<32hex>\next-OpenClawState\...`) could reproduce the same failure even if startup staging were repaired alone.

## Remediation

F56 keeps the 248-character limit unchanged and compacts only Street-owned transient components:

1. New host-cache directories use `oc-<first 16 hex characters of session id>`.
2. New host-cache OpenClaw state uses a single-character directory `O`.
3. New USB commit staging uses `oc-c-<first 16 hex characters of session id>` with child directories `n` and `p`.
4. The shortened path token is never authoritative. The complete 32-hex session id, portable instance id, host name, PID/start identity, and journal fields remain authoritative.
5. Owner records are read through the bounded JSON reader before identity acceptance.
6. A pre-existing compact cache or compact commit directory is treated as an identity collision and fails closed; F56 never overwrites or recursively deletes it merely because a compact prefix matches.
7. F55 full-length cache names and F55 full-length commit names remain accepted only for interrupted-session/commit recovery and abandoned-cache scavenging, with the original full owner/journal identity checks.
8. Dashboard-ready session validation accepts the new `O` state leaf and the legacy `OpenClawState` leaf, but still requires the exact recorded local OpenClaw path.

## Reproduced path budget

Using the exact portable instance id, session shape, username, and migration-artifact leaf from the observed Windows failure:

- F55 host-local target: **265 characters** -> correctly rejected.
- F56 host-local target: **237 characters** -> within the unchanged 248-character guard.
- F55-style USB commit staging for the same artifact: **over 248 characters**.
- F56 compact USB commit staging: **well below 220 characters** in the reproduced case.

## Three-layer mitigation

| Layer | Control |
| --- | --- |
| Prevention | Compact only Street-owned transient directory names; do not weaken the global path limit. |
| Independent check | Existing per-file `Assert-StreetPortablePathLength`, containment/reparse checks, bounded owner record parsing, and full session/portable identity validation remain in force. |
| Safe fallback | Any compact-path collision, owner mismatch, unexpected leaf, or over-budget file fails closed and preserves authoritative USB state. F55 interrupted state remains recoverable through explicit legacy-name handling. |

## Regression coverage

F56 adds `tests/test_v25_2_f56_openclaw_path_budget.py`, including the exact 265-character reproduced failure, compact host-cache identity, compact commit staging, legacy F55 recovery compatibility, dashboard-ready path acceptance, and fail-closed compact-token collision behavior.

The complete historical pytest corpus, standalone regression programs, package manifest/checksum inventory, plain-text full-source bundle, Python/JSON/text/BAT hygiene, ZIP traversal/case/symlink/cache checks, and fresh-extraction rerun are release-seal gates. Final counts are recorded in `docs/VERIFICATION-v25.2.json` and the release report generated with the public artifact.

## Physical-certification boundary

This repair is evidence-driven by a real Windows/USB failure, but the build environment still cannot reproduce the target machine's USB controller, Windows AV/locking behavior, or bundled Windows Ollama/OpenClaw runtime. After software/package sealing, F56 must be run through the normal one-click workflow on the same appliance. If startup succeeds, continue with real Stage 5, Stage 6, and `TEST-STREET-PORTABLE-CERTIFICATION.bat`.
