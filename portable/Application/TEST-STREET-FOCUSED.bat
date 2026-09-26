@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%TEMP%"
title Street Advisory - FAST Focused Test
echo ===========================================================================
echo                 STREET ADVISORY - FAST FOCUSED TEST
echo ===========================================================================
echo Expected time: about 2-5 minutes on the certified host.
echo This gate performs NO LIVE MODEL / CHAT / WEB certification.
echo If it runs beyond about 10 minutes without progress, stop it and send the report.
echo ===========================================================================
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\TEST-STREET-FOCUSED.ps1" -Stage FinalCandidateFast -NoPause %*
set "SA_TEST_EXIT=%ERRORLEVEL%"
echo.
echo FAST focused test exited with code %SA_TEST_EXIT%.
echo The report is a system/test artifact and opens externally; only Learner/Judge/Manager work reports use the terminal viewer.
:REPORT
choice /c OQ /n /m "[O] Open report   [Q] Close: "
if errorlevel 2 exit /b %SA_TEST_EXIT%
call :OPENREPORT
goto REPORT

:OPENREPORT
powershell.exe -NoLogo -NoProfile -Command "$p=Join-Path $env:TEMP 'Street-focused-report-path.txt'; if(Test-Path -LiteralPath $p){$r=[IO.File]::ReadAllText($p).Trim(); if(Test-Path -LiteralPath $r){Start-Process -FilePath $r}else{Write-Host ('Report target not found: '+$r) -ForegroundColor Yellow}}else{Write-Host 'Focused report pointer was not found.' -ForegroundColor Yellow}"
exit /b 0
