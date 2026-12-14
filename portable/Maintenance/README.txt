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

ADD-OR-CHANGE-STREET-MODEL.bat
  Guided model manager built on Street's existing transactional model qualification system.
  It lists portable models, previews candidate capabilities/context with zero model calls,
  can run the full semantic qualification without changing Street, can qualify + apply a new
  T1 source model, can roll back the last committed/interrupted switch, can choose T1-T4,
  and can install the standard T2/T3/T4 backup models. Primary switching keeps Street's
  stable deepseek:latest runtime alias while changing the verified underlying source model;
  qualification creates a restore point, rollback alias and transaction journal, verifies
  model digests/profile hashes, and automatically restores the previous state if apply fails.

GET-STREET-MODEL-TIERS.bat / SET-STREET-MODEL-TIER.bat
  Install the smaller backup models (T2/T3/T4), or force which tier this PC uses.
  Downloads restart by themselves if they stall, and the drive is re-sealed afterwards.

CREATE-STREET-SHORTCUTS.bat
  Creates normal Windows shortcuts (.lnk) in the drive's Shortcuts folder for Street, the exams, and any tools found
  on the drive (OpenClaw, Python, Node, Whisper). Add -Desktop to also copy them to your Desktop. Tool consoles use an
  isolated OpenClawManual state, never Street's live state, and refuse to open OpenClaw while Street is running.
  Shortcuts can only store a fixed drive letter: if the letter changes, re-run this tool (or use the .bat files in
  Shortcuts\Launchers, which find the drive themselves). Extra entries: Shortcuts\custom-shortcuts.json.

SYNC-STREET-PORTABLE-PREVIEW.bat / SYNC-STREET-PORTABLE.bat
  Preview, or perform, the governed knowledge-only merge between this PC and the drive.

BACKUP-HOST-OPENCLAW-TO-DRIVE.bat
  Archive a PC's OpenClaw/Street state onto the drive (HostArchive) before removing it.

COPY-OLLAMA-CHATS-TO-DRIVE.bat
  Read-only export of this PC's Ollama desktop chat history onto the drive (HostArchive).

INSTALL-BRAVE-TAVILY-SEARCH.bat
  Optional installer for the official Brave and Tavily OpenClaw search providers.
  It prompts for both API keys in masked PowerShell prompts; the BAT/PS1 does not
  contain the keys and no plaintext pending-key file is created. Portable SearXNG is
  searched first, then Parallel Free and DuckDuckGo; Exa, Brave and Tavily are bounded
  emergency rescue sources when the no-key providers do not produce enough fresh URLs.

JSON regression checking
  The old wrapped/nested JSON repairs are complete. Their one-time repair utilities
  were retired. The overnight exam now uses Application\tools\TEST-STREET-JSON-HEALTH.ps1
  as a read-only regression check.

PUBLISH-STREET-TO-GITHUB.bat
  Copy the program code (never keys or knowledge) to the private GitHub repository.

EXPORT-STREET-FOR-ATLAS.bat
  Zips what Street has learned (accepted findings, their lifecycle, report feedback, approved questions) with the
  school data, methodology and role guides, into the drive's Exports folder. Read-only: it changes nothing else.
  Open the zip in Atlas (Teach AI, Bring in Street Advisory). Models, OpenClaw state, settings and keys are never copied.
