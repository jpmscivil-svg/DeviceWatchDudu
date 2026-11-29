[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$script:checks = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:checks++
    if (-not $Condition) { throw "FAILED: $Message" }
}
function Assert-Equal {
    param($Actual, $Expected, [string]$Message)
    Assert-True ($Actual -eq $Expected) $Message
}
$scripts = @(Get-ChildItem -LiteralPath $projectRoot -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') })
Assert-True ($scripts.Count -ge 4) 'Expected application scripts are present.'
foreach ($scriptFile in $scripts) {
    $parseTokens = $null; $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($scriptFile.FullName, [ref]$parseTokens, [ref]$parseErrors)
    Assert-Equal (@($parseErrors).Count) 0 ("PowerShell syntax: " + $scriptFile.Name)
}
Import-Module (Join-Path $projectRoot 'src\DeviceWatch.Inventory.psm1') -Force
Import-Module (Join-Path $projectRoot 'src\DeviceWatch.Providers.psm1') -Force
Import-Module (Join-Path $projectRoot 'src\DeviceWatch.Core.psm1') -Force
$hardwareId = 'PCI\VEN_1234&DEV_5678&SUBSYS_00001234'
Assert-True (Test-DeviceWatchHardwareMatch -HardwareIds @($hardwareId) -CandidateHardwareId $hardwareId.ToLowerInvariant()) 'Hardware IDs match case-insensitively.'
Assert-True (-not (Test-DeviceWatchHardwareMatch -HardwareIds @($hardwareId) -CandidateHardwareId 'PCI\VEN_1234&DEV_5678')) 'A shorter hardware ID is not an exact match.'
Assert-True (-not (Test-DeviceWatchHardwareMatch -HardwareIds @($hardwareId) -CandidateHardwareId ($hardwareId + '&REV_01'))) 'A longer hardware ID is not an exact match.'
Assert-True (-not (Test-DeviceWatchHardwareMatch -HardwareIds @() -CandidateHardwareId $hardwareId)) 'Missing identifiers cannot match.'
function New-SyntheticItem {
    param([string]$Kind = 'driver')
    [pscustomobject]@{
        Id = ('a' * 64); Name = 'Synthetic test device'; Kind = $Kind
        InstalledVersion = '1.0.0'; AvailableVersion = 'Not verified'
        Status = 'Review'; StatusLabel = 'Needs checking'; Provider = 'Synthetic vendor'
        Description = 'Synthetic fixture only'; MatchDetails = ''; Cost = 'Check publisher'
        SourceName = ''; SourceUrl = ''; ActionLabel = ''; ActionTarget = ''
        ReleaseNotes = ''; Method = ''; CheckedAt = $null; WindowsUpdateTitle = ''
        PrivateHardwareIds = @($hardwareId)
    }
}
$offer = [pscustomobject]@{
    Id = '11111111-1111-1111-1111-111111111111'; Title = 'Synthetic driver offer'
    DriverClass = 'System'; HardwareIds = @($hardwareId); Provider = 'Synthetic vendor'
    Manufacturer = 'Synthetic vendor'; Model = 'Synthetic test device'
    DriverDate = [datetime]'2026-01-01'; BrowseOnly = $true; ReleaseNotes = 'Synthetic notes'
}
function New-SyntheticScan {
    param([bool]$Success = $true, [object[]]$Updates = @(), [bool]$Cancelled = $false, [bool]$Partial = $false)
    [pscustomobject]@{ Success=$Success; Partial=$Partial; Cancelled=$Cancelled; Updates=@($Updates); Notices=@(); CheckedAt=[datetime]'2026-01-02' }
}
$merged = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem)) -ScanResult (New-SyntheticScan -Updates @($offer)))
Assert-Equal $merged.Count 1 'An exact hardware match does not create a duplicate offer row.'
Assert-Equal $merged[0].InstalledVersion '1.0.0' 'An offered update does not replace the installed version.'
Assert-Equal $merged[0].WindowsUpdateTitle $offer.Title 'The original Windows offer title is retained.'
Assert-True ($merged[0].AvailableVersion -ne '2026-01-01') 'A driver date is not invented as a release version.'
$empty = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem)) -ScanResult (New-SyntheticScan))
Assert-Equal $empty[0].Status 'NoOffer' 'A successful empty driver check is scoped to no Windows offer.'
$failed = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem)) -ScanResult (New-SyntheticScan -Success $false -Updates @($offer)))
Assert-Equal $failed[0].Status 'Review' 'A failed source cannot claim a verified update or current driver.'
$partial = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem)) -ScanResult (New-SyntheticScan -Success $false -Partial $true -Updates @($offer)))
Assert-Equal $partial[0].Status 'Available' 'An explicitly partial result can retain a reported offer without claiming full coverage.'
$cancelled = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem)) -ScanResult (New-SyntheticScan -Success $false -Cancelled $true))
Assert-Equal $cancelled[0].Status 'Review' 'A cancelled check cannot claim no available update.'
$firmware = @(Merge-DeviceWatchUpdates -Items @((New-SyntheticItem -Kind 'firmware')) -ScanResult (New-SyntheticScan))
Assert-Equal $firmware[0].Status 'Review' 'No Windows offer does not verify latest manufacturer firmware.'
Assert-Equal (Compare-DeviceWatchVersion '1.9' '1.10') -1 'Numeric components are not compared lexicographically.'
Assert-Equal (Compare-DeviceWatchVersion 'v1.2' '1.2.0.0') 0 'Leading v and trailing zero components compare equally.'
Assert-Equal (Compare-DeviceWatchVersion '2.0' '1.99') 1 'A newer local version is not classified as outdated.'
foreach ($invalidVersion in @('', '1.2-beta', 'release-2', '1.2.3.4.5', '-1.2')) {
    Assert-True ($null -eq (Compare-DeviceWatchVersion $invalidVersion '2.0')) 'Ambiguous versions remain unverified.'
}
Assert-True (Test-DeviceWatchActionTarget 'https://github.com/Rem0o/FanControl.Releases/releases') 'An official release page is permitted.'
Assert-True (Test-DeviceWatchActionTarget 'ms-settings:windowsupdate') 'Windows Update settings action is permitted.'
Assert-True (Test-DeviceWatchActionTarget 'ms-settings:windowsupdate-optionalupdates') 'Optional update settings action is permitted.'
foreach ($unsafeTarget in @(
    'http://github.com/Rem0o/FanControl.Releases','https://github.com.example.invalid/releases',
    'https://github.com@example.invalid/releases','https://user:password@github.com/releases',
    'https://github.com:444/releases','https://github.com/releases?serial=TEST-ONLY-SERIAL',
    'https://github.com/releases#fragment','file:///C:/Synthetic/utility.exe','javascript:alert(1)',
    'ms-settings:windowsupdate?extra=1','ms-settings:appsfeatures','https://example.invalid/driver.exe'
)) { Assert-True (-not (Test-DeviceWatchActionTarget $unsafeTarget)) 'Unsafe or identifier-bearing targets are rejected.' }
$testDirectory = Join-Path $projectRoot ('artifacts\tests-' + [guid]::NewGuid().ToString('N'))
$preferencePath = Join-Path $testDirectory 'preferences.json'
try {
    $null = New-Item -ItemType Directory -Path $testDirectory -Force
    $validId = 'b' * 64
    Write-DeviceWatchPreferences -IgnoredIds @($validId,$validId,'TEST-ONLY-SERIAL','C:\Synthetic\Utility.exe','https://example.invalid/?serial=TEST-ONLY-SERIAL') -Path $preferencePath
    $saved = Read-DeviceWatchPreferences -Path $preferencePath
    Assert-Equal (@($saved.IgnoredIds).Count) 1 'Only unique valid hashed identities persist.'
    Assert-Equal $saved.IgnoredIds[0] $validId 'The valid ignore preference survives a round trip.'
    Assert-True ([IO.File]::ReadAllText($preferencePath) -notmatch 'TEST-ONLY-SERIAL|Synthetic|example\.invalid') 'Private inputs are omitted from preferences.'
} finally {
    if (Test-Path -LiteralPath $preferencePath) { Remove-Item -LiteralPath $preferencePath -Force }
    if (Test-Path -LiteralPath $testDirectory) { Remove-Item -LiteralPath $testDirectory -Force }
}
$inventoryModule = Get-Module DeviceWatch.Inventory | Select-Object -First 1
$syntheticInventory = & $inventoryModule {
    function script:Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName,[string[]]$Property,[string]$Filter,[string]$Namespace,[int]$OperationTimeoutSec)
        $instanceId = 'PCI\VEN_1234&DEV_5678\TEST-ONLY-SERIAL'
        switch ($ClassName) {
            'Win32_ComputerSystem' { [pscustomobject]@{ Manufacturer='Synthetic vendor'; Model='Synthetic PC'; Name='TEST-ONLY-HOST'; UserName='TEST-ONLY-USER' } }
            'Win32_PnPSignedDriver' { [pscustomobject]@{ DeviceID=$instanceId; DeviceName='Synthetic audio'; DeviceClass='MEDIA'; DriverVersion='1.0'; DriverDate=[datetime]'2026-01-01'; DriverProviderName='Synthetic vendor'; Manufacturer='Synthetic vendor'; InfName='synthetic.inf'; IsSigned=$true; SerialNumber='TEST-ONLY-SERIAL' } }
            'Win32_PnPEntity' { [pscustomobject]@{ DeviceID=$instanceId; Name='Synthetic audio'; Manufacturer='Synthetic vendor'; PNPClass='MEDIA'; HardwareID=@('PCI\VEN_1234&DEV_5678'); CompatibleID=@('PCI\VEN_1234'); ConfigManagerErrorCode=0 } }
            'Win32_BIOS' { [pscustomobject]@{ Manufacturer='Synthetic vendor'; SMBIOSBIOSVersion='TEST01'; ReleaseDate=[datetime]'2026-01-01'; SerialNumber='TEST-ONLY-SERIAL' } }
            'Win32_DiskDrive' { [pscustomobject]@{ Model='Synthetic SSD'; FirmwareRevision='TEST02'; Manufacturer='Synthetic vendor'; SerialNumber='TEST-ONLY-SERIAL'; PNPDeviceID=$instanceId } }
            default { throw 'Unexpected inventory query in synthetic test.' }
        }
    }
    try { Get-DeviceWatchInventory }
    finally { Remove-Item -Path Function:script:Get-CimInstance -ErrorAction SilentlyContinue }
}
Assert-True (@($syntheticInventory.Items).Count -ge 3) 'Synthetic drivers and firmware are discovered.'
Assert-True (($syntheticInventory | ConvertTo-Json -Depth 8) -notmatch 'TEST-ONLY-SERIAL|TEST-ONLY-HOST|TEST-ONLY-USER') 'Private instance and account fields do not escape inventory projection.'
foreach ($item in $syntheticInventory.Items) {
    Assert-True ($item.Id -match '^[a-f0-9]{64}$') 'Inventory identities are public-identity hashes.'
    foreach ($privateField in @('SerialNumber','ServiceTag','UUID','UserName','ComputerName','DeviceID','PNPDeviceID','FilePath')) {
        Assert-True ($privateField -notin $item.PSObject.Properties.Name) 'Row schema omits private fields.'
    }
}
# A PC manufacturer's name must not override the maker of a separately attached disk.
$disk = New-SyntheticItem -Kind 'firmware'; $disk.Name='Samsung example SSD firmware'; $disk.Provider='Storage manufacturer'
$linked = @(Add-DeviceWatchSupportLinks -Items @($disk) -SystemModel 'Dell example PC')
Assert-Equal $linked[0].SourceName 'Samsung' 'SSD support is not incorrectly routed to the PC maker.'
$providerModule = Get-Module DeviceWatch.Providers | Select-Object -First 1
function Invoke-SyntheticUtilityCheck {
    param([string]$Mode)
    & $providerModule {
        param($Mode)
        $script:DWTestMode = $Mode
        $script:DWTestUris = New-Object 'System.Collections.Generic.List[string]'
        function script:Invoke-RestMethod {
            [CmdletBinding()]
            param([string]$Uri,[string]$Method,[hashtable]$Headers,[int]$TimeoutSec)
            $script:DWTestUris.Add($Uri)
            if ($script:DWTestMode -eq 'Failure') { throw 'TEST-ONLY-SERIAL C:\Synthetic\private.exe' }
            $release = [pscustomobject]@{ tag_name='V2.0'; draft=$false; prerelease=$false; body='Synthetic notes' }
            if ($script:DWTestMode -eq 'Prerelease') { $release.prerelease=$true }
            if ($script:DWTestMode -eq 'Draft') { $release.draft=$true }
            if ($script:DWTestMode -eq 'BadTag') { $release.tag_name='V2.0-beta' }
            return $release
        }
        try {
            $rows = @(foreach ($version in @('1.0','2.0.0','3.0','Unknown')) {
                $row = New-DWUtility (Get-DWProfile 'Fan Control') 'Fan Control' $version 'Synthetic fixture'
                $row.AvailableVersion='9.9'; $row.ReleaseNotes='STALE-NOTES'; $row.Status='Current'
                $row
            })
            $report = Update-DeviceWatchUtilities -Items $rows -ProgressState @{} -TimeoutSeconds 1
            [pscustomobject]@{ Report=$report; Uris=@($script:DWTestUris.ToArray()) }
        } finally {
            Remove-Item -Path Function:script:Invoke-RestMethod -ErrorAction SilentlyContinue
            Remove-Variable -Name DWTestMode,DWTestUris -Scope Script -ErrorAction SilentlyContinue
        }
    } $Mode
}
$success = Invoke-SyntheticUtilityCheck 'Success'
Assert-Equal $success.Report.Items[0].Status 'Available' 'A newer official stable release is available.'
Assert-Equal $success.Report.Items[1].Status 'Current' 'Equal normalized utility versions are current.'
Assert-Equal $success.Report.Items[2].Status 'Review' 'A newer local utility version needs review.'
Assert-Equal $success.Report.Items[3].Status 'Review' 'Unknown installed versions need review.'
Assert-Equal $success.Uris.Count 1 'One official response is reused within a scan.'
Assert-Equal $success.Uris[0] 'https://api.github.com/repos/Rem0o/FanControl.Releases/releases/latest' 'Only the static public endpoint is requested.'
Assert-Equal $success.Report.Items[0].AvailableVersion '2.0' 'The verified release tag supplies the available version.'
foreach ($mode in @('Failure','Prerelease','Draft','BadTag')) {
    $rejected = Invoke-SyntheticUtilityCheck $mode
    Assert-Equal $rejected.Report.Notices.Count 1 'Repeated failures produce one sanitized notice.'
    foreach ($row in $rejected.Report.Items) {
        Assert-Equal $row.Status 'Review' 'Failed or unstable releases cannot claim current or available.'
        Assert-Equal $row.AvailableVersion 'Not verified' 'Rejected checks clear stale versions.'
        Assert-Equal $row.ReleaseNotes '' 'Rejected checks clear stale notes.'
    }
    Assert-True (($rejected.Report | ConvertTo-Json -Depth 8) -notmatch 'TEST-ONLY-SERIAL|private\.exe|STALE-NOTES') 'Failures do not disclose details or retain stale notes.'
}
Write-Host ("PASS: {0} checks; synthetic data only, no live scan or update requests." -f $script:checks)

# Independent adversarial QA must pass; an assertion throws and fails the Windows CI step.
$independentQA = Join-Path $PSScriptRoot 'Test-GptIndependent.ps1'
if (-not (Test-Path -LiteralPath $independentQA -PathType Leaf)) { throw 'Independent GPT QA suite is missing.' }
& $independentQA
