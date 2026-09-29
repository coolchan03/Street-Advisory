# F114 whole-program simplification / hardening addendum

F114 re-audits the complete v25.9 release candidate after F113 and keeps the architecture stable while removing avoidable implementation risk. The live production certification turn is no longer a fragile one-shot/raw-substring check: it uses a fresh session ID, exact assistant JSON text, explicit bounded timeouts, `thinking=off`, and one retry only for transient Gateway/model failures. This prevents prompt echo from qualifying a marker and preserves actionable diagnostics when a real agent turn fails. The audit found and corrected: ordinary local assignments to PowerShell automatic variables (`$input`/`$args`), temporary parent-process environment mutation during Ollama launch, unbracketed IPv6 loopback host/port formatting, single-read assumptions in bounded Ollama/OpenClaw HTTP probes, and single-read assumptions in bounded PDF/retirement-ledger file checks. `SourceValidation.ps1` now rejects a broader automatic-variable assignment set so those collisions fail the native source gate before runtime.

Street still executes only the pinned techjarves portable-environment script as its third-party portability foundation. TaishoVault/ollama-portable and AnCoSONG/portableclaw were reviewed as design references; no competing launcher/updater/runtime stack is added. Safety-critical identity, reparse, transaction, rollback, process-containment, cleanup, and final-safe-removal logic is intentionally retained rather than shortened for cosmetic simplicity.

---

# Street Advisory v25.9 Per-Run Work Sessions / Physical Quick-Cert Closure Audit

## Evidence that triggered v25.9

The physical v25.8 quick certification passed package/source integrity, native config hardening, the current Windows regression closure, short-path atomic I/O, web fallback, deterministic Street/Louis/Caine routing, and portable-root identity. Production startup then stopped at the control freshness probe because a hash mismatch escaped as a terminating native-error condition instead of selecting the U5/U4 repair path. Later independent stages exposed two shared-slot contamination failures: legacy `%USERPROFILE%\ST\T` residue and a fixed `%LOCALAPPDATA%\StreetAdvisoryAI\work\O` disposable OpenClaw slot.

## v25.9 corrections

1. **Freshness mismatch means repair required.** `Invoke-ExactProbe` now launches the handoff probe through bounded redirected files. A nonzero probe exit is returned as data, so the controller can execute U5 and U4 instead of aborting on PowerShell native stderr semantics.
2. **OpenClaw is per-run.** Current sessions live under `...\work\O\s-xxxxxxxx`, with the full GUID in `owner.json`. No single active `O` slot is reused between stages.
3. **TEMP/TMP is per-run.** Current host scratch lives under `...\work\T\t-xxxxxxxx`, with its own durable owner record. `%USERPROFILE%\ST\T` is legacy cleanup-only.
4. **Independent scavenging.** Current OpenClaw and TEMP leaves are removed only when the portable instance, host where applicable, PID, and process start time prove Street ownership and staleness. Empty interrupted leaves are removable; ambiguous non-empty ownerless content is preserved and ignored.
5. **Gateway validation follows the declared leaf.** `Get-StreetPortableSession` validates the runtime-declared `s-xxxxxxxx` root inside the application-owned OpenClaw session base rather than assuming one fixed `O` directory.
6. **Cleanliness tests understand stable parents.** The `O` and `T` parent directories may exist. Certification treats only provably owned session leaves as active residue.
7. **Legacy residue cannot poison current certification.** v25.3-v25.8 `%USERPROFILE%\ST\T`, `%USERPROFILE%\SA`, `%USERPROFILE%\SADV`, and older LocalAppData fixed-state residue remain recovery/cleanup inputs, not current runtime authority.

## Safety invariants retained

- `StreetAdvisoryData` on the USB is the durable intelligence authority.
- No OpenClaw cache/session tree is synchronized back to USB.
- Arbitrary user directories are never claimed or recursively deleted.
- Every recursive delete is path-contained and reparse-guarded.
- Ordinary quick-cert failures continue to independent stages; unresolved owned-process containment still quarantines process-sensitive work.
- Stage 99 must prove tracked child cleanup before certification completes.

## Remaining physical boundary

