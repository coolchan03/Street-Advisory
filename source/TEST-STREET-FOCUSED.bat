@echo off
setlocal
call "%~dp0app\Street-Advisory-Core\TEST-STREET-FOCUSED.bat" %*
exit /b %ERRORLEVEL%
