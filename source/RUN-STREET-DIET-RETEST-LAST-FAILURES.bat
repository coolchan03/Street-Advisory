@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Street Advisory - Retest Last Diet Failures
echo ===============================================================================
echo            STREET ADVISORY - RETEST LAST DIET FAILURES
echo ===============================================================================
echo This repair retest reruns only unresolved stages from the latest Diet summary
echo plus the minimum package/portable prerequisites they require.
echo It is not a substitute for a final full Diet certification pass.
echo.
call "%~dp0RUN-STREET-DIET-COMPREHENSIVE.bat" -RetestLastFailures %*
exit /b %ERRORLEVEL%
