@echo off
setlocal
set "SCRIPT=%~dp0Application\tools\TEST-STREET-PORTABLE-CERTIFICATION.ps1"
if not exist "%SCRIPT%" (
  echo [FAIL] Final portable certification tool is missing from Application\tools.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
exit /b %ERRORLEVEL%