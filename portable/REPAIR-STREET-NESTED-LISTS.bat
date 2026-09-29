@echo off
setlocal EnableExtensions

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1
REM No labels/goto on purpose: they misbehave in cmd if line endings change.

set "PY=%~dp0Runtime\Python\python.exe"
set "SCRIPT=%~dp0REPAIR-STREET-NESTED-LISTS.py"

if not exist "%PY%" echo [ERROR] Bundled Python not found: %PY%
if not exist "%PY%" pause
if not exist "%PY%" exit /b 2
if not exist "%SCRIPT%" echo [ERROR] Repair script not found: %SCRIPT%
if not exist "%SCRIPT%" pause
if not exist "%SCRIPT%" exit /b 2

echo ===============================================================================
echo   Street Advisory: flatten lists left nested by the earlier value/Count repair
echo ===============================================================================
echo.
echo   Step 1 of 2: read-only scan -- nothing is changed yet.
echo.
"%PY%" "%SCRIPT%"
if errorlevel 1 echo [ERROR] The scan reported a problem. Nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

echo.
set "ANSWER="
set /p "ANSWER=Type Y and press Enter to repair these files with backups kept, or just press Enter to stop: "
if /i not "%ANSWER%"=="Y" echo   Stopped -- nothing was changed.
if /i not "%ANSWER%"=="Y" pause
if /i not "%ANSWER%"=="Y" exit /b 0

echo.
echo   Step 2 of 2: repairing, with a backup of every changed file...
echo.
"%PY%" "%SCRIPT%" --apply
if errorlevel 1 echo [ERROR] Some files failed verification and were restored from backup. Send the report file named above to Claude.
if errorlevel 1 pause
if errorlevel 1 exit /b 1
echo.
echo   Done. Send the report file named above to Claude if you want it checked.
pause
exit /b 0
