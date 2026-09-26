@echo off
setlocal
call "%~dp0app\Street-Advisory-Core\START-STREET-ADVISORY.bat" %*
exit /b %ERRORLEVEL%
