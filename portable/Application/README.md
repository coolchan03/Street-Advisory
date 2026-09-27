# Street Advisory Core v25.9

## F128 Low-Memory Startup Alignment

F128 closes the physical Stage 08 failure where a 15.8-GiB host with 0.6 GiB free RAM was rejected before Ollama/Gateway startup. `HostProfile.ps1` now mirrors the newer reliability-kernel policy: LOW available memory is advisory, forces a 16K portable context, and emits top-memory-consumer diagnostics; only the adaptive CRITICAL tier fails closed after a short bounded re-measure window. The private Ollama child receives the enforced `STREET_ADVISORY_HOST_CONTEXT_CAP`, `OLLAMA_NUM_PARALLEL=1`, and `OLLAMA_MAX_LOADED_MODELS=1`. Focused Stage 08 copies the updated HostProfile onto the USB before retest. Control identity is `v25.9-F128`.

## F127 Stability / Physical-Retest Hardening

F127 preserves the F126 source-gate repair and addresses the remaining real Windows/USB risks discovered during the post-audit review and the next physical Stage 08 run. Focused quick-history selection is now portable-instance-aware; older F125/F126 summaries without an instance ID are accepted only through the temporary same-root compatibility path. The observed `gateway-controller-start` timeout is now visible inside the worker through `gateway-readiness-wait` progress with bounded process/stdout/stderr evidence, and focused Stage 08 permits one clean retry only for recognized transient Gateway failures. Deterministic port/config/permission/executable failures still stop immediately. Port collisions include owner PID/name/path where Windows can resolve them, and host RAM/commit/admission state is printed before runtime startup.

Full production certification no longer stops before the UI boundary: after Street/Louis/Caine core turns pass, it launches the normal dashboard initialization path in first-menu smoke mode, verifies the existing nonce/PID/process-start handshake, then exits cleanly and proceeds through ordinary owned-service cleanup. Focused Stage 08 remains intentionally narrow and does not open the dashboard.

## F126 Source-Gate Closure

F126 fixes the F125 physical Stage 08 source-gate failure caused by a local `$host` assignment in `Get-StreetPortableOwnedOllamaGuard`. PowerShell treats `$host` and automatic `$Host` as the same variable, so the local is now `$endpointHost`; a focused regression permanently checks the private Ollama guard for this collision. F126 preserves the F125 focused deadline, private Gateway route proof, non-queueing Street turn, cross-agent quiescence, and later full Street/Louis/Caine certification.

## F125 Focused Retest Hardening

F125 retains F124 exact private-Ollama identity and adds fail-fast inference-lane/mutex preflight, a shared focused deadline beneath the outer controller, bounded focused policy/Ollama/Gateway budgets, a private Gateway `/v1/models` agent-route proof, non-queueing certification turns, and mandatory inference-lane quiescence between agent turns. Focused retest still runs Street only; the later full production certification retains Street, Louis, and Caine and now proves all three routes before execution.

## F122 Focused Quick-Retest Harness

F122 keeps the F121 operational runtime identity (`v25.9-F121`) because no production runtime behavior is changed by this harness-only update. The quick controller now supports `-RetestLastFailure` and `-OnlyStage`, records focused-retest metadata in its summary, and stops the portable follow-on chain when stage 08 fails. The top-level `RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat` is the one-click path for iterating on a single physical failure.


F121 closes the last observed physical quick-cert failure after F120. The portable startup adaptive validator deadline is now capped at the lower-level OpenClaw validator contract of 300 seconds, while the outer policy-worker deadline remains separately adaptive. The policy worker also clamps its received validation value to 30..300 seconds before schema/candidate calls, providing a second fail-safe against future contract drift. The quick regression suite asserts both boundaries and the F121 runtime build echo.

## F120 Re-audit Closure

F120 hardens the comprehensive/overnight admission model and OpenClaw plugin startup policy after a fresh audit of the sealed F119 ZIP. Soak-cycle admission sums the actual maximum child watchdog ceilings for every due stage and preserves the mode-specific final reserve atomically; the real 1.5-hour Diet controller is admitted against its full 105-minute supervisor ceiling plus the same reserve. Cold `plugins list` failure/timeouts are diagnostic-only and no longer force core-only mode before the first Gateway attempt. Positive known-broken plugin/peer-link evidence still fails closed into the isolated core-only path, while ordinary unavailability lets OpenClaw perform its own bounded convergence/retry flow.

---

## F117 Reparse-Safe Disposable OpenClaw Cleanup

