# Street Advisory v26.2-F150 — November 22, 2026

Product version advanced exactly +0.1 from v26.1-F149 to v26.2-F150. The on-disk compatibility version remains 25.9, deliberately preserving current knowledge and manifests.

## Operator launcher repairs
- Replaced and SHA-verified 10 root BAT launchers; added STOP-STREET-ADVISORY.bat and CHECK-STREET-STATUS.bat.
- Double-clicked launchers show a startup message and surface error codes. The overnight launcher no longer unconditionally sets unattended mode, so failures remain visible.
- Overnight STOP error handling uses a stored exit code before branching and does not start a duplicate runtime if Street cannot be stopped.
- The P-drive backup destination is a sibling P: directory, not USERPROFILE on C:. Backup uses nondeleting Robocopy /E rather than /MIR.
- Mock test results: 13 of 14 launcher scenarios passed. The backup-copy scenario timed out under severe P: small-file latency and remains unverified.

## Portable initialization
- During guarded normal startup, defer scanning old disposable OpenClaw owner directories as well as deletion. Explicit maintenance retains complete ownership scanning; the independent launch/lock preflight remains intact.
- Add elapsed-time checkpoints to PortableDiagnostics/startup/DISPOSABLE-SESSION-LATEST.txt at session creation phases.
- Preserve all session ownership checks, executable provenance, workspace context and secret-store validation. No security checks are removed from the active new session.
- Startup speed improvement needs a real launch measurement and is not yet certified.

## Older recovery data
- Inspected P:\AI Projects\Street Advisory.__staging_recovery\StreetAdvisoryData\learning.
- Found zero knowledge/accepted-work/reviews/web/feedback files. Its only files in the learning tree were 10 historic run logs.
- Copied and SHA256-verified all 10 logs to PortableDiagnostics/recovery-archive/20261004-older-learning. Zero unverified records promoted. Original recovery folder untouched; it also contains Runtime assets.

## Continuing from F149
- Louis long-audit verdict handling, tested assessment scheduling, and independent review gates remain in place.
- Current 8-hour overnight exam fingerprints deployed LearningLoop and will transition to WebOnly learning after completion only if critical safety/integrity stages pass.
- Neither a completed full U3 scan nor a running exam is claimed until its live status logs verify it.
