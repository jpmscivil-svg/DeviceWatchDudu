#requires -Version 5.1
# CLAUDE-AUTHORED gate for the 0.6 Phase 1 completion work: ASUS package-to-INF mapping, companion-app and
# teVirtualMIDI comparisons, remembered sources and discovery, and acceptance-export accounting.
# Offline: recorded public responses (ClaudeRecordedMakerResponses.ps1) and synthetic device rows only.
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Makers.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Physical.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.SourceMemory.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.SourceRegistry.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Acceptance.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Discovery.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.ReleaseFacts.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.ProviderPipeline.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Providers.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Inventory.psm1')
. (Join-Path $PSScriptRoot 'ClaudeRecordedMakerResponses.ps1')
$script:n = 0; $script:fail = 0
function Check([string]$Id, [bool]$Ok, [string]$What) { $script:n++; if ($Ok) { Write-Output ('PASS ' + $Id + ' ' + $What) } else { $script:fail++; Write-Output ('FAIL ' + $Id + ' ' + $What) } }
function Row([string]$Name, [string]$Provider, [string]$Version, [string[]]$Ids, [hashtable]$Extra = @{}) {
    $h = @{ Id = [guid]::NewGuid().ToString('N'); Name = $Name; Kind = 'driver'; Provider = $Provider; InstalledVersion = $Version; PrivateHardwareIds = $Ids; Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = 'Not verified'; MatchDetails = ''; WindowsUpdateTitle = '' }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }; [pscustomobject]$h
}

# ---- ASUS package -> installed driver (real map, recorded package list) ----
$boardName = 'ProArt Z790-CREATOR WIFI'
$fetch = { param($url)
    if ($url -ceq 'https://www.asus.com/supportonly/proart%20z790-creator%20wifi/helpdesk_download/') { return '<title>ProArt Z790-CREATOR WIFI - Support</title>' }
    if ($url -like '*GetPDOS*') { return $RecordedAsusOS }
    if ($url -like '*osid=52') { return $RecordedAsusDrivers52 }
    throw ('unexpected ' + $url) }
$board = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $boardName -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
$rows = @(
    (Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' '23.10.0.2' @('USB\VID_8087&PID_0032&REV_0000', 'USB\VID_8087&PID_0032')),
    (Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' '22.190.0.2' @('USB\VID_8087&PID_0033&REV_0000', 'USB\VID_8087&PID_0033')),
    (Row 'Intel(R) Ethernet Controller I226-V' 'Intel' '1.1.4.43' @('PCI\VEN_8086&DEV_125B&SUBSYS_12341043&REV_04', 'PCI\VEN_8086&DEV_125B')),
    (Row 'Intel(R) Ethernet Controller I226-V' 'Intel' '2.1.5.10' @('PCI\VEN_8086&DEV_125B')),
    (Row 'Intel(R) Ethernet Controller I226-V' 'Intel' '3.0.0.1' @('PCI\VEN_8086&DEV_125B')),
    (Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0&REV_1000', 'HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0')),
    (Row 'High Definition Audio Device' 'Microsoft' '10.0.26100.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0')),
    (Row 'Synthetic gadget' 'Synthetic' '1.0.0.0' @('USB\VID_FFFF&PID_FFFF'))
)
try { $cmp = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows $rows -BoardProduct $boardName -WindowsBuild 26100 } catch { Write-Output ('DIAG ' + $_.Exception.Message + ' | ' + $_.ScriptStackTrace); throw }
$f = @{}; foreach ($x in @($cmp.Findings)) { $f[$x.RowId] = $x }
$g = { param($i) if ($f.ContainsKey($rows[$i].Id)) { $f[$rows[$i].Id] } else { $null } }
Check 'C-M01' ($board.Complete -and $cmp.Mapped -gt 0 -and $cmp.Unmapped -eq 0) ('Recorded ASUS list: every listed package is in the INF map (mapped=' + $cmp.Mapped + ', unmapped=' + $cmp.Unmapped + ')')
$a = & $g 0; Check 'C-M02' ($a -and $a.Result -eq 'UpdateAvailable' -and $a.Published -eq '23.80.0.3' -and $a.Evidence -eq 'Confirmed') ('AX210 Bluetooth (PID 0032) 23.10.0.2 -> ASUS INF 23.80.0.3 (' + $(if ($a) { $a.Result + ' ' + $a.Published } else { 'none' }) + ')')
$a = & $g 1; Check 'C-M03' ($a -and $a.Result -eq 'UpToDate' -and $a.Published -eq '22.190.0.2') ('AX211 Bluetooth (PID 0033): newest ASUS package does not list it, so the AX211 package 22.190.0.2 is the answer (' + $(if ($a) { $a.Result + ' ' + $a.Published } else { 'none' }) + ')')
$a = & $g 2; Check 'C-M04' ($a -and $a.Result -eq 'UpdateAvailable' -and $a.Published -eq '1.1.4.45') ('I226 on the 1.1 driver branch -> 1.1.4.45 from inside the 2.1.5.10 package, not the package number (' + $(if ($a) { $a.Result + ' ' + $a.Published } else { 'none' }) + ')')
$a = & $g 3; Check 'C-M05' ($a -and $a.Result -eq 'UpToDate' -and $a.Published -eq '2.1.5.10') 'I226 on the 2.1 branch at 2.1.5.10 is current'
$a = & $g 4; Check 'C-M06' ($a -and $a.Result -eq 'CantCheck' -and $a.Reason -match 'branch') 'An installed branch ASUS does not ship gets no claim'
$a = & $g 5; Check 'C-M07' ($a -and $a.Result -eq 'UpToDate' -and $a.Published -eq '6.0.9400.1') 'Realtek codec matched by its exact HDAUDIO ID; 6.0.9400.1 current'
$a = & $g 6; Check 'C-M08' ($a -and $a.Result -eq 'CantCheck' -and $a.Reason -match 'not comparable') 'Microsoft in-box driver on the same codec: ASUS driver shown, versions not compared'
Check 'C-M09' ($null -eq (& $g 7)) 'A device no ASUS INF lists gets no board finding'
$pmt = Row 'Intel(R) Platform Monitoring Technology Driver' 'Intel(R) Platform Monitoring Technology Device' '10.0.26100.1000' @('PCI\VEN_8086&DEV_A77D')
$c15 = @((Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($pmt) -BoardProduct $boardName -WindowsBuild 26100).Findings)
Check 'C-M15' ($c15.Count -eq 1 -and $c15[0].Result -eq 'CantCheck' -and $c15[0].Reason -match 'numbering') ('Real PC: a Windows-numbered driver (10.0.26100.x) is not compared with a board package INF (10.1.x) (' + $(if ($c15.Count) { $c15[0].Result + ': ' + $c15[0].Reason } else { 'no finding' }) + ')')
$none = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows $rows -BoardProduct 'ProArt Z790-CREATOR' -WindowsBuild 26100
Check 'C-M10' (@($none.Findings).Count -eq 0) 'A different board variant is never compared against this map'
$stale = $board.PSObject.Copy(); $stale.Packages = @($board.Packages | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.Category -eq 'Bluetooth' -and $c.Version -eq '23.80.0.3') { $c.Version = '99.0.0.1'; $c.Date = '2099/01/01' }; $c })
$cs = Compare-DeviceWatchAsusBoardDrivers -Board $stale -Rows @($rows[0]) -BoardProduct $boardName -WindowsBuild 26100
$a11 = @($cs.Findings)
Check 'C-M11' ($cs.Unmapped -eq 1 -and $a11.Count -eq 1 -and $a11[0].Result -eq 'CantCheck' -and $a11[0].Reason -match 'not in the local package map') 'A package newer than the map is never compared, and blocks an "up to date" claim in its category'
$wu = Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' '23.10.0.2' @('USB\VID_8087&PID_0032&REV_0000', 'USB\VID_8087&PID_0032') @{ Status = 'Available'; Evidence = 'Confirmed'; WindowsUpdateTitle = 'Intel - Bluetooth - 23.90.0.1' }
$plain = Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' '23.10.0.2' @('USB\VID_8087&PID_0032&REV_0000', 'USB\VID_8087&PID_0032')
$c2 = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($wu, $plain) -BoardProduct $boardName -WindowsBuild 26100
Set-DeviceWatchAsusBoardFindings -Rows @($wu, $plain) -Comparison $c2 -PageUrl $board.Url
$pf = New-DWComponentFinding $plain
Check 'C-M12' ($wu.WindowsUpdateTitle -and $wu.Status -eq 'Available' -and [string]$wu.ManufacturerResult -match 'ASUS' -and $pf.Result -eq 'UpdateAvailable' -and $plain.AvailableVersion -eq '23.80.0.3' -and (Test-DeviceWatchMakerLink $plain.ActionTarget)) 'Rows: a Windows Update offer is kept with ASUS shown beside it; a plain row becomes Update available with the board page as its action'
# ---- Round 11 review: a board-maker "current" never erases a possible newer driver from another source ----
$mv = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0&REV_1000', 'HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0') @{ Status = 'Review'; Evidence = 'Possible'; AvailableVersion = '6.0.9999.1'; MatchDetails = 'Microsoft Update Catalog lists a synthetic package (version 6.0.9999.1).' }
$c16 = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($mv) -BoardProduct $boardName -WindowsBuild 26100
Set-DeviceWatchAsusBoardFindings -Rows @($mv) -Comparison $c16
$f16 = New-DWComponentFinding $mv
Check 'C-M16' (@($c16.Findings)[0].Result -eq 'UpToDate' -and $mv.Evidence -eq 'Possible' -and $f16.Result -eq 'CantCheck' -and $f16.Reason -match 'Microsoft Update Catalog' -and $f16.Reason -match 'ASUS board support' -and $mv.StatusLabel -match 'newer driver may exist') ('ASUS "latest installed" keeps the catalog''s possible newer driver beside it (' + $mv.Evidence + ' / ' + $f16.Result + ')')
$m17a = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0') @{ CatalogResult = 'Error' }
$m17b = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0') @{ CatalogResult = 'NotFound' }
foreach ($m17 in @($m17a, $m17b)) { Set-DeviceWatchAsusBoardFindings -Rows @($m17) -Comparison (Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($m17) -BoardProduct $boardName -WindowsBuild 26100) }
Check 'C-M17' ((New-DWComponentFinding $m17a).Result -eq 'CantCheck' -and $m17a.MatchDetails -match 'not ruled out' -and (New-DWComponentFinding $m17b).Result -eq 'UpToDate') ('ASUS "latest installed" is up to date only when the Microsoft Update Catalog was checked for the device (' + (New-DWComponentFinding $m17a).Result + '/' + (New-DWComponentFinding $m17b).Result + ')')
$m18 = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0') @{ CatalogResult = 'Current'; Status = 'Review'; Evidence = 'Unavailable'; StatusLabel = 'Newest Windows Update catalog driver installed; maker''s own downloads not checked'; MatchDetails = 'The installed version matches the newest Microsoft Update Catalog driver for this exact hardware ID (6.0.9400.1).' }
$m18c = Row 'Synthetic printer USB' 'Synthetic Printers' '46.2.0.1' @('USB\VID_1234&PID_5678&MI_03') @{ CatalogResult = 'Current'; Status = 'Review'; Evidence = 'Unavailable'; StatusLabel = 'Newest Windows Update catalog driver installed; maker''s own downloads not checked' }
Set-DeviceWatchAsusBoardFindings -Rows @($m18, $m18c) -Comparison (Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($m18, $m18c) -BoardProduct $boardName -WindowsBuild 26100)
$f18 = New-DWComponentFinding $m18; $f18c = New-DWComponentFinding $m18c
Check 'C-M18' ($f18.Result -eq 'UpToDate' -and $f18.Reason -match 'ASUS' -and $f18.Reason -match 'Microsoft Update Catalog' -and $f18c.Result -eq 'CantCheck') ('Catalog match plus the board maker''s newest = up to date with both sources shown; a catalog match alone is not (' + $f18.Result + '/' + $f18c.Result + ')')
# ---- Round 12: a board package can carry another maker's driver; the INF's own provider decides comparability ----
$m19map = [pscustomobject]@{ Board = $boardName; Packages = @([pscustomobject]@{ Id = 'syn-tbt'; Os = @('52'); Category = 'Thunderbolt'; Version = '9.9.9.0'; Read = $true; Infs = @([pscustomobject]@{ DriverVer = '1.0.10.5'; Ids = @('ACPI\SYN3515'); Provider = 'Texas Instruments' }, [pscustomobject]@{ DriverVer = '2.0.0.9'; Ids = @('ACPI\SYN1137'); Provider = 'Intel' }) }) }
$m19board = [pscustomobject]@{ Complete = $true; Packages = @([pscustomobject]@{ Id = 'syn-tbt'; Version = '9.9.9.0'; Category = 'Thunderbolt'; Name = 'Intel(R) Thunderbolt Driver'; Date = '2025/05/16' }) }
$m19ti = Row 'TPS659xx Device' 'Texas Instruments' '1.0.10.2' @('ACPI\SYN3515')
$m19ms = Row 'Generic synthetic device' 'Microsoft' '1.0.0.1' @('ACPI\SYN1137')
$c19 = Compare-DeviceWatchAsusBoardDrivers -Board $m19board -Rows @($m19ti, $m19ms) -BoardProduct $boardName -WindowsBuild 26100 -Map $m19map
$f19 = @($c19.Findings)
Check 'C-M19' ($f19.Count -eq 2 -and $f19[0].Result -eq 'UpdateAvailable' -and $f19[0].Published -eq '1.0.10.5' -and $f19[1].Result -eq 'CantCheck' -and $f19[1].Reason -match 'not comparable') ('A Texas Instruments driver inside an Intel package is compared with the installed TI driver; a different provider is still not compared (' + (@($f19 | ForEach-Object { $_.Result }) -join '/') + ')')
# ---- Round 12 (GPT Option B): Windows Update on this PC as the second source when the catalog is unavailable ----
$wuOk = [pscustomobject]@{ Success = $true; Partial = $false; Cancelled = $false; TimedOut = $false; IncludesOptional = $true; IncludesHidden = $false; PolicyRestricted = $false; PolicyReason = ''; CompletedAt = [datetime]::UtcNow.ToString('o'); CheckedAt = [datetime]::UtcNow.ToString('o')
    Updates = @([pscustomobject]@{ Id = 'u1'; Title = 'Synthetic optional driver'; DriverClass = 'Net'; HardwareIds = @('PCI\VEN_1111&DEV_0001'); BrowseOnly = $true; IsHidden = $false; Provider = 'Synthetic' }, [pscustomobject]@{ Id = 'u2'; Title = 'Synthetic hidden driver'; DriverClass = 'Net'; HardwareIds = @('PCI\VEN_1111&DEV_0002'); BrowseOnly = $true; IsHidden = $true; Provider = 'Synthetic' }) }
