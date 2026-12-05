# CLAUDE-AUTHORED (0.10): the Software tab. Read-only.
# - Installed programs come from Windows' own list (the same one as Settings > Apps > Installed apps), not from memory.
# - "Running now" marks a program when a running process lives in its install folder.
# - Updates come from Windows Package Manager (winget) only, by asking it which upgrades it knows about. DeviceWatch
#   never installs or upgrades anything, never accepts winget's terms for the owner and uses only the "winget" source
#   (the Microsoft Store source needs its own agreement). A program winget does not know shows "Not checked".
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')
function Get-DWSWValue($o, [string]$n, $d = '') { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function Get-DeviceWatchInstalledSoftware {
    [CmdletBinding()]
    param([string[]]$Roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'))
    $seen = @{}
    $out = New-Object 'System.Collections.Generic.List[object]'
    foreach ($root in $Roots) {
        foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            try { $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop } catch { continue }
            $name = ([string](Get-DWSWValue $p 'DisplayName' '')).Trim()
            if (-not $name -or [string](Get-DWSWValue $p 'SystemComponent' '') -eq '1') { continue }
            if ([string](Get-DWSWValue $p 'ParentKeyName' '') -or [string](Get-DWSWValue $p 'ReleaseType' '') -match '(?i)update|hotfix') { continue }   # updates of other programs
            $ver = ([string](Get-DWSWValue $p 'DisplayVersion' '')).Trim()
            $key = ($name + '|' + $ver).ToLowerInvariant(); if ($seen.ContainsKey($key)) { continue }; $seen[$key] = $true
            $loc = ([string](Get-DWSWValue $p 'InstallLocation' '')).Trim().Trim('"')
            $out.Add([pscustomobject]@{ Name = $name; Publisher = ([string](Get-DWSWValue $p 'Publisher' '')).Trim(); Version = $ver; InstallLocation = $loc; Scope = $(if ($root -like 'HKCU:*') { 'This user' } else { 'All users' }) })
        }
    }
    @($out.ToArray() | Sort-Object Name)
}
function Get-DWRunningFolders {
    # Folders of running programs (this user's processes; others are not readable without elevation, and are skipped).
    $set = @{}
    foreach ($pr in @(Get-Process -ErrorAction SilentlyContinue)) { try { $path = [string]$pr.Path; if ($path) { $set[[IO.Path]::GetDirectoryName($path).ToLowerInvariant().TrimEnd('\') + '\'] = $true } } catch {} }
    return $set
}
function Test-DWRunning([string]$InstallLocation, [hashtable]$Folders) {
    if (-not $InstallLocation -or $InstallLocation.Length -lt 4) { return $false }
    $loc = $InstallLocation.ToLowerInvariant().TrimEnd('\') + '\'
    if ($loc -match '^[a-z]:\\(windows|program files|program files \(x86\))\\$') { return $false }   # too broad to mean one program
    foreach ($f in $Folders.Keys) { if ($f.StartsWith($loc)) { return $true } }
    return $false
}
function ConvertFrom-DWWingetTable {
    # winget prints fixed-width tables: a header line, a line of dashes, then rows. Column starts come from the header,
    # so this works whatever language the column titles are in. Long names may be cut short with "…".
    param([string]$Text)
    # A progress spinner overwrites its line with carriage returns: keep what a terminal would finally show.
    $lines = @(([string]$Text -replace '\x1b\[[0-9;?]*[A-Za-z]', '') -split "`n" | ForEach-Object { $segs = @(([string]$_).Split("`r") | Where-Object { $_.Trim() }); if ($segs.Count) { $segs[-1].TrimEnd() } else { '' } })
    $rows = New-Object 'System.Collections.Generic.List[object]'
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch '^-{10,}\s*$') { continue }
        $header = [string]$lines[$i - 1]
        # Progress spinners and carriage-return overwrites can leave junk before the header; the header starts at its first title.
        $starts = @([regex]::Matches($header, '(?<=^|\s)\S+') | Where-Object { $_.Value -notmatch '^[\-\\|/]$' } | ForEach-Object { $_.Index })
        if ($starts.Count -lt 4) { continue }
        $base = $starts[0]; $starts = @($starts | ForEach-Object { $_ - $base })
        for ($j = $i + 1; $j -lt $lines.Count; $j++) {
            $l = [string]$lines[$j]
            if (-not $l.Trim() -or $l -match '^\d+ \S') { break }   # blank line or "3 upgrades available." ends the table
            $cell = { param($k) $a = $starts[$k]; if ($a -ge $l.Length) { return '' }; $b = if ($k + 1 -lt $starts.Count) { [Math]::Min($starts[$k + 1], $l.Length) } else { $l.Length }; $l.Substring($a, $b - $a).Trim() }
            $name = & $cell 0; $id = & $cell 1; $ver = & $cell 2; $avail = & $cell 3; $src = if ($starts.Count -ge 5) { & $cell 4 } else { '' }
            if (-not $name -or -not $id -or $id -notmatch '^[A-Za-z0-9][A-Za-z0-9._\-+]*[A-Za-z0-9]$') { continue }
            $rows.Add([pscustomobject]@{ Name = $name; Id = $id; Installed = $ver; Available = $avail; Source = $src; Truncated = ($name -match '…$|\.\.\.$') })
        }
    }
    @($rows.ToArray())
}
function Find-DWWinget {
    $c = Get-Command 'winget.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return [string]$c.Source }
    $p = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    return ''
}
function Invoke-DeviceWatchWingetUpgradeList {
    # Asks winget which upgrades it knows about. Returns Status: Ok, Missing, NeedsAgreement, TimedOut or Failed.
    [CmdletBinding()]
    param([int]$TimeoutSeconds = 90, [hashtable]$ProgressState = @{}, [scriptblock]$Runner = $null)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $wargs = 'upgrade --include-unknown --source winget --disable-interactivity'
    if ($Runner) { $res = & $Runner $wargs }
    else {
        $exe = Find-DWWinget
        if (-not $exe) { Write-DWActivity -Area 'software' -Message 'winget is not installed on this PC.'; return [pscustomobject]@{ Status = 'Missing'; Rows = @(); Message = 'Windows Package Manager (winget) is not installed. Install "App Installer" from the Microsoft Store to get update information for programs.' } }
        $psi = New-Object Diagnostics.ProcessStartInfo $exe, $wargs
        $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardInput = $true; $psi.CreateNoWindow = $true
        $psi.StandardOutputEncoding = [Text.Encoding]::UTF8; $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
        $proc = [Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()   # never answer a prompt for the owner
            $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
            $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
            while (-not $proc.HasExited) {
                if ([datetime]::UtcNow -ge $deadline -or ($ProgressState.ContainsKey('CancelRequested') -and $ProgressState.CancelRequested)) { try { $proc.Kill() } catch {}; break }
                Start-Sleep -Milliseconds 200
            }
            $timedOut = -not $proc.WaitForExit(5000) -or [datetime]::UtcNow -ge $deadline
            $res = [pscustomobject]@{ ExitCode = $(if ($proc.HasExited) { $proc.ExitCode } else { -1 }); Out = $(if ($outTask.Wait(2000)) { $outTask.Result } else { '' }); Err = $(if ($errTask.Wait(2000)) { $errTask.Result } else { '' }); TimedOut = $timedOut }
        } finally { $proc.Dispose() }
    }
    $text = [string]$res.Out + "`n" + [string]$res.Err
    if ([bool](Get-DWSWValue $res 'TimedOut' $false)) { Write-DWActivity -Area 'software' -Level 'Warn' -Message ('winget did not finish within ' + $TimeoutSeconds + ' s.'); return [pscustomobject]@{ Status = 'TimedOut'; Rows = @(); Message = 'Windows Package Manager did not answer in time. Try again later.' } }
    if ($text -match '(?i)agreement|terms') {
        $rows = @(ConvertFrom-DWWingetTable $text)
        if (-not $rows.Count) { Write-DWActivity -Area 'software' -Message 'winget is waiting for its terms to be accepted.'; return [pscustomobject]@{ Status = 'NeedsAgreement'; Rows = @(); Message = 'Windows Package Manager needs its terms accepted once. Open Terminal, run "winget upgrade" and answer its question yourself; DeviceWatch never accepts terms for you.' } }
    }
    $rows = @(ConvertFrom-DWWingetTable $text)
    $code = [int](Get-DWSWValue $res 'ExitCode' 0)
    # 0x8A15002B: "No applicable upgrade found" also counts as an answer.
    if (-not $rows.Count -and $code -ne 0 -and $code -ne -1978335189 -and $text -notmatch '(?i)no (installed package|applicable upgrade|available upgrade)') {
        Write-DWActivity -Area 'software' -Level 'Warn' -Message ('winget ended with code ' + $code + ' after ' + $sw.ElapsedMilliseconds + ' ms: ' + (($text -replace '\s+', ' ').Trim() | ForEach-Object { $_.Substring(0, [Math]::Min(200, $_.Length)) }))
        return [pscustomobject]@{ Status = 'Failed'; Rows = @(); Message = ('Windows Package Manager could not list upgrades (code ' + $code + ').') }
    }
    Write-DWActivity -Area 'software' -Message ('winget listed ' + $rows.Count + ' upgrade(s) in ' + $sw.ElapsedMilliseconds + ' ms.')
    [pscustomobject]@{ Status = 'Ok'; Rows = $rows; Message = '' }
}
function Get-DWSoftwareKey([string]$Name) { (([string]$Name) -replace '[…]|\.\.\.$', '' -replace '[^A-Za-z0-9]', '').ToLowerInvariant() }
function Get-DeviceWatchSoftwareList {
    # Joins Windows' list of installed programs with winget's answer. A winget name cut short ("Microsoft Visual C++…")
    # matches a program only when exactly one installed program starts with it.
    [CmdletBinding()]
    param([object[]]$Installed = @(), $Winget = $null, [hashtable]$RunningFolders = @{})
    $wrows = @(if ($null -ne $Winget) { @($Winget.Rows) })
    $used = @{}
    $list = foreach ($app in $Installed) {
        $k = Get-DWSoftwareKey $app.Name
        $hit = @($wrows | Where-Object { -not $_.Truncated -and (Get-DWSoftwareKey $_.Name) -eq $k })
        if (-not $hit.Count) { $hit = @($wrows | Where-Object { $_.Truncated -and $k.StartsWith((Get-DWSoftwareKey $_.Name)) -and (Get-DWSoftwareKey $_.Name).Length -ge 6 }); if ($hit.Count -gt 1) { $hit = @() } }
        $w = if ($hit.Count) { $hit[0] } else { $null }
        if ($w) { $used[$w.Id] = $true }
        $status = if ($null -eq $Winget -or $Winget.Status -ne 'Ok') { 'Not checked' } elseif ($w -and $w.Available) { 'Update available' } else { 'No update listed' }
        [pscustomobject]@{
            Name = $app.Name; Publisher = $app.Publisher; Installed = $(if ($app.Version) { $app.Version } else { 'Unknown' })
            Available = $(if ($w -and $w.Available) { $w.Available } else { '' }); WingetId = $(if ($w) { $w.Id } else { '' })
            Status = $status; Running = (Test-DWRunning $app.InstallLocation $RunningFolders); Scope = $app.Scope
        }
    }
    # Upgrades winget lists for programs Windows' list did not match (other names, Store apps) are still shown.
    $extra = foreach ($w in $wrows) { if (-not $used.ContainsKey($w.Id)) { [pscustomobject]@{ Name = ($w.Name -replace '…$', '...'); Publisher = ''; Installed = $w.Installed; Available = $w.Available; WingetId = $w.Id; Status = 'Update available'; Running = $false; Scope = 'winget' } } }
    @(@($list) + @($extra) | Sort-Object @{ Expression = { if ($_.Status -eq 'Update available') { 0 } else { 1 } } }, Name)
}
function Get-DeviceWatchSoftware {
    # Everything the Software tab shows. -CheckUpdates asks winget (takes up to a minute or two).
    [CmdletBinding()]
    param([switch]$CheckUpdates, [hashtable]$ProgressState = @{})
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $installed = @(Get-DeviceWatchInstalledSoftware)
    $running = Get-DWRunningFolders
    $wg = if ($CheckUpdates) { if ($ProgressState) { $ProgressState['Phase'] = 'Asking Windows Package Manager (winget) for program updates...' }; Invoke-DeviceWatchWingetUpgradeList -ProgressState $ProgressState } else { $null }
    $list = @(Get-DeviceWatchSoftwareList -Installed $installed -Winget $wg -RunningFolders $running)
    Write-DWActivity -Area 'software' -Message ('Software list: ' + $installed.Count + ' installed program(s), ' + @($list | Where-Object Running).Count + ' running, ' + @($list | Where-Object Status -eq 'Update available').Count + ' update(s) listed by winget' + $(if ($null -ne $wg) { ' (winget: ' + $wg.Status + ')' } else { ' (winget not asked)' }) + ' in ' + $sw.ElapsedMilliseconds + ' ms.')
    [pscustomobject]@{ Items = $list; WingetStatus = $(if ($null -ne $wg) { $wg.Status } else { 'NotAsked' }); WingetMessage = $(if ($null -ne $wg) { $wg.Message } else { '' }); CheckedAt = [datetime]::Now }
}
Export-ModuleMember -Function Get-DeviceWatchInstalledSoftware, ConvertFrom-DWWingetTable, Invoke-DeviceWatchWingetUpgradeList, Get-DeviceWatchSoftwareList, Get-DeviceWatchSoftware, Test-DWRunning
