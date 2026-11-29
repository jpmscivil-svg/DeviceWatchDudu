#requires -Version 5.1
<#
  CLAUDE-AUTHORED regression tests - DeviceWatch round 2 (reviewing 4c3b720 against baseline 31f5ffd).
  Synthetic data only: no real inventory, no Windows Update, no network, no registry writes.
  Runs against ANY checkout so the same cases can be shown to fail on the baseline and pass on the fix:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File Test-ClaudeRound2.ps1 -RepoRoot <checkout> -Label current -OutFile claude-round2-current.json

  Kind: Regression = expected behaviour (FAIL is a defect). Design = reviewer recommendation (FAIL documents behaviour).
        Experimental = timing/race dependent. SKIP = capability absent in this checkout (e.g. baseline has no identity key).
  -FailOnRegression makes the script exit 1 when any Regression case fails (use for the corrected branch only).
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$RepoRoot, [string]$Label = 'checkout', [string]$OutFile = '', [switch]$FailOnRegression)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Inventory.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Providers.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Core.psm1') -Force
$invModule = Get-Module DeviceWatch.Inventory | Select-Object -First 1
$coreModule = Get-Module DeviceWatch.Core | Select-Object -First 1
$hasFactory = (Get-Command Search-DeviceWatchUpdates).Parameters.ContainsKey('SessionFactory')
$hasIdentity = [bool](& $coreModule { Get-Command Get-DWLocalIdentityKey -ErrorAction SilentlyContinue })

$results = New-Object 'System.Collections.Generic.List[object]'
function Invoke-ClaudeCase {
    param([string]$Id, [string]$Kind, [string]$Name, [scriptblock]$Body, [bool]$Requires = $true)
    if (-not $Requires) { $results.Add([pscustomobject]@{ Id = $Id; Kind = $Kind; Result = 'SKIP'; Name = $Name; Detail = 'capability absent in this checkout'; Ms = 0 }); return }
    $outcome = 'FAIL'; $detail = ''; $sw = [Diagnostics.Stopwatch]::StartNew()
    try { $r = & $Body; if ($r.Pass) { $outcome = 'PASS' }; $detail = [string]$r.Detail }
    catch { $detail = 'Threw ' + $_.Exception.GetType().Name + ': ' + $_.Exception.Message }
    $sw.Stop()
    $results.Add([pscustomobject]@{ Id = $Id; Kind = $Kind; Result = $outcome; Name = $Name; Detail = $detail; Ms = [Math]::Round($sw.Elapsed.TotalMilliseconds) })
}
function New-CRow {
    param([string]$Name, [string]$Kind = 'driver', [string[]]$Ids = @(), [string[]]$Compat = @())
    [pscustomobject]@{
        Id = ('{0:x64}' -f ([Math]::Abs($Name.GetHashCode()))); Name = $Name; Kind = $Kind; InstalledVersion = '1.0'; AvailableVersion = 'Not verified'
        Status = 'Review'; StatusLabel = 'Check publisher'; Provider = 'Synthetic vendor'; Description = ''; MatchDetails = ''
        Cost = 'Check publisher'; SourceName = 'Local Windows inventory'; SourceUrl = $null; ActionLabel = 'Check publisher'
        ActionTarget = $null; ReleaseNotes = ''; Method = 'Local inventory'; CheckedAt = $null; WindowsUpdateTitle = ''
        PrivateHardwareIds = @($Ids); PrivateCompatibleIds = @($Compat)
    }
}
function New-COffer {
    param([string]$Title, [string]$Class = 'System', [object[]]$Ids = @(), [bool]$BrowseOnly = $true)
    [pscustomobject]@{ Id = ('upd-' + $Title); Title = $Title; DriverClass = $Class; HardwareIds = @($Ids); Provider = 'Synthetic vendor'
        Manufacturer = 'Synthetic vendor'; Model = ''; DriverDate = ''; BrowseOnly = $BrowseOnly; ReleaseNotes = '' }
}
function Invoke-CMerge { param([object[]]$Rows, [object[]]$Offers, [bool]$Success = $true, [bool]$Partial = $false)
    @(Merge-DeviceWatchUpdates -Items $Rows -ScanResult ([pscustomobject]@{ Success = $Success; Partial = $Partial; Cancelled = $false; Updates = @($Offers); Notices = @(); CheckedAt = '2026-01-02T00:00:00Z' })) }
function Find-CRow { param([object[]]$Rows, [string]$Name) @($Rows | Where-Object { $_.Name -eq $Name })[0] }
$gA = 'UEFI\RES_{0C1A0000-0000-4000-8000-0000000000A1}'
$gZ = 'UEFI\RES_{0C1A0000-0000-4000-8000-0000000000F9}'

# ============================== matching ==============================
Invoke-ClaudeCase 'C-M01' 'Regression' 'Unrelated UEFI offer leaves a driver row as NoOffer' {
    $out = @(Invoke-CMerge @((New-CRow 'NIC' 'driver' @('PCI\VEN_AAAA&DEV_0001'))) @((New-COffer 'FW other' 'Firmware' @($gZ))))
    $d = Find-CRow $out 'NIC'; @{ Pass = ($d.Status -eq 'NoOffer'); Detail = 'status=' + $d.Status }
}
Invoke-ClaudeCase 'C-M02' 'Regression' 'Genuine UEFI match with global ErrorActionPreference=Stop (worker setting)' {
    $saved = $global:ErrorActionPreference
    try { $global:ErrorActionPreference = 'Stop'; $out = @(Invoke-CMerge @((New-CRow 'SysFW' 'firmware' @(($gA + '&REV_1'), $gA))) @((New-COffer 'FW 2' 'System' @($gA)))) }
    finally { $global:ErrorActionPreference = $saved }
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available' -and $out[0].WindowsUpdateTitle -ceq 'FW 2'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status + ' title=[' + $out[0].WindowsUpdateTitle + ']' }
}
Invoke-ClaudeCase 'C-M03' 'Regression' 'Driver match after a UEFI offer keeps its own title' {
    $saved = $global:ErrorActionPreference
    try { $global:ErrorActionPreference = 'Continue'; $out = @(Invoke-CMerge @((New-CRow 'GPU' 'driver' @('PCI\VEN_BBBB&DEV_0002'))) @((New-COffer 'FW other' 'Firmware' @($gZ)), (New-COffer 'GPU drv' 'Display' @('pci\ven_bbbb&dev_0002')))) 2>$null }
    finally { $global:ErrorActionPreference = $saved }
    $d = Find-CRow $out 'GPU'; @{ Pass = ($d.Status -eq 'Available' -and $d.WindowsUpdateTitle -ceq 'GPU drv'); Detail = 'status=' + $d.Status + ' title=[' + $d.WindowsUpdateTitle + ']' }
}
Invoke-ClaudeCase 'C-M04' 'Regression' 'Driver offer never matches a firmware row with the same ID; offer kept separately' {
    $out = @(Invoke-CMerge @((New-CRow 'CtlFW' 'firmware' @('PCI\VEN_CCCC&DEV_0003'))) @((New-COffer 'Drv same id' 'System' @('PCI\VEN_CCCC&DEV_0003'))))
    $f = Find-CRow $out 'CtlFW'; @{ Pass = ($f.Status -ne 'Available' -and $out.Count -eq 2); Detail = 'fw=' + $f.Status + ' rows=' + $out.Count }
}
Invoke-ClaudeCase 'C-M05' 'Regression' 'Case and surrounding whitespace normalised on both sides' {
    $out = @(Invoke-CMerge @((New-CRow 'Dock' 'driver' @(' USB\VID_1111&PID_0001 '))) @((New-COffer 'Dock drv' 'USB' @("`tusb\vid_1111&pid_0001  "))))
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status }
}
Invoke-ClaudeCase 'C-M06' 'Regression' 'Empty / whitespace / null identifiers never match each other' {
    $out = @(Invoke-CMerge @((New-CRow 'Blank' 'driver' @('', ' '))) @((New-COffer 'Blank offer' 'System' @('', ' ', $null))))
    $b = Find-CRow $out 'Blank'; @{ Pass = ($b.Status -eq 'NoOffer' -and $out.Count -eq 2); Detail = 'status=' + $b.Status + ' rows=' + $out.Count }
}
Invoke-ClaudeCase 'C-M07' 'Regression' 'Prefix/suffix/other-bus look-alikes do not match' {
    $offers = @((New-COffer 'Longer' 'System' @('PCI\VEN_1234&DEV_5678&SUBSYS_000100001')), (New-COffer 'Shorter' 'System' @('PCI\VEN_1234&DEV_567')), (New-COffer 'Bus' 'System' @('ACPI\VEN_1234&DEV_5678&SUBSYS_00010000')))
    $out = @(Invoke-CMerge @((New-CRow 'Bridge' 'driver' @('PCI\VEN_1234&DEV_5678&SUBSYS_00010000'))) $offers)
    $r = Find-CRow $out 'Bridge'; @{ Pass = ($r.Status -eq 'NoOffer' -and $out.Count -eq 4); Detail = 'status=' + $r.Status + ' rows=' + $out.Count }
}
Invoke-ClaudeCase 'C-M08' 'Regression' 'Repeated IDs inside one offer and two offers for one row: titles once each, offer order' {
    $o1 = New-COffer 'Audio 1' 'MEDIA' @('HDAUDIO\FUNC_01&VEN_2222&DEV_0001', 'hdaudio\func_01&ven_2222&dev_0001', 'HDAUDIO\FUNC_01&VEN_2222')
    $o2 = New-COffer 'Audio 2' 'MEDIA' @('HDAUDIO\FUNC_01&VEN_2222')
    $out = @(Invoke-CMerge @((New-CRow 'Audio' 'driver' @('HDAUDIO\FUNC_01&VEN_2222&DEV_0001', 'HDAUDIO\FUNC_01&VEN_2222'))) @($o1, $o2))
    @{ Pass = ($out.Count -eq 1 -and $out[0].WindowsUpdateTitle -ceq ('Audio 1' + [Environment]::NewLine + 'Audio 2')); Detail = 'rows=' + $out.Count }
}
Invoke-ClaudeCase 'C-M09' 'Regression' 'Row order preserved; unmatched offers appended in offer order' {
    $rows = @((New-CRow 'R-c' 'driver' @('X\3')), (New-CRow 'R-a' 'driver' @('X\1')), (New-CRow 'R-b' 'driver' @('X\2')))
    $out = @(Invoke-CMerge $rows @((New-COffer 'U-2' 'System' @('Y\2')), (New-COffer 'M-1' 'System' @('X\1')), (New-COffer 'U-1' 'System' @('Y\1'))))
    $names = @($out | ForEach-Object { $_.Name }) -join ','
    @{ Pass = ($names -ceq 'R-c,R-a,R-b,U-2,U-1'); Detail = $names }
}
Invoke-ClaudeCase 'C-M10' 'Regression' 'Partial scan: no NoOffer claims, reported offers kept' {
    $out = @(Invoke-CMerge @((New-CRow 'P1' 'driver' @('X\1')), (New-CRow 'P2' 'driver' @('X\2'))) @((New-COffer 'O1' 'System' @('X\1'))) $false $true)
    @{ Pass = ((Find-CRow $out 'P1').Status -eq 'Available' -and (Find-CRow $out 'P2').Status -eq 'Review'); Detail = (Find-CRow $out 'P1').Status + '/' + (Find-CRow $out 'P2').Status }
}
Invoke-ClaudeCase 'C-M11' 'Regression' 'Non-optional unmatched offer opens main Windows Update page (F10)' {
    $out = @(Invoke-CMerge @() @((New-COffer 'Auto offer' 'System' @('Z\1') $false)))
    @{ Pass = ($out[0].ActionTarget -ceq 'ms-settings:windowsupdate'); Detail = 'target=' + $out[0].ActionTarget }
}
Invoke-ClaudeCase 'C-M12' 'Design' 'Generic shared compatible ID must not mark every sharing device "available" in the list' {
    $out = @(Invoke-CMerge @((New-CRow 'Mouse' 'driver' @('HID\VID_3333&PID_0001') @('HID_DEVICE_SYSTEM_MOUSE')), (New-CRow 'Pen' 'driver' @('HID\VID_4444&PID_0002') @('HID_DEVICE_SYSTEM_MOUSE'))) @((New-COffer 'Generic pointer' 'HIDClass' @('HID_DEVICE_SYSTEM_MOUSE'))))
    $n = @($out | Where-Object { $_.Status -eq 'Available' -and $_.Name -in @('Mouse', 'Pen') }).Count
    @{ Pass = ($n -le 1); Detail = 'rows Available=' + $n + ' (caveat text only in details pane)' }
}
Invoke-ClaudeCase 'C-M13' 'Design' 'UEFI resource offer on RES GUID (compatible-ID shape) is not labelled "not unique device identification"' {
    $out = @(Invoke-CMerge @((New-CRow 'Device Firmware' 'firmware' @($gA + '&REV_5') @($gA))) @((New-COffer 'Capsule' 'Firmware' @($gA))))
    $f = $out[0]; @{ Pass = ($f.Status -eq 'Available' -and $f.MatchDetails -notmatch 'not unique'); Detail = 'status=' + $f.Status + ' caveat=' + [bool]($f.MatchDetails -match 'not unique') }
}

Invoke-ClaudeCase 'C-D01' 'Diagnostic' 'C-M02 variant: same data, global EAP=Continue' {
    $saved = $global:ErrorActionPreference
    try { $global:ErrorActionPreference = 'Continue'; $out = @(Invoke-CMerge @((New-CRow 'SysFW' 'firmware' @(($gA + '&REV_1'), $gA))) @((New-COffer 'FW 2' 'System' @($gA)))) }
    finally { $global:ErrorActionPreference = $saved }
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status }
}
Invoke-ClaudeCase 'C-D02' 'Diagnostic' 'C-M02 variant: single RES id on row, global EAP=Stop' {
    $saved = $global:ErrorActionPreference
    try { $global:ErrorActionPreference = 'Stop'; $out = @(Invoke-CMerge @((New-CRow 'SysFW' 'firmware' @($gA))) @((New-COffer 'FW 2' 'System' @($gA)))) }
    finally { $global:ErrorActionPreference = $saved }
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status }
}
Invoke-ClaudeCase 'C-D03' 'Diagnostic' 'C-M02 variant: REV id first then RES id, offer class Firmware, EAP=Continue' {
    $out = @(Invoke-CMerge @((New-CRow 'SysFW' 'firmware' @(($gA + '&REV_1'), $gA))) @((New-COffer 'FW 2' 'Firmware' @($gA))))
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status }
}
Invoke-ClaudeCase 'C-D04' 'Diagnostic' 'Two-ID driver row, second ID matches, EAP=Continue' {
    $out = @(Invoke-CMerge @((New-CRow 'Two' 'driver' @('PCI\VEN_7&DEV_1&SUBSYS_1', 'PCI\VEN_7&DEV_1'))) @((New-COffer 'Two drv' 'System' @('PCI\VEN_7&DEV_1'))))
    @{ Pass = ($out.Count -eq 1 -and $out[0].Status -eq 'Available'); Detail = 'rows=' + $out.Count + ' status=' + $out[0].Status }
}