$mrow = { param($id) [pscustomobject]@{ Id = $id; Name = 'Synthetic ' + $id; Kind = 'driver'; Provider = 'Synthetic'; InstalledVersion = '1.0.0.0'; AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = ''; PrivateHardwareIds = @($id); PrivateCompatibleIds = @(); WindowsUpdateTitle = '' } }
$mg = @(Merge-DeviceWatchUpdates -Items @((& $mrow 'PCI\VEN_1111&DEV_0001'), (& $mrow 'PCI\VEN_1111&DEV_0002'), (& $mrow 'PCI\VEN_1111&DEV_0003')) -ScanResult $wuOk)
$wuCopy = { param([hashtable]$h) $o = $wuOk.PSObject.Copy(); foreach ($k in $h.Keys) { $o.$k = $h[$k] }; $o }
$px = { param($scan) [string]@(Merge-DeviceWatchUpdates -Items @((& $mrow 'PCI\VEN_1111&DEV_0003')) -ScanResult $scan)[0].WindowsUpdateProof }
$legacy = [pscustomobject]@{ Success = $true; Partial = $false; Cancelled = $false; TimedOut = $false; Updates = @(); CheckedAt = '' }
Check 'C-W04' ($mg.Count -eq 3 -and $mg[0].WindowsUpdateProof -eq 'Offer' -and $mg[0].Status -eq 'Available' -and $mg[1].WindowsUpdateProof -eq 'HiddenOffer' -and -not $mg[1].WindowsUpdateTitle -and $mg[2].WindowsUpdateProof -eq 'NoOffer' -and (& $px (& $wuCopy @{ Success = $false; Partial = $true })) -eq 'NotProof' -and (& $px (& $wuCopy @{ Cancelled = $true })) -eq 'NotProof' -and (& $px (& $wuCopy @{ TimedOut = $true })) -eq 'NotProof' -and (& $px (& $wuCopy @{ PolicyRestricted = $true; PolicyReason = 'updates come from a managed update server' })) -eq 'Restricted' -and (& $px (& $wuCopy @{ Success = $false })) -eq 'NotProof' -and (& $px $legacy) -eq 'NotProof' -and (& $px (& $wuCopy @{ IncludesOptional = $false })) -eq 'NotProof') ('Windows Update: optional offers count as offers; a hidden offer a scan reports blocks proof and is not shown; only a complete, unrestricted scan that included optional offers proves "no offer" (' + (@($mg | ForEach-Object { $_.WindowsUpdateProof }) -join '/') + ')')
$m20 = { param([hashtable]$x) $h = @{ CatalogResult = 'Error'; CatalogUnavailable = $true; Status = 'Review'; Evidence = 'Unavailable'; WindowsUpdateProof = 'NoOffer'; WindowsUpdateProofAt = [datetime]::UtcNow.AddMinutes(-20).ToString('o'); MatchDetails = 'The Microsoft Update Catalog returned no results even for a device it always lists, so it is unavailable from this PC right now; it was not checked.' }; foreach ($k in $x.Keys) { $h[$k] = $x[$k] }
    $r = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' '6.0.9400.1' @('HDAUDIO\FUNC_01&VEN_10EC&DEV_0233&SUBSYS_104312A0') $h
    Set-DeviceWatchAsusBoardFindings -Rows @($r) -Comparison (Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($r) -BoardProduct $boardName -WindowsBuild 26100); $r }
