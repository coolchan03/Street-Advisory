@echo off
setlocal EnableExtensions

set "SCRIPT=%~dp0START-STREET-PORTABLE.ps1"

if not exist "%SCRIPT%" (
    echo.
    echo ===============================================================================
    echo                  STREET ADVISORY PORTABLE STARTUP FAILED
    echo ===============================================================================
    echo [ERROR] PowerShell launcher is missing:
    echo         %SCRIPT%
    echo.
    echo The window is being held open so this failure can be read.
    pause
    exit /b 2
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
    echo.
    echo ===============================================================================
    echo              STREET ADVISORY PORTABLE STARTUP FAILED - EXIT %RC%
    echo ===============================================================================
    if exist "%~dp0PortableDiagnostics\startup\LATEST.txt" (
        echo Latest diagnostic: %~dp0PortableDiagnostics\startup\LATEST.txt
        echo -------------------------------------------------------------------------------
        type "%~dp0PortableDiagnostics\startup\LATEST.txt"
        echo -------------------------------------------------------------------------------
    ) else (
        echo No startup diagnostic file was available.
    )
    echo.
    echo The window is being held open so the failure can be read.
    echo Copy the Error line or LATEST.txt contents for diagnosis.
    if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
)

exit /b %RC%
