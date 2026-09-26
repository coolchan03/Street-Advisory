@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Street Advisory - Diet Comprehensive
set "DIET_NOPAUSE=0"
set "DIET_RETEST=0"
for %%A in (%*) do (
  if /I "%%~A"=="-NoPause" set "DIET_NOPAUSE=1"
  if /I "%%~A"=="-RetestLastFailures" set "DIET_RETEST=1"
)

set "PACKAGE_ROOT=%~dp0"
if "%PACKAGE_ROOT:~-1%"=="\" set "PACKAGE_ROOT=%PACKAGE_ROOT:~0,-1%"
set "CORE=%PACKAGE_ROOT%\app\Street-Advisory-Core"
set "CONTROLLER=%CORE%\RUN-STREET-DIET-COMPREHENSIVE.ps1"
set "STREET_DIET_SUBST_DRIVE="
set "STREET_DIET_CORE_LEN="

if "%DIET_RETEST%"=="1" (
  title Street Advisory - Retest Last Diet Failures
  echo ===============================================================================
  echo            STREET ADVISORY - RETEST LAST DIET FAILURES
  echo ===============================================================================
  echo This repair retest reruns only unresolved stages from the latest Diet summary
  echo plus the minimum prerequisites needed to make those results meaningful.
  echo It does NOT replace the final full Diet comprehensive certification.
) else (
  echo ===============================================================================
  echo                  STREET ADVISORY - DIET COMPREHENSIVE
  echo ===============================================================================
  echo This window is owned by the Diet certification launcher and will not silently
  echo disappear on controller failure. Child certification processes remain unattended.
)
echo.
echo [INFO] By default, certification automatically requests an orderly Street stop and waits up to 5 minutes for idle state.
echo [INFO] Use -PreserveActiveWork to prevent automatic stop requests.
echo.

if not exist "%CONTROLLER%" (
  echo [FAIL] Diet comprehensive controller is missing. Extract the complete Street Advisory package first.
  set "DIET_EXIT=2"
  goto :diet_finish
)
where powershell.exe >nul 2>&1
if errorlevel 1 (
  echo [FAIL] powershell.exe is unavailable or blocked by host policy.
  set "DIET_EXIT=2"
  goto :diet_finish
)

set "STREET_DIET_CORE_FOR_LENGTH=%CORE%"
for /f "usebackq delims=" %%L in (`powershell.exe -NoLogo -NoProfile -Command "[IO.Path]::GetFullPath($env:STREET_DIET_CORE_FOR_LENGTH).Length"`) do set "STREET_DIET_CORE_LEN=%%L"
set "STREET_DIET_CORE_FOR_LENGTH="
if defined STREET_DIET_CORE_LEN if %STREET_DIET_CORE_LEN% GTR 190 call :diet_enable_short_path

echo [INFO] Controller: %CONTROLLER%
echo [INFO] Starting Diet certification bootstrap...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CONTROLLER%" %*
set "DIET_EXIT=%ERRORLEVEL%"

:diet_finish
echo.
echo [INFO] Diet controller exit code: %DIET_EXIT%
if "%DIET_EXIT%"=="4" (
  echo [BLOCKED] Diet certification could not obtain exclusive idle state; the safe-stop/wait window expired or -PreserveActiveWork disabled automatic stopping.
  echo [INFO] Default launch already requests the coordinated safe stop. Use -WaitForIdleMinutes ^<0-30^> to adjust the bound or -PreserveActiveWork to opt out.
) else if not "%DIET_EXIT%"=="0" (
  echo [FAIL] Diet certification did not complete successfully.
  if exist "%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt" (
    echo [INFO] Latest crash receipt: %LOCALAPPDATA%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt
    echo -------------------------------------------------------------------------------
    type "%LOCALAPPDATA%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt"
    echo -------------------------------------------------------------------------------
  ) else if exist "%TEMP%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt" (
    echo [INFO] Latest crash receipt: %TEMP%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt
    echo -------------------------------------------------------------------------------
    type "%TEMP%\StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt"
    echo -------------------------------------------------------------------------------
  ) else (
    echo [WARN] No crash receipt was found. The native PowerShell error above is authoritative.
  )
)
if "%DIET_EXIT%"=="0" if "%DIET_RETEST%"=="1" echo [PASS] Failed-stage repair retest finished without an unresolved selected stage. Run the full Diet comprehensive exam once the repair loop is green.
if defined STREET_DIET_SUBST_DRIVE (
  subst %STREET_DIET_SUBST_DRIVE% /d >nul 2>&1
  if errorlevel 1 (
    echo [WARN] Temporary short-path drive %STREET_DIET_SUBST_DRIVE% could not be removed automatically.
  ) else (
    echo [INFO] Temporary short-path drive %STREET_DIET_SUBST_DRIVE% removed.
  )
)
if "%DIET_NOPAUSE%"=="0" (
  echo.
  echo Press any key to close this Diet certification window.
  pause >nul
)
exit /b %DIET_EXIT%

:diet_enable_short_path
echo [INFO] Deep extraction path detected ^(Street-Advisory-Core length=%STREET_DIET_CORE_LEN%^). Creating a temporary short-path drive for certification.
for %%D in (Z Y X W V U T S R Q P O N M L K J I H G F E D) do call :diet_try_subst %%D
if defined STREET_DIET_SUBST_DRIVE (
  echo [PASS] Certification source path shortened through %STREET_DIET_SUBST_DRIVE% without copying or modifying package bytes.
) else (
  echo [WARN] No temporary short-path drive could be created. Package verification will retain its fail-closed path-depth check.
)
exit /b 0

:diet_try_subst
if defined STREET_DIET_SUBST_DRIVE exit /b 0
if exist %1:\ exit /b 0
subst %1: "%PACKAGE_ROOT%" >nul 2>&1
if errorlevel 1 exit /b 0
if not exist %1:\app\Street-Advisory-Core\RUN-STREET-DIET-COMPREHENSIVE.ps1 (
  subst %1: /d >nul 2>&1
  exit /b 0
)
set "STREET_DIET_SUBST_DRIVE=%1:"
set "CORE=%1:\app\Street-Advisory-Core"
set "CONTROLLER=%CORE%\RUN-STREET-DIET-COMPREHENSIVE.ps1"
exit /b 0
