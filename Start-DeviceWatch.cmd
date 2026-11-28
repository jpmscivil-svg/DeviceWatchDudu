@echo off
setlocal
start "DeviceWatch" /b "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Start-DeviceWatch.ps1" %*
endlocal