F117 fixes the physical F116 cleanup failure caused by legitimate npm/OpenClaw reparse points inside a verified Street-owned disposable session. The session cleaner now performs a no-follow traversal, permits deletion only for known generated `npm`, `plugin-skills`, or `node_modules` link surfaces, deletes the link object rather than its target, and preserves the hard failure for unknown reparse points. This removes the stale-session cascade that caused Quick stages 08/09/10/11 to fail together.

## F116 Overnight Portability Soak Hardening

F116 makes the existing Super Comprehensive Overnight controller the authoritative long-duration portability exam. It adds exact production USB restart proof during soak (cycle 1 and every third portable cycle), a mandatory exact final production startup, per-checkpoint operational-control hash attestation and durable direct-USB state persistence probes, nested portable child watchdogs with owned-process cleanup/evidence, and realistic final-stage time reservation. The lightweight portable checkpoint always runs after a repeated production startup so cleanup, identity, integrity, free space, quiescence and host cleanliness are verified after the real launch. No new version-specific test module is added; regression coverage is folded into the existing certification/portability suites.

---

## F114 Whole-Program Simplification / Hardening

F114 preserves the v25.9 portable architecture and removes avoidable implementation hazards found in a package-wide audit. The production certification canary is also made release-grade: fresh per-attempt sessions, explicit `thinking=off`, bounded CLI/parent deadlines, exact assistant-output marker parsing, one retry only for recognized transient live failures, and single-line bounded diagnostics for any final failure. PowerShell automatic-variable collisions are removed and permanently guarded; owned Ollama receives child-only environment overrides through `ProcessStartInfo` rather than a parent-environment mutation window; IPv6 loopback is emitted as `[::1]:port`; bounded Ollama/OpenClaw HTTP probes read complete responses instead of assuming one `Read()` fills a buffer; and bounded PDF/ledger reads likewise tolerate partial `FileStream.Read()` results. No second OpenClaw/Ollama portability stack is introduced.

The release remains deliberately defensive around removable-media identity, reparse points, atomic state, process ownership, rollback, cleanup, and `SAFE-TO-REMOVE`; those controls are complexity required by the portability contract rather than duplicate feature code. Historical regression modules/docs remain packaged where cumulative certification references them.

---

# Street Advisory Core v25.9
F112 quick-cert consistency closure: the quick freshness decision now hashes the exact layout-derived operational closure in-process using the same package/USB mapping U4 verifies, then rechecks after U5 before U4. Handoff probes also require the explicit PASS token rather than trusting process exit code alone. This prevents a stale runtime file from being incorrectly classified as current and turning the next U4 into another one-file mismatch.

### F110 quick-certification budget closure

The physical F109 USB run proved the authoritative F109 runtime was actually executing and reached successful Ollama inference plus managed-context refresh, but the package-side Stage 08 watchdog expired at 720 seconds while the healthy EXTREME-speed exFAT startup was still progressing. F110 preserves the F109 runtime bytes, raises only that outer Stage 08 ceiling to 1800 seconds, and skips the write-heavy U5 rewrite when exact pre-start handoff hashes already prove the USB control closure is current. U4, package-to-USB handoff attestation, the F109 runtime-build echo, inner service watchdogs, and owned-process cleanup are unchanged and remain mandatory.


F108 physical quick-cert closure: production USB startup now rebinds and self-attests the already package-hashed PortableEphemeralOpenClaw implementation immediately before disposable-session creation, closing runtime function-provenance/shadowing gaps that could resurrect retired SADV behavior. The portable session validator also accepts the current schema-3 disposable owner record.

StreetAdvisoryData remains the durable portable intelligence authority. OpenClaw session/cache and host TEMP/TMP are disposable execution state and are never synchronized as Street memory.

v25.9 replaces fixed host work slots with short unique per-run leaves under `%LOCALAPPDATA%\StreetAdvisoryAI\work`: OpenClaw uses `O\s-xxxxxxxx` and TEMP/TMP uses `T\t-xxxxxxxx`. Each leaf owns itself with a durable identity record. Stale leaves can be scavenged independently only after ownership and dead-process identity are proven.

The quick control-layer freshness probe is non-destructive and repair-aware: mismatch flows into U5 repair and U4 verification rather than aborting before remediation.

F106 also makes the quick package gate extraction-repair-aware. A missing standalone release verifier can be restored from the exact adjacent ZIP or the root plain-text source bundle only after manifest size/SHA-256 validation; existing verifier files are never overwritten, and the restored file must then pass the ordinary whole-package verifier before any later package code runs.

Historical one-file-per-release regression clutter remains consolidated into purpose-based test modules plus `tests/regression-index.json`. The stable operator entrypoint is `RUN-STREET-QUICK-CERTIFICATION.bat`.