$v20 = & $m20 @{}; $f20 = New-DWComponentFinding $v20
$s20 = New-DWComponentFinding (& $m20 @{ WindowsUpdateProofAt = [datetime]::UtcNow.AddHours(-8).ToString('o') })
$r20 = & $m20 @{ WindowsUpdateProof = 'Restricted'; WindowsUpdatePolicy = 'updates come from a managed update server' }
$e20 = New-DWComponentFinding (& $m20 @{ CatalogUnavailable = $false })
$h20 = & $m20 @{ WindowsUpdateProof = 'HiddenOffer' }
$p20 = & $m20 @{ Evidence = 'Possible'; AvailableVersion = '6.0.9999.1'; MatchDetails = 'Microsoft Update Catalog lists a synthetic package (version 6.0.9999.1).' }
Check 'C-M20' ($f20.Result -eq 'CantCheck' -and $v20.StatusLabel -match 'not confirmed as the newest' -and $v20.MatchDetails -match 'Catalog was unavailable' -and $v20.MatchDetails -match 'offered no driver' -and $v20.MatchDetails -match 'does not show the driver is the newest' -and $v20.MatchDetails -match 'ASUS board support' -and $s20.Result -eq 'CantCheck' -and (New-DWComponentFinding $r20).Result -eq 'CantCheck' -and $r20.MatchDetails -match 'managed update server' -and $e20.Result -eq 'CantCheck' -and (New-DWComponentFinding $h20).Result -eq 'CantCheck' -and $h20.MatchDetails -match 'hidden' -and (New-DWComponentFinding $p20).Result -eq 'CantCheck' -and $p20.Evidence -eq 'Possible') ('B1 (Round 13, reproduces the board Ethernet false claim): catalog unavailable + ASUS newest + no Windows Update offer is NOT up to date; each source''s own result is reported (' + $f20.Result + '/' + $s20.Result + '/' + (New-DWComponentFinding $r20).Result + '/' + $e20.Result + ')')
$t21 = & $m20 @{ CatalogResult = 'Stopped'; CatalogUnavailable = $false; MatchDetails = 'The Microsoft Update Catalog check stopped at its time limit before this device; it was not checked.' }
Check 'C-M21' ((New-DWComponentFinding $t21).Result -eq 'CantCheck' -and $t21.MatchDetails -match 'stopped at its time limit before this device, so a newer compatible driver is not ruled out' -and $t21.MatchDetails -notmatch 'not recent enough' -and $t21.MatchDetails -notmatch 'was unavailable') ('Round 13 reproduction (board audio codec): a catalog stopped by its time limit is reported as exactly that, not as a stale Windows Update scan (' + (New-DWComponentFinding $t21).Result + ')')
$t22c = & $m20 @{ CatalogResult = 'CompatibleOnly'; CatalogUnavailable = $false; MatchDetails = 'The Microsoft Update Catalog has a generic driver (6.0.9000.1) that matches only a compatible ID; not treated as an update for this exact device.' }
$t22u = & $m20 @{ CatalogResult = 'CurrentUnconfirmed'; CatalogUnavailable = $false; MatchDetails = 'The newest Microsoft Update Catalog driver for this hardware ID is 6.0.9400.1, but the catalog does not confirm it targets this Windows version and architecture.' }
$t22n = & $m20 @{ CatalogResult = 'NotFound'; CatalogUnavailable = $false; MatchDetails = 'No driver for this device, Windows version and architecture was found in the Microsoft Update Catalog.' }
$t22k = & $m20 @{ CatalogResult = 'Current'; CatalogUnavailable = $false; MatchDetails = 'The installed version matches the newest Microsoft Update Catalog driver for this exact hardware ID (6.0.9400.1).' }
Check 'C-M22' ((New-DWComponentFinding $t22c).Result -eq 'CantCheck' -and $t22c.MatchDetails -match 'only by a compatible ID' -and (New-DWComponentFinding $t22u).Result -eq 'CantCheck' -and $t22u.MatchDetails -match 'not confirmed for this Windows version' -and (New-DWComponentFinding $t22n).Result -eq 'UpToDate' -and (New-DWComponentFinding $t22k).Result -eq 'UpToDate') ('Final review: ASUS newest counts as up to date only with conclusive catalog evidence (NotFound/Current), never with a compatible-ID-only or unconfirmed-platform match (' + (@($t22c, $t22u, $t22n, $t22k) | ForEach-Object { (New-DWComponentFinding $_).Result }) -join '/' + ')')
# ---- Real PC: catalog rows whose version column says "n/a" carry the version in the title ----
$catRow = { param($id, $title, $prod, $ver) '<tr id="' + $id + '_R1"><td id="x_C0_R1"></td><td id="x_C1_R1"><a>' + $title + '</a></td><td id="x_C2_R1">' + $prod + '</td><td id="x_C3_R1">Drivers (Networking)</td><td id="x_C4_R1">4/22/2024</td><td id="x_C5_R1">' + $ver + '</td><td id="x_C6_R1">132 KB</td></tr>' }
$catHtml = (& $catRow '11111111-1111-1111-1111-111111111111' 'Marvell - Net - 3.1.10.0' 'Windows 11 Client, version 24H2 and later, Servicing Drivers' 'n/a') + (& $catRow '22222222-2222-2222-2222-222222222222' 'Intel net Driver Update (24.40.0.4)' 'Windows 11 Client, version 24H2 and later' 'n/a') + (& $catRow '33333333-3333-3333-3333-333333333333' 'Synthetic driver without a version' 'Windows 11 Client, version 24H2 and later' 'n/a') + (& $catRow '44444444-4444-4444-4444-444444444444' 'Marvell - Net - 3.1.7.0' 'Windows 11 Client, version 22H2 and later' '3.1.7.0')
$catRows = @(& (Get-Module DeviceWatch.Providers) { param($h) $x = Get-DWCatalogRows $h; foreach ($r in $x) { $r } } $catHtml)
Check 'C-C07' ($catRows.Count -eq 3 -and @($catRows | ForEach-Object { $_.Version.ToString() }) -join ',' -eq '3.1.10.0,24.40.0.4,3.1.7.0') ('Catalog rows with "n/a" in the version column take the version from the end of the title; a title without one is skipped (' + (@($catRows | ForEach-Object { $_.Version.ToString() }) -join ',') + ')')
# ---- Round 11 review: narrow official Intel Wi-Fi checker ----
$wifiPage = '<h1>Intel Wireless Wi-Fi Drivers for Windows 10 and Windows 11</h1><p>The 24.80.0 package installs the Wi-Fi driver version 24.80.0.2 for the following Intel&reg; Wireless Adapters:</p><p>Windows&reg; 10 64-bit/ Windows 11*</p><ul><li>Intel&reg; Wi-Fi 7 BE200</li><li>Intel&reg; Wi-Fi 6E AX411 (Gig+)</li><li>Intel&reg; Wi-Fi 6E AX211 (Gig+)</li><li>Intel&reg; Wi-Fi 6E AX210 (Gig+)</li></ul><h2>Notes</h2>'
$wifiOld = '<p>The 24.20.2 package installs the Windows&reg; 10 or Windows 11* Wi-Fi drivers for the following Intel&reg; Wireless Adapters:</p><p>Windows&reg; 10 64-bit/ Windows 11*</p><ul><li>24.20.2.1 for BE213, BE211, AX411, AX211, AX210</li><li>23.160.0.4 for AX101</li></ul><p>Notes</p>'
$wf = { param($html) { param($u) $html }.GetNewClosure() }
$wr = { param($ver, $name, $extra) $h = @{}; if ($extra) { $h = $extra }; Row $name 'Intel' $ver @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086', 'PCI\VEN_8086&DEV_7A70') $h }
$w1 = & $wr '24.80.0.2' 'Intel(R) Wi-Fi 6E AX211 160MHz' $null; $w2 = & $wr '24.70.0.5' 'Intel(R) Wi-Fi 6E AX211 160MHz' $null
$w3 = & $wr '23.160.0.4' 'Intel(R) Wi-Fi 6 AX101' $null; $w4 = & $wr '24.10.0.4' 'Intel(R) Wi-Fi 6E AX211 160MHz' $null
$w5 = & $wr '24.70.0.5' 'Intel(R) Wi-Fi 6E AX211 160MHz' $null; $w6 = & $wr '24.70.0.5' 'Intel(R) Wi-Fi 6E AX211 160MHz' $null
$w7 = & $wr '24.70.0.5' 'Intel(R) Wi-Fi 6E AX211 160MHz' @{ Status = 'Review'; Evidence = 'Possible'; AvailableVersion = '24.90.0.1'; MatchDetails = 'Microsoft Update Catalog lists 24.90.0.1.' }
$bt = Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' '23.10.0.2' @('USB\VID_8087&PID_0033')
Update-DeviceWatchIntelWifiDrivers -Items @($w1, $w2, $w3, $bt, $w7) -Fetcher (& $wf $wifiPage) -WindowsBuild 26100 -Architecture AMD64
Update-DeviceWatchIntelWifiDrivers -Items @($w4) -Fetcher (& $wf $wifiOld) -WindowsBuild 26100 -Architecture AMD64
Update-DeviceWatchIntelWifiDrivers -Items @($w5) -Fetcher (& $wf $wifiPage) -WindowsBuild 26100 -Architecture ARM64
Update-DeviceWatchIntelWifiDrivers -Items @($w6) -Fetcher ({ param($u) throw 'The remote server returned an error: (403) Forbidden.' }) -WindowsBuild 26100 -Architecture AMD64
$wfind = { param($r) New-DWComponentFinding $r }
Check 'C-W01' ((& $wfind $w1).Result -eq 'UpToDate' -and $w1.SourceUrl -match 'intel\.com' -and (Test-DeviceWatchMakerLink $w1.SourceUrl) -and (& $wfind $w2).Result -eq 'UpdateAvailable' -and $w2.AvailableVersion -eq '24.80.0.2') ('Intel Wi-Fi: AX211 at 24.80.0.2 is current, 24.70.0.5 -> 24.80.0.2, from Intel''s package page (' + (& $wfind $w1).Result + '/' + (& $wfind $w2).Result + ')')
Check 'C-W02' ((& $wfind $w3).Result -eq 'CantCheck' -and $w3.MatchDetails -match 'does not name' -and $bt.Evidence -eq 'Unchecked' -and (& $wfind $w5).Result -eq 'CantCheck' -and $w5.MatchDetails -match 'not confirmed' -and (& $wfind $w6).Result -eq 'CantCheck' -and $w6.MatchDetails -match 'refused') 'Intel Wi-Fi: an adapter the page does not list, a Bluetooth part, ARM64, or a refused request -> no claim, each with its reason'
Check 'C-W03' ((& $wfind $w4).Result -eq 'UpdateAvailable' -and $w4.AvailableVersion -eq '24.20.2.1' -and $w7.Evidence -eq 'Possible' -and $w7.MatchDetails -match 'Microsoft Update Catalog' -and $w7.MatchDetails -match 'Intel') ('Intel Wi-Fi: per-adapter list form read; a newer possible driver from the catalog is kept beside Intel''s answer (' + (& $wfind $w4).Result + ' ' + $w4.AvailableVersion + ' | ' + $w4.MatchDetails + ' | ' + $w7.Evidence + ': ' + $w7.MatchDetails + ')')
Check 'C-W05' ((& $wfind $w6).Result -eq 'CantCheck' -and $w6.ActionTarget -ceq 'https://www.intel.com/content/www/us/en/support/detect.html' -and (Test-DeviceWatchMakerLink $w6.ActionTarget) -and $w6.MatchDetails -match 'Driver & Support Assistant') ('Intel refused: still unable to verify, with Intel''s official update assistant as the action (' + (& $wfind $w6).Result + ')')

# ---- Companion apps and teVirtualMIDI ----
$reader = { param($installed) { param($names, $publishers) foreach ($v in $installed) { [pscustomobject]@{ Version = $v } } }.GetNewClosure() }
$sd = { param($u) $RecordedElgato }
$m = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher $sd -InstalledReader (& $reader @('7.6.1.23033')) -Architecture AMD64 -WindowsBuild 26100
Check 'C-S01' ($m.Result -eq 'UpToDate' -and $m.Evidence -eq 'Current' -and $m.Installed -eq '7.6.1.23033' -and $m.Reason -match 'firmware is a separate check') ('Stream Deck app 7.6.1.<build> equals published 7.6.1 (' + $m.Result + ')')
$m = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher $sd -InstalledReader (& $reader @('7.5.1.22901')) -Architecture AMD64 -WindowsBuild 26100
Check 'C-S02' ($m.Result -eq 'UpdateAvailable' -and $m.Evidence -eq 'Confirmed' -and $m.Published -eq '7.6.1') 'Stream Deck app 7.5.1 -> 7.6.1 available for Windows'
$m = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher $sd -InstalledReader (& $reader @()) -Architecture AMD64 -WindowsBuild 26100
Check 'C-S03' ($m.Result -eq 'CantCheck' -and $m.Reason -match 'not installed' -and $m.Published -eq '7.6.1') 'Stream Deck app not installed: published release shown, no claim'
$m = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher $sd -InstalledReader (& $reader @('7.5.1.22901', '7.6.1.23033')) -Architecture AMD64 -WindowsBuild 26100
Check 'C-S04' ($m.Result -eq 'CantCheck' -and $m.Reason -match 'More than one') 'Two registered Stream Deck versions: no comparison'
$noWin = $RecordedElgato -replace 'Windows Elgato Stream Deck [0-9.]+\.msi', 'macOS only'
$m = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher ({ param($u) $noWin }.GetNewClosure()) -InstalledReader (& $reader @('7.5.1.22901')) -Architecture AMD64 -WindowsBuild 26100
Check 'C-S05' ($m.Result -eq 'CantCheck') 'A Stream Deck release without a Windows download is not offered to Windows'
$jb = { param($u) $RecordedJabra }
$m = Get-DeviceWatchMakerFinding -Names @('Jabra Speak 410') -Fetcher $jb -InstalledReader (& $reader @('8.4.30601')) -Architecture AMD64 -WindowsBuild 26100
$m2 = Get-DeviceWatchMakerFinding -Names @('Jabra Speak 410') -Fetcher $jb -InstalledReader (& $reader @('8.5.32302')) -Architecture AMD64 -WindowsBuild 26100
$m3 = Get-DeviceWatchMakerFinding -Names @('Jabra Speak 410') -Fetcher $jb -InstalledReader (& $reader @('8.4.30601')) -Architecture x86 -WindowsBuild 26100
Check 'C-S06' ($m.Result -eq 'UpdateAvailable' -and $m.Published -eq '8.5.32302' -and $m2.Result -eq 'UpToDate' -and $m3.Result -eq 'CantCheck') 'Jabra Direct: 8.4 -> 8.5.32302 on x64; 8.5.32302 current; 32-bit Windows gets no claim'
$uc = '<h1>FaderPort</h1><a>Universal Control v5.1.1.113315 Download (Windows)</a><a>Universal Control v5.1.0.112930 Download (Windows)</a><a>Universal Control v9.0.0.1 Download (Mac)</a>'
$ucf = { param($u) $uc }.GetNewClosure()
$m = Get-DeviceWatchMakerFinding -Names @('FaderPort 2') -Fetcher $ucf -InstalledReader (& $reader @('5.1.1.113315')) -Architecture AMD64 -WindowsBuild 26100
$m2 = Get-DeviceWatchMakerFinding -Names @('FaderPort 2') -Fetcher $ucf -InstalledReader (& $reader @('5.1.0.112930')) -Architecture AMD64 -WindowsBuild 26100
$m3 = Get-DeviceWatchMakerFinding -Names @('FaderPort 2') -Fetcher $ucf -InstalledReader (& $reader @('5.1.0.112930')) -Architecture ARM64 -WindowsBuild 26100
Check 'C-S07' ($m.Result -eq 'UpToDate' -and $m2.Result -eq 'UpdateAvailable' -and $m2.Published -eq '5.1.1.113315' -and $m3.Result -eq 'CantCheck' -and $m.Scope -eq 'MakerApp') 'Universal Control: current, update from 5.1.0, and no claim on ARM64; scope stays companion software'
$loop = '<p>loopMIDI</p><p>Virtual MIDI driver for Windows 7 up to Windows 10, 32 and 64 bit</p><a href="https://www.tobias-erichsen.de/wp-content/uploads/2020/01/loopMIDISetup_1_0_16_27.zip">Download</a>'
$tf = { param($u) if ($u -like '*loopmidi*') { $loop } else { throw 'rtp not used' } }.GetNewClosure()
$only = { param($v) { param($names, $publishers) if ($names[0] -eq 'loopMIDI' -and $v) { [pscustomobject]@{ Version = $v } } }.GetNewClosure() }
$t1 = Get-DeviceWatchMakerFinding -Names @('teVirtualMIDI') -Fetcher $tf -InstalledReader (& $only '1.0.16.27') -WindowsBuild 26100
$t2 = Get-DeviceWatchMakerFinding -Names @('teVirtualMIDI') -Fetcher $tf -InstalledReader (& $only '1.0.15.26') -WindowsBuild 26100
$t3 = Get-DeviceWatchMakerFinding -Names @('teVirtualMIDI') -Fetcher $tf -InstalledReader (& $only '1.0.15.26') -WindowsBuild 19045
$t4 = Get-DeviceWatchMakerFinding -Names @('teVirtualMIDI') -Fetcher $tf -InstalledReader (& $only '') -WindowsBuild 26100
Check 'C-T01' ($t1.Result -eq 'UpToDate' -and $t1.Reason -match 'Windows 10' -and $t2.Result -eq 'CantCheck' -and $t2.Evidence -eq 'Possible' -and $t3.Result -eq 'UpdateAvailable' -and $t3.Published -eq '1.0.16.27' -and $t4.Result -eq 'CantCheck' -and $t4.Reason -match 'another program') ('teVirtualMIDI via loopMIDI: current; newer but Windows 11 unlisted -> no claim; Windows 10 -> update; not from loopMIDI -> other program (' + $t1.Result + '/' + $t2.Result + '/' + $t3.Result + '/' + $t4.Result + ')')

# ---- Remembered sources, recovery and discovery ----
$dir = Join-Path ([IO.Path]::GetTempPath()) ('dw-claude-src-' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($dir); $reg = Join-Path $dir 'sources.json'
try {
    $ok = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher $sd -InstalledReader (& $reader @('7.6.1.23033')) -Architecture AMD64 -WindowsBuild 26100
    $saved = Save-DeviceWatchUsedSource $ok @('Stream Deck XL') -RegistryPath $reg
    $rec = Get-DeviceWatchRememberedSource -Product 'StreamDeck' -Names @('Stream Deck XL') -Scope 'MakerApp' -RegistryPath $reg
    Check 'C-R01' ($saved -and $rec -and $rec.Url -ceq $ok.SourceUrl -and $rec.ConfirmedBy -eq 'auto') 'The official page a publisher check used is remembered for that model'
    $offline = { param($u, $m) throw 'offline' }
    $down = Get-DeviceWatchMakerFinding -Names @('Stream Deck XL') -Fetcher { param($u) throw 'offline' } -InstalledReader (& $reader @('7.6.1.23033')) -Architecture AMD64 -WindowsBuild 26100
    $notSaved = Save-DeviceWatchUsedSource $down @('Stream Deck XL') -RegistryPath $reg
    $down = Invoke-DeviceWatchSourceRecovery -Finding $down -Names @('Stream Deck XL') -Installed '7.6.1.23033' -Fetcher $offline -RegistryPath $reg
    Check 'C-R02' ((-not $notSaved) -and $down.Result -eq 'CantCheck' -and $down.SourceUrl -ceq $ok.SourceUrl -and $down.Reason -match 'answered last time') 'Publisher down: remembered page re-read live, still down -> no claim, last working page linked'
    $counter = [pscustomobject]@{ Search = 0 }
    $search = New-DWSearchProvider 'fixture' ({ param($q) $counter.Search++; [pscustomobject]@{ Url = 'https://www.samsung.com/semiconductor/minisite/ssd/download/tools/'; Title = 'SEARCH-RESPONSE-TITLE' } }.GetNewClosure())
    $page = { param($u, $mk) [pscustomobject]@{ Url = $u; Content = '<h1>Samsung Magician</h1><table><tr><td>Synthetic SSD 990 Model</td><td>Firmware version 1.2.3 for Windows 11 x64</td><td>2026-10-01</td></tr></table>' } }
    $d1 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.0' -SearchProvider $search -Fetcher $page -RegistryPath $reg -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
    $raw1 = [IO.File]::ReadAllText($reg)
    Check 'C-R03' ($d1.Found -and $d1.SearchUsed -and $d1.Result -eq 'CantCheck' -and $d1.Published -eq '1.2.3' -and $d1.Evidence -eq 'Possible' -and $d1.Reason -match '^Possible update' -and $d1.Reason -match 'no reviewed compatibility rule' -and $raw1 -match 'Synthetic SSD 990 Model' -and $raw1 -notmatch 'SEARCH-RESPONSE-TITLE') 'Search lead -> official page read and verified -> firmware 1.2.3 found as a POSSIBLE update (no compatibility rule) and the page remembered automatically; the search response is not stored'
    $d2 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.3' -SearchProvider $search -Fetcher $page -RegistryPath $reg -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
    Check 'C-R04' ($d2.Found -and -not $d2.SearchUsed -and $counter.Search -eq 1 -and $d2.Result -eq 'CantCheck' -and $d2.Evidence -eq 'Possible' -and $d2.Published -eq '1.2.3' -and $d2.Reason -match '^Appears current') 'Next check goes straight to the remembered page (no search) and re-reads it live: 1.2.3 appears current, not confirmed'
    Confirm-DeviceWatchSource -Record $d2.Record -RegistryPath $reg; $raw2 = [IO.File]::ReadAllText($reg)
    Confirm-DeviceWatchSource -Record $d2.Record -Forget -RegistryPath $reg; $raw3 = [IO.File]::ReadAllText($reg)
    $src3 = @(($raw3 | ConvertFrom-Json).sources | Where-Object { $_.Model -eq 'Synthetic SSD 990 Model' })
    Check 'C-R05' ($raw2 -match '"ConfirmedBy":\s*"user"' -and $src3.Count -eq 0) 'Optional user controls: "Right page" marks it confirmed; "Wrong page" forgets it'
    $moved = { param($u, $mk) if ($u -like '*tools/') { throw 'gone' } else { [pscustomobject]@{ Url = $u; Content = '<li>Synthetic SSD 990 Model firmware 1.2.4 Windows 10/11 64-bit</li>' } } }
    $search2 = New-DWSearchProvider 'fixture2' ({ param($q) [pscustomobject]@{ Url = 'https://www.samsung.com/semiconductor/minisite/ssd/download/firmware/'; Title = 't' } })
    Confirm-DeviceWatchSource -Record $d2.Record -RegistryPath $reg   # "Right page" again: restores the page and lifts the exclusion
    $m1 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.3' -SearchProvider $search2 -Fetcher $moved -RegistryPath $reg -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
    $m2 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.3' -SearchProvider $search2 -Fetcher $moved -RegistryPath $reg -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
    $raw4 = [IO.File]::ReadAllText($reg)
    Check 'C-R06' ((-not $m1.Found) -and $m1.Reason -match 'retry' -and $m2.Found -and $m2.Result -eq 'CantCheck' -and $m2.Evidence -eq 'Possible' -and $m2.Published -eq '1.2.4' -and $raw4 -match 'download/firmware/') 'Source recovery: a remembered page that fails twice is replaced through discovery, and the new page is remembered'
    $none = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Another synthetic model 1' -SearchProvider $null -Fetcher $page -RegistryPath $reg
    Check 'C-R07' (-not $none.Found -and $none.Reason -match 'not configured') 'Without a search key: honest "web search not configured", no guess'
    $settings = Join-Path $dir 'search-settings.json'
    Check 'C-R08' ($null -eq (Get-DeviceWatchSearchProvider -SettingsPath $settings)) 'Web search is off when no settings exist'
    $secure = ConvertTo-SecureString 'tvly-SYNTHETICKEY0123456789' -AsPlainText -Force
    [IO.File]::WriteAllText($settings, ([ordered]@{ schemaVersion = 1; Provider = 'Tavily'; TermsAccepted = $false; ProtectedKey = (ConvertFrom-SecureString $secure) } | ConvertTo-Json))
    $off = Get-DeviceWatchSearchProvider -SettingsPath $settings
    [IO.File]::WriteAllText($settings, ([ordered]@{ schemaVersion = 1; Provider = 'Tavily'; TermsAccepted = $true; ProtectedKey = (ConvertFrom-SecureString $secure) } | ConvertTo-Json))
    $on = Get-DeviceWatchSearchProvider -SettingsPath $settings
    Check 'C-R09' ($null -eq $off -and $null -ne $on -and $on.Id -eq 'Tavily' -and ([IO.File]::ReadAllText($settings) -notmatch 'SYNTHETICKEY')) 'Own-key search needs recorded terms acceptance; the key is stored only DPAPI-protected'
} finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }

# ---- G18: release extraction and the deterministic verdict ----
$pg = '<h2>Synthetic Widget 200</h2><table><tr><td>Synthetic Widget 200 driver</td><td>Version 4.2.1</td><td>Windows 11 x64</td><td>2026-09-01</td></tr><tr><td>Synthetic Widget 200 driver</td><td>Version 4.3.0 beta</td><td>Windows 11</td></tr><tr><td>Synthetic Widget 300 driver</td><td>Version 9.9.9</td><td>Windows</td></tr></table>'
$facts = @(Get-DWReleaseFacts -Html $pg -Model 'Synthetic Widget 200' -Scope Driver)
$r200 = @{ Id = 'synthetic-widget-200'; Host = 'drivers.synthetic.example'; Model = 'Synthetic Widget 200'; Scope = 'Driver'; VersionPattern = '\d+\.\d+\.\d+' }
$u200 = 'https://drivers.synthetic.example/widget-200'
$v1 = Resolve-DWReleaseVerdict -Facts $facts -Installed '4.1.0' -Scope Driver -Maker 'X' -Url $u200 -WindowsBuild 26100 -Architecture AMD64 -Model 'Synthetic Widget 200' -Rule $r200
$v2 = Resolve-DWReleaseVerdict -Facts $facts -Installed '4.2.1' -Scope Driver -Maker 'X' -Url $u200 -WindowsBuild 26100 -Architecture AMD64 -Model 'Synthetic Widget 200' -Rule $r200
Check 'C-G01' (@($facts | Where-Object { $_.Version -eq '9.9.9' }).Count -eq 0 -and $v1.Published -eq '4.2.1' -and $v2.Result -eq 'UpToDate') 'Extraction: another model''s 9.9.9 and the 4.3.0 beta are never taken; 4.2.1 is the release'
$mac = @(Get-DWReleaseFacts -Html '<li>Synthetic Widget 200 driver version 5.0.0 for macOS</li>' -Model 'Synthetic Widget 200' -Scope Driver)
$vm = Resolve-DWReleaseVerdict -Facts $mac -Installed '4.1.0' -Scope Driver
$vn = Resolve-DWReleaseVerdict -Facts @(Get-DWReleaseFacts -Html '<li>Synthetic Widget 200 driver version 2.0.1 Windows</li>' -Model 'Synthetic Widget 200' -Scope Driver) -Installed '10.0.26100.1' -Scope Driver
$vx = Resolve-DWReleaseVerdict -Facts @(Get-DWReleaseFacts -Html '<p>malformed</p>' -Model 'Synthetic Widget 200' -Scope Driver) -Installed '4.1.0' -Scope Driver
Check 'C-G02' ($vm.Result -eq 'CantCheck' -and $vn.Result -eq 'CantCheck' -and $vx.Result -eq 'CantCheck' -and $vx.Reason -match 'shows no Windows') 'No claim for a macOS-only release, a different numbering scheme (Microsoft in-box 10.0.x vs maker 2.0) or a malformed page'
$two = @(Get-DWReleaseFacts -Html '<li>Synthetic Widget 200 driver 4.2.1 Windows</li><li>Synthetic Widget 200 driver 4.5.0 Windows</li>' -Model 'Synthetic Widget 200' -Scope Driver)
$vt = Resolve-DWReleaseVerdict -Facts $two -Installed '4.1.0' -Scope Driver
Check 'C-G03' ($vt.Result -eq 'CantCheck' -and $vt.Evidence -eq 'Possible' -and -not $vt.Published -and $vt.Reason -match '4\.5\.0' -and $vt.Reason -match '4\.2\.1') 'Ambiguous page (model listed in two places with different versions): both shown in the reason, no version published, no claim'
$rme = @(Get-DWReleaseFacts -Html '<li data-os="windows"><strong>1.0.37</strong> 25.11.2026 MADIface Series Driver for Windows. Supported: Fireface UFX+, MADIface XT</li>' -Model 'Fireface UFX+' -Scope Driver)
Check 'C-G04' (@($rme | ForEach-Object Version) -contains '1.0.37' -and @($rme | ForEach-Object Version) -notcontains '25.11.2026') 'Bare dotted versions are read (RME style); dotted dates are not versions'
# ---- G23: only public model labels go online ----
$safe = @(@('Stream Deck XL', 'Samsung SSD 990 PRO 2TB', 'Fireface UFX+', 'NVIDIA Quadro P2200') | Where-Object { -not (Test-DWSearchSafeLabel $_) })
$unsafe = @(@("Alex's Headphones", 'DESKTOP-K2J4H8Q', 'Office Speakers', 'Device 00:1A:7D:DA:71:13', 'Speaker 1234567890', 'user@example.com', 'USB Composite Device', '{3F2504E0-4F89-11D3}') | Where-Object { Test-DWSearchSafeLabel $_ })
Check 'C-P01' ($safe.Count -eq 0 -and $unsafe.Count -eq 0) ('Search labels: product names pass; possessives, PC/room names, MACs, serial-like digits, e-mail, placeholders and GUIDs never leave the PC (' + ($safe + $unsafe -join ' | ') + ')')
$btCard = [pscustomobject]@{ Name = 'Samsung Galaxy Buds2'; Internal = $false; ConnectionState = 'Connected'; Components = @([pscustomobject]@{ Name = 'Samsung Galaxy Buds2'; Provider = 'Samsung'; Enumerator = 'BTHENUM'; Category = 'Bluetooth'; Kind = 'driver'; Evidence = 'Unchecked'; Id = 'x' }) }
Check 'C-P02' ($null -eq (Get-DWDiscoveryTarget $btCard)) 'Bluetooth devices are never looked up online by name'
# ---- Item 1: provider architecture and the shared pipeline ----
$hw = @(Get-DeviceWatchHardwareProviders); $ph = @(Get-DeviceWatchPhysicalProviders)
Check 'C-A10' ((($hw | ForEach-Object Id) -join ',') -eq 'microsoft-catalog,samsung-ssd,asus-bios,nvidia,rme,intel-wifi,intel-bluetooth' -and (($ph | ForEach-Object Id) -join ',') -eq 'maker-profiles,asus-board-drivers,dell-monitor-firmware,official-page-discovery' -and @($hw + $ph | Where-Object { -not $_.TestMatch -or -not $_.Invoke -or -not $_.Makers.Count }).Count -eq 0) 'Every provider declares Id, makers, TestMatch and Invoke; app order preserved (programme: Dell monitor firmware runs after the dedicated makers, before discovery)'
$psr = @{ CancelRequested = $false }
$ctx = New-DeviceWatchCheckContext -ProgressState $psr -WindowsBuild 26100 -Architecture AMD64 -InstalledReader (& $reader @('7.5.1.22901')) -Fetcher ({ param($u) $RecordedElgato }.GetNewClosure()) -RegistryPath (Join-Path ([IO.Path]::GetTempPath()) ('dw-pp-' + [guid]::NewGuid().ToString('N') + '.json')) -PreserveComponents
$prow = @(
    [pscustomobject]@{ Id = 'r1'; Name = 'Stream Deck XL'; Kind = 'driver'; Provider = 'Elgato'; InstalledVersion = ''; Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = 'Not verified'; MatchDetails = ''; PhysicalKey = 'k1'; Enumerator = 'USB'; PnpClass = 'HIDClass'; Category = 'Human interface'; WindowsUpdateTitle = '' },
    [pscustomobject]@{ Id = 'r2'; Name = 'NVIDIA Synthetic Card 1'; Kind = 'driver'; Provider = 'NVIDIA'; InstalledVersion = '32.0.15.1'; Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = 'Not verified'; MatchDetails = 'No newer driver offered.'; PhysicalKey = 'k2'; Enumerator = 'PCI'; PnpClass = 'Display'; Category = 'Graphics'; WindowsUpdateTitle = '' })
$pc = @(ConvertTo-DeviceWatchPhysicalView -Rows $prow -ShowInternal)
$found = Invoke-DeviceWatchPhysicalProviders -Rows $prow -Cards $pc -Context $ctx
$sdCard = @($pc | Where-Object Name -eq 'Stream Deck XL')[0]
Check 'C-A11' ($found -is [hashtable] -and $found.ContainsKey($sdCard.Id) -and $found[$sdCard.Id].Result -eq 'UpdateAvailable' -and $found[$sdCard.Id].Installed -eq '7.5.1.22901' -and $prow[1].MatchDetails -match 'web search is not configured') 'Full-scan physical pipeline: Stream Deck answered from the context''s installed apps; an unanswered NVIDIA card says exactly why (no known page, no search)'

# ---- G26: an unstructured page proves nothing without the Windows release and architecture ----
$f26 = { param($html) @(Get-DWReleaseFacts -Html $html -Model 'Synthetic Widget 200' -Scope Driver) }
$n1 = Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 for Windows</li>') -Installed '4.1.0' -Scope Driver -WindowsBuild 26100 -Architecture AMD64
$n2 = Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 Windows 11 x64</li>') -Installed '4.1.0' -Scope Driver -WindowsBuild 26100 -Architecture ARM64
$n3 = Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 Windows 10 x64</li>') -Installed '4.1.0' -Scope Driver -WindowsBuild 26100 -Architecture AMD64
$n4 = Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 Windows 11 x64</li>') -Installed '4.1.0' -Scope Driver
$y1 = Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 Windows 10/11 64-bit</li>') -Installed '4.1.0' -Scope Driver -WindowsBuild 26100 -Architecture AMD64 -Url $u200 -Model 'Synthetic Widget 200' -Rule $r200
Check 'C-G05' ($n1.Result -eq 'CantCheck' -and $n1.Evidence -eq 'Possible' -and $n1.Reason -match 'Windows 11 / AMD64' -and $n2.Result -eq 'CantCheck' -and $n2.Reason -match 'ARM64' -and $n3.Result -eq 'CantCheck' -and $n4.Result -eq 'CantCheck' -and $y1.Result -eq 'UpdateAvailable') ('Generic page: "Windows" alone, wrong architecture, Windows 10-only on Windows 11, or unknown host -> Possible; Windows 10/11 64-bit on x64 Windows 11 -> confirmed only with a matching rule (' + $n1.Result + '/' + $n2.Result + '/' + $n3.Result + '/' + $n4.Result + '/' + $y1.Result + ')')
# ---- Round 9 review: generic readings stay Possible unless a reviewed compatibility rule covers them exactly ----
$h07 = '<li>Synthetic Widget 200 driver version 4.2.1 Windows 10/11 64-bit</li>'
$g07 = { param($inst, $url, $model, $scope, $rule, $ids) Resolve-DWReleaseVerdict -Facts (& $f26 $h07) -Installed $inst -Scope $scope -WindowsBuild 26100 -Architecture AMD64 -Url $url -Model $model -Rule $rule -HardwareIds $ids }
$rRev = @{ Id = 'synthetic-widget-200-rev2'; Host = 'drivers.synthetic.example'; Model = 'Synthetic Widget 200'; Scope = 'Driver'; VersionPattern = '4\.\d+\.\d+'; Revision = '&REV_02$' }
$c07 = [ordered]@{
    'no rule'          = (& $g07 '4.1.0' $u200 'Synthetic Widget 200' 'Driver' $null @())
    'other host'       = (& $g07 '4.1.0' 'https://www.synthetic.example/widget-200' 'Synthetic Widget 200' 'Driver' $r200 @())
    'other product'    = (& $g07 '4.1.0' $u200 'Synthetic Widget 2000' 'Driver' $r200 @())
    'other scope'      = (& $g07 '4.1.0' $u200 'Synthetic Widget 200' 'Firmware' $r200 @())
    'numbering'        = (& $g07 '4.1' $u200 'Synthetic Widget 200' 'Driver' $r200 @())
    'revision unknown' = (& $g07 '4.1.0' $u200 'Synthetic Widget 200' 'Driver' $rRev @())
    'other revision'   = (& $g07 '4.1.0' $u200 'Synthetic Widget 200' 'Driver' $rRev @('USB\VID_1234&PID_5678&REV_01'))
    'no OS on page'    = (Resolve-DWReleaseVerdict -Facts (& $f26 '<li>Synthetic Widget 200 driver version 4.2.1 for Windows</li>') -Installed '4.1.0' -Scope Driver -WindowsBuild 26100 -Architecture AMD64 -Url $u200 -Model 'Synthetic Widget 200' -Rule $r200) }
$bad07 = @($c07.Keys | Where-Object { $c07[$_].Result -ne 'CantCheck' -or $c07[$_].Evidence -ne 'Possible' })
$ok07 = & $g07 '4.1.0' $u200 'Synthetic Widget 200' 'Driver' $rRev @('USB\VID_1234&PID_5678&REV_02')
$cur07 = & $g07 '4.2.1' $u200 'Synthetic Widget 200' 'Driver' $r200 @()
Check 'C-G07' ($bad07.Count -eq 0 -and $ok07.Result -eq 'UpdateAvailable' -and $ok07.Evidence -eq 'Confirmed' -and $ok07.Rule -eq 'synthetic-widget-200-rev2' -and $cur07.Result -eq 'UpToDate' -and @(Get-DWCompatibilityRule -Url 'https://www.samsung.com/x' -Model 'Synthetic SSD 990 Model' -Scope Firmware | Where-Object { $_ }).Count -eq 0) ('Generic page stays Possible without an exact rule (no rule, other host, product, scope, numbering, unknown or other revision, OS not stated); only a matching reviewed rule confirms; no rules ship (' + ($bad07 -join ', ') + ')')
# ---- G25: every provider sees the supplied platform, and the runner's is restored afterwards ----
$runnerPlatform = Get-DWHostPlatform
$seen = New-Object 'System.Collections.Generic.List[object]'
$probe = New-DWPipelineProvider 'platform-probe' @('*') 'Hardware' { param($i, $c) $true } ({ param($i, $c) $seen.Add((Get-DWHostPlatform)) }.GetNewClosure())
$c25 = New-DeviceWatchCheckContext -ProgressState @{ CancelRequested = $false; DeadlineUtc = [datetime]::UtcNow.AddMinutes(1) } -WindowsBuild 19045 -Architecture ARM64
$null = Invoke-DeviceWatchHardwareProviders -Items @() -Context $c25 -Providers @($probe)
$after = Get-DWHostPlatform
$asusUrls = New-Object 'System.Collections.Generic.List[string]'
$asusFetch = { param($url) $asusUrls.Add($url); if ($url -like '*helpdesk_download/') { return '<title>ProArt Z790-CREATOR WIFI - Support</title>' }; if ($url -like '*GetPDOS*') { return $RecordedAsusOS }; if ($url -like '*osid=45') { return $RecordedAsusDrivers45 }; return $RecordedAsusDrivers52 }.GetNewClosure()
$c25b = New-DeviceWatchCheckContext -ProgressState @{ CancelRequested = $false } -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'ProArt Z790-CREATOR WIFI' -WindowsBuild 19045 -Architecture AMD64 -Fetcher $asusFetch -RegistryPath (Join-Path ([IO.Path]::GetTempPath()) ('dw-g25-' + [guid]::NewGuid().ToString('N') + '.json'))
$null = Invoke-DeviceWatchPhysicalProviders -Rows @() -Cards @() -Context $c25b
$fp = Get-DeviceWatchMakerFinding -Names @('FaderPort 2') -Fetcher ({ param($u) '<h1>FaderPort</h1><a>Universal Control v5.1.1.113315 Download (Windows)</a>' }) -InstalledReader (& $reader @('5.1.0.112930')) -Architecture $c25.Architecture -WindowsBuild $c25.WindowsBuild
Check 'C-G06' ($seen.Count -eq 1 -and $seen[0].Build -eq 19045 -and $seen[0].Arch -eq 'ARM64' -and $after.Build -eq $runnerPlatform.Build -and $after.Arch -eq $runnerPlatform.Arch -and @($asusUrls | Where-Object { $_ -like '*osid=45' }).Count -eq 1 -and @($asusUrls | Where-Object { $_ -like '*osid=52' }).Count -eq 0 -and $fp.Result -eq 'CantCheck') ('Exported platform (Windows 10 build 19045, ARM64) reaches every provider: hardware stage, ASUS board list (Windows 10 list requested) and publishers (no x64 claim on ARM64); the runner platform is restored (' + $seen[0].Build + '/' + $seen[0].Arch + ')')
# ---- G28: only maker-provided names go to a search provider ----
$s28 = [pscustomobject]@{ N = 0 }
$sp28 = New-DWSearchProvider 'fixture28' ({ param($q) $s28.N++; @() }.GetNewClosure())
$reg28 = Join-Path ([IO.Path]::GetTempPath()) ('dw-g28-' + [guid]::NewGuid().ToString('N') + '.json')
$u28 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 970 Model' -Scope Firmware -SearchProvider $sp28 -Fetcher $page -RegistryPath $reg28 -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $false
$t28 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 970 Model' -Scope Firmware -SearchProvider $sp28 -Fetcher $page -RegistryPath $reg28 -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
$mk = { param($src) [pscustomobject]@{ Name = 'Synthetic NVMe 9100'; Internal = $false; ConnectionState = 'Connected'; Components = @([pscustomobject]@{ Id = 'z'; Name = 'Synthetic NVMe 9100'; Provider = 'Samsung'; Kind = 'firmware'; Evidence = 'Unchecked'; Enumerator = 'SCSI'; Category = 'Storage firmware'; NameSource = $src; InstalledVersion = '1.0.0' }) } }
Check 'C-P03' ($s28.N -eq 1 -and $u28.Reason -match 'not sent to web search' -and (Get-DWDiscoveryTarget (& $mk 'InfDescription')).LabelTrusted -and -not (Get-DWDiscoveryTarget (& $mk 'FriendlyName')).LabelTrusted -and -not (Get-DWDiscoveryTarget (& $mk $null)).LabelTrusted) 'A name without maker provenance (friendly name, unknown) is never sent to search; device-reported/INF names are'
# ---- Found by the runner end-to-end export: every shown device card carries a specific reason ----
$ir = { param($id, $cls, $st, $ev, $md) [pscustomobject]@{ Id = $id; Name = 'Synthetic system part'; Kind = 'driver'; Provider = 'Microsoft'; InstalledVersion = '10.0.1'; Status = $st; Evidence = $ev; AvailableVersion = ''; MatchDetails = $md; PhysicalKey = ((-join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($id)) | ForEach-Object { $_.ToString('x2') }))); Enumerator = 'ROOT'; PnpClass = $cls; Category = 'System'; WindowsUpdateTitle = ''; Method = ''; HasProblem = $false } }
$ic = @(ConvertTo-DeviceWatchPhysicalView -Rows @((& $ir 'i1' 'SoftwareDevice' 'Review' 'Unchecked' ''), (& $ir 'i2' 'SoftwareComponent' 'Current' 'Current' '')) -ShowInternal)
$generic3 = @($ic | Where-Object { $_.Result -eq 'CantCheck' -and [string]$_.Reason -match '^(|Not every relevant component could be verified\.?|Not verified|Review)$' })
$cur3 = @($ic | Where-Object { $_.Result -eq 'UpToDate' })
Check 'C-P04' ($ic.Count -eq 2 -and $generic3.Count -eq 0 -and $cur3.Count -eq 1) ('A built-in-only device card is judged on its own components and always carries a specific reason (' + (@($ic | ForEach-Object { [string]$_.Result + ':' + [string]$_.Reason }) -join ' | ') + ')')
# ---- Real PC: RME INF placeholder 1.0.0.0, installed driver package (synthetic version) ----
$rmeFix = '<li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>MADIface USB driver</div><div>2026-11-25</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_1037.zip">Download</a> Driver for Windows 10 / 11, Intel x64 and Arm, version <strong>1.0.37</strong><div><b>Supported products</b><br>Fireface UFX II, Fireface UFX+, MADIface USB</div></li>'
$rmeArgs = @{ Names = @('RME UFX+ USB 3.0'); Fetcher = ({ param($u) $rmeFix }.GetNewClosure()); Architecture = 'AMD64'; WindowsBuild = 26100; InstalledDriverVersion = '1.0.0.0'; InstalledReader = ({ param($n, $p) [pscustomobject]@{ Name = 'RME MADIface USB'; Publisher = 'RME Intelligent Audio Solutions'; Version = '0.9.800.0' } }) }
$rmeA = Get-DeviceWatchMakerFinding @rmeArgs
$rmeArgs.InstalledReader = { param($n, $p) @() }; $rmeB = Get-DeviceWatchMakerFinding @rmeArgs
Check 'C-M14' ($rmeA.Result -eq 'UpdateAvailable' -and $rmeA.Published -eq '1.0.37' -and $rmeA.Installed -eq '0.9.800.0' -and $rmeB.Result -eq 'CantCheck') ('RME INF placeholder 1.0.0.0: the installed RME driver package 0.9.800.0 is compared (update 1.0.37); with no package, no claim (' + $rmeA.Result + '/' + $rmeB.Result + ')')
Remove-Item -LiteralPath $reg28, ($reg28 + '.bak') -Force -ErrorAction SilentlyContinue
# ---- G29: "Wrong page" is remembered as an exclusion ----
$reg29 = Join-Path ([IO.Path]::GetTempPath()) ('dw-g29-' + [guid]::NewGuid().ToString('N') + '.json')
$f29 = [pscustomobject]@{ N = 0 }
$page29 = { param($u, $mk) $f29.N++; [pscustomobject]@{ Url = $u; Content = '<li>Synthetic SSD 990 Model firmware version 1.2.4 Windows 11 x64</li>' } }.GetNewClosure()
$sp29 = New-DWSearchProvider 'fixture29' ({ param($q) [pscustomobject]@{ Url = 'https://www.samsung.com/semiconductor/minisite/ssd/download/tools/'; Title = 't' } })
$w1 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.3' -SearchProvider $sp29 -Fetcher $page29 -RegistryPath $reg29 -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
Confirm-DeviceWatchSource -Record $w1.Record -Forget -RegistryPath $reg29
$n29 = $f29.N
$w2 = Find-DeviceWatchOfficialRelease -Maker 'Samsung' -Model 'Synthetic SSD 990 Model' -Scope Firmware -Installed '1.2.3' -SearchProvider $sp29 -Fetcher $page29 -RegistryPath $reg29 -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
$raw29 = [IO.File]::ReadAllText($reg29)
Confirm-DeviceWatchSource -Record $w1.Record -RegistryPath $reg29
$raw29b = [IO.File]::ReadAllText($reg29)
Check 'C-R10' ($w1.Found -and -not $w2.Found -and $f29.N -eq $n29 -and $raw29 -match '"exclusions"' -and $raw29 -match 'download/tools/' -and $raw29 -notmatch '"sources":\s*\[\s*\{' -and $raw29b -match '"ConfirmedBy":\s*"user"' -and ([IO.File]::ReadAllText($reg29) | ConvertFrom-Json).exclusions.Count -eq 0) '"Wrong page" excludes that page for this model: the next search finds it again but it is neither fetched nor remembered; "Right page" lifts the exclusion'
Remove-Item -LiteralPath $reg29, ($reg29 + '.bak') -Force -ErrorAction SilentlyContinue
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.PhysicalApp.psm1') -Force
$plain = @(Get-DeviceWatchPhysicalCards -Rows $prow -ShowInternal)
Check 'C-A12' ($plain.Count -eq 2) 'Physical cards can be built without publisher findings (the full scan does this before its publisher stage)'

