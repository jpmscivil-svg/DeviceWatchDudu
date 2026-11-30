#requires -Version 5.1
# CLAUDE-AUTHORED (Workstream B): records one full online scan of this PC as a sanitised tape, for offline replay.
# Optional, never required. The tape stays on this PC (DeviceWatch\tapes in your local app data) unless you choose to
# share it. Serial numbers, instance paths, container IDs, user and computer names, profile paths and owner names are
# replaced by tokens; web search keeps result addresses only; no key or credential is ever written. The recording is
# refused (not written) if the final privacy check finds anything that names this PC or its user.
# Automatic sanitisation reduces what a recording holds; it is NOT a guarantee of anonymity. Every recording starts
# private and unreviewed; review it with tools\Review-DeviceWatchTape.ps1 before sharing it with anyone.
[CmdletBinding()]
param([string]$OutFile = '')
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'src\DeviceWatch.Tape.psm1')
Import-Module (Join-Path $repo 'src\DeviceWatch.PhysicalApp.psm1')
if (-not $OutFile) { $OutFile = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('DeviceWatch\tapes\scan-' + [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss') + '.tape') }
Start-DWTapeRecording -Path $OutFile -Note 'full online scan'
$ps = @{ CancelRequested = $false }
try { $scan = Get-DeviceWatchPhysicalScan -Online -ProgressState $ps } finally { $r = Stop-DWTape }
Write-Output ('Recorded ' + $r.Entries + ' inputs to ' + $r.Path + ' (' + @($scan.Cards).Count + ' devices). It is private and unreviewed: do not share it before reviewing it with tools\Review-DeviceWatchTape.ps1.')
