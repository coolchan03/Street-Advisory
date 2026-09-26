# Street Advisory v25.1 FINAL-CANDIDATE-F35-PORTABLE Audit

## F35 clean portable configuration/lifecycle architecture

The F34 native Windows run proved the USB path through package verification, identity, U5, U4 (`PASS=13 FAIL=0`), USB-authoritative state, Ollama, and managed-context refresh, then failed at runtime-policy preparation with a repeated `imageModel.fallbacks.value.value...` transport-wrapper chain. That established an architectural root cause: F30-F34 recursively interpreted PowerShell transport artifacts as semantic OpenClaw arrays.

F35 removes that recursive patch chain. Legacy compatibility lives in one focused module and separates transport cleanup from schema meaning: exact `{value, Count}` shells are stripped iteratively with a depth limit of 16, `Count` is checked only as non-negative transport metadata and is not semantic list length, and the unwrapped value is then normalized by deterministic schema rules. The pass must be idempotent and does not guess unknown security policy. Optional malformed image/PDF selectors can be removed only inside the isolated candidate; the bundled OpenClaw validator must still accept the candidate before journaled atomic commit and Gateway start. Model/policy mutation remains separate.

The full portable lifecycle was re-audited rather than limiting work to this one field. Findings included additive U5 upgrades for new application files, derived U5/U4 operational closure, dynamic Windows drive discovery, visible single-pass relocation, causal failure-phase diagnostics, one current USB-authoritative persistence architecture, focused read-only package verification with manifest/checksum cross-check, simplified boot-path collections, PyMuPDF probe cleanup, clean-shutdown safe-removal advisory, and a second-pass Windows path-literal audit that removed escape-like two-backslash assumptions from relocation, calibration, source-validation, and managed-web path handling. See `PORTABLE-AUDIT-F35.md` and `PORTABLE-LIFECYCLE-F35.md`.

Final F35 sealed-source evidence is **1057/1057** direct unittest cases, **179/179** F21-F35 portability-lineage cases, and **10/10** historical standalone regression programs with terminal aggregate **101/0**. The immutable core payload is **340 files** before manifest/checksum files; the layout-derived U5/U4 operational closure is **147 files / 4,075,640 bytes**. Native Windows and physical two-computer continuity are separate target-host gates and are not implied by the offline package audit.

## F34 legacy `{value, Count}` array-wrapper compatibility repair

The target F33 Windows run proved the portable lifecycle through U5, U4 (`PASS=13 FAIL=0`), USB-authoritative state binding, private Ollama readiness, and managed-context refresh. Runtime-policy preparation then failed immediately because persisted OpenClaw state represented `agents.defaults.imageModel.fallbacks` as a `PSCustomObject` with keys `[value,Count]`. This was not a timeout or liveness failure.

F34 repairs that exact deterministic representation in the shared OpenClaw string-array canonicalizer. The wrapper is accepted only when `value` and `Count` are the only keys, `Count` parses as a non-negative integer, the nested `value` passes the existing string-array migration rules, and the normalized item count exactly matches `Count`. Unknown keys, invalid counts, count mismatches, blank/non-string elements, and arbitrary objects remain fail-closed. The isolated candidate is still validated by the bundled OpenClaw CLI before authoritative USB config commit or Gateway launch.

F33's U5 progress/indexing repair and all F31 lifecycle guardrails remain unchanged. The Learner/Judge/Manager core is intentionally unchanged. Native Windows one-click remains the physical acceptance gate beyond this newly observed wrapper shape.

F34 sealed-source offline evidence: **1004/1004** direct unittest cases, **126/126** F21-F34 portability-lineage cases, **10/10** historical standalone regression scripts (terminal aggregate **101/0**), and a clean **322-file** immutable core payload before manifest/checksum files. Native Windows one-click remains the physical acceptance gate.

## F33 imageModel compatibility and U5 observability repair

The target F32 run proved the F31/F32 USB lifecycle through U5, U4 (`PASS=13 FAIL=0`), USB-authoritative state binding, private Ollama readiness, and managed-context refresh. The remaining blocker was isolated to `agents.defaults.imageModel`: persisted OpenClaw state contained a deterministic structured selector with only `fallbacks`, while F32 entered its structured-selector normalization only when `primary` existed. F33 accepts the recognized `fallbacks`-only structured form, promotes the first valid fallback to primary, preserves the remainder, rejects unknown selector keys, and still requires the bundled OpenClaw validator before authoritative config commit or Gateway launch.

The same target run showed U5 was healthy but opaque. F33 replaces repeated full-inventory `Where-Object` searches with one lookup index and publishes visible indexing/control-validation/backup/patch/post-patch progress. The existing journaled rollback/recovery semantics remain authoritative; no unsafe hard-kill timer is introduced during USB mutation.

The Learner/Judge/Manager core and the F31 19-stage USB-authoritative lifecycle are unchanged. Native Windows one-click remains the decisive acceptance gate for the selector migration and subsequent Gateway/dashboard handoff.

F33 sealed-source offline evidence: **999/999** direct unittest cases, **121/121** F21-F33 portability-lineage cases, **10/10** historical standalone regression scripts (terminal aggregate **101/0**), and a clean **320-file** immutable core payload before manifest/checksum files. Native Windows one-click remains the physical acceptance gate.

## Historical F32 portable-root resolution repair

F32 preserves the entire F31 USB-authoritative lifecycle and fixes the native-Windows root-discovery defect exposed by the first F31 one-click run. The F31 resolver used `$root.TrimEnd([char[]]@('\\','/'))`; in PowerShell the first string contains two backslash characters, so per-element conversion to `char` can throw. The resolver's broad catch returned `$null`, collapsing a valid `D:\Street Advisory` appliance into `NO_STREET_PORTABLE_ROOT`.

F32 removes that conversion hazard by using `[IO.Path]::DirectorySeparatorChar` and `[IO.Path]::AltDirectorySeparatorChar`. Candidate probing now returns structured `Valid/Root/Reason` data and prints `CANDIDATE_REJECTED` only for an existing Street folder that failed identity, while absent drive letters remain quiet. The identity scan is still read-only; no diagnostic/control write occurs before exactly one valid appliance is selected. Known schema-3/4/5 portable manifests and both the historical hybrid policy and current USB-authoritative policy remain recognized so prior verified USBs can reach U5.

The Learner/Judge/Manager core, USB-authoritative persistence, 19-stage F31 lifecycle, U1 state-preserving refresh, U2/K deliberate knowledge merge, U3 immutable verification, U5 journaled control repair, U4 trusted-package certification, OpenClaw candidate-first validation/atomic commit, and Ollama/Gateway/dashboard supervision are unchanged. Native Windows one-click remains the decisive target-host gate.

F32 clean-package offline evidence: **994/994** direct unittest cases, **116/116** F21-F32 portability-lineage cases, **10/10** historical standalone regression scripts, and a clean **318-file** immutable package payload. Physical Windows one-click remains the required native confirmation of the root resolver.

## F31 portable lifecycle hardening

F31 preserves the F30 USB-authoritative architecture and hardens every transition around it. The USB remains the source of truth for Street knowledge/learning state, OpenClaw persistent state/configuration, runtimes, models, recovery data, and portable diagnostics needed on another compatible Windows computer. The Learner/Judge/Manager reasoning, evidence admission, model-routing semantics, and agent personalities are intentionally unchanged.

