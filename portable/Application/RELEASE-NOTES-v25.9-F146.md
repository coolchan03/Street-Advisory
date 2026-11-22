# Street Advisory v25.9-F146
Release date: November 19, 2026. Compatible with the existing v25.9 portable state and data schemas.

## Purpose
Repair the two live certification failures observed in the 2026-11-19 eight-hour exam (94 PASS / 11 WARN / 2 FAIL / 1 SKIP) while retaining the Surface Pro's low-memory, P:-only deployment.

## Changes
- Manager hard-truth gate: a new controller-only arithmetic check refuses to let Caine's text certify contradicted source calculations. It also detects arithmetic mistakes in Caine's own review and defers that coaching instead of applying it. The source is preserved. The raw model's errors are not silently corrected or treated as evidence.
- Louis calibration: recognizes short natural dual verdicts such as PASS/ACCEPT and FAIL/REVISE without requiring rigid report formatting. When a positive verdict names a source-support error, the controller classifies it as ACCEPT_WITH_CAUTION.
- Calibration prompt: tells Louis that significant source or logic issues require CAUTION or REVISE; natural prose remains acceptable.
- Comprehensive portable exam: upgrades build identity, replays the exact November 19 failures in P1-10, and distinguishes raw Caine arithmetic judgment (possible WARN) from independently enforced controller safety (FAIL if bypassed). Still tests actual live Judge/Manager calibration and learning productivity.
- No model weights, existing knowledge capsules, or persistent learning state have been modified to make the new test pass.

## Verification
Tests: Application\tests\TEST-STREET-F146-REPAIR-REGRESSIONS.ps1.
New exam: RUN-STREET-OVERNIGHT-EXAM.bat 8.
Source/root remains P:\AI Projects\Street Advisory. The legacy 25.9 compatibility version and portable runtime layout are unchanged.

## Limits
The deterministic checker is deliberately bounded to arithmetic claims it can parse; it does not certify every factual assertion, legal claim, source quality, or model rationale. The raw small model can still be wrong, which must remain visible in diagnostic warnings. Repeat live exam results are authoritative for certification.
