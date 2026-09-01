@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0REQUEST-STREET-STOP.ps1" -NoPause
exit /b %ERRORLEVEL%
