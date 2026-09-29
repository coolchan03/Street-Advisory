# Street Advisory F31 Portable Lifecycle Audit

## Audit objective

F31 is audited against one governing portability requirement: the portable drive is the source of truth for everything Street Advisory must retain in order to run, learn, remember, and continue on another compatible Windows computer. A host computer may provide Windows, CPU/GPU/RAM, networking, and disposable operating-system workspace, but no host-local Street state may be required for the next portable launch. Portable knowledge returns to a separate laptop installation only through an explicit U2/K preview/merge operation.

The learning core itself is intentionally frozen in this hardening release. F31 changes the portable lifecycle, certification, recovery, synchronization interlocks, diagnostics, and release packaging around that core.

## First audit: findings and F31 disposition

1. **Stale F26/F30 operator documentation.** Current package documentation now names F31, the USB-authoritative state model, and `PortableDiagnostics\startup\LATEST.txt`; historical text is explicitly labeled historical.
2. **USB discovery could choose the wrong Street installation.** F31 validates portable identity before any diagnostic/control write, rejects an invalid explicit root instead of falling back, and fails on multiple valid candidates.
3. **Diagnostic creation could occur before portable identity was established.** The one-click path resolves and validates the target first; diagnostics are opened only after identity succeeds.
4. **OpenClaw configuration was described as isolated while some launch-time mutations touched authoritative `openclaw.json` before validation.** F31 performs launch-time mutation in an isolated candidate, runs the bundled OpenClaw validator, and uses a journaled atomic commit only after validation succeeds.
5. **Managed-context status could report READY after timeout/failure.** F31 sets `STREET_ADVISORY_PORTABLE_CONTEXT_READY=1` only after actual success; timeout/failure remains DEFERRED/0.
6. **U2/K checked an obsolete portable-launcher lock path.** Sync now checks the same `.portable-runtime\portable-launcher.lock.json` used by the launcher and refuses live-state merge.
7. **`PortableDiagnostics` could be misclassified as immutable payload.** F31 treats diagnostics and coordination roots as mutable exclusions from immutable inventory.
8. **U1 refresh could reject an otherwise valid used appliance because mutable diagnostic/control roots were unrecognized.** F31 recognizes the legitimate mutable appliance roots while rejecting unsafe/reparse-point roots.
9. **U1 refresh could overwrite knowledge learned only on the USB.** Existing-appliance refresh now preserves USB-authoritative Street/OpenClaw state and refreshes software/runtime/control assets; knowledge exchange remains an explicit U2/K operation.
10. **U1 final promotion was not recoverable from abrupt interruption.** F31 writes a durable promotion journal before mutation, preserves the prior root, uses same-volume moves for authoritative state, and repairs/finalizes an interrupted promotion on the next run.
11. **U5 control promotion was recoverable from caught exceptions but not reliably resumable after abrupt interruption.** F31 journals the repair, backs up the complete control closure before mutation, and restores or finalizes an interrupted repair before proceeding.
12. **U5/U4 did not describe or attest the complete startup dependency closure.** F31 centralizes the launch-control closure in `Get-StreetPortableLaunchControlClosure`; U5 patches it and U4 independently attests it.
13. **Process cleanup could kill an Ollama process by name without proving ownership.** F31 stops only a proven portable or known installed Ollama executable path; an unidentified Ollama or occupied private Gateway port blocks startup instead of being killed.
14. **Normal startup proved tiny writes but not a useful free-space reserve.** F31 enforces a bounded USB reserve before runtime/model work, in addition to write/read/delete probes.
15. **Secondary Windows BAT files had inconsistent line endings.** F31 normalizes every shipped `.bat` file to canonical CRLF and the release tests reject LF-only and doubled-CR line endings.
16. **Lifecycle behavior was spread across implementation details rather than one operator-auditable contract.** `PORTABLE-LIFECYCLE-F31.md` now defines 19 stages, the invariant for each stage, and at least three concrete failure modes/guardrails for every stage.