# ============================== identity ==============================
function Invoke-CMockInventory {
    param([object[]]$Entities, [object[]]$Disks = @(), [byte[]]$Key, [object[]]$Drivers = @(), [object[]]$PhysicalDisks = $null)
    $useKey = (Get-Command Get-DeviceWatchInventory).Parameters.ContainsKey('IdentityKey')
    & $invModule {
        param($Entities, $Disks, $Key, $UseKey, $Drivers, $PhysicalDisks)
        $script:CEnt = $Entities; $script:CDisk = $Disks; $script:CDrv = $Drivers; $script:CPd = $PhysicalDisks
        function script:Get-CimInstance {
            [CmdletBinding()] param([string]$ClassName, [string[]]$Property, [string]$Filter, [string]$Namespace, [int]$OperationTimeoutSec)
            switch ($ClassName) {
                'Win32_ComputerSystem' { [pscustomobject]@{ Manufacturer = 'Synthetic vendor'; Model = 'Synthetic PC' } }
                'Win32_BaseBoard' { [pscustomobject]@{ Manufacturer = 'Synthetic board vendor'; Product = 'Board' } }
                'Win32_PnPSignedDriver' { $script:CDrv }
                'Win32_PnPEntity' { $script:CEnt }
                'Win32_BIOS' { [pscustomobject]@{ Manufacturer = 'Synthetic BIOS'; SMBIOSBIOSVersion = '1'; ReleaseDate = $null } }
                'Win32_DiskDrive' { $script:CDisk }
                'MSFT_PhysicalDisk' { if ($null -eq $script:CPd) { throw 'Unexpected query' }; $script:CPd }
                default { throw 'Unexpected query' }
            }
        }
        try { if ($UseKey -and $null -ne $Key) { Get-DeviceWatchInventory -IdentityKey $Key } else { Get-DeviceWatchInventory } }
        finally { Remove-Item Function:script:Get-CimInstance -ErrorAction SilentlyContinue; Remove-Variable CEnt, CDisk, CDrv, CPd -Scope Script -ErrorAction SilentlyContinue }
    } $Entities $Disks $Key $useKey $Drivers $PhysicalDisks
}
$claudeKey = [byte[]](101..132)
Invoke-ClaudeCase 'C-I01' 'Regression' 'Identical SSDs with different firmware revisions: two rows, distinct IDs, both revisions' {
    $disks = @([pscustomobject]@{ Model = 'Synthetic SSD 1TB'; FirmwareRevision = 'A1'; Manufacturer = 'x'; PNPDeviceID = 'SCSI\DISK&VEN_S\CLAUDE-1'; Index = 0 }, [pscustomobject]@{ Model = 'Synthetic SSD 1TB'; FirmwareRevision = 'B2'; Manufacturer = 'x'; PNPDeviceID = 'SCSI\DISK&VEN_S\CLAUDE-2'; Index = 1 })
    $inv = Invoke-CMockInventory @() $disks $claudeKey
    $d = @($inv.Items | Where-Object { $_.Name -eq 'Synthetic SSD 1TB firmware' })
    @{ Pass = ($d.Count -eq 2 -and @($d.Id | Select-Object -Unique).Count -eq 2 -and (@($d.InstalledVersion | Sort-Object) -join ',') -eq 'A1,B2'); Detail = 'rows=' + $d.Count }
}
Invoke-ClaudeCase 'C-I02' 'Regression' 'Device identity unchanged after a driver update (version change only)' {
    $ent = [pscustomobject]@{ DeviceID = 'PCI\VEN_1&DEV_2\CLAUDE-INST'; Name = 'Same NIC'; Manufacturer = 'v'; PNPClass = 'Net'; HardwareID = @('PCI\VEN_1&DEV_2'); CompatibleID = $null; ConfigManagerErrorCode = 0 }
    $drv = { param($ver) [pscustomobject]@{ DeviceID = 'PCI\VEN_1&DEV_2\CLAUDE-INST'; DeviceName = 'Same NIC'; DeviceClass = 'Net'; DriverVersion = $ver; DriverDate = $null; DriverProviderName = 'v'; Manufacturer = 'v'; InfName = 'x.inf'; IsSigned = $true } }
    $a = Invoke-CMockInventory @($ent) @() $claudeKey @((& $drv '1.0.0.1')); $b = Invoke-CMockInventory @($ent) @() $claudeKey @((& $drv '2.0.0.7'))
    $ra = @($a.Items | Where-Object Name -eq 'Same NIC')[0]; $rb = @($b.Items | Where-Object Name -eq 'Same NIC')[0]
    @{ Pass = ($ra.Id -ceq $rb.Id -and $ra.InstalledVersion -ne $rb.InstalledVersion); Detail = 'stable=' + ($ra.Id -ceq $rb.Id) + ' versions=' + $ra.InstalledVersion + '/' + $rb.InstalledVersion }
} $hasIdentity
Invoke-ClaudeCase 'C-I03' 'Design' 'Device with empty instance ID keeps one identity across scans (ignore can persist)' {
    $e = [pscustomobject]@{ DeviceID = ''; Name = 'No instance'; Manufacturer = 'v'; PNPClass = 'Net'; HardwareID = @('PCI\VEN_9&DEV_9'); CompatibleID = $null; ConfigManagerErrorCode = 0 }
    $a = Invoke-CMockInventory @($e) @() $claudeKey; $b = Invoke-CMockInventory @($e) @() $claudeKey
    $ia = @($a.Items | Where-Object Name -eq 'No instance')[0].Id; $ib = @($b.Items | Where-Object Name -eq 'No instance')[0].Id
    @{ Pass = ($ia -ceq $ib); Detail = 'stable=' + ($ia -ceq $ib) }
} $hasIdentity
Invoke-ClaudeCase 'C-I04' 'Design' 'Pre-existing (baseline-format) ignore of a device still applies after upgrade, or is migrated' {
    $e = [pscustomobject]@{ DeviceID = 'PCI\VEN_1&DEV_2\CLAUDE-INST'; Name = 'Legacy NIC'; Manufacturer = 'Legacy vendor'; PNPClass = 'Net'; HardwareID = @('PCI\VEN_1&DEV_2'); CompatibleID = $null; ConfigManagerErrorCode = 0 }
    $inv = Invoke-CMockInventory @($e) @() $claudeKey
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $legacy = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('driver|legacy nic|legacy vendor')))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
    $row = @($inv.Items | Where-Object Name -eq 'Legacy NIC')[0]
    @{ Pass = ($row.Id -ceq $legacy); Detail = 'legacy id still matches=' + ($row.Id -ceq $legacy) + ' (no migration code present)' }
} $hasIdentity
function Invoke-CKey { param([string]$Path) & $coreModule { param($p) Get-DWLocalIdentityKey -Path $p } $Path }
function New-CTempDir { $d = Join-Path ([IO.Path]::GetTempPath()) ('claude-dw-' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($d); $d }
Invoke-ClaudeCase 'C-I05' 'Regression' 'Fresh identity key: created, 32 bytes, persistent, stable on second call' {
    $dir = New-CTempDir
    try { $p = Join-Path $dir 'sub\identity.key'; $a = Invoke-CKey $p; $b = Invoke-CKey $p
        @{ Pass = ($a.Persistent -and $b.Persistent -and ([IO.File]::ReadAllBytes($p).Length -eq 32) -and ([Convert]::ToBase64String($a.Key) -ceq [Convert]::ToBase64String($b.Key))); Detail = 'persistent=' + $a.Persistent + '/' + $b.Persistent } }
    finally { [IO.Directory]::Delete($dir, $true) }
} $hasIdentity
Invoke-ClaudeCase 'C-I06' 'Regression' 'Truncated (5-byte) identity key is repaired, not ignored on every scan' {
    $dir = New-CTempDir
    try { $p = Join-Path $dir 'identity.key'; [IO.File]::WriteAllBytes($p, [byte[]](1..5)); $a = Invoke-CKey $p; $b = Invoke-CKey $p
        $same = ([Convert]::ToBase64String($a.Key) -ceq [Convert]::ToBase64String($b.Key))
        @{ Pass = ($b.Persistent -and $same); Detail = ('persistent={0}/{1}; same key across scans={2}; file bytes={3}' -f $a.Persistent, $b.Persistent, $same, [IO.File]::ReadAllBytes($p).Length) } }
    finally { [IO.Directory]::Delete($dir, $true) }
} $hasIdentity
Invoke-ClaudeCase 'C-I07' 'Regression' 'Zero-byte identity key (crash between create and write) is repaired' {
    $dir = New-CTempDir
    try { $p = Join-Path $dir 'identity.key'; [IO.File]::WriteAllBytes($p, [byte[]]@()); $a = Invoke-CKey $p; $b = Invoke-CKey $p
        $same = ([Convert]::ToBase64String($a.Key) -ceq [Convert]::ToBase64String($b.Key))
        @{ Pass = ($b.Persistent -and $same); Detail = ('persistent={0}/{1}; same={2}' -f $a.Persistent, $b.Persistent, $same) } }
    finally { [IO.Directory]::Delete($dir, $true) }
} $hasIdentity
Invoke-ClaudeCase 'C-I08' 'Experimental' 'Concurrent first run (6 runspaces): all obtain the same persistent key' {
    $dir = New-CTempDir
    try {
        $p = Join-Path $dir 'identity.key'; $corePath = Join-Path $RepoRoot 'src\DeviceWatch.Core.psm1'
        $pool = [RunspaceFactory]::CreateRunspacePool(6, 6); $pool.Open(); $jobs = @()
        foreach ($n in 1..6) { $ps = [PowerShell]::Create(); $ps.RunspacePool = $pool
            [void]$ps.AddScript('param($m,$p) $mod = Import-Module $m -PassThru -Force; & $mod { param($q) Get-DWLocalIdentityKey -Path $q } $p').AddArgument($corePath).AddArgument($p)
            $jobs += , @($ps, $ps.BeginInvoke()) }
        $keys = @(foreach ($j in $jobs) { $r = @($j[0].EndInvoke($j[1]))[-1]; $j[0].Dispose(); [pscustomobject]@{ K = [Convert]::ToBase64String($r.Key); P = $r.Persistent } })
        $pool.Dispose()
        $distinct = @($keys.K | Select-Object -Unique).Count; $nonPersistent = @($keys | Where-Object { -not $_.P }).Count
        @{ Pass = ($distinct -eq 1 -and $nonPersistent -eq 0); Detail = ('distinct keys={0}; non-persistent={1}' -f $distinct, $nonPersistent) }
    } finally { [IO.Directory]::Delete($dir, $true) }
} $hasIdentity

# ============================== Windows Update (synthetic session, real code path) ==============================
function New-CSession {
    param([string]$Mode, [hashtable]$State)
    $job = [pscustomobject]@{ Polls = 0; Aborts = 0; Cleaned = 0 }
    $job | Add-Member ScriptProperty IsCompleted { $this.Polls++; $false }
    $job | Add-Member ScriptMethod RequestAbort { $this.Aborts++ }
    $job | Add-Member ScriptMethod CleanUp { $this.Cleaned++ }
    $s = [pscustomobject]@{ CanAutomaticallyUpgradeService = $true; Online = $false; Job = $job; State = $State; Mode = $Mode }
    $s | Add-Member ScriptMethod BeginSearch { param($c, $cb, $x) if ($this.Mode -eq 'Deadline') { $this.State.DeadlineUtc = [datetime]::UtcNow.AddMilliseconds(500) }; $this.Job }
    $s | Add-Member ScriptMethod EndSearch { param($j) throw 'not reached' }
    $session = [pscustomobject]@{ ClientApplicationID = ''; Searcher = $s }
    $session | Add-Member ScriptMethod CreateUpdateSearcher { $this.Searcher }
    $session
}
Invoke-ClaudeCase 'C-W01' 'Regression' 'Per-search timeout branch (job never completes, 5 s) aborts within ~6 s' {
    $st = @{ CancelRequested = $false }; $sess = New-CSession 'Hang' $st; $f = { $sess }.GetNewClosure()
    $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Search-DeviceWatchUpdates -ProgressState $st -TimeoutSeconds 5 -SessionFactory $f; $sw.Stop()
    @{ Pass = (-not $r.Success -and -not $r.Cancelled -and $sess.Searcher.Job.Aborts -ge 1 -and $sw.Elapsed.TotalSeconds -lt 7.5); Detail = ('elapsed={0:N1}s aborts={1} cancelled={2}' -f $sw.Elapsed.TotalSeconds, $sess.Searcher.Job.Aborts, $r.Cancelled) }
} $hasFactory
Invoke-ClaudeCase 'C-W02' 'Design' 'Overall deadline during search is reported as a time-budget stop, not a user cancellation' {
    $st = @{ CancelRequested = $false; DeadlineUtc = [datetime]::UtcNow.AddMinutes(5) }; $sess = New-CSession 'Deadline' $st; $f = { $sess }.GetNewClosure()
    $r = Search-DeviceWatchUpdates -ProgressState $st -TimeoutSeconds 60 -SessionFactory $f
    $text = @($r.Notices) -join ' '
    @{ Pass = (-not $r.Success -and $text -notmatch 'cancelled' -and $text -match 'time|budget|deadline'); Detail = 'cancelled flag=' + $r.Cancelled + '; notice=' + $text }
} $hasFactory
# Isolation: earlier synthetic cases may leave unsettled fake searches parked process-wide (G09); start this case clean.
[AppDomain]::CurrentDomain.SetData('DeviceWatch.UnsettledSearches', $null)
Invoke-ClaudeCase 'C-W03' 'Regression' 'Factory failure produces a sanitised notice (no raw text, no path)' {
    $r = Search-DeviceWatchUpdates -ProgressState @{ CancelRequested = $false } -SessionFactory { throw 'CLAUDE-RAW-DETAIL C:\Users\claude-synthetic\x' }
    $t = @($r.Notices) -join ' '; @{ Pass = (-not $r.Success -and $t -match '0x[0-9A-F]{8}' -and $t -notmatch 'CLAUDE-RAW|claude-synthetic'); Detail = $t }
} $hasFactory

# ============================== preferences / routing / URL ==============================
Invoke-ClaudeCase 'C-P01' 'Regression' 'Read-only existing preferences: save fails cleanly and leaves no temp file' {
    $dir = New-CTempDir
    try { $p = Join-Path $dir 'preferences.json'; Write-DeviceWatchPreferences -Path $p -IgnoredIds @(('c' * 64)); (Get-Item -LiteralPath $p).IsReadOnly = $true
        $failed = $false; try { Write-DeviceWatchPreferences -Path $p -IgnoredIds @(('d' * 64)) } catch { $failed = $true }
        $tmp = @(Get-ChildItem -LiteralPath $dir -Filter '*.tmp').Count; (Get-Item -LiteralPath $p).IsReadOnly = $false
        @{ Pass = ($failed -and $tmp -eq 0 -and (Read-DeviceWatchPreferences -Path $p).IgnoredIds[0] -ceq ('c' * 64)); Detail = ('failed={0} tmp={1}' -f $failed, $tmp) } }
    finally { Get-ChildItem -LiteralPath $dir -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }; [IO.Directory]::Delete($dir, $true) }
}
Invoke-ClaudeCase 'C-R01' 'Regression' 'SSD model strings route to their manufacturer (F6)' {
    $bad = @(foreach ($pair in @(@('WD_BLACK SN850X 2000GB', 'Western Digital'), @('WDS100T3X0C-00SJG0', 'Western Digital'), @('Micron_2450_MTFDKBA512TFK', 'Crucial'), @('CT1000P3PSSD8', 'Crucial'))) {
        $i = New-CRow ($pair[0] + ' firmware') 'firmware'; $i.Provider = 'Storage manufacturer'
        $o = @(Add-DeviceWatchSupportLinks -Items @($i) -SystemModel 'Synthetic PC')[0]; if ($o.SourceName -ne $pair[1]) { $pair[0] } })
    @{ Pass = ($bad.Count -eq 0); Detail = 'unrouted=' + ($bad -join ',') }
}
Invoke-ClaudeCase 'C-R02' 'Regression' 'Non-storage device with a "CT<digit>" token is not routed to Crucial' {
    $i = New-CRow 'Synthetic Audio Card CT4830' 'driver'; $i.Provider = 'Synthetic audio maker'
    $o = @(Add-DeviceWatchSupportLinks -Items @($i) -SystemModel 'Synthetic PC')[0]
    @{ Pass = ($o.SourceName -ne 'Crucial'); Detail = 'source=' + $o.SourceName }
}
Invoke-ClaudeCase 'C-R03' 'Design' 'OEM SSD inside a branded PC also points to the PC maker (H5)' {
    $i = New-CRow 'PM9A1 NVMe Samsung 512GB firmware' 'firmware'; $i.Provider = 'Storage manufacturer'
    $o = @(Add-DeviceWatchSupportLinks -Items @($i) -SystemModel 'Dell Inc. Synthetic 7000')[0]
    @{ Pass = ($o.SourceName -eq 'Dell' -or [string]$o.MatchDetails -match 'Dell'); Detail = 'source=' + $o.SourceName }
}
$hasBoard = (Get-Command Add-DeviceWatchSupportLinks).Parameters.ContainsKey('BoardModel')
Invoke-ClaudeCase 'C-R04' 'Regression' 'System builder model naming the chipset (PCSpecialist Intel Z790) does not route BIOS to Intel' {
    $f = New-CRow 'System Firmware' 'firmware'; $f.Provider = 'Microsoft'
    $b = New-CRow 'System BIOS / UEFI' 'firmware'; $b.Provider = 'American Megatrends Inc.'
    $o = @(Add-DeviceWatchSupportLinks -Items @($f, $b) -SystemModel 'PCSpecialist Intel Z790 Workstation')
    @{ Pass = ($o[0].SourceName -ne 'Intel' -and $o[1].SourceName -ne 'Intel'); Detail = 'sources=' + $o[0].SourceName + '/' + $o[1].SourceName }
}
Invoke-ClaudeCase 'C-R05' 'Regression' 'BIOS routes to the motherboard maker when known' {
    $f = New-CRow 'System Firmware' 'firmware'; $f.Provider = 'Microsoft'
    $o = @(Add-DeviceWatchSupportLinks -Items @($f) -SystemModel 'PCSpecialist Intel Z790 Workstation' -BoardModel 'ASUSTeK COMPUTER INC. Synthetic Z790 Board')
    @{ Pass = ($o[0].SourceName -eq 'ASUS'); Detail = 'source=' + $o[0].SourceName }
} $hasBoard
Invoke-ClaudeCase 'C-R06' 'Regression' 'Intel-built system (text starts with Intel) still routes to Intel' {
    $f = New-CRow 'System Firmware' 'firmware'; $f.Provider = 'Microsoft'
    $o = @(Add-DeviceWatchSupportLinks -Items @($f) -SystemModel 'Intel(R) Client Systems Synthetic NUC')
    @{ Pass = ($o[0].SourceName -eq 'Intel'); Detail = 'source=' + $o[0].SourceName }
}
Invoke-ClaudeCase 'C-U01' 'Regression' 'Allow-list rejects homograph, credential, port, query, fragment and lookalike hosts' {
    $bad = @(('https://g' + [char]0x0456 + 'thub.com/x'), 'https://github.com.evil.example/x', 'https://evil.example/github.com', 'https://a@github.com/x', 'https://github.com:8443/x', 'https://github.com/x?id=1', 'https://github.com/x#f', 'http://github.com/x', 'ms-settings:windowsupdate-history', 'file:///C:/x.exe', 'https://github.com\@evil.example/', ' https://github.com/x')
    $allowed = @($bad | Where-Object { Test-DeviceWatchActionTarget $_ })
    @{ Pass = ($allowed.Count -eq 0); Detail = 'wrongly allowed=' + ($allowed -join ' | ') }
}

