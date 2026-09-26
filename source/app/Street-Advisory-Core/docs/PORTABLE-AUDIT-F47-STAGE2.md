# Street Advisory F47 Stage 2 Focused Audit

Status: FOCUSED AUDIT PASS - FINAL ARCHIVE VERIFICATION RECORDED EXTERNALLY

## Scope

F47 Stage 2 changes only two functional neighborhoods plus release sealing:

1. Portable Ollama ownership/lifecycle: exact bundled runtime, USB model store, private port 11435, conservative 16K generation proof, bounded cold load, owned process identity, unload/termination, and independent PID/port quiescence.
2. Learner search cooldown resilience: circuit-open skips are not counted as attempted failures; provider cooldown is distinct from infrastructure failure and source exhaustion; pending questions survive cooldown; Managed, Regular, and Solo loops wait for provider half-open rather than rotating on cooldown.
3. Release/package boundaries: revision consistency, package verification before USB writes, manifest/SHA closure, PowerShell structure, BAT line endings, plain-text source bundle, and clean-archive reproduction.

## Behavioral invariants

- Stage 2 PASS requires three consecutive real generation + cleanup cycles.
- A successful model response alone cannot produce Stage 2 PASS; the owned Ollama PID and port 11435 must be quiescent after every cycle.
- The Stage 2 resolver separates diagnostic stderr from the single stdout appliance path, so an invalid candidate on another drive cannot masquerade as a second resolved appliance.
- A model/start failure and a cleanup failure are reported separately; cleanup cannot erase the primary Stage 2 failure.
- Search-provider cooldown skips do not increment the attempted-request or infrastructure-failure counters.
- Provider cooldown does not retire the pending topic, advance the learner topic, or add the topic to source-limited history.
- Genuine source exhaustion still uses the existing fresh-URL history rule and remains a separate condition.
- No report or knowledge object is fabricated when evidence is unavailable.

## Focused release gate

The F47 release gate intentionally does not rerun the entire historical 1,000+ case suite. It covers Stage 2, search/cooldown, neighboring web reliability/source-history behavior, portable launcher/worker timing, U5/package-verifier closure, PowerShell structural guards, release metadata, and source-bundle integrity.

Expected final focused matrix: 232 cases across 24 selected regression files. The exact final sealed tree and the freshly extracted public ZIP are both rerun before delivery; those fresh execution results and artifact hashes are recorded in the external F47 audit report shipped alongside the ZIP.

## Native boundary

This build environment is Linux and cannot execute Windows PowerShell 5.1, the bundled Windows Ollama executable, or the physical USB model. The three-cycle Stage 2 operator test is therefore the native Windows/USB certification gate: `TEST-STREET-STAGE2-OLLAMA.bat` must report `STAGE2 PASS` on the user's appliance before Stage 2 is considered hardware-certified.
