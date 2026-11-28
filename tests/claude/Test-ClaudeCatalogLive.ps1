#requires -Version 5.1
# CLAUDE-AUTHORED live check against the real Microsoft Update Catalog (runner only, generic IDs).
param([Parameter(Mandatory = $true)][string]$RepoRoot)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Providers.psm1') -Force
$fail = 0
# 1) Take a real hardware ID from a real catalog entry, then ask DeviceWatch about that device.
$prov = Get-Module DeviceWatch.Providers
# Simulate a Windows 11 25H2 x64 desktop for applicability (the runner itself is Windows Server).
& $prov { $script:DWHostPlatform = [pscustomobject]@{ Build = 26200; Arch = 'AMD64' } }
$seed = & $prov { $rows = Get-DWCatalogRows (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString('PCI\VEN_10DE&DEV_2684')) 30)
    $top = @($rows | Sort-Object Version -Descending)[0]; $d = Get-DWCatalogDetail (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + $top.Id) 30)
    [pscustomobject]@{ Rows = $rows.Count; TopVersion = [string]$top.Version; Id = @($d.HardwareIds | Where-Object { $_ -like 'pci\ven_10de&dev_2684*' } | Select-Object -First 1)[0]; Ids = $d.HardwareIds.Count; Models = @($d.Models).Count } }
