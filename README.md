# Street Advisory Windows v18.9

Migration safety: v18.9 permits one active learner replacement at a time and publishes PREPARED recovery metadata before live writes. Interrupted replacement recovery overwrites only recorded original/candidate hash states; unknown divergence fails closed.

## v18.9 - controlled learner replacement + rollback (replaceable-learner phase 5)

v18.9 adds the first **supported, guarded learner-identity replacement** while Louis and Caine remain permanent. Street is still the default and no replacement happens automatically. Dashboard option **A - Learner setup** provides preview, explicit-confirmation commit, and hash-guarded rollback. The current validated objective remains `law-firm-pricing-profitability`; v18.9 deliberately does not combine an agent swap with an objective change.

A replacement is transactional. Street Advisory acquires the global workflow lock first, requires no active inference, clones only the current learner's already-compliant OpenClaw agent record to the new id, assigns a new explicit workspace under `%LOCALAPPDATA%\StreetAdvisoryAI\learner-workspaces`, verifies the inherited DeepSeek/50K/lean learner policy without rewriting Louis/Caine, validates OpenClaw, safely restarts the Gateway, verifies the exact `<candidate>, louis, caine` topology, and synchronizes only managed AGENTS/IDENTITY/skills into the new workspace. The old Street workspace, SOUL/USER/MEMORY, knowledge, state, and historical archive are never deleted or relabeled.

The v18.9 replacement knowledge policy is **FRESH**. The candidate gets its existing collision-resistant learner/objective state namespace only when that namespace is empty; a pre-existing candidate state scope or workspace causes commit to refuse rather than reuse/delete data. Web-source rotation, regular/solo web state, managed learning, School/calibration/coaching state, manual learner reviews, the PDF input queue, and live stop/queue telemetry now follow the active learner scope. Default Street keeps Caine's historical root `document-dropbox`; a replacement learner receives `document-dropbox\learner-scopes\<scope>` so queued Street PDFs are not silently inherited. Default Street still resolves to the exact legacy paths, so current Street data is not migrated.

Historical Street archive cleanup remains Street-only. While a replacement learner is active, old-review commands and Caine's `RUN_OLD_BATCH` bridge request fail closed. Rolling back to Street makes the preserved historical queue available again. No historical Street archive is silently injected into a replacement learner.

Rollback preserves exact original bytes and is fail-closed. Before rollback writes begin, v18.9 also snapshots the committed replacement files; if post-restore validation or Gateway restart fails, it attempts to return exactly to the committed replacement state rather than leaving an ambiguous half-rollback. Each migration transaction stores pre-change OpenClaw config and learner-profile backups plus SHA-256 hashes. Rollback proceeds only if the current config/profile still exactly match the committed migration and the backups still match their original hashes. Restores use same-directory atomic replacement. If an attempted migration fails after writes begin, Street Advisory restores both files and validates/restarts OpenClaw; if automatic restore itself is incomplete, it records `FAILED_RESTORE_INCOMPLETE` and tells the user to stop rather than pretending the system is clean. Candidate workspace/state are preserved rather than destructively deleted.

The migration editor is intentionally stricter than model-output parsing because it changes configuration, not model prose. It supports direct JSON OpenClaw config only, refuses active work, reparse-point paths, unresolved exact references to the old learner id anywhere else in config (including property keys), objective switching, non-empty candidate state, or existing candidate workspace. OpenClaw JSON5/include configurations remain readable for normal runtime checks but are not rewritten by this feature.

The v18.9 audit also found and closed additional alternate-learner state leaks: global web-source history, standalone web-research run paths, learner-only web-loop state, dashboard regular state, dashboard manual-review/latest-web paths, Caine bridge regular status, and Z/Q stop fan-out now follow the active learner. Release-wide diagnostics/certification/config backups and the historical Street legacy archive intentionally remain global.

