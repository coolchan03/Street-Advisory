@echo off
setlocal EnableExtensions
REM Uploads the Street Advisory CODE (no models, keys or personal data) to GitHub.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0PUBLISH-STREET-TO-GITHUB.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
