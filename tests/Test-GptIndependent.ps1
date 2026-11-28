# Independent GPT QA. Synthetic data only: no real inventory or update requests.
# Invoked by Test-DeviceWatch.ps1, which is already a Windows CI gate.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\DeviceWatch.Inventory.psm1') -Force
$script:checks = 0
function Assert-QA([bool]$Condition,[string]$Message) {
    $script:checks++
    if (-not $Condition) { throw "GPT QA FAILED: $Message" }
}
function New-QARow([string]$Name,[string]$Kind,[string[]]$Ids) {
    [pscustomobject]@{
        Id=$Name; Name=$Name; Kind=$Kind; InstalledVersion='1.0'; AvailableVersion='Not verified'
        Status='Review'; StatusLabel='Needs checking'; Provider='Synthetic vendor'
        PrivateHardwareIds=$Ids; WindowsUpdateTitle=''
    }
}
function New-QAOffer([string]$Title,[string]$Class,[string[]]$Ids) {
    [pscustomobject]@{
        Id=$Title; Title=$Title; DriverClass=$Class; HardwareIds=$Ids
        Provider='Synthetic vendor'; Model=$Title; ReleaseNotes='Synthetic notes'; BrowseOnly=$true
    }
}
function Invoke-QAMerge([object[]]$Rows,[object[]]$Offers,[bool]$Success=$true,[bool]$Partial=$false,[bool]$Cancelled=$false) {
    @(Merge-DeviceWatchUpdates -Items $Rows -ScanResult ([pscustomobject]@{
        Success=$Success; Partial=$Partial; Cancelled=$Cancelled; Updates=$Offers; CheckedAt='synthetic'
    }))
}
$uefi='UEFI\RES_{11111111-1111-1111-1111-111111111111}'
$otherUefi='UEFI\RES_{22222222-2222-2222-2222-222222222222}'
$pci='PCI\VEN_1234&DEV_5678'
$rows=@(
    (New-QARow 'Firmware target' 'firmware' @($uefi))
    (New-QARow 'Other firmware' 'firmware' @($otherUefi))
    (New-QARow 'Driver target' 'driver' @($pci))
    (New-QARow 'Unrelated driver' 'driver' @('PCI\VEN_9999&DEV_0001'))
)
# The class must NOT always be Firmware: that would bypass the original faulty regex.
foreach ($class in @('System','','Firmware')) {
    $firmwareOffer=New-QAOffer 'Synthetic firmware offer' $class @($uefi)
    $driverOffer=New-QAOffer 'Synthetic driver offer' 'System' @($pci)
    foreach ($offers in @(@($firmwareOffer,$driverOffer),@($driverOffer,$firmwareOffer))) {
        $merged=@(Invoke-QAMerge $rows $offers)
        Assert-QA ($merged.Count -eq 4) "Exactly four local rows, class '$class'; no duplicate unmatched offers."
        Assert-QA ($merged[0].Status -eq 'Available' -and $merged[0].WindowsUpdateTitle -ceq $firmwareOffer.Title) "Matching firmware only, class '$class'."
        Assert-QA ($merged[1].Status -eq 'Review' -and $merged[1].WindowsUpdateTitle -eq '') "Unrelated firmware must not get a ghost offer."
        Assert-QA ($merged[2].Status -eq 'Available' -and $merged[2].WindowsUpdateTitle -ceq $driverOffer.Title) "Driver offer survives both offer orders."
        Assert-QA ($merged[3].Status -eq 'NoOffer' -and $merged[3].WindowsUpdateTitle -eq '') "Unrelated driver must not get a ghost offer."
        Assert-QA ($merged[0].InstalledVersion -ceq '1.0') 'Firmware package does not overwrite installed revision.'
    }
}
$unmatched=New-QAOffer 'Unmatched firmware' 'System' @('UEFI\RES_{33333333-3333-3333-3333-333333333333}')
$result=@(Invoke-QAMerge $rows @($unmatched))
Assert-QA ($result.Count -eq 5) 'Unmatched firmware appears only once as a separate offer.'
Assert-QA ($result[4].Kind -eq 'firmware' -and $result[4].WindowsUpdateTitle -ceq $unmatched.Title) 'Unmatched UEFI classification and title.'
Assert-QA (@($result[0..3] | Where-Object Status -eq 'Available').Count -eq 0) 'No false local match from unmatched firmware.'
$driver=New-QAOffer 'Shared driver' 'System' @($pci,$pci.ToLowerInvariant())
$duplicates=@((New-QARow 'Driver A' 'driver' @($pci)),(New-QARow 'Driver B' 'driver' @($pci)))
$result=@(Invoke-QAMerge $duplicates @($driver))
Assert-QA ($result.Count -eq 2) 'One offer can match two devices without duplicate offer rows.'
foreach ($row in $result) { Assert-QA ($row.WindowsUpdateTitle -ceq $driver.Title) 'Repeated IDs do not duplicate the title.' }
$partial=@(Invoke-QAMerge $rows @($driver) $false $true)
Assert-QA ($partial[2].Status -eq 'Available' -and $partial[3].Status -eq 'Review') 'Partial results retain confirmed offers, not negative claims.'
$cancelled=@(Invoke-QAMerge $rows @($driver) $false $false $true)
Assert-QA (@($cancelled | Where-Object Status -ne 'Review').Count -eq 0) 'Cancelled scan cannot claim availability or no offer.'

