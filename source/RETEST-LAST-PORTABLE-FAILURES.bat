@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Street Advisory - Retest Last Portable Failures F102
echo ===============================================================================
echo             STREET ADVISORY - RETEST LAST PORTABLE FAILURES F102
echo ===============================================================================
echo This retest reads the last portable diagnostic receipt and reruns only
echo unresolved portable stages plus their exact prerequisites.
echo It is not a substitute for the final Super Comprehensive Overnight exam.
echo.
set "PACKAGE_ROOT=%~dp0"
if "%PACKAGE_ROOT:~-1%"=="\" set "PACKAGE_ROOT=%PACKAGE_ROOT:~0,-1%"
set "CORE_ROOT=%PACKAGE_ROOT%\app\Street-Advisory-Core"
if not exist "%CORE_ROOT%\tools\RUN-STREET-PORTABLE-DIAGNOSTIC.ps1" (
    echo [FAIL] F102 portable diagnostic controller is missing.
    pause
    exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\RUN-STREET-PORTABLE-DIAGNOSTIC.ps1" -RetestLastFailures -NoPause %*
set "RET=%ERRORLEVEL%"
echo.
if "%RET%"=="0" echo [PASS] Last portable failures and prerequisites now pass.
if not "%RET%"=="0" echo [FAIL] One or more focused portable retest targets remain unresolved. See PORTABLE-FAILURES-LATEST.txt.
echo.
pause
exit /b %RET%
