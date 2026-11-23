@echo off
setlocal EnableExtensions
REM Current Street portable exam, not the obsolete October controller.
REM Runs live Street / Louis / Caine; after a safe completed exam, WebOnly learning continues.
call "%~dp04-PORTABLE-OVERNIGHT-EXAM.bat" %*
exit /b %ERRORLEVEL%
