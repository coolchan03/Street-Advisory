# Street Advisory v24.8 DLR + Long-Run Reliability Audit — Certification R3

## Release status

v24.8 is a reliability-hardening candidate built from the v24.7 package after the Windows startup failure `System.ArgumentException: Argument types do not match` in `System.Management.Automation.Language.PSEnumerableBinder.MaybeDebase` / `Expression.Condition`. Certification revision R3 retains the R2 comprehensive managed-Web exam/one-file evidence handoff and repairs legacy/hot Web-retirement reconciliation discovered during a real option-2 run.

The package is intentionally **not labeled target-Windows runtime certified by this build environment** because no Windows PowerShell 5.1 executable is available here. Target-machine live execution remains the authoritative runtime gate.

## Corrected DLR root cause

`Test-StreetPowerShellSourceTree` constructed `System.Collections.Generic.List[object]` collections and returned them through bare array subexpressions such as `@($issues)` and `@($warnings)`. Windows PowerShell can fail while dynamically debasing that generic-list value even though the source parses correctly. The validator now crosses generic-list boundaries with `.ToArray()` and performs an AST-based release-gate scan for same-scope generic `List[T]` variables wrapped in bare `@(...)` expressions. The same defect class was removed from all confirmed production/test sites found by the scoped tree audit.

## Long-run hardening retained in v24.8

- Controller synchronization keeps its named kernel mutex for the complete ownership lifetime. JSON lock state is metadata rather than the synchronization authority.
- Direct-console native children are cleaned up from an outer `finally` and their `Process` handles are deterministically disposed. Shared/unowned Ollama processes are not indiscriminately killed.
- Web retirement-ledger verification/index recovery is streaming and hash-chain validated instead of requiring full-ledger object materialization.
- `web-source-history.json` is a bounded recent cache. Permanent completed-URL retirement remains authoritative in the append-only retirement ledger and hashed marker index.
- Prompt telemetry no longer has a silent empty catch; failures emit warnings and records include generation tokens/second and per-turn session key.

## Web retirement consistency repair added in R3

A real v24.8 option-2 run exposed split retirement state: the hot JSON could contain a previously completed URL while the newer durable retirement ledger/index had no corresponding marker. Startup status and discovery consulted the ledger head/index, while final registration also consulted hot history. That allowed a completed URL into the evidence packet and rejected it only after Street had finished synthesis. R3 keeps the strict URL-once governance but makes the state layers converge before research. Legacy/hot completed entries are promoted to the durable ledger/index, status counts unindexed blocked hot rows, discovery checks both live layers with a fresh index head, and selected evidence is revalidated immediately before model inference. The last possible commit race is preserved as a source-limited rotation rather than a generic controller failure.

The exact legacy condition is represented in the native reliability-chaos case `legacy-hot-history-retirement-migration` and in `tests/test_v24_8_web_retirement_consistency.py`.

## Comprehensive Web certification added in R2

The exact isolated WebOnly controller stage now distinguishes a merely successful process exit from a fully certifying accepted report. An accepted cycle must revalidate:

1. the accepted Street report and normalized artifact record;
2. the exact source manifest/evidence/URL provenance chain and URLs printed in the report;
3. the independent Louis/Judge artifact and accepting decision;
4. the immutable accepted-work record, knowledge capsule, catalog entry, bounded state commit ID and durable `WEB-RESEARCH.md` view; and
5. the Caine/Manager periodic-review artifact when `CaineEvery=1` makes it due.

Source-limited, infrastructure-limited, semantic-rejected and independently rejected cycles remain preserved diagnostic evidence but do **not** satisfy the accepted-report coverage gate. The overnight coverage ledger now requires both `web-report-artifact-chain` and `web-acceptance-durability`.

`SUPPORT-BUNDLE.zip` is built only after the authoritative final (or aborted) summary exists. It contains `SUMMARY.txt`, `SUMMARY.json`, stage results, coverage, bounded problem logs, overnight state/log data, and managed-Web evidence. PASS managed-Web evidence is prioritized before non-certifying diagnostic attempts so a later successful cycle cannot be omitted by bundle limits.

## Offline verification performed for R3

- 42 packaged `test_*.py` unittest files executed successfully in three bounded batches.
- 520 direct unittest cases; zero failed.
- Dedicated v24.8 DLR/reliability regression: 8/8 PASS.
- Comprehensive Web-certification regression: 8/8 PASS.
- Web-retirement consistency regression: 6/6 PASS.
- Scoped generic `List[T]` -> bare `@($variable)` static audit remains part of the DLR regression.
- Mutable Python bytecode/cache artifacts: zero findings before package-manifest creation.

The regression commands above were executed in this non-Windows build environment with Python bytecode writes disabled, matching the packaged Python child policy. They are not a substitute for Windows PowerShell/OpenClaw/Ollama live execution.

## Recommended single Windows run

Use:

```text
RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -NoPostPassWebLearning
```

The default window is 8 hours. When the run finishes or aborts cleanly, upload the resulting `SUPPORT-BUNDLE.zip` to ChatGPT. A finite exam substantially increases confidence but cannot prove that every future prompt, external service state, physical power failure, GPU/driver failure, or hardware fault is impossible.
