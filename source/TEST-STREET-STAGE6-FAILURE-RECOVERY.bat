@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\Street-Advisory-Core\tools\TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
