@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Street Advisory - One Click Portable Start F83 AUTO REMEDIATED

cls
echo ===========================================================================
echo            STREET ADVISORY - ONE CLICK PORTABLE START F83 AUTO REMEDIATED
echo ===========================================================================
echo.
echo This launcher verifies F83 AUTO REMEDIATED, proves the intended USB identity before writing,
echo repairs/certifies the control layer, clears only known Ollama conflicts,
echo checks required ports, and opens Street. If an ordinary portable stage fails, F102
echo continues with a bounded diagnostic sweep and writes one failed-stage retest receipt.
echo.

set "PACKAGE_ROOT=%~dp0"
if "%PACKAGE_ROOT:~-1%"=="\" set "PACKAGE_ROOT=%PACKAGE_ROOT:~0,-1%"
set "CORE_ROOT=%PACKAGE_ROOT%\app\Street-Advisory-Core"
if not exist "%CORE_ROOT%\tools\VERIFY-STREET-RELEASE-PACKAGE.ps1" goto :PACKAGE_FAIL
if not exist "%CORE_ROOT%\tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1" goto :PACKAGE_FAIL
if not exist "%CORE_ROOT%\tools\TEST-STREET-PORTABLE.ps1" goto :PACKAGE_FAIL
if not exist "%CORE_ROOT%\tools\RESOLVE-STREET-PORTABLE-ROOT.ps1" goto :PACKAGE_FAIL
if not exist "%CORE_ROOT%\tools\PREPARE-STREET-PORTABLE-HOST.ps1" goto :PACKAGE_FAIL
if not exist "%CORE_ROOT%\tools\RUN-STREET-PORTABLE-DIAGNOSTIC.ps1" goto :PACKAGE_FAIL

where powershell.exe >nul 2>&1
if errorlevel 1 goto :POWERSHELL_FAIL
if not defined TEMP goto :TEMP_FAIL
set "LAUNCH_TEMP_DIR=%TEMP%\StreetAdvisory-OneClick-%RANDOM%-%RANDOM%"
mkdir "%LAUNCH_TEMP_DIR%" >nul 2>&1
if not exist "%LAUNCH_TEMP_DIR%\" goto :TEMP_FAIL
>"%LAUNCH_TEMP_DIR%\.street-oneclick-temp" echo Street Advisory one-click owned scratch 2>nul
set "TEMP_PROBE=%LAUNCH_TEMP_DIR%\probe.tmp"
>"%TEMP_PROBE%" echo Street Advisory temp preflight 2>nul
if errorlevel 1 goto :TEMP_FAIL
if not exist "%TEMP_PROBE%" goto :TEMP_FAIL
del "%TEMP_PROBE%" >nul 2>&1
if exist "%TEMP_PROBE%" goto :TEMP_FAIL
set "TEMP_PROBE="

echo [PASS] F83 AUTO REMEDIATED package root: %PACKAGE_ROOT%

echo.
echo [STEP] Verifying the extracted F83 AUTO REMEDIATED package before any USB write...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\VERIFY-STREET-RELEASE-PACKAGE.ps1" -CoreRoot "%CORE_ROOT%" -ExpectedRevision "AUTO-REMEDIATED-F83-PORTABLE"
if errorlevel 1 (
    echo [FAIL] F83 AUTO REMEDIATED package verification failed. USB was not changed.
    goto :FAIL_PAUSE
)

rem Resolve-StreetPortableCandidate lives in the resolver below. It performs identity-only reads.
echo.
echo [STEP] Locating and proving the intended Street Advisory portable appliance...
set "PORTABLE_ROOT="
set "ROOT_RESULT=%LAUNCH_TEMP_DIR%\root.txt"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\RESOLVE-STREET-PORTABLE-ROOT.ps1" > "%ROOT_RESULT%"
if errorlevel 1 (
    del "%ROOT_RESULT%" >nul 2>&1
    echo [FAIL] Portable-root identity failed. Candidate diagnostics are printed above when a Street Advisory folder was found but rejected.
    echo        INVALID_STREET_PORTABLE_ROOT or MULTIPLE_STREET_PORTABLE_ROOTS must be resolved before Street writes anything.
    goto :FAIL_PAUSE
)
set /p "PORTABLE_ROOT=" < "%ROOT_RESULT%"
del "%ROOT_RESULT%" >nul 2>&1
if not defined PORTABLE_ROOT (
    echo [FAIL] Portable-root resolver returned no path.
    goto :FAIL_PAUSE
)
echo [PASS] Portable root identity: %PORTABLE_ROOT%

