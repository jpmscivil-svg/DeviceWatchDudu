@echo off
rem DeviceWatch Dudu - one-time private inventory export for the acceptance test.
rem Read-only: it lists devices and installed companion apps. It installs nothing, changes nothing and sends nothing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" >nul 2>&1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Export-AcceptanceInventory.ps1"
set RC=%ERRORLEVEL%
if "%1"=="nopause" exit /b %RC%
if %RC%==0 explorer "%LOCALAPPDATA%\DeviceWatch\private-acceptance"
echo.
pause
exit /b %RC%
