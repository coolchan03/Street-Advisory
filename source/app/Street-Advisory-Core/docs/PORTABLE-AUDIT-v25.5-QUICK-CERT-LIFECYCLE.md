# Street Advisory v25.5 Quick-Cert Progress / Failure-Closure Audit

## Scope
v25.5 audits the first complete physical Windows run of the v25.4 quick portability certification. That run proved the controller was no longer frozen: Stage 03 failed, Stages 04-11 still executed, and Stage 99 reported that no tracked child process remained. It also exposed five concrete defects/false-positive paths that are closed here before another overnight run.

## Physical v25.4 evidence and conclusions
1. **Continuation semantics worked.** Ordinary stage failures did not abort the controller. The run proceeded from failed Stage 03 through Stage 11 and final owned-process cleanup.
2. **Cleanup containment worked.** `99-OWNED-PROCESS-CLEANUP` reported all tracked children stopped and the kill-on-close Job Object recycled.
3. **Stage 03 failed only in the historical F103 Windows plugin-index guard.** Seven other selected regression modules passed. The F103 helper is compatibility coverage; normal v25.5 disposable startup does not copy/commit the historical full OpenClaw cache.
4. **Stage 06 was too broad and produced unrelated failures.** The v25.4 quick gate invoked the entire non-live self-test (150 PASS / 3 FAIL) even though the gate only needed the last-night deterministic Street/Louis/Caine truth-routing closures.
5. **Stage 08 had a real import defect.** `TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1` called `Assert-StreetPortableMediaIdentity` without sourcing `PortableSession.ps1`.
6. **Stage 10 exposed a namespace collision.** Current disposable OpenClaw used `%USERPROFILE%\SA\O`, while historical compatibility/recovery uses `%USERPROFILE%\SA\i-*`. A compatibility/synthetic path can leave the shared `SA` parent without the current ownership marker, correctly causing the current runtime to refuse it.
7. **Stage 11 still saw downstream residue after upstream failures.** The final checkpoint needed to scavenge provably owned current/retired disposable state and legacy USB temp before judging cleanliness, without deleting ambiguous user-owned paths.

## v25.5 remediation
- **Visible progress for every long child.** `Invoke-QuickChild` redirects stdout/stderr directly to per-stage files while the child runs, emits a heartbeat within about two seconds and every ten seconds thereafter, and reports elapsed time, hard watchdog time remaining, child-alive state, output byte counts, and the newest bounded log line.
- **Failure continuation remains evidence-first.** Ordinary non-zero exits are recorded and later independent stages continue. A timed-out child also permits continuation after Street proves its owned process tree is dead. Only unresolved owned-process containment enters quarantine.
- **Tighter quick-stage ceilings.** Regression closure 300s; production portable startup 1800s on the current quick harness; disposable OpenClaw 240s; Ollama/core boot 480s; final cleanliness checkpoint 180s. The overall wall-clock budget remains 45 minutes by default.
- **Stage 06 is now purpose-built.** `TEST-STREET-QUICK-TRUTH-ROUTING.ps1` runs six deterministic checks only: Louis ACCEPT/REVISE normalization, Caine PASS/FAIL normalization including the prior `entire chain must be failed` wording, and supported-vs-invented evidence contradiction checks. Ceiling: 90 seconds.
- **Stage 08 media identity import fixed.** `TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1` now sources `PortableSession.ps1` before calling `Assert-StreetPortableMediaIdentity`.
- **Current and legacy short paths are separated.** Current disposable OpenClaw now uses `%USERPROFILE%\SADV\O`. Historical `%USERPROFILE%\SA\...` paths remain compatibility/recovery-only. Long appliance/session IDs stay in JSON identity records rather than path names.
- **Safe interrupted-root recovery.** An empty unowned `SADV` root can be adopted because it contains no operator data and can only represent a mkdir-before-marker interruption. A non-empty unowned `SADV` root remains fail-closed.
- **Stale disposable scavenging.** Current `SADV\O` can be removed only with valid Street root/session ownership and a dead owner PID/start-time identity. The retired v25.4 `SA\O` slot is removed only when Street ownership can be proven. Arbitrary user `SA\O` content is neither claimed nor deleted.
- **Legacy synthetic cleanup no longer pollutes current startup.** Stage-6 compatibility scenarios prune their exact empty legacy `SA` parent after deleting their owned `i-*` test base.
- **Final portability checkpoint scavenges before judgment.** The checkpoint now cleans provably owned current disposable state, retired v25.4 disposable state, legacy USB OpenClaw temp, abandoned legacy caches, host temp sessions, one-click temp sessions, orphaned utilities, and Stage-6 scratch before evaluating host cleanliness.
- **F103 Windows helper hardened.** File replacement/unlink retries were lengthened for Win32 access/sharing violations 5/32/33; generated directories use same-volume `os.rename` semantics with retries instead of file-style replacement; SQLite connections use a 30-second busy timeout with bounded connect retry.
- **Final cleanup remains mandatory.** Kill-on-parent-close Job Object containment and `99-OWNED-PROCESS-CLEANUP` are preserved.

## Software verification before release sealing
- Targeted quick/portable regression set: 110/110 PASS after the physical-run closures.
- Whole behavioral regression inventory before resealing: 1,971 PASS, with only the two expected stale manifest/full-source seal checks failing after source edits.
- Sealed whole-program regression suite: 1,973/1,973 PASS.
- Sealed warnings-as-errors suite: 1,973/1,973 PASS.
- Historical standalone regression programs: 10/10 PASS.
- Preliminary ZIP fresh extraction: 1,973/1,973 PASS; warnings-as-errors 1,973/1,973 PASS; 10/10 standalone PASS. The final ZIP is rebuilt from the same tree after recording this evidence and is verified again before delivery.

## Certification boundary
The artifact environment can validate source/package/test contracts but cannot execute Windows PowerShell 5.1, the physical exFAT USB, the bundled Windows Ollama/OpenClaw executables, or Windows handle-release behavior. `RUN-STREET-v25.5-QUICK-CERTIFICATION.bat` remains the required physical pre-overnight gate. A physical PASS is required before another 8-hour overnight certification is worthwhile.