set "INSTANCE_RESULT=%LAUNCH_TEMP_DIR%\instance.txt"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\RESOLVE-STREET-PORTABLE-ROOT.ps1" -ExplicitRoot "%PORTABLE_ROOT%" -PortableInstanceIdOnly > "%INSTANCE_RESULT%"
if errorlevel 1 goto :INSTANCE_FAIL
set /p "PORTABLE_INSTANCE_ID=" < "%INSTANCE_RESULT%"
del "%INSTANCE_RESULT%" >nul 2>&1
if not defined PORTABLE_INSTANCE_ID goto :INSTANCE_FAIL
echo [PASS] Portable instance identity: %PORTABLE_INSTANCE_ID%

call :SET_STARTUP_DIAGNOSTIC
set "U5_RETRY_USED="
set "DIAGNOSTIC_RECOVERY_USED="
set "DIAGNOSTIC_ALLOW_RETRY=1"
set "DIAGNOSTIC_RESIDUAL_FAILURES="
set "INITIAL_FAILED_STAGE="

echo.
echo [STEP] U5 - installing/recovering the current portable control layer...

:RUN_U5
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1" -PortableRoot "%PORTABLE_ROOT%" -ExpectedPortableInstanceId "%PORTABLE_INSTANCE_ID%" -ForceCriticalRewrite -NoPause
set "U5_EXIT=%ERRORLEVEL%"
if "%U5_EXIT%"=="85" goto :U5_RECOVERABLE_DISCONNECT
if not "%U5_EXIT%"=="0" goto :U5_FAIL
goto :U5_OK

:U5_RECOVERABLE_DISCONNECT
if defined U5_RETRY_USED goto :U5_REPEAT_DISCONNECT
set "U5_RETRY_USED=1"
echo.
echo [RECOVERY] Same portable appliance remounted after a U5 disconnect. Re-resolving its current drive letter and retrying U5 once...
set "ROOT_RESULT=%LAUNCH_TEMP_DIR%\root.txt"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\RESOLVE-STREET-PORTABLE-ROOT.ps1" -ExpectedPortableInstanceId "%PORTABLE_INSTANCE_ID%" > "%ROOT_RESULT%"
if errorlevel 1 goto :U5_REACQUIRE_FAIL
set /p "PORTABLE_ROOT=" < "%ROOT_RESULT%"
del "%ROOT_RESULT%" >nul 2>&1
if not defined PORTABLE_ROOT goto :U5_REACQUIRE_FAIL
echo [RECOVERY] Same portable appliance remounted at: %PORTABLE_ROOT%
call :SET_STARTUP_DIAGNOSTIC_RECOVERY
goto :RUN_U5

:U5_REPEAT_DISCONNECT
echo [FAIL] U5 experienced a second USB disappearance during the single automatic retry.
echo        Street will not keep retrying writes against unstable removable media.
goto :U5_FAIL_NO_DIAGNOSTIC

:U5_REACQUIRE_FAIL
del "%ROOT_RESULT%" >nul 2>&1
echo [FAIL] U5 rolled back after a disconnect, but the same portableInstanceId could not be re-resolved.
echo        Reconnect the same USB and run this F83 AUTO REMEDIATED one-click launcher again.
goto :U5_FAIL_NO_DIAGNOSTIC

:U5_FAIL
echo [FAIL] U5 failed. Street will not launch.
if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [FAIL] [u5] Controlled portable repair failed or could not recover a prior interrupted repair.
if not exist "%PORTABLE_ROOT%\" echo [WARN] Portable drive is not currently mounted; startup diagnostic could not be updated.
set "INITIAL_FAILED_STAGE=P10-U5-CONTROL-REPAIR"
goto :DIAGNOSTIC_CONTINUE

:U5_FAIL_NO_DIAGNOSTIC
if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [FAIL] [u5-disconnect] Portable media disappeared during U5 and automatic recovery could not complete safely.
set "INITIAL_FAILED_STAGE=P10-U5-CONTROL-REPAIR"
goto :DIAGNOSTIC_CONTINUE

:U5_OK
echo.
echo [STEP] U4 - certifying the actual USB installation...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\TEST-STREET-PORTABLE.ps1" -PortableRoot "%PORTABLE_ROOT%" -NoPause
if errorlevel 1 (
    echo [FAIL] U4 failed. Street will not launch.
    if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [FAIL] [u4] Portable certification failed. See StreetAdvisoryData\portable-certification\LATEST.json.
    set "INITIAL_FAILED_STAGE=P11-U4-PORTABLE-CERTIFICATION"
    goto :DIAGNOSTIC_CONTINUE
)

