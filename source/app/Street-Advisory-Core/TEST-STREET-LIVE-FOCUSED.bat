@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%TEMP%"
title Street Advisory - LIVE Focused Test
echo ===========================================================================
echo                 STREET ADVISORY - LIVE FOCUSED TEST
echo ===========================================================================
echo EXPENSIVE TEST: this intentionally runs model turns, OpenClaw chat,
echo managed-web certification, and other live checks. It can take a long time.
echo This is NOT the normal 2-5 minute focused regression.
echo.
set /p "SA_CONFIRM=TYPE LIVE to continue (anything else cancels): "
if /I not "%SA_CONFIRM%"=="LIVE" (
  echo Cancelled. Run TEST-STREET-FOCUSED.bat for the normal fast test.
  exit /b 2
)
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\TEST-STREET-FOCUSED.ps1" -Stage V251OvernightRepair -NoPause %*
set "SA_TEST_EXIT=%ERRORLEVEL%"
echo.
echo LIVE focused test exited with code %SA_TEST_EXIT%.
echo The report is a system/test artifact and opens externally; only Learner/Judge/Manager work reports use the terminal viewer.
:REPORT
choice /c OQ /n /m "[O] Open report   [Q] Close: "
if errorlevel 2 exit /b %SA_TEST_EXIT%
call :OPENREPORT
goto REPORT

:OPENREPORT
powershell.exe -NoLogo -NoProfile -Command "$p=Join-Path $env:TEMP 'Street-focused-report-path.txt'; if(Test-Path -LiteralPath $p){$r=[IO.File]::ReadAllText($p).Trim(); if(Test-Path -LiteralPath $r){Start-Process -FilePath $r}else{Write-Host ('Report target not found: '+$r) -ForegroundColor Yellow}}else{Write-Host 'Focused report pointer was not found.' -ForegroundColor Yellow}"
exit /b 0
