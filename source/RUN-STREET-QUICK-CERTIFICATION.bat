@echo off
setlocal
cd /d "%~dp0"
set "CORE=%~dp0app\Street-Advisory-Core"
if not exist "%CORE%\RUN-STREET-QUICK-CERTIFICATION.ps1" (
  echo [FAIL] Quick-certification controller is missing:
  echo        %CORE%\RUN-STREET-QUICK-CERTIFICATION.ps1
  pause
  exit /b 2
)
call "%CORE%\RUN-STREET-QUICK-CERTIFICATION.bat" %*
exit /b %ERRORLEVEL%
