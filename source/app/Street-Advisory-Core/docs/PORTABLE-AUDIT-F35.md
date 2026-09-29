# Street Advisory F35 Portable Architecture Audit

## Why F35 exists

F30-F34 proved that the remaining OpenClaw startup problem was not one missing special case; the compatibility layer itself had become too incremental. Native Windows runs successively exposed fallback-only selectors, `{value, Count}` wrappers, and then repeated `value.value.value...` wrappers. F35 therefore stops extending recursive wrapper interpretation and replaces the patch chain with a single focused compatibility boundary.

## Root cause fixed

The old code mixed two concepts: semantic OpenClaw configuration and PowerShell transport/serialization artifacts. Treating `{value, Count}` as a semantic list recursively allowed transport debris to become new semantic input on the next pass. F35 separates those concerns. A bounded iterative transport stage strips only exact `value`+`Count` shells (maximum depth 16); `Count` is required to be non-negative transport metadata but is never trusted as semantic array length. Only after unwrapping does the field-specific schema normalizer run. Optional malformed `imageModel`/`pdfModel` values are removed only from the isolated portable candidate; security-sensitive policy arrays remain fail-closed after transport cleanup. Compatibility must be idempotent before bundled OpenClaw validation. The authoritative USB config is committed only after the one validation authority passes.

## First-pass audit findings and implemented mitigations

