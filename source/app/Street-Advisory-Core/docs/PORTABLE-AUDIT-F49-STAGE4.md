# Street Advisory F49 Stage 4 Focused Audit

Status: PASS (offline focused software/package audit). Native Windows/physical USB certification remains operator-run.

## Scope

F49 adds a controlled optional OpenClaw plugin portfolio and Stage 4 essentials-only portability proof while preserving F48 Stage 3 local OpenClaw caching, F47 Stage 2 Ollama ownership/search cooldown behavior, and the F46 portability-closure safety model.

## New contracts

- Normal startup never installs or updates OpenClaw plugins.
- One-time plugin setup mutates only the Stage 3 local OpenClaw cache, commits verified state to USB, and verifies local-cache deletion.
- Browser, Web Readability, Memory Wiki, Exa, and Firecrawl are optional/degradable capabilities.
- Exa/Firecrawl external packages are installed pinned and runtime-inspected; one plugin failure does not invalidate successful optional plugins.
- Street's provider portfolio always retains Parallel Free + DuckDuckGo; verified Firecrawl may add `firecrawl-free`, and keyed providers join only when credentials are configured.
- Stage 4 proves bundled Ollama + DeepSeek + OpenClaw core + Street agent through the private Gateway with plugins disabled.
- Stage 4 PASS requires owned service shutdown, port quiescence, OpenClaw sync-back, and verified local-cache deletion.

## Physical certification boundary

The offline Linux build environment cannot execute Windows PowerShell 5.1, the bundled Windows Ollama/OpenClaw binaries, or the physical USB. `TEST-STREET-STAGE4-CORE-BOOT.bat` and `SETUP-STREET-OPENCLAW-PLUGINS.bat` provide the native Windows proof surfaces.

## Final focused audit results

- Sealed source-tree focused matrix: 217 / 217 PASS.
- The same matrix is required again from a fresh extraction of the public ZIP.
- Manifest/SHA, full-source coverage, JSON/BAT/PowerShell structure, ZIP path safety, duplicate-path, symlink, and cache-debris checks are release gates.
