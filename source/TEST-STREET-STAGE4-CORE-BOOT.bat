@echo off
setlocal
set "ROOT=%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ROOT%app\Street-Advisory-Core\tools\TEST-STREET-STAGE4-CORE-BOOT.ps1"
set "RC=%ERRORLEVEL%"
pause
exit /b %RC%
