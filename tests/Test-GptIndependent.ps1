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
Write-Host ("GPT QA PASS: {0} checks; synthetic data only." -f $script:checks)
