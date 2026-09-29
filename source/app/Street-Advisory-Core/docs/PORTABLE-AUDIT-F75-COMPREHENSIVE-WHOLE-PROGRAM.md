# Street Advisory v25.2 F75 - Comprehensive Whole-Program Audit

## Scope and audit standard

F75 is a whole-program hardening pass over the F74 upstream USB-direct OpenClaw architecture. The audit follows the complete lifecycle rather than one observed startup failure: package admission, configuration, USB identity, portable runtime, Ollama, OpenClaw, dashboard/controller execution, web research, learning, Judge/Manager governance, persistence, recovery, cleanup, cross-host continuity, overnight certification, and release packaging.

The audit standard is fail-closed for authoritative state, bounded ingestion for files that can be damaged or user-controlled, atomic persistence for authoritative records, exact process/path/device identity before destructive operations, finite timeouts for external work, and evidence that describes what was actually executed rather than what a test script merely enumerated.

F75 deliberately retains the F72 `techjarves/OpenClaw-USB-Portable` USB-direct foundation. It does not restore the former `%USERPROFILE%\SO\O` normal working-copy architecture. OpenClaw state remains authoritative on the portable appliance.

## Material findings and remediations

1. **Python regression evidence could overstate execution.** `TEST-STREET-PYTHON.ps1` previously launched every Python file as a script. Module-style `test_*.py` files could exit zero without executing their test functions. F75 adds a dependency-free regression runner, classifies module suites separately from standalone `v*.py` historical programs, excludes `conftest.py` as support infrastructure, records skipped cases, and reports classification counts. The overnight ledger now describes the actual runner model.

2. **Upstream portable environment did not pre-authorize every USB write directory.** The vendored environment can write `data\config` and `packages\downloads`; F75 now subjects those locations to the same containment and reparse-point checks as other upstream portable directories before creation.

3. **Generated OpenClaw bridge persistence was weaker than authoritative runtime state.** The PowerShell bridge is now persisted through Street's UTF-8 atomic writer instead of a direct file write.

4. **Ambient host OpenClaw configuration could influence a portable session.** An inherited `OPENCLAW_CONFIG_PATH` is now accepted only when it is inside the portable USB state or the current Street session runtime root. Host-local/out-of-session configuration fails closed.

5. **Several removable-media manifests were parsed without resource ceilings.** Stage 3, Stage 4, plugin setup, upgrade protection, portable export, portable verification, and core portable-runtime integrity paths now use bounded JSON readers appropriate to their record sizes.

6. **Dashboard quit evidence could fail open when corrupt.** A present-but-corrupt quit request is now bounded, diagnosed, and treated as a stop condition rather than silently becoming “no quit request.”

7. **Legacy compatibility stop evidence could disappear.** The compatibility stop marker now uses Street's controlled UTF-8 writer and emits an explicit warning if the compatibility signal cannot be persisted; authoritative stop JSON remains primary.

8. **Portable child-worker progress/result files could be read unbounded.** Progress is capped at 64 KiB and worker result JSON at 1 MiB before allocation/parsing.

9. **Portable plugin status/config evidence could be read unbounded.** Those records are now capped at 1 MiB and fail closed when the bounded reader is unavailable or parsing fails.

10. **Restore evidence still had weaker persistence/ingestion paths.** Recovery evidence no longer falls back to a non-atomic write. Restore manifests and schema-1 learner state use bounded readers; restore-point manifests are atomically persisted.

11. **Normalized artifacts and knowledge capsules could be read without a byte ceiling.** Those persistent records are now capped at 4 MiB before JSON parsing.

12. **Early boot release/model/learner/objective inputs were outside the common bounded-reader layer.** `ReleaseProfile.ps1` now has a small self-contained bounded text/JSON reader for model profiles, learner profiles, objective packs, edge profiles, template copies, and the model-switch journal before `AtomicFiles.ps1` is necessarily loaded.

