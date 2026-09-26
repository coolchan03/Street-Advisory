# Street Advisory v25.2 RC1 F50 Stage 5 - Whole-Program Audit

Status: **SOFTWARE / WHOLE-PROGRAM PASS; PHYSICAL STAGE 5 A/B/A CERTIFICATION PENDING**

F50 adds the Stage 5 Computer A -> USB -> Computer B -> USB -> Computer A continuity transaction on top of the F36 immutable accepted-learning chain. The USB portable instance ID is authoritative; drive letters are evidence only. A real Computer B phase refuses the original Windows machine name unless the explicit same-host simulation switch is used.

## Whole-program audit evidence

- Full packaged pytest corpus: **1273 / 1273 PASS** after final release sealing.
- Standalone historical regression scripts: **10 / 10 PASS**.
- Stage 5 cross-host contract tests: **12 / 12 PASS**.
- Core payload closure before manifest files: **427 files**.
- PowerShell source files in the core tree at seal time: **138**.
- JSON files in the core tree at seal time: **24**, all required to parse during artifact QA.
- Python cache artifacts are excluded from the shipped package.
- The complete package source is reproduced as ordinary UTF-8 text in `Street-Advisory-F50-STAGE5-FULL-SOURCE.txt`; it is not Base64.

## Audit remediation

The initial F49 whole-program baseline exposed 19 inherited test failures that the earlier focused F49 audit did not execute. The F50 audit traced those failures instead of suppressing them. Genuine current-release issues were repaired (including cleanup evidence wording, v25.2 upgrade-rehearsal identity, current hardening-runner wiring, BAT formatting, and current certification metadata). Historical v20/v21 standalone guards were updated only where implementation moved behind newer shared boundaries such as `PortableOllamaLifecycle.ps1` and `PortableOpenClawPluginPortfolio.ps1`; their behavioral guarantees remain enforced. Historical compatibility documentation was restored to the core README.

## Stage 5 software proof

`lib/PortableCrossHostCertification.ps1` and `tools/TEST-STREET-STAGE5-CROSS-HOST.ps1` provide a durable A1/B/A2 transaction under `PortableDiagnostics\stage5`. Each evidence commit requires `SAFE-TO-REMOVE` plus private-port quiescence. The transaction binds to `portableInstanceId`, reuses the immutable accepted-learning continuity chain, fingerprints committed OpenClaw/plugin/integrity state, and never records API keys. The verifier is exported onto the USB so Computer B runs the same attested tool.

## Certification boundary

This Linux build environment cannot execute Windows PowerShell 5.1, the bundled Windows Ollama/OpenClaw binaries, the user's physical USB, or two distinct Windows computers. Therefore this audit certifies the shipped software structure, offline regression corpus, package closure, and Stage 5 state-machine logic. **It does not claim that a real Computer A -> Computer B -> Computer A hardware run has occurred.** That physical run remains the final operator certification for Stage 5.
