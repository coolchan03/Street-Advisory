@echo off
setlocal
set "ROOT=%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ROOT%app\Street-Advisory-Core\tools\SETUP-STREET-OPENCLAW-PLUGINS.ps1" -PackageRoot "%ROOT%"
set "RC=%ERRORLEVEL%"
pause
exit /b %RC%
