# Street Advisory v24.5 Audit

## Status

**Offline/source repaired and re-audited from the frozen v24.4 Web-loop baseline. Target-Windows live re-certification of v24.5 is still required.**

v24.5 is a bounded WebOnly stability/efficiency repair driven by the September 8 option-2 production log. v24.4 already fixed the expensive repeated Judge-routing failure and the parent/child Web outcome taxonomy. The remaining log-level problem was narrower: one DuckDuckGo bot-detection failure among eleven healthy search responses could still make the entire discovery cycle look like a global infrastructure failure, causing a full same-question retry even though the dominant condition was insufficient fresh evidence. A second inefficiency was that zero-host discovery always consumed the full three-query rescue wave even when the initial healthy discovery found no promising host at all.

No finite audit can prove freedom from every bug. The v24.5 goal is concrete: preserve all v24.4 truth/review/source safeguards while reducing false infrastructure retries and unnecessary search-provider calls.

## Root causes addressed

1. **Infrastructure classification was too sensitive.** The Web runner treated any infrastructure failure as sufficient to classify a source-short cycle as `WEB_SEARCH_INFRASTRUCTURE`. In the production example, 11 search attempts were healthy and one DuckDuckGo attempt returned a bot challenge; only two usable fresh sources were found. The root cause of the evidence shortfall was therefore not proven to be a global provider outage.
2. **Rescue discovery used a fixed maximum budget.** After three initial queries, both a zero-host result and a near-success result with one or two hosts could consume up to three rescue queries. Zero-host results are lower-yield and should not automatically spend the same provider-call budget as a question already close to the required three-host threshold.
3. **Diversity telemetry mixed candidate counts and host breadth.** Logs could show a candidate count that looked adequate while the final evidence set still had fewer distinct hosts. The underlying safety calculation was correct, but the operator-facing wording could be confusing.
4. **Some current operator copy still used historical Louis/Caine role labels.** Compatibility IDs and historical artifact/function names remain intentionally unchanged, but current workflow/status text should prefer Learner/Judge/Manager.

## v24.5 repairs

1. **Material infrastructure impairment classifier.** `Test-StreetWebSearchInfrastructureImpaired` now requires infrastructure failures to be material relative to healthy responses. A single failed provider call among many healthy responses does not define the whole cycle as infrastructure-failed.
2. **Minor provider failures remain visible.** If evidence breadth is still below three but healthy responses dominate, Street emits a provider warning and classifies the cycle as `SOURCE_POOL_EXHAUSTED` / `SOURCE_LIMITED`. Source history is not blamed, evidence rules are not weakened, and the topic rotates safely.
3. **True provider/runtime impairment still uses the v24.4 bounded retry path.** When failures are material, the child returns `TRANSIENT_INFRASTRUCTURE`; the first outcome preserves one same-question retry and a repeated outcome rotates rather than burning the general failure budget.
4. **Adaptive rescue-query budget.** `Get-StreetWebSearchRescueQueryBudget` returns zero rescue queries when the minimum is already met, one rescue query for zero-host initial discovery, and up to three rescue queries when one or two distinct hosts are already available. This reduces low-yield provider calls without lowering the three-host minimum.
5. **Distinct URL/host telemetry.** Search diversity now logs `freshCanonicalUrls` and `freshDistinctHosts` separately, plus cross-engine overlap, so the operator can see why the hard evidence gate passed or failed.
6. **Current role wording.** Current orchestration/status copy prefers Learner/Judge/Manager. Historical `street`/`louis`/`caine` IDs, file names, compatibility fields and legacy parsers remain intact to avoid migration risk.
7. **v24.4 review safety retained exactly.** Routing-only Judge completion transport failure + fail-closed -> `REVISE`; routing-only Manager completion failure -> `FAIL`; no acceptance/promotion can be inferred from missing routing output.
8. **Semantic rejection retained.** One bounded Learner repair is still the maximum. If the memo remains substantively invalid, it is preserved/rejected/rotated with no knowledge promotion and no general failure-streak increment.
9. **Source exhaustion retained.** At least three fresh distinct hosts remain mandatory. Completed canonical URLs stay retired; Street never un-retires evidence or fabricates breadth to keep a loop moving.
10. **Permanent regressions and overnight visibility.** `test_v24_5_web_stability.py` is included in the normal focused Operator gate, which now requires 16 Python suites. The overnight exam includes explicit stage `04M-V24.5-WEB-STABILITY` in addition to the cumulative Python regression stage.

