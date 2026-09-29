# Street Advisory v25.8 Disposable Workroot / Physical Failure Closure Audit

## Evidence that triggered v25.8

The physical v25.7 quick certification proved the controller lifecycle itself was healthy: package/config/current-Windows/truth/web/identity gates passed, long stages emitted heartbeats, failures continued to later independent stages, and Stage 99 verified that no tracked child process remained. The current portability lane then failed repeatedly because production startup, disposable OpenClaw proof, and Ollama/core boot all encountered the same non-empty unowned `%USERPROFILE%\SADV` parent.

The same run also showed Stage 08 spending several minutes in U5/U4 control repair/verification over a very large existing portable inventory before reaching production startup. That work was not Street-memory synchronization, but it was unnecessarily expensive on repeat quick certifications when the critical control layer was already current.

## v25.8 corrections

1. **Current disposable OpenClaw state moved to Street LocalAppData.** The work base is `%LOCALAPPDATA%\StreetAdvisoryAI\work`; the exact disposable session is `work\O`, with state `O\S` and environment `O\E`.
2. **No shared `SADV` ownership marker exists in the current design.** The disposable session owns itself with `O\owner.json` (schema 2). Owner metadata is written before child session content so an interrupted launch leaves provable Street ownership.
3. **Retired `SADV` is nonblocking.** v25.6/v25.7 residue is inspected only for identity-safe cleanup. Ambiguous non-empty unowned `SADV` is preserved and ignored by the current runtime rather than being claimed or allowed to block startup.
4. **Gateway/session validation follows the same LocalAppData contract.** `disposable-host-session` requires the exact LocalAppData `work\O\S` path and validates owner PID/start time, appliance identity, and ephemeral session ID.
5. **USB OpenClaw configuration is only a seed.** Managed workspace/agent working paths are rebased into the disposable session before containment validation. `StreetAdvisoryData` remains durable authority and no OpenClaw session/cache tree is synchronized back to USB.
6. **Quick certification no longer executes retired F103 whole-cache compatibility.** F103 remains in the full regression inventory, but normal v25.8 startup does not depend on that architecture and the quick physical gate focuses on current runtime behavior.
7. **Repeat quick certification avoids redundant control repair.** Stage 08 hashes the production-critical handoff closure first. A current USB skips redundant pre-start U5/U4; stale or first-upgrade media still receives safe U5/U4 repair/certification.
8. **Handoff attestation covers the current critical libraries.** Portable session, disposable OpenClaw, Ollama lifecycle, and release-profile controls are part of the package-to-USB critical hash closure.
9. **Legacy cleanup does not weaken safety.** Unknown/unowned directories are never claimed or recursively deleted merely because their name resembles an old Street path.
10. **Existing process-containment semantics remain.** Ordinary stage failure continues; timeout continues only after the exact child is proven stopped; unresolved containment quarantines later process-sensitive stages; final cleanup proves tracked children are gone.

## Software verification boundary

The Linux build environment does not provide Windows PowerShell 5.1/pwsh or the user's physical exFAT appliance. Therefore the final software regression/package seal can prove source/package consistency but cannot replace the next physical Windows quick certification. A v25.8 quick PASS is required before the next overnight exam.
