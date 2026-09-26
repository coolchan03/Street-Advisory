@echo off
setlocal
cd /d "%~dp0"
echo ===============================================================================
echo       STREET ADVISORY v25.9 - RETEST LAST QUICK FAILURE ONLY
echo ===============================================================================
echo.
echo This launcher reads the newest quick-certification SUMMARY.json and reruns only
echo the failed stage. Previously passed stages are not repeated.
echo A final full quick/overnight certification is still required after the repair passes.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-QUICK-CERTIFICATION.ps1" -RetestLastFailure -NoPause %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo FOCUSED QUICK RETEST PASSED.
) else (
  echo FOCUSED QUICK RETEST FAILED. Review the SUMMARY.txt path printed above.
)
pause
exit /b %RC%