# ---- Acceptance export accounting ----
$ax = @(
    [pscustomobject]@{ Name = 'Synthetic Audio Interface'; Provider = 'Synthetic'; Category = 'Sound'; Kind = 'driver'; InstalledVersion = '1.0.1'; PrivateHardwareIds = @('USB\VID_1234&PID_5678&REV_0100', 'USB\VID_1234&PID_5678') },
    [pscustomobject]@{ Name = 'Synthetic Keyboard'; Provider = 'Synthetic'; Category = 'Keyboards'; Kind = 'driver'; InstalledVersion = '2.0'; PrivateHardwareIds = @('HID\VID_1111&PID_2222') },
    [pscustomobject]@{ Name = 'Synthetic Keyboard'; Provider = 'Synthetic'; Category = 'Keyboards'; Kind = 'driver'; InstalledVersion = '2.0'; PrivateHardwareIds = @('HID\VID_1111&PID_2222') },
    [pscustomobject]@{ Name = 'PRIVATE_NAME_HEADPHONES'; Provider = 'Bluetooth device'; Category = 'Bluetooth'; Kind = 'driver'; Enumerator = 'BTHENUM'; ConnectionState = 'Connected'; PrivateHardwareIds = @('BTHENUM\{0000110b-0000-1000-8000-00805f9b34fb}_VID&000205AC_PID&2002') },
    [pscustomobject]@{ Name = 'PRIVATE_OLD_PAIRING'; Provider = 'Bluetooth device'; Category = 'Bluetooth'; Kind = 'driver'; ConnectionState = 'Disconnected'; PrivateHardwareIds = @() },
    [pscustomobject]@{ Name = 'Device 0123456789ABCDEF0123'; Provider = 'Synthetic'; Category = 'Other devices'; Kind = 'driver'; InstalledVersion = '1.0'; PrivateHardwareIds = @() },
    [pscustomobject]@{ Name = 'Synthetic thing'; Provider = 'Synthetic'; Category = 'Other devices'; Kind = 'mystery'; InstalledVersion = '1.0'; PrivateHardwareIds = @() }
)
$ex = ConvertTo-DWAcceptanceInventory -Rows $ax
$json = $ex | ConvertTo-Json -Depth 6
$bt = @($ex.Withheld | Where-Object Reason -eq 'BluetoothNameWithheld')
Check 'C-X01' ($ex.Accounting.Balanced -and $ex.Accounting.InputRows -eq 7 -and @($ex.Devices).Count -eq 3 -and @($ex.Withheld).Count -eq 4) ('Every input row is accounted for: 3 device records + 4 withheld = 7 (got ' + @($ex.Devices).Count + ' + ' + @($ex.Withheld).Count + ')')
Check 'C-X02' (@($ex.Devices | Where-Object Model -eq 'Synthetic Keyboard').Count -eq 2) 'Two identical keyboards stay two records'
$v2 = ConvertTo-DWAcceptanceInventory -Rows @(
    [pscustomobject]@{ Name = 'Synthetic NIC'; Provider = 'Intel'; Category = 'Network adapters'; Kind = 'driver'; InstalledVersion = '1.1.4.43'; PhysicalKey = 'PK-A'; Enumerator = 'PCI'; PnpClass = 'Net'; PrivateHardwareIds = @('PCI\VEN_8086&DEV_125B&SUBSYS_12341043&REV_04', 'PCI\VEN_8086&DEV_125B&SUBSYS_12341043\4&2A0B2C1&0&00E4') },
    [pscustomobject]@{ Name = 'Synthetic NIC function 2'; Provider = 'Intel'; Category = 'Network adapters'; Kind = 'driver'; InstalledVersion = '1.1.4.43'; PhysicalKey = 'PK-A'; Enumerator = 'PCI'; PnpClass = 'Net'; PrivateHardwareIds = @() },
    [pscustomobject]@{ Name = 'PRIVATE_BT'; Provider = 'Bluetooth device'; Category = 'Bluetooth'; Kind = 'driver'; Enumerator = 'BTHENUM'; PhysicalKey = 'PK-B'; ConnectionState = 'Connected'; PrivateHardwareIds = @() }
) -WindowsBuild 26100 -Architecture 'AMD64' -Apps @([pscustomobject]@{ Name = 'Stream Deck'; Publisher = 'Elgato'; Version = '7.5.1.22901' }, [pscustomobject]@{ Name = 'C:\Users\PRIVATE'; Publisher = 'x'; Version = '1' })
$j2 = $v2 | ConvertTo-Json -Depth 6
Check 'C-X04' ($v2.schemaVersion -eq 2 -and $v2.Platform.WindowsBuild -eq 26100 -and $v2.Platform.Architecture -eq 'AMD64' -and @($v2.Apps).Count -eq 1 -and $v2.Apps[0].Version -eq '7.5.1.22901') 'Export v2 carries the Windows build, architecture and installed companion apps (paths rejected)'
Check 'C-X05' (@($v2.Devices[0].ProductIds) -contains 'PCI\VEN_8086&DEV_125B&SUBSYS_12341043&REV_04' -and $j2 -notmatch '2A0B2C1|PRIVATE_|PK-A|PK-B' -and $v2.Devices[0].Group -eq $v2.Devices[1].Group -and $v2.Withheld[0].Group -ne $v2.Devices[0].Group) 'Model-level IDs keep subsystem/revision; instance paths, names and physical keys never leave; physical grouping kept as opaque numbers'
$v3 = ConvertTo-DWAcceptanceInventory -Rows @(
    [pscustomobject]@{ Name = 'Intel(R) Serial IO GPIO Host Controller - INTC1085'; Provider = 'Intel Corporation'; Category = 'Motherboard and chipset'; Kind = 'driver'; InstalledVersion = '30.100.1000.1'; PhysicalKey = 'PK-G'; Enumerator = 'ACPI'; PnpClass = 'System'; PrivateHardwareIds = @('ACPI\INTC1085', 'ACPI\INTC1085\2&DABA3FF&0', '*INTC1085') },
    [pscustomobject]@{ Name = 'Thunderbolt(TM) HSA Component'; Provider = 'Intel(R) Corporation'; Category = 'Software components'; Kind = 'driver'; InstalledVersion = '1.41.1000.0'; PhysicalKey = 'PK-T'; Enumerator = 'SWD'; PnpClass = 'SoftwareComponent'; PrivateHardwareIds = @('SWC\VEN_8086&HID_0001&SUBSYS_00000001', 'SWC\VEN_8086&HID_0001&SUBSYS_00000001\5&3A1B2C4D&0&0') }
) -WindowsBuild 26100 -Architecture 'AMD64' -Apps @()
$j3 = $v3 | ConvertTo-Json -Depth 6
Check 'C-X06' (@($v3.Devices[0].ProductIds) -contains 'ACPI\INTC1085' -and @($v3.Devices[1].ProductIds) -contains 'SWC\VEN_8086&HID_0001&SUBSYS_00000001' -and $j3 -notmatch 'DABA3FF|3A1B2C4D|\*INTC') ('ACPI and software-component model IDs are exported (board packages match on them); their instance parts never leave (' + (@($v3.Devices | ForEach-Object { $_.ProductIds }) -join ' ') + ')')
$v4 = ConvertTo-DWAcceptanceInventory -Rows @(
    [pscustomobject]@{ Name = 'Synthetic WMI Provider'; Provider = 'Intel'; Category = 'Software components'; Kind = 'driver'; InstalledVersion = '1.0.0.0'; PhysicalKey = 'PK-1'; Enumerator = 'SWD'; PnpClass = 'SoftwareComponent'; PrivateHardwareIds = @('SWC\11111111-2222-3333-4444-555555555555', 'SWC\11111111-2222-3333-4444-555555555555\7&1A2B3C4D&0&0') },
    [pscustomobject]@{ Name = 'Synthetic HSA Component'; Provider = 'Intel(R) Corporation'; Category = 'Software components'; Kind = 'driver'; InstalledVersion = '1.0.0.0'; PhysicalKey = 'PK-2'; Enumerator = 'SWD'; PnpClass = 'SoftwareComponent'; PrivateHardwareIds = @('SWC\PROVIDER_INTEL&&COMPONENT_THUNDERBOLTHSA', 'SWC\PROVIDER_INTEL_COMPONENT_ICLSCLIENT', 'SWC\VID8086&SW_RSTHSA_19_0') },
    [pscustomobject]@{ Name = 'Synthetic Asio Component'; Provider = 'Realtek'; Category = 'Software components'; Kind = 'driver'; InstalledVersion = '1.0.0.0'; PhysicalKey = 'PK-3'; Enumerator = 'SWD'; PnpClass = 'SoftwareComponent'; PrivateHardwareIds = @('SWC\VEN_10EC&ASIO_ID_0001', 'SWC\C:\Users\PRIVATE', 'SWC\VEN_10EC&ASIO_ID_0001\9&5E6F7A8B&0') }
) -WindowsBuild 26100 -Architecture 'AMD64' -Apps @()
$j4 = $v4 | ConvertTo-Json -Depth 6
$i4 = @($v4.Devices | ForEach-Object { $_.ProductIds })
Check 'C-X07' ($i4 -contains 'SWC\11111111-2222-3333-4444-555555555555' -and $i4 -contains 'SWC\PROVIDER_INTEL&&COMPONENT_THUNDERBOLTHSA' -and $i4 -contains 'SWC\PROVIDER_INTEL_COMPONENT_ICLSCLIENT' -and $i4 -contains 'SWC\VID8086&SW_RSTHSA_19_0' -and $i4 -contains 'SWC\VEN_10EC&ASIO_ID_0001' -and $i4.Count -eq 5 -and $j4 -notmatch '1A2B3C4D|5E6F7A8B|PRIVATE|Users') ('Software components named by a component GUID, provider/component token or VID token are exported; instance parts and anything else never leave (' + ($i4 -join ' ') + ')')
Check 'C-X03' ($json -notmatch 'PRIVATE_|0123456789ABCDEF0123|0000110b' -and $bt.Count -eq 2 -and @($bt | Where-Object { @($_.ProductIds) -contains 'BTH\VID_05AC&PID_2002' }).Count -eq 1) 'Withheld rows carry no names or addresses; Bluetooth keeps its model-level VID/PID'


