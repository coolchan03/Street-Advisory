@echo off
setlocal
call "%~dp0app\Street-Advisory-Core\STREET-PORTABLE.bat" %*
exit /b %ERRORLEVEL%
