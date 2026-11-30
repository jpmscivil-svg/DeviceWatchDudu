# Requires Windows PowerShell 5.1. Inventory is intentionally never persisted.
Set-StrictMode -Version 2.0

Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Inventory.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Providers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Physical.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Makers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ProviderPipeline.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Evidence.psm1')   # G35: provenance stamps

# Random local key; never part of an inventory or public source.
function Get-DWLocalIdentityKey {
    param([string]$Path = (Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\identity.key'))
    $key=New-Object byte[] 32; $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($key) } finally { $rng.Dispose() }
    $lock=$null; $temporary=$null
    try {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
        # Serialize all readers/repairers. Keep the empty lock file: deleting it
        # after releasing the handle can race a process that has already opened it.
        for ($attempt=0; $attempt -lt 40; $attempt++) {
            try { $lock=[IO.File]::Open($Path+'.lock',[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None); break }
            catch [IO.IOException] { Start-Sleep -Milliseconds 50 }
        }
        if ($null -eq $lock) { throw 'Identity key lock unavailable.' }
        if ([IO.File]::Exists($Path)) {
            $stored=[IO.File]::ReadAllBytes($Path)
            if ($stored.Length -eq 32) { return [pscustomobject]@{Key=$stored;Persistent=$true;Repaired=$false} }
        }
        $repair=[IO.File]::Exists($Path)
        $temporary=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
        [IO.File]::WriteAllBytes($temporary,$key)
        if ($repair) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temporary,$Path) }
        $stored=[IO.File]::ReadAllBytes($Path)
        if ($stored.Length -ne 32) { throw 'Invalid identity key.' }
        return [pscustomobject]@{Key=$stored;Persistent=$true;Repaired=$repair}
    } catch { return [pscustomobject]@{Key=$key;Persistent=$false;Repaired=$false} }
    finally {
        if ($temporary -and [IO.File]::Exists($temporary)) { try { [IO.File]::Delete($temporary) } catch {} }
        if ($null -ne $lock) { $lock.Dispose() }
    }
}
function Test-DWScanStop {
    param([hashtable]$State)
    if ([datetime]::UtcNow -ge [datetime]$State.DeadlineUtc) { $State.DeadlineExceeded=$true }
    return ($State.CancelRequested -or $State.DeadlineExceeded)
}
function Get-DeviceWatchScan {
    [CmdletBinding()]
    param(
        [switch]$Online,
        [hashtable]$ProgressState = @{},
        [string[]]$PortablePaths = @(),
        [int]$WindowsUpdateTimeoutSeconds = 120,
        [ValidateRange(5,900)][int]$OverallTimeoutSeconds = 360,
        # Windows Update runs in a separate process by default (crash containment). In-process is a diagnostic fallback.
        [switch]$InProcessWindowsUpdate,
        [switch]$PreserveComponents
    )
    if (-not $ProgressState.ContainsKey('CancelRequested')) { $ProgressState.CancelRequested = $false }
    $ProgressState.DeadlineUtc=[datetime]::UtcNow.AddSeconds($OverallTimeoutSeconds)
    $ProgressState.DeadlineExceeded=$false
    $notices = New-Object 'System.Collections.Generic.List[string]'
    $ProgressState.Phase = 'Reading installed hardware and firmware...'
    $ProgressState.Percent = 8
    $identity=Get-DWLocalIdentityKey
    if (-not $identity.Persistent) { $notices.Add('Device identity storage unavailable; device ignore choices may not survive restart.') }
    elseif ($identity.Repaired) { $notices.Add('A damaged local identity key was repaired. Select previously ignored physical devices again.') }
    $inventory = $(if ($PreserveComponents) { Get-DeviceWatchInventory -ProgressState $ProgressState -IdentityKey $identity.Key -PreserveComponents } else { Get-DeviceWatchInventory -ProgressState $ProgressState -IdentityKey $identity.Key })
    foreach ($notice in @($inventory.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
    $hardware = @($inventory.Items)
    $ProgressState.Phase = 'Reading hardware utilities...'
    $ProgressState.Percent = 25
    $utilities = @()
    if (-not (Test-DWScanStop $ProgressState)) { $utilities = @(Get-DeviceWatchUtilities -ProgressState $ProgressState) }
    foreach ($portablePath in $PortablePaths) {
        if (Test-DWScanStop $ProgressState) { break }
        try {
            $portable = Get-DeviceWatchPortableUtility -FilePath $portablePath
            if ($null -ne $portable) { $utilities += $portable }
        } catch { $notices.Add('A selected portable utility could not be read. Select it again to check its installed version.') }
    }
    $utilities = @($utilities | Group-Object Id | ForEach-Object { $_.Group[-1] })
    $windowsStatus = 'Not checked online'
    $windowsTimedOut=$false
    if ($Online -and -not (Test-DWScanStop $ProgressState)) {
        $ProgressState.Phase = 'Checking the configured Windows update service...'
        $ProgressState.Percent = 35
        $updateScan = if ($InProcessWindowsUpdate) { Search-DeviceWatchUpdates -ProgressState $ProgressState -TimeoutSeconds $WindowsUpdateTimeoutSeconds } else { Invoke-DeviceWatchUpdateSearchIsolated -ProgressState $ProgressState -TimeoutSeconds $WindowsUpdateTimeoutSeconds }
        foreach ($notice in @($updateScan.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
        $hardware = @(Merge-DeviceWatchUpdates -Items $hardware -ScanResult $updateScan)
        if ($updateScan.Success -or $updateScan.Partial) { foreach ($h in $hardware) { $h | Add-Member -NotePropertyName WindowsUpdateCheckedAt -NotePropertyValue ([string]$updateScan.CheckedAt) -Force } }
        Save-DWBaseState $hardware
        if ($updateScan.Success) { $windowsStatus = 'Windows update check completed' }
        elseif ($updateScan.TimedOut) { $windowsStatus = 'Windows update check timed out'; $windowsTimedOut=$true }
        elseif ($updateScan.Cancelled) { $windowsStatus = 'Windows update check cancelled' }
        else { $windowsStatus = 'Windows update check incomplete' }
        if (-not (Test-DWScanStop $ProgressState)) {
            # CLAUDE: the hardware-stage providers (catalog, Samsung, ASUS BIOS, NVIDIA, RME) run through the shared
            # provider pipeline, the same runner the acceptance replay uses. Provider bodies are unchanged.
            $ctx = New-DeviceWatchCheckContext -ProgressState $ProgressState -BoardMaker $(if ($inventory.PSObject.Properties['BoardMaker']) { [string]$inventory.BoardMaker } else { '' }) -BoardProduct $(if ($inventory.PSObject.Properties['BoardProduct']) { [string]$inventory.BoardProduct } else { '' }) -PreserveComponents:$PreserveComponents
            foreach ($notice in @(Invoke-DeviceWatchHardwareProviders -Items $hardware -Context $ctx)) { if ($notice) { $notices.Add([string]$notice) } }
        }
        if (-not (Test-DWScanStop $ProgressState)) {
            $ProgressState.Phase = 'Checking supported utility publishers...'
            $ProgressState.Percent = 85
            Save-DWBaseState $utilities
            $utilityScan = Update-DeviceWatchUtilities -Items $utilities -ProgressState $ProgressState
            $utilities = @($utilityScan.Items)
            foreach ($u in $utilities) { if ($null -ne $u -and $u.PSObject.Properties['Status'] -and [string]$u.Status -in @('Available', 'Current') -and -not $u.PSObject.Properties['EvidenceKind']) { Set-DWProvenance $u 'github-releases' } }
            foreach ($notice in @($utilityScan.Notices)) { if ($notice) { $notices.Add([string]$notice) } }
        }
    }
    if (-not $Online) {
        Save-DWBaseState @($hardware + $utilities)
        $notices.Add('Local inventory only. Enable online checks and scan again to look for update offers.')
    }
    if ($ProgressState.CancelRequested) {
        $notices.Add('Scan cancelled. Displayed results may be incomplete.')
    }
    if (Test-DWScanStop $ProgressState) {
        if ($ProgressState.DeadlineExceeded) { $notices.Add('Scan time budget exceeded; results may be incomplete.'); $windowsStatus='Scan time budget exceeded' }
    }
    $boardModel = if ($inventory.PSObject.Properties['BoardModel']) { [string]$inventory.BoardModel } else { '' }
    $items = @(Add-DeviceWatchSupportLinks -Items @($hardware + $utilities) -SystemModel ([string]$inventory.SystemModel) -BoardModel $boardModel)
    Set-DeviceWatchEvidence $items
    $ProgressState.Percent = 100
    $ProgressState.Phase = if ($ProgressState.DeadlineExceeded) {'Scan time budget exceeded'} elseif ($ProgressState.CancelRequested) {'Scan cancelled'} else {'Scan complete'}
    [pscustomobject]@{
        Items = $items
        Notices = @($notices | Select-Object -Unique)
        SystemModel = [string]$inventory.SystemModel
        BoardMaker = $(if ($inventory.PSObject.Properties['BoardMaker']) { [string]$inventory.BoardMaker } else { '' })
        BoardProduct = $(if ($inventory.PSObject.Properties['BoardProduct']) { [string]$inventory.BoardProduct } else { '' })
        Specs = @($(if ($inventory.PSObject.Properties['Specs']) { $inventory.Specs } else { @() }))
        OnlineRequested = [bool]$Online
        WindowsUpdateStatus = $windowsStatus
        Cancelled = [bool]$ProgressState.CancelRequested
        TimedOut = [bool]($windowsTimedOut -or $ProgressState.DeadlineExceeded)
        FinishedAtUtc = [DateTime]::UtcNow.ToString('o')
    }
}

function Get-DeviceWatchPreferencesPath {
    Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\preferences.json'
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
    $temporary=$null
    try {
        $directory = Split-Path -Parent $Path
        [void][IO.Directory]::CreateDirectory($directory)
        $content = [pscustomobject]@{ SchemaVersion = 1; IgnoredIds = $safeIds } | ConvertTo-Json -Depth 3
        $temporary = Join-Path $directory ('preferences-' + [Guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($temporary, $content, (New-Object Text.UTF8Encoding($false)))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temporary,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temporary,$Path) }
    } catch { throw 'Ignore preferences could not be saved. Your current choices remain active for this session.' }
    finally { if ($temporary -and [IO.File]::Exists($temporary)) { try { [IO.File]::Delete($temporary) } catch {} } }
}

# The state each row had before any online publisher check, so a per-device "Check online" starts
# from the same evidence as a full scan (Windows Update offers stay; publisher results are redone).
$script:DWBaseFields=@('Name','Description','Status','StatusLabel','AvailableVersion','MatchDetails','SourceName','SourceUrl','ActionTarget','ActionLabel','ReleaseNotes','Evidence','DownloadUrl','DownloadSha256','DownloadSigner','DownloadSize','ManufacturerResult','ManufacturerCheckedAt')
function Save-DWBaseState {
    param([AllowEmptyCollection()][object[]]$Items=@())
    foreach ($item in $Items) {
        if ($null -eq $item -or $item.PSObject.Properties['PrivateBaseState']) { continue }
        $state=@{}; foreach ($f in $script:DWBaseFields) { $p=$item.PSObject.Properties[$f]; $state[$f]=if ($null -ne $p) { $p.Value } else { $null } }
        $item | Add-Member -NotePropertyName PrivateBaseState -NotePropertyValue $state -Force
    }
}
function Test-DeviceWatchItemCheckable {
    [CmdletBinding()]
    param($Item,[string]$BoardMaker='')
    $kind=[string]$Item.Kind; $name=[string]$Item.Name; $provider=[string]$Item.Provider
    $ids=@($(if ($Item.PSObject.Properties['PrivateHardwareIds']) { $Item.PrivateHardwareIds } else { @() }))
    if ($kind -eq 'utility') { return [pscustomobject]@{ Supported=$true; Reason='' } }
    if ($kind -eq 'firmware') {
        if ($name -eq 'System BIOS / UEFI') { if ($BoardMaker -match '(?i)\bASUS|ASUSTeK') { return [pscustomobject]@{ Supported=$true; Reason='' } } else { return [pscustomobject]@{ Supported=$false; Reason='Online BIOS checks currently cover ASUS motherboards.' } } }
        if ([string]$Item.Method -eq 'Windows disk firmware inventory') { if ($name -match '(?i)^Samsung') { return [pscustomobject]@{ Supported=$true; Reason='' } } else { return [pscustomobject]@{ Supported=$false; Reason='Online SSD firmware checks currently cover Samsung drives.' } } }
        if (@($ids | Where-Object { [string]$_ -match '^UEFI\\RES_\{' }).Count) { return [pscustomobject]@{ Supported=$true; Reason='' } }
        return [pscustomobject]@{ Supported=$false; Reason='Windows does not expose enough about this firmware to look it up.' }
    }
    if ($provider -match '^(Microsoft|Microsoft Corporation|Microsoft Windows)$') { return [pscustomobject]@{ Supported=$false; Reason='Uses a driver built into Windows; Windows Update covers it.' } }
    if (@($ids | Where-Object { [string]$_ -match '^(PCI|HDAUDIO|USB|HID|INTELAUDIO|ACPI)\\' }).Count) { return [pscustomobject]@{ Supported=$true; Reason='' } }
    return [pscustomobject]@{ Supported=$false; Reason='No public lookup is available for this kind of device.' }
}
function Invoke-DeviceWatchItemCheck {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Item,[string]$BoardMaker='',[string]$BoardProduct='',[hashtable]$ProgressState=@{},[switch]$Refresh)
    if (-not $ProgressState.ContainsKey('CancelRequested')) { $ProgressState.CancelRequested=$false }
    $ProgressState.DeadlineUtc=[datetime]::UtcNow.AddSeconds(120); $ProgressState.DeadlineExceeded=$false
    $copy=$Item.PSObject.Copy()
    if ($copy.PSObject.Properties['PrivateBaseState']) { $base=$copy.PrivateBaseState; foreach ($f in $base.Keys) { $copy | Add-Member -NotePropertyName $f -NotePropertyValue $base[$f] -Force } }
    $notices=New-Object 'System.Collections.Generic.List[string]'
    $check=Test-DeviceWatchItemCheckable $copy $BoardMaker
    if (-not $check.Supported) { return [pscustomobject]@{ Item=$Item; Notices=@($check.Reason); Checked=$false } }
    Set-DeviceWatchOnlineRefresh ([bool]$Refresh)
    try {
        $ProgressState.Phase='Checking '+[string]$copy.Name+' online...'; $ProgressState.Percent=20
        $runs=@()
        if ($copy.Kind -eq 'utility') { $u=Update-DeviceWatchUtilities -Items @($copy) -ProgressState $ProgressState; if (@($u.Items).Count) { $copy=@($u.Items)[0] }; $runs+=$u }
        elseif ($copy.Name -eq 'System BIOS / UEFI') { $runs+=Update-DeviceWatchAsusBios -Items @($copy) -BoardMaker $BoardMaker -BoardProduct $BoardProduct -ProgressState $ProgressState }
        elseif ([string]$copy.Method -eq 'Windows disk firmware inventory') { $runs+=Update-DeviceWatchSamsungFirmware -Items @($copy) -ProgressState $ProgressState }
        else {
            $runs+=Update-DeviceWatchCatalogDrivers -Items @($copy) -ProgressState $ProgressState -BudgetSeconds 100
            if ($copy.Kind -eq 'driver') { $ProgressState.Percent=70; $runs+=Update-DeviceWatchNvidiaDrivers -Items @($copy) -ProgressState $ProgressState; $runs+=Update-DeviceWatchRmeDrivers -Items @($copy) -ProgressState $ProgressState }
        }
        foreach ($r in $runs) { foreach ($n in @($r.Notices)) { if ($n) { $notices.Add([string]$n) } } }
        # Only the manufacturer lookup is fresh; any Windows Update result keeps its own original timestamp.
        $copy | Add-Member -NotePropertyName ManufacturerCheckedAt -NotePropertyValue ([DateTimeOffset]::Now.ToString('o')) -Force
        if ($ProgressState.CancelRequested) { return [pscustomobject]@{ Item=$Item; Notices=@('Check cancelled; the previous result was kept.'); Checked=$false } }
        if ($ProgressState.DeadlineExceeded) { $notices.Add('The online check reached its time limit; results may be incomplete.') }
        Set-DeviceWatchEvidence @($copy)
        $ProgressState.Percent=100; $ProgressState.Phase='Online check complete.'
        return [pscustomobject]@{ Item=$copy; Notices=@($notices.ToArray() | Select-Object -Unique); Checked=$true }
    } finally { Set-DeviceWatchOnlineRefresh $false }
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
            Category=$(switch ($d[1]) { 'firmware' { 'Storage firmware' } 'utility' { 'Hardware utilities' } default { 'Graphics' } })
        }
    }
    Set-DeviceWatchEvidence $items
    foreach ($i in $items) { if ($i.Status -in @('Available', 'Current')) { Set-DWProvenance $i 'demo' } }   # synthetic demo rows only
    [pscustomobject]@{
        Items=$items; Notices=@('Demo mode: synthetic examples. No hardware scan or network request was made.')
        Specs=@([pscustomobject]@{Label='Computer';Value='Example PC'},[pscustomobject]@{Label='Processor';Value='Example 8-core processor'},[pscustomobject]@{Label='Memory';Value='32 GB'})
        SystemModel='Example PC'; OnlineRequested=$false; WindowsUpdateStatus='Demo mode'; Cancelled=$false
        FinishedAtUtc=[DateTime]::UtcNow.ToString('o')
    }
}

# 0.7.1: "Check online" re-reads what is installed before comparing. Rows are matched to a fresh local inventory by
# their stable Id, or by physical device plus hardware IDs when a new driver changed the name or provider. A changed
# version or provider invalidates the earlier findings for that component (including a Windows Update offer from the
# previous full scan); unchanged components keep them.
function Set-DWStaleInstalledState {
    # G41: when what is installed could not be re-read (the refresh failed, or the component was not found), the
    # previous scan's result is kept for reference only. Nothing about this component is confirmed until its
    # installed version has been re-read: no claim, no provenance, no Windows Update offer presented as current.
    param($Row, [ValidateSet('Failed', 'Missing')][string]$Reason, [string]$Now = ([datetime]::UtcNow.ToString('o')))
    $copy = $Row.PSObject.Copy()
    $get = { param($n) $p = $copy.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { [string]$p.Value } else { '' } }
    $prev = (& $get 'StatusLabel'); if (-not $prev) { $prev = (& $get 'Status') }
    $prevVer = & $get 'AvailableVersion'; $prevOffer = & $get 'WindowsUpdateTitle'
    foreach ($n in @('PreviousStatus', 'PreviousAvailableVersion', 'PreviousWindowsUpdateTitle')) { if ($copy.PSObject.Properties[$n]) { $copy.PSObject.Properties.Remove($n) } }
    $copy | Add-Member -NotePropertyName PreviousStatus -NotePropertyValue (& $get 'Status') -Force
    $copy | Add-Member -NotePropertyName PreviousAvailableVersion -NotePropertyValue $prevVer -Force
    $copy | Add-Member -NotePropertyName PreviousWindowsUpdateTitle -NotePropertyValue $prevOffer -Force
    foreach ($n in @('EvidenceKind', 'EvidenceProvider', 'CatalogResult', 'CatalogUnavailable', 'ManufacturerResult', 'WindowsUpdateProof', 'WindowsUpdateProofAt')) { if ($copy.PSObject.Properties[$n]) { $copy.PSObject.Properties.Remove($n) } }
    $why = if ($Reason -eq 'Missing') { 'This component was not found when its installed version was re-read (disconnected or removed).' } else { 'Its installed version could not be re-read from Windows.' }
    $ref = if ($prev -or $prevVer -or $prevOffer) { ' Earlier result, kept for reference only: ' + ((@($prev, $(if ($prevVer -and $prevVer -ne 'Not verified') { 'version ' + $prevVer }), $(if ($prevOffer) { 'offer "' + $prevOffer + '"' })) | Where-Object { $_ }) -join ', ') + '.' } else { '' }
    $set = @{ Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = 'Not verified'; StatusLabel = 'Installed version not re-read'; WindowsUpdateTitle = ''; LocalRefresh = $Reason; LocalCheckedAt = $Now
        MatchDetails = ($why + ' Nothing is confirmed for it now.' + $ref + ' Run Check online again, or a full scan, once it is connected.') }
    foreach ($n in $set.Keys) { $copy | Add-Member -NotePropertyName $n -NotePropertyValue $set[$n] -Force }
    return $copy
}
function Merge-DeviceWatchInstalledState {
    [CmdletBinding()]
    param([object[]]$Rows = @(), [object[]]$Fresh = @(), [string]$Now = ([datetime]::UtcNow.ToString('o')))
    $v = { param($o, $n) if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $null }
    $hwKey = { param($r) ([string](& $v $r 'PhysicalKey')) + '|' + ((@(& $v $r 'PrivateHardwareIds') | ForEach-Object { ([string]$_).ToUpperInvariant() } | Sort-Object) -join ';') }
    $byId = @{}; $byHw = @{}
    foreach ($f in @($Fresh)) { if ($null -eq $f) { continue }; $byId[[string](& $v $f 'Id')] = $f; $k = & $hwKey $f; if (-not $byHw.ContainsKey($k)) { $byHw[$k] = $f } else { $byHw[$k] = $null } }
    $changed = 0; $missing = 0
    $out = @(foreach ($r in @($Rows)) {
        if ($null -eq $r -or [string](& $v $r 'Kind') -eq 'utility') { $r; continue }
        $f = $byId[[string](& $v $r 'Id')]
        if ($null -eq $f -and @(& $v $r 'PrivateHardwareIds').Count) { $f = $byHw[(& $hwKey $r)] }
        if ($null -eq $f) { $missing++; Set-DWStaleInstalledState -Row $r -Reason Missing -Now $Now; continue }
        $copy = $r.PSObject.Copy()
        $oldV = [string](& $v $r 'InstalledVersion'); $newV = [string](& $v $f 'InstalledVersion')
        $oldP = [string](& $v $r 'Provider'); $newP = [string](& $v $f 'Provider')
        if ($oldV -ne $newV -or $oldP -ne $newP) {
            $changed++
            foreach ($n in @('InstalledVersion', 'Provider', 'Name', 'Description', 'PrivateHardwareIds', 'PrivateCompatibleIds', 'DriverDate', 'HasProblem')) { $val = & $v $f $n; if ($null -ne $val) { $copy | Add-Member -NotePropertyName $n -NotePropertyValue $val -Force } }
            foreach ($n in @('CatalogResult', 'CatalogUnavailable', 'ManufacturerResult', 'WindowsUpdateProof', 'WindowsUpdateProofAt', 'WindowsUpdatePolicy', 'DownloadUrl')) { if ($copy.PSObject.Properties[$n]) { $copy.PSObject.Properties.Remove($n) } }
            $was = if ($oldP -ne $newP) { $oldV + ' (' + $oldP + ')' } else { $oldV }; $now2 = if ($oldP -ne $newP) { $newV + ' (' + $newP + ')' } else { $newV }
            $set = @{ Status = 'Review'; Evidence = 'Unchecked'; AvailableVersion = 'Not verified'; StatusLabel = 'Installed version changed'; WindowsUpdateTitle = ''; SourceName = 'Local Windows inventory'; SourceUrl = $null; ActionTarget = $null; ActionLabel = 'Check publisher'; ReleaseNotes = ''; CheckedAt = $Now
                MatchDetails = ('Installed version re-read from Windows: was ' + $was + ', now ' + $now2 + '. Earlier findings for this component, including any Windows Update offer from the previous full scan, no longer apply; run a full scan to refresh Windows Update.') }
            foreach ($n in $set.Keys) { $copy | Add-Member -NotePropertyName $n -NotePropertyValue $set[$n] -Force }
        }
        $copy | Add-Member -NotePropertyName LocalCheckedAt -NotePropertyValue $Now -Force
        $copy | Add-Member -NotePropertyName LocalRefresh -NotePropertyValue 'Fresh' -Force
        $copy
    })
    [pscustomobject]@{ Rows = $out; Changed = $changed; Missing = $missing }
}
function Update-DeviceWatchInstalledState {
    [CmdletBinding()]
    param([object[]]$Rows = @(), [hashtable]$ProgressState = @{})
    $identity = Get-DWLocalIdentityKey
    $inv = Get-DeviceWatchInventory -ProgressState $ProgressState -IdentityKey $identity.Key -PreserveComponents
    Merge-DeviceWatchInstalledState -Rows $Rows -Fresh @($inv.Items)
}
Export-ModuleMember -Function Set-DWStaleInstalledState, Merge-DeviceWatchInstalledState, Update-DeviceWatchInstalledState, Get-DeviceWatchScan, Get-DeviceWatchPreferencesPath, Read-DeviceWatchPreferences, Write-DeviceWatchPreferences, Get-DeviceWatchDemoResult, Test-DeviceWatchItemCheckable, Invoke-DeviceWatchItemCheck