13. **Central recovery JSON parsing was itself unbounded.** `ReliabilityGuard.ps1` now has self-contained bounded text/JSON readers. `Read-StreetRecoverableJson` caps candidate primary/backup state at 32 MiB before allocation, preserving generation-aware recovery without allowing a damaged file to consume unbounded memory.

14. **Long-lived authoritative ledgers still had raw reads.** Knowledge lifecycle indexes, review-calibration state, web retirement head/index/markers/history status, cross-host continuity ledgers, accepted-work continuity records, Stage 6 final evidence, controller heartbeat, web result pointers, and knowledge-health records now use bounded readers.

15. **Review/web migration paths truncated only after full allocation.** Deep-review artifacts and historical web-report/evidence migration are now byte-bounded before the file is materialized in memory.

16. **Python test-retention/support classification was ambiguous.** F75 distinguishes executable regression suites from support files and keeps bounded newest evidence rather than allowing test output directories to grow indefinitely.

17. **Physical Windows handoff proved a mixed-version execution gap.** A real run passed package verification, U5, and U4, yet USB startup still executed the deprecated `openclaw-upstream-portable.cmd`. F75 therefore adds an independent post-U4 handoff attestation: immediately before launch, the one-click package hashes the critical installed USB control files against the already-verified package and writes an atomic receipt bound to the exact `portableInstanceId`. USB startup revalidates the receipt and those hashes before continuing. A stale/mixed control layer can no longer hide behind an earlier certification result.

18. **The real `E:\Street Advisory` failure exposed an avoidable command-string parser boundary.** F75 rejects any deprecated `.cmd` bridge and requires the exact `openclaw-upstream-portable.ps1` runtime bridge. PowerShell bridge execution now uses a typed argv sequence (`powershell.exe -File <full path> ...`) with Windows-native argument quoting instead of reconstructing a `-Command` string. The USB root containing a space therefore remains one argument rather than being split into `E:\Street`.

19. **The certification tools themselves still had removable-media whole-file reads.** U5, U4, VERIFY, portable runtime verification, upgrade/snapshot tooling, worker evidence, and portable final certification now apply explicit byte ceilings before allocating/parsing decision-bearing USB JSON/text. Corrupt or oversized evidence fails closed instead of consuming unbounded memory or being mistaken for valid state.

20. **Python regression child evidence could weaken overnight truthfulness.** F75 authorizes packaged test paths, exact bundled runner identity, and evidence-root containment before child execution; native stdout/stderr are capped before allocation and cleaned in `finally`. Combined with the dependency-free module runner, the overnight Python gate now distinguishes real module-test execution, standalone historical programs, support files, failures, and skips rather than treating a successful import/process exit as proof that every regression ran.

21. **The Stage 2 certification path still parsed removable-media identity without the common bound.** Stage 2 now loads the portable bounded-reader layer before consuming `portable-runtime.json` and caps the manifest at 256 KiB.

22. **The package verifier trusted its own manifest size before parsing.** The verifier now rejects an oversized `PACKAGE-MANIFEST.json` before materializing it, so a corrupt extracted package cannot force unbounded manifest allocation before the integrity gate runs.

23. **Legacy-review report/evidence truncation still occurred after whole-file allocation.** Those reads now use the common 4 MiB bounded UTF-8 reader before character-level reduction.

24. **The overnight certifier still had unbounded internal JSON reads.** Resume state, stage records, structured child results, managed-Web evidence, and final summaries now use explicit byte ceilings. The certifier therefore cannot be taken down by a giant/corrupt prior result file while trying to explain another failure.

25. **USB-direct OpenClaw TEMP cleanup still used classic PowerShell recursive deletion.** F75 now reuses Street's extended-path-safe file/tree deletion primitives after containment and reparse validation, preventing a successful long-path run from failing only during cleanup.

## Functional surfaces audited

