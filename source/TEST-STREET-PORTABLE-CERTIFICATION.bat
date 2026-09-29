@echo off
setlocal
set "SCRIPT=%~dp0Application\tools\TEST-STREET-PORTABLE-CERTIFICATION.ps1"
if not exist "%SCRIPT%" set "SCRIPT=%~dp0app\Street-Advisory-Core\tools\TEST-STREET-PORTABLE-CERTIFICATION.ps1"
if not exist "%SCRIPT%" (
  echo [FAIL] Final portable certification tool is missing.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
