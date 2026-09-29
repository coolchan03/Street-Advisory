# Street Advisory F48 Stage 3 Focused Audit

F48 changes the live OpenClaw filesystem boundary without changing Street knowledge/model ownership. The USB remains the between-session source of truth, while only `OpenClawState` is staged to an appliance-owned local Windows cache during a run.

## Stage 3 contract

- `StreetAdvisoryData`, knowledge, models, runtimes, diagnostics, and recovery remain USB-direct.
- Live OpenClaw state is staged to `%LOCALAPPDATA%\SA\<portableInstanceId>\oc-<sessionId>\OpenClawState` and is explicitly non-authoritative while Street is running.
- OpenClaw state is copied back only after Gateway/Ollama quiescence; every copied file is verified before the USB generation is promoted.
- A normal session cannot create `SAFE-TO-REMOVE` until the local OpenClaw cache has been deleted and verified absent.
- A failed startup before Gateway mutation discards a fresh pristine cache. A failure after OpenClaw may have mutated state preserves the owned cache for same-host recovery rather than copying a potentially live/inconsistent database to exFAT.
- Stage 2 portable Ollama ownership and the F47 learner provider-cooldown repair remain in force.

## Focused audit scope

The focused matrix covers cache ownership/containment, OpenClaw-only staging, path rebasing, interrupted commit recovery, same-host resume, cross-host supersession, quiescent sync-back, verified local deletion, recovery snapshot source selection, Gateway/session ownership, Stage 2 Ollama lifecycle, provider cooldown semantics, U5 disconnect recovery, SAFE-TO-REMOVE ordering, parser/package boundaries, release identity, manifest hashes, BAT encoding, JSON validity, ZIP path safety, and plain-text source-bundle coverage.

Pre-seal runtime/lifecycle gate: **221 / 221 PASS**.

Final sealed/fresh-ZIP gate: **236 cases required** (the 221 runtime/lifecycle cases plus 15 release/package-seal cases). The external F48 audit report records the final fresh-ZIP result and hashes.

The standalone Stage 3 verifier runs bundled OpenClaw `config validate` and `plugins list --json` against the local cache, round-trips a SHA-256 canary to the USB master, and cannot report PASS until the local cache is verified absent.

Native Windows/physical USB execution remains an operator certification boundary; the package audit cannot emulate the bundled Windows OpenClaw process or a physical USB controller from this Linux build environment.
