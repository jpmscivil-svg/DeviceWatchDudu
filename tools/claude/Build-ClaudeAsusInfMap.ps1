#requires -Version 5.1
# CLAUDE-AUTHORED map builder (runs on a GitHub runner only). For one ASUS board it downloads the public
# driver packages, unpacks them in the runner's temp folder and reads each INF's DriverVer and the exact
# hardware IDs it installs on. Nothing is installed or executed. Output: gzip+base64 JSON in the log.
param([string]$Model = 'ProArt Z790-CREATOR WIFI', [int]$PerFamily = 2, [double]$MaxMB = 1300)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$ua = 'DeviceWatch-map-builder'  # honest client name; no browser imitation
$cats = '^(LAN|Wireless|Audio|VGA Drivers|Bluetooth|Thunderbolt|SATA|Chipset)$'
$work = Join-Path $env:RUNNER_TEMP 'asusmap'; New-Item -ItemType Directory -Force $work | Out-Null
$packages = @{}
foreach ($os in @('52', '45')) {
    $d = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Headers @{ 'User-Agent' = $ua } -Uri ('https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=' + [Uri]::EscapeDataString($Model) + '&osid=' + $os)).Content | ConvertFrom-Json
    foreach ($g in @($d.Result.Obj)) {
        if ($g.Name -notmatch $cats) { continue }
        $count = @{}
        foreach ($f in @($g.Files | Where-Object { $_ -and [string]$_.IsRelease -eq '1' })) {
            $fam = ($f.Title -replace '(?i)\s*V\s*\d[\d.]*.*$', '' -replace '\s+', ' ').Trim()
            if ([int]$count[$fam] -ge $PerFamily) { continue }; $count[$fam] = 1 + [int]$count[$fam]
            $key = [string]$f.Id
            if ($packages.ContainsKey($key)) { $packages[$key].Os = @($packages[$key].Os + $os | Select-Object -Unique); continue }
            $mb = 0; if ([string]$f.FileSize -match '([\d.]+)\s*MB') { $mb = [double]$Matches[1] } elseif ([string]$f.FileSize -match '([\d.]+)\s*GB') { $mb = 1024 * [double]$Matches[1] }
            $entry = [ordered]@{ Id = $key; Os = @($os); Category = [string]$g.Name; Family = $fam; Version = [string]$f.Version; Title = [string]$f.Title; ReleaseDate = [string]$f.ReleaseDate; Read = $false; Infs = @() }
            $packages[$key] = $entry
            $url = [string]$f.DownloadUrl.Global
            if (-not $url -or $mb -gt $MaxMB) { Write-Host ('MAP skip ' + $fam + ' ' + $f.Version + ' (' + $f.FileSize + ')'); continue }
            $zip = Join-Path $work ([guid]::NewGuid().ToString('N') + '.zip'); $dir = $zip + '.d'
            try {
                Invoke-WebRequest -UseBasicParsing -TimeoutSec 900 -Uri $url -OutFile $zip -Headers @{ 'User-Agent' = $ua }
                Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
                $infs = @(foreach ($inf in @(Get-ChildItem -LiteralPath $dir -Recurse -Filter *.inf -File)) {
                    $c = [IO.File]::ReadAllText($inf.FullName)
                    if ($c.IndexOf([char]0) -ge 0) { $c = [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($inf.FullName)) }
                    $v = [regex]::Match($c, '(?im)^\s*DriverVer\s*=\s*[^,\r\n]*,\s*([0-9.]+)')
                    # Model lines: "<desc> = <section>, <hardware id>[, <compatible id>...]". Keep the IDs only.
                    $ids = @([regex]::Matches($c, '(?im)^[^;\r\n]*=[^,\r\n]+,\s*([^;\r\n]+)') | ForEach-Object { $_.Groups[1].Value -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^(?i)(PCI|USB|HDAUDIO|ACPI|HID|INTELAUDIO|SWC|BTH[A-Z]*)\\[A-Z0-9_&.\-{}]+$' } | ForEach-Object { $_.ToUpperInvariant() } | Sort-Object -Unique)
                    # Round 12: the INF's own provider. Board packages bundle other makers' drivers (an Intel Thunderbolt
                    # package carries ITE and TI USB-C drivers), so the package name does not say whose driver it is.
                    $prov = ''; $pv = [regex]::Match($c, '(?im)^\s*Provider\s*=\s*([^\r\n;]+)')
                    if ($pv.Success) { $prov = $pv.Groups[1].Value.Trim().Trim('"'); if ($prov -match '^%([^%]+)%$') { $sk = $Matches[1]; $sm = [regex]::Match($c, '(?im)^\s*' + [regex]::Escape($sk) + '\s*=\s*"?([^"\r\n;]+)'); $prov = if ($sm.Success) { $sm.Groups[1].Value.Trim() } else { '' } } }
                    if ($v.Success -and $ids.Count) { [ordered]@{ DriverVer = $v.Groups[1].Value; Ids = $ids; Provider = $prov } }
                })
                $entry.Infs = $infs; $entry.Read = $true
                Write-Host ('MAP read ' + $fam + ' ' + $f.Version + ' infs=' + $infs.Count + ' ids=' + (@($infs | ForEach-Object { $_.Ids }) | Measure-Object).Count + ' pkgEqualsInf=' + [bool](@($infs | Where-Object { $_.DriverVer -eq $f.Version }).Count))
            } catch { Write-Host ('MAP ERR ' + $fam + ' ' + $f.Version + ': ' + $_.Exception.Message) } finally { Remove-Item -LiteralPath $zip, $dir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
}
$json = [ordered]@{ Board = $Model; BuiltAt = [DateTime]::UtcNow.ToString('o'); Packages = @($packages.Values | Sort-Object Category, Family, Version) } | ConvertTo-Json -Depth 6 -Compress
$ms = New-Object IO.MemoryStream; $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress); $b = [Text.Encoding]::UTF8.GetBytes($json); $gz.Write($b, 0, $b.Length); $gz.Dispose()
$s = [Convert]::ToBase64String($ms.ToArray()); Write-Host ('MAPSIZE json=' + $json.Length + ' b64=' + $s.Length)
for ($i = 0; $i -lt $s.Length; $i += 4000) { Write-Host ('MAPB64 ' + $s.Substring($i, [Math]::Min(4000, $s.Length - $i))) }
