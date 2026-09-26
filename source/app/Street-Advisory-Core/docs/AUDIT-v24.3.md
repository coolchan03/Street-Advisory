# Street Advisory v24.3 Audit

## Status

**Offline/source repaired and re-audited after the first real v24.2 Windows overnight run. Windows-native/live re-certification of the repaired payload is still required.**

v24.3 is a targeted Windows repair over v24.2. The v24.2 overnight system did its most important job: it preserved enough evidence to show that the build-environment checks had missed target-machine behavior. The real Windows run reached 24 stages but reported four failures, blocked the required live stages after installed-schema policy could not be verified, and then the overnight controller itself failed while producing its final coverage summary. v24.3 fixes those root causes rather than weakening the certification gates.

No finite audit can prove freedom from every bug. The v24.3 goal is narrower and testable: the exact Windows defects observed in v24.2 must have explicit regression protection; the overnight controller must not use known Windows PowerShell 5.1 generic-list binding hazards; the installed-schema check must be read-only/bounded; static assertions must describe the current architecture rather than historical labels; and the existing v24.2 managed-WebOnly/coverage/support-bundle design must remain intact.

## Root causes from the v24.2 Windows run

1. **Final-summary Windows PowerShell generic-list binding crash.** `Get-OvernightCoverageLedger` accumulated `List[object]` and returned it through `@($ledger)`. On Windows PowerShell 5.1 that pattern can reach the dynamic binder and raise `System.ArgumentException: Argument types do not match`. The same static audit identified other direct generic-list wrapping sites before the final crash.
2. **Empty root JSON array was not preserved.** The native release audit wrote `@()` through `Write-StreetJsonAtomic` and the resulting file was not `[]`. That is a real persistence-shape defect on the target PowerShell runtime.
3. **Installed-schema certification was too operationally heavy.** The focused `Schema` stage used the full context-profile synchronization path. A certification check that should be read-only could therefore wait on/mutate/restart OpenClaw and consumed the overnight outer ceiling without producing structured evidence.
4. **Process monitoring had an unbounded WMI/CIM dependency.** `Get-StreetProcessTable` used `Get-CimInstance Win32_Process` without an operation timeout. A slow CIM query inside monitored tooling could delay the monitor itself.
5. **Static preflight had stale assertions.** It treated nested chat/menu switches as duplicate main dashboard commands, expected historical Louis/Caine display terminology instead of Judge/Manager, searched old files for the Python probe, enforced obsolete role-size/quick-chat strings, and therefore blocked every live certification stage even though many underlying modern checks were healthy.
6. **Portable-sync warning lacked enough diagnosis.** The rehearsal safely completed with no state-loss evidence but its warning only said no positive knowledge-merge status was returned. v24.3 preserves fail-closed behavior while reporting the actual Knowledge status detail/skip/conflict fields when available.

## v24.3 repairs

1. **Windows generic-list safety is systematic.** Direct `@($genericList)`/equivalent binding risks flagged by the target-machine static audit are removed from the overnight coverage ledger, diagnostic prompt summary, Python resolver attempt summary and cleanup paths. Generic lists are converted while still lists with `.ToArray()`; places already converted to ordinary arrays are left as arrays.
2. **Empty root arrays serialize explicitly.** `Write-StreetJsonAtomic` detects an empty root `IList` and writes `[]` plus the normal newline instead of relying on Windows PowerShell 5.1 `ConvertTo-Json` collection behavior. Singleton/nested array-shape checks remain in the native release audit.
3. **Schema stage is read-only and bounded.** `TEST-STREET-FOCUSED.ps1 -Stage Schema` reads the installed configuration, runs bounded `openclaw config validate`, and checks route/efficiency/timeout policy without invoking the full context synchronization/mutation path or restarting Gateway. The overnight outer ceiling is reduced from 35 minutes to 10 minutes because the stage is now diagnostic rather than mutating.
4. **CIM process enumeration is bounded.** `Get-StreetProcessTable` applies `-OperationTimeoutSec 5` so a WMI/CIM provider stall cannot indefinitely block a monitoring pass.
5. **Current architecture is tested, not historical wording.** The static preflight now scopes option uniqueness to the main `switch($choice)`, covers all 50 current dashboard commands, expects Learner/Judge/Manager and Quick Manager presentation, resolves the Python probe from `HostAdapter.ps1`, and uses current neutral work-role boundaries.
6. **Native redirected-output reads are not falsely labeled UTF-8 violations.** Only the two known redirected native stdout/stderr `Get-Content -Raw` reads in the Python regression child are exempted; ordinary text-state reads remain subject to the explicit UTF-8 contract.
7. **v24.3 repair becomes a permanent focused gate.** `test_v24_3_overnight_windows_repair.py` is included in the default Operator Python subset. The default Operator expected suite count increases from 13 to 14.
8. **Historical/current release contracts are aligned to v24.3.** Upgrade rehearsal, native release identity, current README/BAT title and cumulative regression assertions use v24.3 while historical v24.2 audit/test filenames remain unchanged for traceability.
9. **v24.2 stability design is retained.** Exact managed WebOnly certification, stage containment, resume/fingerprint rules, coverage ledger, support bundle, diversified soak and fail-closed review routing are not removed or relaxed.