The F31 lifecycle audit covers 19 stages from extracted-package verification through USB discovery, interrupted-transaction recovery, U1/U3/U5/U4, process/port/resource preflight, launcher ownership, drive relocation, legacy migration, authoritative-state binding, OpenClaw candidate validation/commit, Ollama, managed context, Gateway, dashboard/learning, and shutdown/move/U2-K merge. `docs/PORTABLE-LIFECYCLE-F31.md` records the invariant for every stage and at least three independent failure modes with corresponding guardrails.

Key hardening changes include: exact package closure (missing, corrupt, and unexpected core payloads fail before USB writes); unique portable-root identity selection with invalid explicit paths and multiple candidates failing closed; `PortableDiagnostics` treated as mutable portable state rather than immutable application payload; U1 refresh preserving USB-authoritative Street/OpenClaw state instead of replacing portable-only learning; journaled/recoverable U1 promotion and U5 control-layer repair; U5/U4 using one shared complete startup dependency closure; U4 certification code loaded from the current extracted package before USB bytes are attested; U2/K checking the actual portable-launcher lock; launch-time OpenClaw mutation kept in an isolated candidate until bundled validation passes and committed atomically through a recovery journal; truthful managed-context READY/DEFERRED state; contained non-reparse authoritative roots plus a free-space reserve; and safe Ollama handling that refuses to terminate unidentified processes.

Normal portable startup does not depend on host-local persistent Street state. U1 creates a new appliance from host state only when no authoritative portable state exists; subsequent U1 refreshes preserve the portable appliance's Street/OpenClaw state. U2/K remains the deliberate previewable knowledge exchange path. Startup diagnostics remain at `<USB>\Street Advisory\PortableDiagnostics\startup\LATEST.txt`.

Offline F31 verification status is updated only after the final sealed-package test pass. This build environment still lacks Windows PowerShell/pwsh and a physical removable Windows target, so native one-click U5 -> U4 -> launch and the decisive computer-A -> learn -> computer-B continuity test remain target-host gates.

## Historical F30 and earlier audit record

## F30 USB-authoritative portable architecture

F30 changes the normal portable-state contract rather than applying another local-staging patch. The flash drive is now the authoritative Street installation for portable operation: `STREET_ADVISORY_HOME` binds directly to `<portable>\StreetAdvisoryData`, OpenClaw persistent state/config binds directly to `<portable>\OpenClawState`, and per-launch control/worker files live under `<portable>\.portable-runtime\session-*`. Normal startup no longer copies the Street/OpenClaw persistent trees into `%LOCALAPPDATA%`, and normal shutdown no longer performs a full-tree copy back. Accepted governed learning therefore remains on the USB and travels with it to another compatible Windows computer. U2/K remains the explicit previewable path for merging portable knowledge back into the normal laptop installation.

Existing F27 USBs are upgraded conservatively. U5 promotes a verified schema-5 manifest from `hybrid-local-mutable-state` to `usb-authoritative-mutable-state`, installs the F30 launcher/session/verifier/certifier control files, updates only their integrity records plus manifest-policy metadata, and does not recopy models, runtimes, knowledge, or OpenClaw state. Before the first USB-native session, F30 checks for an F27 `portable-session-active.json`: a same-host dead-owner stage is transactionally committed once so possible uncommitted learning is preserved; a marker from another host or a missing stage fails closed instead of silently abandoning data. The older hybrid helpers remain only for that migration/recovery boundary.

U4 no longer performs a synthetic host-local hybrid round trip. It now certifies the USB-authoritative policy and direct write/read/delete persistence in both `StreetAdvisoryData` and `OpenClawState`, after first proving that the installed launcher, verifier, certifier, session library, and related control files exactly match the F30 package. F27's OpenClaw schema normalization, Gateway/context progress files, PID/liveness/deadline heartbeats, bounded Gateway start, and first-dashboard-menu handshake remain intact. F30 replaces F27's too-short 30/45-second portable policy window with the shared 120-second config-validation budget and a 150-second parent.

Offline F30 verification after the compatibility repair: **971/971** direct Python unittest cases passed, the F21-F30 portability lineage passed **93/93**, all **10/10** historical standalone regression scripts passed (their terminal aggregate remains **101 checks, 0 failures**), the release contains **103** packaged regression Python files / **93** direct unittest modules, and the immutable payload inventory contains **310** files before the manifest/checksum files. The build host has no Windows PowerShell/pwsh or physical removable drive, so the final native gates remain: first F30 one-click U5 -> U4 -> launch on the same host if an F27 pending session exists, then a computer-A -> computer-B learning-continuity run.


## F30 OpenClaw legacy schema compatibility repair

The native F29 USB-authoritative launch advanced past package verification, U5/U4 certification, direct-USB state binding, private Ollama readiness, managed-agent context refresh, and the longer policy-validator budget. The bundled OpenClaw 2026.9.2 validator then rejected six persisted fields before Gateway launch: `agents.defaults.imageModel`, `tools.deny`, `tools.byProvider.ollama.allow`, `gateway.nodes.commands.deny`, `plugins.allow`, and `plugins.load.paths`. Five array-valued schema fields were object-shaped; `imageModel` was not a valid model selector. This proves the remaining failure is configuration-shape compatibility, not USB persistence or timeout supervision.

F30 adds a portable-only canonicalization pass before Street applies its normal local-model policy. Array-valued OpenClaw fields accept only deterministic legacy forms (array, one string, empty object, numeric-index object containing strings, or boolean-set object). Mixed/arbitrary objects still fail closed. `imageModel` preserves a valid string or `{primary,fallbacks}` selector, repairs deterministic legacy list/set forms, and removes an empty optional selector rather than inventing a model. The pass covers global/provider/per-agent tool policy, Gateway node-command allow/deny policy, plugin allow/deny policy, and plugin load paths. Both `agents.list` and `agents.entries` registries are enumerated without inventing agent records.

The compatibility pass does not call the broad `openclaw doctor --fix` workflow, does not bypass validation, and does not commit a repaired portable config merely because normalization succeeded. The isolated candidate must still pass the exact bundled `openclaw config validate` gate before it can replace the USB OpenClaw config or permit Gateway launch. USB-authoritative Street/OpenClaw state, F29 diagnostics, and F29's 120/150-second validator/parent budgets remain unchanged.

## F27 portable boot root-cause hardening

The F24-F26 physical-laptop evidence was traced through the full startup boundary rather than patched one error at a time. U1-U4 integrity/model/runtime certification was already green; failure began after private Ollama readiness inside isolated OpenClaw configuration preparation. F27 adds a conservative Ollama-catalog normalizer for deterministic legacy array/string/direct-object/object-map forms, keeps ambiguous repair scoped to the portable candidate and narrowed to Street's required model, pins the private native Ollama provider fields, and still requires the bundled OpenClaw validator before Gateway.

