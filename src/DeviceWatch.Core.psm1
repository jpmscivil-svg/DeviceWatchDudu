# Requires Windows PowerShell 5.1. Inventory is intentionally never persisted.
Set-StrictMode -Version 2.0

Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Inventory.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Providers.psm1')

function Get-DeviceWatchScan {
    [CmdletBinding()]
    param(
        [switch]$Online,
        [hashtable]$ProgressState = @{},
        [string[]]$PortablePaths = @(),
        [int]$WindowsUpdateTimeoutSeconds = 120
    )
    if (-not $ProgressState.ContainsKey('CancelRequested')) { $ProgressState.CancelRequested = $false }
    $notices = New-Object 'System.Collections.Generic.List[string]'
    $ProgressState.Phase = 'Reading installed hardware and firmware...'
    $ProgressState.Percent = 8
    $inventory = Get-DeviceWatchInventory
    foreach ($notice in @($inventory.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
    $hardware = @($inventory.Items)
    $ProgressState.Phase = 'Reading hardware utilities...'
    $ProgressState.Percent = 25
    $utilities = @(Get-DeviceWatchUtilities)
    foreach ($portablePath in $PortablePaths) {
        if ($ProgressState.CancelRequested) { break }
        try {
            $portable = Get-DeviceWatchPortableUtility -FilePath $portablePath
            if ($null -ne $portable) { $utilities += $portable }
        } catch { $notices.Add('A selected portable utility could not be read. Select it again to check its installed version.') }
    }
    $utilities = @($utilities | Group-Object Id | ForEach-Object { $_.Group[0] })
    $windowsStatus = 'Not checked online'
    if ($Online -and -not $ProgressState.CancelRequested) {
        $ProgressState.Phase = 'Checking the configured Windows update service...'
        $ProgressState.Percent = 35
        $updateScan = Search-DeviceWatchUpdates -ProgressState $ProgressState -TimeoutSeconds $WindowsUpdateTimeoutSeconds
        foreach ($notice in @($updateScan.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
        $hardware = @(Merge-DeviceWatchUpdates -Items $hardware -ScanResult $updateScan)
        if ($updateScan.Success) { $windowsStatus = 'Windows update check completed' }
        elseif ($updateScan.Cancelled) { $windowsStatus = 'Windows update check cancelled' }
        else { $windowsStatus = 'Windows update check incomplete' }
        if (-not $ProgressState.CancelRequested) {
            $ProgressState.Phase = 'Checking supported utility publishers...'
            $ProgressState.Percent = 85
            $utilityScan = Update-DeviceWatchUtilities -Items $utilities -ProgressState $ProgressState
            $utilities = @($utilityScan.Items)
            foreach ($notice in @($utilityScan.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
        }
    }
    if (-not $Online) {
        $notices.Add('Local inventory only. Enable online checks and scan again to look for update offers.')
    }
    if ($ProgressState.CancelRequested) {
        $notices.Add('Scan cancelled. Displayed results may be incomplete.')
    }
    $items = @(Add-DeviceWatchSupportLinks -Items @($hardware + $utilities) -SystemModel ([string]$inventory.SystemModel))
    $ProgressState.Percent = 100
    $ProgressState.Phase = 'Scan complete'
    [pscustomobject]@{
        Items = $items
        Notices = @($notices | Select-Object -Unique)
        SystemModel = [string]$inventory.SystemModel
        OnlineRequested = [bool]$Online
        WindowsUpdateStatus = $windowsStatus
        Cancelled = [bool]$ProgressState.CancelRequested
        FinishedAtUtc = [DateTime]::UtcNow.ToString('o')
    }
}

function Get-DeviceWatchPreferencesPath {
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DeviceWatch\preferences.json'
}

function Read-DeviceWatchPreferences {
    [CmdletBinding()]
    param([string]$Path = (Get-DeviceWatchPreferencesPath))
    $ids = @()
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        try {
            $data = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($data.PSObject.Properties['IgnoredIds']) {
                $ids = @($data.IgnoredIds | Where-Object { $_ -is [string] -and $_ -cmatch '^[a-f0-9]{64}$' } | Select-Object -Unique)
            }
        } catch { $ids = @() }
    }
    [pscustomobject]@{ IgnoredIds = $ids }
}

function Write-DeviceWatchPreferences {
    [CmdletBinding()]
    param([string[]]$IgnoredIds = @(), [string]$Path = (Get-DeviceWatchPreferencesPath))
    $safeIds = @($IgnoredIds | Where-Object { $_ -cmatch '^[a-f0-9]{64}$' } | Select-Object -Unique)
    try {
        $directory = Split-Path -Parent $Path
        [void][IO.Directory]::CreateDirectory($directory)
        $content = [pscustomobject]@{ SchemaVersion = 1; IgnoredIds = $safeIds } | ConvertTo-Json -Depth 3
        $temporary = Join-Path $directory ('preferences-' + [Guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($temporary, $content, (New-Object Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $temporary -Destination $Path -Force -ErrorAction Stop
    } catch { throw 'Ignore preferences could not be saved. Your current choices remain active for this session.' }
}

function Get-DeviceWatchDemoResult {
    # Synthetic records only; never collected from a developer's machine.
    $definitions = @(
        @('Northstar NV500 SSD','firmware','N3.1','N3.4','Available','Firmware update offered','Northstar','Windows Update'),
        @('Aurora Graphics 680','driver','24.6.1','See update title','Available','Driver update offered','Aurora','Windows Update'),
        @('Waypoint Wireless Adapter','driver','3.2','Not verified','NoOffer','No Windows offer','Waypoint','Windows Update'),
        @('AsterBook 14 BIOS','firmware','1.08','Not verified','Review','Check manufacturer','Aster','Manufacturer support'),
        @('LibreHardwareMonitor','utility','0.9.5','0.9.6','Available','New stable release','LibreHardwareMonitor','GitHub releases'),
        @('Hardware Monitor Pro','utility','2.8','Not verified','Review','Check publisher','Example publisher','Publisher support')
    )
    $items = @()
    foreach ($d in $definitions) {
        $hash = [Security.Cryptography.SHA256]::Create()
        try { $id = ([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes(($d[0..1] -join '|'))))).Replace('-','').ToLowerInvariant() }
        finally { $hash.Dispose() }
        $isUtility = $d[1] -eq 'utility'
        $items += [pscustomobject]@{
            Id=$id; Name=$d[0]; Kind=$d[1]; InstalledVersion=$d[2]; AvailableVersion=$d[3]
            Status=$d[4]; StatusLabel=$d[5]; Provider=$d[6]; SourceName=$d[7]
            Description='Synthetic example - not a live scan'
            MatchDetails='Demo record. Compatibility has not been checked.'
            Cost=$(if ($isUtility) { 'See publisher terms' } else { 'Offered through Windows Update or manufacturer support' })
            SourceUrl=$null; ActionTarget=$null; ActionLabel='No action in demo'
            ReleaseNotes='Example result only. Real scans show the source and update title without guessing firmware compatibility.'
            Method='Use the official publisher or Windows update process'
            CheckedAt=''; WindowsUpdateTitle='Example update title'; PrivateHardwareIds=@()
        }
    }
    [pscustomobject]@{
        Items=$items; Notices=@('Demo mode: synthetic examples. No hardware scan or network request was made.')
        SystemModel='Example PC'; OnlineRequested=$false; WindowsUpdateStatus='Demo mode'; Cancelled=$false
        FinishedAtUtc=[DateTime]::UtcNow.ToString('o')
    }
}

Export-ModuleMember -Function Get-DeviceWatchScan, Get-DeviceWatchPreferencesPath, Read-DeviceWatchPreferences, Write-DeviceWatchPreferences, Get-DeviceWatchDemoResult
