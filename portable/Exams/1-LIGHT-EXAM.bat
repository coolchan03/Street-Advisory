@echo off
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
title Street Advisory - Light Exam

echo ===============================================================================
echo                         STREET ADVISORY - LIGHT EXAM
echo ===============================================================================
echo Target: about 2-5 minutes.
echo Purpose: fast sanity / source / routing / portability regression gate.
echo This LIGHT tier does NOT run live model, chat, or web certification.
echo ===============================================================================
echo.

if not exist "%STREET_ROOT%\Application\TEST-STREET-FOCUSED.bat" (
  echo [ERROR] Light exam engine is missing:
  echo         %STREET_ROOT%\Application\TEST-STREET-FOCUSED.bat
  pause
  exit /b 2
)

call "%STREET_ROOT%\Application\TEST-STREET-FOCUSED.bat" %*
exit /b %ERRORLEVEL%
