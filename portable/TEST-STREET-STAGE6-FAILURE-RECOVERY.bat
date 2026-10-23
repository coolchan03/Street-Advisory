@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1" -PortableRoot "%~dp0"
exit /b %ERRORLEVEL%