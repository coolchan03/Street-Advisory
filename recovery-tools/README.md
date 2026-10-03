# Street Advisory recovery tools

This directory contains code-only disaster-recovery helpers created after the October 2, 2026 flash-drive loss. It intentionally excludes models, runtimes, credentials, OpenClaw private state, learned knowledge, caches, logs, and backups.

## Recovered source baseline

- GitHub main remains the clean v25.9 baseline.
- Recovery work belongs on `recovery/post-drive-loss-20261002`.
- Reconstructed portable Application source is stored under `portable/`.
- OpenClaw recovery target: 2026.9.2.
- Required Ollama model tag: `deepseek:latest` with the Street 50,000-token policy.
- Required agents: `street`, `louis`, `caine`.

## SearXNG reproducibility

The recovered appliance uses SearXNG commit `374939b888c8644b408b793fe42d584454631cec` on localhost port 18888.

Windows required one upstream compatibility adjustment in `searx/valkeydb.py`: importing Unix-only `pwd` must fail safely on Windows, and the Valkey error logger must avoid `os.getuid()` when unavailable. The recovered SearXNG Python environment also contains `tzdata` 2026.4.

`Prepare-SearXNG-Windows-Compat.ps1` reapplies and verifies that narrow compatibility patch against a source tree and verifies the `tzdata` dependency. It does not contain API keys or a bundled SearXNG runtime.

## Recovery center

`RESTORE-STREET-ADVISORY.bat` launches `Street-Advisory-Recovery.ps1`. The BAT resolves the standard workspace when launched either from the recovery root or from `github\recovery-tools`, uses that workspace for logs/open-folder actions, and passes it explicitly as `-RecoveryRoot`. The engine also accepts `-RecoveryRoot` directly and, when omitted, searches its own directory plus two parent levels for the standard workspace markers (`rebuilt-portable\Application` and `github`). This prevents the Git-backed helper copy from accidentally treating `recovery-tools` as the workspace root. It validates the staged C: appliance first, rejects C: as a deployment target, explicitly blocks the known unsafe D: SanDisk volume even if Windows later reports it healthy, requires a clearly removable USB-backed target, rejects unhealthy/not-ready volumes and FAT32, requires enough free space, and deploys with one controlled copy while retaining any prior recognized Street folder. Its Git snapshot action now stays on the existing recovery branch, fast-forward pulls that branch, stages both `portable/` and `recovery-tools/`, and uses a normal push; it no longer resets the recovery branch from `main` or force-pushes it.

`Build-Clean-OpenClaw-State.ps1` rebuilds a clean Street/Louis/Caine OpenClaw seed from the recovered Application source. It accepts `-RecoveryRoot` explicitly and, when omitted, searches its own directory plus two parent levels for a recovery workspace containing `rebuilt-portable\Application`. This lets the same script work both from the recovery root and from `github\recovery-tools` inside the standard reconstructed workspace without depending on one user-specific absolute path. For OpenClaw 2026.9.2 it emits the current keyed `agents.entries` fleet with `agents.ownership="explicit"` instead of relying on the retired `agents.list` migration. It also explicitly sets canonical `memory.search.enabled=false`: Street's historical local-only setup intentionally disabled OpenClaw semantic embedding search, and leaving the setting absent would now default to enabled OpenAI embeddings.

The clean seed also explicitly enables the three bundled plugins required by the recovered portable certification contract: `browser`, `web-readability`, and `memory-wiki`. These exact three appear in the preserved pre-v25.9 runtime-policy config and in `Exams/Support/CHECK-OPENCLAW-PLUGINS.ps1`. Optional Exa/Brave/Tavily/Firecrawl plugins remain credential/readiness dependent and are not part of the clean required seed. The builder also reconstructs the managed Street/Louis/Caine workspace context from the recovered Application itself: packaged guides, role skills, and canonical managed `AGENTS.md`/`IDENTITY.md` blocks. This avoids depending on an already-populated dead-drive OpenClaw workspace. Lightweight staged-appliance validation now requires those managed workspace files in addition to `verifiedOpenClawBackup=true`, a declared OpenClaw backup root, and at least one OpenClaw backup archive before a reconstructed appliance is considered ready.

Large replaceable runtime/model assets must be reacquired or restored separately before final portable sealing. Do not place those binaries in Git.