# Street Advisory v22.9 implementation and audit

## Status and scope

Audit candidate built from the repaired v22.8 package, retaining v22.7 governed-learning/resumable-review components and adding v22.9 operator workload/OpenClaw chat integration. The original archive is not modified. This is not a certification of Windows, real OpenClaw/Ollama/Pi/USB operation, professional expertise, or absence of every defect.

The implementation keeps the existing discovery engines, canonical URL-once rule, three-host minimum, adaptive 32K/50K tiers, model output allowances, neutral default display names, role compatibility IDs, workflow/model locks, same-console launcher and independent review cadence. It does not switch the model or rewrite the user's learner/OpenClaw configuration when extracted. There is still one normal startup BAT.

### Verification performed

All packaged Python suites were executed against the completed source and the extracted delivery artifact. The completed source suite contains **33 Python regression scripts reporting 628 checks/tests** across unittest and explicit check-count suites. These include governance, journal, synthetic-evaluation, Windows-launcher, and v22.9 operator/chat guards; many are source assertions rather than live scenarios. Existing checks include many source assertions. Python compilation, shell syntax, Windows BAT byte formatting, JSON parsing, manifest and independent payload hashing, and post-test file immutability are separately checked.

The supplied **26-case native Evolution suite** is not executed in this Linux environment. It contains real PowerShell parsing and filesystem/process tests plus explicitly stubbed dispatch checks (no live model). A mock that throws prevents unexpected inference in that suite. The retained 28-case native audit is unchanged in purpose. Windows CI configuration is supplied, not run. No real user knowledge, model, Gateway, credentials or Pi is accessible here.

See `VERIFICATION-v22.9.json` for the final exact artifact counts and actual per-suite exit codes.

## Changes and findings

## v22.9 operator workload and safe OpenClaw chat

The main dashboard now computes a read-only workload snapshot. It reports completed Learner/Judge work, actual pending Judge review jobs, actual Manager gates/batches currently due, governed-question approvals/waiting gates, and peer leads. Manager waiting is intentionally **not** calculated as `reports - managerReviews`, because routine Manager work is periodic/batched and some Manager gates apply only to specific workflows.

`AC` chooses Learner/Judge/Manager and then Terminal or OpenClaw Web. Terminal uses the existing direct-chat path and workspace chat-mode personality. OpenClaw Web uses the installed OpenClaw CLI machine interface (`dashboard --json`) and opens the returned short-lived `browserUrl`; agent-specific links use the documented `/chat/<agentId>` route while preserving configured base path and bootstrap fragment. Street Advisory does not hard-code the default Gateway port or print/store the browser bootstrap URL in its operator log. `OC` opens the general OpenClaw dashboard. If the Gateway is not ready, the helper can use `--yes --json` to ask OpenClaw to start/install its own Gateway non-interactively.

Automated work remains marked `CONTROLLER WORK MODE`, which suppresses personality performance and spends tokens on research/review. No production temperature/top-p defaults were added, and adaptive context remains 32K standard / 50K extended.

## v22.9 focused repair after the first native Evolution run

The first Windows v22.7 Evolution run exposed a shared governed-learning transport failure: a command probe named `py` could resolve to a normal `python.exe`, while the adapter still added the Python-launcher-only `-3` switch. The resolved executable name, not the probe alias, now decides whether `-3` is used. The same run also exposed two independent edge cases: an ordinary question using the verb `price` was excluded by a too-narrow pricing-lever regex, and a resumable review fixture with a minimal state object reached direct property assignments before default state fields existed. Both are normalized without weakening mission checks or review gates. User-facing runtime history also maps compatibility IDs to Learner/Judge/Manager display names.

These repairs do not change the 1,080-question packaged bank, review cadence, adaptive context policy, source retirement, or model transport. The supplied native Evolution stage remains the required Windows proof for the actual `py`/`python.exe` resolution behavior.


### 1. Durable managed-web work and review resumption

**Files:** `tools/work_journal.py`, `lib/PendingWeb.ps1`, `lib/LearningLoop.ps1`, `RUN-STREET-UNATTENDED.ps1`.

The old managed web sequence could preserve and retire a successfully synthesized evidence set, fail at Judge transport, and later begin research again. New managed jobs reserve a scope-bound ID and stable result-pointer path before discovery. A successful saved pointer can be reused after interruption. Once copied, raw Learner report, evidence, source manifest and URL list are hash-protected before entering review.