Current audit: `docs/PORTABLE-AUDIT-v25.9-PER-RUN-WORK-SESSIONS.md`. Internal compatibility identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

# Street Advisory Core v25.2

## F104 Overnight Portable Self-Preparation / Stability
F104 makes the Super Comprehensive Overnight portable lane actively recover or create its target appliance before downstream certification. New stage `10Y-PORTABLE-PREPARATION` tries bounded U5/U4 repair/certification first; if that is insufficient, it escalates transactionally through U1 full refresh/create, U3 full verification, then U5/U4 again. Recovery attempts preserve independent stdout/stderr evidence and an initial failure does not remain a false terminal failure if the later controlled fallback succeeds.

Timeouts use Street-owned process-tree containment and no later portable mutation is allowed until timed-out children are confirmed stopped. A new destination is never guessed: existing portable identity may be resolved automatically, while first-time creation requires an explicit `-PortableRoot`. If preparation cannot establish a trustworthy appliance, exact production startup is skipped, independent regular evidence continues, and broad portable diagnostics continue whenever an exact identity can still be proven. The final overnight summary surfaces actionable preparation requirements.

Current F104 audit: `docs/PORTABLE-AUDIT-F104-OVERNIGHT-PORTABLE-SELF-PREPARATION.md`. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

# Street Advisory Core v25.2

## F103 OpenClaw Core-Only Plugin-Index Isolation
F103 closes the physical F102 Gateway timeout caused by stale managed-plugin metadata that survived the existing `plugins.enabled=false` core-only fallback. The runtime itself remains Street's **USB-bundled OpenClaw**; the pinned `OpenClaw-USB-Portable` GitHub source is a portable-environment model/provenance reference, not the runtime executed at launch.

For exFAT sessions, Street now guards only the verified host-local disposable OpenClaw working cache. Core-only entry strips retired `plugins.installs` from the isolated config, snapshots and suppresses the managed-plugin index, and temporarily renames the local generated `npm` plugin tree so stale peer links cannot be audited during core startup. A recovery marker makes the operation crash-recoverable. Cleanup restores the exact prior rows/files after child processes are quiescent and **before** local state may be committed back to USB; unexpected concurrent changes fail closed and prevent commit. Authoritative USB plugin metadata is never directly edited by this guard.

Current F103 audit: `docs/PORTABLE-AUDIT-F103-OPENCLAW-CORE-ONLY-PLUGIN-INDEX-ISOLATION.md`. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

# Street Advisory Core v25.2

## F102 F101 Re-Audit Closure
F102 re-audits the final F101 ZIP and closes additional cross-file lifecycle defects in the portable diagnostic/failure-bank workflow. Wrong-media retests preserve the prior actionable failure pointer until exact imported-receipt identity is trusted; real child stages marked `NOT_TESTED` after `UNSAFE_STOP` remain selected for the next failed-only retest; and P00-P03 safety/meta rows cannot become false failure targets.

One-click still permits only one automatic launch retry, but a new failure after that retry receives a final evidence collection sweep. Clean launch-ready recovery and launch-ready-with-residual-failures have distinct controller exit codes. Timeout cleanup now treats cleanup exceptions, unknown captured-descendant identity, or surviving captured descendants as unresolved containment and therefore `UNSAFE_STOP`. The re-audit also caught and fixed a PowerShell comma omission while registering the F102 regression itself before release sealing.

Current F102 audit: `docs/PORTABLE-AUDIT-F102-F101-REAUDIT-CLOSURE.md`. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

## F101 F100 Deep Audit Closure
F101 audits the new F100 one-click diagnostic/failure-bank workflow across file boundaries rather than trusting its original green suite. The shared portable child runner now accepts the diagnostic controller's bounded long-stage timeouts, preserves timed-out child output, confirms identity-safe timeout containment, and exposes unresolved containment so the diagnostic stops later child execution as `UNSAFE_STOP`.

USB diagnostic mirroring now requires fully trusted exact appliance identity, including reconciliation with the imported receipt during failed-stage retest. Successful runs clear the active `LAST-FAILED-RECEIPT.json` pointer. Diagnostic details and captured child stdout/stderr use Street's established secret redactor. A stage that merely recovers on retry is reported as `RECOVERED_ON_RETRY`, distinct from a stage actually repaired automatically. Evidence-root selection proves writability before choosing LOCALAPPDATA/TEMP, and the root retest BAT owns the only pause.

Current F101 audit: `docs/PORTABLE-AUDIT-F101-F100-DEEP-AUDIT-CLOSURE.md`. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

