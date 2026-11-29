#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only on this runner): does each ASUS board package's version equal the
# DriverVer of the INF files it ships, and which device IDs do those INFs cover? Packages are only
# downloaded and unpacked in the runner's temp folder; nothing is installed or executed.
$ErrorActionPreference = 'Continue'; $ProgressPreference = 'SilentlyContinue'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
function Text([string]$h) { [Net.WebUtility]::HtmlDecode(($h -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' ' }
foreach ($u in @('https://www.tobias-erichsen.de/software/virtualmidi.html', 'https://www.tobias-erichsen.de/software/loopmidi.html', 'https://www.tobias-erichsen.de/software/rtpmidi.html')) {
    try { $h = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $u -Headers @{ 'User-Agent' = $ua }).Content
        $t = Text $h; $i = [Math]::Max(0, $t.IndexOf('virtualMIDI')); Write-Host ('TE ' + $u.Split('/')[-1] + ' :: ' + $t.Substring($i, [Math]::Min(1400, $t.Length - $i)))
        foreach ($x in [regex]::Matches($h, '(?i)href="([^"]+\.(?:zip|exe|msi))"')) { Write-Host ('TE link ' + $x.Groups[1].Value) }
    } catch { Write-Host ('TE ERR ' + $_.Exception.Message) }
}
$m = [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')
$d = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Headers @{ 'User-Agent' = $ua } -Uri "https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=$m&osid=52").Content | ConvertFrom-Json
$work = Join-Path $env:RUNNER_TEMP 'asuspkg'; New-Item -ItemType Directory -Force $work | Out-Null
foreach ($g in @($d.Result.Obj)) {
    if ($g.Name -match 'Utilit') { continue }
    $seen = @{}
    foreach ($f in @($g.Files | Where-Object { $_ })) {
        $fam = ($f.Title -replace '(?i)\s*V\s*\d[\d.]*.*$', '').Trim(); if ($seen.ContainsKey($fam)) { continue }; $seen[$fam] = $true
        $url = [string]$f.DownloadUrl.Global; $size = [string]$f.FileSize
        $mb = 0; if ($size -match '([\d.]+)\s*MB') { $mb = [double]$Matches[1] } elseif ($size -match '([\d.]+)\s*GB') { $mb = 1024 * [double]$Matches[1] }
        $tag = 'PKG [' + $g.Name + '] ' + $fam + ' | pkg=' + $f.Version + ' | size=' + $size
        if (-not $url -or $mb -gt 700) { Write-Host ($tag + ' | skipped (size or no url)'); continue }
        $zip = Join-Path $work ([guid]::NewGuid().ToString('N') + '.zip'); $dir = $zip + '.d'
        try {
            Invoke-WebRequest -UseBasicParsing -TimeoutSec 600 -Uri $url -OutFile $zip -Headers @{ 'User-Agent' = $ua }
            Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
            $infs = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter *.inf -File)
            $vers = @{}; $ids = @{}
            foreach ($inf in $infs) {
                $c = Get-Content -LiteralPath $inf.FullName -Raw
                $v = [regex]::Match($c, '(?im)^\s*DriverVer\s*=\s*[^,\r\n]+,\s*([0-9.]+)'); if ($v.Success) { $vers[$v.Groups[1].Value] = 1 + [int]$vers[$v.Groups[1].Value] }
                foreach ($x in [regex]::Matches($c, '(?i)\b(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}|USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|HDAUDIO\\FUNC_01&VEN_[0-9A-F]{4}|ACPI\\[A-Z0-9]{4,8})')) { $ids[$x.Value.ToUpperInvariant()] = 1 }
            }
            $top = @($vers.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 4 | ForEach-Object { $_.Key + 'x' + $_.Value })
            $eq = $vers.ContainsKey([string]$f.Version)
            Write-Host ($tag + ' | infs=' + $infs.Count + ' | DriverVer=' + ($top -join ',') + ' | pkgEqualsAnInf=' + $eq + ' | ids=' + $ids.Count + ' e.g. ' + ((@($ids.Keys) | Sort-Object | Select-Object -First 8) -join ' '))
        } catch { Write-Host ($tag + ' | ERR ' + $_.Exception.Message) } finally { Remove-Item -LiteralPath $zip, $dir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
