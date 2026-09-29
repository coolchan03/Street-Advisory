STREET ADVISORY - THREE EXAM TIERS
==================================

Run RUN-EXAMS.bat for the simple menu. Run only one exam at a time.

1) LIGHT EXAM
   File: 1-LIGHT-EXAM.bat
   Typical target: about 2-5 minutes.
   Purpose: quick sanity gate before spending time on live AI testing.
   It checks source, configuration, routing, portability and fast regressions.
   It intentionally does not perform the expensive live agent/web workload.

2) MEDIUM COMPREHENSIVE EXAM
   File: 2-MEDIUM-COMPREHENSIVE-EXAM.bat
   Default target: 3 hours.
   Supported target: 1.5 to 4.5 hours.
   This is the existing Diet Comprehensive certification, configured in BOTH mode
   so the portable USB lane and the regular/live lane are both exercised.
   Before Diet begins, the launcher explicitly checks OpenClaw's required plugins.
   The Diet live self-test certifies real Street, Louis and Caine role work.
   It also exercises live OpenClaw chat, managed web/research, reliability/chaos,
   portable production startup, package/source integrity and regression coverage.

3) SUPER COMPREHENSIVE OVERNIGHT EXAM
   File: 3-SUPER-COMPREHENSIVE-OVERNIGHT.bat
   Default target: 8 hours.
   Purpose: exhaustive certification using the real Super Comprehensive controller.
   It runs BOTH regular-system and portable-USB lanes.
   Use this after Light and Medium are satisfactory.

4) DRIVE-ONLY OVERNIGHT EXAM
   File: 4-PORTABLE-OVERNIGHT-EXAM.bat  (same as RUN-STREET-OVERNIGHT-EXAM.bat on the drive root)
   Default target: 8 hours. Add a number of hours, or "resume" to continue an interrupted run.
   Starts Street from this drive and runs the exam inside that session, in one window.
   Needs nothing installed on the PC, so use this one on any computer that only has the drive.
   Report: PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt

Which to use: [2] and [3] also test the Street install on this PC (BOTH mode) and keep
their reports there; they need that install. [4] tests only the drive.
Run Maintenance\SEAL-STREET-DRIVE.bat after any update, before an exam.

Support\ contains helper code used by the launchers; it is not a fourth exam.
