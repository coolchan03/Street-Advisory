# Street Advisory v26.0-F148 — November 21, 2026

## Product release and compatibility
Visible product release advances exactly +0.1: v25.9-F147 -> v26.0-F148.
Legacy data schema and portable manifest compatibility remain 25.9. USB bootstrap control F130 is separately integrity-pinned; it is not the application release number.

## Operator launchers
- Root README identifies the current files to use.
- RUN-STREET-OVERNIGHT-EXAM.bat starts the current 8-hour comprehensive exam (or accepts 12/resume), without silently using older October exam controllers.
- Exams menu 3/4 now routes current portable exam (8/12 hours); old Super and Custom filenames are compatibility shortcuts to the current exam.
- When portable startup exits, the batch launcher records its return code under PortableDiagnostics so a silent early exit is easier to distinguish from a completed exam.
- A noninteractive exam launch no longer blocks on a startup-failure "pause". Ordinary operator launches keep their pause.

## After overnight exam
The dashboard remains in the same live P: runtime session and transitions to the current continuous RUN-STREET-UNATTENDED.ps1 -Mode WebOnly loop after the new exam completes and its critical integrity, JSON and gateway stages pass. The guard refuses stale, interrupted, wrong-build, source-drift, or failed-controller runs and writes PortableDiagnostics\EXAM-TO-WEB-LATEST.txt.
The Street/Louis/Caine model, source collection, periodic Manager reviews, anti-hallucination gates, and governed learning transport remain unchanged.

## Next updates
Use Maintenance\BUMP-STREET-VERSION.ps1 -Apply once per new release, then update the exam release identity and rerun regression tests, program seal and full trusted U3 verification. Backups remain on P:.
