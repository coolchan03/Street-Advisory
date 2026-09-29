# Street Advisory F41 Portable Audit

## Why F41 exists

The real F40 Windows run reached `openclaw-gateway` after all earlier portable gates passed, but the Gateway did not become healthy inside the fixed 120-second controller / 125-second parent window. The same run measured the USB small-file probe at 65,170 ms. F41 treats that evidence as a portable-media performance boundary rather than assuming every compatible USB device has the same startup timing.

## Root-cause hardening

F41 addresses two interacting risks:

1. **Fixed deadlines on variable removable-media performance.** I/O-heavy phases now derive bounded deadlines from one measured timing class. F40 base deadlines remain the minimum; scaling is capped at x5 and every phase also has an explicit absolute maximum.
2. **Watchdog I/O amplification.** F40 could reread the USB identity manifest every ~200 ms while a child worker ran. F41 throttles full USB identity checks and worker progress-file reads from 5 seconds on normal media up to 25 seconds on EXTREME media. Local process waits and loopback health checks remain active without touching the USB.

## Timing tiers

The host-readiness probe reports an eight-cycle-equivalent small-file score:

- NORMAL: <= 1,000 ms, x1.0
- DEGRADED: <= 5,000 ms, x1.5
- SLOW: <= 15,000 ms, x2.0
- VERY_SLOW: <= 30,000 ms, x3.0
- SEVERE: <= 60,000 ms, x4.0
- EXTREME: > 60,000 ms, x5.0

The scale never shortens a proven deadline. Examples at EXTREME: Ollama readiness 225 s, context parent 100 s, policy validator 600 s, worktree query 150 s, Gateway controller 600 s / parent 625 s, dashboard first-menu 150 s. Every value remains bounded.

## Probe self-protection

The readiness probe targets eight write/read/delete cycles. If two completed cycles already exceed 5,000 ms, F41 stops additional probe I/O and extrapolates an eight-cycle-equivalent score. The diagnostic records both measured cycles/time and the equivalent score.

## Gateway diagnostics

A Gateway failure now includes whether the process was still alive, whether port 18790 was listening, and bounded stdout/stderr tails. This evidence is returned before cleanup so another timeout is distinguishable from an immediate OpenClaw/config failure.

## Preserved F40 protections

F41 preserves USB-authoritative state, U5 delta transactions and disconnect recovery, package-native PowerShell parsing, prior-root OpenClaw path rebasing, JSON5 fail-closed behavior, managed-worktree detection, Job Object child containment, exFAT stopped-state recovery fallback, clean-shutdown recovery, and durable `SAFE-TO-REMOVE` publication.

## Preserved portability failure boundaries

F41 retains the F40/F35 protections that are separate from adaptive timing:

- D: -> E: (or any proven prior portable root -> current root) OpenClaw path relocation remains field-limited and containment-checked.
- OpenClaw recovery remains verified and clean-shutdown-only; `SAFE-TO-REMOVE` is published only after required cleanup/recovery succeeds.
- NTFS remains preferred, exFAT remains supported with the Street-owned stopped-state recovery fallback, and FAT32 remains unsuitable for the full portable appliance/model closure.
- AppLocker, WDAC, SmartScreen, Defender/AV, and equivalent host policy blocks are diagnosed but never bypassed.
- Host RAM/context admission remains enforced; F41 changes time budgets, not context safety.
- Physical acceptance remains Computer A -> Computer B -> Computer A using `TEST-STREET-PORTABLE-CONTINUITY.ps1`; the USB remains the authoritative mutable-state source throughout.

## Remaining physical boundary

No offline build can prove electrical USB stability or Windows endpoint behavior. A device that disappears electrically cannot be made writable by software. F41 reduces avoidable I/O pressure and keeps failures bounded/recoverable, but physical A -> B -> A portability remains a real Windows/USB acceptance test.