# ============================== Microsoft Update Catalog (synthetic pages, real parser) ==============================
$provModule = Get-Module DeviceWatch.Providers | Select-Object -First 1
$hasCatalog = [bool](Get-Command Find-DeviceWatchCatalogDriver -ErrorAction SilentlyContinue)
& $provModule { $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' } }
function New-CSearchHtml { param([object[]]$Rows)
    $body = @(foreach ($r in $Rows) { '<tr id="{0}_R0" style="border-width:0px;"> <td class="a" id="{0}_C0_R0"> </td><td class="a" id="{0}_C1_R0"> <a onclick=''goToDetails("{0}");''> {1} </a> </td><td class="a" id="{0}_C2_R0"> {2} </td><td class="a" id="{0}_C3_R0"> {3} </td><td class="a " id="{0}_C4_R0"> {4} </td><td class="a" id="{0}_C5_R0"> {5} </td><td class="a" id="{0}_C6_R0"> <span>1 MB</span> </td></tr>' -f $r.Id, $r.Title, $r.Products, $r.Class, $r.Date, $r.Version }) -join ''
    '<html><span id="ctl00_catalogBody_searchDuration">1 - 25</span><table>' + $body + '</table></html>' }
function New-CDetailHtml { param([string[]]$Ids, [string]$Models = 'Synthetic adapter', [string]$Arch = '', [string]$Products = '')
    $extra = ''; if ($Arch) { $extra += '<div id="archDiv"><span class="x">Architecture:</span> ' + $Arch + ' </div>' }; if ($Products) { $extra += '<div id="productsDiv"><span>Supported products:</span> ' + $Products + ' </div>' }
    $extra + '<span id="ScopedViewHandler_driverModel">' + $Models + '</span><span id="ScopedViewHandler_labelSupportedHWIDs" class="boxTitleDetails">Supported Hardware IDs</span> <div class="tabDriverPackageContentBox" id="driverhwIDs" TABINDEX="1">' + ((@($Ids) | ForEach-Object { '<div style="padding-bottom: 0.3em;"> ' + $_.ToLowerInvariant().Replace('&', '&amp;') + ' </div>' }) -join '') + '</div></div><span class="boxTitleDetails">Other</span>' }
function New-CRowSpec { param([string]$Id, [string]$Version, [string]$Products = 'Windows 11 Client, version 22H2 and later, Servicing Drivers', [string]$Class = 'Drivers (Networking)')
    [pscustomobject]@{ Id = $Id; Title = ('Synthetic Driver Update (' + $Version + ')'); Products = $Products; Class = $Class; Date = '4/12/2026'; Version = $Version } }
function Invoke-CCatalog { param([hashtable]$Pages, [string[]]$Hw, [string[]]$Compat = @(), [string]$Installed = '1.0.0.0')
    & $provModule { param($pages, $hw, $compat, $inst)
        $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'synthetic: no page for request' }.GetNewClosure()
        try { Find-DeviceWatchCatalogDriver -HardwareIds $hw -CompatibleIds $compat -InstalledVersion $inst } finally { $script:DWCatalogFetcher = $null }
    } $Pages $Hw $Compat $Installed }
