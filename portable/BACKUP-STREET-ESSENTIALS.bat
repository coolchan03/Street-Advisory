@echo off
setlocal
set "ROOT=%~dp0"
set "DEST=%USERPROFILE%\Street-Advisory-Backups\Latest"
echo Backing up irreplaceable Street Advisory data to "%DEST%"...
if not exist "%DEST%" mkdir "%DEST%"
robocopy "%ROOT%StreetAdvisoryData" "%DEST%\StreetAdvisoryData" /MIR /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NP
set "RC=%ERRORLEVEL%"
if %RC% GTR 7 (
  echo BACKUP FAILED with robocopy code %RC%.
  exit /b %RC%
)
robocopy "%ROOT%Application" "%DEST%\Application" /MIR /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NP
copy /y "%ROOT%portable-runtime.json" "%DEST%\portable-runtime.json" >nul 2>nul
> "%DEST%\BACKUP-TIMESTAMP.txt" echo %DATE% %TIME%
echo Backup complete.
echo Models, runtimes, caches and OpenClaw credentials are intentionally excluded.
exit /b 0