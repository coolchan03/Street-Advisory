@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-STREET-STAGE5-CROSS-HOST.ps1" -PortableRoot "%~dp0"
exit /b %ERRORLEVEL%