$gU1 = '11111111-1111-4111-8111-111111111111'; $gU2 = '22222222-2222-4222-8222-222222222222'; $gU3 = '33333333-3333-4333-8333-333333333333'
$devHw = @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086&REV_01', 'PCI\VEN_8086&DEV_7A70&SUBSYS_00018086', 'PCI\VEN_8086&DEV_7A70&CC_028000')
Invoke-ClaudeCase 'C-C01' 'Regression' 'Catalog: newer driver verified against the exact hardware ID is reported as Newer' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086')) }
    $r = Invoke-CCatalog $pages $devHw @() '23.1.0.0'
    @{ Pass = ($r.Status -eq 'Newer' -and $r.Version -eq '24.40.0.4' -and $r.Url -like '*updateid=' + $gU1); Detail = 'status=' + $r.Status + ' v=' + $r.Version }
} $hasCatalog
Invoke-ClaudeCase 'C-C02' 'Regression' 'Catalog: highest version that does NOT list the device is skipped; next verified one is used' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '30.0.0.1'), (New-CRowSpec $gU2 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_4DF0&SUBSYS_02308086')); "updateid=$gU2" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086')) }
    $r = Invoke-CCatalog $pages $devHw @() '23.1.0.0'
    @{ Pass = ($r.Status -eq 'Newer' -and $r.Version -eq '24.40.0.4'); Detail = 'status=' + $r.Status + ' v=' + $r.Version }
} $hasCatalog
Invoke-ClaudeCase 'C-C03' 'Regression' 'Catalog: look-alike hardware IDs (prefix/other subsys) are not accepted as verification' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_0094808', 'PCI\VEN_8086&DEV_7A70&SUBSYS_00018086&REV_12', 'PCI\VEN_8086&DEV_7A7')) }
    $r = Invoke-CCatalog $pages $devHw
    @{ Pass = ($r.Status -eq 'Unverified'); Detail = 'status=' + $r.Status }
} $hasCatalog
Invoke-ClaudeCase 'C-C04' 'Regression' 'Catalog: driver listing only a compatible ID is not an update for this device' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\CC_0280')) }
    $r = Invoke-CCatalog $pages $devHw @('PCI\CC_0280') '1.0.0.0'
    @{ Pass = ($r.Status -eq 'CompatibleOnly'); Detail = 'status=' + $r.Status }
} $hasCatalog
Invoke-ClaudeCase 'C-C05' 'Regression' 'Catalog: equal version = Current; installed newer = InstalledNewer; unparseable installed = Unknown' {
    # 0.5.0 (R1): "Current" requires the package to state this architecture; the fixture now supplies it.
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64') }
    $a = Invoke-CCatalog $pages $devHw @() '24.40.0.4'; $b = Invoke-CCatalog $pages $devHw @() '25.0.0.0'; $c = Invoke-CCatalog $pages $devHw @() 'Not exposed'
    @{ Pass = ($a.Status -eq 'Current' -and $b.Status -eq 'InstalledNewer' -and $c.Status -eq 'Unknown'); Detail = $a.Status + '/' + $b.Status + '/' + $c.Status }
} $hasCatalog
Invoke-ClaudeCase 'C-C06' 'Regression' 'Catalog: server-only, non-driver and non-numeric-version rows are ignored' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '30.0.0.1' 'Windows Server 2022, Servicing Drivers'), (New-CRowSpec $gU2 '31.0.0.1' 'Windows 11 Client' 'Security Updates'), (New-CRowSpec $gU3 'v31-beta'))) }
    $r = Invoke-CCatalog $pages $devHw
    @{ Pass = ($r.Status -eq 'NotFound'); Detail = 'status=' + $r.Status }
} $hasCatalog
Invoke-ClaudeCase 'C-C11' 'Regression' 'Round 12: a catalog pause is not "no driver" - the check device is asked fresh, the device asked again; a failed check is not reused for other devices after a minute' {
    $empty = '<html><span id="ctl00_catalogBody_searchDuration"></span><table></table></html>'
    $full = New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))
    $out = & $provModule { param($empty, $full, $gU1, $hw)
        $calls = @{ dev = 0; canary = 0 }
        $script:DWCatalogFetcher = { param($u)
            if ($u -match 'DEV_2723') { $calls.canary++; return $full }
            if ($u -match 'updateid=') { return '<span id="ScopedViewHandler_driverModel">x</span><div id="driverhwIDs"><div> pci\ven_9999&amp;dev_0001 </div></div>' }
            $calls.dev++; if ($calls.dev -le 3) { return $empty } else { return $full } }.GetNewClosure()
        try { $r1 = Find-DeviceWatchCatalogDriver -HardwareIds $hw -InstalledVersion '24.40.0.4' } finally { $script:DWCatalogFetcher = $null }
        $calls2 = @{ canary = 0 }; $cache = @{}
        $script:DWCatalogFetcher = { param($u) if ($u -match 'DEV_2723') { $calls2.canary++ }; return $empty }.GetNewClosure()
        try { $a = Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_9999&DEV_0001') -Cache $cache; $b = Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_9999&DEV_0002') -Cache $cache } finally { $script:DWCatalogFetcher = $null }
        [pscustomobject]@{ R1 = $r1.Status; Dev = $calls.dev; Canary = $calls.canary; A = $a.Status; B = $b.Status; AU = [bool]$a.Unavailable; Canary2 = $calls2.canary }
    } $empty $full $gU1 $devHw
    @{ Pass = ($out.R1 -ne 'Error' -and $out.R1 -ne 'NotFound' -and $out.Dev -ge 4 -and $out.Canary -eq 1 -and $out.A -eq 'Error' -and $out.AU -and $out.B -eq 'Error' -and $out.Canary2 -eq 3); Detail = ('first=' + $out.R1 + ' deviceAsks=' + $out.Dev + ' canary=' + $out.Canary + ' | paused: ' + $out.A + '/' + $out.B + ' canaryAsks=' + $out.Canary2) }
} $hasCatalog
Invoke-ClaudeCase 'C-C12' 'Regression' 'Round 13: catalog pauses are bounded - 5 s then 20 s, at most 30 s per catalog stage, never past the deadline' {
    $empty = '<html><span id="ctl00_catalogBody_searchDuration"></span><table></table></html>'
    $out = & $provModule { param($empty)
        $slept = New-Object 'System.Collections.Generic.List[int]'; $cache = @{}
        $script:DWCatalogFetcher = { param($u) return $empty }.GetNewClosure(); $script:DWCatalogSleep = { param($s) $slept.Add([int]$s) }.GetNewClosure()
        try { $st = @(foreach ($i in 1..5) { (Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_9999&DEV_000' + $i) -Cache $cache).Status })
              $late = Find-DeviceWatchCatalogDriver -HardwareIds @('PCI\VEN_9999&DEV_00AA') -Deadline ([datetime]::UtcNow.AddSeconds(3)) -Cache @{} }
        finally { $script:DWCatalogFetcher = $null; $script:DWCatalogSleep = $null }
        [pscustomobject]@{ Slept = @($slept.ToArray()); Status = $st; Late = $late.Status } } $empty
    $total = ($out.Slept | Measure-Object -Sum).Sum
    @{ Pass = ($out.Slept.Count -ge 2 -and $out.Slept[0] -eq 5 -and $out.Slept[1] -eq 20 -and $total -le 30 -and @($out.Status | Where-Object { $_ -ne 'Error' }).Count -eq 0 -and $out.Late -in @('Error', 'Stopped')); Detail = ('pauses=' + ($out.Slept -join ',') + ' total=' + $total + ' statuses=' + ($out.Status -join ',') + ' short-deadline=' + $out.Late) }
} $hasCatalog
Invoke-ClaudeCase 'C-C07' 'Regression' 'Catalog: network failure is reported as Error, never as a version claim' {
    $r = Invoke-CCatalog @{} $devHw
    @{ Pass = ($r.Status -eq 'Error' -and -not ($r.PSObject.Properties['Version'])); Detail = 'status=' + $r.Status }
} $hasCatalog
Invoke-ClaudeCase 'C-C08' 'Regression' 'Catalog scan: catalog-only find is a Possible update (Review); inbox rows skipped; WU offer keeps WU action; link passes allow-list' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086')) }
    $wifi = New-CRow 'Synthetic Wi-Fi' 'driver' $devHw; $wifi.Provider = 'Intel'; $wifi.InstalledVersion = '23.1.0.0'
    $offer = New-CRow 'Synthetic Wi-Fi offered' 'driver' $devHw; $offer.Provider = 'Intel'; $offer.InstalledVersion = '23.1.0.0'; $offer.Status = 'Available'; $offer.ActionTarget = 'ms-settings:windowsupdate'
    $inbox = New-CRow 'Synthetic inbox device' 'driver' @('PCI\VEN_1234&DEV_0001'); $inbox.Provider = 'Microsoft'
    $out = & $provModule { param($pages, $items)
        $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'synthetic: unexpected request ' + $u }.GetNewClosure()
        try { Update-DeviceWatchCatalogDrivers -Items $items -BudgetSeconds 30 } finally { $script:DWCatalogFetcher = $null } } $pages @($wifi, $offer, $inbox)
    $ok = ($wifi.Status -eq 'Review' -and $wifi.StatusLabel -like 'Possible update*' -and $wifi.AvailableVersion -eq '24.40.0.4' -and (Test-DeviceWatchActionTarget $wifi.ActionTarget) -and $offer.ActionTarget -eq 'ms-settings:windowsupdate' -and $offer.AvailableVersion -eq '24.40.0.4' -and $inbox.Status -eq 'Review' -and $out.Stats.Errors -eq 0)
    @{ Pass = $ok; Detail = ('wifi={0}/{1} target-ok={2} offer-target={3} inbox={4} errors={5}' -f $wifi.Status, $wifi.AvailableVersion, (Test-DeviceWatchActionTarget $wifi.ActionTarget), $offer.ActionTarget, $inbox.Status, $out.Stats.Errors) }
} $hasCatalog
Invoke-ClaudeCase 'C-U02' 'Regression' 'Allow-list: only the exact catalog detail URL form is accepted' {
    $good = 'https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + $gU1
    $bad = @(($good + '&x=1'), ('https://www.catalog.update.microsoft.com/Search.aspx?q=PCI'), ($good.ToUpperInvariant()), ('http://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + $gU1), ('https://www.catalog.update.microsoft.com.evil.example/ScopedViewInline.aspx?updateid=' + $gU1))
    $wrong = @($bad | Where-Object { Test-DeviceWatchActionTarget $_ })
    $ok = (Test-DeviceWatchActionTarget $good) -or -not $hasCatalog
    @{ Pass = ($ok -and $wrong.Count -eq 0); Detail = 'good=' + (Test-DeviceWatchActionTarget $good) + ' wrongly allowed=' + ($wrong -join ' | ') }
}

# ============================== Samsung SSD firmware, categories and PC specs ==============================
$hasSamsung = [bool](Get-Command Update-DeviceWatchSamsungFirmware -ErrorAction SilentlyContinue)
function Invoke-CSamsung { param([string]$Html, [object[]]$Rows)
    & $provModule { param($html, $rows) $script:DWCatalogFetcher = { param($u) if ($u -like '*semiconductor.samsung.com*') { return $html }; throw 'unexpected ' + $u }.GetNewClosure()
        try { Update-DeviceWatchSamsungFirmware -Items $rows } finally { $script:DWCatalogFetcher = $null } } $Html $Rows }
$samsungHtml = '<a href="https://download.semiconductor.samsung.com/resources/software-resources/Samsung_SSD_990_PRO_8B2QJXD7.iso">ISO</a> <a href="/resources/software-resources/Samsung_SSD_990_EVO_PLUS_2B2QKXG7.iso">ISO</a> <a href="/x/Samsung_SSD_960_PRO_2B6QCXP7.iso">ISO</a> <a href="/x/Samsung_SSD_870_EVO_SVT04B6Q.iso">Win</a> <a href="/x/Samsung_SSD_870_EVO_SVT05B6Q_Mac.iso">Mac</a>'
function New-CDisk { param([string]$Model, [string]$Fw) $r = New-CRow ($Model + ' firmware') 'firmware'; $r.Provider = 'Storage manufacturer'; $r.Method = 'Windows disk firmware inventory'; $r.InstalledVersion = $Fw; $r }
# 0.5.0 (R4, GPT): a revision Windows shortened can no longer establish a confirmed update; the third
# expectation changed from Available to a Possible update (Review). The other two are unchanged.
Invoke-ClaudeCase 'C-S01' 'Regression' 'Samsung: installed = listed is Current; older revision is Newer; shortened older revision is only a Possible update' {
    $a = New-CDisk 'Samsung SSD 990 PRO 2TB' '8B2QJXD7'; $b = New-CDisk 'Samsung SSD 990 PRO with Heatsink 4TB' '4B2QJXD7'; $c = New-CDisk 'Samsung SSD 960 PRO 512GB' '1B6Q'
    [void](Invoke-CSamsung $samsungHtml @($a, $b, $c))
    @{ Pass = ($a.Status -eq 'Current' -and $b.Status -eq 'Available' -and $b.AvailableVersion -eq '8B2QJXD7' -and $c.Status -eq 'Review' -and $c.Evidence -eq 'Possible' -and $c.AvailableVersion -eq '2B6QCXP7'); Detail = $a.Status + '/' + $b.Status + '/' + $c.Status + ' ' + $c.Evidence }
} $hasSamsung
Invoke-ClaudeCase 'C-S02' 'Regression' 'Samsung: 990 EVO is not matched to 990 EVO Plus; Mac image ignored; unlisted model stays unclaimed' {
    $evo = New-CDisk 'Samsung SSD 990 EVO 1TB' '0B2QKXJ7'; $plus = New-CDisk 'Samsung SSD 990 EVO Plus 2TB' '2B2QKXG7'; $sata = New-CDisk 'Samsung SSD 870 EVO 1TB' 'SVT04B6Q'; $oem = New-CDisk 'PM9A1 NVMe Samsung 512GB' '3L1QGXA7'
    [void](Invoke-CSamsung $samsungHtml @($evo, $plus, $sata, $oem))
    @{ Pass = ($evo.Status -eq 'Review' -and $evo.AvailableVersion -eq 'Not verified' -and $plus.Status -eq 'Current' -and $sata.Status -eq 'Current' -and $oem.Status -ne 'Current' -and $oem.Status -ne 'Available'); Detail = $evo.Status + '/' + $plus.Status + '/' + $sata.Status + '/' + $oem.Status }
} $hasSamsung
Invoke-ClaudeCase 'C-S03' 'Regression' 'Samsung: unreadable page gives a notice and no version claims' {
    $a = New-CDisk 'Samsung SSD 990 PRO 2TB' '4B2QJXD7'
    $r = & $provModule { param($rows) $script:DWCatalogFetcher = { param($u) throw 'offline' }; try { Update-DeviceWatchSamsungFirmware -Items $rows } finally { $script:DWCatalogFetcher = $null } } @($a)
    @{ Pass = ($a.Status -eq 'Review' -and @($r.Notices).Count -eq 1); Detail = 'status=' + $a.Status + ' notices=' + @($r.Notices).Count }
} $hasSamsung
Invoke-ClaudeCase 'C-K01' 'Regression' 'Inventory assigns plain categories and collects PC specs without serials or names' {
    $ents = @([pscustomobject]@{ DeviceID = 'PCI\VEN_10DE&DEV_2684\CLAUDE-GPU'; Name = 'Synthetic GPU'; Manufacturer = 'v'; PNPClass = 'Display'; HardwareID = @('PCI\VEN_10DE&DEV_2684'); CompatibleID = $null; ConfigManagerErrorCode = 0 },
              [pscustomobject]@{ DeviceID = 'PCI\VEN_8086&DEV_7A70\CLAUDE-NIC'; Name = 'Synthetic Wi-Fi'; Manufacturer = 'v'; PNPClass = 'Net'; HardwareID = @('PCI\VEN_8086&DEV_7A70'); CompatibleID = $null; ConfigManagerErrorCode = 0 })
    $inv = Invoke-CMockInventory $ents @() $claudeKey
    $gpu = @($inv.Items | Where-Object Name -eq 'Synthetic GPU')[0]; $nic = @($inv.Items | Where-Object Name -eq 'Synthetic Wi-Fi')[0]; $bios = @($inv.Items | Where-Object Name -eq 'System BIOS / UEFI')[0]
    $specText = (@($inv.Specs) | ForEach-Object { $_.Label + '=' + $_.Value }) -join '; '
    @{ Pass = ($gpu.Category -eq 'Graphics' -and $nic.Category -eq 'Network' -and $bios.Category -eq 'System firmware (BIOS/UEFI)' -and $specText -match 'Computer=' -and $specText -notmatch 'CLAUDE-'); Detail = $gpu.Category + '/' + $nic.Category + '/' + $bios.Category + ' | ' + $specText }
} $hasSamsung
Invoke-ClaudeCase 'C-K02' 'Regression' 'Category survives the Windows Update merge (offer rows and matched rows)' {
    $row = New-CRow 'Synthetic GPU' 'driver' @('PCI\VEN_10DE&DEV_2684'); $row | Add-Member NoteProperty Category 'Graphics' -Force
    $out = @(Invoke-CMerge @($row) @((New-COffer 'GPU drv' 'Display' @('PCI\VEN_10DE&DEV_2684')), (New-COffer 'Wi-Fi drv' 'Net' @('PCI\VEN_8086&DEV_9999'))))
    @{ Pass = ($out[0].Category -eq 'Graphics' -and $out[1].Category -eq 'Network'); Detail = $out[0].Category + '/' + $out[1].Category }
} $hasSamsung

# ============================== ASUS BIOS and BIOS/UEFI row merge ==============================
$hasAsus = [bool](Get-Command Update-DeviceWatchAsusBios -ErrorAction SilentlyContinue)
$asusJson = '{"Result":{"Count":2,"Obj":[{"Name":"Driver","Files":[{"Version":"9999","ReleaseDate":"2026/11/20","Description":"not bios"}]},{"Name":"BIOS","Count":3,"Files":[{"Id":"1@64@Synthetic-Z790-Board-ASUS-3301.zip","Version":"3301","IsRelease":"1","ReleaseDate":"2026/11/04","Description":"1.Improved stability.<br/>Updates Intel ME."},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3202.zip","Version":"3202","IsRelease":"1","ReleaseDate":"2026/06/01","Description":"older"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3400b.zip","Version":"Beta 3400b","ReleaseDate":"2026/11/25","Description":"beta"}]}]}}'
function Invoke-CAsus { param([string]$Json, [object[]]$Rows, [string]$Maker = 'ASUSTeK COMPUTER INC.', [string]$Product = 'Synthetic Z790 Board')
    & $provModule { param($json, $rows, $maker, $product) $script:DWCatalogFetcher = { param($u) if ($u -like 'https://www.asus.com/support/api/product.asmx/GetPDBIOS?*') { return $json }; throw 'unexpected ' + $u }.GetNewClosure()
        try { Update-DeviceWatchAsusBios -Items $rows -BoardMaker $maker -BoardProduct $product } finally { $script:DWCatalogFetcher = $null } } $Json $Rows $Maker $Product }
function New-CBios { param([string]$v) $b = New-CRow 'System BIOS / UEFI' 'firmware'; $b.Provider = 'American Megatrends Inc.'; $b.InstalledVersion = $v; $b }
Invoke-ClaudeCase 'C-A01' 'Regression' 'ASUS BIOS: older installed -> Available with latest numeric release; non-BIOS and non-numeric (beta) entries ignored' {
    $b = New-CBios '3202'; [void](Invoke-CAsus $asusJson @($b))
    @{ Pass = ($b.Status -eq 'Available' -and $b.AvailableVersion -eq '3301' -and $b.StatusLabel -match '2026/11/04' -and $b.ReleaseNotes -match 'Intel ME'); Detail = $b.Status + ' ' + $b.AvailableVersion + ' | ' + $b.StatusLabel }
} $hasAsus
Invoke-ClaudeCase 'C-A02' 'Regression' 'ASUS BIOS: latest installed -> Current; non-ASUS board -> no request, no claim' {
    $b = New-CBios '3301'; [void](Invoke-CAsus $asusJson @($b))
    $m = New-CBios '1.20'; [void](Invoke-CAsus $asusJson @($m) 'Micro-Star International Co., Ltd.' 'Synthetic MSI board')
    @{ Pass = ($b.Status -eq 'Current' -and $m.Status -eq 'Review' -and $m.AvailableVersion -eq 'Not verified'); Detail = $b.Status + '/' + $m.Status }
} $hasAsus
Invoke-ClaudeCase 'C-A03' 'Regression' 'ASUS BIOS: service failure gives a notice and no claim' {
    $b = New-CBios '3202'
    $r = & $provModule { param($rows) $script:DWCatalogFetcher = { param($u) throw 'offline' }; try { Update-DeviceWatchAsusBios -Items $rows -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'Synthetic' } finally { $script:DWCatalogFetcher = $null } } @($b)
    @{ Pass = ($b.Status -eq 'Review' -and @($r.Notices).Count -eq 1); Detail = $b.Status }
} $hasAsus
Invoke-ClaudeCase 'C-K03' 'Regression' 'SMBIOS BIOS row and UEFI System Firmware resource are merged into one row (F3)' {
    $e = [pscustomobject]@{ DeviceID = 'UEFI\RES_{0C1A0000-0000-4000-8000-0000000000C1}\0'; Name = 'System Firmware'; Manufacturer = 'Microsoft'; PNPClass = 'Firmware'; HardwareID = @('UEFI\RES_{0C1A0000-0000-4000-8000-0000000000C1}&REV_3202'); CompatibleID = @('UEFI\RES_{0C1A0000-0000-4000-8000-0000000000C1}'); ConfigManagerErrorCode = 0 }
    $inv = Invoke-CMockInventory @($e) @() $claudeKey
    $sys = @($inv.Items | Where-Object { $_.Name -match '^System (BIOS|Firmware)' })
    @{ Pass = ($sys.Count -eq 1 -and @($sys[0].PrivateHardwareIds) -contains 'UEFI\RES_{0C1A0000-0000-4000-8000-0000000000C1}&REV_3202'); Detail = 'system firmware rows=' + $sys.Count }
} $hasAsus

# ============================== GPT Round 3 findings G04-G09 ==============================
$hasG = [bool](Get-Command Find-DeviceWatchCatalogDriver -ErrorAction SilentlyContinue) -and [bool](& $provModule { Get-Command Get-DWCatalogSearch -ErrorAction SilentlyContinue })
Invoke-ClaudeCase 'C-G04' 'Regression' 'G04: same hardware ID but wrong architecture or too-new Windows build is not applicable; next applicable package is used' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '40.0.0.1'), (New-CRowSpec $gU2 '35.0.0.1'), (New-CRowSpec $gU3 '24.40.0.4')))
        "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'ARM64' -Products 'Windows 11 Client, version 24H2 and later, Servicing Drivers')
        "updateid=$gU2" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64' -Products 'Windows 11 Client, version 25H2 and later, Servicing Drivers')
        "updateid=$gU3" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64' -Products 'Windows 10, version 1903 and later, Servicing Drivers') }
    $r = Invoke-CCatalog $pages $devHw @() '23.1.0.0'
    @{ Pass = ($r.Status -eq 'Newer' -and $r.Version -eq '24.40.0.4' -and $r.ArchConfirmed -and $r.OsConfirmed -and $r.NotApplicable -eq 2); Detail = $r.Status + ' ' + $r.Version + ' na=' + $r.NotApplicable }
} $hasG
function New-CPagedHtml { param([object[]]$Rows, [int]$Page, [int]$Pages, [int]$Total)
    (New-CSearchHtml $Rows).Replace('1 - 25</span>', ('x - y of ' + $Total + ' (page ' + $Page + ' of ' + $Pages + ')</span><input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="VS' + $Page + '" /><input type="hidden" name="__EVENTVALIDATION" value="EV' + $Page + '" />')) }
function Invoke-CPaged { param([hashtable]$ByPage, [string]$Installed, [hashtable]$Details)
    & $provModule { param($byPage, $details, $hw, $inst)
        $script:DWCatalogFetcher = { param($u)
            if ($u -like '*Search.aspx*') { $pm = [regex]::Match($u, '&p=(\d+)$'); $n = if ($pm.Success) { [int]$pm.Groups[1].Value + 1 } else { 1 }; if ($byPage.ContainsKey($n)) { return $byPage[$n] }; throw 'no page' }
            foreach ($k in $details.Keys) { if ($u.Contains($k)) { return $details[$k] } }; throw 'unexpected ' + $u }.GetNewClosure()
        try { Find-DeviceWatchCatalogDriver -HardwareIds $hw -InstalledVersion $inst } finally { $script:DWCatalogFetcher = $null } } $ByPage $Details $devHw $Installed }
