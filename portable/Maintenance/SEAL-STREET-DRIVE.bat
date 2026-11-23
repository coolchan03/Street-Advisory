@echo off
setlocal EnableExtensions
REM Re-seals the drive after an update or a new backup model: tidies known
REM leftovers, then rebuilds the program seal and the drive integrity seal.
REM Knowledge, settings and OpenClaw state are never touched.
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%STREET_ROOT%\ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0SEAL-STREET-DRIVE.ps1" %*
exit /b %ERRORLEVEL%
