# Street Advisory F41 Portable Boot Guide

1. Extract F41 to a short local path such as `C:\StreetF41\`.
2. Leave the existing USB state intact.
3. Run `START-STREET-PORTABLE-ONECLICK.bat`.
4. Confirm package verification, U5, and U4 pass.
5. During host readiness, confirm `LOCAL AI` readiness separately from `INTERNET RESEARCH`, then note `PORTABLE TIMING:`. A slow device is allowed additional bounded time automatically.
6. On a drive similar to the observed F40 run (~65 s eight-cycle-equivalent small-file score), expect `EXTREME | scale x5` rather than the old fixed Gateway window.
7. If Gateway fails, preserve `PortableDiagnostics\startup\LATEST.txt`; F41 now includes process/port/stdout/stderr evidence in the causal error.
8. After the dashboard appears, perform one accepted learning event, close normally, verify `SAFE-TO-REMOVE`, then use Windows Eject/Safely Remove Hardware.
9. Complete the physical Computer A -> Computer B -> Computer A continuity test using `TEST-STREET-PORTABLE-CONTINUITY.ps1`.

Do not delete `.portable-runtime`, `OpenClawState`, `StreetAdvisoryData`, or recovery data to work around a failure. Those files are part of the recovery chain.
