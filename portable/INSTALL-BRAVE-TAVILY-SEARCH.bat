@echo off
setlocal EnableExtensions
echo.
echo ===============================================================================
echo   Brave / Tavily install is PARKED -- nothing will be changed.
echo ===============================================================================
echo.
echo   Why:
echo   - Street's research rotation only knows parallel-free, DuckDuckGo and Exa,
echo     so installing Brave/Tavily would not change what Street searches with.
echo   - The install needs "openclaw doctor --fix", which can restore an older
echo     saved config and undo the plugin fixes made on 2026-09-25.
echo.
echo   Your Brave and Tavily keys are saved in:
echo     %~dp0OpenClawState\search-plugin-keys.pending.json
echo.
pause
exit /b 0