$gU4 = '44444444-4444-4444-8444-444444444444'
$ok1 = New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64' -Products 'Windows 10, version 1809 and later'
Invoke-ClaudeCase 'C-G05a' 'Regression' 'G05: every result page is read; a newer verified driver on page 2 is found' {
    # 0.5.0 (R2): completeness is checked against the announced count, so the fixture announces the 2 rows it has.
    $byPage = @{ 1 = (New-CPagedHtml @((New-CRowSpec $gU1 '24.40.0.4')) 1 2 2); 2 = (New-CPagedHtml @((New-CRowSpec $gU4 '26.0.0.9')) 2 2 2) }
    $r = Invoke-CPaged $byPage '24.40.0.4' @{ "updateid=$gU1" = $ok1; "updateid=$gU4" = $ok1 }
    @{ Pass = ($r.Status -eq 'Newer' -and $r.Version -eq '26.0.0.9' -and $r.Complete); Detail = $r.Status + ' ' + $r.Version + ' complete=' + $r.Complete }
} $hasG
Invoke-ClaudeCase 'C-G05b' 'Regression' 'G05: if not every page can be read, matching the newest seen version is Incomplete, never Current' {
    $byPage = @{ 1 = (New-CPagedHtml @((New-CRowSpec $gU1 '24.40.0.4')) 1 3 60); 2 = (New-CPagedHtml @((New-CRowSpec $gU4 '20.0.0.1')) 2 3 60) }
    $r = Invoke-CPaged $byPage '24.40.0.4' @{ "updateid=$gU1" = $ok1; "updateid=$gU4" = $ok1 }
    @{ Pass = ($r.Status -eq 'Incomplete' -and -not $r.Complete); Detail = $r.Status + ' complete=' + $r.Complete }
} $hasG
Invoke-ClaudeCase 'C-G06' 'Regression' 'G06: ASUS numeric beta (IsRelease=0 or "beta" text) and files for another board are ignored' {
    $j = '{"Result":{"Obj":[{"Name":"BIOS","Files":[{"Id":"1@64@Synthetic-Z790-Board-ASUS-3401.zip","Version":"3401","IsRelease":"0","ReleaseDate":"2026/11/20","Description":"x"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3350.zip","Version":"3350","IsRelease":"1","ReleaseDate":"2026/11/18","Description":"Beta version for testing"},{"Id":"1@64@Other-B760-Board-ASUS-3500.zip","Version":"3500","IsRelease":"1","ReleaseDate":"2026/11/19","Description":"x"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3301.zip","Version":"3301","IsRelease":"1","ReleaseDate":"2026/11/04","Description":"release"}]}]}}'
    $b = New-CBios '3202'; [void](Invoke-CAsus $j @($b))
    $c = New-CBios '3202'; [void](Invoke-CAsus '{"Result":{"Obj":[{"Name":"BIOS","Files":[{"Id":"1@64@Other-B760-Board-ASUS-3500.zip","Version":"3500","IsRelease":"1","ReleaseDate":"2026/11/19","Description":"x"}]}]}}' @($c))
    @{ Pass = ($b.Status -eq 'Available' -and $b.AvailableVersion -eq '3301' -and $c.Status -eq 'Review' -and $c.AvailableVersion -eq 'Not verified'); Detail = $b.Status + ' ' + $b.AvailableVersion + ' / other-board=' + $c.Status + ' ' + $c.AvailableVersion }
} $hasG
Invoke-ClaudeCase 'C-G07' 'Regression' 'G07: shortened Samsung revision matching the listed prefix is Probably current (Review), not Current' {
    $a = New-CDisk 'Samsung SSD 990 PRO 2TB' '8B2Q'; [void](Invoke-CSamsung $samsungHtml @($a))
    @{ Pass = ($a.Status -eq 'Review' -and $a.StatusLabel -like 'Probably current*'); Detail = $a.Status + ' | ' + $a.StatusLabel }
} $hasG
Invoke-ClaudeCase 'C-G08' 'Regression' 'G08: full firmware from the storage API is used only when model or capacity corroborates the disk number' {
    $d = @([pscustomobject]@{ Model = 'Synthetic SSD 2TB'; FirmwareRevision = '4B2Q'; Manufacturer = 'x'; PNPDeviceID = 'SCSI\DISK&VEN_S\CLAUDE-8'; Index = 0; Size = 2000396321280 })
    $same = Invoke-CMockInventory @() $d $claudeKey @() @([pscustomobject]@{ DeviceId = '0'; FirmwareVersion = '4B2QJXD7'; FriendlyName = 'Synthetic SSD 2TB'; Size = 2000398934016 })
    $other = Invoke-CMockInventory @() $d $claudeKey @() @([pscustomobject]@{ DeviceId = '0'; FirmwareVersion = '4B2QZZZ9'; FriendlyName = 'Different USB stick'; Size = 32000000000 })
    $v1 = (@($same.Items | Where-Object { $_.Kind -eq 'firmware' -and $_.Name -like 'Synthetic SSD*' }) | Select-Object -First 1 -ExpandProperty InstalledVersion)
    $v2 = (@($other.Items | Where-Object { $_.Kind -eq 'firmware' -and $_.Name -like 'Synthetic SSD*' }) | Select-Object -First 1 -ExpandProperty InstalledVersion)
    @{ Pass = ($v1 -eq '4B2QJXD7' -and $v2 -eq '4B2Q'); Detail = 'corroborated=' + $v1 + ' uncorroborated=' + $v2 + ' rows=' + ((@($same.Items) | ForEach-Object { $_.Name }) -join ';') + ' notices=' + (@($same.Notices) -join ';') }
} $hasG
Invoke-ClaudeCase 'C-G09' 'Regression' 'G09: settled parked searches are released; two unsettled ones block new searches with a restart notice' {
    $slot = 'DeviceWatch.UnsettledSearches'; $saved = [AppDomain]::CurrentDomain.GetData($slot)
    try {
        $list = New-Object System.Collections.ArrayList
        [void]$list.Add(@([pscustomobject]@{ IsCompleted = $true }, $null, $null, $null, $null, $true))
        [void]$list.Add(@([pscustomobject]@{ IsCompleted = $false }, $null, $null, $null, $null, $true))
        [AppDomain]::CurrentDomain.SetData($slot, $list)
        $script:cFactory = 0
        $r1 = Search-DeviceWatchUpdates -TimeoutSeconds 5 -SessionFactory { $script:cFactory++; throw 'synthetic session' }
        $afterSweep = $list.Count; $calls1 = $script:cFactory
        [void]$list.Add(@([pscustomobject]@{ IsCompleted = $false }, $null, $null, $null, $null, $true))
        [void]$list.Add(@([pscustomobject]@{ IsCompleted = $false }, $null, $null, $null, $null, $false))   # a real (non-synthetic) entry must not count here
        $r2 = Search-DeviceWatchUpdates -TimeoutSeconds 5 -SessionFactory { $script:cFactory++; throw 'synthetic session' }
        $blocked = ($script:cFactory -eq $calls1 -and @($r2.Notices) -match 'Restart DeviceWatch')
        @{ Pass = ($afterSweep -eq 1 -and $calls1 -eq 1 -and $blocked -and -not $r2.Success); Detail = 'afterSweep=' + $afterSweep + ' factoryCalls=' + $script:cFactory + ' blocked=' + [bool]$blocked }
    } finally { [AppDomain]::CurrentDomain.SetData($slot, $saved) }
} $hasG
& $provModule { $script:DWHostPlatform = $null }

# ============================== 0.5.0: residual fixes R1-R6 ==============================
$has05 = [bool](Get-Command Set-DeviceWatchEvidence -ErrorAction SilentlyContinue)
Invoke-ClaudeCase 'C-R01' 'Regression' 'R1: equal version but architecture not stated -> never Current (CurrentUnconfirmed; row Review, evidence Unavailable)' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086')) }
    $r = Invoke-CCatalog $pages $devHw @() '24.40.0.4'
    $row = New-CRow 'Synthetic NIC R1' 'driver' $devHw; $row.Provider = 'Intel'; $row.InstalledVersion = '24.40.0.4'
    [void](& $provModule { param($pages, $items) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }; $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'x' }.GetNewClosure()
        try { Update-DeviceWatchCatalogDrivers -Items $items -BudgetSeconds 30 } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $pages @($row))
    @{ Pass = ($r.Status -eq 'CurrentUnconfirmed' -and $row.Status -eq 'Review' -and $row.Evidence -eq 'Unavailable'); Detail = $r.Status + ' row=' + $row.Status + '/' + $row.Evidence }
} $has05
Invoke-ClaudeCase 'C-C10' 'Regression' 'Third export: a catalog-only match is recorded (CatalogResult Current) but never called up to date; the maker may publish newer' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') 'Synthetic adapter' 'AMD64') }
    $row = New-CRow 'Synthetic NIC R7' 'driver' $devHw; $row.Provider = 'Intel'; $row.InstalledVersion = '24.40.0.4'
    $new = New-CRow 'Synthetic NIC R7b' 'driver' $devHw; $new.Provider = 'Intel'; $new.InstalledVersion = '24.50.0.1'
    [void](& $provModule { param($pages, $items) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }; $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'x' }.GetNewClosure()
        try { Update-DeviceWatchCatalogDrivers -Items $items -BudgetSeconds 30 } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $pages @($row, $new))
    @{ Pass = ($row.CatalogResult -eq 'Current' -and $row.Status -eq 'Review' -and $row.Evidence -eq 'Unavailable' -and $row.MatchDetails -match 'does not call this up to date' -and $new.CatalogResult -eq 'InstalledNewer' -and $new.Status -eq 'Review' -and $new.Evidence -eq 'Unavailable'); Detail = [string]$row.CatalogResult + ' ' + $row.Status + '/' + $row.Evidence + '; ' + [string]$new.CatalogResult + ' ' + $new.Status + '/' + $new.Evidence }
} $has05
Invoke-ClaudeCase 'C-R02' 'Regression' 'R2: duplicate rows across pages or a changed total make the search incomplete, never Current' {
    $dup = @{ 1 = (New-CPagedHtml @((New-CRowSpec $gU1 '24.40.0.4')) 1 2 2); 2 = (New-CPagedHtml @((New-CRowSpec $gU1 '24.40.0.4')) 2 2 2) }
    $a = Invoke-CPaged $dup '24.40.0.4' @{ "updateid=$gU1" = $ok1 }
    $shift = @{ 1 = (New-CPagedHtml @((New-CRowSpec $gU1 '24.40.0.4')) 1 2 2); 2 = (New-CPagedHtml @((New-CRowSpec $gU4 '20.0.0.1')) 2 3 3) }
    $b = Invoke-CPaged $shift '24.40.0.4' @{ "updateid=$gU1" = $ok1; "updateid=$gU4" = $ok1 }
    @{ Pass = ($a.Status -eq 'Incomplete' -and $b.Status -eq 'Incomplete'); Detail = 'duplicate=' + $a.Status + ' changedTotal=' + $b.Status }
} $has05
Invoke-ClaudeCase 'C-R03' 'Regression' 'R3: ASUS file without IsRelease, for a variant board, or with conflicting names is rejected' {
    $j = '{"Result":{"Obj":[{"Name":"BIOS","Files":[{"Id":"1@64@Synthetic-Z790-Board-ASUS-3500.zip","Version":"3500","ReleaseDate":"2026/11/20","Description":"no flag"},{"Id":"1@64@Synthetic-Z790-Board-WIFI-ASUS-3450.zip","Version":"3450","IsRelease":"1","ReleaseDate":"2026/11/19","Description":"variant"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3420.zip","Version":"3420","IsRelease":"1","ReleaseDate":"2026/11/18","Description":"conflict","DownloadUrl":{"Global":"https://dlcdnets.asus.com/pub/ASUS/mb/Other-Board-ASUS-3420.zip"}},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3301.zip","Version":"3301","IsRelease":"1","ReleaseDate":"2026/11/04","Description":"ok"}]}]}}'
    $b = New-CBios '3202'; [void](Invoke-CAsus $j @($b))
    $w = New-CBios '3202'; [void](Invoke-CAsus $j @($w) 'ASUSTeK COMPUTER INC.' 'Synthetic Z790 Board WIFI')
    @{ Pass = ($b.AvailableVersion -eq '3301' -and $b.Evidence -eq 'Confirmed' -and $w.AvailableVersion -eq '3450'); Detail = 'board=' + $b.AvailableVersion + '/' + $b.Evidence + ' wifi-variant=' + $w.AvailableVersion }
} $has05
Invoke-ClaudeCase 'C-R05' 'Regression' 'R5: different model names with equal capacity never share firmware; capacity counts only when one name is missing' {
    $d = @([pscustomobject]@{ Model = 'Synthetic SSD 2TB'; FirmwareRevision = '4B2Q'; Manufacturer = 'x'; PNPDeviceID = 'SCSI\DISK&VEN_S\CLAUDE-9'; Index = 0; Size = 2000396321280 })
    $conflict = Invoke-CMockInventory @() $d $claudeKey @() @([pscustomobject]@{ DeviceId = '0'; FirmwareVersion = '4B2QJXD7'; FriendlyName = 'Other Brand SSD 2TB'; Size = 2000398934016 })
    $noName = Invoke-CMockInventory @() $d $claudeKey @() @([pscustomobject]@{ DeviceId = '0'; FirmwareVersion = '4B2QJXD7'; FriendlyName = ''; Size = 2000398934016 })
    $v1 = (@($conflict.Items | Where-Object { $_.Name -like 'Synthetic SSD*' }) | Select-Object -First 1 -ExpandProperty InstalledVersion)
    $v2 = (@($noName.Items | Where-Object { $_.Name -like 'Synthetic SSD*' }) | Select-Object -First 1 -ExpandProperty InstalledVersion)
    @{ Pass = ($v1 -eq '4B2Q' -and $v2 -eq '4B2QJXD7'); Detail = 'conflicting-name=' + $v1 + ' no-name=' + $v2 }
} $has05
Invoke-ClaudeCase 'C-R06' 'Regression' 'R6: a deadline stops paging inside one lookup; the result is incomplete, never Current' {
    $pagesHtml = @{}; $gs = @('a1111111-1111-4111-8111-111111111111', 'a2222222-2222-4222-8222-222222222222', 'a3333333-3333-4333-8333-333333333333', 'a4444444-4444-4444-8444-444444444444')
    for ($i = 1; $i -le 4; $i++) { $pagesHtml[$i] = (New-CPagedHtml @((New-CRowSpec $gs[$i - 1] $(if ($i -eq 1) { '24.40.0.4' } else { '1.0.0.' + $i }))) $i 4 4) }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = & $provModule { param($byPage, $hw, $okd, $g1)
        $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }
        $script:DWCatalogFetcher = { param($u) Start-Sleep -Milliseconds 700; if ($u -like '*Search.aspx*') { $pm = [regex]::Match($u, '&p=(\d+)$'); $n = if ($pm.Success) { [int]$pm.Groups[1].Value + 1 } else { 1 }; return $byPage[$n] }; return $okd }.GetNewClosure()
        try { Find-DeviceWatchCatalogDriver -HardwareIds $hw -InstalledVersion '24.40.0.4' -Deadline ([datetime]::UtcNow.AddSeconds(1.6)) } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $pagesHtml $devHw $ok1 $gs[0]
    $sw.Stop()
    @{ Pass = ($r.Status -in @('Incomplete', 'Stopped') -and $sw.Elapsed.TotalSeconds -lt 3.5); Detail = $r.Status + ' in ' + [Math]::Round($sw.Elapsed.TotalSeconds, 1) + ' s' }
} $has05