## Entire-program re-audit

- **Truth/evidence:** three-host minimum, completed-URL retirement, source-limited non-promotion, preserved fetched evidence and independent Judge/Manager review remain.
- **Law-firm pricing usefulness:** the 1,080 packaged questions, objective pack, deterministic finance engine, structured CSV workflow, waterfall/evidence matrix and executive decision brief remain focused on law-firm pricing/profitability/economics.
- **Agent independence / model leniency:** Learner synthesizes, Judge independently reviews, Manager governs promotion/coaching. Natural prose is normalized by the controller; strict model JSON is not required for core reviewer routing.
- **Review ambiguity:** unresolved Judge ambiguity is `REVISE`; unresolved Manager ambiguity is `FAIL`; ambiguity never approves.
- **Continuous methodology:** scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve remains controller-visible; feedback remains untrusted and cannot directly promote knowledge.
- **Resource discipline:** one workflow lock, one inference slot, STANDARD32K/EXTENDED50K desktop context selection, bounded output/evidence/logs/retries/timeouts, web discovery early-stop and checkpoint reuse remain.
- **State safety:** atomic writes, journal hashes/IDs, terminal history, reparse/path defenses and conflict-preserving sync remain.
- **Portability / EDGE-LITE:** default Windows `deepseek`/`deepseek:latest`, qualified model replacement, portable private roots and opt-in ARM64 EDGE-LITE remain separated.
- **Release cleanliness:** generated bytecode/development scratch is excluded; historical regression scripts that are still called by cumulative gates remain intentionally packaged.

## Efficiency / simplicity assessment

v24.3 does not add another daemon, model lane, retry loop or database. The main changes remove avoidable failure surfaces: a read-only Schema check replaces a mutation path, CIM has a finite provider timeout, generic-list conversions are explicit at Windows-sensitive boundaries, and static tests inspect the intended dashboard scope instead of scanning unrelated nested menus.

The large costs remain model inference, web provider calls, WMI/CIM enumeration and disk hashing. v24.3 therefore does not mass-rewrite short string concatenations, explicit booleans or stable prompt text for theoretical micro-optimization. It also does not parallelize safety-critical archive hashing because Windows PowerShell 5.1 compatibility and disk contention matter more than speculative speedup.

## Verification boundary / required rerun

The build environment cannot run Windows PowerShell 5.1/7 on the user's Windows installation, OpenClaw, Ollama/GPU inference or the live overnight path. The v24.2 run is **failure evidence**, not certification of v24.3. Do not resume the v24.2 run with the repaired payload.

Required target-machine order for v24.3:

1. extract v24.3 to a new folder;
2. run `TEST-STREET-FOCUSED.bat` and require Operator + Evolution PASS;
3. run one normal dashboard option-2 reviewed WebOnly cycle;
4. run `F` and `D`;
5. run `T`;
6. start a **fresh** `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` run;
7. upload `SUMMARY.txt`, `SUMMARY.json` and `SUPPORT-BUNDLE.zip` for any warning/failure/abort.
