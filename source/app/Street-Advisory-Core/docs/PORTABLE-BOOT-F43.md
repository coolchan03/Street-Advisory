# Street Advisory F43 Portable Boot

1. Plug in the existing Street Advisory USB first and confirm Windows mounts it.
2. Extract F43 to a short local path such as `C:\StreetF43\`.
3. Run `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F43 folder.
4. F43 verifies the release before USB writes, resolves exactly one valid appliance, applies the U5 control delta, runs U4, prepares the host, and launches the USB-owned startup path.
5. After Gateway readiness F43 uses a bounded runtime-handoff stabilization window, then launches the dashboard.
6. The first menu is accepted only after a nonce/PID/process-start readiness handshake from the current dashboard child.
7. On normal dashboard close, Street stops its recorded Gateway/Ollama processes, verifies private runtime quiescence, creates/verifies recovery, clears session evidence, then writes `PortableDiagnostics\SAFE-TO-REMOVE.txt` durably.
8. Use Windows Eject/Safely Remove Hardware before unplugging.

If F43 fails, preserve `PortableDiagnostics\startup\LATEST.txt` and the console error. Do not delete `.portable-runtime`, recovery snapshots, or authoritative Street/OpenClaw state unless a recovery procedure explicitly says to do so.
