# Street Advisory v25.3 Quick Failure-Closure Audit

## Purpose

This audit exists to answer one narrow question before another overnight exam: do the concrete failures observed in the September 20-21 physical Windows/exFAT run, plus the new v25.3 portability architecture, have a short executable gate that can fail early and leave focused evidence?

The quick certification is `RUN-STREET-v25.3-QUICK-CERTIFICATION.bat` at the package root (forwarding to the core launcher). It defaults to a 45-minute wall-clock budget and is not a substitute for the 8-hour Super Comprehensive certification. A failed quick certification means the overnight exam should not be started yet.

## Physical-run failures mapped to v25.3 closure

| Prior failure | v25.3 change | Quick-cert gate |
| --- | --- | --- |
| Portable Stage 4 saw an Ollama process alive while `/api/version` never became ready | Bundled portable Ollama keeps one Street-owned private port and gets one identity-safe clean restart before final failure | `10-OLLAMA-RECOVERY-CORE-BOOT` plus `08-PRODUCTION-PORTABLE-STARTUP` |
| Repeated OpenClaw chat probes hit the host-global `127.0.0.1:18789` / user `.openclaw` config instead of the portable private Gateway | Both/Portable certification now proves Street, Louis, and Caine through the actual private portable Gateway/session | `08-PRODUCTION-PORTABLE-STARTUP` |
| Thousands of OpenClaw cache/state files were copied to a local cache and later copied back | Normal v25.3 startup seeds only the small portable `openclaw.json`; OpenClaw session/SQLite/cache state is disposable. `StreetAdvisoryData` remains the durable intelligence authority | `09-DISPOSABLE-OPENCLAW-BRIDGE`, `11-PORTABLE-CLEANLINESS-CHECKPOINT`, v25.3 architecture regressions |
| USB `OpenClawPortable/data/temp` and host `SO` residue remained after repeated checkpoints | Legacy residue is cleanup-only migration baggage; the current session root is short `%USERPROFILE%\SA\O` and is deleted after quiescence | `11-PORTABLE-CLEANLINESS-CHECKPOINT` and cleanup regressions |
| Upgrade rehearsal produced a 303-character Windows path | Upgrade/recovery rehearsal uses `%USERPROFILE%\SX\x-*`; identities are stored in metadata rather than nested directory names | `04-SHORT-PATH-ATOMIC-WRITE` and `test_upgrade_rehearsal.py` |
| F103 plugin-index regression failed under the real Windows Python runner | The exact F103 regression is included in the short Windows regression closure so Windows-specific transport/path defects are caught before overnight | `03-WINDOWS-REGRESSION-CLOSURE` |
| Native hardening saw an absent agent collection and then a cascading null `LiteralPath` | Native test fixture now provides explicit Street/Louis/Caine agent entries and validation remains fail-closed | `02-NATIVE-CONFIG-HARDENING` |
| Firecrawl keyless `429` made `web_fetch` noisy/unavailable | Search and page reading are independent; page reading tries Jina, then bounded direct HTTPS, then OpenClaw/Firecrawl as the last fallback | `05-WEB-FALLBACK-CANARY` deliberately simulates a Firecrawl failure |
| Louis returned semantically correct `Accepted` / `Revised`, but the deterministic parser returned UNKNOWN | Decision normalization accepts the harmless grammatical forms while keeping exact semantic ACCEPT/REVISE gates | `06-DETERMINISTIC-TRUTH-AND-ROUTING` |
| Some Street/Louis/Caine outputs made unsupported claims | Deterministic truth/evidence gates remain fail-closed; the change is parser robustness, not weakening validation | `06-DETERMINISTIC-TRUTH-AND-ROUTING` and production startup agent probes |

## New v25.3 architecture risks audited

1. **Disposable Gateway handoff mode.** The shared portable-session validator originally knew only the old USB/direct and cache modes. During this audit it was found that `openClawMode='disposable-host-session'` would have fallen into the legacy cache validator and rejected `%USERPROFILE%\SA\O\S`. The validator now has an explicit disposable-session branch that checks the short-root contract, exact environment root, USB instance ID, owner PID/start ticks, owner marker, and ephemeral session ID. Unknown modes fail closed.
2. **Old full-copy regression.** The normal v25.3 startup is explicitly tested not to invoke `Start-StreetPortableHybridStateSession`, `Copy-StreetPortableOpenClawCacheTree`, or the legacy local OpenClaw-session copier. Legacy code remains only for bounded migration/recovery of older appliances.
3. **Test architecture drift.** Stage 3, Stage 4, and the portable overnight checkpoint still described the old USB-direct/cache design during the first v25.3 pass. They were migrated so certification now evaluates the same disposable-session architecture production actually uses.
4. **Cleanup ordering.** Disposable-session removal is attempted whenever runtime quiescence is proven even if an unrelated cleanup warning occurred. If process quiescence cannot be proven, deletion remains fail-closed.
5. **PowerShell 5.1 compatibility.** The quick child launcher avoids newer `.ArgumentList.Add` APIs and uses Street's native argument quoting. New helper variables were renamed to avoid PowerShell's case-insensitive automatic variables such as `$HOME`, `$Host`, and `$PROFILE`.
6. **Direct HTTP cancellation.** Bounded direct page reads use an asynchronous read with a cancellation token rather than a potentially unbounded synchronous stream read.

## Quick certification sequence

1. Package/source integrity and PowerShell source gate.
2. Native config/policy hardening that reproduces last night's agent-shape/null-path area.
3. Focused Windows Python regressions: F103, cleanup, exFAT-cache compatibility, F105, upgrade rehearsal, and v25.3 tests.
4. Short-path durable atomic write/read/delete proof.
5. Public-web fallback canary with private-address rejection and a deliberately failed OpenClaw/Firecrawl fallback.
6. Deterministic Street/Louis/Caine truth and routing checks without expensive live model turns.
7. Exact portable appliance identity resolution.
8. Real production portable startup certification, including private Ollama/OpenClaw and all three agent markers.
9. Disposable OpenClaw bridge/state lifecycle proof.
10. Portable Ollama 16K generation and one-restart recovery/core-only OpenClaw proof.
11. Final portable host/USB cleanliness checkpoint.

Each child is supervised, has bounded stdout/stderr evidence, and inherits the controller's default 45-minute total wall-clock budget. A timeout attempts identity-safe owned-process termination and fails the quick gate rather than silently proceeding as a pass.

## Offline audit evidence

The v25.3 architecture/failure-closure regression subset was re-run after the Gateway-session validator fix and passed. The final release seal additionally requires the complete historical regression inventory, manifest/checksum closure, human-readable source inventory, warnings-as-errors pass, and a fresh-extraction rerun of the finished ZIP.

## Boundary that remains physical

This environment cannot execute Windows PowerShell 5.1 with the user's physical exFAT appliance, bundled Windows Ollama binary, or Windows OpenClaw Gateway. Therefore this audit does not claim that the new quick certification has physically passed. The quick certification is intentionally the next real-machine gate. Only after it passes should the 8-hour Super Comprehensive exam be run again.
