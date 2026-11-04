@echo off
setlocal EnableExtensions
set "SCRIPT=%~dp0WATCH-STREET-LEARNING.ps1"
if not exist "%SCRIPT%" (
  echo Missing watch script: %SCRIPT%
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
if errorlevel 1 pause
