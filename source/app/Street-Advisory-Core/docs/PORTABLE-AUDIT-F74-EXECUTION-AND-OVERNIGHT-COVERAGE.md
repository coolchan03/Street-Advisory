# Street Advisory v25.2 F74 - Portable Execution and Overnight Coverage Audit

F74 hardens the F73 upstream OpenClaw-USB-Portable foundation against two concrete physical-Windows failure classes and expands the unified overnight certification evidence.

## Root causes addressed

1. **Generated batch-wrapper quoting boundary.** Earlier revisions generated `openclaw-upstream-portable.cmd` beneath a path such as `E:\Street Advisory\.portable-runtime\...`. A real Windows run showed `cmd.exe`/PowerShell argument splitting that produced `-File ''`, treated `E:\Street` as a command, and blocked OpenClaw before startup. F74 removes the generated `.cmd` layer. The generated PowerShell bridge is now the executable contract and invokes the certified bundled OpenClaw command with PowerShell's call operator and a quoted literal path.
2. **Automatic legacy F71 cache migration.** Earlier USB-direct revisions could discover a retained same-host F71 cache and automatically copy thousands of files before normal startup. F74 normal startup never performs that full-cache migration. It repairs bounded USB-side commit journals, safely supersedes a marker from another host, but fails closed on unresolved same-host recovery evidence with an explicit recovery instruction. The expensive migration remains available only through `MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.bat`.

## Portable overnight coverage

The `Initial` portable lane now performs early evidence collection before the expensive component sequence. It covers exact portable identity, free-space reserve, critical integrity, reparse ancestry, extended-path policy, removable-media retry contract, drive-relocation identity contract, no-automatic-legacy-cache-copy, real OpenClaw PowerShell-bridge `--version` execution, host security admission, U4, Ollama lifecycle, Stage 3 USB-direct OpenClaw, Stage 4 core boot, process quiescence, upstream provenance, software-only Stage 6 recovery, and host residue cleanup.

The portable report contains a known-failure-class catalog. Every software-required class must have evidence during `Initial`; a missing class is itself recorded as `PORTABLE_OVERNIGHT_REQUIRED_FAILURE_CLASS_NOT_TESTED` and fails the phase. Real Computer A -> B -> A transfer and destructive power-loss/reboot remain explicitly `NOT_TESTED_EXTERNAL` rather than synthesized as passes.

Soak remains intentionally lightweight: media identity, critical integrity, free space, USB-direct OpenClaw state/provenance, process quiescence, and host-residue checks. Finalization adds the one full quick USB integrity recheck and identity/Stage-5 evidence revalidation.

## Regular overnight coverage

The regular lane retains its existing broad execution stages and now labels the following required evidence explicitly: complete packaged Python regression inventory, live learner/Judge/Manager integration, dashboard/runtime handoff, host-temp cleanliness, and final source/static/runtime/diagnostic rechecks. These are coverage-ledger additions, not duplicate executions. `04G-PYTHON-REGRESSIONS` remains the single stage that enumerates every packaged `tests/*.py` file.

## Safety properties retained

- USB `portableInstanceId` remains identity; drive letter is not authority.
- OpenClaw mutable state remains USB-direct through the vendored OpenClaw-USB-Portable environment model.
- Street does not bypass AppLocker, WDAC, SmartScreen, Defender, antivirus, or other host security policy.
- Unresolved recovery evidence is not silently deleted.
- Stage 6 software-only evidence remains separate from real physical Stage 6 evidence.
- Host scratch and temporary state remain part of final portability certification.
- The full-tree legacy cache implementation remains packaged only for explicit migration/recovery compatibility, not normal runtime use.

## Verification boundary

Offline package/source tests can verify code contracts, regression behavior, manifest integrity, and archive hygiene. Actual Windows PowerShell 5.1 parsing/execution, the real `E:\Street Advisory` USB path, USB-controller disconnect behavior, host security products, and Computer A -> B -> A portability remain authoritative physical gates. F74's overnight Initial lane is designed to expose the quoted-path execution failure immediately on that real Windows/USB environment before a long soak proceeds.
## Software verification evidence

F74's dedicated execution/overnight contract is **12/12 PASS**. The focused current/downstream compatibility set is **90/90 PASS**.

The complete packaged pytest inventory contains **1,616 cases**. In the first non-overlapping sharded execution, **1,612 passed immediately** and **4 failed only because historical release tests still asserted superseded F73/automatic-migration packaging text**. Those four assertions were updated to the F74 contract and each affected test was rerun green. **Runtime/behavior regressions found by the historical corpus: 0.**

The ten independent historical regression programs are **10/10 PASS**. The terminal cumulative Stage-3 program reports **101 PASS / 0 FAIL**.

The release-seal pass preserves the historical `UPSTREAM_PORTABLE_FOUNDATION_F72` metadata contract while marking F74 as software-audited and physical-Windows certification pending.

## What the overnight report will and will not claim

The portable `Initial` report requires evidence for every software-testable failure class in its 17-class catalog. Fifteen classes are software-required: media identity, drive relocation/re-resolution contract, reparse safety, long-path I/O, disk reserve, integrity, process/session ownership, Ollama lifecycle, upstream USB-direct OpenClaw, spaced-path bridge execution, no automatic legacy-cache copy, host cleanliness, recovery behavior, removable-I/O reacquisition contract, and host security-policy admission. If any required class has no evidence, Initial itself fails with `PORTABLE_OVERNIGHT_REQUIRED_FAILURE_CLASS_NOT_TESTED`.

Two classes deliberately remain `NOT_TESTED_EXTERNAL`: real Computer A -> B -> A continuity on a second Windows host and destructive abrupt power-loss/reboot behavior. Those cannot be truthfully certified by one unattended process on one computer.

The regular lane is broad rather than merely a smoke test. Its coverage ledger includes release/package gates, the complete packaged Python regression inventory, learner/Judge/Manager integration, dashboard/runtime handoff, native PowerShell behavior, reliability chaos, source parsing, bounded runtime state, process supervision, telemetry, endurance, OpenClaw schema/provider policy, Ollama/model/context topology, web search/fetch and WebOnly artifact durability, governance/routing/resume, PDF learning, question governance, deterministic finance, reporting/feedback, diagnostics/privacy, cleanup safety, portable-sync rehearsal, model qualification, long-context, live chat, edge-lite transport, and final post-soak rechecks. Missing required evidence is surfaced in the final coverage ledger instead of being silently treated as a pass.
