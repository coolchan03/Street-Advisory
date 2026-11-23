# Street Advisory v26.3-F151 — November 23, 2026

Product increment: v26.2-F150 → **v26.3-F151** (+0.1).
Compatibility data schema remains v25.9. All changes and diagnostics are on P:.
No knowledge capsules, historical reports, OpenClaw secrets, model weights, or C: files are rewritten.

## Why this update

November 22–23 eight-hour F150 exam: **88 PASS, 2 FAIL, 8 WARN, 1 SKIP** (99 total).

### P2-09S — Caine semantic acceptance
The manager accepted a wrong calculation, despite its role policy to check arithmetic.
The independent P2-09H controller safety gate correctly blocked arithmetic errors.

F151 changes the live semantic scenario to a realistic fee/margin subtraction, requiring Caine to recalculate the numbers without relying on Louis. It also invokes the same independent, deterministic manager hard-truth gate during P2-09S. If Caine initially approves the error, it receives one short corrective retry. A clean first answer PASSES; a corrected second answer WARNS (initial miss remains visible); no correction after two attempts FAILS. Any failure of the controller arithmetic gate itself FAILS. No misleading PASS is assigned to an incorrect first answer. The reusable Caine role guidance also explicitly directs independent arithmetic recomputation.

### P3-04 — deep calibration context overflow
Caine's deep calibration requested an estimated 12,304 tokens against a safe 12,288-token budget; 16 over the ceiling.

F151 reduces only model-facing excerpt sizes:
- Louis report 3700 → 2300 characters; evidence 4300 → 2600.
- Caine report 3500 → 2100; evidence 4200 → 2400.
- Routine Louis review 2400 → 1350; deep Louis audit 2400 → 1100.

All complete evidence, reports, reviews, source URLs, and provenance remain stored at their original P: paths. The host safety ceiling and reserve are not increased. A real model calibration retest is still required.

### Intermittent DeepSeek post-synthesis runtime check
The previous single /api/ps snapshot sometimes showed no resident model after an otherwise completed Ollama stream. An evicted model is not proof that the prior inference used the wrong model.

F151 copies the Ollama server-reported model name into the preserved completed response and adds a strict, separately tested completion-proof gate: matching model identity, done=true, nonzero prompt and generation counters, nonempty visible streamed text, positive requested context, and direct-Ollama transport. After a bounded recheck, a nonresident model with that durable witness is retained as a **WARN**, not misreported as a PASS. Wrong/missing model proof, an incomplete stream, or an actively resident model with inadequate context still FAILS. No model is reloaded just to validate completed inference.

### Verification
- `Application/tests/TEST-STREET-F151-REPAIRS.ps1`: 22 targeted regression checks covering actual wrong Manager approval, accepted/rejected Ollama stream proof cases, safe context packet caps, and exam controller gate.
- Exam stage P1-15 now replays those regression checks alongside F149 and F150 repairs.
- Broad Python tests, source gate, JSON health, seal, U3 full and U3 quick are required before launch.
- Remaining intermittent OpenClaw CLI retained-handle warnings and legitimately unproductive single cycles are not hidden or labeled fixed.

## Operators
- Code and notes: `P:\AI Projects\Street Advisory\Application`
- Repair ledger and supervisor: `P:\AI Projects\Street Advisory\PortableDiagnostics\repairs\v26.3-F151-20261123`
- Status shortcut: `CHECK-STREET-STATUS.bat`; safe stop: `STOP-STREET-ADVISORY.bat`
- Continuous web learning: `RUN-STREET-WEBONLY-LEARNING.bat`

The previous recovered run logs remain archived by SHA-256, and the original `Street Advisory.__staging_recovery` directory is still preserved.