# Device identities: two identical models with identical hardware IDs are separate
# physical devices. Raw instance identifiers must never leave the inventory.
$module=Get-Module DeviceWatch.Inventory | Select-Object -First 1
$identityResult=& $module {
    function script:Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName,[string[]]$Property,[string]$Filter,[int]$OperationTimeoutSec)
        switch ($ClassName) {
            'Win32_ComputerSystem' { [pscustomobject]@{Manufacturer='System manufacturer';Model='System Product Name'} }
            'Win32_BaseBoard' { [pscustomobject]@{Manufacturer='ASUS';Product='Synthetic board'} }
            'Win32_PnPSignedDriver' { return }
            'Win32_PnPEntity' {
                foreach ($suffix in @('QA-PRIVATE-INSTANCE-A','QA-PRIVATE-INSTANCE-B')) {
                    [pscustomobject]@{
                        DeviceID=('USB\VID_1234&PID_5678\'+$suffix);Name='Synthetic identical device'
                        Manufacturer='Synthetic vendor';PNPClass='USB';HardwareID=@('USB\VID_1234&PID_5678')
                        CompatibleID=@('USB\Class_00');ConfigManagerErrorCode=0
                    }
                }
            }
            'Win32_BIOS' { [pscustomobject]@{Manufacturer='Synthetic firmware';SMBIOSBIOSVersion='1.0';ReleaseDate=[datetime]'2026-01-01'} }
            'Win32_DiskDrive' {
                foreach ($n in 0,1) {
                    [pscustomobject]@{Model='Synthetic disk';FirmwareRevision='1.0';Manufacturer='Synthetic vendor';PNPDeviceID=('SCSI\QA-PRIVATE-DISK-'+$n);Index=$n}
                }
            }
            default { throw 'Unexpected synthetic CIM query' }
        }
    }
    try {
        $key=[byte[]](1..32)
        $first=Get-DeviceWatchInventory -IdentityKey $key
        $again=Get-DeviceWatchInventory -IdentityKey $key
        $other=Get-DeviceWatchInventory -IdentityKey ([byte[]](2..33))
        $cancelled=Get-DeviceWatchInventory -IdentityKey $key -ProgressState @{CancelRequested=$true}
        [pscustomobject]@{First=$first;Again=$again;Other=$other;Cancelled=$cancelled}
    } finally { Remove-Item Function:script:Get-CimInstance -ErrorAction SilentlyContinue }
}
$drivers=@($identityResult.First.Items | Where-Object Kind -eq 'driver')
$diskRows=@($identityResult.First.Items | Where-Object Name -eq 'Synthetic disk firmware')
Assert-QA ($drivers.Count -eq 2 -and $drivers[0].Id -ne $drivers[1].Id) 'Identical physical devices retain distinct identities.'
Assert-QA ($diskRows.Count -eq 2 -and $diskRows[0].Id -ne $diskRows[1].Id) 'Identical storage devices retain distinct identities.'
$firstIds=@($drivers.Id | Sort-Object)
$againIds=@($identityResult.Again.Items | Where-Object Kind -eq 'driver' | ForEach-Object Id | Sort-Object)
$otherIds=@($identityResult.Other.Items | Where-Object Kind -eq 'driver' | ForEach-Object Id | Sort-Object)
Assert-QA (($firstIds -join ',') -ceq ($againIds -join ',')) 'Same local key yields stable physical device identities.'
Assert-QA (@($firstIds | Where-Object { $_ -in $otherIds }).Count -eq 0) 'Different local key changes the physical device identities.'
Assert-QA (($identityResult.First | ConvertTo-Json -Depth 8) -notmatch 'QA-PRIVATE-(INSTANCE|DISK)') 'Raw instance identifiers do not escape inventory.'
Assert-QA ($identityResult.First.SystemModel -ceq 'ASUS Synthetic board') 'Placeholder system identity falls back to baseboard.'
Assert-QA (@($identityResult.Cancelled.Items).Count -eq 0) 'Pre-cancelled inventory returns without querying hardware.'
$compatible=New-QAOffer 'Compatible driver' 'System' @('USB\Class_00')
$compatible.BrowseOnly=$false
$compatible | Add-Member NoteProperty DriverDate ([datetime]'2026-04-03')
$result=@(Invoke-QAMerge $drivers @($compatible))
Assert-QA ($result.Count -eq 2) 'Compatible offer can associate with multiple separate devices.'
foreach ($row in $result) {
    Assert-QA ($row.MatchDetails -match 'only a compatible ID') 'Compatible-only association is explicitly non-unique.'
    Assert-QA ($row.Status -eq 'Review' -and $row.StatusLabel -match 'Possible') 'Generic compatible-only offer is not a confirmed device update.'
    Assert-QA ($row.ActionTarget -ceq 'ms-settings:windowsupdate') 'Non-optional offer opens general Windows Update.'
    Assert-QA ($row.ReleaseNotes -match '2026-04-03') 'Offer date is displayed separately from version.'
}
Import-Module (Join-Path $root 'src\DeviceWatch.Providers.psm1') -Force
foreach ($pair in @(@('WD_BLACK SN850X','Western Digital'),@('WDS100T3X0E','Western Digital'),@('Micron_3400','Crucial'),@('CT1000P3SSD8','Crucial'))) {
    $item=New-QARow ($pair[0]+' firmware') 'firmware' @()
    $item.Provider='Storage manufacturer'
    $linked=@(Add-DeviceWatchSupportLinks -Items @($item) -SystemModel 'Synthetic PC')
    Assert-QA ($linked[0].SourceName -ceq $pair[1]) "Storage manufacturer recognition: $($pair[0])."
}
$audio=New-QARow 'Synthetic Audio Card CT4830' 'driver' @()
$audio.Provider='Synthetic audio maker'
$linked=@(Add-DeviceWatchSupportLinks -Items @($audio) -SystemModel 'Synthetic PC')
$audioSource=$linked[0].PSObject.Properties['SourceName']  # unrouted rows have no SourceName under StrictMode
Assert-QA ($null -eq $audioSource -or $audioSource.Value -ne 'Crucial') 'Non-storage CT token cannot trigger Crucial routing.'
Import-Module (Join-Path $root 'src\DeviceWatch.Core.psm1') -Force
$dir=Join-Path ([IO.Path]::GetTempPath()) ('dw-gpt-qa-'+[guid]::NewGuid().ToString('N'))
try {
    [void][IO.Directory]::CreateDirectory($dir)
    $pref=Join-Path $dir 'preferences.json'
    Write-DeviceWatchPreferences -Path $pref -IgnoredIds @('a'*64)
    Write-DeviceWatchPreferences -Path $pref -IgnoredIds @('b'*64)
    $read=Read-DeviceWatchPreferences -Path $pref
    Assert-QA (@($read.IgnoredIds).Count -eq 1 -and $read.IgnoredIds[0] -ceq ('b'*64)) 'Preference overwrite replaces, not appends.'
    Assert-QA (@(Get-ChildItem -LiteralPath $dir -Filter '*.tmp').Count -eq 0) 'Successful preference writes leave no temporary file.'
    [IO.File]::WriteAllText($pref,'not valid JSON')
    Assert-QA (@((Read-DeviceWatchPreferences -Path $pref).IgnoredIds).Count -eq 0) 'Corrupt preferences safely reset.'
    # An existing directory at the target makes the final move fail after creating a temp file.
    $bad=Join-Path $dir 'blocked.json'; [void][IO.Directory]::CreateDirectory($bad)
    $failed=$false
    try { Write-DeviceWatchPreferences -Path $bad -IgnoredIds @('a'*64) } catch { $failed=$true }
    Assert-QA $failed 'Impossible destination must report failure.'
    Assert-QA (@(Get-ChildItem -LiteralPath $dir -Filter '*.tmp').Count -eq 0) 'Failed preference write removes temporary file.'
} finally { if ([IO.Directory]::Exists($dir)) { [IO.Directory]::Delete($dir,$true) } }