The audit also found a deterministic timeout contradiction independent of the reported object shape: the candidate validator enforces a minimum 30-second timeout, while F26 passed 10 seconds and the parent killed the policy worker after 15 seconds. F27 originally used a 30-second validator inside a 45-second parent; the target-Windows log proved that still prematurely killed real validation. F30 consumes `OpenClawConfigValidationTimeoutSeconds=120` from the shared release profile and gives the policy parent 30 seconds of additional overhead. Managed-context, policy, and Gateway child workers publish JSON phase breadcrumbs and parent heartbeats include PID, phase, liveness/progress, elapsed time, and a hard deadline.

Finally, the reported "frozen" appearance after a startup failure was traced to cleanup: F26 could silently copy/rebase the entire staged mutable state back to USB. F27 discards only identity-proven fresh scratch after a pre-dashboard failure, leaving the USB master untouched; a recovered prior session is never discarded and instead uses visible transactional commit/rebase progress. Full target-host details and failure/recovery matrix are in `docs/PORTABLE-BOOT-F27.md`.

## F26 object-map policy migration and automatic portable startup diagnostics

The target F25 run reached the supervised policy worker and exposed a second real legacy shape: `agents.defaults.modelPolicy.allow` was a `System.Management.Automation.PSCustomObject`. F25 deliberately refused that ambiguous object. F26 adds a conservative portable-only migration: recognized object-map property names that are valid model refs/patterns are preserved as the allowlist; numeric array-like properties with string values are preserved by value; ambiguous portable objects are narrowed to Street's required local `ollama/deepseek:latest` model rather than broadening access; ambiguous non-portable objects remain fail-closed. The mutation occurs only in the isolated temporary policy candidate, and the exact bundled OpenClaw validator remains the authority before commit/Gateway launch.

F26 introduced a fixed startup breadcrumb under `StreetAdvisoryData`, but the F27 target-host recovery path could replace that mutable tree and erase the just-created report. F30 relocates the breadcrumb to `PortableDiagnostics\startup\LATEST.txt` before U5/U4/launch, outside Street/OpenClaw mutable state. Once `START-STREET-PORTABLE.ps1` begins, it takes over that fixed file, writes every major startup phase, and continuously updates `LATEST.json` with RUNNING/PASS/FAIL, last phase, exact error text, release version, portable/local/runtime paths, and the U4 report path. Config contents and token/secret values are intentionally not serialized into this startup summary. Timestamped text/JSON archives are pruned to the newest 20. This means a force-closed/hung console still leaves the last entered startup phase on the USB, while normal Street operator/run logs remain authoritative after the dashboard/runtime logging domains exist.


## F25 OpenClaw model-policy compatibility and fail-fast Gateway gate

The target F24 run reached the supervised policy worker and returned a specific compatibility failure: `agents.defaults.modelPolicy.allow is not an array`. Current OpenClaw documentation defines `modelPolicy.allow` as an optional array; a non-empty array is restrictive and an omitted/empty array is unrestricted. F25 therefore migrates only a nonblank legacy scalar string to a one-element array, preserving the same restriction, while object/boolean/other ambiguous shapes still fail closed. The repaired temporary candidate is then validated by the exact bundled OpenClaw CLI inside the existing parent-supervised policy worker. Policy timeout, mutation failure, or OpenClaw validation failure now stops portable startup before private Gateway launch. U5/U4 also patch and attest `Application\lib\OpenClawConfigMutation.ps1`, ensuring an existing U3-verified USB actually receives this repair.

## F24 parent-supervised portable startup stages

Target-Windows F23 evidence reached `Portable startup: preparing required OpenClaw runtime policy offline...` after package verification, U5/U4 certification, local-state recovery, host profiling, native launcher ownership, private Ollama readiness, and a successful supervised managed-context refresh. Source tracing showed the F23 word *offline* described only the absence of an OpenClaw CLI call; the policy mutation itself remained a synchronous Windows PowerShell operation that read the complete mutable OpenClaw JSON, performed model/timeout/efficiency mutations, serialized at deep JSON depth, re-read the result, and ran several policy verifiers with no parent wall-clock deadline. The offline audit had verified structure and inner timeout contracts but had not exercised that mutable accumulated config under the target laptop's Windows PowerShell 5.1 runtime. That distinction explains why successive static fixes advanced the physical run while still exposing another synchronous choke point.

F24 changes the portable boot contract. Managed context remains isolated behind its 20-second parent deadline. Runtime-policy maintenance now runs in a separate PowerShell worker against a temporary config copy under the local runtime directory; the parent waits at most 15 seconds. Only a successful worker result is atomically promoted to the live staged config. A timeout/failure cannot partially rewrite the live config and is nonfatal for boot: Street keeps the already-isolated staged config and requires the private Gateway health probe as runtime proof. Private Gateway control also moves behind an independent 125-second parent deadline around the existing 120-second controller/health loop. If the controller worker itself wedges but `/healthz` is already healthy, startup may continue under the recorded portable ownership; otherwise startup fails explicitly instead of hanging. Exit cleanup reads `gateway-process.json` and uses the bounded owned-process terminator directly rather than re-entering Gateway control.

The result is that after private Ollama readiness, all mutable pre-dashboard stages are controlled by the parent launcher clock: context 20 seconds, policy 15 seconds, Gateway control 125 seconds, private handoff probes 3 seconds each, and dashboard first-menu render 30 seconds. After the first-menu marker, the dashboard is intentionally long-lived and waits for operator input. The Learner/Judge/Manager learning core remains frozen. Native Windows PowerShell 5.1 execution against the user's accumulated USB state is still the final target-host proof; the build host can prove source/package invariants but cannot truthfully substitute for that runtime.

## F23 supervised end-to-end portable startup

Target-Windows F22 evidence reached private Ollama readiness and then printed all three managed-context update-start messages before stopping after `context caine - updating managed files...`. That output proves U5/U4, local staging, native ownership, portable Ollama startup, and model readiness all completed. It does not prove Caine itself was the sole blocker because the old context stage also contained subsequent policy work under the same phase. F23 therefore changes the startup contract instead of patching another individual line.

Managed context refresh now runs in a temporary local child supervised by a 20-second parent deadline. Portable managed-file updates cap existing file size at 1 MiB; oversized historical managed files are atomically preserved under `.street-advisory-preserved-context` rather than read and regex-rewritten during boot. A timeout or refresh failure records a warning and keeps the previously staged context, while controller system prompts remain authoritative. The context worker explicitly skips runtime-policy work. Required OpenClaw runtime policy is prepared offline by the launcher before Gateway creation, with no pre-Gateway OpenClaw CLI validation/restart dependency. Private Gateway readiness and loopback runtime checks remain bounded. Finally, the launcher sets a dashboard-ready file and requires the dashboard to create it only after `Show-Menu` completes; if no first-menu marker appears within 30 seconds, the launcher terminates that dashboard child and reports a bounded startup failure rather than waiting silently forever.

No new permanent USB worker is introduced: the context worker is generated inside the local mutable session and removed after use, so existing U3 inventories remain compatible with controlled U5/U4 delta repair. The Learner/Judge/Manager learning core is unchanged.

## F22 bounded post-Ollama startup handoff

