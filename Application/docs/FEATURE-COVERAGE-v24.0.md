# Street Advisory v24.0 Feature Coverage

| Area | v24.0 behavior | Offline guard | Target-machine validation |
|---|---|---|---|
| Judge ambiguity | One bounded completion; unresolved ambiguity -> REVISE, never approval | `test_v24_0_review_routing.py`; native Evolution source/cases | Run focused Evolution on Windows |
| Manager ambiguity | Unresolved ambiguity -> FAIL, never approval | `test_v24_0_review_routing.py`; native Evolution source/cases | Run focused Evolution on Windows |
| Governed Python transport | Runtime-proven interpreter + request/response preflight | retained v22.8/v23.0 regressions | Focused Operator + one managed cycle |
| Runtime diagnostics | Cached OpenClaw lookup; configured/requested/loaded context; trend summaries | `test_v24_0_runtime_diagnostics.py` | Run F/D on Windows |
| Diagnostic privacy | Private full + shareable redacted JSON/Markdown | `test_v24_0_runtime_diagnostics.py` | Inspect exported shareable report |
| Cleanup | Metadata retention; locked candidates continue; unsafe paths abort | `test_v24_0_cleanup.py` | Run J with representative locked legacy candidate |
| Structured finance | Deterministic CSV parsing/arithmetic/provenance | `test_v24_0_structured_finance.py` | Run SD with sanitized firm export |
| Executive advisory | Summary, snapshot, action plan, waterfall, evidence matrix, limits | `test_v24_0_advisory_reports.py` | Run ER and review client-facing output |
| Synthetic-data boundary | SA-P remains internal and cannot become market evidence | advisory/methodology tests | Review generated brief |
| Street methodology | Nine-stage controller-visible methodology | `test_v24_0_methodology.py` | Observe reviewed workflow |
| Client/outcome feedback | Report-ID ledger; feedback triggers Manager calibration; no direct promotion | `test_v24_0_methodology.py` | Record FB against an ER report |
| Continuous improvement | Feedback enters Manager/coaching governance, not self-approval | methodology + existing evolution tests | Observe next Manager review |
| EDGE-LITE | Isolated ARM64/Pi profile and launcher | `test_v24_0_edge_lite.py` | Physical Pi test required |
| Default Windows route | `deepseek` / `deepseek:latest` retained | runtime diagnostics + cumulative tests | F on target machine |
| Portable/sync trust | Existing scoped/hashed/no-deletion safety retained | cumulative v20-v23 suites | Physical USB/second host test |
