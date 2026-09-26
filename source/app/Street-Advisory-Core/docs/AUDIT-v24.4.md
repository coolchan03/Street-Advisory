# Street Advisory v24.4 Audit

## Status

**Offline/source repaired and re-audited from the v24.3 Windows overnight-repair baseline. Target-Windows live re-certification of v24.4 is still required.**

v24.4 is a bounded WebOnly reliability repair driven by production dashboard-option-2 logs. Those logs showed that source rotation, fetched evidence preservation, Learner synthesis and checkpoint resume were working, but two retry boundaries still wasted expensive work: a routing-only Judge completion transport failure could escape the fail-closed path and trigger another full Judge attempt; and the web child returned generic failures that caused provider/runtime trouble and a terminal post-repair semantic rejection to share the outer `UNKNOWN_BOUNDED` retry policy.

No finite audit can prove freedom from every bug. The v24.4 goal is concrete: preserve the three-host/source-retirement and independent-review safety rules while making reviewer-routing completion and web-result scheduling deterministic, bounded and cheap enough for unattended/overnight operation.

## Root causes from the production WebOnly logs

1. **Routing-only completion transport was outside the fail-closed default.** `Complete-StreetLouisDecisionFromReview` and `Complete-StreetCaineGateFromReview` conservatively defaulted only after a successful routing-only turn returned ambiguous text. If the routing-only transport itself failed, the helper returned an invalid normalization and `PendingWeb.ps1` threw. The outer unattended controller then retried the preserved learner-complete work, consuming another reviewer turn.
2. **Web result taxonomy was too coarse at the parent boundary.** `RUN-STREET-WEB-RESEARCH.ps1` logged `WEB_SEARCH_INFRASTRUCTURE` and post-repair substantive rejection, but the parent work loop saw only a non-success pointer/exit and could collapse both into an exception. The unattended controller therefore classified them as generic bounded failures.
3. **Terminal content rejection was treated like infrastructure.** A real-source Learner memo that still failed the production substance/provenance gate after its one allowed repair could cause another complete search/fetch/model attempt instead of being preserved, rejected and rotated.
4. **Provider trouble consumed the same failure budget as content/reviewer trouble.** A DuckDuckGo challenge or similar runtime/provider failure could contribute to the three-consecutive-failure controller stop even though source history and application state were healthy.
5. **Managed-Web certification needed to understand the new safe non-commit outcomes.** Source-limited was already WARN/inconclusive, but semantic rejection or bounded transient infrastructure would otherwise appear as a false hard stage failure even though the controller behaved correctly. They are now WARN/inconclusive; final required coverage still needs a real managed-Web PASS.

## v24.4 repairs

1. **Judge routing-only transport fails closed to REVISE.** When `-FailClosed` is active and the small decision-completion turn itself fails, the helper emits a valid `REVISE` normalization with `ROUTING_TRANSPORT_FAILURE`, records `RoutingSource=fail-closed-completion-transport`, and never infers acceptance. The preserved full Judge review text remains auditable.
2. **Manager routing-only transport fails closed to FAIL.** The analogous Manager gate emits valid `FAIL`; promotion cannot be inferred from missing/failed routing completion.
3. **Full reviewer transport failures remain real failures.** v24.4 does not hide failure of the substantive Judge/Manager review itself. Only the optional routing-only completion boundary gets the conservative default.
4. **Web result pointers carry `outcomeClass`.** The child now exports one of `SUCCESS`, `SOURCE_LIMITED`, `TRANSIENT_INFRASTRUCTURE`, `SEMANTIC_REJECTED`, `STOPPED`, or `FAILURE`. Parent scheduling no longer reverse-engineers retry policy from prose.
5. **Semantic rejection rotates immediately.** After one bounded substantive repair, a still-invalid memo becomes `SEMANTIC_REJECTED`; its work item/report/evidence are preserved as rejected, no knowledge is promoted, the question advances, and the outer consecutive-failure streak is not incremented.
6. **Transient provider/runtime retry is bounded per question.** `TRANSIENT_INFRASTRUCTURE` persists a per-question retry counter. The first outcome preserves the reserved work for one same-question retry; the second cancels that attempt and rotates to another question. Source history is not blamed or weakened.
7. **Source exhaustion is intentionally unchanged.** `SOURCE_POOL_EXHAUSTED` remains `SOURCE_LIMITED`; Street still requires at least three fresh distinct hosts and never un-retires completed URLs just to keep a loop moving.
8. **Unattended logging reflects scheduling outcomes rather than fake failures.** Semantic rejection and bounded transient outcomes use the normal successful controller path, so they do not burn the three-consecutive-failure stop budget.
9. **Managed-Web overnight certification is less flaky without becoming permissive.** Source-limited, semantic rejection and transient infrastructure are WARN/inconclusive when the isolated controller handled them safely. The overnight capability ledger still requires a real PASS from the exact managed WebOnly path before final certification can pass.
10. **Permanent regressions added.** `test_v24_4_web_loop_repair.py` covers the new taxonomy and scheduling behavior. Native Evolution adds Judge/Manager routing-transport fail-closed cases; the native Evolution gate now requires 31 cases. The default Operator gate now requires 15 Python suites.

