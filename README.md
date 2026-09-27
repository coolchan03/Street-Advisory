# Street Advisory

Source-only backup of the Street Advisory PowerShell/OpenClaw project.

This repository intentionally excludes runtime binaries, Ollama model blobs, OpenClaw state/secret databases, learned knowledge, host profiles, diagnostics, portable session state, and other machine-specific or private data.

The portable appliance itself is assembled separately from these sources. See Application/README.md and README-PORTABLE.txt for architecture and operating notes.

## September 26, 2026 staging hardening

The source snapshot includes post-audit fixes prepared without modifying the currently running overnight USB exam:

- portable overnight Street/Louis/Caine checks use the private loopback Gateway HTTP transport instead of the device-identity CLI client;
- Brave and Tavily are included in overnight optional-plugin reporting and focused optional-plugin quarantine lists;
- an overnight WebOnly -Once certification may pass through one due Manager review and still continue to prove a real web-cycle commit;
- ENSURE-STREET-STOPPED.ps1 recognizes actual Street controllers/workers rather than treating arbitrary PowerShell commands that merely mention the Street Advisory path as Street.

The live USB should be resealed after the active overnight run because T2/T3/T4 model-tier assets were installed after its prior drive seal.