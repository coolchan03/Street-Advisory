@echo off
setlocal
title Street Advisory - Stage 2 Ollama Ownership Proof
cd /d "%~dp0"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\Street-Advisory-Core\tools\TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1"
set "rc=%ERRORLEVEL%"
echo.
pause
exit /b %rc%
