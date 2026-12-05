# CLAUDE-AUTHORED (0.10): one place for the application version shown in the window, the log and diagnostics.
# The portable package writes build-info.txt (version|label|commit) next to the app; a source checkout has none.
Set-StrictMode -Version 2.0
$script:AppVersion = '0.10.0'
function Get-DeviceWatchVersion {
    [CmdletBinding()]
    param([string]$AppRoot = (Split-Path -Parent $PSScriptRoot))
    $label = 'source'; $commit = ''; $version = $script:AppVersion
    $info = Join-Path $AppRoot 'build-info.txt'
    if (Test-Path -LiteralPath $info -PathType Leaf) {
        try {
            $parts = ([IO.File]::ReadAllText($info)).Trim().Split('|')
            if ($parts.Count -ge 3 -and $parts[0] -match '^\d+\.\d+\.\d+$' -and $parts[1] -match '^[a-z]{1,20}$' -and $parts[2] -match '^[0-9a-f]{7,40}$') {
                $version = $parts[0]; $label = $parts[1]; $commit = $parts[2].Substring(0, 7)
            }
        } catch {}
    }
    $v = [version]$version
    $short = '' + $v.Major + '.' + $v.Minor
    # What the window shows: "0.10" for a release, "0.10 development" / "0.10 (from source)" otherwise.
    $title = switch ($label) { 'release' { $short } 'source' { $short + ' (from source)' } default { $short + ' ' + $label } }
    $display = switch ($label) { 'release' { $version } 'source' { $version + ' (from source)' } default { $version + ' ' + $label } }
    if ($commit) { $display += ' · ' + $commit }
    [pscustomobject]@{ Version = $version; Short = $short; Label = $label; Commit = $commit; Title = $title; Display = $display }
}
Export-ModuleMember -Function Get-DeviceWatchVersion
