@echo off
setlocal EnableExtensions
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%STREET_ROOT%\ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

set "SCRIPT=%STREET_ROOT%\SYNC-STREET-PORTABLE.ps1"
echo This performs a REAL governed knowledge-only sync between the PC and drive.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -KnowledgeOnly -HostStreetHome "%LOCALAPPDATA%\StreetAdvisoryAI" -NoPause
set "RC=%ERRORLEVEL%"
echo.
echo Exit code: %RC%
pause
exit /b %RC%
