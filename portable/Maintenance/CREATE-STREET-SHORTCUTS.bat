@echo off
setlocal EnableExtensions
echo Creating shortcuts for Street and the tools on this drive...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0CREATE-STREET-SHORTCUTS.ps1" %*
if errorlevel 1 echo [ERROR] No shortcuts were created.
echo.
echo Open the Shortcuts folder on the drive to use them (or re-run with -Desktop to copy them to your Desktop).
pause
