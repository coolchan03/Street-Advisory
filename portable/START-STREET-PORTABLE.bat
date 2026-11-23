@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Portable Startup
echo ===============================================================================
echo   STREET ADVISORY - STARTING FROM P: DRIVE
echo ===============================================================================
echo   If startup is slow, inspect PortableDiagnostics\startup\LATEST.txt
echo   To see activity use WATCH-STREET-LEARNING.bat in a separate window.
echo.
set "SCRIPT=%~dp0START-STREET-PORTABLE.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Missing PowerShell startup script: "%SCRIPT%"
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo [ERROR] Street startup returned exit code %RC%.
  echo [DIAG] "%~dp0PortableDiagnostics\startup\LATEST.txt"
  if exist "%~dp0PortableDiagnostics\startup\LATEST.txt" type "%~dp0PortableDiagnostics\startup\LATEST.txt"
  echo.
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
)
exit /b %RC%
