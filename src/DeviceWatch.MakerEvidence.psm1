# Read-only maker evidence primitives. Not an online adapter; parsers must be validated per vendor.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
function Get-DeviceWatchInstalledMakerApps {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string[]]$ExactNames,[Parameter(Mandatory=$true)][string[]]$ExactPublishers)
    Invoke-DWTapePoint -Kind 'installed-apps' -Key (@($ExactNames) -join '|') -Argument $PSBoundParameters -Live { param($a) Get-DWInstalledMakerAppsLive @a }
}
function Get-DWInstalledMakerAppsLive {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string[]]$ExactNames,[Parameter(Mandatory=$true)][string[]]$ExactPublishers)
    $results=New-Object 'System.Collections.Generic.List[object]'
    foreach ($hive in @([Microsoft.Win32.RegistryHive]::LocalMachine,[Microsoft.Win32.RegistryHive]::CurrentUser)) {
        foreach ($view in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)) {
            $base=$null;$uninstall=$null
            try {
                $base=[Microsoft.Win32.RegistryKey]::OpenBaseKey($hive,$view)
                $uninstall=$base.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
                if ($null -eq $uninstall) { continue }
                foreach ($name in $uninstall.GetSubKeyNames()) {
                    $entry=$null
                    try {
                        $entry=$uninstall.OpenSubKey($name);if ($null -eq $entry) { continue }
                        $display=[string]$entry.GetValue('DisplayName','');$publisher=[string]$entry.GetValue('Publisher','');$version=[string]$entry.GetValue('DisplayVersion','')
                        if ($display -notin $ExactNames -or $publisher -notin $ExactPublishers) { continue }
                        if ($version -notmatch '^\d{1,9}(\.\d{1,9}){1,3}$') { continue }
                        $results.Add([pscustomobject]@{Name=$display;Publisher=$publisher;Version=$version;Scope='MakerApp'})
                    } catch {} finally { if ($null -ne $entry) { $entry.Dispose() } }
                }
            } catch {} finally { if ($null -ne $uninstall) { $uninstall.Dispose() };if ($null -ne $base) { $base.Dispose() } }
        }
    }
    # Return only non-identifying app metadata. If multiple distinct versions exist, the caller must resolve ambiguity.
    return @($results.ToArray() | Sort-Object Name,Publisher,Version -Unique)
}
function Compare-DeviceWatchMakerEvidence {
    [CmdletBinding()]
    param([string]$Product,[string]$Scope,[string]$Installed,[string]$Published,[string]$SourceUrl,[string]$SourceDate,[string]$UpdateMethod,[bool]$IdentityConfirmed=$false,[bool]$ApplicabilityConfirmed=$false,[bool]$Complete=$false,[bool]$SourceSucceeded=$false)
    $result='CantCheck';$evidence='Unavailable';$reason='Source or product applicability could not be established.'
    if ($SourceSucceeded -and $IdentityConfirmed -and $ApplicabilityConfirmed -and $Complete -and $Installed -match '^\d{1,9}(\.\d{1,9}){1,3}$' -and $Published -match '^\d{1,9}(\.\d{1,9}){1,3}$') {
        $a=$null;$b=$null
        if ([version]::TryParse($Installed,[ref]$a) -and [version]::TryParse($Published,[ref]$b)) {
            # Normalize omitted build/revision to zero; only call this for a documented shared version scheme.
            $a=[version]::new($a.Major,$a.Minor,[Math]::Max(0,$a.Build),[Math]::Max(0,$a.Revision))
            $b=[version]::new($b.Major,$b.Minor,[Math]::Max(0,$b.Build),[Math]::Max(0,$b.Revision))
            if ($a -lt $b) { $result='UpdateAvailable';$evidence='Confirmed';$reason='A newer release exists for this exact component.' }
            elseif ($a -eq $b) { $result='UpToDate';$evidence='Current';$reason='Matches the latest verified release in this source.' }
            else { $reason='Installed version is newer than the published version; release channel could not be established.' }
        }
    }
    [pscustomobject]@{Product=$Product;Scope=$Scope;Installed=$Installed;Published=$Published;Result=$result;Evidence=$evidence;Reason=$reason;SourceUrl=$SourceUrl;SourceDate=$SourceDate;UpdateMethod=$UpdateMethod}
}
Export-ModuleMember -Function Get-DeviceWatchInstalledMakerApps,Compare-DeviceWatchMakerEvidence
