#requires -Version 5.1
# CLAUDE-AUTHORED live gate (public sources only, fail-closed) for the Phase 1 completion work.
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Makers.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.SourceMemory.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Discovery.psm1') -Force
$fail = 0
function Live([string]$Id, [bool]$Ok, [string]$What) { if ($Ok) { Write-Output ('LIVE PASS ' + $Id + ' ' + $What) } else { $script:fail++; Write-Output ('LIVE FAIL ' + $Id + ' ' + $What) } }
$board = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'ProArt Z790-CREATOR WIFI' -Architecture AMD64 -WindowsBuild 26100
$cmp = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @() -BoardProduct 'ProArt Z790-CREATOR WIFI' -WindowsBuild 26100
Live 'L-A01' ($board.Complete -and $cmp.Mapped -gt 0 -and $cmp.Unmapped -eq 0) ('ASUS packages listed=' + @($board.Packages).Count + ' mapped=' + $cmp.Mapped + ' new-and-unmapped=' + $cmp.Unmapped + $(if ($cmp.Unmapped) { ' -> rebuild the map (Claude ASUS INF map workflow)' } else { '' }))
$sd = Get-DWStreamDeckRelease ((Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri 'https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=5&sort_by=created_at&sort_order=desc' -Headers @{ 'User-Agent' = 'DeviceWatch' }).Content)
Live 'L-S01' ($null -ne $sd -and $sd.Windows) ('Stream Deck ' + $(if ($sd) { $sd.Version + ' windows=' + $sd.Windows } else { 'none' }))
$jb = Get-DWJabraRelease ((Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri 'https://www.jabra.com/support/release-notes/release-note-jabra-direct' -Headers @{ 'User-Agent' = 'DeviceWatch' }).Content)
Live 'L-S02' ($null -ne $jb -and $jb.Windows) ('Jabra Direct ' + $(if ($jb) { $jb.Version + ' windows=' + $jb.Windows } else { 'none' }))
$loop = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri 'https://www.tobias-erichsen.de/software/loopmidi.html' -Headers @{ 'User-Agent' = 'DeviceWatch' }).Content
$tv = & (Get-Module DeviceWatch.Makers) { param($h) Get-DWTobiasRelease $h 'loopMIDI' } $loop
Live 'L-T01' ($null -ne $tv -and $tv.Version -match '^\d+\.\d+\.\d+\.\d+$') ('loopMIDI ' + $(if ($tv) { $tv.Version + ' maxWindows=' + $tv.MaxWindows } else { 'none' }))
# Intel Wi-Fi through DeviceWatch's own request (no browser imitation). intel.com refuses some cloud machines; that
# is reported as BLOCKED and not counted as a pass. Any other outcome must be a read release.
$wl = [pscustomobject]@{ Id = 'live-wifi'; Name = 'Intel(R) Wi-Fi 6E AX211 160MHz'; Kind = 'driver'; Provider = 'Intel'; InstalledVersion = '1.0.0.1'; PrivateHardwareIds = @('PCI\VEN_8086&DEV_7A70'); Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = ''; MatchDetails = ''; WindowsUpdateTitle = '' }
Update-DeviceWatchIntelWifiDrivers -Items @($wl) -WindowsBuild 26100 -Architecture AMD64
if ($wl.MatchDetails -match 'refused') { Write-Output ('LIVE BLOCKED L-W01 ' + $wl.MatchDetails) }
else { Live 'L-W01' ($wl.Evidence -eq 'Confirmed' -and $wl.AvailableVersion -match '^\d+\.\d+\.\d+\.\d+$') ('Intel Wi-Fi page read: AX211 driver ' + $wl.AvailableVersion + ' ' + $wl.MatchDetails) }
$dir = Join-Path ([IO.Path]::GetTempPath()) ('dw-live-' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($dir)
try {
    $lead = New-DWSearchProvider 'fixture-lead' { param($q) [pscustomobject]@{ Url = 'https://www.rme-audio.de/downloads.html'; Title = 'lead' } }
    $d = Find-DeviceWatchOfficialRelease -Maker 'RME' -Model 'Fireface UFX+' -Scope 'Driver' -Installed '1.0.36' -SearchProvider $lead -RegistryPath (Join-Path $dir 'sources.json') -WindowsBuild 26100 -Architecture AMD64 -LabelTrusted $true
    # The RME page names the UFX+ beside several driver versions (2.10, 1.99, 1.43 on 2026-11-29): the generic reader
    # must refuse to pick one. (The dedicated 0.5.2 RME provider answers this device from its PID-matched row.)
    Live 'L-D01' ($d.Found -and $d.SearchUsed -and $d.Result -eq 'CantCheck' -and $d.Evidence -eq 'Possible' -and -not $d.Published -and $d.Reason -match 'different Windows driver versions') ('Discovery read the official RME page live, verified the model, and refused an ambiguous version: ' + $d.Reason)
    $d2 = Find-DeviceWatchOfficialRelease -Maker 'RME' -Model 'Fireface UFX+' -Scope 'Driver' -Installed '1.0.36' -SearchProvider $null -RegistryPath (Join-Path $dir 'sources.json') -WindowsBuild 26100 -Architecture AMD64
    Live 'L-D02' ($d2.Found -and -not $d2.SearchUsed -and $d2.Published -eq $d.Published) 'The page found through search was remembered and re-read live without searching'
} finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
if ($fail) { throw ('Phase 1 live gate: ' + $fail + ' failure(s)') }
Write-Output 'LIVE PHASE 1 PASS'
