# Claude integration — 2026-10-14

- Baseline: GitHub `main` at `c9019da` (Street Advisory v25.9-F144).
- Incoming branch: `ccr-b5e0c944-bf76eq`, tip `fc23cc7` (8 commits ahead, no conflicts).
- Integration: merge on isolated `work/claude-integration-20261014`; preserve the baseline tag.
- Incoming changes: 35 portable-code/test/maintenance files; 1,178 insertions and 51 deletions.
- Areas: controller failure cooldown, supervisor with fail-closed restart policy, bounded native/inference waits, report-health snapshots, raw-run retention, disk and state contention recovery, soak simulation, shortcut creator.

## Source/portable reconciliation

Incoming changes touched `portable/Application` but not `source/app/Street-Advisory-Core`.
Mirrored common production and test changes into the source tree. Kept source-only
portable-runtime safeguards and credentialed-search quota settings while applying
the incoming path exclusions and cooldown settings. Source packaging-specific quick
certification tests remain separate; two new portable-package-specific tests remain
under `portable/Application/tests`.

## Verification (Windows, isolated worktree; no live agent invoked)

- PowerShell parser: 36 touched production scripts, 0 syntax errors.
- Incoming focused tests: 20 passed.
- Entire portable Python suite: 1,161 passed, 6 failed.
- All 6 failures reproduced on the unchanged baseline F144; none originated in the merge.
  Five are historical evidence-policy assertions and one checks older retirement-index messaging.
- Source-tree targeted regression suite: 352 passed.
- Native offline smoke: health JSON/counts, raw-run folder retention, and timestamped
  fatal supervisor fail-closed/no restart all passed with temporary fixtures.

## Pending release certification

This was a **code merge**, not a newly sealed portable release. The P: drive installation,
AI models, OpenClaw state, portable integrity receipts, and durable learned data were untouched.
Before deploying: back up durable state, update code only, regenerate trusted package/integrity
receipts through existing Street tooling, run focused startup/recovery certification, then
run a monitored overnight exam. Do not claim a 24-hour live pass from these tests.