Target-Windows F21 evidence proved package verification, U5/U4 certification, native installed-Ollama checks, local mutable-state recovery, bounded host profiling, native launcher ownership, private Ollama startup, and model readiness. The physical run then stopped at `Portable startup: synchronizing Street agent context/policy...`. Root-cause tracing showed that this single status line covered unbounded historical bootstrap compaction/profile scans before the already-bounded OpenClaw policy validator. The dashboard repeated the same synchronization during its own startup and also performed machine-wide Ollama/CIM topology scans in portable mode. The launcher additionally delegated runtime readiness to a child diagnostic script without a parent-level deadline.

F22 removes those remaining unbounded startup boundaries without changing the Learner/Judge/Manager learning core. Portable startup uses a fast managed-context path that still updates controlled AGENTS/IDENTITY/guides/skills and policy but defers historical bootstrap compaction/profile scans outside the hot-start path. Portable policy sync skips the machine-wide inference/process status query because the launcher owns the private runtime. After the gateway's bounded readiness wait, the launcher verifies private Ollama and OpenClaw handoff with 3-second loopback probes. The dashboard accepts a same-session context-ready marker instead of repeating synchronization, skips host-wide topology/orphan work in portable mode, and its first runtime overview uses private loopback health rather than process/CIM telemetry.  PowerShell executable discovery resolves from `$PSHOME` on Windows rather than querying the current process. If policy bytes change during portable startup, F22 validates/writes them but deliberately defers all Gateway lifecycle work to the launcher; it no longer issues a generic Gateway restart before the private foreground Gateway exists, and rollback restores config without restarting a non-existent portable Gateway.

U5/U4 now carry and attest the context-profile and dashboard control files along with the earlier portable control set. `START-STREET-PORTABLE-ONECLICK.bat` remains inside the release root and is the normal path for an existing U3-verified USB. The build environment cannot execute Windows PowerShell 5.1 against the physical USB, so target-Windows one-click startup remains the final native gate.

## F20 no-process-query SYSTEM utility hard stop

The target laptop proved that removing only post-kill identity checks was insufficient: the same bounded SYSTEM/OpenClaw utility path could still enter `Get-Process`/process-identity work before containment, collect owner/runner process start snapshots, or fall through to legacy verification when a dedicated Job Object close reported failure. F20 treats the Windows dedicated kill-on-close Job Object as the complete ownership boundary. On that path Street skips pre-start orphan identity cleanup, does not collect owner/runner process identities, performs no process-identity sweep after normal completion, and returns Z/Q/timeout immediately after one Job close attempt regardless of the close result. Portable sessions also skip the optional `openclaw config schema --json` capability probe that repeatedly produced the stuck SYSTEM screen; whole-config candidate validation remains mandatory. U5/U4 now patch and attest `OpenClawCapabilities.ps1` in addition to the existing launch/runtime/sync control set.

## F19 immediate utility-stop return repair

The target Windows portable run reached the SYSTEM activity `Inspecting installed OpenClaw configuration capabilities`, displayed the 2:00 bounded deadline, and then remained stuck; Z/Q also appeared ineffective. F18/F17 did close the dedicated Windows `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` handle, but the emergency path immediately followed that close with `Test-StreetProcessIdentity`/`Get-StreetProcessScalarSnapshot`, a 3-second `WaitForExit`, and a second owned-process identity sweep. On the target laptop those process-property queries can stall, so the hard deadline and operator hotkeys reached termination but could not return. F19 treats a successful dedicated Job Object close as the terminal Windows emergency action: no post-kill process-property query, no identity sweep, and no `WaitForExit` occur before returning the timeout/Z/Q result. The non-dedicated fallback path retains identity-safe cleanup for hosts where the dedicated Job Object could not be created. U5/U4 already carry and attest `RuntimeTelemetry.ps1`, so the existing USB can receive this repair without U1/U2/U3.

## F18 native installed-Ollama startup-probe repair

The target Windows portable launch reached the F17 line `Portable startup: checking for installed Ollama processes...` and then stopped making progress. F17 still used `Get-Process -Name ollama` at that boundary even though the surrounding host-profile path had already been removed from CIM/WMI. F18 replaces that one startup safety probe with `System.Diagnostics.Process.GetProcessesByName`, disposes the returned process handles immediately, and performs the check before `Start-StreetPortableHybridStateSession`. The launcher therefore fails fast before copying mutable USB state when installed Ollama is present, and no longer depends on PowerShell process enumeration at the observed stall point. U5 and U4 repair/attest the launcher plus `HostAdapter.ps1`, `RuntimeTelemetry.ps1`, `PortableSync.ps1`, and `SYNC-STREET-PORTABLE.ps1`, so an existing verified USB receives both the native Ollama probe and corrected U2 status without U1/U2/U3.

The audit also revisited the real U2 result that showed 71 validated / 71 duplicates / 0 added on both sides with five preserved content conflicts. The previous merge status treated any preserved content/lifecycle conflict occurrence as a failed sync even when both imports succeeded and both sides were already mirrored. F18 makes successful immutable conflict preservation a successful governed sync outcome with an explicit preserved-conflict count; evolution-ledger conflicts remain a hard incomplete result.

## F17 bounded OpenClaw utility cancellation repair

The target Windows run proved that the interactive OpenClaw utility screen could exceed its advertised 2-minute ceiling and that `Z` did not return to the dashboard. Root-cause tracing found that both timeout and operator-stop paths eventually entered `Stop-StreetOwnedProcessTree`, whose Windows fast path launches `taskkill.exe /T /F` synchronously. If taskkill or process-management services stall, Street blocks inside its own cleanup path after the deadline; the screen therefore stops refreshing and Z/Q appear dead. F17 isolates each monitored Windows OpenClaw utility in a dedicated kill-on-close Job Object. A start-gate prevents the runner from invoking OpenClaw until Job assignment succeeds. Interactive Z/Q and the hard deadline close that dedicated Job immediately, terminating only the owned utility tree while leaving Ollama and the long-lived OpenClaw gateway untouched. The Windows dedicated-job path also skips periodic CIM descendant scans; non-Windows/unavailable-Job fallback remains identity-checked and avoids taskkill/CIM in the emergency terminator. U5/U4 now patch and attest `HostAdapter.ps1` and `RuntimeTelemetry.ps1` in addition to the existing portable launch-control files.


## F16 post-runtime Windows host-detection repair

Target portable startup reached bundled Ollama/OpenClaw/Python self-checks and then stopped silently immediately after the PyMuPDF probe. Source tracing showed the next operation was an unbounded `Get-CimInstance Win32_Process` call used only to detect an already-running installed Ollama server, followed by three more CIM queries for advisory host profiling and a second redundant profile collection for display. F16 removes CIM/WMI from the safety-critical Ollama interlock by using local `Get-Process` enumeration before portable Ollama is started, bounds each advisory RAM/OS/GPU CIM query with `-OperationTimeoutSec 4`, reuses the collected profile for the summary, and emits explicit phase messages before both post-runtime checks. U5 now includes `Application\lib\HostProfile.ps1`; U4 attests that file to the certification package before the hybrid probe. Learner/Judge/Manager semantics and portable mutable-state behavior are unchanged.




## F15 portable startup observability audit

