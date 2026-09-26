@echo off
setlocal
set "SCRIPT=%~dp0app\Street-Advisory-Core\tools\TEST-STREET-STAGE5-CROSS-HOST.ps1"
if not exist "%SCRIPT%" (
  echo [FAIL] Stage 5 verifier is missing: %SCRIPT%
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" echo Stage 5 returned exit code %RC%.
pause
exit /b %RC%