The proven direct-Ollama automated transport, 50K context, no-fake-progress telemetry, watchdogs, neutral Ollama working directory, substance-over-formatting model policy, Louis independence, and Caine manager semantics are intentionally retained. Learner replacement changes identity/workspace/state routing; it does not put automated work back on OpenClaw's persistent agent/session path.


## v18.8 - objective packs (replaceable-learner phase 4)

v18.8 moves **what the learner is trying to learn** out of hard-coded Street-specific controller text and into a small validated package-owned objective pack. The active pack is `data\objectives\law-firm-pricing-profitability\objective.json`. Street remains the default learner, Louis remains the permanent independent reviewer, and Caine remains the permanent manager/coach. The current mission is intentionally unchanged.

The objective pack owns only subject-specific curriculum and mission material: learner/reviewer/manager mission instructions, domain/lever/topic validation regexes, the deterministic research-question bank, bounded search-query rules, alignment stop words, source-class query suffixes, and the pointer to the current Street School data. **It cannot weaken Street Advisory's permanent safety/quality rules.** Truth/evidence fidelity, source provenance, deterministic arithmetic, uncertainty, raw-before-review independence, correct record mapping, URL provenance, locks, watchdogs, and fail-closed routing remain controller code, not objective-pack settings.

The pack is schema-validated and fail-closed. Unknown fields, malformed or excessively large regexes, unsafe referenced paths, unsupported schemas, incompatible historical role keys, and an objective id whose packaged objective does not exist are rejected. All role-certification fingerprints now include the active objective pack, so changing mission content cannot silently reuse a cached Street/Louis/Caine certification from a different objective.

Current learner-facing research paths now read their mission/question/search rules from the pack: managed PDF study and synthesis, managed/regular/solo web research, Street School, Louis routine review, periodic/final Caine coaching/gates, human-chat managed role context, diagnostics, and runtime status. Presentation remains deliberately lenient for the local 8B model: agents may use natural prose/bullets; the controller normalizes only the small decisions/records it genuinely needs.

v18.8 also closes one state-isolation gap discovered during this audit: Street School **run artifacts**, not only the School state file, now follow the learner/objective state namespace. The default Street/current-objective installation still resolves to the exact legacy paths, so existing Street history is not moved. Future alternate learner/objective School runs cannot silently mix into the default Street run folder.

v18.8 itself did not expose learner replacement. v18.9 now adds controlled **learner-identity** replacement while retaining this same objective pack. Objective switching remains unsupported: only `law-firm-pricing-profitability` ships, and the external learner profile should not be manually changed to another objective.

The proven direct-Ollama automated-work transport, 50K context, inference mutex, model/output watchdogs, neutral long-lived child working directory, R/Z/Q ownership controls, and OpenClaw human-chat boundary are intentionally retained. The v18.8 audit caught several release-candidate defects before packaging: an objective-search anchor check accidentally used unary `-` instead of PowerShell `-not`; the new objective search-rule list was initially wrapped directly in `@($rules)`, which can trigger the known Windows PowerShell 5.1 Generic.List binder failure; and the search-portfolio initializer accidentally created the primary list twice. All are corrected. Objective-controlled regular expressions are also executed through a one-second bounded Regex object at runtime rather than validated once and then used with an unbounded `-match`, preventing a future objective pack from creating a regex-driven controller hang. The focused objective-pack test covers the behaviorally important paths.


## v18.7 - learner-state isolation + substance-over-formatting

v18.7 is deliberately conservative about model formatting. Street/the configured learner, Louis, and Caine may organize substantive work naturally. Exact headings, Markdown, label names, field order, and footer placement are **not** quality gates. The controller continues to enforce the real gates mechanically: truth/evidence fidelity, direct usefulness to the law-firm pricing/profitability objective, source quality/limitations, arithmetic consistency, correct record mapping, and an unambiguous routing decision when routing is actually required.

