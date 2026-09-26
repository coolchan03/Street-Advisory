@echo off
setlocal EnableExtensions
REM Installs Street's smaller backup models onto this drive. No labels/goto on purpose.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0GET-STREET-MODEL-TIERS.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
