# Street Advisory F44 Focused OpenClaw Plugin Portability Audit

Status: **PASS — focused Gateway/plugin/handoff audit.**

F44 addresses only the failure exposed by the real F43 Windows run: a managed OpenClaw plugin could remain rooted in host-local npm/project paths, while Street's automatic broad `openclaw update repair` entered unrelated Doctor/session migration and filesystem-identity work before repairing the named plugin.

## Root cause

The Gateway diagnostic identified the affected plugin (`searxng`) and showed its managed project/peer link resolving through the host profile instead of the portable OpenClaw runtime/state. Broad update repair was therefore the wrong recovery granularity: it could fail on unrelated Doctor or filesystem-identity checks before the plugin repair itself ran.

## F44 repair contract

- Classify only the known managed-plugin peer-link/payload failure as eligible for automatic repair.
- Extract the exact plugin id from Gateway diagnostics. If no plugin id is available, fail closed with `OPENCLAW_PLUGIN_REPAIR_UNIDENTIFIED`.
- Run only bounded `openclaw plugins update <id>` under the existing USB-bound OpenClaw environment.
- Never pass `--accept-capabilities` automatically. Capability changes stop with `OPENCLAW_PLUGIN_CAPABILITY_REVIEW_REQUIRED`.
- Inspect the repaired plugin using `openclaw plugins inspect <id> --runtime --json`.
- Require the resolved install path to be inside the portable `OpenClawState\npm\projects` root before Gateway retry.
- If OpenClaw reports `file identity changed or could not be verified` / fs-safe `path-mismatch`, report `OPENCLAW_PLUGIN_REPAIR_FILESYSTEM_IDENTITY`; do not weaken OpenClaw fs-safe and do not invoke broad Doctor/triage repair automatically.
- Retry private Gateway exactly once after a verified portable plugin repair.

## Focused verification scope

The F44 audit is intentionally limited to:

- F44 targeted plugin-id extraction/update/inspection/provenance rules,
- F42 Gateway repair classification/retry invariants updated to the narrower repair,
- F41 adaptive Gateway supervision,
- F43 post-Gateway handoff/cleanup contracts,
- F40 worker ownership, OpenClaw portable-path relocation, and safe-remove protections,
- PowerShell package/parser boundary checks,
- current release manifest, checksum, source-bundle, BAT, JSON, and ZIP hygiene.

Unrelated governed-learning, U5/U4 historical, overnight, and full regression suites are not rerun for F44.

## Focused verification

- Focused pytest cases: **57**
- Passed: **57**
- Failed: **0**
- Whole historical regression suite rerun for F44: **No, intentionally**

The public ZIP must pass the same focused selection plus manifest/source-bundle/archive hygiene from a fresh extraction before handoff.
