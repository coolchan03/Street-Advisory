# Street Advisory v25.2 FINAL / F52 Whole-Program Portable Audit

Status: **PASS - SOFTWARE/PACKAGE**

Native Windows + physical USB final certification: **PENDING OPERATOR RUN**

## Finalization scope

F52 freezes the v25.2 portable architecture. It adds only two finalization layers: (1) one end-to-end portable-certification orchestrator that consolidates the Stage 2-6 guarantees without fabricating physical evidence, and (2) transactional mutable-state upgrade snapshots/restore protection for future U1 control-layer refreshes. No new learner/search/OpenClaw runtime architecture was introduced in the final freeze.

## Final portable certification

`TEST-STREET-PORTABLE-CERTIFICATION.bat` validates durable Stage 5 A -> B -> A PASS evidence, requires durable Stage 6 PASS evidence for the same portable instance, re-runs the live Stage 2 Ollama, Stage 3 OpenClaw-cache, Stage 4 core-only, and Stage 6 failure/recovery proofs, checks SAFE-TO-REMOVE plus ports 11435/18790 quiescence and absence of an active OpenClaw local cache, and writes one durable `PortableDiagnostics\final-certification\LATEST.json`. It cannot synthesize or simulate the cross-host evidence required for final portable PASS.

## Upgrade / rollback protection

Before U1 refreshes an existing recognized appliance, `PortableUpgradeProtection.ps1` creates a verified SHA-256 snapshot under `PortableDiagnostics\upgrade-snapshots`. Restore-eligible state is limited to StreetAdvisoryData, OpenClawState, HostProfile.json, and sync-baseline.json; portable-runtime.json is reference-only. OllamaModels, Runtime, and Application are deliberately excluded. Restore requires a clean SAFE-TO-REMOVE boundary, creates a pre-restore safety snapshot, stages swaps transactionally, verifies restored bytes, and rolls back on failure. Failed rollback preserves its rollback directory instead of deleting the last recovery copy.

## Audit evidence

- Untouched F51 baseline: **1298 / 1298 pytest PASS**.
- New F52 final-certification + upgrade-protection contracts: **23 / 23 PASS** (including failed-rollback recovery-material preservation).
- F52 release-freeze contracts: **7 / 7 PASS**.
- Whole-program pre-seal: **1322 PASS / 5 expected seal-only failures / 1327 total**.
- Audit-pending sealed candidate: **1327 / 1327 pytest PASS** before the final review hardening; final reviewed tree: **1328 / 1328 pytest PASS**.
- Historical standalone regression programs: **10 / 10 PASS**.
- PowerShell parser/recovery guards: **3 / 3 PASS**.
- Core payload inventory after finalization: **440 files**.
- Whole-program human-readable source index: **456 other shipped files**.
- PowerShell files scanned/offline packaged count: **144**.
- JSON files: **24**.
- Windows BAT files: **23**.

## Physical boundary

The software/package audit cannot manufacture a real Computer A -> USB -> Computer B -> USB -> Computer A Stage 5 run or a native Windows/USB Stage 6 run. Final physical portable certification remains pending until the appliance contains those real PASS records and the operator runs `TEST-STREET-PORTABLE-CERTIFICATION.bat` on Windows.
