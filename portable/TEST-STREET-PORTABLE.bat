@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Portable Tests
set "SCRIPT=%~dp0TEST-STREET-PORTABLE.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Missing Street test: "%SCRIPT%"
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
  exit /b 2
)
echo Running Portable Tests on P:...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -PortableRoot "%~dp0"
set "RC=%ERRORLEVEL%"
echo Portable Tests completed with exit code %RC%.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
