STREET ADVISORY CURRENT EXAMS - v26.3-F151
========================================
Use RUN-EXAMS.bat to choose an exam.

CURRENT CERTIFICATION: [3] = 8 hours; [4] = 12 hours.
Both point to 4-PORTABLE-OVERNIGHT-EXAM.bat and the current program in Application.
On an actual completed exam with critical integrity checks passed, the dashboard
automatically transitions to continuous WEBONLY learning (Street / Louis / Caine).
A stopped or unsafe exam does not trigger this transition.

Run directly from root:
  RUN-STREET-OVERNIGHT-EXAM.bat
  RUN-STREET-OVERNIGHT-EXAM.bat 12
  RUN-STREET-OVERNIGHT-EXAM.bat resume

The old 3-SUPER... and 5-CUSTOM... filenames are compatibility shortcuts and
now dispatch the current portable exam. They are not separate old controllers.
The light and medium menus are LEGACY diagnostics, not proof of the latest build.

Results: ..\PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt
Web handoff: ..\PortableDiagnostics\EXAM-TO-WEB-LATEST.txt
Learning status: ..\WATCH-STREET-LEARNING.bat
Update release version: ..\Maintenance\BUMP-STREET-VERSION.ps1 -Apply
After source edits, always seal and run full trusted U3 verification before launching.
