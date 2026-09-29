@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Exam Center

:MENU
cls
echo ===============================================================================
echo                         STREET ADVISORY - EXAM CENTER
echo ===============================================================================
echo.
echo   [1] LIGHT                 about 2-5 min - fast sanity / structural gate
echo   [2] MEDIUM COMPREHENSIVE  about 3 hours - plugins + live agents + web + reliability
echo   [3] SUPER OVERNIGHT       about 8 hours - exhaustive regular + portable exam
echo   [4] DRIVE-ONLY OVERNIGHT  about 8 hours - runs inside Street from this drive; no PC install needed
echo   [Q] Close
echo.
choice /C 1234Q /N /M "Choice: "
if errorlevel 5 goto QUIT
if errorlevel 4 goto PORTABLE
if errorlevel 3 goto SUPER
if errorlevel 2 goto MEDIUM
if errorlevel 1 goto LIGHT
goto MENU

:LIGHT
call "%~dp01-LIGHT-EXAM.bat"
goto MENU

:MEDIUM
call "%~dp02-MEDIUM-COMPREHENSIVE-EXAM.bat"
goto MENU

:SUPER
call "%~dp03-SUPER-COMPREHENSIVE-OVERNIGHT.bat"
goto MENU

:PORTABLE
call "%~dp04-PORTABLE-OVERNIGHT-EXAM.bat"
goto MENU

:QUIT
exit /b 0
