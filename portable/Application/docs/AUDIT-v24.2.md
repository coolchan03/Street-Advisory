# Street Advisory v24.2 Audit

## Status

**Offline/source re-audit passed in the build environment. Windows-native and live OpenClaw/Ollama/USB/Pi certification remain target-machine gates.**

v24.2 is a bounded stability/certification release over v24.1. It does not redesign the Learner/Judge/Manager learning architecture. The audit concentrated on the two long-running paths most likely to expose operational problems: the managed WebOnly loop used by dashboard option 2, and the super-comprehensive overnight exam used as the final evidence collector.

No finite audit can prove that software or external OpenClaw/Ollama processes will never fail. The v24.2 design goal is stronger operational containment: **completed state survives, retries are bounded and classified, independent exam evidence continues after ordinary stage failures, and every incomplete or failed run leaves enough structured evidence to diagnose rather than guess.**

## Material stability changes in v24.2

1. **Exact managed WebOnly is now a required overnight stage.** `tools/TEST-STREET-MANAGED-WEB.ps1` invokes the real `RUN-STREET-UNATTENDED.ps1 -Mode WebOnly -Once` path with `CaineEvery=1` and an isolated `CertificationHome`. Street state, source history and run logs are redirected away from production learning state while real OpenClaw/Ollama/model routing is exercised.
2. **Managed-Web certification cannot fabricate success from source exhaustion.** A source-limited run is `WARN`/inconclusive. The required `managed-webonly` capability requires a real PASS from the initial exact stage or a later exact managed-Web soak stage.
3. **Web-loop failures are classified before retry.** Deterministic Python/governed-transport failures stop immediately; known transient infrastructure failures and unknown failures remain bounded by the existing consecutive-failure ceiling; terminal Manager semantic failures stop rather than burning three identical outer retries.
4. **Completed work remains checkpointed.** Existing work-journal behavior is retained: discovery/Learner output is not repeated merely because Judge/Manager routing or later promotion fails. v24.0 fail-closed ambiguous Judge -> `REVISE` and Manager -> `FAIL` behavior remains.
5. **The managed-Web certifier streams instead of buffering a live cycle.** It uses the existing same-console PowerShell child wrapper without `-Capture`, avoiding a large in-memory console string and avoiding an extra PowerShell window.
6. **Overnight child-stage processing is fail-contained.** Child failures, timeouts, malformed structured evidence and controller-side result-processing exceptions are persisted as stage FAIL evidence. Independent later stages continue. Only an inability to preserve certification state escalates to whole-controller abort.
7. **Resume evidence is fingerprint-bound and selected live checks are fresh.** Prior PASS/WARN evidence is reusable only for the exact payload fingerprint. Installed-schema policy, runtime readiness and the exact managed-Web stage re-run on resume rather than trusting stale external-state evidence.
8. **Optional deadline omissions no longer poison certification.** A repeated chat/long-context/managed-Web soak that simply does not fit before the requested deadline is not written as a certification SKIP. Initial required stages remain mandatory.
9. **A required capability coverage ledger gates PASS.** Required coverage spans package/release, Python, native PowerShell, schema/provider, Ollama/model/context/topology, real web, exact managed WebOnly, source governance, review routing, resume, PDF/regular learning, question governance, finance, feedback/reporting, diagnostics/privacy, cleanup, portability/sync, model qualification, controls, long context, live chat, EDGE-LITE and final handoff. Missing required capability coverage fails the exam even when no executed stage is marked FAIL.
10. **Handoff validates coverage, not just exit status.** Post-exam WebOnly cannot auto-start when `missingRequiredCoverage` is nonempty. The handoff still verifies run ID, release, completion time, exact stage rows, counts, timeouts, soak groups and child failure evidence.
11. **Morning diagnosis is packaged.** Every final exam writes coverage and problem indexes plus copied stage JSON and bounded failed/warning logs under `SUPPORT-BUNDLE`. A best-effort `SUPPORT-BUNDLE.zip` is created for upload; `CRASH.txt` is copied into the bundle on controller abort. Compression is never a certification dependency.
12. **Support evidence is not needlessly recompressed.** A final run can rewrite its summary as handoff state changes without rebuilding/recompressing the unchanged stage-evidence bundle multiple times. A new/resumed process rebuilds the bundle from authoritative stage files before marking it current.
13. **Soak coverage is diversified.** Every cycle repeats live self-test/runtime/diagnostics; live chat is added every second cycle, exact managed WebOnly every third cycle when the budget permits, and long context every eighth cycle. Ordinary failed cycles do not suppress later independent evidence collection.
14. **Historical regression contracts were updated without weakening them.** Old tests that intentionally pin the current release/operator-suite/fresh-resume surface now require the v24.2 behavior. A cumulative guard caught and prevented accidental assignment to PowerShell's automatic `$Matches` variable in the new coverage code.

## Entire-program requirement re-audit

- **Truth/evidence:** three-host minimum, completed-URL retirement, preserved evidence, source-limited non-promotion, independent review and fail-closed ambiguity remain.
- **Law-firm pricing usefulness:** the 1,080 packaged questions, objective pack, deterministic finance engine, structured CSV path, evidence matrix, waterfall and executive brief remain scoped to law-firm pricing/profitability/economics.
- **Agent independence:** Learner synthesizes; Judge independently challenges; Manager governs promotion/coaching. Natural prose is normalized by the controller; strict model JSON is not required for core routing.
- **Continuous methodology:** scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve remains controller-visible. Feedback remains untrusted evidence and cannot directly promote knowledge.
- **Resource discipline:** one workflow lock and one inference slot; normal 32K / extended 50K desktop context; bounded model output/evidence/log tails/retries; web early-stop; source-exhaustion rotation; no long managed-Web console capture; support ZIP built at most once per process evidence set.
- **State safety:** atomic files, work journal, exact hashes/IDs, bounded correction, terminal history, reparse/path checks and no-deletion/conflict-preserving sync remain.
- **Portability:** the normal Windows path, portable private roots/model store/sync preview and opt-in EDGE-LITE profile remain separated. Physical USB/second-PC and Pi hardware are not falsely certified by an offline suite.
- **Operator clarity:** one normal launcher remains. Focused Operator+Evolution is still the first target-machine gate; the overnight support bundle now makes failed evidence much easier to hand back for repair.

## Simplicity / efficiency assessment

v24.2 deliberately adds no new background service, scheduler, database, model call for planning, or second inference lane. The new certifier reuses the existing unattended controller and host adapter; the coverage ledger is derived from existing stage evidence. Safety checks, independent timeout scopes, provenance boundaries and reviewer gates are retained even where deleting them would reduce line count.

The largest runtime costs remain model inference, web provider calls, process discovery and file hashing—not short PowerShell string formatting. v24.2 therefore optimizes the high-cost paths (streaming live controller output, bounded retries, checkpoint reuse, optional soak budget decisions, evidence-bundle reuse) rather than mass-rewriting cosmetic expressions.

## Verification boundary

The build environment does not provide Windows PowerShell 5.1/PowerShell 7 on Windows, a live OpenClaw installation, the user's Ollama/GPU runtime, a second physical Windows host or Raspberry Pi. Those remain target-machine gates. The intended order is:

1. `TEST-STREET-FOCUSED.bat`
2. one ordinary dashboard option-2 reviewed WebOnly cycle
3. dashboard `F` and `D`
4. dashboard `T`
5. `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat`
6. upload `SUMMARY.txt`, `SUMMARY.json` and `SUPPORT-BUNDLE.zip` (or the bundle folder) when any stage warns/fails
7. physical USB/second-PC and Pi testing only when those deployment paths are used
