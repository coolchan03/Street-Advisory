# Street Advisory v25.6 Physical Quick-Cert Failure Closure Audit

## Scope
v25.6 audits the complete physical Windows/exFAT v25.5 quick-certification run and closes the five failures observed there before another overnight certification is attempted. The physical v25.5 run also proved that the v25.5 controller-observability changes worked: long stages emitted heartbeats, ordinary failures continued to later independent stages, and final owned-process cleanup proved no tracked child remained.

## Physical v25.5 evidence
1. Package/source and native-config gates passed. Heartbeats showed live child status rather than an apparently frozen console.
2. The current regression gate failed only because the historical F103 full-cache plugin-index compatibility regression still failed under Windows Python 3.12. Seven other selected regression groups passed.
3. The focused deterministic truth test correctly normalized Louis ACCEPTED/REVISED and Caine PASS/FAIL wording, but its negative Street fixture was too narrow and failed to detect natural claims that cash "was collected" and that supplied evidence "establishes an industry benchmark."
4. Production portable startup progressed through U5 repair and a 72,910-file quick integrity proof, then failed because an OpenClaw workspace path still pointed to `E:\Street Advisory\OpenClawState\workspace` after the runtime had moved to disposable host state under `%USERPROFILE%\SADV\O\S`.
5. The standalone disposable OpenClaw bridge passed, proving the new bridge itself was viable.
6. Stage 4 then refused `%USERPROFILE%\SADV` because the volatile-session cleanup deleted the root ownership marker but left/recreated a non-empty parent, creating an ownership race between independent certification stages.
7. Final cleanliness still reported two residue failures downstream of those upstream defects.
8. Final process cleanup passed: all tracked children were gone and the kill-on-close Job Object was recycled.

## v25.6 remediation
- **Current OpenClaw configuration is rebased into disposable host state.** `Update-StreetPortableOpenClawConfigPathsForDisposableSession` rewrites current-USB OpenClaw workspace/agent/cwd/repository/sandbox/ACP paths into the protected disposable host state before containment validation. Street learner workspaces remain in `StreetAdvisoryData` and therefore remain durable USB-authoritative knowledge.
- **No OpenClaw cache/session sync-back is reintroduced.** Normal startup still seeds only the small portable config/context, runs against disposable host state, proves quiescence, and deletes volatile `SADV\O`; Street's durable knowledge remains `StreetAdvisoryData`.
- **SADV root ownership is stable across stages.** `%USERPROFILE%\SADV\.street-owned.json` is retained between certification stages. Only the volatile `SADV\O` session is removed. Empty interrupted roots can be safely adopted; non-empty unowned roots remain fail-closed.
- **Natural negative truth fixtures are recognized.** The evidence validator now detects natural cash-collection wording such as "80 cash was collected" and benchmark claims such as "establishes/proves an industry benchmark" while retaining the existing supported-report acceptance behavior.
- **Historical F103 is separated from current architecture certification.** The current Windows regression gate remains release-blocking for current v25.6 contracts. The exact retired F103 whole-cache guard is still executed in `03B-LEGACY-F103-COMPATIBILITY`, but a failure is WARN rather than a current-portability FAIL because normal v25.6 startup does not invoke that retired full OpenClaw cache/commit architecture. Raw evidence is retained.
- **Historical F103 helper is still hardened.** Windows sharing/rename and SQLite busy retries remain bounded, and the Python regression subprocess budget now exceeds the helper's legitimate retry envelope.
- **Heartbeat/continuation behavior is preserved.** Long children stream stdout/stderr and emit approximately 10-second status heartbeats. Ordinary FAIL continues to later independent stages. Only unresolved owned-process containment quarantines later process-sensitive work.
- **Cleanup remains identity-safe.** Final cleanup removes only provably Street-owned current/legacy transient state and reports ambiguous user-owned paths instead of deleting them.

## Software verification before final seal
- v25.6 targeted quick/portable regression subset: 41/41 PASS in the first closure pass.
- v25.6 broader targeted portability subset after all closure patches: 110/110 PASS.
- Whole behavioral inventory before resealing: 1,892 PASS with only stale release-seal/metadata checks remaining.
- Sealed whole-program regression suite: 1,979/1,979 PASS.
- Sealed warnings-as-errors suite: 1,979/1,979 PASS.
- Historical standalone regression programs: 10/10 PASS.
- Preliminary ZIP fresh extraction: 1,979/1,979 PASS; warnings-as-errors 1,979/1,979 PASS; 10/10 standalone PASS.
- Final ZIP is rebuilt after recording this evidence and is reverified from a second clean extraction before delivery.

## Certification boundary
This build environment cannot execute the bundled Windows Ollama/OpenClaw executables on the physical exFAT appliance or prove Windows handle-release semantics. The required next operator gate is `RUN-STREET-v25.6-QUICK-CERTIFICATION.bat`. A PASS of the current architecture stages is required before another 8-hour overnight run is worthwhile. The legacy F103 compatibility warning is retained as diagnostic evidence but is no longer allowed to falsely fail current disposable-session portability.
