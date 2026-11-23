@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Request Safe Stop
echo Requesting a safe stop of Street's own learning controllers only.
echo Other Windows programs, models and services are not terminated.
set "SCRIPT=%~dp0Application\REQUEST-STREET-STOP.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Stop helper missing: "%SCRIPT%"
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -NoPause
set "RC=%ERRORLEVEL%"
echo Stop request returned %RC%. This signals Street; it does not force-kill other programs.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
