@echo off
setlocal EnableExtensions
REM Continuous Street WebOnly research with Judge and Manager review.
set "STREET_ADVISORY_AUTORUN=WEBONLY_LEARNING"
call "%~dp0START-STREET-PORTABLE.bat"
exit /b %ERRORLEVEL%
