@echo off
setlocal EnableExtensions
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
title Street Advisory - Install Brave + Tavily Search

echo ===============================================================================
echo                 STREET ADVISORY - BRAVE + TAVILY INSTALLER
echo ===============================================================================
echo.
echo This installs the official OpenClaw Brave and Tavily search plugins.
echo Your API keys are entered into masked PowerShell prompts.
echo They are NOT stored in this BAT file or a plaintext pending-key file.
echo.
echo Press Ctrl+C now to cancel, or press any key to continue.
pause >nul

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0INSTALL-BRAVE-TAVILY-SEARCH.ps1"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" echo Brave + Tavily installer completed successfully.
if not "%RC%"=="0" echo Installer failed with exit code %RC%. Review the message above.
pause
exit /b %RC%