# ============================== 0.7.1 (GPT stage 1): correctness and usability ==============================
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Core.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.PhysicalApp.psm1')
# 1. Check online re-reads what is installed.
$old = [pscustomobject]@{ Id = 'id-rme'; Name = 'Synthetic USB interface'; Kind = 'driver'; Provider = 'RME'; InstalledVersion = '1.0.0.0'; PhysicalKey = 'pk1'; PrivateHardwareIds = @('USB\VID_2A39&PID_3FC2'); Status = 'Review'; Evidence = 'Unavailable'; AvailableVersion = '1.0.37'; StatusLabel = 'x'; MatchDetails = 'Windows reports "1.0.0.0"'; WindowsUpdateTitle = 'Old offer'; CatalogResult = 'Current'; SourceUrl = 'https://rme-audio.de/downloads.html'; ActionTarget = 'https://rme-audio.de/downloads.html' }
$same = [pscustomobject]@{ Id = 'id-same'; Name = 'Synthetic port'; Kind = 'driver'; Provider = 'Microsoft'; InstalledVersion = '10.0.26100.1'; PhysicalKey = 'pk1'; PrivateHardwareIds = @('USB\VID_2A39&PID_3FC2&MI_01'); Status = 'NoOffer'; Evidence = 'Unchecked'; WindowsUpdateTitle = '' }
$swap = [pscustomobject]@{ Id = 'id-old-swap'; Name = 'Generic printer interface'; Kind = 'driver'; Provider = 'Microsoft'; InstalledVersion = '10.0.26100.1'; PhysicalKey = 'pk2'; PrivateHardwareIds = @('USB\VID_1234&PID_0001&MI_01'); Status = 'Available'; WindowsUpdateTitle = 'Maker driver offer' }
$gone = [pscustomobject]@{ Id = 'id-gone'; Name = 'Unplugged'; Kind = 'driver'; Provider = 'X'; InstalledVersion = '1.0'; PhysicalKey = 'pk3'; PrivateHardwareIds = @('USB\VID_9999&PID_9999') }
$app = [pscustomobject]@{ Id = 'id-app'; Name = 'Synthetic app'; Kind = 'utility'; InstalledVersion = '1.0' }
$fresh = @([pscustomobject]@{ Id = 'id-rme'; Name = 'Synthetic USB interface'; Kind = 'driver'; Provider = 'RME'; InstalledVersion = '1.0.37.0'; PhysicalKey = 'pk1'; PrivateHardwareIds = @('USB\VID_2A39&PID_3FC2'); DriverDate = '2026-11-25' },
    [pscustomobject]@{ Id = 'id-same'; Name = 'Synthetic port'; Kind = 'driver'; Provider = 'Microsoft'; InstalledVersion = '10.0.26100.1'; PhysicalKey = 'pk1'; PrivateHardwareIds = @('USB\VID_2A39&PID_3FC2&MI_01') },
    [pscustomobject]@{ Id = 'id-new-swap'; Name = 'Maker printer interface'; Kind = 'driver'; Provider = 'Synthetic Maker'; InstalledVersion = '46.2.1.1'; PhysicalKey = 'pk2'; PrivateHardwareIds = @('USB\VID_1234&PID_0001&MI_01') })