## Entire-program re-audit

- **Truth/evidence:** minimum three fresh distinct hosts, source provenance, completed-URL retirement, source-limited non-promotion, preserved fetched evidence and independent review remain intact.
- **Law-firm pricing focus:** the protected built-in 1,080-question objective bank remains unchanged; the objective pack, deterministic finance engine, structured-data workflow, executive brief and evidence matrix remain focused on law-firm pricing/profitability/economics.
- **Agent independence / model leniency:** Learner synthesizes, Judge independently reviews, Manager governs promotion/coaching. Natural prose is normalized by the controller; strict model-side JSON is not required for core review semantics.
- **Review ambiguity:** unresolved Judge routing -> `REVISE`; unresolved Manager routing -> `FAIL`; routing-only completion transport failure gets the same conservative defaults. None can approve.
- **Methodology / feedback:** scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve remains controller-visible. Feedback is untrusted evidence and cannot directly promote knowledge.
- **Resource discipline:** one workflow lock, one inference slot, STANDARD32K/EXTENDED50K desktop context selection, bounded evidence/output/logs, checkpoint reuse, early discovery stop, adaptive rescue budget and finite retry ceilings remain.
- **State safety:** atomic writes, work-journal checkpoints, package fingerprints/hashes, reparse/path guards and conflict-preserving portable sync remain.
- **Overnight stability:** v24.3 Windows repairs and v24.4 exact managed-Web outcome handling remain; v24.5 adds explicit regression visibility for provider-impairment/rescue-budget behavior.
- **Portability / EDGE-LITE:** default Windows `deepseek` / `deepseek:latest`, qualified replacement models, private portable roots and opt-in ARM64 EDGE-LITE remain separated.
- **Release cleanliness:** generated bytecode, temp/backup files, zero-byte files, byte-identical duplicate payloads and hard-coded user-profile paths are prohibited by the freeze audit.

## Efficiency / simplicity assessment

v24.5 adds no daemon, model lane, database or background scheduler. It adds two small deterministic helper functions and uses them at the existing discovery decision boundary. The important savings are external-resource savings rather than cosmetic PowerShell micro-optimizations: a low-yield zero-host topic no longer automatically spends all rescue queries, and one provider blip among many healthy responses no longer forces an unnecessary full same-question research retry.

The system deliberately retains independent timeouts, provenance checks, review gates, journal stages, URL retirement and the three-host minimum. Those are safety boundaries, not removable duplication.

## Live evidence and verification boundary

The September 8 v24.4 Windows log is useful live evidence that the v24.4 Judge routing repair works: routing-only transport failure failed closed to `REVISE`, resumed at `revision-needed`, and did not increment the old general failure streak. That log is **not** live proof of the new v24.5 provider-impairment or rescue-budget behavior.

This build environment cannot execute the user's Windows PowerShell/OpenClaw/Ollama/GPU stack. Required target-machine order for v24.5:

1. extract v24.5 to a new folder; do not resume an older payload's unattended/overnight process;
2. run `TEST-STREET-FOCUSED.bat` and require Operator + Evolution PASS (16 Operator Python suites, 31 native Evolution cases);
3. run dashboard option 2 for several cycles and watch source-limited/provider/reviewer outcomes;
4. run `F` and `D`;
5. run `T`;
6. start a fresh `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` run;
7. upload `SUMMARY.txt`, `SUMMARY.json` and `SUPPORT-BUNDLE.zip` for any warning/failure/abort.
