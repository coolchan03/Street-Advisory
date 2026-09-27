STREET ADVISORY - MAINTENANCE TOOLS
===================================

These are occasional tools, not normal startup files and not exams.
Normal use starts from START-STREET-PORTABLE.bat (drive root) or Exams\RUN-EXAMS.bat.
Each tool stops Street safely first when it needs to.

SEAL-STREET-DRIVE.bat
  Run after any update to the drive's program files. Tidies known leftovers, then
  rebuilds the drive's two seals (program manifest + drive integrity list) so knowledge
  sync, full verification and the exams accept the drive. Never touches knowledge,
  settings or OpenClaw state. The overnight exam checks the seals are current.

GET-STREET-MODEL-TIERS.bat / SET-STREET-MODEL-TIER.bat
  Install the smaller backup models (T2/T3/T4), or force which tier this PC uses.
  Downloads restart by themselves if they stall, and the drive is re-sealed afterwards.

SYNC-STREET-PORTABLE-PREVIEW.bat / SYNC-STREET-PORTABLE.bat
  Preview, or perform, the governed knowledge-only merge between this PC and the drive.

BACKUP-HOST-OPENCLAW-TO-DRIVE.bat
  Archive a PC's OpenClaw/Street state onto the drive (HostArchive) before removing it.

COPY-OLLAMA-CHATS-TO-DRIVE.bat
  Read-only export of this PC's Ollama desktop chat history onto the drive (HostArchive).

INSTALL-BRAVE-TAVILY-SEARCH.bat
  Optional installer for the official Brave and Tavily OpenClaw search providers.
  It prompts for both API keys in masked PowerShell prompts; the BAT/PS1 does not
  contain the keys and no plaintext pending-key file is created. Parallel Free and
  DuckDuckGo remain the first-line providers; Exa, Brave and Tavily are rescue sources
  when fresh URLs are scarce.

JSON regression checking
  The old wrapped/nested JSON repairs are complete. Their one-time repair utilities
  were retired. The overnight exam now uses Application\tools\TEST-STREET-JSON-HEALTH.ps1
  as a read-only regression check.

PUBLISH-STREET-TO-GITHUB.bat
  Copy the program code (never keys or knowledge) to the private GitHub repository.
