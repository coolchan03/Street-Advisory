@echo off
setlocal
set "ROOT=%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ROOT%app\Street-Advisory-Core\tools\TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo Stage 3 verification completed.) else (echo Stage 3 verification failed with exit code %RC%.)
pause
exit /b %RC%
