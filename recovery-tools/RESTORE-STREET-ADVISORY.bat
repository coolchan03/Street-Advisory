@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
title Street Advisory Recovery Center
set "TOOLROOT=%~dp0"
set "WORKSPACE=%TOOLROOT%"
if not exist "%WORKSPACE%rebuilt-portable\Application\" (
  for %%I in ("%TOOLROOT%..\..") do set "CANDIDATE=%%~fI\"
  if exist "!CANDIDATE!rebuilt-portable\Application\" if exist "!CANDIDATE!github\" set "WORKSPACE=!CANDIDATE!"
)
set "ENGINE=%TOOLROOT%Street-Advisory-Recovery.ps1"
set "LOGDIR=%WORKSPACE%logs"
if not exist "%LOGDIR%" mkdir "%LOGDIR%" >nul 2>nul

if not exist "%ENGINE%" (
  echo.
  echo ERROR: Recovery engine is missing:
  echo   %ENGINE%
  echo.
  pause
  exit /b 2
)

:MENU
cls
echo ================================================================================
echo                         STREET ADVISORY RECOVERY
echo ================================================================================
echo.
echo Source of truth:
echo   - GitHub private repo coolchan03/Street-Advisory, v25.9 baseline
echo   - Reconstructed post-GitHub fixes staged on C:
echo.
echo Safety rules built into this recovery:
echo   - Never deploy to C:
echo   - Refuse unhealthy or not-ready volumes
echo   - Refuse FAT32 because DeepSeek is larger than 4 GB
echo   - Build and validate on C: before writing to removable storage
echo   - One controlled deployment copy; no repeated 19 GB / 78k-file target scans
echo   - Keep prior Street folder instead of deleting it during replacement
echo   - Back up irreplaceable Street data separately from models/runtimes/caches
echo.
echo [1] Show reconstruction and drive status
echo [2] Lightweight check of finished appliance image on C:
echo [3] Deploy appliance to a healthy replacement drive
echo [4] Back up StreetAdvisoryData + code from a deployed drive
echo [5] Start Street Advisory from a deployed drive
echo [6] Missing-assets / preparation status
echo [7] Save reconstructed code to GitHub recovery branch
echo [8] Open recovery folder
echo [9] Show latest recovery log files
echo [Q] Quit
echo.
set /p "CHOICE=Choose an option: "
if /i "%CHOICE%"=="1" goto STATUS
if /i "%CHOICE%"=="2" goto VERIFY
if /i "%CHOICE%"=="3" goto DEPLOY
if /i "%CHOICE%"=="4" goto BACKUP
if /i "%CHOICE%"=="5" goto START
if /i "%CHOICE%"=="6" goto PREPARE
if /i "%CHOICE%"=="7" goto GITSAVE
if /i "%CHOICE%"=="8" goto OPENFOLDER
if /i "%CHOICE%"=="9" goto LOGS
if /i "%CHOICE%"=="Q" goto END
goto MENU

:STATUS
call :RUN_ENGINE Status
goto AFTER

:VERIFY
call :RUN_ENGINE VerifyStage
goto AFTER

:DEPLOY
cls
echo ================================================================================
echo DEPLOY RECONSTRUCTED STREET ADVISORY
echo ================================================================================
echo.
echo Enter only the replacement drive LETTER.
echo Example: E
echo.
echo The recovery engine will independently verify:
echo   * volume health = Healthy
echo   * operational status = OK
echo   * filesystem = NTFS or exFAT
echo   * enough free space for the complete appliance + reserve
echo   * staged appliance is complete before copying
echo.
set /p "DRIVE=Replacement drive letter: "
if "%DRIVE%"=="" goto MENU
call :RUN_ENGINE_WITH_DRIVE Deploy "%DRIVE%"
goto AFTER

:BACKUP
cls
echo ================================================================================
echo BACK UP IRREPLACEABLE STREET DATA
echo ================================================================================
echo.
echo This copies StreetAdvisoryData and reconstructed application code to:
echo   %%USERPROFILE%%\Street-Advisory-Backups
echo.
echo Large replaceable Ollama models, runtimes and caches are intentionally excluded.
echo.
set /p "DRIVE=Street drive letter: "
if "%DRIVE%"=="" goto MENU
call :RUN_ENGINE_WITH_DRIVE Backup "%DRIVE%"
goto AFTER

:START
cls
echo ================================================================================
echo START RECOVERED STREET ADVISORY
echo ================================================================================
echo.
set /p "DRIVE=Street drive letter: "
if "%DRIVE%"=="" goto MENU
call :RUN_ENGINE_WITH_DRIVE Start "%DRIVE%"
goto AFTER

:PREPARE
call :RUN_ENGINE Prepare
goto AFTER

:GITSAVE
cls
echo ================================================================================
echo SAVE RECONSTRUCTED CODE TO GITHUB
echo ================================================================================
echo.
echo This creates/updates:
echo   recovery/post-drive-loss-20261002
echo.
echo The clean main branch remains the v25.9 baseline.
echo Runtime binaries, models, credentials, caches and learned private data are NOT pushed.
echo.
choice /c YN /n /m "Continue? [Y/N]: "
if errorlevel 2 goto MENU
call :RUN_ENGINE GitSnapshot
goto AFTER

:OPENFOLDER
start "" "%WORKSPACE%"
goto MENU

:LOGS
cls
echo ================================================================================
echo RECOVERY LOGS
echo ================================================================================
echo.
if not exist "%LOGDIR%" (
  echo No log directory exists yet.
) else (
  dir /b /o-d "%LOGDIR%"
)
goto AFTER

:RUN_ENGINE
set "ACTION=%~1"
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ENGINE%" -Action "%ACTION%" -RecoveryRoot "%WORKSPACE%"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Recovery action returned error code %RC%.
)
exit /b %RC%

:RUN_ENGINE_WITH_DRIVE
set "ACTION=%~1"
set "TARGET=%~2"
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%ENGINE%" -Action "%ACTION%" -TargetDrive "%TARGET%" -RecoveryRoot "%WORKSPACE%"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Recovery action returned error code %RC%.
)
exit /b %RC%

:AFTER
echo.
pause
goto MENU

:END
endlocal
exit /b 0