# ============================== 0.5.0: NVIDIA, evidence, links, downloads ==============================
Invoke-ClaudeCase 'C-N01' 'Regression' 'NVIDIA: Windows driver version converts to NVIDIA numbering' {
    $v = & $provModule { @((ConvertTo-DWNvidiaVersion '32.0.15.8299'), (ConvertTo-DWNvidiaVersion '31.0.15.6094'), (ConvertTo-DWNvidiaVersion '27.21.14.5671'), (ConvertTo-DWNvidiaVersion 'abc')) }
    @{ Pass = ($v[0] -eq '582.99' -and $v[1] -eq '560.94' -and $v[2] -eq '456.71' -and $null -eq $v[3]); Detail = ($v -join ',') }
} $has05
$nvXml = '<LookupValueSearch><LookupValues><LookupValue ParentID="73"><Name>Quadro P2200</Name><Value>900</Value></LookupValue><LookupValue ParentID="74"><Name>Quadro P2200 Notebook</Name><Value>901</Value></LookupValue></LookupValues></LookupValueSearch>'
$nvJson = '{"Success":"2","IDS":[{"downloadInfo":{"Version":"583.10","DisplayVersion":"R580%20beta","IsBeta":"1","IsWHQL":"0","ReleaseDateTime":"Thu Nov 20, 2026","DetailsURL":"https://www.nvidia.com/en-us/drivers/details/299999/","DownloadURL":"https://us.download.nvidia.com/Windows/beta.exe","Name":"Beta"}},{"downloadInfo":{"Version":"582.99","DisplayVersion":"R580%20U12%20(582.99)","IsBeta":"0","IsWHQL":"1","ReleaseDateTime":"Wed Oct 21, 2026","DetailsURL":"https://www.nvidia.com/en-us/drivers/details/282544/","DownloadURL":"https://us.download.nvidia.com/Windows/Quadro_Certified/582.99/582.99-quadro-rtx-desktop-notebook-win10-win11-64bit-international-dch-whql.exe","DownloadURLFileSize":"723.35 MB","Name":"NVIDIA%20RTX%20Driver%20Release%20580"}}]}'
function Invoke-CNvidia { param([object[]]$Rows, [string]$Xml = $nvXml, [string]$Json = $nvJson)
    & $provModule { param($rows, $xml, $json) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }
        $script:DWCatalogFetcher = { param($u) if ($u -like '*lookupValueSearch*') { return $xml }; if ($u -like '*DriverManualLookup*') { if ($u -notmatch 'pfid=900&osID=135') { throw 'wrong product or OS' }; return $json }; throw 'unexpected ' + $u }.GetNewClosure()
        try { Update-DeviceWatchNvidiaDrivers -Items $rows } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $Rows $Xml $Json }
function New-CGpu { param([string]$Version, [string]$Name = 'NVIDIA Quadro P2200') $g = New-CRow $Name 'driver' @('PCI\VEN_10DE&DEV_1C31&SUBSYS_131B10DE'); $g.Provider = 'NVIDIA'; $g.InstalledVersion = $Version; $g | Add-Member Category 'Graphics' -Force; $g }
Invoke-ClaudeCase 'C-N02' 'Regression' 'NVIDIA: exact product on Windows 11; latest WHQL non-beta; current vs newer; exact driver page; verified download only for newer' {
    $cur = New-CGpu '32.0.15.8299'; $old = New-CGpu '32.0.15.6094'
    [void](Invoke-CNvidia @($cur, $old))
    $ok = ($cur.Status -eq 'Current' -and $cur.Evidence -eq 'Current' -and $cur.ActionTarget -eq 'https://www.nvidia.com/en-us/drivers/details/282544/' -and (Test-DeviceWatchActionTarget $cur.ActionTarget) -and -not $cur.PSObject.Properties['DownloadUrl'] -and
           $old.Status -eq 'Available' -and $old.Evidence -eq 'Confirmed' -and $old.AvailableVersion -like '582.99*' -and $old.DownloadSigner -eq 'NVIDIA Corporation' -and (Test-DeviceWatchDownloadUrl $old.DownloadUrl))
    @{ Pass = $ok; Detail = $cur.Status + '/' + $cur.Evidence + ' ' + $old.Status + '/' + $old.Evidence + ' ' + $old.AvailableVersion }
} $has05
Invoke-ClaudeCase 'C-N03' 'Regression' 'NVIDIA: no exact product name or ambiguous results -> Unavailable, no version claim' {
    $x = New-CGpu '32.0.15.6094' 'NVIDIA Quadro P2200 Max-Q'
    [void](Invoke-CNvidia @($x))
    $dupXml = $nvXml.Replace('<Name>Quadro P2200 Notebook</Name><Value>901</Value>', '<Name>Quadro P2200</Name><Value>902</Value>')
    $y = New-CGpu '32.0.15.6094'
    [void](& $provModule { param($rows, $xml, $json) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }
        $script:DWCatalogFetcher = { param($u) if ($u -like '*lookupValueSearch*') { return $xml }; if ($u -match 'pfid=902') { return $json.Replace('582.99', '583.20') }; return $json }.GetNewClosure()
        try { Update-DeviceWatchNvidiaDrivers -Items $rows } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } @($y) $dupXml $nvJson)
    @{ Pass = ($x.Evidence -eq 'Unavailable' -and $x.Status -ne 'Available' -and $y.Evidence -eq 'Unavailable' -and $y.Status -ne 'Available'); Detail = 'noexact=' + $x.Evidence + ' ambiguous=' + $y.Evidence }
} $has05
Invoke-ClaudeCase 'C-E01' 'Regression' 'Evidence: explicit provider evidence kept; otherwise Available->Confirmed, Current->Current, else Unchecked' {
    $a = New-CRow 'E a'; $a.Status = 'Available'; $b = New-CRow 'E b'; $b.Status = 'Review'; $b | Add-Member Evidence 'Possible'; $c = New-CRow 'E c'; $c.Status = 'Current'; $d = New-CRow 'E d'
    [void](Set-DeviceWatchEvidence @($a, $b, $c, $d))
    @{ Pass = ($a.Evidence -eq 'Confirmed' -and $b.Evidence -eq 'Possible' -and $c.Evidence -eq 'Current' -and $d.Evidence -eq 'Unchecked'); Detail = (@($a, $b, $c, $d) | ForEach-Object { $_.Evidence }) -join ',' }
} $has05
Invoke-ClaudeCase 'C-L01' 'Regression' 'Allow-lists: only exact board/driver/firmware pages and approved manufacturer download URLs' {
    $goodLinks = @('https://www.asus.com/supportonly/ProArt%20Z790-CREATOR%20WIFI/HelpDesk_BIOS/', 'https://www.nvidia.com/en-us/drivers/details/282544/', 'https://fwupd.org/lvfs/devices/com.lenovo.ThinkPadR1FRM.firmware')
    $badLinks = @('http://www.asus.com/supportonly/X/HelpDesk_BIOS/', 'https://www.asus.com/supportonly/X/HelpDesk_BIOS/?q=1', 'https://fwupd.org/lvfs/devices/a/b', 'https://www.nvidia.com.evil.example/en-us/drivers/details/1/')
    $goodDl = @('https://us.download.nvidia.com/Windows/Quadro_Certified/582.99/582.99-quadro-rtx-desktop-notebook-win10-win11-64bit-international-dch-whql.exe', 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/ProArt-Z790-CREATOR-WIFI-ASUS-3301.zip?model=ProArt%20Z790-CREATOR%20WIFI')
    $badDl = @('http://us.download.nvidia.com/Windows/a.exe', 'https://us.download.nvidia.com/Windows/a.msi', 'https://download.nvidia.com.evil.example/Windows/a.exe', 'https://dlcdnets.asus.com/pub/ASUS/mb/a.exe', 'https://example.com/a.zip')
    $wrong = @($badLinks | Where-Object { Test-DeviceWatchActionTarget $_ }) + @($badDl | Where-Object { Test-DeviceWatchDownloadUrl $_ })
    $missing = @($goodLinks | Where-Object { -not (Test-DeviceWatchActionTarget $_) }) + @($goodDl | Where-Object { -not (Test-DeviceWatchDownloadUrl $_) })
    @{ Pass = ($wrong.Count -eq 0 -and $missing.Count -eq 0); Detail = 'wrongly allowed=' + ($wrong -join ' | ') + ' wrongly refused=' + ($missing -join ' | ') }
} $has05
Invoke-ClaudeCase 'C-L02' 'Regression' 'ASUS board page is linked only when the page title names the exact board' {
    $json = '{"Result":{"Obj":[{"Name":"BIOS","Files":[{"Id":"1@64@Synthetic-Z790-Board-ASUS-3301.zip","Version":"3301","IsRelease":"1","ReleaseDate":"2026/11/04","Description":"ok"}]}]}}'
    $run = { param($title) $b = New-CBios '3202'
        [void](& $provModule { param($rows, $json, $title) $script:DWCatalogFetcher = { param($u) if ($u -like '*GetPDBIOS*') { return $json }; if ($u -eq 'https://www.asus.com/supportonly/Synthetic%20Z790%20Board/HelpDesk_BIOS/') { return '<html><head><title>' + $title + '</title></head></html>' }; throw 'unexpected ' + $u }.GetNewClosure()
            try { Update-DeviceWatchAsusBios -Items $rows -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'Synthetic Z790 Board' } finally { $script:DWCatalogFetcher = $null } } @($b) $json $title); $b }
    $good = & $run 'Synthetic Z790 Board - Support'; $bad = & $run 'Synthetic Z790 Board WIFI - Support'
    @{ Pass = ($good.ActionTarget -eq 'https://www.asus.com/supportonly/Synthetic%20Z790%20Board/HelpDesk_BIOS/' -and $bad.ActionTarget -ne $good.ActionTarget); Detail = 'good=' + $good.ActionTarget + ' bad=' + $bad.ActionTarget }
} $has05
Invoke-ClaudeCase 'C-D01' 'Regression' 'Downloads: unapproved address or no verification method is refused before any request' {
    $e1 = ''; $e2 = ''
    try { Save-DeviceWatchDownload -Url 'https://example.com/a.zip' -ExpectedSha256 ('0' * 64) -Folder $env:TEMP } catch { $e1 = $_.Exception.Message }
    try { Save-DeviceWatchDownload -Url 'https://us.download.nvidia.com/Windows/a.exe' -Folder $env:TEMP } catch { $e2 = $_.Exception.Message }
    @{ Pass = ($e1 -match 'not an approved' -and $e2 -match 'No way to verify'); Detail = $e1 + ' | ' + $e2 }
} $has05

# ============================== 0.5.0: firmware identification ==============================
$fwGuid = '6f2a1c3e-8b4d-4e5f-9a0b-1c2d3e4f5a6b'
$fwSearch = (New-CSearchHtml @([pscustomobject]@{ Id = $gU2; Title = 'Synthetic Corp - Firmware - 1.2.3.4'; Products = 'Windows 10 and later drivers'; Class = 'Drivers (Firmware)'; Date = '1/1/2026'; Version = '1.2.3.4' }))
$fwDetail = (New-CDetailHtml @('UEFI\RES_{' + $fwGuid + '}')) + '<div id="driverProviderDiv"><span>Driver Provider:</span> Synthetic Corp </div>'
function New-CFw { $f = New-CRow 'Device Firmware' 'firmware' @(('UEFI\RES_{' + $fwGuid.ToUpperInvariant() + '}&REV_ACD'), ('UEFI\RES_{' + $fwGuid.ToUpperInvariant() + '}')); $f.Provider = 'Microsoft'; $f }
function Invoke-CFw { param([object[]]$Rows, [hashtable]$Pages) & $provModule { param($rows, $pages) $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'synthetic: nothing for ' + $u }.GetNewClosure()
    try { Update-DeviceWatchCatalogDrivers -Items $rows -BudgetSeconds 30 } finally { $script:DWCatalogFetcher = $null } } $Rows $Pages }
Invoke-ClaudeCase 'C-F01' 'Regression' 'Unnamed UEFI firmware is named from a catalog package listing the exact resource ID; no version claim' {
    $f = New-CFw; [void](Invoke-CFw @($f) @{ ('Search.aspx?q=' + $fwGuid) = $fwSearch; "updateid=$gU2" = $fwDetail })
    @{ Pass = ($f.Name -eq 'Synthetic Corp firmware' -and $f.Status -eq 'Review' -and $f.AvailableVersion -eq 'Not verified' -and (Test-DeviceWatchActionTarget $f.ActionTarget)); Detail = $f.Name + ' / ' + $f.Status + ' / ' + $f.AvailableVersion }
} $has05
Invoke-ClaudeCase 'C-F02' 'Regression' 'Firmware: LVFS used only when its device page lists the exact GUID; otherwise the row stays unnamed' {
    $empty = '<html><span id="ctl00_catalogBody_searchDuration"></span></html>'
    $lvSearch = '<a href="/lvfs/devices/com.synthetic.Widget.firmware">Synthetic Widget ME Update</a><a href="/lvfs/devices/com.synthetic.Other.firmware">Other</a>'
    $f = New-CFw; [void](Invoke-CFw @($f) @{ ('Search.aspx?q=' + $fwGuid) = $empty; ('lvfs/search?value=' + $fwGuid) = $lvSearch; 'devices/com.synthetic.Widget.firmware' = ('<p>GUID ' + $fwGuid + '</p>') })
    $g = New-CFw; [void](Invoke-CFw @($g) @{ ('Search.aspx?q=' + $fwGuid) = $empty; ('lvfs/search?value=' + $fwGuid) = $lvSearch; 'devices/com.synthetic.Widget.firmware' = '<p>no guid here</p>'; 'devices/com.synthetic.Other.firmware' = '<p>none</p>' })
    @{ Pass = ($f.Name -eq 'Synthetic Widget ME firmware' -and (Test-DeviceWatchActionTarget $f.ActionTarget) -and $g.Name -eq 'Device Firmware' -and $g.MatchDetails -match 'could not be confirmed'); Detail = 'lvfs=' + $f.Name + ' unverified=' + $g.Name }
} $has05