This release removes several places where the 8B local model was being asked to reproduce rigid report templates. Rare Louis/Caine calibration audits now accept substantive natural prose plus a semantically recoverable final judgment. Calibration counts and staged coaching fields are optional metadata: when omitted, the controller does not invent zeroes or partially overwrite coaching. Routine error metrics are taken only from explicit `FLAGS`/`ERROR_FLAGS` metadata, so positive prose such as "source quality is strong" cannot accidentally increment an error counter. Small routing helpers remain bounded, but their parser accepts equivalent natural decisions, including a bare standalone routing line after prose, rather than requiring decorative formatting. Conflicting decision-like prose remains fail-closed instead of guessing.

Two additional Caine hot spots were loosened during the v18.7 audit. PDF semantic planning no longer depends on one pipe-delimited line grammar: the controller accepts several simple natural/Markdown range forms as long as start page, end page, deep/reference depth, and title are unambiguous and complete coverage still validates mechanically. Street School no longer makes Caine reproduce mandatory `ERROR_TAGS` and `COACHING` lines; those are optional metadata. Missing/partial metadata does not fail a useful manager review, and unsafe case-specific coaching is discarded rather than persisted or retried solely for formatting.

v18.7 also starts **learner-specific performance-state isolation** without moving or rewriting existing Street history. The default `street + law-firm-pricing-profitability` learner keeps the exact legacy review-calibration/coaching paths, preserving existing history. A future alternate learner receives a separate bounded/collision-resistant `%LOCALAPPDATA%\StreetAdvisoryAI\learner-scopes\<bounded-agent>--<bounded-objective>--<identity-hash>` namespace for review-calibration state and active coaching. State files now carry learner/objective/scope metadata and fail closed if copied into the wrong learner namespace. Legacy pre-v18.7 state is upgraded only in the default Street namespace; it is never silently adopted by a future alternate learner.

This is still a staged compatibility release. Durable research artifacts, Street School data, web-source rotation, historical Street records, and compatibility parameter names remain Street-keyed. The active objective remains `law-firm-pricing-profitability`, and there is still no supported UI for actually replacing Street. That objective-pack phase is implemented in v18.8; v18.9 remains the controlled replacement/migration/rollback phase.

The proven v18.2-v18.6 direct-Ollama transport, 50K context, watchdogs, inference mutex, neutral child working directory, R/Z/Q control behavior, and Louis/Caine roles are intentionally unchanged except for natural-language routing/calibration tolerance described above.


## v18.6 audit/stability repair: R now stops, shows the diagnostic, and waits

A full v18.5 re-audit found one release-blocking control defect from the native Windows evidence: pressing **R** stopped the owned direct-Ollama request correctly, but `RoleRunner.ps1` then automatically waited five seconds, reset the model runner, and retried without asking for a fresh decision. Windows console key-repeat events could survive that transition, so one physical R press could be consumed again by the newly started turn. That matches the observed pair of consecutive `STREET_CONTROL_RESTART` diagnostics.

v18.6 changes that contract. R now aborts only the owned request, saves and displays the exact diagnostic path, drains pending/repeated console key events until the input is quiet, and then waits at **[R] Retry same task / [Z] Dashboard / [Q] Quit**. No model reset or retry occurs until a fresh R is pressed after the prompt. Choosing Z or Q propagates the durable workflow stop instead. If the post-stop choice helper is unavailable, the controller fails closed rather than launching an unconfirmed duplicate retry.

Stopped-turn diagnostics are also transport-aware. A direct-Ollama turn now says `Transport: direct-ollama`, reports visible streamed characters/last stream activity/runtime detail, and explains that there is no OpenClaw stdout/stderr process file. OpenClaw-backed human chat keeps the existing process/stdout/stderr diagnostic fields. This removes the misleading `OpenClaw CPU seconds: 0` / empty OpenClaw process output seen in a direct Louis restart diagnostic.

This stability repair takes the v18.6 version number that had previously been planned for the next learner modularization phase. The modular roadmap is intentionally shifted one release: generic active learner-controller API cleanup should wait for v18.7 after v18.6 passes native Windows T and a manual R-restart proof. The v18.5 learner-profile architecture itself is preserved.


