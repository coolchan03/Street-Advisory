@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Current Exam Center
:MENU
cls
echo ===============================================================================
echo                  STREET ADVISORY - CURRENT EXAM CENTER
echo ===============================================================================
echo.
echo  [1] LIGHT / LEGACY - short structural sanity checks
echo  [2] MEDIUM / LEGACY - older multi-system exam, not current certification
echo  [3] CURRENT OVERNIGHT - 8 hours, then continuous WEB learning
echo  [4] CURRENT LONG OVERNIGHT - 12 hours, then continuous WEB learning
echo  [Q] Close
echo.
echo  Current 8h/12h exams BOTH launch this drive's latest Street/Louis/Caine code.
echo.
choice /C 1234Q /N /M "Choice: "
if errorlevel 5 goto QUIT
if errorlevel 4 goto LONG
if errorlevel 3 goto OVERNIGHT
if errorlevel 2 goto MEDIUM
if errorlevel 1 goto LIGHT
goto MENU
:LIGHT
call "%~dp01-LIGHT-EXAM.bat"
goto MENU
:MEDIUM
echo WARNING: This is a legacy exam, not a current-build certification.
call "%~dp02-MEDIUM-COMPREHENSIVE-EXAM.bat"
goto MENU
:OVERNIGHT
call "%~dp04-PORTABLE-OVERNIGHT-EXAM.bat" 8
goto MENU
:LONG
call "%~dp04-PORTABLE-OVERNIGHT-EXAM.bat" 12
goto MENU
:QUIT
exit /b 0
