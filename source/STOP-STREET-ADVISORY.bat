@echo off
setlocal
call "%~dp0app\Street-Advisory-Core\STOP-STREET-ADVISORY.bat" %*
exit /b %ERRORLEVEL%