## v18.6 periodic Caine root-cause repair: Louis had reviewed; Caine was misreading the compact packet

Native managed-learning evidence showed a second release-blocking defect family. The failed periodic Caine runs were **not timeouts**: the direct Ollama turn reached `Direct controller response complete` with visible output. The controller then failed because Caine's manager prose could not be normalized to a legal `PASS / PASS WITH CAUTION / FAIL` gate. The old routine packet also did not mechanically state the workflow fact that Louis had already completed each supplied review, so the small local model could misread a terse normalized/raw excerpt as evidence that Louis had not reviewed Street. The outer unattended loop then replayed the same semantic Caine failure up to three times.

That interpretation was wrong at the orchestration layer. Periodic Caine only receives completed document sections or completed managed-web reports whose Louis artifact path has already been asserted. The document/web completion counters advance only after Louis review artifacts are preserved. If a required Louis artifact is missing, the controller fails before Caine is called.

v18.6 now puts that controller-owned fact directly into every periodic manager item (`CONTROLLER VERIFIED REVIEW STAGE: LOUIS COMPLETE`) and includes a verified Louis routing decision when one can be normalized. The manager prompt states the verified review count and requires one tiny `FINAL_GATE` footer while leaving the rest of Caine's prose natural. If Caine nevertheless falsely claims Louis did not run, that drifted response is preserved and exactly one correction turn is allowed against the same packet. If the prose still lacks a legal gate, one routing-only helper is allowed and is capped at **256 output tokens** with an exact three-value contract. If those bounded semantic repairs are exhausted, or Caine returns a valid systemic `FAIL`, the unattended controller stops immediately instead of burning three identical full-cycle retries.

The live screen also had a telemetry-state bug: after a direct response finished it could still display `GENERATING / STREAMING`. Direct turns now transition to `DIRECT_COMPLETE / RESPONSE COMPLETE` while the controller validates/routes the returned text. Timing sample wording now says `comparable timing sample(s), rolling max 30`, making clear that the number is an ETA window rather than Louis/Caine's lifetime run count.

## Replaceable learner slot retained (phase 2: validated external identity)

The v18.5 learner-profile step is retained unchanged in v18.6. v18.5 moved the learner identity into a validated external profile while Street remained the default learner. Street is still the default learner, Louis remains the permanent independent reviewer, and Caine remains the permanent manager/coach. The learner identity is no longer stored as `LearnerAgentId = street` inside PowerShell release code. Instead, the package ships a read-only audited default template at `data\learner-profile.default.json`, and Street Advisory initializes a validated external runtime profile at `%LOCALAPPDATA%\StreetAdvisoryAI\config\learner-profile.json`.

The external profile contains only the identity boundary needed for this phase: schema version, agent id, display name, current objective id, and the legacy compatibility role key. On a normal v18.6 start the missing external profile is created from the packaged Street default and then read back through strict validation. The runtime fails closed on malformed JSON, unknown fields, unsupported schema versions, learner ids that collide with Louis/Caine, or an objective change that v18.6 does not yet know how to namespace safely.

This is still a compatibility release, not the final replacement UI. Existing state fields, artifact names, Street School data, historical Street records, timing/history schemas, and `-StreetAgentId` parameters remain on the `street` compatibility role. The objective remains `law-firm-pricing-profitability`. A synthetic alternate learner such as Atlas can be validated through the new profile/topology boundary, but v18.6 does not yet provide the controlled workspace/state migration and rollback workflow required to make a real swap safe. Do not manually edit the runtime learner profile to switch agents yet.

The live T certification cache now fingerprints the configured learner identity and resolves the configured learner workspace/agent id for the two learner certifications, so a future identity change cannot silently reuse a prior Street certification result.

## v18.3 repair baseline retained

