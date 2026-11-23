@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Current Status
echo ===== Street Advisory current startup and learning status =====
if exist "%~dp0PortableDiagnostics\startup\LATEST.txt" (
  type "%~dp0PortableDiagnostics\startup\LATEST.txt"
) else echo No startup log yet.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0WATCH-STREET-LEARNING.ps1" -Once
set "RC=%ERRORLEVEL%"
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
