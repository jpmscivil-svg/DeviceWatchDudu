# CLAUDE-AUTHORED (0.10): app settings kept on this PC only (%LOCALAPPDATA%\DeviceWatch\settings.json).
# Theme, list filters, detailed logging and devices the owner adds by hand. Never part of the repository or a log.
Set-StrictMode -Version 2.0
$script:Themes = @('System', 'Light', 'Dark')
$script:Filters = @('All', 'Updates', 'Unverified', 'UpToDate')
$script:ManualMakers = @('RME')   # makers whose official page DeviceWatch can check for a product name typed by hand
function Get-DeviceWatchSettingsPath {
    $root = if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }
    Join-Path $root 'DeviceWatch\settings.json'
}
function Get-DWSettingValue($o, [string]$n, $d) { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function Get-DeviceWatchManualMakers { $script:ManualMakers }
function Test-DWManualDevice($d) {
    # A hand-added device: a supported maker, a plain product name and a plain version. Nothing else is kept.
    if ($null -eq $d) { return $false }
    $maker = [string](Get-DWSettingValue $d 'Maker' ''); $product = [string](Get-DWSettingValue $d 'Product' ''); $ver = [string](Get-DWSettingValue $d 'InstalledVersion' '')
    # 0.10 (owner feedback): any maker may be added. RME firmware is checked; other makers are listed so the owner can
    # keep track (and look them up), and their version may be left empty.
    $checked = $maker -in $script:ManualMakers
    $makerOk = $checked -or $maker -match '^[A-Za-z0-9][A-Za-z0-9 &.,+\-()]{1,40}$'
    $verOk = $ver -match '^\d{1,4}(\.\d{1,6}){0,3}$' -or (-not $checked -and -not $ver)
    return ($makerOk -and $product -match '^[A-Za-z0-9][A-Za-z0-9 +.\-/()]{1,60}$' -and $verOk -and [string](Get-DWSettingValue $d 'Id' '') -match '^[0-9a-f]{32}$')
}
function Test-DWSettingLabel($l) {
    # A device label ("This is..."): local card key, maker, model, optional https page. Same rules as Labels.psm1.
    $t = '^[A-Za-z0-9][A-Za-z0-9 +.\-/()&]{0,59}$'
    return ($null -ne $l -and [string](Get-DWSettingValue $l 'Key' '') -match '^[0-9a-f]{64}$' -and [string](Get-DWSettingValue $l 'Maker' '') -match $t -and [string](Get-DWSettingValue $l 'Model' '') -match $t -and ([string](Get-DWSettingValue $l 'Url' '') -eq '' -or [string](Get-DWSettingValue $l 'Url' '') -match '^https://[A-Za-z0-9.\-]+(/[^\s"''<>]*)?$'))
}
$script:SoftwareGroupNames = @('Runtimes & components', 'Drivers & hardware tools', 'Audio & music', 'Browsers', 'Games & launchers', 'Development tools', 'Office & productivity', 'Security', 'Media & creativity', 'Communication', 'Utilities', 'Other')
function Get-DeviceWatchSoftwareGroupNames { $script:SoftwareGroupNames }
function New-DeviceWatchManualDevice {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Maker, [Parameter(Mandatory = $true)][string]$Product, [string]$InstalledVersion = '')
    $d = [pscustomobject]@{ Id = [guid]::NewGuid().ToString('N'); Maker = $Maker.Trim(); Product = ($Product.Trim() -replace '\s+', ' '); InstalledVersion = $InstalledVersion.Trim(); Scope = 'Firmware'; AddedAt = [datetime]::UtcNow.ToString('yyyy-MM-dd') }
    if (-not (Test-DWManualDevice $d)) { throw $(if ($Maker.Trim() -in $script:ManualMakers) { 'Enter the product name (letters, digits, spaces, + . - / ( )) and the firmware version as numbers and dots, such as 3.0.7.' } else { 'Enter the maker and product name (letters, digits, spaces and simple punctuation); the version is optional, numbers and dots only.' }) }
    $d
}
function Get-DeviceWatchSettings {
    [CmdletBinding()]
    param([string]$Path = (Get-DeviceWatchSettingsPath))
    $s = $null
    if (Test-Path -LiteralPath $Path -PathType Leaf) { try { $s = [IO.File]::ReadAllText($Path) | ConvertFrom-Json } catch { $s = $null } }
    $theme = [string](Get-DWSettingValue $s 'Theme' 'System'); if ($theme -notin $script:Themes) { $theme = 'System' }
    $filter = [string](Get-DWSettingValue $s 'StatusFilter' 'All'); if ($filter -notin $script:Filters) { $filter = 'All' }
    $manual = @(@(Get-DWSettingValue $s 'ManualDevices' @()) | Where-Object { Test-DWManualDevice $_ } | ForEach-Object { [pscustomobject]@{ Id = [string]$_.Id; Maker = [string]$_.Maker; Product = [string]$_.Product; InstalledVersion = [string]$_.InstalledVersion; Scope = 'Firmware'; AddedAt = [string](Get-DWSettingValue $_ 'AddedAt' '') } })
    $labels = @(@(Get-DWSettingValue $s 'Labels' @()) | Where-Object { Test-DWSettingLabel $_ } | ForEach-Object { [pscustomobject]@{ Key = [string]$_.Key; Maker = [string]$_.Maker; Model = [string]$_.Model; Url = [string](Get-DWSettingValue $_ 'Url' ''); UrlOfficial = [bool](Get-DWSettingValue $_ 'UrlOfficial' $false); ModelConfirmed = [bool](Get-DWSettingValue $_ 'ModelConfirmed' $false); MakerConfirmed = [bool](Get-DWSettingValue $_ 'MakerConfirmed' $false); Evidence = [string](Get-DWSettingValue $_ 'Evidence' ''); Date = [string](Get-DWSettingValue $_ 'Date' '') } })
    $groups = @{}; $sg = Get-DWSettingValue $s 'SoftwareGroups' $null
    if ($null -ne $sg) { foreach ($pp in $sg.PSObject.Properties) { if ([string]$pp.Value -in $script:SoftwareGroupNames -and $pp.Name.Length -le 200) { $groups[$pp.Name] = [string]$pp.Value } } }
    [pscustomobject]@{
        Labels = $labels
        SoftwareGroups = $groups
        Theme = $theme
        StatusFilter = $filter
        HideUpToDate = [bool](Get-DWSettingValue $s 'HideUpToDate' $false)
        RunningGroupBy = $(if ([string](Get-DWSettingValue $s 'RunningGroupBy' 'Maker') -eq 'Type') { 'Type' } else { 'Maker' })
        DetailedLog = [bool](Get-DWSettingValue $s 'DetailedLog' $false)
        ManualDevices = $manual
    }
}
function Save-DeviceWatchSettings {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Settings, [string]$Path = (Get-DeviceWatchSettingsPath))
    $clean = [ordered]@{
        Theme = $(if ([string]$Settings.Theme -in $script:Themes) { [string]$Settings.Theme } else { 'System' })
        StatusFilter = $(if ([string]$Settings.StatusFilter -in $script:Filters) { [string]$Settings.StatusFilter } else { 'All' })
        HideUpToDate = [bool]$Settings.HideUpToDate
        RunningGroupBy = $(if ($Settings.PSObject.Properties['RunningGroupBy'] -and [string]$Settings.RunningGroupBy -eq 'Type') { 'Type' } else { 'Maker' })
        DetailedLog = [bool]$Settings.DetailedLog
        ManualDevices = @(@($Settings.ManualDevices) | Where-Object { Test-DWManualDevice $_ })
        Labels = @(@($(if ($Settings.PSObject.Properties['Labels']) { $Settings.Labels } else { @() })) | Where-Object { Test-DWSettingLabel $_ })
        SoftwareGroups = $(
            $g = [ordered]@{}; $src = if ($Settings.PSObject.Properties['SoftwareGroups'] -and $Settings.SoftwareGroups -is [Collections.IDictionary]) { $Settings.SoftwareGroups } else { @{} }
            foreach ($k in @($src.Keys | Sort-Object)) { if ([string]$src[$k] -in $script:SoftwareGroupNames -and ([string]$k).Length -le 200) { $g[[string]$k] = [string]$src[$k] } }
            $g)
    }
    $dir = Split-Path -Parent $Path; if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $clean -Depth 5), (New-Object Text.UTF8Encoding $false))
        if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($tmp, $Path, [NullString]::Value) } else { [IO.File]::Move($tmp, $Path) }   # NullString: PowerShell turns $null into an empty string, which File.Replace rejects
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
}
Export-ModuleMember -Function Get-DeviceWatchSoftwareGroupNames, Test-DWSettingLabel, Get-DeviceWatchSettingsPath, Get-DeviceWatchSettings, Save-DeviceWatchSettings, New-DeviceWatchManualDevice, Test-DWManualDevice, Get-DeviceWatchManualMakers