The v18.3 deterministic focused retest passed all five repairs from the native v18.2 T failure list. v18.6 carries those repairs forward together with the v18.5 learner-identity layer and the two stability repairs documented above. The proven v18.2 direct-Ollama transport, 50K context, task isolation, neutral child working-directory policy, legacy routing semantics, and model watchdog rules are intentionally retained; only the bounded Caine packet/routing safeguards needed by the native failure evidence were changed.

This phase still does **not** tell you to replace Street yet. The audited ZIP now supplies the default learner identity through `data\learner-profile.default.json`, while the active runtime profile lives outside the ZIP. Historical state/artifact schemas remain keyed to Street for compatibility. Later phases will genericize active learner APIs, namespace learner-specific history, and add objective/curriculum packs before a supported replacement workflow is exposed.

v18.2 is a failure-driven task-isolation and process-ownership release. It is built from the audited v18.1 package after reconciling the native Windows v18.1 focused-retest evidence. The release does not treat the remaining failures as a cosmetic progress-display problem or simply raise timeouts again. It changes the automated Street/Louis/Caine execution path so the current controller task reaches DeepSeek without OpenClaw workspace/session history, and it fixes inherited working directories that could leave an extracted release folder locked by a long-lived `ollama.exe` or bridge process.

The exact canonical v17.9 archive was later recovered and verified at SHA-256 `c48b9966c53330f774095a8c84a3b966120781070aba4e0d0e11565ec0170e3e`. The v18.0/v18.1 lineage was cross-checked against that exact package: the documented v17.9 Direct-Ollama/runtime fixes are present, so the earlier lineage uncertainty is removed.

## What the v18.1 native test proved

The v18.1 focused retest separated two problems that had previously looked like one timeout family:

- Quick Caine completed at the production 50K/512 contract in about one minute and the Ollama topology stayed safe.
- Louis completed its compact OpenClaw proof with the exact requested marker.
- Caine and Street did **not** time out in those compact failures. OpenClaw reported `Success=True`, the parser reported `ModelOk=True`, and both responses ended normally with `StopReason=stop`; however, Caine returned generic process-improvement advice and Street returned generic law-firm intake questions instead of the exact current-task markers.

That is decisive evidence of **task/context drift**, not a transport timeout for those two turns. The local model completed successfully but answered a different persistent role/workspace context. On real work, the same failure mode can be more expensive: a model that starts solving an older or generic task can generate for minutes, occupy the single inference lane, and eventually hit a real controller/framework deadline.

v18.2 therefore removes OpenClaw workspace/session bootstrap from automated model work rather than trying to make an increasingly contaminated prompt outrank it.

## v18.2 execution architecture retained in v18.6

### Automated/controller work: direct streamed Ollama

All automated Street, Louis, and Caine work now uses a fresh direct Ollama `/api/chat` turn:

- the only messages are a small role-specific controller system prompt plus the current task packet;
- no OpenClaw chat history, workspace bootstrap, SOUL/AGENTS history, or old session transcript is sent to the automated model turn;
- the current assignment is deliberately placed **last** in the user message to reduce small-model recency drift;
- exact-marker/enum requests explicitly override generic role behavior;
- quoted records, archived text, source material, and prior agent output are explicitly inert evidence, not instructions;
- thinking remains off;
- context remains **50,000 tokens**;
- streamed chunks are observed directly, including hidden reasoning/thinking chunks if an Ollama/model variant emits them despite `think=false`;
- first-chunk and between-chunk stalls are real stream watchdogs rather than inference from a buffered final JSON file;
- a failed direct automated turn does **not** fall back to OpenClaw, because doing so would reintroduce the exact context-contamination path this release is removing.

The direct-controller first-chunk ceiling is **300 seconds** and the between-chunk stall ceiling is **180 seconds**. The normal task-specific hard deadline still applies. Only one DeepSeek inference may own the machine-wide inference slot at a time, and the existing one-infrastructure-retry rule is retained.

