@echo off
setlocal
cd /d "%~dp0"
echo ===============================================================================
echo          STREET ADVISORY v25.9 - QUICK PORTABILITY CERTIFICATION
echo ===============================================================================
echo.
echo This pre-overnight gate retests the latest portability failures plus
echo child-process heartbeats, disposable OpenClaw, Ollama recovery, web fallback,
echo deterministic truth routing, and guaranteed owned-process cleanup.
echo Default wall-clock budget: 45 minutes. Pass -MaxMinutes N to change it.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-QUICK-CERTIFICATION.ps1" -NoPause %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo QUICK CERTIFICATION PASSED.
) else (
  echo QUICK CERTIFICATION FAILED. Review the SUMMARY.txt path printed above.
  echo To rerun only the failed stage, use RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat.
)
pause
exit /b %RC%
