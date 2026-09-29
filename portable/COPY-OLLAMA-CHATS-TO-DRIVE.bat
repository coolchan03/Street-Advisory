@echo off
setlocal EnableExtensions
REM One-time copy of this PC's Ollama app chats onto the drive. Read-only on the PC.
REM Street does not need to be closed for this. No labels/goto on purpose.

set "PY=%~dp0Runtime\Python\python.exe"
set "SCRIPT=%~dp0COPY-OLLAMA-CHATS-TO-DRIVE.py"
if not exist "%PY%" echo [ERROR] Bundled Python not found: %PY%
if not exist "%PY%" pause
if not exist "%PY%" exit /b 2
if not exist "%SCRIPT%" echo [ERROR] Script not found: %SCRIPT%
if not exist "%SCRIPT%" pause
if not exist "%SCRIPT%" exit /b 2

echo ===============================================================================
echo   Copying this PC's Ollama app chats onto the drive (nothing on the PC changes)
echo ===============================================================================
echo.
"%PY%" "%SCRIPT%"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" echo   Done. The readable chats are in the folder named above.
if not "%RC%"=="0" echo   Finished with a problem -- see the message above.
pause
exit /b %RC%
