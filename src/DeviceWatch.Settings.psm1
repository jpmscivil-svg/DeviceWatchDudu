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
    return ($maker -in $script:ManualMakers -and $product -match '^[A-Za-z0-9][A-Za-z0-9 +.\-/()]{1,60}$' -and $ver -match '^\d{1,4}(\.\d{1,6}){0,3}$' -and [string](Get-DWSettingValue $d 'Id' '') -match '^[0-9a-f]{32}$')
}
function New-DeviceWatchManualDevice {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Maker, [Parameter(Mandatory = $true)][string]$Product, [Parameter(Mandatory = $true)][string]$InstalledVersion)
    $d = [pscustomobject]@{ Id = [guid]::NewGuid().ToString('N'); Maker = $Maker.Trim(); Product = ($Product.Trim() -replace '\s+', ' '); InstalledVersion = $InstalledVersion.Trim(); Scope = 'Firmware'; AddedAt = [datetime]::UtcNow.ToString('yyyy-MM-dd') }
    if (-not (Test-DWManualDevice $d)) { throw 'Use a supported maker, a product name (letters, digits, spaces, + . - / ( )) and a version made of numbers and dots, such as 3.0.7.' }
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
    [pscustomobject]@{
        Theme = $theme
        StatusFilter = $filter
        HideUpToDate = [bool](Get-DWSettingValue $s 'HideUpToDate' $false)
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
        DetailedLog = [bool]$Settings.DetailedLog
        ManualDevices = @(@($Settings.ManualDevices) | Where-Object { Test-DWManualDevice $_ })
    }
    $dir = Split-Path -Parent $Path; if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $clean -Depth 5), (New-Object Text.UTF8Encoding $false))
        if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($tmp, $Path, $null) } else { [IO.File]::Move($tmp, $Path) }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
}
Export-ModuleMember -Function Get-DeviceWatchSettingsPath, Get-DeviceWatchSettings, Save-DeviceWatchSettings, New-DeviceWatchManualDevice, Test-DWManualDevice, Get-DeviceWatchManualMakers
