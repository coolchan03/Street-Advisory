# Street Advisory v24.1 Audit

## Status

**Offline/source audit passed in the build environment. Windows-native and live OpenClaw/Ollama/USB/Pi certification remain target-machine gates.**

v24.1 is a narrow hardening release over v24.0. The audit was performed against the frozen v24.0 payload and the cumulative requirements established across the project: local-model routing, one-workflow/one-inference ownership, Learner/Judge/Manager independence, law-firm-pricing usefulness, evidence/provenance discipline, deterministic finance arithmetic, reviewed learning, recoverable state, portability, dashboard usability, structured reporting, feedback/outcome learning, and an isolated Pi/EDGE-LITE path.

No finite audit can prove that software is free of every possible bug. The release goal is therefore: **no known reproducible offline defect in the audited scope, fail closed when state cannot be proven, and make the remaining Windows/live boundaries explicit.**

## Defects and material inefficiencies repaired in v24.1

1. **Quoted diagnostic secrets could be partially exposed.** Credential redaction now consumes complete double-quoted JSON values and single-quoted PowerShell-style assignments before the unquoted fallback. Bearer/sk-key handling and shareable Windows-profile redaction remain.
2. **Diagnostic process-table failure was silently discarded.** Diagnostics now take one process snapshot, record why it is unavailable, and refuse to infer model-slot/topology state rather than causing hidden downstream recapture scans.
3. **Dashboard process telemetry had the same hidden-rescan pattern.** The dashboard now performs one process snapshot for model-slot/topology display and reports `UNKNOWN` on failure instead of silently rescanning.
4. **Read-only runtime check could terminate at process-table capture.** `F` now preserves API/config diagnostics, marks process-dependent status unavailable, performs no second process-table scan, and returns failure rather than fabricating a safe state.
5. **Live diagnostic log reads were unnecessarily strict.** Active operator/diagnostic text uses a UTF-8 shared reader with `FileShare.ReadWrite | FileShare.Delete`; immutable/completed artifacts retain the simpler direct read path.
6. **GPU inspection queried the whole CIM process table before filtering.** The Q5 GPU test now uses a server-side `Win32_Process` filter for `ollama.exe` / `ollama app.exe`.
7. **Cleanup used copy-on-append arrays and grouping objects in scalable paths.** Candidate/failure accumulation now uses `List<object>` and path uniqueness uses a case-insensitive `HashSet<string>` while retaining protected-root/reparse checks and the pipeline-free byte counter.
8. **Python regression bytecode cleanliness was not inherited by child Python processes.** The runner now sets `PYTHONDONTWRITEBYTECODE=1` in addition to outer `-B`, keeping the package bytecode-clean across the regression process tree.
9. **Web discovery could spend two extra provider calls after enough evidence was already discovered.** After two completed query pairs, discovery stops early when the preferred distinct-host target is already satisfied. The evidence minimum, preferred target, quality ranking, exact URL-once retirement, source-limited fail-closed behavior and dual-engine independence are unchanged.
10. **Current README audit links still pointed to a historical release.** Current-release documentation now points to v24.1 while historical audit files remain traceable.

## Suggestions evaluated but deliberately not applied

- **Parallel archive SHA-256 verification:** rejected. `ForEach-Object -Parallel` would drop Windows PowerShell 5.1 compatibility and can increase storage contention. The archive gate is safety-critical, hashes only affected referenced entries, and fails on the first mismatch.
- **Mass conversion of string `+` operations:** rejected as cosmetic churn. Short diagnostic strings are not a material CPU/RAM bottleneck compared with model inference, process discovery, file hashing and web calls.
- **Merging repeated `$apiHealth.Success` branches / removing explicit `[bool]` casts:** rejected where it would reduce clarity without measurable resource savings.
- **Possessive-regex rewrite:** rejected. .NET/PowerShell does not use Java-style possessive quantifiers such as `*+`; the reviewed report-number patterns are line-anchored and model output is bounded. No catastrophic-backtracking reproduction was found.
- **Externalizing every dynamic role prompt:** deferred. Stable policy already lives in guide/profile files; the remaining regular-cycle here-strings are controller-specific and interpolate bounded runtime state. Moving them would add template-file dependencies and interpolation failure modes without reducing model calls or memory materially.
- **Replacing intentional retry-state booleans with classes:** rejected where the state is local to one process and a conservative `true` value after an exception cannot authorize promotion. The change would add ceremony rather than safety.
- **Blanket removal of empty catches:** rejected. Many are disposal, optional probe, or race-tolerant cleanup paths. Core health/configuration boundaries are surfaced selectively instead.
- **Deleting historical v19/v21 retest scripts:** rejected. They are still invoked by broad/overnight/upgrade regression gates and are therefore permanent compatibility fixtures, not dead one-time artifacts.

## Requirement-fit audit

- **Truth/evidence first:** accepted knowledge still requires preserved evidence, normalized records, independent Judge review and Manager governance where required; URL retirement occurs only after validated completion.
- **Law-firm pricing usefulness:** objective pack, 1,080 built-in questions, Street School, deterministic finance engine, structured CSV ingestion, evidence matrix, revenue waterfall and executive decision brief remain scoped to law-firm pricing/profitability/economics.
- **Agent independence:** Learner synthesizes, Judge challenges logic/source fidelity, Manager governs promotion/coaching. Ambiguity cannot become approval.
- **Lenient model formatting:** controller normalizers extract bounded decisions from natural model prose; strict JSON is not required from the local model for core review routing.
- **Continuous methodology:** `scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve` remains controller-visible. Feedback is untrusted evidence for calibration, never direct knowledge authority.
- **Resource control:** one workflow lock, one inference slot, adaptive 32K/50K desktop context, bounded model output, bounded evidence, bounded retries, log rollover, prompt telemetry, web early-stop and source-exhaustion rotation.
- **Local/portable model routing:** default packaged alias remains `deepseek` / `deepseek:latest`; qualified alternate models and learner profiles remain explicit and reversible.
- **Windows/USB portability:** portable runtime selection, private state/model roots, integrity inventory, preview-first two-way sync and no-deletion/conflict preservation remain.
- **Pi/edge:** EDGE-LITE is opt-in with isolated state/model/context limits; full Pi controller equivalence is not falsely certified.
- **Dashboard:** one primary launcher, grid commands, agent chat/OpenClaw access, diagnostics, model qualification, learner replacement, portability/sync, structured data, reporting and feedback remain exposed without adding background services.

## Simplicity assessment

The package is intentionally modular rather than minimal-line-count. The largest file is the broad self-test; splitting it purely to reduce line count would add interfaces without changing runtime resource use. Runtime logic is already divided into focused libraries (telemetry, learning, review, finance, evidence, portability, methodology, reporting). The audit found no duplicate byte-identical payload files, no zero-byte files, no packaged `.pyc`/`__pycache__`, and no development-plan/temp/backup artifacts.

The guiding simplification rule for v24.1 is **remove repeated work and hidden state, not explicit safety checks**. Consequently, process snapshots and web discovery were reduced where redundant, while independent timeouts, provenance checks, path guards and review gates were retained.

## Verification boundary

This environment has Python but no Windows PowerShell 5.1, PowerShell 7 or Windows Ollama/OpenClaw runtime. Therefore the packaged native PowerShell suites cannot be executed here. Final target-machine validation remains:

1. `TEST-STREET-FOCUSED.bat`
2. one ordinary reviewed managed web cycle
3. dashboard `F` and `D` inspection
4. dashboard `T`
5. overnight certification for the declared exhaustive suite
6. physical USB/second-PC and Raspberry Pi tests when those deployment paths are used