- **Regular Street execution:** controller locking, dashboard child process handling, option routing, bounded shutdown, process ownership, telemetry, stop/quit state, status display, and cleanup.
- **AI runtime:** private Ollama admission/readiness, verified model store, real generation proof, context budgets, timeout/watchdog layering, OpenClaw configuration and gateway startup.
- **Portable operation:** package identity, portable instance identity, drive-letter independence, exFAT-compatible USB-direct OpenClaw environment, path/reparse protection, long-path I/O, bounded U5 repair, upgrade snapshot/rollback, Stage 2/3/4/6, final certification, and host residue checks.
- **Learning / Judge / Manager:** immutable accepted work, learner scope ownership, knowledge lifecycle, calibration, Louis review, Caine governance, evolution approval, migration, and recovery.
- **Research:** bounded external calls, provider failure evidence, web history/retirement consistency, source reuse prevention, evidence ledgers, artifact authorization, and PDF/structured-data paths.
- **Persistence/recovery:** atomic authoritative writes, bounded authoritative reads, rollback journals, corruption handling, stale-generation recovery, restore points, upgrade transactions, and cross-host continuity.
- **Security/safety:** no production `Invoke-Expression`, no Python `eval`, shell-free Python subprocess calls, strict SSH settings in the knowledge bridge, exact owned-process handling, path containment, reparse rejection, input size ceilings, and fail-closed ambiguity.
- **Long-run certification:** unified Regular/Portable/Both overnight controller, portable failure-class ledger, resume revalidation, final USB integrity recheck, Python runner classification, endurance/reliability/cleanup evidence, and explicit external-hardware gates.

## Deliberate limitations that remain external

No offline Linux build host can truthfully certify Windows PowerShell 5.1 execution semantics, a specific Windows security policy, physical USB controller behavior, antivirus/EDR file locking, power-loss timing, or a real Computer A -> B -> A transfer. F75 therefore continues to mark those as physical gates instead of converting lack of evidence into a PASS.

The overnight test can exercise and diagnose the software failure classes on the real Windows/USB host, but destructive power-loss and second-computer continuity require those physical actions. Raspberry Pi/EDGE-LITE execution likewise remains a target-device certification step.

## Audit boundary and change discipline

The audit intentionally stops short of cosmetic rewrites of mature learning/dashboard/research modules. Changes were made where a concrete failure mode, unbounded authoritative input, weaker persistence path, misleading certification result, or portable trust-boundary gap was found. Remaining raw reads found by the static sweep are limited to trusted package checksum data, self-test/diagnostic fixtures, or bounded synthetic probes and are not decision-bearing persistent inputs.

Final executable regression, package-manifest, source-bundle, syntax/format, archive, and fresh-extraction results are recorded in `docs/VERIFICATION-v25.2.json` and the external F75 final-verification receipt shipped alongside the ZIP.

## Final software verification target and evidence accounting

The F75 seal uses one complete module-test inventory plus the independent historical standalone programs. The final release gate is defined as:

- 191 executable `test_*.py` module files, 1,667 discovered regression cases, all passing on the sealed tree.
- 10 independent historical `v*.py` programs, all exiting zero; the terminal cumulative historical program reports `PASS=101 FAIL=0`.
- 51 dedicated F75 comprehensive-hardening contract cases passing.
- 513 core manifest payload files verified by exact size and SHA-256; manifest/checksum files are the two self-describing exclusions.
- 530 other shipped files represented in the ordinary UTF-8 full-source bundle.
- Python syntax, JSON parsing, UTF-8, BAT CRLF/no-BOM, cache-debris, symlink, case-collision, ZIP traversal, and ZIP CRC hygiene verified on the final artifact/fresh extraction.
- Static safety scan finds no executable production `Invoke-Expression`, no Python `shell=True`/`os.system`, and no production network call lacking the repository timeout contract; apparent textual matches are self-test guards.

The physical boundary remains unchanged: the final software seal is not a substitute for the next real Windows/USB launch, Computer A -> B -> A, destructive power-loss recovery, or Raspberry Pi target certification.
