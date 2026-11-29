# GPT phase-1 model prototype for DeviceWatch 0.6.0 (Windows PowerShell 5.1).
# Consumes evidence from the existing engine; does not contact devices or publishers.
Set-StrictMode -Version 2.0
function Get-DWPhysicalValue($Object,[string]$Name,$Default=$null) {
    if ($null -ne $Object) { $p=$Object.PSObject.Properties[$Name]; if ($null -ne $p -and $null -ne $p.Value) { return $p.Value } }
    return $Default
}
function Get-DWPhysicalKey {
    param($Row)
    $id=[string](Get-DWPhysicalValue $Row 'Id' '')
    if (-not $id) { throw 'A component needs a stable opaque identity.' }
    # PhysicalKey must already be a locally keyed hash of an actual container identity.
    # Never merge by model, VID/PID, display name, firmware or driver version alone.
    $key=[string](Get-DWPhysicalValue $Row 'PhysicalKey' '')
    if ($key -cmatch '^[0-9a-f]{64}$') { return 'container:'+ $key }
    return 'component:'+ $id
}
function Test-DWInternalComponent {
    param($Row)
    if ([string](Get-DWPhysicalValue $Row 'Kind') -in @('firmware','utility')) { return $false }
    if ([string](Get-DWPhysicalValue $Row 'Method') -eq 'Windows Update offer; local row unmatched') { return $false }
    $provider=[string](Get-DWPhysicalValue $Row 'Provider' '')
    $name=[string](Get-DWPhysicalValue $Row 'Name' '')
    $class=[string](Get-DWPhysicalValue $Row 'PnpClass' '')
    $enum=[string](Get-DWPhysicalValue $Row 'Enumerator' '')
    if ([bool](Get-DWPhysicalValue $Row 'HasProblem' $false)) { return $false }
    if ($class -eq 'Processor') { return $true } # CPU package summary belongs in PC specifications; retain real offers.
    if ($class -in @('SoftwareDevice','SoftwareComponent','Volume','VolumeSnapshot','AudioEndpoint','Extension')) { return $true }
    if ($enum -in @('SWD','ROOT') -and $class -in @('System','SoftwareDevice','SoftwareComponent','Net')) { return $true }
    if ($class -in @('System','ACPI','Computer','USB') -and $name -match '^(PCI (Express )?(Root Port|Root Complex|Bridge|standard PCI-to-PCI bridge)|System timer|High precision event timer|Microsoft ACPI-Compliant System|ACPI (Fixed Feature Button|Thermal Zone)|USB Root Hub|SMBus Controller|System Management Bus Controller)\b') { return $true }
    return $false
}
function New-DWComponentFinding {
    param($Row)
    $e=[string](Get-DWPhysicalValue $Row 'Evidence' 'Unchecked')
    $st=[string](Get-DWPhysicalValue $Row 'Status' '')
    $defaultScope=switch ([string](Get-DWPhysicalValue $Row 'Kind' 'driver')) { 'firmware' {'Firmware'}; 'utility' {'MakerApp'}; default {'Driver'} }
    $scope=[string](Get-DWPhysicalValue $Row 'VersionScope' $defaultScope)
    $reason=[string](Get-DWPhysicalValue $Row 'MatchDetails' '')
    # Unsupported requires affirmative vendor evidence, not a failed search or absent entry.
    $unsupported=([bool](Get-DWPhysicalValue $Row 'VendorEndOfSupportVerified' $false))
    $result='CantCheck'
    if ($st -eq 'Available' -and $e -eq 'Confirmed') { $result='UpdateAvailable' }
    elseif ($st -eq 'Current' -and $e -eq 'Current') { $result='UpToDate' }
    elseif ($unsupported) { $result='Unsupported' }
    if (-not $reason) { $reason=if ($e -eq 'Possible') {'A candidate exists but applicability is not established.'} elseif ($e -eq 'Unchecked') {'No publisher check has been completed.'} else {'The source could not establish the answer.'} }
    [pscustomobject]@{ComponentId=[string]$Row.Id; Scope=$scope; Result=$result; Evidence=$e; Reason=$reason; Row=$Row}
}
function ConvertTo-DeviceWatchPhysicalView {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Rows=@(),[switch]$ShowInternal)
    $groups=[ordered]@{}
    $seen=@{}
    foreach ($r in $Rows) {
        if ($null -eq $r) { continue }
        $id=[string](Get-DWPhysicalValue $r 'Id' '')
        if ($seen.ContainsKey($id)) { throw 'Duplicate component identity in input; resolve before projection.' }
        $seen[$id]=$true
        $key=Get-DWPhysicalKey $r
        if (-not $groups.Contains($key)) { $groups[$key]=New-Object 'System.Collections.Generic.List[object]' }
        $groups[$key].Add($r)
    }
    foreach ($key in $groups.Keys) {
        $parts=$groups[$key].ToArray()
        $external=@($parts | Where-Object { -not (Test-DWInternalComponent $_) })
        $internal=($external.Count -eq 0)
        $findings=@(foreach ($part in $parts) { New-DWComponentFinding $part })
        $actions=@($findings | Where-Object Result -eq 'UpdateAvailable')
        # Do not lose applicable Windows offers for hidden infrastructure.
        if ($internal -and -not $ShowInternal -and $actions.Count -eq 0) { continue }
        $connected=@($parts | ForEach-Object { [string](Get-DWPhysicalValue $_ 'ConnectionState' 'Unknown') })
        $offline=($connected.Count -gt 0 -and @($connected | Where-Object { $_ -ne 'Disconnected' }).Count -eq 0)
        $named=@($external | Where-Object { [string](Get-DWPhysicalValue $_ 'Name' '') -notmatch '^(USB (Input|Composite|Audio) Device|HID[- ]compliant|Generic|Unknown|Unnamed)' })
        $lead=if ($named.Count -gt 0) { $named[0] } elseif ($external.Count -gt 0) { $external[0] } else { $parts[0] }
        $names=@($parts | ForEach-Object { [string](Get-DWPhysicalValue $_ 'PhysicalName' '') } | Where-Object { $_ } | Select-Object -Unique)
        $name=if ($names.Count -eq 1) { $names[0] } else { [string](Get-DWPhysicalValue $lead 'Name' 'Unknown device') }
        # Only meaningful components participate in current/unsupported roll-up.
        # Internal components with real offers remain actionable. An app version is not firmware evidence.
        $relevant=@($findings | Where-Object { -not (Test-DWInternalComponent $_.Row) -or $_.Result -eq 'UpdateAvailable' })
        # A device made only of built-in components (shown with ShowInternal) is judged on those components.
        if ($relevant.Count -eq 0) { $relevant=$findings }
        $result='CantCheck'
        if (-not $offline -and $actions.Count -gt 0) { $result='UpdateAvailable' }
        elseif (-not $offline -and $relevant.Count -gt 0 -and @($relevant | Where-Object { $_.Result -ne 'UpToDate' }).Count -eq 0) { $result='UpToDate' }
        elseif (-not $offline -and $relevant.Count -gt 0 -and @($relevant | Where-Object { $_.Result -ne 'Unsupported' }).Count -eq 0) { $result='Unsupported' }
        $reason=if ($offline) {'Not connected; excluded from active device counts. Manage old pairings in Windows Bluetooth settings.'} elseif ($result -eq 'UpdateAvailable') { [string]$actions.Count+' confirmed component update(s).' } elseif ($result -eq 'UpToDate') {'All relevant component checks report current within their checked sources.'} elseif ($result -eq 'Unsupported') {'Manufacturer end-of-support evidence exists for all relevant components.'} else { (@($relevant | Where-Object Result -eq 'CantCheck' | ForEach-Object Reason | Select-Object -Unique) -join ' ') }
        if (-not $reason) { $reason=(@($findings | Where-Object Result -eq 'CantCheck' | ForEach-Object Reason | Select-Object -Unique) -join ' ') }
        if (-not $reason -and $result -eq 'CantCheck' -and -not $offline) { $reason='Its components disagree: some are up to date and others are no longer supported by the maker, so the device as a whole is neither.' }
        if (-not $reason) { $reason='Not every relevant component could be verified.' }
        # Findings and Actions are retained; UI must select an individual action, not the arbitrary lead row.
        if ($offline) { $actions=@() }
        [pscustomobject]@{Id=$key;Name=$name;Result=$result;Reason=$reason;ConnectionState=$(if ($offline) {'Disconnected'} elseif ($connected -contains 'Connected') {'Connected'} else {'Unknown'});Counted=(-not $offline -and -not $internal);Internal=$internal;Components=$parts;Findings=$findings;Actions=$actions}
    }
}
Export-ModuleMember -Function ConvertTo-DeviceWatchPhysicalView,Test-DWInternalComponent,New-DWComponentFinding
