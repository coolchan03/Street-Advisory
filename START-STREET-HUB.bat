@echo off
rem Street Advisory start menu: starts Street Advisory, Ollama or OpenClaw.
rem Keep this file in the Street Advisory folder. Paths below are relative to this file.
setlocal EnableExtensions
title Street Advisory - Start Menu
set "ROOT=%~dp0"
set "OLLAMA_EXE=%ROOT%Runtime\Ollama\ollama.exe"
set "OLLAMA_MODELS_DIR=%ROOT%OllamaModels"
set "OPENCLAW_LAUNCHER=%ROOT%OPENCLAW-LAUNCHER\START-OPENCLAW.bat"

:menu
cls
echo ===============================================================================
echo   STREET ADVISORY - START MENU
echo ===============================================================================
echo.
echo   1. Start Street Advisory
echo   2. Start Ollama
echo   3. Start OpenClaw
echo   0. Exit
echo.
echo   Run one at a time. Starting Street Advisory also starts its own copies of
echo   Ollama and OpenClaw, so do not start the other two first.
echo.
set "CHOICE="
set /p CHOICE=Choose a number and press Enter:

if "%CHOICE%"=="1" goto start_street
if "%CHOICE%"=="2" goto start_ollama
if "%CHOICE%"=="3" goto start_openclaw
if "%CHOICE%"=="0" goto end
echo Please enter 1, 2, 3 or 0.
pause
goto menu

:start_street
if not exist "%ROOT%START-STREET-PORTABLE.bat" echo Missing START-STREET-PORTABLE.bat & pause & goto menu
call "%ROOT%START-STREET-PORTABLE.bat"
goto menu

:start_ollama
netstat -ano | findstr /r /c:":11434 .*LISTENING" >nul
if not errorlevel 1 echo Ollama is already running on port 11434. & pause & goto menu
if not exist "%OLLAMA_EXE%" echo Missing: "%OLLAMA_EXE%" & pause & goto menu
set "OLLAMA_MODELS=%OLLAMA_MODELS_DIR%"
set "OLLAMA_HOST=127.0.0.1:11434"
start "Ollama" /min "%OLLAMA_EXE%" serve
echo Ollama is starting in its own window on port 11434.
pause
goto menu

:start_openclaw
if not exist "%OPENCLAW_LAUNCHER%" echo Missing: "%OPENCLAW_LAUNCHER%" & pause & goto menu
call "%OPENCLAW_LAUNCHER%"
goto menu

:end
endlocal
exit /b 0
