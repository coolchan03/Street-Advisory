@echo off
setlocal
set "SA_NEUTRAL_CWD=%TEMP%"
if "%SA_NEUTRAL_CWD%"=="" set "SA_NEUTRAL_CWD=%SystemRoot%"
cd /d "%SA_NEUTRAL_CWD%" >nul 2>&1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0REQUEST-STREET-STOP.ps1" -NoPause
exit /b %ERRORLEVEL%
