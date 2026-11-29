#requires -Version 5.1
# CLAUDE-AUTHORED probe: RME downloads page structure and what Windows reports for RME's driver (INF DriverVer).
$ErrorActionPreference = 'Continue'
$h = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Uri 'https://www.rme-audio.de/downloads.html' -Headers @{ 'User-Agent' = 'DeviceWatch' }).Content
Write-Output ('PROBE RME page len=' + $h.Length)
foreach ($m in [regex]::Matches($h, '(?is)driver_madiface_win_\d+\.zip|driver_usb_win_\d+\.zip|fut_madiface\w*\.zip')) { Write-Output ('PROBE RME file ' + $m.Value) }
$i = $h.IndexOf('driver_madiface_win_1037'); if ($i -lt 0) { $i = $h.IndexOf('driver_madiface_win') }
if ($i -ge 0) { $s = [Math]::Max(0, $i - 2500); Write-Output ('PROBE RME context ' + (($h.Substring($s, [Math]::Min(5000, $h.Length - $s))) -replace '\s+', ' ')) }
foreach ($m in [regex]::Matches($h, 'href="([^"]*driver_madiface_win_\d+\.zip)"')) { Write-Output ('PROBE RME href ' + $m.Groups[1].Value) }
foreach ($zip in @(([regex]::Matches($h, 'href="([^"]*driver_madiface_win_\d+\.zip)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique -First 2))) {
    try {
        $u = if ($zip -match '^https?://') { $zip } else { (New-Object Uri ([Uri]'https://www.rme-audio.de/downloads.html'), $zip).AbsoluteUri }
        $f = Join-Path $env:RUNNER_TEMP ([IO.Path]::GetFileName($u)); Invoke-WebRequest -UseBasicParsing -TimeoutSec 120 -Uri $u -OutFile $f
        $d = $f + '.x'; Expand-Archive -LiteralPath $f -DestinationPath $d -Force
        foreach ($inf in Get-ChildItem -LiteralPath $d -Recurse -Include *.inf) { Write-Output ('PROBE RME inf ' + $u + ' :: ' + $inf.Name + ' :: ' + ((Select-String -LiteralPath $inf.FullName -Pattern '^\s*DriverVer|^\s*Provider|%.*Desc%\s*=|USB\\VID_2A39|Class\s*=' -SimpleMatch:$false | Select-Object -First 14 | ForEach-Object { $_.Line.Trim() }) -join ' || ')) }
        foreach ($exe in Get-ChildItem -LiteralPath $d -Recurse -Include *.exe, *.msi | Select-Object -First 4) { Write-Output ('PROBE RME bin ' + $exe.Name + ' ver=' + $exe.VersionInfo.FileVersion + ' prod=' + $exe.VersionInfo.ProductVersion + ' name=' + $exe.VersionInfo.ProductName) }
        foreach ($sys in Get-ChildItem -LiteralPath $d -Recurse -Include *.sys, *.dll | Select-Object -First 6) { Write-Output ('PROBE RME sys ' + $sys.Name + ' ver=' + $sys.VersionInfo.FileVersion) }
    } catch { Write-Output ('PROBE RME zip error ' + $_.Exception.Message) }
}
