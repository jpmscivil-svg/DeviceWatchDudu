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
# 4) NVIDIA's driver service through DeviceWatch (public product, simulated Windows 11 x64 desktop).
$gpu = [pscustomobject]@{ Id = 'x'; Name = 'NVIDIA Quadro P2200'; Kind = 'driver'; Provider = 'NVIDIA'; Category = 'Graphics'; InstalledVersion = '31.0.15.3000'; AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = ''; MatchDetails = ''; PrivateHardwareIds = @('PCI\VEN_10DE&DEV_1C31') }
& $prov { param($i) $script:DWHostPlatform = [pscustomobject]@{ Build = 26200; Arch = 'AMD64' }; [void](Update-DeviceWatchNvidiaDrivers -Items @($i)) } $gpu
Write-Output ('LIVE NVIDIA: status=' + $gpu.Status + ' evidence=' + $gpu.Evidence + ' latest=' + $gpu.AvailableVersion + ' page=' + $gpu.ActionTarget + ' download=' + (Test-DeviceWatchDownloadUrl $gpu.DownloadUrl))
if ($gpu.Status -ne 'Available' -or -not (Test-DeviceWatchActionTarget $gpu.ActionTarget) -or -not (Test-DeviceWatchDownloadUrl $gpu.DownloadUrl)) { Write-Output 'LIVE FAIL: NVIDIA driver service not usable'; $fail++ }
# 5) ASUS board page verified by its title.
$page = & $prov { Get-DWVerifiedAsusPage 'ProArt Z790-CREATOR WIFI' 30 }
Write-Output ('LIVE ASUS page: ' + $page)
if (-not $page) { Write-Output 'LIVE FAIL: ASUS board page not verified'; $fail++ }
# 6) LVFS firmware identity for a GUID taken from a real public LVFS device page.
try {
    $devPage = & $prov { Invoke-DWCatalogGet 'https://fwupd.org/lvfs/devices/com.lenovo.ThinkPadR1FRM.firmware' 30 }
    $g = [regex]::Match($devPage, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}').Value
    $id = & $prov { param($x) Get-DWLvfsIdentity $x $null 30 } $g
    Write-Output ('LIVE LVFS: guid=' + $g + ' name=' + $(if ($id) { $id.Name + ' url=' + $id.Url } else { 'not found' }))
    if (-not $g) { Write-Output 'LIVE NOTE: no GUID on the LVFS sample page (informational)' } elseif (-not $id) { Write-Output 'LIVE FAIL: LVFS GUID lookup did not identify a known public GUID'; $fail++ }
} catch { Write-Output ('LIVE NOTE: LVFS unreachable: ' + $_.Exception.Message) }
# 7) RME downloads page through DeviceWatch's parser (a MADIface-series interface).
$ufx = [pscustomobject]@{ Id = 'r'; Name = 'RME Fireface UFX+'; Kind = 'driver'; Provider = 'RME'; InstalledVersion = '0.9.845.0'; AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = ''; MatchDetails = ''; WindowsUpdateTitle = ''; PrivateHardwareIds = @('USB\VID_2A39&PID_3FC1') }
[void](Update-DeviceWatchRmeDrivers -Items @($ufx))
Write-Output ('LIVE RME: status=' + $ufx.Status + ' evidence=' + $ufx.Evidence + ' latest=' + $ufx.AvailableVersion + ' label=' + $ufx.StatusLabel)
if ($ufx.Status -ne 'Available' -or $ufx.AvailableVersion -notmatch '^1\.\d') { Write-Output 'LIVE FAIL: RME driver list not usable'; $fail++ }
if ($fail) { exit 1 } else { Write-Output 'LIVE PASS' }
