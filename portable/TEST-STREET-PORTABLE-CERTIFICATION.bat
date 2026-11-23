@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Portable Certification
set "SCRIPT=%~dp0Application\tools\TEST-STREET-PORTABLE-CERTIFICATION.ps1"
if not exist "%SCRIPT%" (
  echo [ERROR] Missing Street test: "%SCRIPT%"
  if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
  exit /b 2
)
echo Running Portable Certification on P:...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" 
set "RC=%ERRORLEVEL%"
echo Portable Certification completed with exit code %RC%.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