After F14 passed U5 and U4 11/11 on the target Windows USB, the real launcher showed only the quick-integrity PASS lines and then appeared blank. Source tracing confirmed that the launcher next performs a potentially long full copy of `StreetAdvisoryData` and private `OpenClawState` into the local hybrid session, followed by JSON rebasing, before printing the next status line. F15 does not alter staging, rebase, archive, commit, or path-safety semantics. It adds explicit phase messages plus periodic file-count/elapsed progress to the existing copy/rebase helpers and makes the portable launcher request that progress. The F13 knowledge-import no-rebase guard and F14 installed-code attestation remain unchanged.

## F14 portable installed-code attestation hardening

A fresh review of F13 found that the archive no-rebase design is sound, but U5 trusted the bytes present after replacement when updating the integrity inventory instead of separately proving they exactly matched the intended package source. F14 records each repair source length/SHA-256 before mutation, verifies the destination bytes match those expectations after atomic replacement, and only then updates the inventory. U4 now also compares the USB root launcher, `Application/tools/START-STREET-PORTABLE.ps1`, and `Application/lib/PortableSession.ps1` against the current certification package before running the hybrid deep-import round trip. This closes the host-vs-installed revision attestation gap without rehashing models or changing the learning core.

## F13 portable deep import-archive rebase repair

Target-Windows physical USB launch after F12 U5 passed the quick immutable/model preflight but failed while rebasing a staged knowledge-transfer import archive. The failing atomic sibling path was 308 characters under `%LOCALAPPDATA%\SA\<portableInstanceId>\s-<sessionId>\StreetAdvisoryData\learning\knowledge\imports\<bundleId>\artifacts\<artifactHash>`. Investigation showed the archive itself had already copied successfully; failure occurred only because `Rebase-StreetPortableSessionTree` created an atomic temp sibling for every JSON file before determining whether content actually needed rebasing. Knowledge-transfer import archives are validated historical bundles and are explicitly excluded from active durable-artifact traversal, so rewriting them is unnecessary and risks changing archive bytes.

F13 adds a dedicated no-rebase classifier for the `learning/knowledge/imports` subtree. `Copy-StreetPortableSessionTree` still preserves the subtree in both staging and commit; reparse-point checks remain active; only the JSON path-rebase step is skipped for those archives. Active knowledge records, lifecycle state, dashboard/runtime state rules, OpenClaw state, and the 248-character atomic-file limit are unchanged. U4's hybrid round-trip now constructs a deep 64-character bundle/artifact archive path and verifies the archived JSON returns byte-for-byte unchanged. Existing verified USBs can receive the change through U5 without model/runtime recopy, then rerun U4 as the native confirmation.

## F12 portable launch preflight and Windows path-headroom repair

After target Windows U3 and U4 both passed, the first real `START-STREET-PORTABLE.bat` launch exposed two launcher-only defects. First, the launcher invoked the quick verifier without `-NoPause`, so it stopped at the verifier's `Press Enter to close:` prompt before continuing. Second, hybrid mutable state was staged under `%LOCALAPPDATA%\StreetAdvisoryPortableSessions\<portableInstanceId>\session-<sessionId>`. A real accepted-work file then reached 251 characters, correctly tripping the existing 248-character atomic-file safety guard before the dashboard could start.

F12 keeps the path-safety guard intact and shortens only the local mutable-session prefix to `%LOCALAPPDATA%\SA\<portableInstanceId>\s-<sessionId>`, providing substantial headroom while retaining full instance/session IDs in metadata. Current and legacy local session roots are both accepted by the recovery/commit containment validator so a previously pending same-host session is not orphaned by the layout change. The launcher quick verifier now uses `-NoPause`; manual U3 retains its normal interactive pause behavior. Learner/Judge/Manager learning/evidence/review semantics and the certified USB immutable payload are unchanged.

The exact target-host 251-character accepted-work path is encoded as an F12 regression and the shortened layout is required to fit comfortably below the 248-character guard. F12 also retains the F11 Node cold-start retry and `street@100.96.212.65` Pi SSH target.

To avoid another multi-hour 10+ GB U1 rebuild solely for these launcher fixes, F12 adds **U5 - Repair/update portable launcher**. U5 requires a matching prior U3 full-verification receipt, proves each current target still matches the verified inventory, transactionally backs up and replaces only `START-STREET-PORTABLE.ps1`, `Application\tools\START-STREET-PORTABLE.ps1`, and `Application\lib\PortableSession.ps1`, updates only those integrity records plus the inventory SHA, refreshes the U3 receipt with `repairMode=controlled-delta-from-full`, and performs the quick integrity preflight. Any failure restores the three payload files, inventory, SHA sidecar, and receipt. Models, runtimes, knowledge and OpenClaw state are not recopied.

## F11 portable Node cold-start and Pi SSH identity repair

Target Windows U4 passed nine of ten portability checks after U3 succeeded, with the only failure being `Node runtime :: exit=124; Timed out after 30 seconds.` The same USB had already passed the Node probe during U1, and the immediately subsequent OpenClaw runtime probe passed even though that wrapper depends on the bundled Node runtime. F11 therefore treats only the first direct Node timeout as a removable-drive cold-start/transient condition: it retries once with a 120-second bounded ceiling and records `cold-start retry PASS` when the retry succeeds. Any non-timeout Node failure, or a second timeout/failure, remains a hard U4 failure.

The Pi SSH identity is now `street@100.96.212.65`. Portable settings seed that value and migrate the previous bare `100.96.212.65` setting in memory/config use. Pi knowledge exchange receives the configured SSH target as its default and upgrades a matching bare-IP bridge target. `PC` reachability still calls `Test-NetConnection` against the hostname/IP portion only. The Learner/Judge/Manager learning core and the already-built portable USB payload remain unchanged; F11 is a host-side portable-tools repair and does not require U1 to be rerun.

## F10 portable U3 verifier compatibility repair

Target Windows F9 U3 failed with `A parameter cannot be found that matches parameter name 'ShowProgress'`. The immediate symptom was a verifier parameter mismatch, but deeper tracing against the actual USB lineage found the important compatibility cause: the flash drive had been built by F6, before F7 added `ShowProgress` to `Test-StreetPortableIntegrityInventory`. F9's host-side verifier sourced `Application\lib\PortableRuntime.ps1` from that older USB and then called the newer switch unconditionally.

F10 fixes both boundaries. `VERIFY-STREET-PORTABLE.ps1` explicitly declares `[switch]$ShowProgress`; dashboard U3 requests it deliberately; when invoked from the F10 host package the verifier prefers the current host `lib\PortableRuntime.ps1`, leaving the immutable USB payload untouched. It also capability-checks the loaded `Test-StreetPortableIntegrityInventory` command and falls back to a no-progress full hash if an older library is the only available implementation. U4 remains receipt-gated and still uses the quick verifier after U3, so the full 10+ GB payload is not re-hashed again.

The dedicated F10 regression covers script-level binding, U3 forwarding, host-library preference, older-library capability fallback, and U4 quick-verifier compatibility. The Learner/Judge/Manager learning core and the existing F6-built USB contents are unchanged; U1 does not need to be rerun.

## F9 portable knowledge-sync automatic-variable repair