# Synthetic WUA session, including job lifecycle. Does not instantiate a COM object.
function New-QAWuaSession([int]$Code,[hashtable]$State,[string]$Mode) {
    $offer=[pscustomobject]@{
        Identity=[pscustomobject]@{UpdateID='qa-wua-offer'};Title='Synthetic WUA offer'
        DriverClass='System';DriverHardwareID='PCI\VEN_1234&DEV_5678'
        WindowsDriverUpdateEntries=@([pscustomobject]@{DriverHardwareID='PCI\VEN_1234&DEV_1111'})
        DriverProvider='Synthetic vendor';DriverManufacturer='Synthetic vendor';DriverModel='Synthetic device'
        DriverVerDate=[datetime]'2026-04-03';BrowseOnly=$false;Description='Synthetic metadata'
    }
    $collection=[pscustomobject]@{Count=1;Rows=@($offer)}
    $collection | Add-Member ScriptMethod Item { param($i) $this.Rows[$i] }
    $job=[pscustomobject]@{IsCompleted=($Mode -eq 'Complete');Aborted=$false;Cleaned=$false}
    $job | Add-Member ScriptMethod RequestAbort { $this.Aborted=$true; $this.IsCompleted=$true }
    $job | Add-Member ScriptMethod CleanUp { $this.Cleaned=$true }
    $searcher=[pscustomobject]@{
        CanAutomaticallyUpgradeService=$true;Online=$false;Job=$job;Mode=$Mode;State=$State;Criteria=''
        Result=[pscustomobject]@{ResultCode=$Code;Updates=$collection;Warnings=@()}
    }
    $searcher | Add-Member ScriptMethod BeginSearch {
        param($criteria,$callback,$context)
        $this.Criteria=$criteria
        if ($this.Mode -eq 'Cancel') { $this.State.CancelRequested=$true }
        if ($this.Mode -eq 'Deadline') { $this.State.DeadlineUtc=[datetime]::UtcNow.AddSeconds(-1) }
        $this.Job
    }
    $searcher | Add-Member ScriptMethod EndSearch { param($job) $this.Result }
    $session=[pscustomobject]@{ClientApplicationID='';Searcher=$searcher}
    $session | Add-Member ScriptMethod CreateUpdateSearcher { $this.Searcher }
    $session
}
Import-Module (Join-Path $root 'src\DeviceWatch.Inventory.psm1') -Force
foreach ($code in 2,3,4) {
    $state=@{CancelRequested=$false}
    $session=New-QAWuaSession $code $state 'Complete'
    $factory={ $session }.GetNewClosure()
    $result=Search-DeviceWatchUpdates -ProgressState $state -SessionFactory $factory
    Assert-QA ($result.Success -eq ($code -eq 2) -and $result.Partial -eq ($code -eq 3)) "WUA result code $code preserves source confidence."
    Assert-QA ($session.Searcher.Job.Cleaned) 'Completed WUA job is cleaned up.'
    Assert-QA ($session.Searcher.Criteria -ceq "IsInstalled=0 and IsHidden=0 and Type='Driver'") 'Only applicable driver metadata search is issued.'
    if ($code -eq 2) {
        Assert-QA (@($result.Updates).Count -eq 1 -and $result.Updates[0].HardwareIds.Count -eq 2) 'Primary and additional WUA identifiers retained.'
        Assert-QA ($result.Updates[0].DriverDate -ceq '2026-04-03') 'WUA driver metadata date retained.'
    }
}
foreach ($mode in 'Cancel','Deadline') {
    $state=@{CancelRequested=$false;DeadlineUtc=[datetime]::UtcNow.AddMinutes(1)}
    $session=New-QAWuaSession 2 $state $mode
    $factory={ $session }.GetNewClosure()
    $result=Search-DeviceWatchUpdates -ProgressState $state -SessionFactory $factory
    Assert-QA (-not $result.Success -and @($result.Updates).Count -eq 0) "$mode cannot claim successful results."
    Assert-QA ($result.Cancelled -eq ($mode -eq 'Cancel') -and $result.TimedOut -eq ($mode -eq 'Deadline')) "$mode is distinguished from the other stop condition."
    Assert-QA ($session.Searcher.Job.Aborted) "$mode aborts the WUA job."
}
$pre=Search-DeviceWatchUpdates -ProgressState @{CancelRequested=$true} -SessionFactory { throw 'Factory must not run' }
Assert-QA ($pre.Cancelled -and -not $pre.Success) 'Pre-cancelled search is not started.'

Write-Host ("GPT QA PASS: {0} checks; synthetic data only." -f $script:checks)