The build environment cannot execute the user's Windows PowerShell 5.1 + physical exFAT appliance + bundled Windows Ollama/OpenClaw runtime. Software/package verification therefore cannot replace the next physical v25.9 quick certification. A physical quick PASS remains required before the next overnight exam.

## F106 quick-cert extraction recovery closure

The physical v25.9 quick run exposed a bootstrap availability defect: `RUN-STREET-QUICK-CERTIFICATION.ps1` existed and could load its libraries, but stage 01 depended on `tools\VERIFY-STREET-RELEASE-PACKAGE.ps1` as a separate child before the package verifier could diagnose the extraction itself. A partial extraction of that single file therefore produced one generic missing-script failure and ten downstream skips even when the release ZIP still contained the correct verifier.

The quick controller now treats only this missing verifier as a narrowly recoverable bootstrap artifact. It reads the expected size and SHA-256 from the package manifest, then tries the exact sibling release ZIP and, if necessary, the included UTF-8 plain-text full-source bundle. Candidate bytes must match both manifest length and SHA-256 before atomic write, and the committed file is re-hashed afterward. An existing verifier is never replaced by this path: existing corruption remains visible to the ordinary verifier. After a recovery, stage 01 still executes the standard `VERIFY-STREET-RELEASE-PACKAGE.ps1`, so manifest/checksum parity, unexpected/missing payload detection, and PowerShell parsing remain mandatory before any later certification code executes.

Regression coverage was added to the existing purpose-based `tests/test_quick_certification.py`; no new one-file-per-repair test module was introduced.

## F111 proactive portability hardening

A final pre-acceptance audit identified four failure windows that were not yet expressed as explicit invariants. F111 closes them without adding another release-specific test file.

1. **SAFE-TO-REMOVE is now the final successful USB write.** Completion diagnostics are persisted first. While the launcher kernel mutex is still held, Street verifies and removes only its own lock metadata, then commits `PortableDiagnostics\SAFE-TO-REMOVE.txt` durably. The outer mutex release performs no portable-filesystem mutation. This removes the prior window where PASS diagnostics or lock cleanup could occur after the operator-visible safe-removal marker.
2. **Active media continuity uses a per-launch token.** `portableInstanceId` remains the durable appliance identity, but it is copyable. After launcher-lock acquisition, workers inherit the exact random controller token/PID. Every long-running media identity check additionally requires the same on-USB launcher lock token, so a stale clone or replaced tree with only the same instance ID cannot silently become the live session target.
3. **Host scratch admission is explicit.** Before creating disposable LocalAppData TEMP/OpenClaw state, Street requires a ready local Fixed/Removable volume, at least 1 GiB free, and bounded path depth; under 4 GiB emits a warning. This turns host C:-drive exhaustion/redirection into an early actionable failure rather than a late OpenClaw/Node error.
4. **USB readiness checks content, not only length.** The small-file latency probe now writes a non-zero deterministic 4 KiB pattern, reads and compares every byte, deletes it, and verifies disappearance. Same-length corruption or failed deletion therefore cannot be mislabeled as a healthy portable filesystem.
5. **Bootstrap source indirection fails before execution.** `portable-runtime.json`, `Application`, `Application\lib`, and the three pre-verification bootstrap libraries are rejected if missing, oversized where applicable, or reparse-backed before they are executed.

These controls do not claim to prevent physical device failure, forced unplugging, host security-policy blocks, or a power loss. They make those boundaries earlier, more explicit, and less likely to leave a false clean-shutdown signal.

## F111 quick-runtime closure correction

The physical F110 quick run confirmed the new 1800-second Stage 08 budget, then exposed a scope error before production startup: U4 compared `Application/RUN-STREET-QUICK-CERTIFICATION.ps1` on the USB against the newer package-side F110 harness and rejected the otherwise-current portable runtime. The quick harness is trusted host/package certification code; it is not executed by the USB production startup.

F111 therefore gives `Get-StreetPortableLaunchControlClosure` an explicit `-OperationalOnly` scope. Quick production freshness, U4, package-to-USB handoff, and post-start drift checks use that scope and exclude only the two package quick-certification wrapper files. Normal U5 and normal U4 retain the full software closure, so an actual repair still updates and verifies all portable application/control files. This prevents certification from invalidating itself when only its package-side harness evolves, without weakening production runtime provenance.