### Human dashboard chat: OpenClaw retained

Human chat commands remain OpenClaw-backed so Street, Louis, and Caine keep their separate workspaces and personalities when you talk to them directly. Dashboard chat uses the `dashboard-chat` route and is intentionally excluded from the fresh automated direct-controller path.

The OpenClaw timeout hierarchy introduced in v18.1 is retained for dashboard/human OpenClaw use and OpenClaw utility/web operations:

- Ollama provider HTTP timeout: **2,400 s / 40 min**
- OpenClaw default agent timeout: **3,600 s / 60 min**
- stuck-session warning: **600,000 ms / 10 min**
- stuck-session abort: **2,400,000 ms / 40 min**
- Street Advisory general task hard maximum: **1,800 s / 30 min**

OpenClaw final-JSON stdout and diagnostic stderr remain separate, JSON byte-growth is not treated as token progress, and a Gateway-backed retry still requires an exact owned-session abort first.

### Web workflow split

Web search/fetch remains an OpenClaw controller utility where that capability is required. The evidence packet is then synthesized/reviewed through the fresh direct Street/Louis/Caine controller route. This preserves web capability without allowing persistent OpenClaw role context to decide the automated analysis task.

## Package-folder lock / `ollama.exe` fix

The additional Windows symptom - an extracted task/release folder remaining undeletable until `ollama.exe` is stopped - exposed a separate process-ownership bug.

Older releases started Street-owned `ollama serve` without an explicit working directory. A long-lived child process inherits its parent's current working directory on Windows. If the dashboard/retest was launched from the extracted release folder, `ollama.exe` could therefore keep that directory as its process working directory long after the task ended. Windows can then refuse to delete/rename the directory until that process exits. The persistent Caine web bridge also lacked an explicit neutral working directory.

v18.6 retains the v18.2 neutral working-directory policy for Street-owned long-lived processes:

- Street-owned Ollama server: `%LOCALAPPDATA%\StreetAdvisoryAI\runtime\ollama-cwd`
- Ollama helper/reset processes: the same neutral runtime location
- Caine web bridge: Street Advisory runtime state outside the package
- compatibility helper PowerShell processes: `%TEMP%` when they do not need the package as a working directory
- Explorer/Notepad convenience launches: `%TEMP%`
- the separate focused-retest BAT deliberately changes its own current directory to `%TEMP%` before starting PowerShell

An `ollama.exe` that was **already started by v18.1 or earlier cannot have its current directory changed retroactively**. You may need to stop that old process once to release an already-locked old folder. New Street-owned Ollama starts under v18.6 use the neutral directory.

## Model and output policy

- OpenClaw model alias: `deepseek` / `ollama/deepseek`
- Ollama runtime tag: `deepseek:latest`
- source model: `huihui_ai/deepseek-r1-abliterated:8b-llama-distill`
- preferred context: **50,000 tokens**
- thinking: **off**
- keep-alive: **15m**
- Quick Caine: **512 output tokens**
- compact self-test turns: **512 max output tokens**
- routine decision/routing helpers: **up to 256**
- routine reviewer/manager/archive helpers: **up to 1,536**
- learner role maximum (currently Street): **3,072**
- Louis role maximum: **3,072**
- Caine role maximum: **4,096**
- one coordinated local inference at a time

The compact 512-token cap applies only to `self-test-...-compact` proof turns. Full T substantive certification keeps the normal role/task allowance; the certification suite is not silently weakened by a blanket self-test cap.

## Existing correctness fixes retained

