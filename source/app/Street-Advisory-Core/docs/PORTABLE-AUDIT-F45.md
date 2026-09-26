# Street Advisory F45 Focused Historical-Path Portability Audit

Status: **PASS — focused historical-root/OpenClaw-config audit.**

## Observed failure

A real F44 Windows run mounted the appliance at `E:\Street Advisory` while the saved prior portable root remained `D:\Street Advisory`. During isolated OpenClaw config preparation, Street called PowerShell `Join-Path` on that historical D: root. Because D: no longer existed as a PowerShell drive provider, startup stopped before the old OpenClaw paths could be rebased.

## Root cause

Historical portable roots are evidence used for string/path mapping; they are not required to remain mounted. PowerShell `Join-Path` performs provider resolution and is therefore inappropriate for constructing child paths under a disappeared historical drive. The same defect existed for historical `OpenClawState`, `StreetAdvisoryData`, and managed `learner-workspaces` source paths.

## F45 repair contract

- Historical source roots are normalized with `.NET` path APIs but are never provider-resolved merely to construct child paths.
- `OpenClawState`, `StreetAdvisoryData`, and `learner-workspaces` source children are built with `[System.IO.Path]::Combine`.
- Current destination paths retain existing `Assert-StreetPathWithinRoot` containment enforcement.
- Generic recursive rewriting of `openclaw.json` remains forbidden; only the existing field-limited path migration is used.
- F44 targeted plugin repair and Gateway retry behavior are unchanged.

## Focused verification scope

Only historical-root rebasing, OpenClaw config compatibility, adjacent Gateway/plugin behavior, parser/package identity, and current package/source integrity are audited for F45. Unrelated learning, U5/U4 history, and overnight suites are intentionally not rerun.

## Focused verification

- Focused pytest cases: **49**
- Passed: **49**
- Failed: **0**
- Whole historical regression suite rerun for F45: **No, intentionally**

The public ZIP must pass the same 49 focused cases plus manifest/source-bundle/archive hygiene from a fresh extraction before handoff.
