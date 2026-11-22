@echo off
setlocal EnableExtensions
REM Street Advisory overnight exam: starts Street from this drive and runs the exam
REM automatically inside it, all in this one window. Leave the computer on.
REM   RUN-STREET-OVERNIGHT-EXAM.bat            8-hour exam (default)
REM   RUN-STREET-OVERNIGHT-EXAM.bat 12         12-hour exam
REM   RUN-STREET-OVERNIGHT-EXAM.bat resume     continue an interrupted exam
REM The report is saved to PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt
REM No labels/goto on purpose.

REM Current portable overnight acceptance: real Street/Louis/Caine semantic and deep calibration checks.
REM The exam fingerprints the current deployed LearningLoop so old results cannot certify new code.
REM When a fresh completed exam passes critical safety stages, continue into WebOnly Street/Louis/Caine learning.
set "STREET_ADVISORY_EXAM_THEN_WEB=1"
REM Do not block unattended launchers on a Windows pause when startup fails.
set "STREET_ADVISORY_UNATTENDED_LAUNCH=1"
set "STREET_ADVISORY_OVERNIGHT_ACCEPTANCE=1"
set "PYTHONDONTWRITEBYTECODE=1"
set "STREET_ADVISORY_AUTORUN=OVERNIGHT_EXAM"
set "STREET_ADVISORY_EXAM_HOURS=8"
set "STREET_ADVISORY_EXAM_RESUME=0"
if /i "%~1"=="resume" set "STREET_ADVISORY_EXAM_RESUME=1"
if not "%~1"=="" if /i not "%~1"=="resume" set "STREET_ADVISORY_EXAM_HOURS=%~1"

echo ===============================================================================
echo   STREET ADVISORY OVERNIGHT EXAM
echo ===============================================================================
echo   Street will start, then the exam runs by itself for %STREET_ADVISORY_EXAM_HOURS% hour(s).
echo   Results: PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt on this drive.
echo   On completion: continue automatically with WebOnly Learner/Judge/Manager cycles.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] A running Street could not be stopped -- the exam was not started.
if errorlevel 1 if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
if errorlevel 1 exit /b 1

call "%~dp0START-STREET-PORTABLE.bat"
set "RC=%ERRORLEVEL%"
if exist "%~dp0PortableDiagnostics" echo %DATE% %TIME% ^| root overnight launcher returned exit %RC% ^| exam-to-web=%STREET_ADVISORY_EXAM_THEN_WEB%>"%~dp0PortableDiagnostics\OVERNIGHT-LAUNCHER-LAST-EXIT.txt"
exit /b %RC%
