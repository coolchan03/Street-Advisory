@echo off
setlocal EnableExtensions
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%STREET_ROOT%\ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

REM Optional safety archive of this PC's Street/OpenClaw state onto the flash drive.
set "SRC_OC=%USERPROFILE%\.openclaw"
set "SRC_SA=%LOCALAPPDATA%\StreetAdvisoryAI"
set "DEST=%STREET_ROOT%\HostArchive\%COMPUTERNAME%"
set "LOG=%STREET_ROOT%\PortableDiagnostics\startup\HOST-BACKUP-LATEST.txt"
set "RC1=not run"
set "RC2=not run"
set "RESULT=PASS"

echo ===============================================================================
echo   Backing up this PC's Street Advisory / OpenClaw data onto the drive
echo ===============================================================================
echo   From: %SRC_OC%
echo         %SRC_SA%
echo   To:   %DEST%
echo.
echo   Throwaway work sessions, npm/node_modules and raw search dumps are skipped.
echo.

if not exist "%DEST%" mkdir "%DEST%"
if exist "%LOG%" del "%LOG%"

if not exist "%SRC_OC%" echo [1/2] %SRC_OC% not found -- nothing to copy.
if exist "%SRC_OC%" echo [1/2] Copying OpenClaw profile data...
if exist "%SRC_OC%" robocopy "%SRC_OC%" "%DEST%\openclaw" /E /COPY:DAT /XJ /R:1 /W:1 /NP /NDL /XD npm node_modules /LOG+:"%LOG%" /TEE
if exist "%SRC_OC%" set "RC1=%ERRORLEVEL%"
if exist "%SRC_OC%" if errorlevel 8 set "RESULT=FAIL"

if not exist "%SRC_SA%" echo [2/2] %SRC_SA% not found -- nothing to copy.
if exist "%SRC_SA%" echo [2/2] Copying Street Advisory host home...
if exist "%SRC_SA%" robocopy "%SRC_SA%" "%DEST%\StreetAdvisoryAI" /E /COPY:DAT /XJ /R:1 /W:1 /NP /NDL /XD "%SRC_SA%\work" node_modules /XF search-*-raw.json /LOG+:"%LOG%" /TEE
if exist "%SRC_SA%" set "RC2=%ERRORLEVEL%"
if exist "%SRC_SA%" if errorlevel 8 set "RESULT=FAIL"

echo.
echo RESULT: %RESULT%   robocopy codes: openclaw=%RC1% streethome=%RC2%
echo Log: %LOG%
pause
if "%RESULT%"=="FAIL" exit /b 2
exit /b 0