$mr = Merge-DeviceWatchInstalledState -Rows @($old, $same, $swap, $gone, $app) -Fresh $fresh
$r0 = $mr.Rows[0]; $r1 = $mr.Rows[1]; $r2 = $mr.Rows[2]
Check 'C-71A1' ($mr.Changed -eq 2 -and $mr.Missing -eq 1 -and $r0.InstalledVersion -eq '1.0.37.0' -and $r0.Id -eq 'id-rme' -and $r0.Status -eq 'Review' -and $r0.Evidence -eq 'Unchecked' -and $r0.AvailableVersion -eq 'Not verified' -and -not $r0.WindowsUpdateTitle -and -not $r0.PSObject.Properties['CatalogResult'] -and $r0.MatchDetails -match 'was 1\.0\.0\.0, now 1\.0\.37\.0' -and $r0.DriverDate -eq '2026-11-25' -and $r1.Status -eq 'NoOffer' -and $r1.LocalCheckedAt -and $r2.Id -eq 'id-old-swap' -and $r2.Provider -eq 'Synthetic Maker' -and -not $r2.WindowsUpdateTitle -and $r2.MatchDetails -match 'Microsoft' -and $mr.Rows[3].InstalledVersion -eq '1.0' -and $mr.Rows[4].Kind -eq 'utility' -and $old.InstalledVersion -eq '1.0.0.0') ('Check online re-reads installed versions: a changed driver drops stale findings (incl. an old Windows Update offer); a driver swap is matched by device + hardware IDs; unchanged and missing components keep theirs (changed=' + $mr.Changed + ' missing=' + $mr.Missing + ')')
# 2. Installed-app detection in the live app, and stale Apps & Features entries.
$visible = & (Get-Module DeviceWatch.ProviderPipeline) { [bool](Get-Command Get-DeviceWatchInstalledMakerApps -ErrorAction SilentlyContinue) }
$apps = @([pscustomobject]@{ Name = 'Windows Driver Package - RME MADIface (06/06/2024 0.9.843.0)'; Version = '06/06/2024 0.9.843.0' }, [pscustomobject]@{ Name = 'RME MADIface USB'; Version = '0.9.843.0' })
$pk1 = Select-DWInstalledPackageVersion -Apps $apps -DriverDates @('2024-06-06')
$pk2 = Select-DWInstalledPackageVersion -Apps $apps -DriverDates @('2026-11-25')
$pk3 = Select-DWInstalledPackageVersion -Apps @($apps[1]) -DriverDates @('2026-11-25')
$pk4 = Select-DWInstalledPackageVersion -Apps @([pscustomobject]@{ Name = 'A'; Version = '1.0' }, [pscustomobject]@{ Name = 'B'; Version = '2.0' }) -DriverDates @()
Check 'C-71A2' ($visible -and $pk1 -eq '0.9.843.0' -and $pk2 -eq '' -and $pk3 -eq '0.9.843.0' -and $pk4 -eq '') ('Installed-app reader is visible to the live pipeline; dated and undated entries of one package agree; a dated entry not matching the installed driver marks the list stale (nothing used); conflicting versions give none (' + $visible + ' ' + $pk1 + '/' + $pk2 + '/' + $pk3 + '/' + $pk4 + ')')
# 4. Distinct groups.
$grow = { param($name, $status, $evidence, $extra) $h = @{ Id = [guid]::NewGuid().ToString('N'); Name = $name; Kind = 'driver'; Provider = 'Synthetic ' + $name; InstalledVersion = '1.0'; Status = $status; Evidence = $evidence; AvailableVersion = 'Not verified'; MatchDetails = 'Synthetic reason for ' + $name + '.'; PhysicalKey = ('{0:x64}' -f [Math]::Abs($name.GetHashCode())).PadLeft(64, '0').Substring(0, 64); PrivateHardwareIds = @('USB\VID_1111&PID_' + ('{0:X4}' -f ([Math]::Abs($name.GetHashCode()) % 65535))); ConnectionState = 'Connected'; Category = 'Other devices'; PnpClass = 'USB' }; if ($extra) { foreach ($k in $extra.Keys) { $h[$k] = $extra[$k] } }; [pscustomobject]$h }
$gcards = @(Get-DeviceWatchPhysicalCards -Rows @((& $grow 'Alpha' 'Available' 'Confirmed' @{ AvailableVersion = '2.0'; ActionTarget = 'ms-settings:windowsupdate' }), (& $grow 'Bravo' 'Current' 'Current' $null), (& $grow 'Charlie' 'Review' 'Possible' @{ AvailableVersion = '2.0' }), (& $grow 'Delta' 'Review' 'Unavailable' $null), (& $grow 'Echo' 'Review' 'Unchecked' @{ ConnectionState = 'Disconnected' })) -ShowInternal)
$gl = @{}; foreach ($gc in $gcards) { $gl[$gc.Name] = $gc.GroupLabel + '|' + $gc.ResultLabel }
Check 'C-71A3' ($gl['Alpha'] -eq 'Updates available|Update available' -and $gl['Bravo'] -eq 'Up to date|Up to date' -and $gl['Charlie'] -eq 'Possible updates|Possible update' -and $gl['Delta'] -eq 'Unable to verify|Unable to verify' -and $gl['Echo'] -eq 'Old or disconnected devices|Not connected' -and @($gcards | Where-Object { $_.GroupLabel -match "Can't check" }).Count -eq 0 -and @($gcards | Where-Object { $_.Name -eq 'Delta' })[0].Reason -match 'Synthetic reason') ('Device results use distinct groups (possible updates and unable to verify are separate, never "not supported"); unresolved cards carry their specific reason (' + (($gl.Keys | Sort-Object | ForEach-Object { $_ + '=' + $gl[$_] }) -join ', ') + ')')
Write-Output ('CLAUDE PHASE 1: pass=' + ($script:n - $script:fail) + ' fail=' + $script:fail)
if ($script:fail) { exit 1 }