The state machine records reserved, learner-complete, revision-needed, judge-complete, manager-complete, ready-to-commit and terminal outcomes. A resumed job verifies all tracked artifacts before doing more work. A single material Judge revision is allowed from the same evidence; the revised report is written to a distinct filename and only then activated by the journal. Original text is retained. A second rejection is not accepted and does not count as a completed report. Ambiguous or failed reviewer transport remains pending rather than authorizing an answer.

Accepted capsule creation precedes the indexed state commit. State entries use workId for idempotent counts; the readable knowledge heading and per-job catalog use the same ID. Optional next-question planning or index rendering cannot erase a committed report. Normal reports retain the established routine Judge/periodic Manager policy; peer-derived findings additionally require a local Manager review before promotion.

The journal stores relative internal artifact paths, and portable relocation does not rewrite its checksummed bytes. It reconciles an old pending file restored by no-deletion sync with a demonstrably later completed history; divergent work histories fail closed. Multi-machine sync is not a distributed atomic transaction.

**Limits:** new managed jobs only. The system does not silently reconstruct pre-v22.9 pending work from ambiguous old artifacts or add this state machine to the separate SL workflow. A damaged pending artifact blocks unsafe continuation; it is not discarded automatically. Some harmless orphan output can remain after interruption between generation and checkpointing. File and store checksums are corruption checks, not cryptographic protection from a privileged local attacker.

### 2. Governed curriculum extension

**Files:** `tools/learning_ledger.py`, `lib/LearningEvolution.ps1`, `lib/NativeStreetResearch.ps1`.

The packaged objective and all **1,080 original questions are byte-identical to v22.6**. Additions live under the active learner's learning/evolution directory. A read-only snapshot of approved extensions is combined with the original bank during selection. Mission and duplicate/novelty checks apply; the current question is recorded with origin, proposal ID, version and payload hash when applicable.

Learner proposes up to eight questions with practical purpose and evidence angles. Judge and then Manager decide independently on each exact candidate. Both approvals must match the version and content hash. A revision invalidates both approvals. Reject, revise, defer, ambiguous labels, missing model output, and timeout never mean approval. Raw reviewer text and rationale are retained. Disabling preserves history. Unknown roles cannot approve. No model-written code or commands are evaluated.

Natural short labeled prose is parsed conservatively instead of requiring JSON generation. Missing practical purpose is explicitly flagged rather than filled with a claim of usefulness. At most one requested revision and seven new proposals, or eight new proposals, occur in a daily automatic batch. Versions are capped at three automatic attempts. Pending review and peer work have six-hour eligibility intervals. Existing deep audits keep their 24/72-hour and six-hour failed-review cadence. Manual QB actions remain available with workflow ownership. SL and PL do not call new reviewers.

Per-store OS file locks release when the process exits; updates use same-directory atomic replacement and bounded JSON. Nonce-identified request/response files avoid cross-process array argument binding. Whole-store and per-proposal checksums reject stale or corrupted records. Local failures leave the immutable bank usable, not unreviewed additions enabled.

**Bounds:** 10,000 proposal records, 5,000 peer-note records, 32 MiB store, 20,000 characters per raw review, bounded history. Reaching a bound refuses growth instead of deleting approvals. This is not a claim that the model will routinely produce good proposals; reviewers can reject every proposal and normal research still works.

### 3. Peer notes as locally reviewed research leads

**Files:** `lib/LearningEvolution.ps1`, `lib/PendingWeb.ps1`, existing receipt/transport paths.

KS still collects only the explicit peer outbox. Import verifies receipt identity, scope, content digest, size and path safety. Remote approvals are data, not local trust. At most twenty unseen notes are imported per maintenance call. Locally eligible notes are processed one at a time, with time-based deferral.

The Learner can select a pre-existing bank question relevant to a note, but cannot submit arbitrary note-derived query text through this path. The controller publishes only the selected bank question externally. It obtains fresh local three-host evidence and requires independent local Judge plus Manager gates before the linked new finding enters an accepted capsule. Rejected or unsupported notes remain rejected/deferred. A local-chain receipt records the derived capsule, work ID, gates and source breadth.

**Crucial meaning:** a note marked promoted is linked to an accepted *new local finding*. It is not an endorsement of every original peer claim or an ingestion of raw peer text. This design favors confidentiality and evidence over automatic verbatim adoption. If no existing bank question matches, the note is deferred. It does not synthesize private-client questions into external queries. This narrow control is not a general-purpose data-loss prevention guarantee for every existing user-authored question.

