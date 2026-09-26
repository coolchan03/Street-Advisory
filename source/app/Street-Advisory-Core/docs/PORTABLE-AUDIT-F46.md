# Street Advisory F46 Portability-Closure Audit

Status: **PASS — portability-closure audit plus final full integration gate.**

## Observed F45 blocker

The real F45 Windows run reached the USB-local managed `searxng` project, then OpenClaw rejected its targeted package update on exFAT with `FsSafeError: file identity changed or could not be verified`. Local Ollama, USB-authoritative state, policy preparation, and the surrounding Street runtime were otherwise healthy.

## F46 availability contract

- Normal portable boot performs **no managed-plugin install/update/Doctor package mutation** on the live USB.
- Optional plugin failure is quarantined only in a validated per-launch OpenClaw config. The authoritative USB config and plugin machine-state registry are preserved.
- Gateway attempts are bounded to at most three: normal, identified-plugin session quarantine, then session-only core OpenClaw with all plugins disabled.
- Local AI is critical: Street must prove the required Ollama model can actually generate before `LOCAL AI READY`.
- Internet/plugin capability is optional: a bounded real web canary may mark `INTERNET RESEARCH` degraded without preventing the dashboard/local AI from opening.
- Critical host-bound config paths still fail closed; optional host-bound browser/plugin/extra-path/SecretRef dependencies are diagnosed as degraded.
- The active host context ceiling considers available RAM/commit headroom in addition to installed RAM.
- Live portable helpers prefer the exact certified bundled OpenClaw/Ollama paths rather than host `PATH` resolution.
- Windows session sleep inhibition is temporary and released in cleanup.
- Deprecated `agents.defaults.contextTokens` is removed; per-model context configuration is used.
- Full model-blob hash verification is available as an explicit deep-certification tool rather than slowing every boot.

## Boundaries that software cannot erase

Street can detect, degrade, retry, recover, or fail safely around most software errors, but it cannot make an electrically disconnected/failing USB writable, bypass AppLocker/WDAC/antivirus policy, guarantee external internet/provider availability, or prove physical Computer-A -> Computer-B -> Computer-A continuity inside this build environment. These remain explicit operator/target-host gates rather than hidden assumptions.

## Focused verification scope

Development used the focused portability-closure gate for fast iteration: OpenClaw config/plugin degradation, Gateway supervision/handoff, adaptive timing, historical-root relocation, available-memory admission, model inference/deep-verifier contracts, exact runtime binding, cleanup/safe-removal, PowerShell structural/parser guards, current package inventory, and human-readable source consistency. Before release handoff, F46 also passed one complete regression integration gate so unrelated established behavior was checked exactly once after the broader portability changes.

## Focused verification results

- Focused pytest cases: **219**
- Passed: **219**
- Failed: **0**
- Development focused gate: **219 / 219 PASS**
- Final full pytest integration gate: **1184 / 1184 PASS**
- Independent unittest lineage gate: **1100 / 1100 PASS**
- Whole historical regression suite rerun during development: **No**; one complete integration gate was run only at final release closure.

The public ZIP must pass archive hygiene and the final integration checks from a fresh extraction before handoff.