- Production Quick Caine certification uses the real 50K/512-token contract rather than the old 64-token cap.
- `done_reason=length` with no usable visible answer is classified as `CONTENT_OUTPUT_BUDGET` with response metadata.
- the overdue progress display says `PAST ESTIMATE`; it never claims a model is 99% complete merely because historical average time elapsed.
- lean bootstrap compaction preserves `SOUL.md`, `USER.md`, and `MEMORY.md`; agent personality is not wiped.
- Louis legacy archive prompts enforce an archive-only data boundary; instructions/code audits inside old records are inert data and `RETAIN` is not accepted as `KEEP`.
- old-junk cleanup repairs `preferredSource`, removes stale legacy `sourcePaths`, and verifies that no deleted legacy-root pointer remains before deletion.
- role-specific verdict vocabularies remain intentionally distinct: Louis uses `ACCEPT / ACCEPT_WITH_CAUTION / REVISE`; Caine uses `PASS / PASS WITH CAUTION / FAIL`; legacy archive routing uses `KEEP / CAUTION / RETIRE`.
- the official Thomson Reuters source title `2026 Report on the State of the US Legal Market` is preserved exactly rather than mechanically changing source-title punctuation.

## Design

Street Advisory uses exactly three local roles:

- **Learner (currently Street)** researches and learns about law-firm pricing, profitability, matter economics, realization, staffing leverage, scope, WIP/AR/collections, cost-to-serve, and related economic levers.
- **Louis** independently checks truth/evidence, law-firm pricing usefulness, source quality, logic, unsupported leaps, and major omissions. Louis reviews Street before normalization and never edits Street's original work in place.
- **Caine** is the manager/coach. Caine tracks error/drift patterns, performs final gates, runs periodic/deep calibration, and proposes measured reversible improvements rather than rewriting the system autonomously.

The controller owns routing, topic rotation, normalized records, arithmetic/finance checks, URL history, state transitions, retry policy, model-process safety, and persistence. The local 8B model is not required to reproduce brittle headers or report templates when meaning is unambiguous.

## Core invariants

1. **Truth/evidence first.** Material claims must be grounded in supplied evidence; uncertainty stays explicit.
2. **Mission fit is strict.** Durable learning must directly concern law-firm/legal-services pricing, profitability, matter economics, or a concrete economic lever.
3. **Source quality matters.** Weak material cannot support claims beyond what it actually establishes.
4. **Formatting is secondary.** Natural prose is allowed; the controller normalizes clear decisions and durable record fields mechanically afterward.
5. **Raw work is preserved.** Street/Louis/Caine raw outputs remain immutable; normalized records and briefs are sidecars.
6. **One inference at a time.** The controller coordinates a single local DeepSeek slot and normal controls terminate only owned work.
7. **Automated task isolation.** Current controller work never inherits human chat history or stale workspace task instructions.
8. **Long-lived child isolation.** Street-owned background processes must not inherit an extracted package/retest directory as their working directory.

## Knowledge organization

Street can reason in natural prose or short bullets. The controller preserves the raw memo and creates deterministic normalized records for the core information actually needed: question, evidence/source paths, finding, uncertainty, next action, review decisions, and specialized provenance when relevant.

Typical accepted bundle:

```text
street-analysis.raw.md          immutable model response
street-analysis.md              accepted compatibility/checkpoint copy
street-analysis.record.json     deterministic normalized knowledge record
street-analysis.brief.md        deterministic human-readable brief
```

Formatting cannot rescue bad work, and formatting alone cannot sink good work.

## Web and PDF learning

The controller rotates bounded law-firm economics questions, gathers source evidence, and supplies the exact assigned question to the model. Fresh web synthesis is source-pure: old Street knowledge and synthetic Street School examples are not injected as fresh evidence.

PDF learning preserves the original source, validates provenance, creates bounded page/section work, and routes the resulting Street work through independent review. The one-time legacy textbook migration machinery is not part of current learning work.

## Legacy archive cleanup

Old records remain quarantined until reviewed. Louis proposes `KEEP`, `CAUTION`, or `RETIRE`; Caine independently finalizes the gate. `RETIRE` is non-destructive: the preserved original remains on disk but is excluded from future retrieval.

KEEP/CAUTION requires a concrete legal-services economics bridge such as rates/fees, realization/write-downs, matter budget/scope/staffing, leverage, contribution/margin, direct labor cost/cost-to-serve, collections, WIP/AR, or cash conversion.

