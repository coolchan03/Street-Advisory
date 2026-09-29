@echo off
setlocal EnableExtensions
REM Choose which model tier this computer uses from the next Street start.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0SET-STREET-MODEL-TIER.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
