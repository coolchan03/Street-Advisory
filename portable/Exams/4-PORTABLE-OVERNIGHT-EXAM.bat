@echo off
setlocal EnableExtensions
REM Drive-only overnight exam: starts Street from this drive and runs the exam inside
REM that session. Needs nothing installed on the PC. Default 8 hours.
REM   4-PORTABLE-OVERNIGHT-EXAM.bat          8 hours
REM   4-PORTABLE-OVERNIGHT-EXAM.bat 12       12 hours
REM   4-PORTABLE-OVERNIGHT-EXAM.bat resume   continue an interrupted exam
for %%I in ("%~dp0..") do set "STREET_ROOT=%%~fI"
call "%STREET_ROOT%\RUN-STREET-OVERNIGHT-EXAM.bat" %*
exit /b %ERRORLEVEL%