**Limits:** real SSH, Pi apply/readback, and agent retrieval need actual device verification. Discovery may still be source-limited. Peer review does not reuse retired source URLs to force an answer. The intake scan is bounded; very large inboxes should be inspected rather than assumed fully processed in one maintenance call.

### 4. Own-portable curriculum merge

**File:** `lib/PortableSync.ps1`.

Governance files are excluded from blind raw synchronization. A dedicated merge requires the same learner/objective scope. Compatible own-replica histories can carry exact review evidence; unrelated authorities only contribute new unapproved proposals. Conflicting review decisions or versions are archived and disabled from active selection. Disabled proposals are not resurrected. Peer terminal outcomes prevent duplicate processing; conflicting terminal chains are preserved and cause explicit sync conflicts.

The merge performs atomic local updates under a store lock, not an all-or-nothing transaction across two hosts. Both copies must be idle. Credentials, model binaries and actor selections remain outside this merge. Internal authority IDs identify a cloned local lineage, not a signature against a hostile administrator.

### 5. Coverage, context and assurance

**Files:** `lib/EvidenceCoverage.ps1`, `lib/AdaptiveContext.ps1`, `lib/RoleRunner.ps1`, web/PDF and report-viewer call sites.

Web/PDF and Judge input construction now record preserved and selected text hashes, matched zero-based UTF-16 spans, omitted characters and unmapped output characters. CompletePreservedText is explicitly different from complete original remote content. Extracted or provider-truncated text cannot be recovered by the coverage helper. Routine reviews are labeled evidence spot-checks rather than all-claim verification.

Adaptive context retains the existing 32K/50K tiers, output allowances and safety headroom. Numeric/table-dense input uses a more conservative estimate; non-ASCII-heavy input uses a UTF-8 byte-based heuristic. Telemetry stores estimate method, scope, release and actual Ollama metrics when present. Unknown or older metrics remain unknown.

**Not delivered:** exact model-compatible tokenization or universal automatic re-splitting of every over-budget chapter. A conservative bound may refuse a packet that the model could fit. No token count, paragraph summary or coverage percentage proves comprehension, perfect memory or factual correctness.

### 6. Readable status, catalogs and log retention

**Files:** `lib/ReportStatus.ps1`, `lib/LogRetention.ps1`, `lib/RuntimeTelemetry.ps1`, `lib/RoleRunner.ps1`.

V retains read-only report opening, adding pending stages, proposal/peer counts, per-report origins and review-assurance/coverage locations. Older report origins are honestly unknown. New completed web jobs have individual catalog records. Existing knowledge views use write-if-changed behavior where patched; the entire application is not migrated to a database.

The human-facing log remains logs/LATEST.txt. The existing append mutex now also encloses rollover. Operator logs roll at 10 MiB, prompt telemetry at 4 MiB; generated archives retain up to thirty files/thirty days by default. Retention settings are bounded machine environment variables. Only matching generated archive filenames are pruned. Reports, source evidence, work journals, capsules and original PDFs are not cleanup targets. A failed Windows move is not bypassed by truncation. Open tail readers may need reopening after rollover. Archival is not encrypted storage or an automatic off-device backup.

### 7. Synthetic evidence-use assessment

**Files:** `tools/synthetic_pricing_exam.py`, `tools/TEST-STREET-EXPERTISE.ps1`, dashboard EV.

Eight task templates use randomized fictional numbers and clearly labeled fictional evidence. Topics include contribution, realization definitions, discounts without volume commitments, variance/causal limits, receivables versus write-offs, incomparable benchmarks, superseded/current page evidence, and untrusted peer commands. Only the prompt reaches the model, not expected answers. The result and answer key remain in an evaluation directory, never automatically in accepted knowledge or the question bank.

Automatic scoring checks limited numeric and concept indicators. It can have false positives and false negatives. It is not a professional expertise certificate or a controlled scientific benchmark of generalization. Templates are public and numbers vary; truly unseen private cases and independent human grading remain necessary for a stronger evaluation. A model transport failure preserves earlier answers and is reported separately.

### 8. Native release checks and overnight handoff

**Files:** `tools/TEST-STREET-EVOLUTION.ps1`, `tools/TEST-STREET-FOCUSED.ps1`, `.github/workflows/native-release-gate.yml`, overnight controller and handoff helper.

