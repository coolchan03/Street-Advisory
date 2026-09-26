@echo off
setlocal EnableExtensions
title Street Advisory v20.7 - Fix Q5 GPU at 50K
cd /d "%~dp0"
echo ================================================================
echo STREET ADVISORY v20.7 - Q5 GPU FIX / 50K PREWARM
echo ================================================================
echo Keeps context at 50,000 and uses the proven GPU restart/prewarm path.
echo Mixed CPU/GPU allocation such as about 20%% CPU / 80%% GPU is valid.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-OLLAMA-Q5-GPU-50K.ps1" -RestartAndPrewarm
set "EC=%ERRORLEVEL%"
echo.
if "%EC%"=="0" (echo GPU fix/prewarm completed.) else (echo GPU fix/prewarm returned exit code %EC%.)
pause
exit /b %EC%
