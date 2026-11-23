STREET ADVISORY PORTABLE - CURRENT PRODUCT VERSION v26.3-F151
============================================================

USE THESE FILES IN THIS FOLDER (P:\AI Projects\Street Advisory):

  START-STREET-PORTABLE.bat           Start the current dashboard, models and agents.
  RUN-STREET-OVERNIGHT-EXAM.bat       Run the latest 8-hour comprehensive exam.
                                      After a fresh completed exam passes critical
                                      integrity checks, begin continuous web learning.
  RUN-STREET-WEBONLY-LEARNING.bat     Start continuous Street / Louis / Caine web learning.
  RUN-STREET-LIVE-LEARNING.bat        Start continuous supervised multi-source learning.
  WATCH-STREET-LEARNING.bat          Show live learning status and recent activity.
  Exams\RUN-EXAMS.bat                Select a short, legacy or current overnight exam.

Reports: PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt
Exam-to-learning handoff: PortableDiagnostics\EXAM-TO-WEB-LATEST.txt
Current exam run states: StreetAdvisoryData\overnight-exam\run-*\run-state.json
Current learning runs: StreetAdvisoryData\learning\runs\Unattended-*.txt

PRODUCT VERSIONING:
  Display versions advance by exactly +0.1 per released program update.
  Example: v26.3-F151 -> v26.3-F151 -> v26.3-F151.
  For the NEXT release, use Maintenance\BUMP-STREET-VERSION.ps1 -Apply
  after staging code updates, then rerun regressions, re-seal and full U3.
  The legacy on-disk compatibility schema remains 25.9 on purpose.
  F130 is a separate, integrity-pinned USB bootstrap-control identifier.

  Application\ is the current source, not a backup.
  StreetAdvisoryData\ stores learning and logs.
  Runtime\, OllamaModels\, OpenClawState\ and OpenClawPortable\ are portable.
  PortableDiagnostics\ stores startup, certification and exam evidence.

Only one Street learning/exam controller may run at a time.
An operator STOPPED exam or failed critical certification gate does not
automatically start learning. A completed exam with ordinary warnings
does not silently lose its warnings.

All data and application changes stay on P:. The bundled Windows build does
not certify the Raspberry Pi or Linux launchers.
