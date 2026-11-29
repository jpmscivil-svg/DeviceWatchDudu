#requires -Version 5.1
# CLAUDE-AUTHORED gate: the 0.6 publisher parsers against responses RECORDED from the real public sources
# on a GitHub Windows runner (2026-11-29). Fixtures hold public vendor fields only: no local device data.
# ASUS descriptions were blanked and the Jabra page was reduced to its release labels (ClaudeRecordedMakerResponses.ps1).
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Makers.psm1') -Force
. (Join-Path $PSScriptRoot 'ClaudeRecordedMakerResponses.ps1')
$script:n = 0; $script:fail = 0
function Check([string]$Id, [bool]$Ok, [string]$What) { $script:n++; if ($Ok) { Write-Output ('PASS ' + $Id + ' ' + $What) } else { $script:fail++; Write-Output ('FAIL ' + $Id + ' ' + $What) } }

$os = $RecordedAsusOS
$drv = @{ '52' = $RecordedAsusDrivers52; '45' = $RecordedAsusDrivers45 }
$board = 'Recorded Board WIFI'
$script:requested = New-Object 'System.Collections.Generic.List[string]'
$fetch = {
    param($url) $script:requested.Add($url)
    if ($url -ceq 'https://www.asus.com/supportonly/recorded%20board%20wifi/helpdesk_download/') { return '<html><head><title>Recorded Board WIFI - Support</title></head></html>' }
    if ($url -like '*HelpDesk_Download*') { throw 'ASUS answers this mixed-case address with a 301; a no-redirect request fails (recorded).' }
    if ($url -like '*GetPDOS*') { return $os }
    $m = [regex]::Match($url, 'GetPDDrivers\?website=global&model=[^&]+&osid=(\d+)$'); if ($m.Success -and $drv.ContainsKey($m.Groups[1].Value)) { return $drv[$m.Groups[1].Value] }
    throw ('Unexpected request ' + $url)
}

# A1/A2: Windows 11 and Windows 10 pick the recorded OS ids and list every released board driver.
$b11 = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
$cats11 = @($b11.Packages | ForEach-Object Category | Select-Object -Unique | Sort-Object)
Check 'C-A01' ($b11.Complete -and @($b11.Packages).Count -eq 56 -and ($cats11 -join ',') -eq 'Audio,Bluetooth,Chipset,LAN,SATA,Thunderbolt,VGA Drivers,Wireless' -and @($script:requested | Where-Object { $_ -like '*osid=52' }).Count -eq 1) ('Win11: recorded GetPDOS id 52, 56 released driver packages in 8 driver categories (got ' + @($b11.Packages).Count + ': ' + ($cats11 -join ',') + '; ' + $b11.Reason + ')')
$script:requested.Clear()
$b10 = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 19045 -Fetcher $fetch
Check 'C-A02' ($b10.Complete -and @($b10.Packages).Count -eq 38 -and @($script:requested | Where-Object { $_ -like '*osid=45' }).Count -eq 1) ('Win10: recorded GetPDOS id 45, 38 released driver packages (got ' + @($b10.Packages).Count + '; ' + $b10.Reason + ')')
Check 'C-A03' (@($b11.Packages | Where-Object { $_.Category -eq 'Audio' -and $_.Version -eq '6.0.9400.1' }).Count -eq 1 -and @($b10.Packages | Where-Object { $_.Category -eq 'SATA' -and $_.Version -eq '19.5.7.1058' }).Count -eq 1) 'Single-file groups (Win11 Audio, Win10 SATA) are read, not dropped or thrown on'
Check 'C-A04' (@($b11.Packages | Where-Object { $_.Category -match 'Utilit' }).Count -eq 0) 'Software and utility groups are not reported as board drivers'
Check 'C-A05' ($b11.Url -ceq 'https://www.asus.com/supportonly/recorded%20board%20wifi/helpdesk_download/' -and (Test-DeviceWatchMakerLink $b11.Url)) 'The canonical lower-case page is requested directly and is an approved link'

# A6: a file ASUS marks as unreleased, or titled beta, is not listed.
$mod = $drv['52'] | ConvertFrom-Json
$mod.Result.Obj[0].Files[0].IsRelease = '0'; $mod.Result.Obj[0].Files[1].Title = 'Intel LAN driver V1.1.4.43 Beta'
$drvBackup = $drv['52']; $drv['52'] = ($mod | ConvertTo-Json -Depth 8)
$bm = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
Check 'C-A06' ($bm.Complete -and @($bm.Packages).Count -eq 54 -and @($bm.Packages | Where-Object { $_.Version -in @('2.1.5.10', '1.1.4.43') -and $_.Category -eq 'LAN' }).Count -eq 0) ('Unreleased (IsRelease 0) and beta files are excluded (got ' + @($bm.Packages).Count + ')')
$drv['52'] = $drvBackup

# A7: a group with no file list and an OS list without a Windows match fail safely.
$drv['52'] = '{"Result":{"Count":1,"Obj":[{"Name":"Audio","Count":0,"Files":null}]},"Status":"SUCCESS","Message":"SUCCESS"}'
$be = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
$drv['52'] = $drvBackup
$osBackup = $os; $os = '{"Result":{"Obj":[{"Id":"8","Name":"Others"}]},"Status":"SUCCESS","Message":"SUCCESS"}'
$bo = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
$os = $osBackup
Check 'C-A07' ((-not $be.Complete) -and $be.Reason -match 'driver list' -and (-not $bo.Complete) -and $bo.Reason -match 'OS list') ('Empty group list and no Windows OS entry fail closed at the named stage (' + $be.Reason + ' / ' + $bo.Reason + ')')

# E1: Elgato recorded Zendesk response.
$e = Get-DWStreamDeckRelease $RecordedElgato
Check 'C-E01' ($null -ne $e -and $e.Version -eq '7.6.1' -and $e.Url -ceq 'https://help.elgato.com/hc/en-us/articles/52643738310417-Elgato-Stream-Deck-7-6-1-Release-Notes' -and (Test-DeviceWatchMakerLink $e.Url)) ('Stream Deck: recorded API gives 7.6.1 with its official article (got ' + $(if ($e) { $e.Version } else { 'null' }) + ')')

# J1: Jabra recorded release labels.
$j = Get-DWJabraRelease $RecordedJabra
Check 'C-J01' ($null -ne $j -and $j.Version -eq '8.5.32302') ('Jabra Direct: recorded release history gives 8.5.32302 (got ' + $(if ($j) { $j.Version } else { 'null' }) + ')')

Write-Output ('CLAUDE RECORDED MAKERS: pass=' + ($script:n - $script:fail) + ' fail=' + $script:fail)
if ($script:fail) { exit 1 }
