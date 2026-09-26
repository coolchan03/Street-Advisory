# Street Advisory F78 Live Portable Progress Correction Audit

## Root cause

F77 fixed the Stage 4 interactive mandatory-parameter hang and made unattended PowerShell children noninteractive. It also attempted to surface `10P-PORTABLE-INITIAL` inner activity by scraping `[PORTABLE-SUBTEST]` markers from redirected stdout. On Windows PowerShell, redirected child output may be buffered and may not be visible to the outer controller while the child is still running. The code therefore contained activity markers without providing reliable live activity.

## F78 correction

F78 adds a dedicated `-ProgressPath` contract to `TEST-STREET-PORTABLE-OVERNIGHT.ps1`. The child writes a small atomic JSON progress record with state, subtest name, detail, phase, timestamp, and PID. `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1` passes a per-stage progress path and reads it directly every heartbeat. Redirected stdout is retained only as a fallback diagnostic source.

Initial-phase progress is published before USB identity, free-space, critical-integrity, software-contract, and OpenClaw bridge checks, and the existing component stages update the same channel for U4, Ollama, Stage 3, Stage 4, recovery, cleanup, and cross-host evidence review.

## Verification boundary

The regression contract proves that the child has an independent atomic progress channel, that the parent passes and reads it, and that pre-child and component-stage activity are published. The build environment cannot reproduce the exact Windows PowerShell console/redirect buffering behavior; the design no longer depends on that behavior.
