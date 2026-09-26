# Street Advisory F45 Portable Boot

1. Plug in the existing Street Advisory USB and confirm Windows mounts it.
2. Extract F45 to a short local path such as `C:\StreetF45\`.
3. Run `START-STREET-PORTABLE-ONECLICK.bat`.
4. Leave the USB contents intact; U5 updates only changed control files.
5. F45 may retain historical roots such as `D:\Street Advisory` for migration evidence even when that drive no longer exists. Those old roots are treated as strings and do not need to be mounted.
6. During OpenClaw config preparation, Street rebases only known Street-owned path fields from proven old roots to the current USB root, then enforces current-root containment.
7. If the targeted managed-plugin repair from F44 is needed, its USB-local provenance and one-retry rules remain unchanged.
8. On normal shutdown, wait for `PortableDiagnostics\SAFE-TO-REMOVE.txt` and use Windows Eject/Safely Remove Hardware before unplugging.

`LOCAL AI` and `INTERNET RESEARCH` readiness remain separate. The USB remains the USB-authoritative source of truth for portable mutable state and governed knowledge.