## F100 Portable Diagnostic / Failed-Stage Retest
F100 adds a portable repair/debug loop without weakening the existing package and exact-USB identity safety gates. After those gates pass, ordinary one-click failures enter `tools/RUN-STREET-PORTABLE-DIAGNOSTIC.ps1`, which continues every still-safe portable check, classifies failures, and writes host plus USB `PORTABLE-FAILURES-LATEST` receipts. A bounded automatic repair may return control to the normal one-click path for a single retry.

`RETEST-LAST-PORTABLE-FAILURES.bat` reads the latest failure bank, re-proves the safety gates fresh, and reruns only unresolved portable targets plus explicit prerequisites. Unknown targets fail closed. A focused retest is not final certification; the Super Comprehensive Overnight exam remains the broad final regression/soak gate. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

Current F100 audit: `docs/PORTABLE-AUDIT-F100-DIAGNOSTIC-RETEST-LOOP.md`.

---

## F99 Handoff Cache Attestation Closure
F99 repairs the exact F98 physical one-click failure where `START-STREET-PORTABLE.ps1` required `Application/lib/PortableOpenClawCache.ps1` but `ASSERT-STREET-PORTABLE-HANDOFF.ps1` omitted that file from its critical attestation receipt. The attestor now hashes the cache module from the current verified package and proves the USB copy before launch. The F99 regression also compares the startup-required handoff set against the attestor set so future required-control additions cannot silently outrun the receipt.

The F98 exFAT OpenClaw working-cache architecture is otherwise unchanged. Internal package identity remains `AUTO-REMEDIATED-F83-PORTABLE`.

---

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F83-PORTABLE` — deep-audit closure for both Diet Comprehensive and Super Comprehensive certification.

F83 makes the certification harness truth-preserving: expected admission refusals are BLOCKED rather than crashes; Diet support packaging snapshots individual files and excludes its live D98 redirects; Super checks admission before portable-media access, protects bootstrap, runs the exact USB production startup as mandatory stage `10A`, preserves `10P` as the broader component/failure catalog, and soaks Regular/Portable lanes independently.

Current audit: `docs/PORTABLE-AUDIT-F83-CERTIFICATION-HARNESS-DEEP-RESEARCH.md`. Root source bundle: `Street-Advisory-F83-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt`.

---

# Historical F80 release notes

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F80-PORTABLE` — F79 self-consistency baseline plus the F80 approximately three-hour Diet Comprehensive certification.

Root `RUN-STREET-DIET-COMPREHENSIVE.bat` defaults to `Both` mode and a three-hour wall-clock budget. Its highest-value portable gate runs the actual USB `START-STREET-PORTABLE.ps1 -CertificationMode` production state machine, including the policy worker/OpenClaw validation path that the historical Stage 4 approximation did not execute. Certification mode skips only the interactive dashboard and proves a real Street agent marker before falling through the normal cleanup/safe-removal path.

Mandatory diet evidence covers package/source integrity, active-owner admission, portable identity/U5/U4/host/handoff/exact startup/follow-up, broad static and fresh live Street/Louis/Caine/web/PDF checks, evolution/resume, reliability/chaos, and final runtime/source/package rechecks. More expensive full-regression/WebOnly/chat/context/repeat-startup stages consume only remaining budget.

The package root contains `Street-Advisory-F80-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text. Current audit: `docs/PORTABLE-AUDIT-F80-DIET-COMPREHENSIVE.md`.

---

# Historical F79 release notes

**Current revision:** `AUTO-REMEDIATED-F79-PORTABLE` — Windows overnight self-consistency and diagnostics repair on the F78 deterministic progress foundation.

`RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1` supports `Regular`, `Portable`, and `Both`, but F79 now requires an idle/exclusive Street topology before certification. A live workflow/inference owner causes an immediate admission failure with owner evidence instead of contaminating later static/live/portable stages.

Portable Initial uses ownership-aware scratch cleanup, current Stage 6 owner fixtures, and bounded child diagnostic tails. Current self-tests are aligned with USB-direct OpenClaw, the current dashboard/provider architecture, and fail-closed coordination schemas. Coverage distinguishes clean PASS evidence from `EXERCISED_FAILED` evidence.

The package root contains `Street-Advisory-F79-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

Current audit: `docs/PORTABLE-AUDIT-F79-OVERNIGHT-SELF-CONSISTENCY.md`. F78/F77/F76/F75 audits remain historical baselines.

---

## Historical F78 release notes

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F78-PORTABLE` — F77 unattended-runtime correction plus F78 deterministic live portable progress.

`RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1` still supports `Regular`, `Portable`, and `Both`. F78 replaces buffered stdout scraping for `10P-PORTABLE-INITIAL` with a dedicated atomic JSON activity record. The outer heartbeat reads that record directly, while stdout remains a diagnostic fallback only.

The package root contains `Street-Advisory-F78-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

