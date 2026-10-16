@echo off
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
set "SUPER_HOURS=8"
if not "%~1"=="" set "SUPER_HOURS=%~1"
set "SA_SUPER_HOURS=%SUPER_HOURS%"
title Street Advisory - Super Comprehensive Overnight

REM Keep exam logs and temporary work on the Street portable drive, not on C:.
set "SA_EXAM_REPORT_ROOT=%STREET_ROOT%\PortableDiagnostics\overnight-certification"
set "SA_EXAM_TEMP_ROOT=%STREET_ROOT%\PortableDiagnostics\exam-temp"
for %%I in ("%STREET_ROOT%\..") do set "SA_UPGRADE_SCRATCH_BASE=%%~fI\SX"
if not exist "%SA_EXAM_TEMP_ROOT%" mkdir "%SA_EXAM_TEMP_ROOT%"
if errorlevel 1 (echo [ERROR] Could not create the exam TEMP directory on this drive. & exit /b 3)
set "TEMP=%SA_EXAM_TEMP_ROOT%"
set "TMP=%SA_EXAM_TEMP_ROOT%"
echo Reports: %SA_EXAM_REPORT_ROOT%
echo Temporary files: %SA_EXAM_TEMP_ROOT%
echo Upgrade clone scratch: %SA_UPGRADE_SCRATCH_BASE%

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
