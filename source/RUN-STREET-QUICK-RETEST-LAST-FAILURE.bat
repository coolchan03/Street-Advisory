@echo off
setlocal
cd /d "%~dp0"
set "CORE=%~dp0app\Street-Advisory-Core"
if not exist "%CORE%\RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat" (
  echo [FAIL] Focused quick-retest launcher is missing:
  echo        %CORE%\RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat
  pause
  exit /b 2
)
call "%CORE%\RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat" %*
exit /b %ERRORLEVEL%
