@echo off
setlocal EnableExtensions
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ADD-OR-CHANGE-STREET-MODEL.ps1"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo MODEL MANAGER FAILED. Exit code %RC%.
)
echo.
pause
exit /b %RC%
