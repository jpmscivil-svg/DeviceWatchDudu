@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tests\Test-DeviceWatch.ps1"
exit /b %errorlevel%
