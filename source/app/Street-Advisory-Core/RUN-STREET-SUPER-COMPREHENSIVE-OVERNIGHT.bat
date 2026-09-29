@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM F137: on the portable drive, the portable overnight exam replaces this host exam.
if exist "%~dp0..\portable-runtime.json" echo This is the Street Advisory portable drive: starting the portable overnight exam instead.
if exist "%~dp0..\portable-runtime.json" call "%~dp0..\RUN-STREET-OVERNIGHT-EXAM.bat"
if exist "%~dp0..\portable-runtime.json" exit /b %ERRORLEVEL%
title Street Advisory v25.9 - Overnight Exam then Web Learning
set "SUPER_NOPAUSE=0"
set "SUPER_USER_RESUME=0"
set "SUPER_RECOVERY_COUNT=0"
set "SUPER_RECOVERY_MAX=2"
set "SUPER_RESUMABLE_EXIT=5"
set "SUPER_AUTO_RESUME_ARG="
for %%A in (%*) do if /I "%%~A"=="-NoPause" set "SUPER_NOPAUSE=1"
for %%A in (%*) do if /I "%%~A"=="-Resume" set "SUPER_USER_RESUME=1"
set "SA_NEUTRAL_CWD=%TEMP%"
if "%SA_NEUTRAL_CWD%"=="" set "SA_NEUTRAL_CWD=%SystemRoot%"
cd /d "%SA_NEUTRAL_CWD%" >nul 2>&1
cls
echo ===============================================================================
echo        STREET ADVISORY - SUPER COMPREHENSIVE OVERNIGHT CERTIFICATION
echo ===============================================================================
echo This launcher owns this console. The PowerShell controller runs unattended;
echo the window remains visible after PASS, BLOCKED, or failure unless -NoPause was used.
echo.
echo [INFO] By default, certification automatically requests an orderly Street stop and waits up to 5 minutes for idle state.
echo [INFO] Use -PreserveActiveWork to prevent automatic stop requests.
echo.
echo [INFO] Controller: %~dp0RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1
echo [INFO] Starting Super Comprehensive bootstrap...
echo.
:super_run_controller
if "%SUPER_NOPAUSE%"=="1" (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1" -ReportThenLearn %* %SUPER_AUTO_RESUME_ARG%
) else (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1" -NoPause -ReportThenLearn %* %SUPER_AUTO_RESUME_ARG%
)
set "SUPER_EXIT=%ERRORLEVEL%"
set "SUPER_UNEXPECTED_EXIT=1"
set "SUPER_SHOULD_RESUME=0"
if "%SUPER_EXIT%"=="0" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="1" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="2" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="3" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="4" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="5" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_EXIT%"=="5" set "SUPER_SHOULD_RESUME=1"
if "%SUPER_EXIT%"=="2" set "SUPER_SHOULD_RESUME=0"
if "%SUPER_EXIT%"=="-1073741510" set "SUPER_UNEXPECTED_EXIT=0"
if "%SUPER_SHOULD_RESUME%"=="1" if %SUPER_RECOVERY_COUNT% LSS %SUPER_RECOVERY_MAX% (
  set /a SUPER_RECOVERY_COUNT+=1
  echo.
  call echo [WARN] AUTO-RESUME: overnight controller preserved a resumable run after an internal abort. Resume attempt %%SUPER_RECOVERY_COUNT%% of %%SUPER_RECOVERY_MAX%%.
  if "%SUPER_USER_RESUME%"=="0" set "SUPER_AUTO_RESUME_ARG=-Resume"
  powershell.exe -NoLogo -NoProfile -Command "Start-Sleep -Seconds 5" >nul 2>&1
  goto super_run_controller
)
echo.
echo [INFO] Super Comprehensive controller exit code: %SUPER_EXIT%
if "%SUPER_EXIT%"=="0" echo [PASS] Overnight certification and requested handoff completed.
if "%SUPER_EXIT%"=="1" echo [FAIL] Overnight certification completed with failed required evidence.
if "%SUPER_EXIT%"=="2" echo [FAIL] Overnight controller aborted before a resumable run was established. See the emergency receipt below.
if "%SUPER_EXIT%"=="3" echo [FAIL] Certification passed but the post-exam handoff failed.
if "%SUPER_EXIT%"=="5" echo [FAIL] Overnight controller aborted after a resumable run was established; bounded auto-resume attempts are exhausted.
if "%SUPER_UNEXPECTED_EXIT%"=="1" echo [FAIL] Overnight controller ended with unexpected native exit %SUPER_EXIT%. It was not blindly auto-resumed because no controller-confirmed resumable exit was returned.
if "%SUPER_EXIT%"=="4" (
  echo [BLOCKED] Certification could not obtain exclusive idle state; the safe-stop/wait window expired or -PreserveActiveWork disabled automatic stopping.
  echo [INFO] Default launch already requests the coordinated safe stop. Use -WaitForIdleMinutes ^<0-30^> to adjust the bound or -PreserveActiveWork to opt out.
)
if not "%SUPER_EXIT%"=="0" if exist "%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\overnight-certification\CRASH-LATEST.txt" (
  echo [INFO] Latest emergency receipt:
  type "%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\overnight-certification\CRASH-LATEST.txt"
)
echo.
if "%SUPER_NOPAUSE%"=="0" (
  echo Press any key to close this Super Comprehensive window.
  pause >nul
)
exit /b %SUPER_EXIT%
