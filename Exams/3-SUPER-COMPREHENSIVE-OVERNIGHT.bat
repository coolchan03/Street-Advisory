@echo off
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
set "SUPER_HOURS=8"
if not "%~1"=="" set "SUPER_HOURS=%~1"
set "SA_SUPER_HOURS=%SUPER_HOURS%"
title Street Advisory - Super Comprehensive Overnight

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop';try{$h=[double]$env:SA_SUPER_HOURS}catch{exit 2};if($h -lt 0.25 -or $h -gt 72){exit 2}" >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Super Comprehensive hours must be between 0.25 and 72.
  echo Example: 3-SUPER-COMPREHENSIVE-OVERNIGHT.bat 8
  pause
  exit /b 2
)

echo ===============================================================================
echo          STREET ADVISORY - SUPER COMPREHENSIVE OVERNIGHT EXAM
echo ===============================================================================
echo Target: %SUPER_HOURS% hour(s), default 8.
echo Mode: BOTH regular-system and portable-USB certification lanes.
echo This invokes the real Super Comprehensive controller directly.
echo ===============================================================================
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%STREET_ROOT%\Application\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1" -Hours "%SUPER_HOURS%" -Mode Both -PortableRoot "%STREET_ROOT%" -RequestSafeStop -NoPostPassWebLearning -NoPause
set "SA_EXIT=%ERRORLEVEL%"
echo.
echo Super Comprehensive exit code: %SA_EXIT%
echo.
pause
exit /b %SA_EXIT%