Current correction audit: `docs/PORTABLE-AUDIT-F78-LIVE-PROGRESS-CORRECTION.md`. Baseline audits remain `docs/PORTABLE-AUDIT-F77-OVERNIGHT-UNATTENDED-CORRECTION.md`, `docs/PORTABLE-AUDIT-F76-POWERSHELL-PARSER-CORRECTION.md`, and `docs/PORTABLE-AUDIT-F75-COMPREHENSIVE-WHOLE-PROGRAM.md`.

---

## Historical F72 and earlier release notes

# Street Advisory Core v25.2 — F72 Upstream Portable Foundation

F72 introduced the direct-USB OpenClaw architecture retained by F73. Its detailed audit is `docs/PORTABLE-AUDIT-F72-UPSTREAM-PORTABLE-FOUNDATION.md`.

---

## Historical F71 and earlier release notes

# Street Advisory AI v25.2 AUTO-REMEDIATED - F71 Portable

**Current revision:** `AUTO-REMEDIATED-F71-PORTABLE`. F71 implements the fast-iteration repair after the real F70 run: core-only plugin fallback no longer repeats the already-completed full OpenClaw validator, and failed launches retain an identity-bound same-host OpenClaw retry cache instead of copying roughly 400-500 MB back to USB and deleting the cache needed by the next retry. Successful sessions still transactionally commit to the USB master and delete the host cache.

The current audit is `docs/PORTABLE-AUDIT-F71-FAST-ITERATION-CORE-ONLY-RETRY-CACHE.md`. The package root contains `Street-Advisory-F71-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F71-PORTABLE`. F70 fixes the physical F69 private-Ollama readiness timeout by separating owned `/api/version` liveness, verified USB model-store tag identity, and the existing mandatory real generation proof. `/api/tags` is diagnostic evidence with a bounded grace period instead of the only readiness gate. Stage 2, Stage 4, and runtime handoff consume the same contract. See `docs/PORTABLE-AUDIT-F70-OLLAMA-API-READINESS-DOWNSTREAM.md`.

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F71-PORTABLE`. F69 repairs the real F68 gateway-readiness and failed-session cleanup defects without weakening ownership or reparse boundaries. Gateway startup now requires OpenClaw's `/startupz` JSON contract (`ok=true`, `status=started`) through a proxy-free bounded probe; `/healthz` is used for liveness. The same startup primitive is shared by controller readiness, parent timeout recovery, and runtime handoff.

Generated OpenClaw surface classification now normalizes exactly one outer `O`/legacy `OpenClawState` leaf before permitting `plugin-skills`, `npm`, or `node_modules` generated surfaces. This makes USB failed-session capture and later host-cache deletion agree when deletion begins at `%USERPROFILE%\SO`, while arbitrary reparse points remain fail-closed. F67 host TEMP/TMP cleanup and F68 dashboard readiness timing remain intact.

The detailed audit is `docs/PORTABLE-AUDIT-F70-OLLAMA-API-READINESS-DOWNSTREAM.md`. The package root contains `Street-Advisory-F71-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

---

## Historical F67 and earlier release notes

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F67-PORTABLE`. F67 retains F66's bounded OpenClaw validation/gateway timing contract and hardens the complete host-cleanup lifecycle. Portable children run inside one owned TEMP/TMP sandbox; successful/quiescent cleanup deletes and verifies that sandbox. Failed OpenClaw state is first captured in a verified USB `failed-session` snapshot before the host cache is deleted, and ambiguous/unrecoverable cleanup remains fail-closed.

Portable restore rollback evidence that must survive a rollback failure is now USB-resident rather than host-TEMP-resident. Read-only compatibility checks no longer create empty `SA\i-*` directories. Final certification rejects residual Street host caches or known runtime scratch directories.

The detailed audit is `docs/PORTABLE-AUDIT-F67-HOST-CLEANUP-DOWNSTREAM.md`. The package root contains `Street-Advisory-F67-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

---

## Historical F65 and earlier release notes

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F65-PORTABLE`. F64 repairs two downstream defects exposed by real Windows evidence: the gateway/dashboard session validator did not recognize the F59+ short OpenClaw cache root `%USERPROFILE%\SO`, and ten bounded JSON call sites used the invalid parameter spelling `-MaxBytes` even though `Read-StreetJsonBounded` declares `-MaximumBytes`.

The F59+ cache root is now explicitly accepted by `PortableSession.ps1`, but path containment is not ownership authority: the live USB identity, launcher PID/start time, USB session record, exact recorded OpenClaw root, and cache owner record remain independent checks. All ten bounded-reader call sites now use the exact `-MaximumBytes` contract; `SourceValidation.ps1` remains fail-closed.

The detailed audit is `docs/PORTABLE-AUDIT-F64-SESSION-ROOT-BOUNDED-READER.md`. The package root contains `Street-Advisory-F65-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