echo.
echo [STEP] Clearing only known Ollama conflicts and proving ports are free...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\PREPARE-STREET-PORTABLE-HOST.ps1" -PortableRoot "%PORTABLE_ROOT%" -NoPause
if errorlevel 1 (
    echo [FAIL] Host/process preflight failed. UNKNOWN_OLLAMA_PROCESS and unknown port owners are never killed automatically.
    if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [FAIL] [host-process-preflight] Known-conflict cleanup or port ownership check failed; refusing to terminate an unidentified process.
    set "INITIAL_FAILED_STAGE=P12-HOST-PREFLIGHT"
    goto :DIAGNOSTIC_CONTINUE
)

echo.
echo [STEP] Re-attesting exact USB handoff control bytes...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\ASSERT-STREET-PORTABLE-HANDOFF.ps1" -PortableRoot "%PORTABLE_ROOT%" -PackageCoreRoot "%CORE_ROOT%" -ExpectedPortableInstanceId "%PORTABLE_INSTANCE_ID%"
if errorlevel 1 (
    echo [FAIL] Portable handoff attestation failed. Street will not execute mixed-version or deprecated OpenClaw control code.
    if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [FAIL] [handoff-attestation] Current package and USB handoff bytes did not match.
    set "INITIAL_FAILED_STAGE=P13-HANDOFF-ATTESTATION"
    goto :DIAGNOSTIC_CONTINUE
)
set "STREET_ADVISORY_HANDOFF_ATTESTATION=%PORTABLE_ROOT%\PortableDiagnostics\startup\handoff-attestation-latest.json"

echo.
echo ===========================================================================
echo [START] Package, identity, U5, U4, process, and port checks passed.
echo         Launching %PORTABLE_ROOT%\START-STREET-PORTABLE.bat
echo ===========================================================================
echo.
if exist "%PORTABLE_ROOT%\" if defined STARTUP_DIAGNOSTIC_READY >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [RUNNING] [portable-launcher] Handing off to START-STREET-PORTABLE.bat; launcher will take over this diagnostic file.
call :CLEAN_LAUNCH_TEMP
call "%PORTABLE_ROOT%\START-STREET-PORTABLE.bat"
set "PORTABLE_EXIT=%ERRORLEVEL%"
echo.
if "%PORTABLE_EXIT%"=="0" (
    echo [DONE] Portable Street Advisory closed normally. Authoritative state remains on the USB.
    if defined DIAGNOSTIC_RESIDUAL_FAILURES (
        echo [WARN] Street launched, but remaining portable diagnostic failures are still recorded.
        echo        Run RETEST-LAST-PORTABLE-FAILURES.bat after applying the next update.
    )
    echo.
    pause
    if defined DIAGNOSTIC_RESIDUAL_FAILURES exit /b 1
    exit /b 0
)
echo [FAIL] Portable Street Advisory returned exit code %PORTABLE_EXIT%.
if exist "%STARTUP_DIAGNOSTIC%" (
    echo [INFO] Startup diagnostic: %STARTUP_DIAGNOSTIC%
) else (
    echo [WARN] Startup diagnostic unavailable; no report file exists for this run.
)
set "INITIAL_FAILED_STAGE=P15-INTERACTIVE-PORTABLE-LAUNCH"
goto :DIAGNOSTIC_CONTINUE

:DIAGNOSTIC_CONTINUE
if defined DIAGNOSTIC_RECOVERY_USED (
    echo [INFO] The single automatic launch retry was already used.
    echo        F102 will still run one final diagnostic collection sweep for this new failure, but it will not auto-retry launch again.
    set "DIAGNOSTIC_ALLOW_RETRY=0"
) else (
    set "DIAGNOSTIC_RECOVERY_USED=1"
    set "DIAGNOSTIC_ALLOW_RETRY=1"
)
echo.
echo ===========================================================================
echo [DIAGNOSTIC] Ordinary portable failure captured: %INITIAL_FAILED_STAGE%
echo              Continuing every still-safe portable check before stopping.
echo ===========================================================================
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CORE_ROOT%\tools\RUN-STREET-PORTABLE-DIAGNOSTIC.ps1" -PortableRoot "%PORTABLE_ROOT%" -ExpectedPortableInstanceId "%PORTABLE_INSTANCE_ID%" -InitialFailedStage "%INITIAL_FAILED_STAGE%" -NoPause
set "DIAGNOSTIC_EXIT=%ERRORLEVEL%"
if "%DIAGNOSTIC_EXIT%"=="11" set "DIAGNOSTIC_RESIDUAL_FAILURES=1"
if "%DIAGNOSTIC_ALLOW_RETRY%"=="1" if "%DIAGNOSTIC_EXIT%"=="10" (
    echo.
    echo [RECOVERY] F102 proved the launch-critical prerequisites now pass after diagnostic recovery.
    echo            Retrying the ordinary one-click launch path once.
    set "U5_RETRY_USED="
    goto :RUN_U5
)
if "%DIAGNOSTIC_ALLOW_RETRY%"=="1" if "%DIAGNOSTIC_EXIT%"=="11" (
    echo.
    echo [RECOVERY] F102 proved the launch-critical prerequisites now pass, but remaining portable diagnostic failures were preserved.
    echo            Street will get its single launch retry; the remaining failures still require RETEST-LAST-PORTABLE-FAILURES.bat after an update.
    set "U5_RETRY_USED="
    goto :RUN_U5
)
if "%DIAGNOSTIC_ALLOW_RETRY%"=="0" if "%DIAGNOSTIC_EXIT%"=="10" (
    echo.
    echo [RECOVERED] The final diagnostic collection now passes, but the automatic launch retry budget is exhausted.
    echo             Rerun this one-click launcher to make a fresh normal launch attempt.
    goto :FAIL_PAUSE
)
echo.
echo [INFO] F102 preserved all actionable portable failures or recovery evidence in PORTABLE-FAILURES-LATEST.txt/.json.
echo [INFO] After an updated build, run RETEST-LAST-PORTABLE-FAILURES.bat to exercise only those failures plus prerequisites.
goto :FAIL_PAUSE

