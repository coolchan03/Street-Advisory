@echo off
setlocal
cd /d "%TEMP%"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0RUN-STREET-v21.0-CHANGES-RETEST.ps1" -NoPause
set EC=%ERRORLEVEL%
echo.
if not "%EC%"=="0" echo v21 changes/errors retest failed with exit code %EC%.
pause
exit /b %EC%
