@echo off
setlocal EnableExtensions
REM Optional maintenance tool: copy this PC's Ollama desktop chat history to the drive.
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
set "PY=%STREET_ROOT%\Runtime\Python\python.exe"
set "SCRIPT=%~dp0COPY-OLLAMA-CHATS-TO-DRIVE.py"
if not exist "%PY%" echo [ERROR] Bundled Python not found: %PY%
if not exist "%PY%" pause
if not exist "%PY%" exit /b 2
if not exist "%SCRIPT%" echo [ERROR] Script not found: %SCRIPT%
if not exist "%SCRIPT%" pause
if not exist "%SCRIPT%" exit /b 2

echo ===============================================================================
echo   Copying this PC's Ollama app chats onto the Street Advisory drive
echo ===============================================================================
echo.
"%PY%" "%SCRIPT%"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" echo   Done. The readable chats are in the HostArchive folder.
if not "%RC%"=="0" echo   Finished with a problem -- see the message above.
pause
exit /b %RC%