---

## Historical F63 and earlier release notes

# Street Advisory Core v25.2

**Current revision:** `AUTO-REMEDIATED-F63-PORTABLE`. F63 is the physical-test follow-up driven by the real F62 Windows run. F62 passed package parsing, USB identity, U5, U4, host preparation, and extended-path OpenClaw staging, then exposed a Windows PowerShell 5.1 constructor-binding defect while streaming SHA-256 from a `SafeFileHandle`.

F63 keeps the F62 extended-path architecture unchanged but moves `FileStream(SafeFileHandle, FileAccess.Read)` construction into the typed C# Win32 helper. PowerShell no longer parses/binds the enum constructor argument. A package-wide regression also rejects the same `New-Object -ArgumentList` + static/enum expression class in runtime PowerShell.

The complete normal-text source bundle is `Street-Advisory-F63-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt`. The F63 audit is `app\Street-Advisory-Core\docs\PORTABLE-AUDIT-F63-WINDOWS-PS51-SAFEHANDLE-STREAM.md`.

## Operator path

Use `START-STREET-PORTABLE-ONECLICK.bat` with the existing Street USB. Do not reformat or rebuild the drive first. Package verification still parses every shipped PowerShell file before U5 writes.

---

# Historical F62 release notes

# Street Advisory Core v25.2

## AUTO-REMEDIATED-F62-PORTABLE

F62 fixes the real F61 264-character OpenClaw/Caine exact-tree file failure without renaming OpenClaw state or weakening the 248-character directory guard. Exact-tree OpenClaw payload leaves can use a separately bounded 512-character extended-file path only through native Unicode copy/hash/delete I/O; ordinary Street atomic files remain capped at 259.

The downstream audit covers startup cache staging, runtime cache identity, USB `.ocn/.ocp` commit/rollback, interrupted prepare recovery, abort, abandoned-cache scavenging, post-commit cleanup, Stage 3, Stage 6, and final certification dependencies.

The detailed audit is `docs/PORTABLE-AUDIT-F62-OPENCLAW-EXTENDED-FILE-IO.md`. The package root contains `Street-Advisory-F62-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

---

## Historical F61 release notes

# Street Advisory Core v25.2

## AUTO-REMEDIATED-F61-PORTABLE

F61 fixes the Windows path-budget defect found by the real F60 run without renaming OpenClaw data or weakening the 248-character directory guard. Directory creation remains limited to 248 visible characters; ordinary file targets use a 259-visible-character file budget; and authoritative USB source files beyond classic MAX_PATH are copied/hashed through explicit Unicode Win32 extended-length I/O.

The current OpenClaw lifecycle preserves `%USERPROFILE%\SO\O`, `.ocn/.ocp`, full portable/session identity checks, provider-independent lexical path construction, durable prepare/activate recovery, and legacy F55-F58 recovery. Stage 6 now fingerprints long authoritative files through the same long-path-safe SHA primitive and directly tests five schema-v2 short-slot crash states.

The detailed audit is `docs/PORTABLE-AUDIT-F61-WINDOWS-MAXPATH-DOWNSTREAM.md`. The package root contains `Street-Advisory-F61-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

## Historical AUTO-REMEDIATED-F58-PORTABLE

F58 is the physical-test deep-path headroom repair over F57. It preserves F57's provider-independent USB/U5 logic and F56's compact OpenClaw session/commit identities, while shortening the host-local instance prefix and preflighting the full OpenClaw copy path budget before any payload copy begins. The 248-character Windows portable path guard is unchanged.

