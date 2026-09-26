@echo off
setlocal
call "%~dp0app\Street-Advisory-Core\STREET-SYSTEM-TOOLS.bat" %*
exit /b %ERRORLEVEL%
