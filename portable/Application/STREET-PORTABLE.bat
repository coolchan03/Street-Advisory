@echo off
setlocal EnableExtensions
set "ROOT=%~dp0"
set "SCRIPT=%ROOT%Street-Portable-Dashboard.ps1"
title Street Advisory - Portable and Transfer
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
set "EC=%ERRORLEVEL%"
if not "%EC%"=="0" pause
exit /b %EC%
