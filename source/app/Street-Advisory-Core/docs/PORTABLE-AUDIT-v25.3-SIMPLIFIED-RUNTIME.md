# Street Advisory v25.3 - Simplified Portable Runtime Audit

## Release goal

v25.3 removes the normal-run requirement to synchronize OpenClaw's entire mutable state/cache tree between exFAT USB storage and a host-local NTFS cache. Street's own governed durable state (`StreetAdvisoryData`) is the portable memory authority. OpenClaw is a bundled execution engine whose per-run mutable session is disposable.

## Durable vs disposable state

- Durable: Street knowledge, learner/Judge/Manager governance state, source history, approvals, profiles, settings, portable identity, and model/runtime assets on USB.
- Disposable: OpenClaw SQLite/session/cache/worktree/temp data created for one Windows launch.
- Seeded into disposable OpenClaw state: only the portable OpenClaw configuration required to start the bundled runtime.
- Commit-back: none for the OpenClaw session tree. Durable learning must flow through Street's governed persistence APIs instead.

## Short-path contract

- `%USERPROFILE%\SA\O`: disposable OpenClaw session.
- `%USERPROFILE%\ST\T`: Street-owned host temporary sandbox.
- `%USERPROFILE%\SX\x-*`: bounded upgrade/recovery rehearsal root.
- Long IDs are stored inside owner/session JSON instead of directory names.

## Ollama lifecycle

Street continues to execute the bundled portable Ollama binary and USB model store on a private port. If the owned process is alive but the API does not become ready, v25.3 permits one identity-safe clean restart after process/quiescence verification and portable identity re-proof.

## Research provider portfolio

Search and page reading are independent capabilities. Search may use the existing parallel/search portfolio including Exa when available. Page reading is ordered: Jina Reader, bounded direct HTTP, OpenClaw web fetch last. Firecrawl is therefore a fallback rather than a single point of failure. This design was informed by Agent-Reach's capability-layer model; Street does not globally install Agent-Reach on destination hosts.

## Legacy compatibility

Older F-series cache/recovery helpers remain available only to migrate or recover an interrupted older appliance. Normal v25.3 startup must not enter the old full OpenClaw copy/sync path. The appliance compatibility revision `AUTO-REMEDIATED-F83-PORTABLE` remains intentionally stable so existing USB identity receipts can be upgraded rather than discarded.

## Certification boundary

Linux/package regression tests can validate source integrity, contracts, migration behavior, and package sealing. Final certification still requires the physical Windows + exFAT USB environment to prove the bundled Ollama/OpenClaw runtime under real Windows process, filesystem, and driver behavior.
