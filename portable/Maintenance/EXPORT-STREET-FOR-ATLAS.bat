@echo off
setlocal EnableExtensions
REM Optional maintenance tool: zip what Street learned so Atlas can import it. Read-only on the drive.
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
set "PY=%STREET_ROOT%\Runtime\Python\python.exe"
set "SCRIPT=%~dp0EXPORT-STREET-FOR-ATLAS.py"
if not exist "%PY%" echo [ERROR] Bundled Python not found: %PY%
if not exist "%PY%" pause
if not exist "%PY%" exit /b 2
if not exist "%SCRIPT%" echo [ERROR] Script not found: %SCRIPT%
if not exist "%SCRIPT%" pause
if not exist "%SCRIPT%" exit /b 2

echo ===============================================================================
echo   Exporting Street Advisory's knowledge for Atlas
echo ===============================================================================
echo.
"%PY%" "%SCRIPT%" "%STREET_ROOT%"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" echo   Done. Copy the zip from the Exports folder to your phone or PC, then open it in Atlas: Teach AI, Bring in Street Advisory.
if not "%RC%"=="0" echo   Finished with a problem -- see the message above.
pause
exit /b %RC%
