@echo off
setlocal EnableExtensions
REM Starts verified portable Street with standard supervised Learner/Judge/Manager workflow.
REM All Street-owned files and temp locations are bound to this P: installation.
set "STREET_ADVISORY_AUTORUN=SUPERVISED_LEARNING"
call "%~dp0START-STREET-PORTABLE.bat"
exit /b %ERRORLEVEL%
