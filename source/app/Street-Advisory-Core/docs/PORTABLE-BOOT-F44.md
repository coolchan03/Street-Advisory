# Street Advisory F44 Portable Boot

1. Plug in the existing Street Advisory USB first and confirm Windows mounts it.
2. Extract F44 to a short local path such as `C:\StreetF44\`.
3. Run `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F44 folder.
4. Leave the USB contents intact. U5 updates only changed control files and preserves models, runtimes, governed knowledge, and authoritative OpenClaw state.
5. If Gateway reports the known managed-plugin peer-link/payload failure, F44 targets only the named plugin with `openclaw plugins update <id>` under USB-bound OpenClaw state.
6. Street does not auto-accept plugin capability changes. If review is required, startup stops with the capability-review diagnostic.
7. After targeted update, Street requires `plugins inspect <id> --runtime --json` to prove the plugin is rooted under `OpenClawState\npm\projects`; host-local plugin payloads are not accepted for portable startup.
8. If OpenClaw's fs-safe layer rejects the targeted update with a file-identity/path-mismatch error, preserve `PortableDiagnostics\startup\LATEST.txt`. Street deliberately does not weaken that protection; repeated failures on exFAT/FAT32 are an explicit filesystem boundary to investigate, with NTFS preferred for mutable OpenClaw state.
9. If targeted repair is verified, Street retries private Gateway once and then continues through the existing F43 runtime-handoff/dashboard protections.
10. On normal shutdown, wait for the durable `PortableDiagnostics\SAFE-TO-REMOVE.txt` marker and use Windows Eject/Safely Remove Hardware before unplugging.

`LOCAL AI` and `INTERNET RESEARCH` readiness remain separate. The USB remains the USB-authoritative source of truth for portable mutable state and governed knowledge.
