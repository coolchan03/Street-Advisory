@echo off
setlocal
cd /d "%~dp0"
echo [INFO] This package is Street Advisory v25.5; forwarding the v25.4 quick-certification launcher to v25.5.
call "%~dp0RUN-STREET-v25.5-QUICK-CERTIFICATION.bat" %*
exit /b %ERRORLEVEL%
