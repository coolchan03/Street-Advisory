# Street Advisory F66 - OpenClaw validation budget and downstream timeout audit

Physical F65 proved that the bundled OpenClaw `config validate` can exceed 120 seconds on the certified 16 GB integrated-GPU laptop after local Ollama cold-load. F63 had previously completed the same validation in roughly 100 seconds, demonstrating ordinary cold-start variance rather than a deterministic invalid configuration.

F66 keeps validation mandatory and fail-closed but raises the single release-level `OpenClawConfigValidationTimeoutSeconds` contract from 120 to 240 seconds. Portable startup still scales that value through the existing host timing classifier and remains hard-bounded. The policy worker parent deadline is the validator budget plus 60 seconds so normalization, result persistence, and atomic commit cannot be killed by the same deadline as the child validator.

The audit also found downstream independent timeout traps. Stage 3 used a 90-second inner OpenClaw probe and 120-second parent; Stage 4 passed a literal 120-second plugin/core config-validation timeout; focused validation capped the release setting at 180 seconds; and portable plugin quarantine defaulted to 120 seconds. F66 makes those mandatory validation surfaces consume the shared 240-second contract. Learner migration and runtime-policy mutation already consumed the shared value and remain unchanged.

Because gateway startup is the immediate downstream step and invokes the same bundled Node/OpenClaw runtime on the same resource-constrained host, F66 raises its NORMAL-class adaptive internal/parent base from 120/125 to 240/270 seconds. It remains bounded at 600/660 seconds and retains the existing three-attempt, health-check, optional-plugin quarantine, core-only fallback, and fail-closed ownership controls.

No validator is skipped, no invalid configuration is accepted after a timeout, no Gateway is launched before required runtime policy validation succeeds, and no timeout becomes unbounded.