## Second audit: additional findings discovered after hardening

The second pass deliberately reviewed the new guardrails rather than assuming the first implementation was correct.

1. **PowerShell DLR binding hazard in new collection handling.** A generic-list-to-array pattern known to fail under Windows PowerShell 5.1 was found in the new path and replaced with explicit `.ToArray()` conversion; the source gate covers the unsafe pattern.
2. **U4 trust boundary could allow USB-resident verifier libraries to participate before their bytes were attested.** F31 U4 must be launched from the extracted current F31 package and loads trusted package verification code before inspecting/attesting the USB control closure.
3. **Package manifest closure initially covered missing/hash failures but not malicious or accidental path structure.** F31 rejects rooted, parent-escaping, duplicate, and unexpected payload paths as well as missing/size/hash mismatches.
4. **Mutable coordination/diagnostic roots could theoretically be reparse points.** Identity/pre-write and runtime assertions reject reparse-point `StreetAdvisoryData`, `OpenClawState`, `PortableDiagnostics`, and `.portable-runtime` boundaries before writes proceed.
5. **Development planning documents were present in the build workspace.** They are retained outside the release tree; the appliance ships only operator/runtime documentation.
6. **Older regression assertions encoded obsolete hybrid or implementation-literal behavior.** Those assertions were modernized only where the current stronger invariant supersedes the old implementation; historical runtime/safety behavior remains covered.
7. **Top-level package closure depended on manifest semantics that could accept a mixed extraction.** The one-click verifier now compares the complete core payload set against the manifest and rejects extra/uninventoried core files.
8. **Release wording could drift independently across README/audit/feature coverage.** Current F31 docs were reconciled and a stale-path/version/placeholder scan is part of the final audit.

## Lifecycle coverage

The normative lifecycle matrix is `docs/PORTABLE-LIFECYCLE-F31.md`. It covers package extraction, USB identity, interrupted-transaction recovery, U1 refresh, U3 integrity, U5 repair, U4 certification, process/port preflight, USB health, launcher ownership, relocation, legacy F27 migration, USB-state binding, OpenClaw candidate validation/commit, Ollama readiness, managed context, Gateway readiness, dashboard/learning, shutdown/move, and explicit knowledge merge.

Each stage defines an invariant and at least three independent failure modes with guardrails. A later stage may not convert an unproven earlier invariant into a warning merely to continue startup.

## Frozen learning core

F31 portable hardening does not intentionally change Learner/Judge/Manager reasoning, evidence-admission semantics, agent personalities, governed-learning policy, or the content of existing knowledge. Final F30-to-F31 byte-diff review must flag any unexpected change outside the documented portable/release surfaces.

## Final release evidence

Final evidence is generated only after the release bytes are sealed. The release is considered offline-audited only when the actual ZIP is clean-extracted and independently proves all of the following:

- exact single F31 archive root and manifest closure;
- no rooted, escaping, duplicate, missing, extra, size-mismatched, or hash-mismatched core payload;
- canonical CRLF for all shipped BAT files;
- zero packaged Python cache artifacts;
- complete direct unittest suite passes from the clean ZIP extraction;
- F21-F31 portability lineage passes from the clean ZIP extraction;
- all 10 historical standalone regression scripts pass from the clean ZIP extraction;
- F30-to-F31 diff shows no unexpected learning-core change;
- final ZIP SHA-256 matches its checksum file;
- Base64 text transport decodes byte-for-byte to the same ZIP and SHA-256.

The physical acceptance test remains intentionally separate: run the certified USB on Windows computer A, complete a governed learning cycle, shut down, move the same drive to a compatible Windows computer B (including a different drive letter), boot without anything from computer A, verify that accepted learning traveled with the USB, and optionally perform an explicit U2/K merge back to the home installation. This Linux/offline environment cannot substitute for that hardware/Windows execution gate.
