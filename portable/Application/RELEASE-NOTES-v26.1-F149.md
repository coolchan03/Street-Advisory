# Street Advisory v26.1-F149 — November 22, 2026

Incremental product release v26.0-F148 -> v26.1-F149 (+0.1).
Portable on-disk v25.9 compatibility schema is unchanged.

## Real exam failure repaired
- F148 eight-hour exam finished COMPLETE 2026-11-22 at 01:25 Central:
  92 PASS, 1 FAIL (P3-04), 10 WARN, 1 SKIP.
- The original Louis audit explicitly opened with FAIL/REVISE and supplied
  substantive negative reasoning, but exceeded 1,800 characters.
- Previous calibration parser only searched the last 1,800 characters for
  a standalone verdict, producing UNKNOWN and rejecting the audit.
- F149 retains an explicit FIRST-LINE verdict as a fallback when there is
  no later explicit verdict; quoted evidence still cannot create a verdict.
  REVISE remains a negative review, not an unconditional acceptance.

## Web learning effectiveness
- Post-exam automatic WebOnly handoff worked and research commits advanced
  to webCycleCount 372 with Manager reviews 124.
- Multiple retrieval assessments ran in succession, sometimes deferred
  because a small model did not produce a clear labeled grade.
- F149 interleaves retrieval assessments with fresh web research:
  one assessment turn per >=60 minutes in WebOnly; >=25 minutes elsewhere.
  Last attempt timestamp is a backward-compatible optional state property.
- F149 accepts case-insensitive verdict labels and compact pipe-separated
  grade fields, while rejecting missing, duplicate, or contradictory grades.
  The independent Judge gate and source-evidence rules remain fail-closed.

## Verification and safety
- Saved F148 real audit replay and learning scheduler synthetic regressions:
  Application/tests/TEST-STREET-F149-REPAIRS.ps1.
- Explicit Python grade regression scenarios:
  Application/tests/test_f149_assessment_grades.py.
- P1-13 added to current portable overnight exam (F149 source identity).
- Never mutate active Street knowledge, model weights, or Windows C drive.
- Cache files are generated state and must not ship in the sealed Application.
- Warnings about memory pressure, no new knowledge in individual cycles,
  and OpenClaw CLI handles remain meaningful and are not silenced.
