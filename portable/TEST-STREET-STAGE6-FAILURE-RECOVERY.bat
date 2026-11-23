@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Stage 6 Recovery
set "SCRIPT=%~dp0TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Missing Street test: "%SCRIPT%"
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
  exit /b 2
)
echo Running Stage 6 Recovery on P:...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -PortableRoot "%~dp0"
set "RC=%ERRORLEVEL%"
echo Stage 6 Recovery completed with exit code %RC%.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
