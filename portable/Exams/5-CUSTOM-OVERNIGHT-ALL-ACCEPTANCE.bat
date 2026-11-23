@echo off
setlocal EnableExtensions
REM Legacy filename retained for easy access; routes to the latest live portable exam.
REM The current overnight exam already includes role semantics and deep calibration.
call "%~dp04-PORTABLE-OVERNIGHT-EXAM.bat" %*
exit /b %ERRORLEVEL%