:SET_STARTUP_DIAGNOSTIC
set "STARTUP_DIAGNOSTIC_DIR=%PORTABLE_ROOT%\PortableDiagnostics\startup"
set "STARTUP_DIAGNOSTIC=%STARTUP_DIAGNOSTIC_DIR%\LATEST.txt"
set "STARTUP_DIAGNOSTIC_READY="
if not exist "%STARTUP_DIAGNOSTIC_DIR%" mkdir "%STARTUP_DIAGNOSTIC_DIR%" >nul 2>&1
>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [RUNNING] [one-click] F83 AUTO REMEDIATED one-click startup entered after portable identity verification. 2>nul
if exist "%STARTUP_DIAGNOSTIC%" set "STARTUP_DIAGNOSTIC_READY=1"
if defined STARTUP_DIAGNOSTIC_READY echo [INFO] Startup diagnostic: %STARTUP_DIAGNOSTIC%
if not defined STARTUP_DIAGNOSTIC_READY echo [WARN] Startup diagnostic unavailable; no report file was created.
exit /b 0

:SET_STARTUP_DIAGNOSTIC_RECOVERY
set "STARTUP_DIAGNOSTIC_DIR=%PORTABLE_ROOT%\PortableDiagnostics\startup"
set "STARTUP_DIAGNOSTIC=%STARTUP_DIAGNOSTIC_DIR%\LATEST.txt"
set "STARTUP_DIAGNOSTIC_READY="
if not exist "%STARTUP_DIAGNOSTIC_DIR%" mkdir "%STARTUP_DIAGNOSTIC_DIR%" >nul 2>&1
if exist "%STARTUP_DIAGNOSTIC_DIR%" >>"%STARTUP_DIAGNOSTIC%" echo %DATE% %TIME% [RECOVERY] [u5] Same portableInstanceId was reacquired after removable-media disconnect; U5 will retry once. 2>nul
if exist "%STARTUP_DIAGNOSTIC%" set "STARTUP_DIAGNOSTIC_READY=1"
exit /b 0

:INSTANCE_FAIL
del "%INSTANCE_RESULT%" >nul 2>&1
echo [FAIL] Could not read the proven portableInstanceId. USB was not modified by U5.
goto :FAIL_PAUSE


:POWERSHELL_FAIL
echo [FAIL] HOST_POWERSHELL_UNAVAILABLE: powershell.exe was not found or cannot be resolved on this Windows host.
echo        Street cannot bypass AppLocker, WDAC, or host policy.
goto :FAIL_PAUSE

:TEMP_FAIL
call :CLEAN_LAUNCH_TEMP
echo [FAIL] HOST_TEMP_UNWRITABLE: the Windows TEMP directory is missing, read-only, full, or blocked.
echo        Street needs a tiny host-local temporary text file only to capture the proven USB path/identity.
goto :FAIL_PAUSE

:PACKAGE_FAIL
echo [FAIL] This BAT is not inside a complete extracted AUTO-REMEDIATED-F83-PORTABLE package.
echo        Extract the ZIP first, then double-click this BAT from the extracted folder.

:FAIL_PAUSE
call :CLEAN_LAUNCH_TEMP
echo.
pause
exit /b 1

:CLEAN_LAUNCH_TEMP
if defined LAUNCH_TEMP_DIR if exist "%LAUNCH_TEMP_DIR%\" rmdir /s /q "%LAUNCH_TEMP_DIR%" >nul 2>&1
set "TEMP_PROBE="
set "ROOT_RESULT="
set "INSTANCE_RESULT="
set "LAUNCH_TEMP_DIR="
exit /b 0
