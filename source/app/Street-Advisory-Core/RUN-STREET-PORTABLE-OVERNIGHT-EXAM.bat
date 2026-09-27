@echo off
setlocal EnableExtensions
REM Portable convenience launcher: this file lives in Application, but the real
REM appliance bootstrap must start from the drive root so portable-runtime.json,
REM Runtime, OpenClawState, PortableDiagnostics, and StreetAdvisoryData resolve correctly.
set "PORTABLE_ROOT=%~dp0.."
if not exist "%PORTABLE_ROOT%\portable-runtime.json" (
  echo [ERROR] Portable runtime manifest not found at "%PORTABLE_ROOT%\portable-runtime.json".
  exit /b 2
)
call "%PORTABLE_ROOT%\RUN-STREET-OVERNIGHT-EXAM.bat" %*
exit /b %ERRORLEVEL%
