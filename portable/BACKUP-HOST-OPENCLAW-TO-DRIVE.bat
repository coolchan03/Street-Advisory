@echo off
setlocal EnableExtensions

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0ENSURE-STREET-STOPPED.ps1"
if errorlevel 1 echo [ERROR] Street Advisory could not be stopped -- nothing was changed.
if errorlevel 1 pause
if errorlevel 1 exit /b 1

REM One-time safety copy: pulls everything the knowledge sync does NOT cover
REM (agent databases, workspace libraries, MEMORY files) from this Windows
REM profile onto the flash drive, so the host copy can be deleted afterward
REM with nothing lost. Read-only on the host side -- nothing on C: is changed.
REM Note: this also copies any OpenClaw credential/auth files in that folder
REM onto the drive (unencrypted, same as the rest of the drive).
REM No labels/goto on purpose: they misbehave in cmd if line endings change.

set "SRC_OC=%USERPROFILE%\.openclaw"
set "SRC_SA=%LOCALAPPDATA%\StreetAdvisoryAI"
set "DEST=%~dp0HostArchive\%COMPUTERNAME%"
set "LOG=%~dp0PortableDiagnostics\startup\HOST-BACKUP-LATEST.txt"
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
echo   Skipped on purpose: npm plugin installs and node_modules, which are
echo   downloadable code rather than knowledge, StreetAdvisoryAI\work, which
echo   only holds throwaway per-launch scratch sessions, and raw search-engine
echo   dumps named search-*-raw.json.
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
echo ===============================================================================
echo   RESULT: %RESULT%   robocopy codes: openclaw=%RC1% streethome=%RC2%
echo   Robocopy codes below 8 mean success: 1 = files copied, 0 = nothing new.
if "%RESULT%"=="PASS" echo   Everything is now on the drive under: %DEST%
if "%RESULT%"=="PASS" echo   It is safe to delete %SRC_OC% once you are satisfied.
if "%RESULT%"=="FAIL" echo   Some files could not be copied -- do NOT delete anything yet.
if "%RESULT%"=="FAIL" echo   Send this log to Claude: %LOG%
echo ===============================================================================
pause
if "%RESULT%"=="FAIL" exit /b 2
exit /b 0
