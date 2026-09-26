# Street Advisory F31 Portable Boot Hardening

F31 is a lifecycle-hardening release on top of F30's USB-authoritative portable architecture and OpenClaw schema compatibility repair. It does not intentionally change the Learner/Judge/Manager core.

## F31 operating contract

The USB is the source of truth for StreetAdvisoryData, OpenClawState, models, bundled runtimes, portable configuration, diagnostics needed for troubleshooting, and recovery metadata. Host resources may be used for computation and disposable operating-system work, but no host-local Street state is required for the next launch.

## Major F31 hardening

- Root selection is identity-first and ambiguity-safe. A bad explicit root fails; multiple candidate appliances fail; diagnostics are not written until identity is proven.
- U1 refresh preserves USB-authoritative Street/OpenClaw state instead of replacing portable-only learning from the host.
- U1 and U5 use durable promotion/repair journals so abrupt interruption is recoverable on a later run.
- U5 and U4 share a complete startup-control closure rather than attesting only the historically changed launcher files.
- PortableDiagnostics is a mutable appliance tree and is excluded from immutable U3 inventory.
- U2/K checks the actual `.portable-runtime\portable-launcher.lock.json` ownership file before synchronization.
- Launch-time OpenClaw changes are built in an isolated candidate, validated by bundled OpenClaw, then atomically committed under a recovery journal.
- Managed-context readiness is truthful: deferred/failed refresh writes READY=0 rather than pretending launcher synchronization succeeded.
- Startup validates authoritative state containment/non-reparse status and requires a free-space reserve before model work.
- One-click host cleanup refuses to terminate an unidentified Ollama/Gateway owner.
- Startup diagnostics are durable at `<USB>\Street Advisory\PortableDiagnostics\startup\LATEST.txt` and JSON alongside it.

The complete 19-stage lifecycle, failure modes, and guardrails are documented in `docs\PORTABLE-LIFECYCLE-F31.md`.