## Entire-program re-audit

- **Truth/evidence:** the minimum three fresh distinct hosts, exact completed-URL retirement, preserved fetched evidence, source-limited non-promotion and independent review remain intact.
- **Law-firm pricing usefulness:** the 1,080 packaged questions, objective pack, deterministic finance layer, structured-data workflow, evidence matrix and executive brief remain focused on law-firm pricing/profitability/economics.
- **Agent independence / model leniency:** Learner synthesizes, Judge independently reviews, Manager governs promotion/coaching. Natural prose is controller-normalized; strict core reviewer JSON is not required.
- **Review ambiguity:** unresolved Judge routing is `REVISE`; unresolved Manager routing is `FAIL`; routing-only transport failure now receives the same conservative semantics. None can approve.
- **Continuous methodology:** scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve remains controller-visible; feedback remains untrusted and cannot directly promote knowledge.
- **Resource discipline:** one workflow lock, one inference slot, STANDARD32K/EXTENDED50K desktop context selection, bounded evidence/output/logs, early web-discovery stop, checkpoint reuse and finite retries remain. v24.4 specifically avoids repeat Judge/Manager turns and repeat full web cycles where the outcome is already terminal.
- **State safety:** atomic writes, governed work journal, fingerprints/hashes, reparse/path defenses, fail-closed transitions and conflict-preserving sync remain.
- **Overnight stability:** v24.3 Windows repairs remain; v24.4 additionally makes exact managed-Web certification distinguish safe inconclusive outcomes from defects while still requiring actual capability PASS evidence.
- **Portability / EDGE-LITE:** default Windows `deepseek` / `deepseek:latest`, explicit qualified model replacement, portable private roots and opt-in ARM64 EDGE-LITE remain separated.
- **Release cleanliness:** no generated bytecode/development scratch is intended in the frozen package; historical compatibility regression scripts remain only where still invoked by cumulative gates.

## Efficiency / simplicity assessment

v24.4 does not add another daemon, model lane or database. It removes expensive retry ambiguity by putting a small explicit outcome vocabulary at the web-child/parent boundary and using two persisted fields for the one allowed infrastructure retry. This is materially cheaper than retrying model work and easier to audit than a growing list of prose regexes.

The system deliberately retains independent timeouts, provenance gates, journal stages, reviewer independence and the three-host minimum. Those are safety boundaries, not removable duplication.

## Verification boundary / required target-machine run

This build environment cannot execute the user's Windows PowerShell 5.1/7, OpenClaw providers, Ollama/GPU model or real overnight workload. The production v24.2 logs are defect evidence, not v24.4 certification.

Required target-machine order for v24.4:

1. extract v24.4 to a new folder; do not resume a v24.2/v24.3 run with the new payload;
2. run `TEST-STREET-FOCUSED.bat` and require Operator + Evolution PASS (15 Operator Python suites, 31 native Evolution cases);
3. run one ordinary dashboard option-2 WebOnly cycle and inspect whether reviewer/provider failures use the new bounded outcomes;
4. run `F` and `D`;
5. run `T`;
6. start a fresh `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` run;
7. upload `SUMMARY.txt`, `SUMMARY.json` and `SUPPORT-BUNDLE.zip` for any warning/failure/abort.