1. **Recursive wrapper patch chain:** replaced with `OpenClawConfigCompatibility.ps1`, one focused compatibility module that separates bounded iterative transport unwrapping from semantic schema normalization; there is no `{value, Count}` recursion and no `Count`-equals-array-length assumption.
2. **Compatibility spread across general mutation code:** compatibility helpers moved out of `OpenClawConfigMutation.ps1`; model route/policy mutation stays separate.
3. **Multiple validation assumptions:** portable `AgentContextProfile` prepares the candidate; launcher policy worker owns idempotence + bundled validation + atomic commit.
4. **New F35 library could make U5 reject an F34 USB:** U5 now supports transactionally adding new application/control files when both old target and inventory record are absent.
5. **Half-known application state:** target/inventory XOR is rejected rather than guessed.
6. **New-file rollback:** U5 journal records `existedBefore`; rollback removes newly introduced files and restores old ones.
7. **Partial U5 backup residue:** backup failure before mutation cleans the incomplete backup and states that no control file changed.
8. **U5 inventory performance/visibility:** retained indexed inventory and periodic progress; no repeated 72k-record scans.
9. **PowerShell DLR risk introduced while implementing additive U5:** generic new-record list was replaced by a plain array; later audit also simplified U5 patch specs, root candidates, and startup cleanup errors.
10. **Misleading final diagnostic phase:** terminal FAIL now reports the original causal phase, not merely `cleanup`.
11. **Drive discovery D:-Z: assumption:** root resolver now enumerates ready fixed/removable Windows drives and still requires unique full identity.
12. **Relocation appeared frozen and did redundant work:** explicit relocation phase/progress, raw-text candidate prefilter, one traversal per state tree, location marker last.
13. **Hand-maintained “complete closure” was incomplete:** U5/U4 now derive the operational application closure from layout so new libraries, tools, dashboard scripts, managed agent guides/skills, and immutable runtime data cannot silently remain mixed-version.
14. **Obsolete `fitz` certification warning:** portable Python probes now use the preferred `pymupdf` import while application fallback remains compatible.
15. **Two persistence architectures still accepted by current startup:** current launcher accepts only USB-authoritative state; historical hybrid state is recovery input only.
16. **Unreadable giant BAT package verifier:** moved to focused read-only `VERIFY-STREET-RELEASE-PACKAGE.ps1`; BAT delegates one operation.
17. **Package checksum file was only checked for existence:** focused verifier now cross-checks manifest and `SHA256SUMS.txt` path/hash sets.
18. **Clean shutdown was not externally distinguishable from an abnormal stop:** F35 invalidates the previous safe-removal marker at startup and recreates it only after normal dashboard exit and successful owned-service/USB-session cleanup; the marker remains advisory and requires Windows Eject/Safely Remove Hardware.
19. **Remaining generic collections in the OpenClaw boot-policy validator added avoidable Windows PowerShell binder surface:** small error/agent-ID collections now use ordinary PowerShell arrays.
20. **Early diagnostic writes preceded the general reparse guard:** startup now rejects an existing `PortableDiagnostics` reparse point before invalidating the prior safe-removal marker or creating the first diagnostic file; the normal authoritative-root guard later rechecks all mutable roots.
21. **Package containment was lexical but did not explicitly reject an extracted junction/symlink before hashing:** the focused verifier now performs a read-only non-recursive-through-links directory walk and fails on any reparse point before manifest payload hashes are read. The path-separator prefix check also uses an explicit string separator rather than relying on a char overload.
22. **Windows relocation/U5 normalization still contained escape-like backslash assumptions:** normal Windows paths use one `\` character, while PowerShell single-quoted `'\\'` is two characters. F35 relocation and U5 normalization now use explicit `[char]92` / platform separator values rather than two-backslash string literals.
23. **Review-calibration path equality had the same PowerShell string/char hazard:** path trimming now uses `[IO.Path]::DirectorySeparatorChar` and `[IO.Path]::AltDirectorySeparatorChar`, preserving learner-scope semantics while removing the conversion risk.
24. **Source-validation and managed-web certification path handling had equivalent separator assumptions:** command paths are split with the cross-platform `[\\/]` pattern and certification-home comparisons trim explicit platform separator characters. These are path-handling reliability fixes only; they do not change evidence, learning, judge, manager, or promotion policy.

## Second-pass architecture checks

- **Operational closure scope:** derived closure is small application/control content only; it excludes Ollama model blobs, bundled runtime binaries, Street mutable state, OpenClaw mutable state, diagnostics, and `.portable-runtime`.
- **U1 state preservation:** existing USB-authoritative Street/OpenClaw state remains preserved during refresh; U2/K is the deliberate knowledge-exchange path.
- **U3 mutable boundaries:** ordinary diagnostics/runtime-state writes do not invalidate the immutable appliance inventory.
- **U4 trust boundary:** trusted current-package code attests USB code; USB verifier bytes do not certify themselves first.
- **Process safety:** unknown host processes/port owners are not killed by name.
- **Free-space/path safety:** state roots are contained/non-reparse/writable and reserve is checked before model work.
- **Context truthfulness:** timeout/failure cannot set launcher context-ready success.
- **Knowledge-sync concurrency:** sync uses the actual portable launcher lock path and refuses a live writer.
- **Learning core scope:** Learner/Judge/Manager decisions, evidence admission, promotion rules, personalities, and model-routing semantics are intentionally frozen. F35 additionally repairs path-separator handling in `ReviewCalibration.ps1` and `SourceValidation.ps1`; those changes affect path comparison/parsing only, not learning policy.

## Code-quality rules used for F35

- One module, one responsibility where possible.
- Prefer ordinary PowerShell arrays over generic collections in the small boot-control path.
- Derive file closure from package structure instead of duplicating filenames across U5/U4/tests.
- Do not repair security-sensitive unknown data by guessing.
- Optional malformed configuration may be dropped only when the owning schema makes the field optional and the isolated candidate is still validated by OpenClaw.
- No authoritative mutation before validation when a candidate/transaction boundary exists.
- Every long stage must either show progress or have a bounded supervisor; journaled mutation stages favor visible progress + recovery over unsafe blind termination.
- Historical compatibility tests assert safety intent and public invariants, not obsolete implementation literals.

## Evidence policy

Offline/package PASS means the packaged bytes passed the available archive/static/regression gates in this environment. It does not claim Windows PowerShell 5.1/OpenClaw/Gateway behavior has been physically executed here. Native Windows and two-computer USB continuity remain separate certification levels described in `PORTABLE-LIFECYCLE-F35.md`.


## Final offline release gate

The sealed F35 source tree must remain green at all three independent regression layers before packaging: **1057/1057** direct unittest cases, **179/179** F21-F35 portability-lineage cases, and **10/10** historical standalone regression programs with the terminal Stage-3 aggregate **PASS=101 FAIL=0**. The immutable core payload is **340 files** before `PACKAGE-MANIFEST.json` and `SHA256SUMS.txt`. The layout-derived U5/U4 operational application/control closure is **147 files / 4,075,640 bytes** and contains no models, bundled runtime binaries, Street/OpenClaw mutable state, portable diagnostics, or `.portable-runtime` coordination data.

These are Level-1/offline package claims only. Actual Windows PowerShell 5.1 execution through Gateway/dashboard and the physical computer-A -> computer-B learning-continuity run remain Level-2/Level-3 gates.
