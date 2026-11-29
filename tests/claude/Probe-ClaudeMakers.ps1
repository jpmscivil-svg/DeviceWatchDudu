#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only, public sources only).
$ErrorActionPreference = 'Continue'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
function Get-Body([string]$Url) { try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $Url -Headers @{ 'User-Agent' = $ua }; Write-Host ('GET ' + $r.StatusCode + ' len=' + $r.Content.Length + ' <= ' + $Url); $r.Content } catch { Write-Host ('ERR ' + $_.Exception.Message + ' <= ' + $Url); '' } }
function Text([string]$h) { [Net.WebUtility]::HtmlDecode(($h -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' ' }
$m = [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')
$d = (Get-Body "https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=$m&osid=52") | ConvertFrom-Json
foreach ($g in @($d.Result.Obj)) {
    $files = @($g.Files | Where-Object { $_ })
    foreach ($f in ($files | Select-Object -First 2)) {
        try {
            $hw = $f.HardwareInfoList
            $hwj = if ($null -eq $hw) { 'null' } else { ConvertTo-Json -InputObject $hw -Compress -Depth 5 }
            if ($hwj.Length -gt 900) { $hwj = $hwj.Substring(0, 900) + '...' }
            Write-Host ('HWINFO [' + $g.Name + '] v=' + $f.Version + ' title=' + $f.Title + ' INFDate=' + $f.INFDate + ' HW=' + $hwj)
        } catch { Write-Host ('HWINFO ERR ' + $_.Exception.Message) }
    }
}
$hwCount = 0; $withHw = 0; foreach ($g in @($d.Result.Obj)) { foreach ($f in @($g.Files | Where-Object { $_ })) { $hwCount++; if ($f.HardwareInfoList) { $withHw++ } } }
Write-Host ('HWINFO files=' + $hwCount + ' withHardwareInfoList=' + $withHw)
foreach ($u in @('https://www.tobias-erichsen.de/software/virtualmidi.html', 'https://www.tobias-erichsen.de/software/loopmidi.html', 'https://www.tobias-erichsen.de/software/rtpmidi.html', 'https://www.tobias-erichsen.de/software/virtualmidi/virtualmidi-sdk.html')) {
    $t = Text (Get-Body $u)
    foreach ($x in [regex]::Matches($t, '.{0,140}\b\d+\.\d+\.\d+(\.\d+)?\b.{0,100}') | Select-Object -First 6) { Write-Host ('TE ' + $u.Split('/')[-1] + ' :: ' + $x.Value) }
}
