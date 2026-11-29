@echo off
rem DeviceWatch Dudu - acceptance check on this PC, against the expected results Claude prepared.
rem Read-only: it reads the private export already on this PC and looks up public maker sources online
rem and asks Windows Update which drivers it offers this PC (as the app does; nothing is downloaded or installed).
rem It installs nothing, changes nothing and sends nothing. The result file holds
rem only counts and opaque record numbers.
setlocal
set DIR=%LOCALAPPDATA%\DeviceWatch\private-acceptance
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" >nul 2>&1
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
 "$d=$env:DIR; $inv=Get-ChildItem -LiteralPath $d -Filter 'acceptance-*.json' | Sort-Object LastWriteTime -Descending | Select-Object -First 1;" ^
 "$exp=@(Get-ChildItem -LiteralPath $d, (Join-Path $env:USERPROFILE 'Downloads') -Filter 'expected*.secret.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1);" ^
 "if (-not $inv) { 'No export found in ' + $d + '. Run Run-DeviceWatch-Export.cmd first.'; exit 2 }; if (-not $exp.Count) { 'No expected*.secret.txt found in ' + $d + ' or Downloads. Save the file Claude sent there.'; exit 2 };" ^
 "'Export: ' + $inv.Name + '   Expected: ' + $exp[0].Name; 'Checking online sources; this takes a few minutes...';" ^
 "$wuArg=@(if (-not $env:GITHUB_ACTIONS) { '-WindowsUpdateFromThisPc' });" ^
 "$probe=@(powershell.exe -NoProfile -ExecutionPolicy Bypass -File '%~dp0tests\claude\Probe-ClaudeCatalogFromPc.ps1' 2>&1 | ForEach-Object { [string]$_ });" ^
 "$lines=@(powershell.exe -NoProfile -ExecutionPolicy Bypass -File '%~dp0tests\claude\Invoke-ClaudeAcceptanceReplay.ps1' -InventoryPath $inv.FullName -ExpectedPath $exp[0].FullName -RepoRoot '%~dp0.' -ExplainMismatches @wuArg 2>&1 | ForEach-Object { [string]$_ }); $code=$LASTEXITCODE;" ^
 "$out=@($lines | Where-Object { $_ -match '^REPLAY ' }) + ('REPLAY exit ' + $code + ' (' + [DateTime]::Now.ToString('yyyy-MM-dd HH:mm') + ')');" ^
 "$f=Join-Path $d 'acceptance-result.txt'; [IO.File]::WriteAllLines($f, [string[]]$out); [IO.File]::WriteAllLines((Join-Path $d 'acceptance-details.txt'), [string[]](@($probe) + @($lines | Where-Object { $_ -match '^DETAIL ' }))); $out; exit $code"
set RC=%ERRORLEVEL%
if "%1"=="nopause" exit /b %RC%
if exist "%DIR%\acceptance-result.txt" explorer /select,"%DIR%\acceptance-result.txt"
echo.
echo Attach acceptance-result.txt and acceptance-details.txt in the chat (details names the mismatched devices; keep it private).
pause
exit /b %RC%