Focused default Operator + Evolution runs the new offline operator/OpenClaw checks, the retained Windows launcher regression, 26 offline Evolution native cases, and the governed-learning behavior suites. Required counts, nonzero exits and malformed evidence block success. The comprehensive exam gains required 04L-EVOLUTION-RESUME. It still saves and opens exam results, and only starts normal web learning after complete valid passing evidence. Passing a stubbed or offline stage does not stand in for live model testing.

The supplied Windows CI matrix targets Windows PowerShell and pwsh with Python, exercising native parsing/process transport plus the packaged Python regressions. It was not executed in this environment; repository integration and actual Windows runs remain required. There are no new remote credentials, Gateway installs or hosted provider dependencies.

## Faults caught during implementation

Real filesystem tests exposed and guarded wrong-version approvals, duplicate terminal outcome overwrites, malformed request error handling, non-atomic revision activation, and own-replica conflict/terminal recovery. Regression checks also caught an accidentally omitted adjacent PDF/helper section during extraction and a moved review-policy source assertion; both were repaired before packaging. Original PDF queue and manager-review-due helper definitions remain present once each.

The new code was checked for native argument-array hazards, missing exit evidence, path escape, symlink/reparse targets, malformed state, stale CAS updates, evidence hash mismatches, approval invalidation and unsafe inference from remote decisions. No independent subagent review or native PowerShell execution is claimed.

## Remaining boundaries / deliberately not claimed

- The full Linux/Pi controller is still not Windows-equivalent certified.
- The provider remains Ollama; no arbitrary hosted-provider conversion is added.
- Physical USB interruption, Windows antivirus/permissions, GPU memory behavior, installed OpenClaw schema, real sleep/resume and vendor updates still need runtime testing.
- The new pending journal does not retrospectively classify every old unreviewed file or retrofit SL's separate state flow.
- Whole-host synchronization is not a distributed transaction; conflicting states need resolution.
- Exact tokenization, universal chapter splitting, perfect retrieval/recall, and complete factual validation of every model claim are not implemented guarantees.
- Native release-gate code is supplied, not actual Windows release certification.
- Large existing self-test and runtime modules are retained to avoid an unrelated rewrite. The code is not claimed minimally sized or optimal in every section. Python store subprocesses and extra daily model turns add overhead in exchange for durable state and review.

## Improvement ideas after v22.9

1. **Make native Windows evidence the release gate.** Keep source tests, but require the default Operator + Evolution focused test on Windows PowerShell 5.1 before unattended use; the recurring real failures in this project have been Windows process/argument semantics.
2. **Trend held-out expertise rather than report count alone.** Store EV score history by release/model/context tier and watch for regressions in pricing arithmetic, evidence use, causal restraint, and uncertainty.
3. **Measure keep-warm economics.** Record cold-load time, prompt-eval time, generation time, and GPU residency across several cycles before changing keepalive/model settings. Avoid tuning sampling and runtime simultaneously.
4. **Modularize only the largest stable seams.** `RUN-STREET-SELF-TEST.ps1`, `RuntimeTelemetry.ps1`, and `LearningLoop.ps1` remain large. After a certified release, extract process execution, topology observation, and work-state transitions one seam at a time with native regression coverage rather than performing a broad rewrite.
5. **Add tokenizer-compatible counting when the exact tokenizer is available locally.** Keep current conservative 32K/50K estimation as fallback; exact counting would improve large-PDF packing without weakening the fail-closed limit.
6. **Add a dashboard action for pending work triage.** The new WORKLOAD/Q BANK rows expose debt; a future read-only drill-down could list the exact pending Judge/Manager jobs before invoking any model.
7. **Add optional human grading to EV.** Automatic scoring is useful but limited. A small rubric export would let a human rate usefulness and reasoning without promoting test answers into knowledge.
8. **Keep OpenClaw Web as an operator surface, not a controller dependency.** `AC`/`OC` should remain convenience entry points; unattended learning should not depend on a browser session or administrator UI availability.

## Rollout and rollback

Back up shared Street/OpenClaw state before first use. Extract separately, run the focused Evolution check, then observe a managed web cycle and QB statuses. Keep the previous ZIP and its data backup. Do not resume an older-release overnight checkpoint.

The feature switch STREET_ADVISORY_GOVERNED_LEARNING=off disables optional automatic proposals and peer lead processing without deleting the new stores or affecting ordinary bank-based research. QB remains an explicit operator action. Rolling back the entire program against partially completed new jobs requires stopping cleanly and retaining/restoring the matched data backup; an older version cannot be expected to interpret the new journal.
