@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0"
title Street Advisory - Supervised Learning
set "STREET_ADVISORY_AUTORUN=SUPERVISED_LEARNING"
echo Starting supervised Street / Louis / Caine learning from P:...
echo Full startup may take several minutes. See WATCH-STREET-LEARNING.bat for progress.
call "%~dp0START-STREET-PORTABLE.bat"
set "RC=%ERRORLEVEL%"
exit /b %RC%
