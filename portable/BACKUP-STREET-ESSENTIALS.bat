@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - P-drive Essential Backup
if /i not "%~d0"=="P:" (
  echo [ERROR] Refusing backup outside P:.
  pause
  exit /b 3
)
set "ROOT=%~dp0"
REM Destination is a sibling folder on P:, never the Windows user profile.
set "DEST=%ROOT%..\Street Advisory-Backups\Latest"
echo Backing up Street knowledge and application ONLY on P:...
echo Destination: "%DEST%"
if not exist "%DEST%" mkdir "%DEST%"
if not exist "%DEST%" (
  echo [ERROR] Could not create P: backup destination.
  pause
  exit /b 2
)
REM /E preserves existing backup data; do not mirror or delete prior files.
robocopy "%ROOT%StreetAdvisoryData" "%DEST%\StreetAdvisoryData" /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NFL /NDL /NP
set "RC=%ERRORLEVEL%"
if %RC% GEQ 8 goto BACKUP_FAILED
robocopy "%ROOT%Application" "%DEST%\Application" /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NFL /NDL /NP
set "RC=%ERRORLEVEL%"
if %RC% GEQ 8 goto BACKUP_FAILED
if exist "%ROOT%portable-runtime.json" copy /y "%ROOT%portable-runtime.json" "%DEST%\portable-runtime.json" >nul 2>nul
> "%DEST%\BACKUP-TIMESTAMP.txt" echo %DATE% %TIME%
echo Backup complete. Models and OpenClaw private credentials were excluded.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b 0
:BACKUP_FAILED
echo [ERROR] Backup failed with copy exit %RC%. Existing backup not deleted.
if /i not "%STREET_ADVISORY_UNATTENDED_LAUNCH%"=="1" pause
exit /b %RC%