Write-Output ('LIVE seed: parsed rows={0} topVersion={1} detailIds={2} models={3} sampleId={4}' -f $seed.Rows, $seed.TopVersion, $seed.Ids, $seed.Models, $seed.Id)
if ($seed.Rows -lt 1 -or -not $seed.Id) { Write-Output 'LIVE FAIL: could not parse real catalog pages'; $fail++ }
else {
    $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Find-DeviceWatchCatalogDriver -HardwareIds @($seed.Id.ToUpperInvariant()) -InstalledVersion '1.0.0.0'; $sw.Stop()
    Write-Output ('LIVE device lookup: status={0} version={1} title={2} checked={3} ms={4} complete={5} total={6} arch={7} os={8} na={9}' -f $r.Status, $r.Version, $r.Title, $r.Checked, $sw.ElapsedMilliseconds, $r.Complete, $r.Total, $r.ArchConfirmed, $r.OsConfirmed, $r.NotApplicable)
    if ($r.Status -ne 'Newer') { Write-Output 'LIVE FAIL: expected Newer for an old installed version'; $fail++ }
}
# 1b) Paging through the real catalog (ASP.NET postback).
$pg = & $prov { Get-DWCatalogSearch 'PCI\VEN_10DE&DEV_2684' 30 15 $null }
Write-Output ('LIVE paging: total=' + $pg.Total + ' pages=' + $pg.Pages + ' read=' + $pg.PagesRead + ' rows=' + @($pg.Rows).Count + ' complete=' + $pg.Complete)
if ($pg.Pages -gt 1 -and $pg.PagesRead -lt 2) { Write-Output 'LIVE FAIL: could not read catalog page 2'; $fail++ }
if ($pg.Pages -ge 1 -and $pg.Pages -le 15 -and -not $pg.Complete) { Write-Output 'LIVE FAIL: all pages were within the cap but the result is not complete'; $fail++ }
if (@($pg.Rows | Select-Object -ExpandProperty Id -Unique).Count -lt [Math]::Min(@($pg.Rows).Count, 26)) { Write-Output 'LIVE FAIL: pages returned duplicate rows'; $fail++ }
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
# Probe (informational): NVIDIA official driver service; catalog firmware queries.
function Get-ProbeText { param($u) try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $u -Headers @{ 'User-Agent' = 'DeviceWatch' }; return $r.Content } catch { return 'ERR ' + $_.Exception.Message } }
$t3 = Get-ProbeText 'https://www.nvidia.com/Download/API/lookupValueSearch.aspx?TypeID=3'
Write-Output ('PROBE NV type3 len=' + $t3.Length + ' p2200=' + (([regex]::Matches($t3, '(?s)<LookupValue[^>]*>(?:(?!</LookupValue>).)*P2200(?:(?!</LookupValue>).)*</LookupValue>') | ForEach-Object { $_.Value -replace '\s+', ' ' }) -join ' || ') + ' rtx4070=' + (([regex]::Matches($t3, '(?s)<LookupValue[^>]*>(?:(?!</LookupValue>).)*RTX 4070<(?:(?!</LookupValue>).)*</LookupValue>') | ForEach-Object { $_.Value -replace '\s+', ' ' }) -join ' || '))
Write-Output ('PROBE NV type3 head=' + ($t3.Substring(0, [Math]::Min(400, $t3.Length)) -replace '\s+', ' '))
$t4 = Get-ProbeText 'https://www.nvidia.com/Download/API/lookupValueSearch.aspx?TypeID=4'
Write-Output ('PROBE NV type4 (os) win11=' + (([regex]::Matches($t4, '(?s)<LookupValue[^>]*>(?:(?!</LookupValue>).)*Windows 1[01](?:(?!</LookupValue>).)*</LookupValue>') | ForEach-Object { $_.Value -replace '\s+', ' ' }) -join ' || '))
$pf = [regex]::Match($t3, '(?s)<LookupValue[^>]*ParentID="(\d+)"[^>]*>\s*<Name>Quadro P2200</Name>\s*<Value>(\d+)</Value>')
Write-Output ('PROBE NV p2200 psid=' + $pf.Groups[1].Value + ' pfid=' + $pf.Groups[2].Value)
foreach ($os in @('57', '135')) {
    $j = Get-ProbeText ('https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psid=' + $pf.Groups[1].Value + '&pfid=' + $pf.Groups[2].Value + '&osID=' + $os + '&languageCode=1033&beta=0&isWHQL=1&dltype=-1&dch=1&upCRD=0&qnf=0&sort1=0&numberOfResults=2')
    Write-Output ('PROBE NV lookup os=' + $os + ' len=' + $j.Length + ' body=' + ($j.Substring(0, [Math]::Min(1500, $j.Length)) -replace '\s+', ' '))
}
$pf2 = Get-ProbeText ('https://www.nvidia.com/Download/processFind.aspx?psid=' + $pf.Groups[1].Value + '&pfid=' + $pf.Groups[2].Value + '&osid=135&lid=1&whql=1&lang=en-us&ctk=0&dtcid=1')
Write-Output ('PROBE NV processFind len=' + $pf2.Length + ' rows=' + (([regex]::Matches($pf2, 'driverResults/\d+|details/\d+|\b5\d\d\.\d\d\b') | Select-Object -First 8 | ForEach-Object { $_.Value }) -join ','))
$q = Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_10DE&DEV_1C31&SUBSYS_131B10DE', 'PCI\VEN_10DE&DEV_1C31') -InstalledVersion '32.0.15.8299'
Write-Output ('PROBE P2200 catalog status=' + $q.Status + ' version=' + (Get-Member -InputObject $q -Name Version -ErrorAction SilentlyContinue | ForEach-Object { $q.Version }) + ' complete=' + $q.Complete + ' total=' + $q.Total + ' checked=' + $q.Checked)
foreach ($qq in @('firmware', 'System Firmware', 'Intel firmware', 'Intel Management Engine Firmware')) { $s = & $prov { param($k) Get-DWCatalogSearch $k 30 1 $null } $qq; Write-Output ('PROBE FW "' + $qq + '" total=' + $s.Total + ' kept=' + @($s.Rows).Count + ' sample=' + ((@($s.Rows) | Select-Object -First 2 | ForEach-Object { $_.Title + ' [' + $_.Classification + ']' }) -join ' ; ')) }
if ($fail) { exit 1 } else { Write-Output 'LIVE PASS' }
