@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Learning Status
set "SCRIPT=%~dp0WATCH-STREET-LEARNING.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Missing learning status script: "%SCRIPT%"
  pause
  exit /b 2
)
echo Reading Street activity from P:. Ctrl+C exits the watcher only.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" pause
exit /b %RC%