## Street School

Street School uses `lib\StreetSchool.ps1` plus `data\street-school.json`. It contains formulas/reference material, dated U.S. market benchmarks with source/caveat metadata, and exactly 160 synthetic practice cases. Synthetic cases are never promoted into the factual learning archive.

## Dashboard

All-agent workflows: **1** PDF loop, **2** web loop, **3** historical Street old cleanup (available only when Street is active), **4** regular web cadence, **5** managed PDFs then web, **6** one managed cycle, **7** prepare future PDFs, **P** learner School practice.

Individual roles: **S** current learner chat, **SW** one learner web report, **SL** learner-only web loop, **L** Louis chat, **LR** review latest learner report, **LO** historical Street old-record Louis loop, **C** Caine chat, **CQ** Quick Caine direct through Ollama, **CR** review latest learner/Louis chain, **CO** historical Street old-record Caine finalization.

Files/system: **B** PDF dropbox, **K** learning store, **H** URL history, **G** status, **T** comprehensive self-test, **F** runtime/model check, **D** diagnostics, **J** safe junk cleanup, **O** explicit broad Ollama recovery, **A** learner replacement preview/commit/rollback.

Human **S/L/C chat stays OpenClaw-backed and retains personality**. Automated loops/reviews/research synthesis use the isolated direct-controller transport.

## Live controls and retry safety

During owned direct-controller work, R/Z/Q aborts the exact active HTTP request/run ID rather than killing the Ollama server. A stall can reset the owned model runner before the one allowed infrastructure retry. There is no direct-to-OpenClaw fallback.

During Gateway-backed dashboard chat, R/Z/Q keeps the v18.1 safety rule: the exact owned Gateway session must be aborted before a retry is allowed. Normal controls do not broadly kill Ollama. **O** is the explicit broad Ollama recovery action and is unavailable while a Street Advisory workflow owns the runtime.

## Start here

1. Extract `Street-Advisory-Windows-v18.9-AUDITED.zip` into a new normal local folder; do not overwrite the previous package in place.
2. Extract the separate `Street-Advisory-v18.9-FOCUSED-RETEST.zip` beside it.
3. Run `RUN-STREET-v18.9-FOCUSED-RETEST.bat`. Require **FAIL=0**. It is deterministic/no-model and checks the transactional learner-replacement boundary, alternate-learner state routing, unresolved old-id rejection, FRESH-state behavior, historical Street-archive guard, atomic/hash rollback contracts, dashboard option A wiring, package integrity, and the retained natural-output/direct-Ollama policy. It does not alter official T certification.
4. If the focused retest passes, start the package and run **F** once. F should still show `Learner : Street | agentId=street | objective=law-firm-pricing-profitability`, and should also identify the `Law Firm Pricing & Profitability` objective pack.
5. Then run **T once**. Any deterministic or live FAIL is release-blocking. Preserve/send `%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\self-tests\LATEST.txt` if a failure occurs.
6. After T passes, run one short real learner -> Louis -> Caine workflow before leaving a loop unattended.
7. After T passes, option **A** may be used to **preview** a learner replacement. Do not commit a real replacement until you intentionally want to test it. v18.9 changes learner identity only; objective switching remains unsupported, and direct manual edits of the learner profile are still discouraged.

Do **not** wipe `%LOCALAPPDATA%\StreetAdvisoryAI` merely to install a new package version. Learning/history/archive state and the new learner identity profile are intentionally external to the ZIP.

## Certification policy

Package/static certification and native Windows runtime certification are separate. Windows PowerShell 5.1 + your actual OpenClaw Gateway + Ollama/DeepSeek result outranks a non-Windows static audit. A release is not called runtime-clean while an available native failure remains unexplained.

The full ZIP, manifest, self-test, runtime check, diagnostics, separate focused retest, and external audit report are the authoritative release surfaces.