The exact reproduced failure and mitigation are documented in `docs/PORTABLE-AUDIT-F58-OPENCLAW-DEEP-PATH.md`. The package root contains `Street-Advisory-F58-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

F57 AppData-local caches and earlier legacy session roots remain recovery-compatible; full portable/session identity remains authoritative. Physical Windows/USB Stage 5, Stage 6, and final portable certification remain required.

## Historical AUTO-REMEDIATED-F57-PORTABLE

F57 is the physical-test removable-drive provider repair over F56. It preserves the 248-character path guard and all F55/F56 recovery/identity hardening. U5 inventory structure validation now performs lexical path composition through `System.IO.Path` rather than repeated PowerShell provider resolution, and disconnect classification independently proves the exact portable instance before treating a provider failure as USB removal.

The exact Windows failure and mitigation are documented in `docs/PORTABLE-AUDIT-F57-PSDRIVE-REMOVABLE-RACE.md`. The package root contains `Street-Advisory-F57-V25.2-AUTO-REMEDIATED-FULL-SOURCE.txt` as ordinary UTF-8 text.

Physical Windows/USB Stage 5, Stage 6, and final portable certification remain required before hardware certification.

## Historical AUTO-REMEDIATED-F56-PORTABLE

F56 is the physical-test path-budget repair over the F55 zero-trust seal. It preserves the 248-character Windows portable path guard and instead compacts only Street-owned OpenClaw host-cache and commit-staging path components. Full session/portable identity remains authoritative in bounded owner/journal records, while F55 long path identities remain recovery-compatible.

The exact reproduced Windows failure and mitigation are documented in `docs/PORTABLE-AUDIT-F56-WINDOWS-PATH-BUDGET.md`. The historical F56 package carried its own ordinary-text full-source bundle; F57 ships the current F57 bundle instead.

Physical Windows/USB Stage 5, Stage 6, and final portable certification remain required before hardware certification.

## Historical AUTO-REMEDIATED-F55-PORTABLE

F55 is the zero-trust post-F54 remediation seal. It preserves the v25.2 architecture while hardening atomic rollback evidence, bounded authoritative reads, controller/stop/session fail-closed behavior, exact destructive-path ownership, OpenClaw rollback verification, removable-media bootstrap limits, and monitored-output ceilings. The complete historical audit is `docs/PORTABLE-AUDIT-F55-AUTO-REMEDIATED-WHOLE-PROGRAM.md`.

## Historical AUTO-REMEDIATED-F54-PORTABLE

F54 is the autonomous pre-hardware remediation revision of v25.2. It preserves the F53 architecture while reducing recovery blast radius: recovery journals are allowlisted before path construction, destructive cleanup requires containment plus exact Street transaction/session identity plus reparse protection, authoritative coordination state is atomic-only, command bridge inputs are bounded, and uncertain cleanup evidence cannot be silently discarded.

The current software/package audit is tracked in `docs/PORTABLE-AUDIT-F54-AUTO-REMEDIATED-WHOLE-PROGRAM.md`. Physical Windows/USB certification remains required. Historical F53 and earlier release notes remain below unchanged for regression lineage.

## PRETEST-HARDENED-F53-PORTABLE

F53 is the pre-physical-test hardening revision of the frozen v25.2 portable architecture. It fixes transaction-recovery and ownership-edge defects found by a whole-program line-oriented/static risk audit without expanding the learner/search/OpenClaw feature surface. High-risk state mutations now favor validated source data, atomic activation, exact transaction/session ownership, and retained recovery material on ambiguity.

The current software/package audit is tracked in `docs/PORTABLE-AUDIT-F53-PRETEST-HARDENED-WHOLE-PROGRAM.md`. Physical Windows/USB certification remains required. Historical F52 and earlier release notes remain below unchanged for regression lineage.

## FINAL-F52-PORTABLE

F52 freezes the v25.2 portable architecture. The USB remains authoritative between sessions. `PortableFinalCertification.ps1` and `TEST-STREET-PORTABLE-CERTIFICATION.ps1` consolidate the Stage 2-6 guarantees without fabricating physical Stage 5/6 evidence. `PortableUpgradeProtection.ps1` adds verified mutable-state snapshots plus transactional rollback for future U1 control-layer refreshes. Models, runtimes, and Application are not duplicated into upgrade snapshots.

The final software/package audit is tracked in `docs/PORTABLE-AUDIT-F52-V25.2-FINAL-WHOLE-PROGRAM.md`; physical Windows/USB certification remains an operator gate. Historical RC/F release notes remain below for regression lineage.

## RC1-F50-STAGE5-PORTABLE

F50 Stage 5 promotes Street Advisory to the v25.2 RC1 line and adds durable Computer A -> Computer B -> Computer A cross-host certification. The **USB is authoritative** between sessions. `START-STREET-PORTABLE-ONECLICK.bat` remains the normal one-click start. The Stage 5 verifier travels on the USB so the same attested tool can run on Computer B.

The current portability sequence remains U1 create/refresh, U2/K sync/knowledge exchange as needed, U3 verify, U4 certify, then normal run. PortableDiagnostics remains USB-resident. The Stage 3 local OpenClaw cache is a disposable working copy; it is committed only after quiescent shutdown and its deletion is verified before SAFE-TO-REMOVE.

## Cumulative repair lineage retained

- `FINAL-CANDIDATE-F35-PORTABLE` established the clean portable architecture and package-verifier boundary. F36 added the immutable accepted-learning continuity ledger. F37 added parser/package safety, and the later closure reached **F46** before the staged portability proof sequence began.
- F47 Stage 2 introduced `PortableOllamaLifecycle.ps1`, private Ollama ownership, real 16K generation proof, and the search circuit-breaker distinction including `PROVIDER_COOLDOWN`. The focused record remains `PORTABLE-AUDIT-F47-STAGE2.md`.
- F48 Stage 3 made the USB authoritative while OpenClaw live mutable state runs from a disposable Windows-local cache. Clean completion synchronizes the quiescent cache back to USB and proves deletion.
- F49 Stage 4 made optional OpenClaw plugins/search providers degradable and added the core-only boot proof.
- v25.1 R5 was the startup parameter-binding hotfix: `SOURCE_INVALID_NAMED_PARAMETER` and `Start-StreetPowerShellFile` are retained regression guards.
- v25.1 R6 preserved semantic rejection continuity so a semantic rejection does not consume the generic failure budget.
- v25.1 R7 repaired dashboard accounting so managed, solo, and total web report counts remain distinct.
- The WebOnly learning loop, `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat`, and the core managed-learning dependency remain part of the cumulative verification lineage. Historical documentation recorded 35 Python regression suites; F50 performs a larger whole-program audit rather than reducing that coverage.

## Current F50 Stage 5 proof

`lib\PortableCrossHostCertification.ps1` extends the F36 accepted-learning continuity ledger with a durable three-phase Stage 5 transaction. It records `portableInstanceId` as identity and records, but does not trust, drive letters. It fingerprints the portable integrity inventory, committed OpenClaw config, and optional plugin-status manifest without recording API keys.

`tools\TEST-STREET-STAGE5-CROSS-HOST.ps1` requires SAFE-TO-REMOVE and private-port quiescence (11435 and 18790) before A1, B, or A2 evidence can be committed. A real B phase rejects the same Windows machine name unless the explicit software-test simulation switch is used.

Stage 2/3/4 proof tools remain valid under the F50 package revision, and the F47 search-cooldown repair remains active.

## Historical compatibility and operator lineage

These older contracts remain intentionally documented because the whole-program regression suite verifies that later portable releases did not silently discard them.

## v20.8 historical compatibility

- **v20.8 - Stage 1 learner modularity:** the active learner role became profile-driven while the historical Street compatibility role/key remained readable by older state.
- **v20.9 - portable-first runtimes:** the appliance introduced explicit `Runtime\Ollama` and `Runtime\OpenClaw` locations, portable-first command resolution, the private Ollama endpoint, and integrity/model-store verification. F47 later centralized Ollama ownership in `PortableOllamaLifecycle.ps1` without removing the portable-first guarantee.
- **v21 - Raspberry Pi Stage 3 portability:** cross-platform host adapters, the Linux launcher, Raspberry Pi-oriented edge handling, governed portable sync, and the `RUN-STREET-v21.0-CHANGES-RETEST.bat` changes retest remain cumulative compatibility surfaces.
- Dashboard `T` remains the broad cache-aware system test route, while the overnight runner remains the **final exhaustive certification** path. These are separate from the smaller historical changes retests.
- The legacy review/backlog path is retained for **historical compatibility only**. Routine work uses **current knowledge maintenance** with the current Louis/Caine review stack.
- Modern OpenClaw agent configuration prefers `agents.entries`. The compatibility work was exercised against **OpenClaw v2026.9.1**, but Street is **not pinned** to that exact OpenClaw release; runtime/schema capability checks are authoritative.



## v25.2-RC2 F51 Stage 6 portability torture certification

F51 adds `PortableFailureRecoveryCertification.ps1` and `TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1`. Stage 6 is deliberately scratch-only for destructive fault injection: it exercises the real OpenClaw interrupted-commit repair, fail-closed ambiguity/foreign-instance behavior, abandoned-cache scavenging, runtime quiescence gates, SAFE-TO-REMOVE contract, and the Stage 5 accepted-learning continuity chain without deliberately corrupting authoritative USB state. Stage 5 remains a prerequisite. The package is promoted to `RC2-F51-STAGE6-PORTABLE`; physical Windows/USB Stage 6 certification remains an operator run.

## F65 - U5 transient removable-device I/O recovery

F65 extends the existing exact-`portableInstanceId` recovery contract to the read-only U5 validation phase. If Windows temporarily loses the USB while hashing/reading the 175-file control closure, U5 retries only bounded read-only work while the same identity is still live. If the device actually disappears, U5 waits for that exact instance to remount, returns code 85, and the one-click launcher re-resolves its current drive letter and retries U5 exactly once. No U5 mutation begins until validation and capacity preflight complete. A second disappearance fails closed.