# ============================== 0.5.0: device naming and grouping ==============================
Invoke-ClaudeCase 'C-V01' 'Regression' 'Devices: own product names, EDID monitor names, one row per physical device, processors folded; identical peripherals stay separate' {
    $ents = @(
        [pscustomobject]@{ DeviceID = 'USB\VID_0FD9&PID_008F\CLAUDESD1'; Name = 'USB Composite Device'; Manufacturer = '(Standard USB Host Controller)'; PNPClass = 'USB'; HardwareID = @('USB\VID_0FD9&PID_008F'); CompatibleID = @(); ConfigManagerErrorCode = 0 },
        [pscustomobject]@{ DeviceID = 'HID\VID_0FD9&PID_008F&MI_00\7&CLAUDE&0&0000'; Name = 'USB Input Device'; Manufacturer = '(Standard system devices)'; PNPClass = 'HIDClass'; HardwareID = @('HID\VID_0FD9&PID_008F&MI_00'); CompatibleID = @(); ConfigManagerErrorCode = 0 },
        [pscustomobject]@{ DeviceID = 'DISPLAY\DELA0F2\5&CLAUDE&0&UID4352'; Name = 'Generic PnP Monitor'; Manufacturer = '(Standard monitor types)'; PNPClass = 'Monitor'; HardwareID = @('MONITOR\DELA0F2'); CompatibleID = @(); ConfigManagerErrorCode = 0 },
        [pscustomobject]@{ DeviceID = 'USB\VID_046D&PID_C52B\CLAUDEA'; Name = 'Synthetic receiver'; Manufacturer = 'x'; PNPClass = 'USB'; HardwareID = @('USB\VID_046D&PID_C52B'); CompatibleID = @(); ConfigManagerErrorCode = 0 },
        [pscustomobject]@{ DeviceID = 'USB\VID_046D&PID_C52B\CLAUDEB'; Name = 'Synthetic receiver'; Manufacturer = 'x'; PNPClass = 'USB'; HardwareID = @('USB\VID_046D&PID_C52B'); CompatibleID = @(); ConfigManagerErrorCode = 0 }
    )
    for ($i = 0; $i -lt 4; $i++) { $ents += [pscustomobject]@{ DeviceID = ('ACPI\GENUINEINTEL_-_INTEL64_FAMILY_6\_' + $i); Name = 'Synthetic CPU'; Manufacturer = 'Intel'; PNPClass = 'Processor'; HardwareID = @('ACPI\GenuineIntel_-_Intel64_Family_6'); CompatibleID = @(); ConfigManagerErrorCode = 0 } }
    $drv = @($ents | ForEach-Object { [pscustomobject]@{ DeviceID = $_.DeviceID; DeviceName = $_.Name; DeviceClass = $_.PNPClass; DriverVersion = '10.0.26100.1'; DriverDate = $null; DriverProviderName = 'Microsoft'; Manufacturer = 'x'; InfName = 'x.inf'; IsSigned = $true } })
    $Error.Clear()
    $inv = & $invModule { param($Entities, $Drivers, $Key)
        $script:CEnt = $Entities; $script:CDrv = $Drivers
        function script:Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string[]]$Property, [string]$Filter, [string]$Namespace, [int]$OperationTimeoutSec)
            switch ($ClassName) { 'Win32_ComputerSystem' { [pscustomobject]@{ Manufacturer = 'S'; Model = 'S' } } 'Win32_BaseBoard' { [pscustomobject]@{ Manufacturer = 'S'; Product = 'B' } } 'Win32_PnPSignedDriver' { $script:CDrv } 'Win32_PnPEntity' { $script:CEnt }
                'WmiMonitorID' { [pscustomobject]@{ InstanceName = 'DISPLAY\DELA0F2\5&CLAUDE&0&UID4352_0'; UserFriendlyName = [uint16[]][char[]]'DELL U2723QE'; ManufacturerName = [uint16[]][char[]]'DEL' } }
                default { throw 'Unexpected query' } } }
        function script:Get-PnpDeviceProperty { param([string[]]$InstanceId, [string[]]$KeyName, $ErrorAction)
            foreach ($id in $InstanceId) {
                $c = if ($id -like '*VID_0FD9*') { '{11111111-2222-3333-4444-555555555555}' } elseif ($id -like '*CLAUDEA') { '{aaaaaaaa-0000-0000-0000-000000000001}' } elseif ($id -like '*CLAUDEB') { '{aaaaaaaa-0000-0000-0000-000000000002}' } else { '{00000000-0000-0000-ffff-ffffffffffff}' }
                [pscustomobject]@{ InstanceId = $id; KeyName = 'DEVPKEY_Device_ContainerId'; Data = $c }
                if ($id -like 'USB\VID_0FD9*') { [pscustomobject]@{ InstanceId = $id; KeyName = 'DEVPKEY_Device_BusReportedDeviceDesc'; Data = 'Stream Deck XL' } }
            } }
        try { Get-DeviceWatchInventory -IdentityKey $Key } finally { Remove-Item Function:script:Get-CimInstance, Function:script:Get-PnpDeviceProperty -ErrorAction SilentlyContinue; Remove-Variable CEnt, CDrv -Scope Script -ErrorAction SilentlyContinue }
    } $ents $drv $claudeKey
    $names = @($inv.Items | Where-Object Kind -eq 'driver' | ForEach-Object { $_.Name })
    $deck = @($inv.Items | Where-Object Name -eq 'Stream Deck XL')
    $ok = ($deck.Count -eq 1 -and @($deck[0].PrivateHardwareIds) -contains 'HID\VID_0FD9&PID_008F&MI_00' -and $names -notcontains 'USB Input Device' -and $names -contains 'DELL U2723QE' -and
           @($names | Where-Object { $_ -eq 'Synthetic CPU (4 logical processors)' }).Count -eq 1 -and @($names | Where-Object { $_ -eq 'Synthetic receiver' }).Count -eq 2 -and @($inv.Items | Where-Object { $_.PSObject.Properties['TmpInstanceId'] }).Count -eq 0)
    @{ Pass = $ok; Detail = ($names -join ' | ') + ' || deck=' + (@($deck | ForEach-Object { $_.Description }) -join ';') + ' || errors=' + ((@($Error | Select-Object -First 3) | ForEach-Object { $_.Exception.Message + ' @' + $_.InvocationInfo.ScriptLineNumber }) -join ' ; ') }
} $has05

# ============================== 0.5.0: per-device check ==============================
Invoke-ClaudeCase 'C-X01' 'Regression' 'Per-device check: works on a copy from the pre-online state; built-in Windows drivers are not checkable; refresh flag resets' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64') }
    $row = New-CRow 'Synthetic Wi-Fi X' 'driver' $devHw; $row.Provider = 'Intel'; $row.InstalledVersion = '23.1.0.0'
    $row | Add-Member PrivateBaseState @{ Status = 'Review'; StatusLabel = 'Check publisher'; AvailableVersion = 'Not verified'; MatchDetails = 'base'; Evidence = $null }
    $row.StatusLabel = 'stale label from an earlier check'
    $res = & $provModule { param($pages, $item) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }; $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'x' }.GetNewClosure()
        try { $r = Invoke-DeviceWatchItemCheck -Item $item -Refresh; [pscustomobject]@{ R = $r; Flag = $script:DWCacheRefresh } } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $pages $row
    $inbox = New-CRow 'Synthetic inbox' 'driver' @('PCI\VEN_1234&DEV_0001'); $inbox.Provider = 'Microsoft'
    $t = Test-DeviceWatchItemCheckable $inbox
    $new = $res.R.Item
    $ok = ($res.R.Checked -and -not [object]::ReferenceEquals($new, $row) -and $new.Evidence -eq 'Possible' -and $new.StatusLabel -like 'Possible update*' -and $row.StatusLabel -eq 'stale label from an earlier check' -and $new.MatchDetails -match 'base$' -and -not $res.Flag -and -not $t.Supported)
    @{ Pass = $ok; Detail = 'checked=' + $res.R.Checked + ' evidence=' + $new.Evidence + ' label=' + $new.StatusLabel + ' flagAfter=' + $res.Flag + ' inbox=' + $t.Supported }
} $has05

# ============================== 0.5.1: download lifecycle, install, uninstall (GPT G10-G16) ==============================
$has051 = [bool](Get-Command Start-DeviceWatchInstaller -ErrorAction SilentlyContinue)
if ($has051 -and -not ('DeviceWatchTests.StallStream' -as [type])) {
    Add-Type -TypeDefinition 'namespace DeviceWatchTests { public class StallStream : System.IO.Stream { public override bool CanRead { get { return true; } } public override bool CanSeek { get { return false; } } public override bool CanWrite { get { return false; } } public override long Length { get { throw new System.NotSupportedException(); } } public override long Position { get { return 0; } set { } } public override void Flush() { } public override int Read(byte[] b, int o, int c) { System.Threading.Thread.Sleep(System.Threading.Timeout.Infinite); return 0; } public override System.Threading.Tasks.Task<int> ReadAsync(byte[] b, int o, int c, System.Threading.CancellationToken t) { return new System.Threading.Tasks.TaskCompletionSource<int>().Task; } public override long Seek(long o, System.IO.SeekOrigin s) { throw new System.NotSupportedException(); } public override void SetLength(long v) { } public override void Write(byte[] b, int o, int c) { } } }'
}
$dlRoot = Join-Path $env:TEMP ('dw-dl-' + [guid]::NewGuid().ToString('N')); $dlOut = Join-Path $dlRoot 'out'; $dlStage = Join-Path $dlRoot 'stage'
[void][IO.Directory]::CreateDirectory($dlOut); [void][IO.Directory]::CreateDirectory($dlStage)
$asusUrl = 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/Synthetic-ASUS-1.zip'
function Get-CSha { param([byte[]]$b) $h = [Security.Cryptography.SHA256]::Create(); try { ([BitConverter]::ToString($h.ComputeHash($b))).Replace('-', '').ToLowerInvariant() } finally { $h.Dispose() } }
function New-CResp { param([int]$Status = 200, [byte[]]$Bytes = @(), [string]$Location = $null, $Length = 'auto', [switch]$Stall)
    $len = if ($Length -eq 'auto') { [long]$Bytes.Length } else { $Length }
    $s = if ($Stall) { New-Object DeviceWatchTests.StallStream } elseif ($Status -eq 200) { New-Object IO.MemoryStream (, $Bytes) } else { $null }
    [pscustomobject]@{ Status = $Status; Location = $Location; Length = $len; Stream = $s; Close = { } } }
function Invoke-CDownload { param([hashtable]$Map, [string]$Url, [string]$Sha, [string]$Signer, [hashtable]$State, [long]$Max = 0)
    $log = New-Object System.Collections.ArrayList
    $res = & $provModule { param($map, $url, $sha, $signer, $state, $max, $out, $stage, $log)
        $script:DWDownloadTransport = { param($u) [void]$log.Add($u); if ($map.ContainsKey($u)) { $r = $map[$u]; if ($r -is [scriptblock]) { return (& $r) } else { return $r } }; throw 'synthetic: no response for ' + $u }.GetNewClosure()
        try { $r = Save-DeviceWatchDownload -Url $url -ExpectedSha256 $sha -ExpectedSigner $signer -ProgressState $state -Folder $out -StagingRoot $stage -MaxBytes $max -HeaderTimeoutSec 5 -StallTimeoutSec 2 -OverallTimeoutSec 30; [pscustomobject]@{ Ok = $true; Path = $r.Path; Error = '' } }
        catch { [pscustomobject]@{ Ok = $false; Path = $null; Error = [string]$_.Exception.Message } }
        finally { $script:DWDownloadTransport = $null } } $Map $Url $Sha $Signer $State $Max $dlOut $dlStage $log
    $res | Add-Member Requests @($log) -Force; $res }
