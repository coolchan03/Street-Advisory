@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Current Overnight Exam
REM Direct double-clicks MUST show errors. Inherit unattended only from the parent.
set "STREET_ADVISORY_EXAM_THEN_WEB=1"
set "STREET_ADVISORY_OVERNIGHT_ACCEPTANCE=1"
set "PYTHONDONTWRITEBYTECODE=1"
set "STREET_ADVISORY_AUTORUN=OVERNIGHT_EXAM"
set "STREET_ADVISORY_EXAM_HOURS=8"
set "STREET_ADVISORY_EXAM_RESUME=0"
if /i "%~1"=="resume" set "STREET_ADVISORY_EXAM_RESUME=1"
if not "%~1"=="" if /i not "%~1"=="resume" set "STREET_ADVISORY_EXAM_HOURS=%~1"
echo ===============================================================================
echo   STREET ADVISORY CURRENT OVERNIGHT EXAM
echo ===============================================================================
echo   Hours: %STREET_ADVISORY_EXAM_HOURS%  Resume: %STREET_ADVISORY_EXAM_RESUME%
echo   The current exam will run from P: and then transfer to WebOnly learning.
echo   Startup can be slow; watch PortableDiagnostics\startup\LATEST.txt
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
set "STOP_RC=%ERRORLEVEL%"
if not "%STOP_RC%"=="0" (
  echo [ERROR] Street could not be stopped safely. Exam NOT started. Exit %STOP_RC%.
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
  exit /b %STOP_RC%
)
call "%~dp0START-STREET-PORTABLE.bat"
set "RC=%ERRORLEVEL%"
if exist "%~dp0PortableDiagnostics" echo %DATE% %TIME% ^| overnight returned %RC% ^| web-handoff=%STREET_ADVISORY_EXAM_THEN_WEB%>"%~dp0PortableDiagnostics\OVERNIGHT-LAUNCHER-LAST-EXIT.txt"
if not "%RC%"=="0" (
  echo [ERROR] Overnight exam exited %RC%. Check PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
)
exit /b %RC%