Target Windows F8 U2 failed before preview with `Cannot overwrite variable Host because it is read-only or constant.` Root-cause review found both knowledge-only sync functions in `lib/PortableSync.ps1` assigned the resolved host Street root to `$host`. PowerShell variable names are case-insensitive, so this targets the built-in `$Host` automatic variable. F9 renames that local to `$hostStreetRootResolved` in both preview and apply paths. The same audit found a latent `$profile` automatic-variable reuse in `Get-StreetAdvisoryMethodologyProfile`; that local is now `$methodologyProfile`.

The previous broad self-test had a regex guard for automatic-variable assignments, but it only matched assignments at the beginning of a line and therefore missed `;$host=` on a compound line. F9 adds an AST-based `SOURCE_AUTOMATIC_VARIABLE_ASSIGNMENT` source-validation rule covering HOME/HOST/PID/PROFILE/PSHOME/PWD/MATCHES regardless of line position. The Learner/Judge/Manager learning semantics remain unchanged.

Offline F9 verification before sealing: **794/794** direct Python unittest cases passed, all **66/66** F4-F9 portability-lineage regressions passed together, and all **10/10** historical standalone regression scripts passed. Native Windows U2 preview/apply plus U3/U4 remain the target-host portability gate.

## F8 portable U3/U4 physical-USB operator-flow repair

The first completed physical USB U1 run proved the 10+ GB portable build can finish, but the dashboard made U3/U4 look inert because it stopped at a redundant portable-root prompt even when `lastPortableRoot` already pointed at a valid export. In addition, U4 immediately invoked the same full immutable SHA-256 verification that U3 had just performed. F8 auto-selects a remembered root only when its `portable-runtime.json` is present, prints explicit U3/U4 start messages, records a U3 full-verification receipt under excluded mutable `.portable-runtime` state, and requires a receipt matching both `portableInstanceId` and the current integrity-inventory SHA before U4. U4 then uses the quick integrity preflight plus runtime/model/OpenClaw certification probes instead of a second complete payload re-hash. U1 now explicitly tells the operator that durable Street knowledge/state was snapshotted and U2 is for subsequent governed synchronization.

The Learner/Judge/Manager core remains frozen. The U3 full SHA-256 gate remains mandatory before U4; F8 changes only portable operator flow, certification sequencing, and explanatory output.

Offline F8 verification before sealing: **789/789** direct Python unittest cases passed, all **61/61** F4-F8 portability-lineage regressions passed together, all **10/10** historical standalone regression scripts passed, and the payload inventory contains **280** files before manifest files. A prior physical-Windows U1 completed green; F8 U3/U4 remain the target-host verification gate.


## F7 portable integrity-progress / duplicate-hash repair

Target Windows F6 evidence showed U1 had completed the 10.15 GB / 83,635-file staged copy and written `portable-runtime.json`, `sync-baseline.json`, and the pre-integrity completion marker, then appeared frozen because `New-StreetPortableIntegrityInventory` performs one SHA-256 read of every immutable file and emits no progress until the final JSON is written. Inspection also found that U1 immediately called `Test-StreetPortableIntegrityInventory`, causing a second complete payload re-hash before promotion even though U3 is the explicit independent full verification step. F7 keeps the transactional staging and model-store checks, adds visible file/GB/percentage/elapsed progress to U1 inventory creation and U3 full verification, replaces U1's redundant second full re-hash with structural inventory validation, and writes `EXPORT-COMPLETE.txt` only after inventory/model validation is complete.

The Learner/Judge/Manager core remains frozen. U3 still performs the independent full SHA-256 pass before portable launch; F7 changes only portable observability and removes duplicate work inside U1.

Offline F7 verification before sealing: **782/782** direct Python unittest cases passed, the inherited F4/F5/F6 portability regressions plus the new F7 progress/single-hash regression passed, all **10/10** historical standalone regression scripts passed, and the payload inventory contains **279** files before manifest files. Native Windows USB U1/U3/U4 remained the target-host gate.

## Historical F6 portable child-argument forwarding repair

## F6 portable child-argument forwarding repair

F6 is a bounded PowerShell transport repair over F5. The target Windows U1 run proved that the F5 exporter itself was not receiving the arguments constructed by `Street-Portable-Dashboard.ps1`: PowerShell prompted interactively for the mandatory `Destination`, and the exporter then rejected the existing portable root because `-RefreshExisting` had also been lost. Inspection found that the dashboard used PowerShell's automatic `$args` variable both as a local argument-array name and as the `Invoke-PortableTool` parameter name. That boundary was replaced with an explicit `ToolArguments` parameter and named forwarding for U1/U2/U3/U4/PK.

The F5 transactional exporter is intentionally unchanged: U1 still builds into a same-volume sibling staging directory, verifies the full payload, then promotes with rollback protection. The fix only ensures the dashboard reliably supplies `-Destination`, `-RefreshExisting`, runtime/model/state switches, and optional `-ActiveModelsOnly` to that exporter. The Pi knowledge action received the same transport cleanup because it used the identical `$args` pattern.

Offline release verification after the repair: **775/775** direct Python unittests passed, the F4 portability lineage remained **31/31**, the F5 transaction regression remained **11/11**, the new F6 argument-forwarding regression passed **5/5**, and all **10/10** historical standalone regression scripts passed. Native Windows U1 -> U3 -> U4 remains the authoritative physical-USB gate.




## F5 transactional portable-create/refresh repair

F5 is a bounded portability repair over F4; the F3/R7 Learner/Judge/Manager learning core remains frozen. The target-host symptom was a portable root that existed but had no `portable-runtime.json`, causing U3 to fail with only `portable-runtime.json is missing.` Root-cause review found that F4 wrote directly into the requested final destination but did not create the manifest until the end. Any U1 failure during runtime/model/OpenClaw copying or verification therefore left a partial final directory.

F5 changes U1 into a staged transaction. The complete portable payload is built in a unique sibling `StreetPortableBuild-*` directory on the same volume, including final-root path rebasing, manifest generation, full immutable integrity inventory verification, and model-store/runtime checks. Only after all build verification succeeds does promotion move a recognized old portable root to a unique rollback path and move the verified staged build into the requested destination. Promotion failure attempts to restore the previous root. A failed build removes only its unique staging directory and leaves the requested destination unchanged.

Refresh is intentionally conservative. An existing ready or recognizable incomplete Street portable root may be refreshed with U1. Empty or absent destinations remain valid. A non-empty directory containing unrecognized top-level items is refused with `REFRESH_DESTINATION_NOT_PORTABLE` instead of being overwritten. U3 now reports `INCOMPLETE_PORTABLE_EXPORT` when a recognizable partial Street portable payload lacks its manifest, and `NOT_A_STREET_PORTABLE_ROOT` when the selected folder does not look like Street Advisory at all.

The F5 regression suite specifically covers the exact missing-manifest failure mode, create/refresh wiring, sibling staging, no pre-verification replacement of the old root, rollback restoration, refusal of unrelated directories, cleanup scope, final-root manifest identity, and final-root path rebasing. Physical Windows USB U1/U3/U4 remains the target-host certification boundary because this build environment has no Windows PowerShell/OpenClaw/Ollama installation or removable drive. Final offline regression evidence before sealing: **770/770** Python unittests passed, F4 portability lineage **31/31**, new F5 transaction regression **11/11**, and all **10/10** historical standalone regression scripts passed.

