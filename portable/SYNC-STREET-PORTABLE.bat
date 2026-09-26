@echo off
setlocal EnableExtensions

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

set "SCRIPT=%~dp0SYNC-STREET-PORTABLE.ps1"

if not exist "%SCRIPT%" (
    echo.
    echo [ERROR] Sync script is missing:
    echo         %SCRIPT%
    echo.
    pause
    exit /b 2
)

echo This performs a REAL knowledge sync: governed merge of Street's knowledge
echo bundles between this PC's Windows profile and the drive. Nothing is
echo deleted on either side.
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -KnowledgeOnly -HostStreetHome "%LOCALAPPDATA%\StreetAdvisoryAI" -NoPause
set "RC=%ERRORLEVEL%"

echo.
echo ===============================================================================
echo   Exit code: %RC%
echo ===============================================================================
pause
exit /b %RC%
