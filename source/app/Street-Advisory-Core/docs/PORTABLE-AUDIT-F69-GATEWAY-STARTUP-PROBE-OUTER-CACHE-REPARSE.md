# Street Advisory F69 Portable Audit - Gateway Startup Probe + Outer Cache Reparse Cleanup

## Physical Windows evidence

The F68 Windows/USB run passed package verification, U5, U4, host TEMP/TMP isolation, portable Ollama inference, managed-context refresh, and OpenClaw config validation. OpenClaw then logged that its HTTP server was listening after about 190 seconds while Street still timed out its `/healthz`-based controller at 240 seconds. Cleanup successfully copied a failed-session USB recovery snapshot for thousands of files, but the subsequent host-cache delete classified `O/plugin-skills/browser-automation` relative to the outer `SO` cache root and rejected the generated link.

## Remediation

1. Gateway readiness now uses a bounded proxy-free `HttpWebRequest` probe with OpenClaw's JSON probe contract. Startup admission uses `/startupz` and requires `ok=true,status=started`; liveness uses `/healthz` and requires `ok=true,status=live`. A generic catch-all HTTP 200 therefore cannot satisfy readiness.
2. The same startup probe is used by the internal gateway controller, its parent-timeout recovery check, and runtime handoff.
3. Generated OpenClaw surface classification now normalizes only one exact outer state leaf (`O` or legacy `OpenClawState`) before applying the `plugin-skills`/`npm`/`node_modules` allowlist. Arbitrary prefixes and arbitrary links remain denied.
4. Failed-session cleanup now reports USB snapshot failure separately from host-cache deletion failure after a verified USB snapshot.
5. Gateway diagnostic tails are read as UTF-8 so Windows logs preserve diagnostic text.

## Downstream audit

The generated-link normalization is consumed by failed-session recovery, normal `.ocn` sync-back exclusion, normal/abort/interrupted cache deletion, and abandoned-cache scavenging. The gateway probe contract is shared by controller readiness, parent timeout recovery, runtime handoff, and dashboard runtime status. F67 host TEMP/TMP cleanup and F68 dashboard first-menu timing remain unchanged.
