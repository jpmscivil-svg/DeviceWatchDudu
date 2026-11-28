#requires -Version 5.1
# CLAUDE-AUTHORED live check against the real Microsoft Update Catalog (runner only, generic IDs).
param([Parameter(Mandatory = $true)][string]$RepoRoot)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Providers.psm1') -Force
$fail = 0
# 1) Take a real hardware ID from a real catalog entry, then ask DeviceWatch about that device.
$prov = Get-Module DeviceWatch.Providers
$seed = & $prov { $rows = Get-DWCatalogRows (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString('PCI\VEN_10DE&DEV_2684')) 30)
    $top = @($rows | Sort-Object Version -Descending)[0]; $d = Get-DWCatalogDetail (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + $top.Id) 30)
    [pscustomobject]@{ Rows = $rows.Count; TopVersion = [string]$top.Version; Id = @($d.HardwareIds | Where-Object { $_ -like 'pci\ven_10de&dev_2684*' } | Select-Object -First 1)[0]; Ids = $d.HardwareIds.Count; Models = @($d.Models).Count } }
Write-Output ('LIVE seed: parsed rows={0} topVersion={1} detailIds={2} models={3} sampleId={4}' -f $seed.Rows, $seed.TopVersion, $seed.Ids, $seed.Models, $seed.Id)
if ($seed.Rows -lt 1 -or -not $seed.Id) { Write-Output 'LIVE FAIL: could not parse real catalog pages'; $fail++ }
else {
    $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Find-DeviceWatchCatalogDriver -HardwareIds @($seed.Id.ToUpperInvariant()) -InstalledVersion '1.0.0.0'; $sw.Stop()
    Write-Output ('LIVE device lookup: status={0} version={1} title={2} checked={3} ms={4}' -f $r.Status, $r.Version, $r.Title, $r.Checked, $sw.ElapsedMilliseconds)
    if ($r.Status -ne 'Newer') { Write-Output 'LIVE FAIL: expected Newer for an old installed version'; $fail++ }
}
# 2) An identifier nobody ships drivers for.
$n = Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_FFFE&DEV_FFFE&SUBSYS_00000000') -InstalledVersion '1.0.0.0'
Write-Output ('LIVE unknown device: status=' + $n.Status)
if ($n.Status -notin @('NotFound', 'Unverified')) { Write-Output 'LIVE FAIL: unknown device must not produce a version claim'; $fail++ }
# 3) Samsung's real firmware page through DeviceWatch's parser.
$samsung = & $prov { Get-DWSamsungFirmwareList (Invoke-DWCatalogGet $script:SamsungToolsUrl 30) }
Write-Output ('LIVE Samsung list: ' + $samsung.Count + ' models; 990 PRO=' + $samsung['990 PRO'] + '; 960 PRO=' + $samsung['960 PRO'] + '; 870 EVO=' + $samsung['870 EVO'])
if ($samsung.Count -lt 5 -or -not $samsung['990 PRO']) { Write-Output 'LIVE FAIL: Samsung firmware page not parsed'; $fail++ }
# 4) Probe (informational): ASUS BIOS list service for a public motherboard model name.
try {
    $a = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri ('https://www.asus.com/support/api/product.asmx/GetPDBIOS?website=global&model=' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI'))
    $txt = $a.Content; Write-Output ('PROBE ASUS status=' + $a.StatusCode + ' bytes=' + $txt.Length + ' head=' + (($txt.Substring(0, [Math]::Min(700, $txt.Length))) -replace '\s+', ' '))
} catch { Write-Output ('PROBE ASUS error: ' + $_.Exception.Message) }
$asusRel = & $prov { Get-DWAsusBiosReleases (Invoke-DWCatalogGet ('https://www.asus.com/support/api/product.asmx/GetPDBIOS?website=global&model=' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')) 30) }
Write-Output ('LIVE ASUS releases parsed: ' + @($asusRel).Count + '; newest=' + @($asusRel)[0].Version + ' (' + @($asusRel)[0].Date + ')')
if (@($asusRel).Count -lt 1) { Write-Output 'LIVE FAIL: ASUS BIOS list not parsed'; $fail++ }
# 5) Probe (informational): page structure for applicability fields and paging.
try {
    $sHtml = & $prov { Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString('PCI\VEN_10DE&DEV_2684')) 30 }
    foreach ($m in [regex]::Matches($sHtml, '(?i)[^<>]{0,80}(page \d+ of \d+|searchDuration|nextPage|of \d+\))[^<>]{0,80}')) { Write-Output ('PROBE SEARCH ' + ($m.Value -replace '\s+', ' ')) }
    $gid = [regex]::Match($sHtml, '<tr id="([0-9a-f-]{36})_R\d+"').Groups[1].Value
    $dHtml = & $prov { param($g) Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + $g) 30 } $gid
    foreach ($m in [regex]::Matches($dHtml, '(?is)<(div|span)[^>]*id="[^"]*(arch|product|classif|driverClass|driverProvider|version|lastModified|msrc|supersed)[^"]*"[^>]*>.{0,260}')) { Write-Output ('PROBE DETAIL ' + (($m.Value -replace '<[^>]+>', ' ') -replace '\s+', ' ').Substring(0, [Math]::Min(220, (($m.Value -replace '<[^>]+>', ' ') -replace '\s+', ' ').Length)) + ' || ' + ([regex]::Match($m.Value, 'id="[^"]+"').Value)) }
} catch { Write-Output ('PROBE structure error: ' + $_.Exception.Message) }
try {
    $aj = (& $prov { Invoke-DWCatalogGet ('https://www.asus.com/support/api/product.asmx/GetPDBIOS?website=global&model=' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')) 30 }) | ConvertFrom-Json
    foreach ($g in @($aj.Result.Obj)) { foreach ($f in @($g.Files)) { Write-Output ('PROBE ASUSFILE group=' + $g.Name + ' v=' + $f.Version + ' rel=' + $f.IsRelease + ' title=' + $f.Title + ' date=' + $f.ReleaseDate + ' fields=' + (($f.PSObject.Properties.Name) -join ',') + ' desc=' + ((([string]$f.Description) -replace '<[^>]+>', ' ') -replace '\s+', ' ').Substring(0, [Math]::Min(90, ([string]$f.Description).Length))) } }
    foreach ($m in [regex]::Matches(($aj | ConvertTo-Json -Depth 8), '(?i)[^"]{0,40}beta[^"]{0,60}')) { Write-Output ('PROBE ASUSBETA ' + $m.Value) }
} catch { Write-Output ('PROBE ASUS fields error: ' + $_.Exception.Message) }
if ($fail) { exit 1 } else { Write-Output 'LIVE PASS' }
