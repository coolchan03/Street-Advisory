# Requested-feature coverage: v22.9

This matrix distinguishes implemented code from runtime verification or stronger claims not established here.

| User request / audit recommendation | Delivered state | Verification boundary |
|---|---|---|
| Main dashboard work made/reviewed/needs-review counts | WORKLOAD shows completed Learner/Judge work and actual pending Judge/Manager tasks; Q BANK shows approved/pending question gates and peer leads | Actual counts require native run against current state; Manager debt is not inferred from report count |
| Talk to every agent in terminal or OpenClaw Web | AC selects Learner/Judge/Manager and Terminal/Web; OC opens general Control UI | Web handoff uses current OpenClaw CLI and browserUrl; actual browser/Gateway behavior requires Windows/runtime test |
| Direct-chat personality without automated-work persona overhead | Existing chat-mode identities retained; CONTROLLER WORK MODE remains personality-neutral | Model behavior still depends on installed workspace/config and must be observed live |
| Adaptive context | 32K standard / 50K extended retained; no new temperature/top_p defaults | Exact model memory/quality still requires real measurements |
| v22.7 Windows governed-learning launch regression | Resolved executable decides whether the `py -3` launcher switch is legal; pricing verb and minimal resume-state edge cases repaired | Four Python source guards; actual Windows Evolution stage still required |
| Default Learner/Student, Judge, Manager names | Retained neutral defaults; old routing IDs and customized names preserved | Existing native/runtime fixtures still need current environment validation |
| Learner/model replacement | Existing profile, namespace, qualification and rollback retained; provider Ollama | Real switching and rollback not executed here |
| Grow the bank only after both reviewers approve | New scoped extension, exact version/hash gates, revision/reset, pending/defer, disable/history, approved union | 43 Python governance/transport/merge tests; real proposal quality/PowerShell integration not executed here |
| Preserve built-in bank | All original 1,080 questions byte-identical; package objective never edited by agents | Byte comparison and regression |
| Real-world usefulness rather than raw counts | Practical purpose and evidence angles required for review; opt-in eight-domain synthetic assessment | Limited indicator scoring, not professional certification |
| Resume reviewer failures without repeated browsing | New per-work journal and original/revised artifacts; idempotent commit and source-pointer recovery | 26 Python journal tests; live failure/recovery needs user test |
| No acceptance on rejection or missing output | Bounded Learner correction, explicit Judge gates, mandatory Manager for peer findings | Filesystem/state tests plus source and native dispatch fixtures |
| Record question origin | New managed entries record selection/proposal identity; V displays it | Historical origin remains unknown; SL history not retroactively rebuilt |
| Pi to PC review and promotion | Verified explicit outbox notes become leads; selected bank question -> fresh local evidence -> Judge -> Manager -> linked local finding | Does not endorse entire raw note; real SSH, evidence and Pi recall untested |
| Own Windows USB sync | Existing export/private-runtime/relocation retained; governance-aware replica merge added | Device/process tests required; not distributed atomic sync |
| Source coverage and context telemetry | Exact matched text spans/hashes plus dense/non-ASCII heuristic and real metrics when available | Original remote extraction completeness and exact tokenizer counts not guaranteed |
| No skipped quality controls for performance | Source minimum, URL retirement, review cadence/output budgets unchanged | Model quality still requires real assessment |
| Efficient status/catalogs | Per-job web catalog; idempotent report append; write-if-changed knowledge views; V pending/origin/coverage | Existing state report array retained; not full database migration |
| Efficient, one human-facing log | Existing primary LATEST plus generated rollover archives; bounded retention under append lock | Archives are historical evidence, not additional live logs; tail reader may need reopening |
| Expendable file cleanup | Only generated log archive names pruned; required evidence, model weights, knowledge and recovery code preserved | No indiscriminate old-file deletion |
| Single normal launcher / clickable results | START-STREET-ADVISORY.bat retained; no second startup BAT; focused [O] opener | Actual UI behavior needs Windows |
| Focused testing rather than repeating all work | Default Operator + Evolution: operator/OpenClaw checks + retained Windows transport guard + 26 Evolution native cases + behavior suites, no live calls | Supplied, not executed natively here |
| Comprehensive exam opens Notepad then web learning | Retained fail-closed handoff with required new stage | Must complete actual native/live exam; cannot promise overnight success |
| Native Windows release gate | GitHub workflow for powershell/pwsh and Python transport supplied | Not run here; user repo integration needed |
| Arbitrary provider / full Pi controller / zero bugs / perfect memorization | Not claimed | Remaining explicit limitations, not hidden behind PASS |
