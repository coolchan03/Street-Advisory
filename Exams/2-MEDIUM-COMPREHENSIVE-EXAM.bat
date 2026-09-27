@echo off
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
set "MEDIUM_HOURS=3"
if not "%~1"=="" set "MEDIUM_HOURS=%~1"
set "SA_MEDIUM_HOURS=%MEDIUM_HOURS%"
title Street Advisory - Medium Comprehensive Exam

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop';try{$h=[double]$env:SA_MEDIUM_HOURS}catch{exit 2};if($h -lt 1.5 -or $h -gt 4.5){exit 2}" >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Medium Comprehensive hours must be between 1.5 and 4.5.
  echo Example: 2-MEDIUM-COMPREHENSIVE-EXAM.bat 3
  pause
  exit /b 2
)

echo ===============================================================================
echo               STREET ADVISORY - MEDIUM COMPREHENSIVE EXAM
echo ===============================================================================
echo Target: %MEDIUM_HOURS% hour(s), default 3.
echo.
echo This is the middle tier. It tests:
echo   - portable USB startup and handoff
echo   - source/package/runtime integrity
echo   - OpenClaw required plugin readiness
echo   - fresh live self-test
echo   - Street learner work
echo   - Louis independent judgment work
echo   - Caine manager work
echo   - live OpenClaw chat transport for all three agents
echo   - managed web/research path
echo   - reliability/chaos and regression checks
echo ===============================================================================
echo.

echo [PRECHECK] Verifying required OpenClaw plugins...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Support\CHECK-OPENCLAW-PLUGINS.ps1" -Root "%STREET_ROOT%"
if errorlevel 1 (
  echo.
  echo [FAIL] Medium exam stopped before the 3-hour run because required plugins are not ready.
  pause
  exit /b 1
)
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%STREET_ROOT%\Application\RUN-STREET-DIET-COMPREHENSIVE.ps1" -Hours "%MEDIUM_HOURS%" -Mode Both -PortableRoot "%STREET_ROOT%" -RequestSafeStop -NoPause
set "SA_EXIT=%ERRORLEVEL%"
echo.
echo Medium Comprehensive exit code: %SA_EXIT%
echo.
pause
exit /b %SA_EXIT%