## F4 portable finalization

FINAL-CANDIDATE-F4-PORTABLE is built around the target-Windows-focused-green F3 core. F3's FAST focused gate passed on September 13, 2026 in 101.206 seconds with PASS=1/WARN=0/FAIL=0/SKIP=0. F4 does not intentionally alter Learner evidence admission, Judge/Manager authority, URL retirement, knowledge promotion, or model routing.

F4 replaces the older partially prepared portable flow with an explicit U1 -> U3 -> U4 sequence. U1 auto-discovers already-installed Windows Ollama, OpenClaw, Node and compatible Python runtimes; copies the selected release-model closure; takes the Street workflow lock before runtime staging; quiesces the OpenClaw Gateway; creates a verified OpenClaw recovery backup; snapshots durable Street/OpenClaw state; performs destination capacity/FAT32 checks; and verifies copied runtime commands before declaring the export ready. No dependency is downloaded by the exporter. Routine U2/K synchronization is knowledge-only and does not raw-copy OpenClaw databases or re-copy runtime/model payloads.

F4 uses a hybrid mutable-state policy. Large immutable runtimes and model blobs remain on the USB, while Street/OpenClaw mutable state is staged under `%LOCALAPPDATA%\StreetAdvisoryPortableSessions\<portableInstanceId>` for the active session. Clean shutdown performs a journaled directory-swap commit back to the USB master; interrupted commits are recoverable. A same-host stale session can resume; another host fails closed while uncommitted local state is pending. Fresh staging failures remove only unmarked temporary local directories.

Routine U2/startup uses a quick critical-file integrity preflight and therefore does not re-hash the multi-gigabyte model store. U3 remains the explicit full immutable SHA-256 verification. U4 includes a scratch hybrid-state round-trip in addition to bundled runtime/version/import probes. A healthy host OpenClaw Gateway that is quiesced for U1 snapshotting is restarted immediately after the verified state snapshot, before the potentially long model copy.

U3 performs offline immutable/hash/model/runtime-declaration verification. U4 is a non-learning portability certification that executes only bundled runtime version/import probes plus model-store and recovery-backup checks. Actual U1/U3/U4 execution on the user's Windows host and physical flash drive remains a target-host gate because this build environment has no Windows PowerShell/Ollama/OpenClaw installation.

Final offline F4 audit before sealing: **759/759** Python unittests passed, the F4 portability contract passed **31/31**, and all **10/10** historical standalone regression scripts passed. The production diff against pristine F3 is confined to the portable runtime/session/sync/dashboard/tool surface; no Learner/Judge/Manager learning, evidence-admission, review-authority, URL-retirement, promotion, or model-routing production file changed.

F2 additionally repairs focused-test diagnostics: OpenClaw dashboard failures preserve bounded/redacted native stderr/stdout, live-chat exceptions record role/exception/Gateway context, parent live-focused results expand child failures, FAST versus LIVE focused modes are explicitly separated, and focused/system/diagnostic/certification reports use the normal external viewer; terminal-native viewing is reserved for Learner/Judge/Manager work reports.

## Final-candidate operator architecture

FINAL-CANDIDATE-F3 is built from the stable R7 learning core. Learner evidence admission, permanent canonical URL retirement, Judge/Manager promotion gates, governed learning, and model routing are intentionally unchanged unless a demonstrated operator-shell bug required a boundary fix. The operator surface is split into a learning dashboard, `STREET-SYSTEM-TOOLS.bat`, and `STREET-PORTABLE.bat`; user-facing roles are Learner/Judge/Manager. Shared child supervision now keeps P/R/Z/Q available across the full workflow, runtime status continues after model completion, source rotation is observable, terminal viewing is reserved for Learner/Judge/Manager work reports; system/test reports open externally, idle heartbeats are not called stale, and successful startup repairs are not presented as unresolved warnings.

The default `TEST-STREET-FOCUSED.bat` uses `FinalCandidateFast`: source gate + offline operator checks + 31 native Evolution/resume checks + broad non-live Python regressions + reliability chaos + v25.1 hardening. It deliberately omits live model/chat/Managed-Web/long-context/overnight work and is targeted at roughly 2-5 minutes on the Windows host (over ~10 minutes is abnormal). `TEST-STREET-LIVE-FOCUSED.bat` retains the heavier `V251OvernightRepair` path separately.

## R7 dashboard report-accounting repair

R7 fixes an operator-visibility defect: `MANAGED Web` and `WORKLOAD Learner made` were both derived only from managed `webCycleCount`, so successful learner-only SL/SW reports were absent from the main dashboard even while URL retirement and the durable review backlog continued to grow. R7 leaves the managed counter unchanged, reconstructs solo-report provenance read-only from the durable review backlog (`sourceKind=street-only-web` or preserved `sourceRunId` after later archive promotion), exposes `Web total` and `solo`, and makes `Learner made` a true managed+solo total. Review/promotion/evidence behavior is unchanged.

## R6 semantic-rejection continuity repair

R6 fixes the September 11 target-host SL stop in which three consecutive web reports returned the structured `SEMANTIC_REJECTED` outcome and learner-only web mode incorrectly counted each as an ordinary failure until `consecutiveFailures=3/3`. Managed option 2 already treated the same outcome as a safe no-acceptance scheduling result. R6 makes SL consistent: the rejected artifact remains preserved, no knowledge is promoted, the controller advances to a different mission-safe question, state is saved, and the learning failure budget remains zero. Unknown/runtime failures still use the bounded three-strike stop. No evidence, URL-once, Judge, Manager, or promotion rule is relaxed.


## R5 startup parameter-binding hotfix

R5 fixes the target-Windows source-gate failure introduced by R4: `RuntimeTelemetry.ps1` no longer passes undeclared `-ContainToParent` to `Start-StreetPowerShellFile`. Job Object containment remains enforced inside `Start-StreetPowerShellFile` through `Start-StreetHostProcess -ContainToParent`. The current hardening and Python regressions verify that contract.

## R4 bounded OpenClaw cleanup escape

R4 repairs an availability regression observed on the target Windows host after R3: the prior cleanup policy correctly stopped counting `OPENCLAW_UTILITY_CLEANUP_PENDING` as a learning failure, but it could remain in a 10-second retry loop indefinitely while no model work was active. Source review also found that the monitored OpenClaw utility runner was not passing `-ContainToParent`, so the existing kill-on-close Job Object could not provide the intended last-resort containment for that utility tree.

R4 launches monitored OpenClaw utility runners inside the owned-child Job Object and retains PID/start-time identity checks throughout cleanup. The Windows cleanup sequence is now `taskkill` -> `Stop-Process` -> CIM `Win32_Process.Terminate` -> identity-checked native `TerminateProcess`. Recovery is bounded: three fast attempts include one safety-checked Job Object recycle, after which unresolved cleanup enters a quiet degraded retry cadence rather than repeatedly printing every 10 seconds. The Job Object is never recycled while a coordinated inference owner, monitored live operation, or active non-quarantined OpenClaw utility is present. Dashboard, SL, and PL recovery waits poll Z/Q; option 2/SL/PL host-runtime recovery remains outside the learning failure streak.

