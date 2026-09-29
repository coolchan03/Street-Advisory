# Street Advisory F70 - Portable Ollama API Readiness + Downstream Audit

## Physical evidence that triggered F70

The real F69 Windows/USB run completed failed-session OpenClaw recovery successfully: the local OpenClaw cache was preserved on the USB, the host-local cache was deleted, and the Street-owned TEMP/TMP sandbox was deleted and verified absent. The terminal startup error was `STREET_PORTABLE_OLLAMA_NOT_READY: The operation has timed out.` from `PortableOllamaLifecycle.ps1`.

F69 still treated `/api/tags` as the only readiness predicate for the owned private Ollama process, with a 45-second NORMAL-host base budget during normal portable startup. The same lifecycle helper was also called with separate 90/120-second literals in Stage 2 and Stage 4, and runtime handoff later depended on another short `/api/tags` probe.

## F70 remediation

F70 separates portable Ollama startup into three independent proofs:

1. **Owned server/API liveness** - the exact Street-owned PID/start identity must remain valid and a proxy-free bounded `GET /api/version` request must succeed.
2. **Required model-store identity** - the USB-authoritative `OllamaModels` store must contain the required `deepseek:latest` manifest/tag. This is already part of U4 and is rechecked by the shared lifecycle helper.
3. **Actual model usability** - the existing 600-second real `/api/generate` proof remains authoritative. The model must generate non-empty text at the admitted context size.

`/api/tags` remains useful diagnostic evidence. F70 gives it a bounded grace period after `/api/version` succeeds, but a slow model-list enumeration cannot by itself veto an owned live server when the exact USB model store has already proved the tag and the mandatory generation proof follows immediately.

The normal portable startup, Stage 2 lifecycle proof, Stage 4 core boot proof, and post-gateway runtime handoff now share this contract. Runtime handoff no longer has a hidden three-second `/api/tags` cliff after a successful cold-load proof.

The private-port ownership boundary is also independent of `/api/tags`: Street refuses to start private Ollama if any listener already owns the configured private port. It never adopts an unknown existing service.

## Bounds and fail-closed behavior

- NORMAL-host API readiness budget: 180 seconds.
- Adaptive API readiness ceiling: 360 seconds.
- Individual proxy-free API probe: 3 seconds.
- `/api/tags` diagnostic grace after API readiness: 30 seconds.
- Real 16K/host-admitted generation proof: unchanged 600-second hard ceiling.
- PID/start-time identity, exact `portableInstanceId`, USB media rechecks, private-port ownership, cleanup quiescence, and fail-closed behavior remain unchanged.
- A missing required USB model tag fails immediately.
- A dead/reused Ollama process fails immediately.
- If `/api/version` never becomes ready inside the bounded readiness budget, startup fails.
- No timeout is converted into a PASS.

## Downstream audit

F70 audits the callers after the initial startup gate:

- Stage 2 uses the same shared readiness profile before each of its three real generation/cleanup cycles.
- Stage 4 uses the same readiness profile before the core-only OpenClaw proof.
- Runtime handoff proves Ollama API liveness plus the USB model-store tag and OpenClaw `/startupz`; it no longer depends solely on a tiny `/api/tags` request.
- The dashboard portable overview continues to use `/api/ps` rather than a redundant tags health query.
- Stage 5/6/final portable certification retain their existing runtime-quiescence and Stage 2/4 delegation boundaries.
- F67-F69 host TEMP/cache cleanup logic is unchanged.

## Software verification boundary

This package is software-audited offline. The actual Windows/USB run remains authoritative for the bundled Ollama executable, host USB controller, Windows file locking, and physical removable-media behavior.
