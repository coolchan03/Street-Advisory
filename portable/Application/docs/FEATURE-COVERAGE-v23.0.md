# Street Advisory v23.0 feature coverage

| Area | v23.0 behavior | Verification / remaining boundary |
|---|---|---|
| Windows Python selection | Runtime-proven executable/argv probe; plain invocation first; `-3` only as a successfully probed fallback | v23.0 static guards + 27th native Evolution case; target Windows run still required |
| Governed-learning startup | Real scratch `learning_ledger.py` request/response preflight before managed cycle | Static/source regression here; native Windows focused test required |
| Deterministic launcher/config failure | Preserve state and stop immediately; no pointless 20-second retry loop | v23.0 regression guard |
| Managed-learning dependency | Python 3.10+ documented and checked as core dependency | README/self-test/source checks |
| Python discovery ownership | Central HostAdapter resolver; LearningLoop and upgrade rehearsal delegate | Regression guards |
| Focused release gate | Operator includes v22.8, v22.9 and v23.0 Python guards; Evolution requires 27 native cases | Supplied; native execution pending |
| Learner/Judge/Manager architecture | Preserved | Existing regression suites |
| Governed question bank | 1,080 built-ins preserved; reviewed extensions remain separate | Existing ledger/evolution suites |
| Resumable managed web work | Preserved journal/review resumption and fail-closed promotion | Existing work-journal suites |
| OpenClaw agent/dashboard handoff | Preserved machine-interface/browserUrl handling without logging bootstrap secret | Existing operator/chat suites |
| Context/model defaults | 32K standard, 50K extended/certified ceiling preserved | Existing adaptive-context suites |
| Portability / sync / Pi peer | Preserved | Existing synthetic suites; physical host/USB/Pi tests remain external |
| Release cleanliness | No `.pyc`, `__pycache__`, or development plan tree | Package guard + final inventory |
| Native Windows certification | GitHub/native scripts retained for Windows PowerShell 5.1 and PowerShell 7 | Not executable in this Linux environment |
