@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\Street-Advisory-Core\tools\MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.ps1"
set "RC=%ERRORLEVEL%"
exit /b %RC%
