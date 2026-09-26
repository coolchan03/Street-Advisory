@echo off
setlocal EnableExtensions
set "SA_NEUTRAL_CWD=%TEMP%"
if "%SA_NEUTRAL_CWD%"=="" set "SA_NEUTRAL_CWD=%SystemRoot%"
cd /d "%SA_NEUTRAL_CWD%" >nul 2>&1
set "DASH=%~dp0Street-Advisory-Dashboard.ps1"
set "STREET_ADVISORY_DASH=%DASH%"
title Street Advisory AI

if not "%STREET_ADVISORY_HOME%"=="" (
  set "STARTLOGROOT=%STREET_ADVISORY_HOME%\dashboard\startup-logs"
) else if "%LOCALAPPDATA%"=="" (
  set "STARTLOGROOT=%TEMP%\StreetAdvisoryAI\dashboard\startup-logs"
) else (
  set "STARTLOGROOT=%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\startup-logs"
)
if not exist "%STARTLOGROOT%" mkdir "%STARTLOGROOT%" >nul 2>&1
set "STARTLOG=%STARTLOGROOT%\startup-latest.log"
set "STREET_ADVISORY_STARTLOG=%STARTLOG%"
if exist "%STARTLOG%" del /q "%STARTLOG%" >nul 2>&1

if not exist "%DASH%" (
  echo Missing dashboard script: %DASH%
  >"%STARTLOG%" echo Missing dashboard script: %DASH%
  echo Startup log: %STARTLOG%
  pause
  exit /b 1
)

where powershell.exe >nul 2>&1
if errorlevel 1 (
  echo Windows PowerShell was not found on PATH.
  >"%STARTLOG%" echo Windows PowerShell was not found on PATH.
  echo Startup log: %STARTLOG%
  pause
  exit /b 1
)

:RUN_DASHBOARD
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "& { try { & $env:STREET_ADVISORY_DASH } catch { $detail = ('Street Advisory dashboard startup failed.' + [Environment]::NewLine + 'Time: ' + (Get-Date).ToString('o') + [Environment]::NewLine + 'Dashboard: ' + $env:STREET_ADVISORY_DASH + [Environment]::NewLine + [Environment]::NewLine + ($_ | Format-List * -Force | Out-String)); [System.IO.File]::WriteAllText($env:STREET_ADVISORY_STARTLOG,$detail,(New-Object System.Text.UTF8Encoding($false))); Write-Host ''; Write-Host 'STREET ADVISORY STARTUP FAILED' -ForegroundColor Red; Write-Host $detail -ForegroundColor Red; exit 1 } }"
set "EC=%ERRORLEVEL%"
if "%EC%"=="75" (
  echo Learner changed successfully. Restarting Street Advisory dashboard...
  goto RUN_DASHBOARD
)
if not "%EC%"=="0" (
  echo.
  echo Street Advisory exited with code %EC%.
  echo Startup log: %STARTLOG%
  if exist "%STARTLOG%" (
    echo.
    type "%STARTLOG%"
  )
  echo.
  pause
)
exit /b %EC%
