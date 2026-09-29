@echo off
setlocal
cd /d "%~dp0"
echo ===============================================================================
echo          STREET ADVISORY v25.5 - QUICK PORTABILITY CERTIFICATION
echo ===============================================================================
echo.
echo This pre-overnight gate retests the failures from the last 8-hour exam plus
echo child-process heartbeats, disposable OpenClaw, Ollama recovery, web fallback,
echo deterministic truth routing, and guaranteed owned-process cleanup.
echo Default wall-clock budget: 45 minutes. Pass -MaxMinutes N to change it.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-v25.5-QUICK-CERTIFICATION.ps1" -NoPause %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo QUICK CERTIFICATION PASSED.
) else (
  echo QUICK CERTIFICATION FAILED. Review the SUMMARY.txt path printed above.
)
pause
exit /b %RC%
