STREET ADVISORY - PORTABLE DRIVE (v25.9)
========================================

Everything Street needs runs from this drive: its own Ollama, OpenClaw, Node and
Python, the models, and all knowledge and settings. Nothing is installed on the PC.

  START-STREET-PORTABLE.bat      Start Street (one window). Close the dashboard to stop.
  Exams\RUN-EXAMS.bat            The exams. [4] is the drive-only overnight exam.
  RUN-STREET-OVERNIGHT-EXAM.bat  Same drive-only overnight exam, directly.
  Maintenance\                   Occasional tools (backup models, sync, seal, repairs).
                                 See Maintenance\README.txt.

After changing program files, run Maintenance\SEAL-STREET-DRIVE.bat once.

Folders
  Application\         the Street program          StreetAdvisoryData\  knowledge + settings
  Runtime\             bundled runtimes            OpenClawState\       OpenClaw agents/config
  OllamaModels\        models                      PortableDiagnostics\ logs and reports
  OpenClawBackup\      verified OpenClaw backup    HostArchive\         copies taken from PCs

Keep in the root (other tools rely on them): VERIFY-, TEST-, SYNC-, START- and
ENSURE-STREET-STOPPED scripts, portable-runtime.json, portable-integrity.*,
sync-baseline.json, HostProfile.json and EXPORT-COMPLETE.txt.

Linux launchers (.sh) are included but Linux/Pi operation is not certified.
