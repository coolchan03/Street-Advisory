# Third-party portable OpenClaw foundation

Street Advisory F72 vendors the operator-selected MIT-licensed upstream project as the portability foundation.

## OpenClaw-USB-Portable
- Repository: https://github.com/techjarves/OpenClaw-USB-Portable
- Pinned commit: `8c8d1e09db616bb82604401d90185f930e097353`
- Runtime role: Street's OpenClaw child wrapper executes the vendored `bin/portable-env.ps1` unchanged to relocate HOME, USERPROFILE, APPDATA, LOCALAPPDATA, XDG paths, TEMP/TMP, npm state, workspace, and OpenClaw portable-environment state to the USB.
- Street-specific bindings applied only after the upstream script returns: reuse the existing authoritative `OpenClawState` directory, use Street's isolated per-session config, and prepend Street's already-certified bundled Node/OpenClaw runtime to PATH.

The upstream MIT license and pinned source metadata are shipped beside the executed file. The runtime-executed `portable-env.ps1` is byte-for-byte the pinned upstream Git blob. Street does not patch that file and does not run the upstream install/update path during launch.


## F113 reviewed portability references (not vendored runtime dependencies)

### TaishoVault/ollama-portable
- Repository: https://github.com/TaishoVault/ollama-portable
- License: MIT.
- Adopted idea: launch Ollama with an isolated profile/AppData environment so a portable run does not depend on or write through the operator's ordinary profile locations.
- Street implementation: the environment is scoped only to the owned Ollama child and is restored in the parent immediately after process creation. The disposable profile lives under Street-owned per-run scratch and is removed with that session.
- Deliberately not adopted: `OLLAMA_HOST=0.0.0.0` and `OLLAMA_ORIGINS=*`. Street keeps the private loopback-only endpoint `127.0.0.1:11435` and refuses non-loopback owned-Ollama launch URLs.
- No TaishoVault source file is executed or vendored by Street; this is an independently implemented design adaptation.

### AnCoSONG/portableclaw
- Repository: https://github.com/AnCoSONG/portableclaw
- License: MIT.
- Useful model reviewed: prebuilt portable Node/OpenClaw plus a simple launcher/version identity.
- Street already ships/certifies its bundled Node/OpenClaw runtime, so F113 does not add PortableClaw's updater/launcher or a second OpenClaw installation. Instead, Street's existing bounded runtime readiness receipt now requires non-empty identifying output and records SHA-256 plus byte length for each executed runtime; the OpenClaw record also includes the exact bundled OpenClaw command hash behind Street's portable bridge.
- No PortableClaw source file is executed or vendored by Street.

### F114 audit note
F114 tightens the independent Taisho-inspired Ollama isolation implementation: environment overrides are now attached directly to the owned child process with `ProcessStartInfo`, eliminating even the short parent-environment mutation window. Street still does not execute or vendor TaishoVault or PortableClaw source.