function Get-CStageCount { @(Get-ChildItem -LiteralPath $dlStage -Force -ErrorAction SilentlyContinue).Count }
$payload = [Text.Encoding]::UTF8.GetBytes('synthetic firmware payload ' + ('x' * 4000))
Invoke-ClaudeCase 'C-DL01' 'Regression' 'G10/G12: verified file published with mark-of-the-web; private staging cleaned; size/length respected' {
    $r = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload) } $asusUrl (Get-CSha $payload)
    $zone = try { (Get-Content -LiteralPath $r.Path -Stream 'Zone.Identifier' -ErrorAction Stop) -join ' ' } catch { '' }
    @{ Pass = ($r.Ok -and [IO.File]::Exists($r.Path) -and ([IO.File]::ReadAllBytes($r.Path).Length -eq $payload.Length) -and $zone -match 'ZoneId=3' -and (Get-CStageCount) -eq 0); Detail = 'ok=' + $r.Ok + ' err=' + $r.Error + ' zone=' + $zone + ' staged=' + (Get-CStageCount) }
} $has051
Invoke-ClaudeCase 'C-DL02' 'Regression' 'G10: an existing file is never overwritten or deleted - success gets a new name; failure leaves it untouched' {
    $orig = Join-Path $dlOut 'Synthetic-ASUS-1.zip'; [IO.File]::WriteAllText($orig, 'USER FILE')
    $ok = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload) } $asusUrl (Get-CSha $payload)
    $bad = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload) } $asusUrl ('0' * 64)
    @{ Pass = ($ok.Ok -and $ok.Path -ne $orig -and $ok.Path -like '*Synthetic-ASUS-1 (*).zip' -and [IO.File]::ReadAllText($orig) -eq 'USER FILE' -and -not $bad.Ok -and $bad.Error -match 'checksum' -and (Get-CStageCount) -eq 0); Detail = 'new=' + $ok.Path + ' badErr=' + $bad.Error + ' orig=' + [IO.File]::ReadAllText($orig) }
} $has051
Invoke-ClaudeCase 'C-DL03' 'Regression' 'G11: approved redirect followed; unapproved redirect refused before any request to it; redirect loop limited' {
    $hop = 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/Synthetic-ASUS-2.zip'
    $a = Invoke-CDownload @{ $asusUrl = (New-CResp -Status 302 -Location $hop); $hop = (New-CResp -Bytes $payload) } $asusUrl (Get-CSha $payload)
    $evil = 'https://dlcdnets.asus.com.evil.example/pub/ASUS/x.zip'
    $b = Invoke-CDownload @{ $asusUrl = (New-CResp -Status 302 -Location $evil) } $asusUrl (Get-CSha $payload)
    $c = Invoke-CDownload @{ $asusUrl = (New-CResp -Status 302 -Location 'http://dlcdnets.asus.com/pub/ASUS/mb/BIOS/Synthetic-ASUS-1.zip') } $asusUrl (Get-CSha $payload)
    $d = Invoke-CDownload @{ $asusUrl = { New-CResp -Status 302 -Location 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/Synthetic-ASUS-1.zip' } } $asusUrl (Get-CSha $payload)
    @{ Pass = ($a.Ok -and -not $b.Ok -and @($b.Requests) -notcontains $evil -and $b.Error -match 'unapproved' -and -not $c.Ok -and -not $d.Ok -and $d.Error -match 'too many' -and @($d.Requests).Count -le 6); Detail = 'approved=' + $a.Ok + ' evil=' + $b.Error + ' http=' + $c.Error + ' loop=' + $d.Error + ' reqs=' + @($d.Requests).Count }
} $has051
Invoke-ClaudeCase 'C-DL04' 'Regression' 'G12: truncated, oversize (by header and by stream), stalled and cancelled downloads fail cleanly with nothing published' {
    $before = @(Get-ChildItem -LiteralPath $dlOut).Count
    $trunc = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload -Length ([long]($payload.Length + 500))) } $asusUrl (Get-CSha $payload)
    $big = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload) } $asusUrl (Get-CSha $payload) $null $null 1000
    $bigNoLen = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload -Length $null) } $asusUrl (Get-CSha $payload) $null $null 1000
    $sw = [Diagnostics.Stopwatch]::StartNew(); $stall = Invoke-CDownload @{ $asusUrl = (New-CResp -Stall -Length 5000) } $asusUrl (Get-CSha $payload); $stallS = $sw.Elapsed.TotalSeconds
    $cancel = Invoke-CDownload @{ $asusUrl = (New-CResp -Bytes $payload) } $asusUrl (Get-CSha $payload) $null @{ CancelRequested = $true }
    $after = @(Get-ChildItem -LiteralPath $dlOut).Count
    $ok = ($trunc.Error -match 'incomplete' -and $big.Error -match 'larger' -and $bigNoLen.Error -match 'larger' -and $stall.Error -match 'stalled' -and $stallS -lt 6 -and $cancel.Error -match 'Cancelled' -and $after -eq $before -and (Get-CStageCount) -eq 0)
    @{ Pass = $ok; Detail = ('trunc={0} | big={1} | bigNoLen={2} | stall={3} ({4:n1}s) | cancel={5} | published {6}->{7} staged={8}' -f $trunc.Error, $big.Error, $bigNoLen.Error, $stall.Error, $stallS, $cancel.Error, $before, $after, (Get-CStageCount)) }
} $has051
# A genuinely signed program on the runner stands in for a manufacturer installer (bytes only; never run).
$signedSample = $null
foreach ($cand in @((Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'), (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'), (Join-Path $env:ProgramFiles 'Microsoft VS Code\Code.exe'), (Join-Path $env:ProgramFiles 'dotnet\dotnet.exe'))) {
    if (-not (Test-Path -LiteralPath $cand)) { continue }
    $sg = Get-AuthenticodeSignature -LiteralPath $cand
    if ($sg.Status -eq 'Valid' -and $sg.SignatureType -eq 'Authenticode') { $o = [regex]::Match($sg.SignerCertificate.Subject, 'O="?([^",]+)"?').Groups[1].Value; if ($o) { $signedSample = [pscustomobject]@{ Bytes = [IO.File]::ReadAllBytes($cand); Org = $o }; break } }
}
Invoke-ClaudeCase 'C-DL05' 'Regression' 'G13: signer verified in staging - right signer published; wrong signer or unsigned bytes never reach Downloads' {
    $nv = 'https://us.download.nvidia.com/Windows/Synthetic/signed-installer.exe'
    $good = Invoke-CDownload @{ $nv = (New-CResp -Bytes $signedSample.Bytes) } $nv $null $signedSample.Org
    $before = @(Get-ChildItem -LiteralPath $dlOut).Count
    $wrong = Invoke-CDownload @{ $nv = (New-CResp -Bytes $signedSample.Bytes) } $nv $null 'NVIDIA Corporation'
    $unsigned = Invoke-CDownload @{ $nv = (New-CResp -Bytes $payload) } $nv $null 'NVIDIA Corporation'
    $after = @(Get-ChildItem -LiteralPath $dlOut).Count
    @{ Pass = ($good.Ok -and -not $wrong.Ok -and $wrong.Error -match 'signed' -and -not $unsigned.Ok -and $after -eq $before -and (Get-CStageCount) -eq 0); Detail = 'signer=' + $signedSample.Org + ' good=' + $good.Ok + ' wrong=' + $wrong.Error + ' unsigned=' + $unsigned.Error + ' published ' + $before + '->' + $after }
} ($has051 -and $null -ne $signedSample)
Invoke-ClaudeCase 'C-IN01' 'Regression' 'Install: refuses a missing file, a non-installer or a file not signed by the expected maker (nothing is started)' {
    $e = @()
    foreach ($case in @(@((Join-Path $dlOut 'missing.exe'), 'NVIDIA Corporation'), @((Join-Path $dlOut 'Synthetic-ASUS-1.zip'), 'NVIDIA Corporation'))) { try { [void](Start-DeviceWatchInstaller -Path $case[0] -ExpectedSigner $case[1]); $e += 'STARTED' } catch { $e += $_.Exception.Message } }
    $fake = Join-Path $dlOut 'unsigned.exe'; [IO.File]::WriteAllBytes($fake, $payload)
    try { [void](Start-DeviceWatchInstaller -Path $fake -ExpectedSigner 'NVIDIA Corporation'); $e += 'STARTED' } catch { $e += $_.Exception.Message }
    @{ Pass = ($e -notcontains 'STARTED' -and $e[0] -match 'no longer there' -and $e[1] -match 'Only signed' -and $e[2] -match 'signed by'); Detail = ($e -join ' | ') }
} $has051
Invoke-ClaudeCase 'C-UN01' 'Regression' 'Uninstall: exactly one matching package or no button; command re-read at use; unreadable or missing uninstallers refused' {
    $entries = @(
        [pscustomobject]@{ Key = 'K1'; Name = 'NVIDIA Graphics Driver 582.99'; Version = '582.99'; Publisher = 'NVIDIA Corporation'; UninstallString = '"C:\DoesNotExist\nvuninst.exe" -s' },
        [pscustomobject]@{ Key = 'K2'; Name = 'NVIDIA HD Audio Driver 1.4.0.3'; Version = '1.4.0.3'; Publisher = 'NVIDIA Corporation'; UninstallString = 'x' },
        [pscustomobject]@{ Key = 'K3'; Name = 'Elgato Stream Deck'; Version = '7.4.1'; Publisher = 'Corsair'; UninstallString = 'MsiExec.exe /X{00000000-0000-0000-0000-000000000000}' },
        [pscustomobject]@{ Key = 'K4'; Name = 'Synthetic Monitor Tool 1.2'; Version = '1.2'; Publisher = 'S'; UninstallString = '%%%' })
    $gpu = New-CGpu '32.0.15.8299'; $deck = New-CRow 'Stream Deck XL' 'driver'; $deck.Provider = 'Microsoft'; $util = New-CRow 'Synthetic Monitor Tool' 'utility'; $other = New-CRow 'Synthetic NIC' 'driver'; $other.Provider = 'Intel'
    $out = & $provModule { param($entries, $rows) $script:DWUninstallEntries = $entries
        try {
            $found = @($rows | ForEach-Object { $e = Find-DeviceWatchUninstallEntry $_; if ($e) { $e.Key } else { '-' } })
            $dup = $script:DWUninstallEntries + @([pscustomobject]@{ Key = 'K5'; Name = 'NVIDIA Graphics Driver 560.94'; Version = '560.94'; Publisher = 'NVIDIA Corporation'; UninstallString = 'x' }); $script:DWUninstallEntries = $dup
            $ambiguous = Find-DeviceWatchUninstallEntry $rows[0]
            $script:DWUninstallEntries = $entries
            $errs = foreach ($k in @('K404', 'K4', 'K1')) { try { [void](Start-DeviceWatchUninstall -Key $k); 'STARTED' } catch { $_.Exception.Message } }
            [pscustomobject]@{ Found = $found; Ambiguous = $ambiguous; Errors = @($errs) }
        } finally { $script:DWUninstallEntries = $null } } $entries @($gpu, $deck, $util, $other)
    $ok = (($out.Found -join ',') -eq 'K1,K3,K4,-' -and $null -eq $out.Ambiguous -and $out.Errors -notcontains 'STARTED' -and $out.Errors[0] -match 'no longer installed' -and $out.Errors[1] -match 'could not be read' -and $out.Errors[2] -match 'missing')
    @{ Pass = $ok; Detail = 'found=' + ($out.Found -join ',') + ' ambiguous=' + [bool]$out.Ambiguous + ' errors=' + ($out.Errors -join ' | ') }
} $has051
Invoke-ClaudeCase 'C-G14' 'Regression' 'G14: NVIDIA never overwrites a Windows Update offer; its finding is kept as a separate source' {
    $g = New-CGpu '32.0.15.6094'; $g.Status = 'Available'; $g.StatusLabel = 'Driver update offered'; $g.WindowsUpdateTitle = 'NVIDIA - Display - 32.0.15.8299'; $g.AvailableVersion = 'See update title'; $g.ActionTarget = 'ms-settings:windowsupdate-optionalupdates'; $g.SourceName = 'Windows Update'
    [void](Invoke-CNvidia @($g))
    @{ Pass = ($g.Status -eq 'Available' -and $g.StatusLabel -eq 'Driver update offered' -and $g.AvailableVersion -eq 'See update title' -and $g.ActionTarget -eq 'ms-settings:windowsupdate-optionalupdates' -and $g.SourceName -eq 'Windows Update' -and $g.ManufacturerResult -match '582\.99'); Detail = $g.Status + ' | ' + $g.StatusLabel + ' | ' + $g.ActionTarget + ' | ' + $g.ManufacturerResult }
} $has051
Invoke-ClaudeCase 'C-G15' 'Regression' 'G15: ASUS file with missing Id, malformed title or malformed download name is rejected' {
    $j = '{"Result":{"Obj":[{"Name":"BIOS","Files":[{"Version":"3600","IsRelease":"1","ReleaseDate":"2026/11/25","Description":"no id"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3550.zip","Title":"Totally different text","Version":"3550","IsRelease":"1","ReleaseDate":"2026/11/24","Description":"bad title"},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3520.zip","Version":"3520","IsRelease":"1","ReleaseDate":"2026/11/23","Description":"bad url","DownloadUrl":{"Global":"https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/garbage.zip"}},{"Id":"1@64@Synthetic-Z790-Board-ASUS-3301.zip","Title":"SYNTHETIC Z790 BOARD BIOS 3301","Version":"3301","IsRelease":"1","ReleaseDate":"2026/11/04","Description":"ok"}]}]}}'
    $b = New-CBios '3202'; [void](Invoke-CAsus $j @($b))
    @{ Pass = ($b.AvailableVersion -eq '3301'); Detail = 'chosen=' + $b.AvailableVersion }
} $has051
Invoke-ClaudeCase 'C-G16' 'Regression' 'G16: a per-device check refreshes only the manufacturer timestamp; the Windows Update timestamp stays as scanned' {
    $pages = @{ 'Search.aspx' = (New-CSearchHtml @((New-CRowSpec $gU1 '24.40.0.4'))); "updateid=$gU1" = (New-CDetailHtml @('PCI\VEN_8086&DEV_7A70&SUBSYS_00018086') -Arch 'AMD64') }
    $row = New-CRow 'Synthetic Wi-Fi T' 'driver' $devHw; $row.Provider = 'Intel'; $row.InstalledVersion = '23.1.0.0'
    $row | Add-Member WindowsUpdateCheckedAt '2026-11-01T10:00:00.0000000+00:00'; $row | Add-Member PrivateBaseState @{ Status = 'Review'; StatusLabel = 'x'; AvailableVersion = 'Not verified'; MatchDetails = 'base'; Evidence = $null }
    $res = & $provModule { param($pages, $item) $script:DWHostPlatform = [pscustomobject]@{ Build = 26100; Arch = 'AMD64' }; $script:DWCatalogFetcher = { param($u) foreach ($k in $pages.Keys) { if ($u.Contains($k)) { return $pages[$k] } }; throw 'x' }.GetNewClosure()
        try { Invoke-DeviceWatchItemCheck -Item $item -Refresh } finally { $script:DWCatalogFetcher = $null; $script:DWHostPlatform = $null } } $pages $row
    $n = $res.Item
    @{ Pass = ($res.Checked -and $n.WindowsUpdateCheckedAt -eq '2026-11-01T10:00:00.0000000+00:00' -and [bool]$n.ManufacturerCheckedAt -and $n.ManufacturerCheckedAt -ne $n.WindowsUpdateCheckedAt); Detail = 'wu=' + $n.WindowsUpdateCheckedAt + ' maker=' + $n.ManufacturerCheckedAt }
} $has051
try { [IO.Directory]::Delete($dlRoot, $true) } catch {}

# ============================== 0.5.2: RME (MADIface series) ==============================
$hasRme = [bool](Get-Command Update-DeviceWatchRmeDrivers -ErrorAction SilentlyContinue)
$rmeHtml = '<ul><li data-id="120" data-os="windows" data-driver="driver" data-connection="usb"><div class="sub-row-title"><div>x64 / Arm 64 bit driver for Windows 10 and up, Fireface USB series</div><div>2026-11-25</div><div><a href="https://rme-audio.de/downloads/driver_usb_win_1283.zip">z</a></div></div><div class="sub-row-description"><div><p>Driver for Windows, version <strong>1.283</strong>.</p></div></div><div class="sub-row-products"><div class="supported-products"><b>Supported products</b><br /> Babyface Pro, Fireface UCX II, Fireface UFX </div></div></li>' +
    '<li data-id="119" data-os="windows" data-driver="driver" data-connection="usb"><div class="sub-row-title"><div>x64 / Arm 64 bit driver for Windows 10 and up, MADIface USB series</div><div>2026-11-25</div><div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_1037.zip">z</a></div></div><div class="sub-row-description"><div><p>Driver for Windows 10 / 11, version <strong>1.0.37</strong>.</p></div></div><div class="sub-row-products"><div class="supported-products"><b>Supported products</b><br /> ADI-2 DAC FS, Fireface UFX II, Fireface UFX III, Fireface UFX+, MADIface Pro </div></div></li>' +
    '<li data-id="90" data-os="windows" data-driver="driver" data-connection="usb"><div class="sub-row-title"><div>Windows USB driver for MADIface XT / Fireface UFX+</div><div>2024-12-18</div><div><a href="https://rme-audio.de/downloads/driver_madiface_win_09845.zip">z</a></div></div><div class="sub-row-description"><div><p>Older, version <strong>0.9845</strong>.</p></div></div><div class="sub-row-products"><div class="supported-products"><b>Supported products</b><br /> Fireface UFX+ </div></div></li></ul>'
function Invoke-CRme { param([object[]]$Rows) & $provModule { param($rows, $html) $script:DWCatalogFetcher = { param($u) if ($u -eq 'https://www.rme-audio.de/downloads.html') { return $html }; throw 'unexpected ' + $u }.GetNewClosure()
    try { Update-DeviceWatchRmeDrivers -Items $rows } finally { $script:DWCatalogFetcher = $null } } $Rows $rmeHtml }
function New-CRmeRow { param([string]$Name, [string]$Version, [string]$UsbPid = '3FC1') $r = New-CRow $Name 'driver' @(('USB\VID_2A39&PID_' + $UsbPid)); $r.Provider = 'RME'; $r.InstalledVersion = $Version; $r }
Invoke-ClaudeCase 'C-RM01' 'Regression' 'RME: old driver (0.9.845.0) -> Update available 1.0.37; current -> Up to date; placeholder 1.0.0.0 -> shows latest and asks to compare; never claims from the placeholder' {
    $old = New-CRmeRow 'RME Fireface UFX+' '0.9.845.0'; $cur = New-CRmeRow 'RME Fireface UFX+' '1.0.37.0'; $ph = New-CRmeRow 'RME UFX+ USB 3.0' '1.0.0.0'
    [void](Invoke-CRme @($old, $cur, $ph))
    $ok = ($old.Status -eq 'Available' -and $old.Evidence -eq 'Confirmed' -and $old.AvailableVersion -like '1.0.37*' -and (Test-DeviceWatchActionTarget $old.ActionTarget) -and
           $cur.Status -eq 'Current' -and $cur.Evidence -eq 'Current' -and $ph.Status -eq 'Review' -and $ph.Evidence -eq 'Unavailable' -and $ph.StatusLabel -match '1\.0\.37')
    @{ Pass = $ok; Detail = $old.Status + '/' + $old.AvailableVersion + ' ; ' + $cur.Status + ' ; ' + $ph.Status + '/' + $ph.StatusLabel }
} $hasRme
Invoke-ClaudeCase 'C-RM02' 'Regression' 'RME: version text must agree with the file name; a device RME does not list gets no claim' {
    $bad = $rmeHtml.Replace('<strong>1.0.37</strong>', '<strong>1.0.38</strong>')
    $r1 = New-CRmeRow 'RME Fireface UFX+' '0.9.845.0'
    [void](& $provModule { param($rows, $html) $script:DWCatalogFetcher = { param($u) return $html }.GetNewClosure(); try { Update-DeviceWatchRmeDrivers -Items $rows } finally { $script:DWCatalogFetcher = $null } } @($r1) $bad)
    $unknown = New-CRmeRow 'RME Synthetic Box' '2.0.0.0' 'FFFF'
    [void](Invoke-CRme @($unknown))
    @{ Pass = ($r1.AvailableVersion -like '0.9845*' -and $unknown.Status -ne 'Available' -and $unknown.Evidence -eq 'Unavailable'); Detail = 'mismatch-row-skipped->' + $r1.AvailableVersion + ' unknown=' + $unknown.Evidence }
} $hasRme

# ============================== output ==============================
$results | Format-Table -AutoSize -Wrap Id, Kind, Result, Ms, Name, Detail
$results | Where-Object { $_.Result -ne 'PASS' } | ForEach-Object { Write-Output ('DETAIL {0} [{1}/{2}]: {3}' -f $_.Id, $_.Kind, $_.Result, $_.Detail) }
$summary = [pscustomobject]@{ Author = 'Claude (Anthropic)'; Label = $Label; RepoRoot = '(redacted)'; PSVersion = [string]$PSVersionTable.PSVersion; Clr = [string][Environment]::Version
    Regression = @{ Pass = @($results | Where-Object { $_.Kind -eq 'Regression' -and $_.Result -eq 'PASS' }).Count; Fail = @($results | Where-Object { $_.Kind -eq 'Regression' -and $_.Result -eq 'FAIL' }).Count }
    Design = @{ Pass = @($results | Where-Object { $_.Kind -eq 'Design' -and $_.Result -eq 'PASS' }).Count; Fail = @($results | Where-Object { $_.Kind -eq 'Design' -and $_.Result -eq 'FAIL' }).Count }
    Skipped = @($results | Where-Object Result -eq 'SKIP').Count; Cases = $results }
if ($OutFile) { $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $OutFile -Encoding UTF8 }
Write-Output ('CLAUDE round 2 [{0}]: regression pass={1} fail={2}; design pass={3} fail={4}; skipped={5}' -f $Label, $summary.Regression.Pass, $summary.Regression.Fail, $summary.Design.Pass, $summary.Design.Fail, $summary.Skipped)
if ($FailOnRegression -and $summary.Regression.Fail -gt 0) { exit 1 }
