@echo off
setlocal EnableExtensions
REM Starts the 8-hour Street overnight exam with semantic role and deep calibration checks.
REM Writes a live resilient handoff under PortableDiagnostics\overnight-certification.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\Application\tools\RUN-STREET-CUSTOM-OVERNIGHT-20261022.ps1" -Hours 8
exit /b %ERRORLEVEL%