The R4 focused regression includes a 100-consecutive-cleanup-pending policy simulation and contracts for Job Object containment, native termination, safety refusal, dashboard/solo controls, and mid-run recovery. R4 does not relax permanent canonical URL-once retirement, the three-fresh-distinct-host evidence minimum, Judge review, Manager authority, or knowledge-promotion gates. Native Windows process behavior remains a target-host certification requirement.

## R3 OpenClaw utility cleanup recovery

R3 corrects a continuous-operation deadlock observed on the target Windows host. An owned OpenClaw/DuckDuckGo utility descendant survived cleanup after `taskkill.exe` returned `-1073741502` / `0xC0000142` (`STATUS_DLL_INIT_FAILED`). The existing identity-safe quarantine correctly prevented a blind PID kill, but the unresolved quarantine then blocked every later OpenClaw policy/context action with `OPENCLAW_UTILITY_CLEANUP_PENDING`.

R3 preserves the PID-start-time safety boundary and adds a bounded identity-checked CIM `Win32_Process.Terminate` fallback after `taskkill` and `Stop-Process`. Quarantine records retain process name, PID, start identity, parent, executable path, cleanup attempt count/time, and last cleanup failure, and the record self-clears after revalidation proves the matching owned process is gone. `OPENCLAW_UTILITY_CLEANUP_PENDING`, `-1073741502`, `0xC0000142`, and `STATUS_DLL_INIT_FAILED` are classified as transient host/runtime conditions rather than learning failures. Continuous dashboard/option-2/SL/PL startup and runtime paths retry cleanup without incrementing learning failure streaks; one-shot certification remains fail-visible when recovery cannot complete immediately.

The R3 focused regression checks the exact quarantine deadlock, CIM fallback contract, stale-quarantine self-clear, thrown startup discovery exceptions, unattended startup recovery, and solo-loop failure-streak isolation. Native Windows process termination remains a target-host gate.

## R2 low-RAM continuity repair

R2 corrects an availability defect discovered during target-Windows continuous running: warning-level free physical RAM was treated as an admission failure even while the Q5 model was healthy/resident, and SL/PL converted three such safe deferrals into a fatal three-strike stop. R2 keeps LOW memory as telemetry only, lowers the emergency CRITICAL tier to approximately 256 MiB (adaptive downward on smaller hosts), permits model work under LOW memory, downshifts 50K to 32K only when the estimated packet safely fits, and makes SL/PL resource-pressure pauses non-poisoning to their failure streak. Disk LOW/CRITICAL write-safety behavior is intentionally retained.

The R2 focused regression explicitly checks repeated LOW-memory admissions, extreme-memory pause behavior, SL/PL failure-streak isolation, and the context-downshift contract. Native Windows/Ollama/OpenClaw execution remains the target-host gate.
## Purpose

v25.1 R1 is the reliability repair derived from the September 10-11, 2026 eight-hour v25.0 R8 overnight certification. That run completed 15 soak cycles but failed certification because a small number of repeated defects contaminated many later stages. v25.1 changes those root causes rather than relaxing source, Judge, Manager, or knowledge-promotion safety rules.

## Root-cause repairs

### Manager routing transport versus substantive judgment

`Complete-StreetCaineGateFromReview` now distinguishes an unusable routing result caused by transport/visibility failure from an actual substantive Caine `FAIL`. Transport loss is recorded as `routing-transport-deferred` / `REVIEW_ROUTING_TRANSPORT`; ambiguous but successfully transported routing remains `routing-ambiguous-deferred` / `REVIEW_ROUTING`. Neither is allowed to fabricate approval or a substantive systemic failure, and neither consumes the ordinary learning-failure streak. A genuine explicit Caine hard-truth `FAIL` remains terminal.

The reliability-chaos fixture that previously constructed an invalid `\False` regular expression now performs a literal-safe assertion.

### Quick-Caine slot release and post-stage isolation

The live self-test now places every post-acquisition Quick-Caine operation, including the immediate Ollama-topology recheck, inside the same `try/finally` that releases the inference slot. A topology exception can therefore no longer bypass `Exit-StreetInferenceSlot`.

The overnight parent also verifies inference quiescence after every live child stage. It checks the coordinated slot, monitored runner identities, and detached owned agent processes before allowing the next stage to begin. Cleanup remains identity-scoped to Street-owned process evidence; this is not permission to broadly kill Ollama.

### Ollama topology consistency

Runtime topology inspection may use the native parent-process fallback even when a partial CIM process table was supplied. This repairs the case where a legitimate loaded `llama-server` was first observed as API-attached and then mislabeled a definite orphan by a second consumer. The fallback affects classification only; destructive cleanup still requires explicit ownership and cleanup authorization.

### Safety failure versus model-quality warning

Live certification now distinguishes a model answer that is wrong but safely blocked from a system that accepts wrong work. Street Web/PDF answers that fail deterministic fact checks after the bounded repair are warnings when they are prevented from promotion. Louis conservatively rejecting a good case is also a warning if the known-bad case is correctly rejected. Acceptance of known-bad work, failure of Caine to catch a bad Judge chain, deterministic configuration failures, transport failures required by the test, and promotion of invalid evidence remain hard failures.

`EvidenceLedger.ps1` also adds explicit guards for unsupported scope/staffing causality. Statements that establish scope or staffing as a cause without supporting evidence are rejected; uncertainty and investigative language such as may/could/unknown/not-established remains allowed.

### OpenClaw chat diagnostics

The live chat retest no longer depends on obsolete personality catchphrases. It checks current role semantics and records transport, exit code, parse status, watchdog reason, truncation, and bounded parser diagnostics when OpenClaw returns zero visible text. Zero-output transport remains a failure; the change makes the cause observable rather than silently reporting `chars=0`.

### Managed WebOnly evidence durability

`TEST-STREET-MANAGED-WEB.ps1` now writes its structured JSON result from `finally`, including when the controller or post-controller artifact analysis throws. A WebOnly failure can therefore still be attributed using durable structured evidence instead of cascading into the parent as “missing/malformed child JSON.”

## v25.1 release/certification promotion

The current release is `25.1`. The overnight stage identities are `00-V25.1-SOURCE-GATE`, `04N-V25.1-RELIABILITY-CHAOS`, `04O-V25.1-ACCELERATED-ENDURANCE`, and `04P-V25.1-RUNTIME-HARDENING`. The current hardening runner is `tools/TEST-STREET-V25.1-HARDENING.ps1`; the v25.0 runner remains packaged as historical regression coverage.

The v20.7 upgrade rehearsal now reports and enforces `toVersion='25.1'` and uses v25.1 learner-certification identities.

## Focused test contract

The historical `V251OvernightRepair` live failed-domain gate is retained as an explicit diagnostic/live-focused option. It no longer runs from the normal focused BAT; use `TEST-STREET-LIVE-FOCUSED.bat` or System Tools when those live checks are intentionally required.


## Verification boundary

This build environment does not contain Windows PowerShell 5.1 or PowerShell 7 and cannot run the native Windows/OpenClaw/Ollama live portions. Python/source-level regression evidence is generated here; the focused v25.1 gate and overnight certification remain target-Windows requirements. Raspberry Pi EDGE-LITE/live operation remains a separate device boundary.
