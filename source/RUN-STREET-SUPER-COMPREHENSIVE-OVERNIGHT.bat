@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "PACKAGE_ROOT=%~dp0"
if "%PACKAGE_ROOT:~-1%"=="\" set "PACKAGE_ROOT=%PACKAGE_ROOT:~0,-1%"
set "CORE=%PACKAGE_ROOT%\app\Street-Advisory-Core"
set "SUPER_LAUNCHER=%CORE%\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat"
set "STREET_SUPER_SUBST_DRIVE="
set "STREET_SUPER_CORE_LEN="

where powershell.exe >nul 2>&1
if not errorlevel 1 (
  set "STREET_SUPER_CORE_FOR_LENGTH=%CORE%"
  for /f "usebackq delims=" %%L in (`powershell.exe -NoLogo -NoProfile -Command "[IO.Path]::GetFullPath($env:STREET_SUPER_CORE_FOR_LENGTH).Length"`) do set "STREET_SUPER_CORE_LEN=%%L"
  set "STREET_SUPER_CORE_FOR_LENGTH="
)
if defined STREET_SUPER_CORE_LEN if %STREET_SUPER_CORE_LEN% GTR 190 call :super_enable_short_path

call "%SUPER_LAUNCHER%" %*
set "SUPER_ROOT_EXIT=%ERRORLEVEL%"
if defined STREET_SUPER_SUBST_DRIVE (
  subst %STREET_SUPER_SUBST_DRIVE% /d >nul 2>&1
  if errorlevel 1 (
    echo [WARN] Temporary short-path drive %STREET_SUPER_SUBST_DRIVE% could not be removed automatically.
  ) else (
    echo [INFO] Temporary short-path drive %STREET_SUPER_SUBST_DRIVE% removed.
  )
)
exit /b %SUPER_ROOT_EXIT%

:super_enable_short_path
echo [INFO] Deep extraction path detected ^(Street-Advisory-Core length=%STREET_SUPER_CORE_LEN%^). Creating a temporary short-path drive for certification.
for %%D in (Z Y X W V U T S R Q P O N M L K J I H G F E D) do call :super_try_subst %%D
if defined STREET_SUPER_SUBST_DRIVE (
  echo [PASS] Certification source path shortened through %STREET_SUPER_SUBST_DRIVE% without copying or modifying package bytes.
) else (
  echo [WARN] No temporary short-path drive could be created. Package verification will retain its fail-closed path-depth check.
)
exit /b 0

:super_try_subst
if defined STREET_SUPER_SUBST_DRIVE exit /b 0
if exist %1:\ exit /b 0
subst %1: "%PACKAGE_ROOT%" >nul 2>&1
if errorlevel 1 exit /b 0
if not exist %1:\app\Street-Advisory-Core\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat (
  subst %1: /d >nul 2>&1
  exit /b 0
)
set "STREET_SUPER_SUBST_DRIVE=%1:"
set "CORE=%1:\app\Street-Advisory-Core"
set "SUPER_LAUNCHER=%CORE%\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat"
exit /b 0
