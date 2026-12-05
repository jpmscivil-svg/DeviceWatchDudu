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
# 0.10: program groups. Windows records no type for a program, so it is worked out from the name and publisher; the
# owner can move a program to another group and that choice wins (settings, by program name).
$script:GroupRules = @(
    @{ G = 'Runtimes & components'; N = '(?i)^(Microsoft )?(Visual C\+\+|\.NET|ASP\.NET|Windows Desktop Runtime|DirectX|Edge WebView2|VCRedist|Microsoft Windows Desktop Runtime|Microsoft Update Health|Windows SDK|Universal CRT|vs_|Microsoft Web Deploy|Java\(TM\)|Java \d|OpenJDK|Python \d|Node\.js|Git$|PowerShell \d|Windows Subsystem|Microsoft GameInput|Microsoft XNA|OpenAL|PhysX)'; P = '' },
    @{ G = 'Drivers & hardware tools'; N = '(?i)(driver|firmware|chipset|NVIDIA|GeForce|Realtek|Intel\(R\)|Intel®|AMD Software|Radeon|Logitech|Corsair|iCUE|Razer|SteelSeries|Elgato|Stream Deck|ASUS|Armoury|AI Suite|Aura|MSI |Gigabyte|Samsung Magician|Crucial|Western Digital|Fan Control|HWiNFO|Libre ?Hardware|Thunderbolt|Jabra|Universal Control|Dolby)'; P = '(?i)^(NVIDIA|Intel|Realtek|AMD|Advanced Micro Devices|ASUSTeK|Logitech|Corsair|Razer|SteelSeries|Elgato|Samsung Electronics|Micron|Western Digital|Synaptics|Broadcom|Marvell|Qualcomm)' },
    @{ G = 'Audio & music'; N = '(?i)(REAPER|Ableton|Cubase|Pro Tools|FL Studio|Studio One|Logic|Bitwig|Reason|Audacity|Native Instruments|Kontakt|Komplete|iZotope|Waves|FabFilter|Spitfire|Arturia|Serum|Xfer|Toontrack|EZdrummer|Superior Drummer|Melodyne|Celemony|Antares|Auto-Tune|Soundtoys|Plugin Alliance|Universal Audio|UAD|Slate Digital|Valhalla|Output |Kilohearts|RME|TotalMix|Fireface|MADIface|ASIO|loopMIDI|rtpMIDI|Voicemeeter|VB-Audio|M-Audio|Focusrite|Steinberg|PreSonus|Spotify|foobar2000|MusicBee|Tidal)'; P = '(?i)^(Cockos|Ableton|Steinberg|Native Instruments|iZotope|Waves|FabFilter|Spitfire|Arturia|Toontrack|Celemony|Antares|Universal Audio|Slate|Plugin Alliance|RME|Tobias Erichsen|Focusrite|PreSonus|Image-Line|Avid)' },
    @{ G = 'Browsers'; N = '(?i)^(Google Chrome|Mozilla Firefox|Microsoft Edge|Brave|Opera|Vivaldi|Arc|Tor Browser|Chromium)\b'; P = '' },
    @{ G = 'Games & launchers'; N = '(?i)(Steam|Epic Games|GOG Galaxy|Ubisoft Connect|EA app|Origin|Battle\.net|Riot|Xbox|Minecraft|Rockstar Games|Bethesda)'; P = '(?i)^(Valve|Epic Games|GOG|Ubisoft|Electronic Arts|Blizzard|Riot Games)' },
    @{ G = 'Development tools'; N = '(?i)(Visual Studio|VS Code|JetBrains|IntelliJ|PyCharm|Android Studio|Docker|GitHub Desktop|Git for Windows|Postman|WinSCP|PuTTY|Notepad\+\+|Sublime|Windows Terminal|WSL|CMake|Anaconda|Miniconda|R for Windows|RStudio)'; P = '(?i)^(JetBrains|Docker|GitHub|Postman)' },
    @{ G = 'Office & productivity'; N = '(?i)(Microsoft 365|Microsoft Office|Office 16|OneNote|Outlook|Teams|LibreOffice|Adobe Acrobat|Acrobat Reader|Foxit|PDF|Notion|Evernote|Obsidian|Dropbox|Google Drive|OneDrive|Box Drive|Zoom|Slack|1Password|Bitwarden|LastPass|KeePass|Calendar)'; P = '' },
    @{ G = 'Security'; N = '(?i)(antivirus|anti-virus|Defender|Malwarebytes|Norton|McAfee|Kaspersky|Bitdefender|ESET|Avast|AVG|Sophos|Trend Micro|VPN|NordVPN|ExpressVPN|ProtonVPN|Surfshark|WireGuard|OpenVPN|GlassWire)'; P = '' },
    @{ G = 'Media & creativity'; N = '(?i)(Adobe|Photoshop|Lightroom|Premiere|After Effects|Illustrator|DaVinci|Resolve|Blender|GIMP|Inkscape|Affinity|Capture One|OBS Studio|VLC|HandBrake|PotPlayer|MPC-|Plex|Kodi|Shotcut|Kdenlive|Audition|Topaz|Canva)'; P = '(?i)^(Adobe|Blackmagic|Serif|Blender)' },
    @{ G = 'Communication'; N = '(?i)(Discord|WhatsApp|Telegram|Signal|Skype|Messenger|Webex|Thunderbird)'; P = '' },
    @{ G = 'Utilities'; N = '(?i)(7-Zip|WinRAR|PeaZip|Everything|PowerToys|Revo|CCleaner|TreeSize|WinDirStat|CPU-Z|GPU-Z|CrystalDisk|Rufus|Ventoy|Macrium|Acronis|Veeam|AutoHotkey|ShareX|Greenshot|Snagit|TeamViewer|AnyDesk|Parsec|RustDesk|f\.lux|Wallpaper Engine|BUSY)'; P = '' }
)
function Get-DWSoftwareGroup([string]$Name, [string]$Publisher, [hashtable]$Overrides = @{}) {
    if ($Overrides.ContainsKey($Name)) { return [string]$Overrides[$Name] }
    foreach ($r in $script:GroupRules) { if ($Name -match $r.N) { return $r.G } }
    foreach ($r in $script:GroupRules) { if ($r.P -and $Publisher -match $r.P) { return $r.G } }
    if ($Publisher -match '^(?i)Microsoft' -and $Name -match '(?i)runtime|redistributable|framework|library|component|SDK|update for') { return 'Runtimes & components' }
    return 'Other'
}
function Get-DWSoftwareKey([string]$Name) { (([string]$Name) -replace '[…]|\.\.\.$', '' -replace '[^A-Za-z0-9]', '').ToLowerInvariant() }
function Get-DeviceWatchSoftwareList {
    # Joins Windows' list of installed programs with winget's answer. A winget name cut short ("Microsoft Visual C++…")
    # matches a program only when exactly one installed program starts with it.
    [CmdletBinding()]
    param([object[]]$Installed = @(), $Winget = $null, [hashtable]$RunningFolders = @{}, [hashtable]$GroupOverrides = @{})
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
            Status = $status; Running = (Test-DWRunning $app.InstallLocation $RunningFolders); Scope = $app.Scope; InstallLocation = [string]$app.InstallLocation
            Group = (Get-DWSoftwareGroup $app.Name $app.Publisher $GroupOverrides)
        }
    }
    # Upgrades winget lists for programs Windows' list did not match (other names, Store apps) are still shown.
    $extra = foreach ($w in $wrows) { if (-not $used.ContainsKey($w.Id)) { [pscustomobject]@{ Name = ($w.Name -replace '…$', '...'); Publisher = ''; Installed = $w.Installed; Available = $w.Available; WingetId = $w.Id; Status = 'Update available'; Running = $false; Scope = 'winget'; InstallLocation = ''; Group = (Get-DWSoftwareGroup $w.Name '' $GroupOverrides) } } }
    @(@($list) + @($extra) | Sort-Object @{ Expression = { if ($_.Status -eq 'Update available') { 0 } else { 1 } } }, Name)
}
function Get-DeviceWatchSoftware {
    # Everything the Software tab shows. -CheckUpdates asks winget (takes up to a minute or two).
    [CmdletBinding()]
    param([switch]$CheckUpdates, [hashtable]$ProgressState = @{}, [hashtable]$GroupOverrides = @{})
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $installed = @(Get-DeviceWatchInstalledSoftware)
    $running = Get-DWRunningFolders
    $wg = if ($CheckUpdates) { if ($ProgressState) { $ProgressState['Phase'] = 'Asking Windows Package Manager (winget) for program updates...' }; Invoke-DeviceWatchWingetUpgradeList -ProgressState $ProgressState } else { $null }
    $list = @(Get-DeviceWatchSoftwareList -Installed $installed -Winget $wg -RunningFolders $running -GroupOverrides $GroupOverrides)
    Write-DWActivity -Area 'software' -Message ('Software list: ' + $installed.Count + ' installed program(s), ' + @($list | Where-Object Running).Count + ' running, ' + @($list | Where-Object Status -eq 'Update available').Count + ' update(s) listed by winget' + $(if ($null -ne $wg) { ' (winget: ' + $wg.Status + ')' } else { ' (winget not asked)' }) + ' in ' + $sw.ElapsedMilliseconds + ' ms.')
    [pscustomobject]@{ Items = $list; WingetStatus = $(if ($null -ne $wg) { $wg.Status } else { 'NotAsked' }); WingetMessage = $(if ($null -ne $wg) { $wg.Message } else { '' }); CheckedAt = [datetime]::Now }
}
function ConvertFrom-DWWingetShow([string]$Text) {
    # The links a "winget show" entry lists. Only https addresses without user names are kept.
    $want = @{ 'Homepage' = 'Homepage'; 'Publisher Url' = 'Publisher'; 'Publisher Support Url' = 'Support'; 'Release Notes Url' = 'ReleaseNotes' }
    $r = [ordered]@{ Homepage = ''; Publisher = ''; Support = ''; ReleaseNotes = ''; Description = '' }
    # The description may run over several indented lines; it ends at the next "Field:" line.
    $lines = @([string]$Text -split "`r?`n"); $desc = New-Object 'System.Collections.Generic.List[string]'; $inDesc = $false
    foreach ($line in $lines) {
        if ($line -match '^\s*(Short )?Description\s*:\s*(.*)$' -and -not $desc.Count) { $inDesc = $true; if ($Matches[2].Trim()) { $desc.Add($Matches[2].Trim()) }; continue }
        if ($inDesc) { if ($line -match '^\S[^:]{0,40}:' -or -not $line.Trim()) { $inDesc = $false } else { $desc.Add($line.Trim()) } }
    }
    $d = (($desc -join ' ') -replace '\s+', ' ').Trim(); if ($d.Length -gt 700) { $d = $d.Substring(0, 697) + '...' }
    $r.Description = ($d -replace '[\x00-\x1F]', '')
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^\s*(Homepage|Publisher Url|Publisher Support Url|Release Notes Url)\s*:\s*(\S+)\s*$')
        if (-not $m.Success) { continue }
        $u = $m.Groups[2].Value; $ok = $false; try { $x = [Uri]$u; $ok = ($x.Scheme -eq 'https' -and -not $x.UserInfo -and $x.Host -match '\.') } catch {}
        if ($ok -and -not $r[$want[$m.Groups[1].Value]]) { $r[$want[$m.Groups[1].Value]] = $u }
    }
    if (-not $r.Homepage -and $r.Publisher) { $r.Homepage = $r.Publisher }
    [pscustomobject]$r
}
function Get-DeviceWatchWingetLinks {
    # Release notes and maker's page for one winget package (read-only "winget show"; never installs or accepts terms).
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Id, [int]$TimeoutSeconds = 60, [scriptblock]$Runner = $null)
    if ($Id -notmatch '^[A-Za-z0-9][A-Za-z0-9._+\-]{1,127}$') { throw 'Not a Windows Package Manager package ID.' }
    $wargs = 'show --id ' + $Id + ' --exact --source winget --disable-interactivity'
    $text = ''
    if ($Runner) { $res = & $Runner $wargs; $text = [string]$res.Out }
    else {
        $exe = Find-DWWinget; if (-not $exe) { return [pscustomobject]@{ Status = 'Missing'; Links = $null } }
        $psi = New-Object Diagnostics.ProcessStartInfo $exe, $wargs
        $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardInput = $true; $psi.CreateNoWindow = $true
        $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
        $proc = [Diagnostics.Process]::Start($psi)
        try { $proc.StandardInput.Close(); $t = $proc.StandardOutput.ReadToEndAsync(); if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) { try { $proc.Kill() } catch {}; return [pscustomobject]@{ Status = 'TimedOut'; Links = $null } }; $text = $t.Result } finally { $proc.Dispose() }
    }
    $links = ConvertFrom-DWWingetShow $text
    Write-DWActivity -Area 'software' -Message ('Package links read: release notes ' + [bool]$links.ReleaseNotes + ', maker''s page ' + [bool]$links.Homepage + '.')
    [pscustomobject]@{ Status = 'Ok'; Links = $links }
}
Export-ModuleMember -Function ConvertFrom-DWWingetShow, Get-DeviceWatchWingetLinks, Get-DWSoftwareGroup, Get-DeviceWatchInstalledSoftware, ConvertFrom-DWWingetTable, Invoke-DeviceWatchWingetUpgradeList, Get-DeviceWatchSoftwareList, Get-DeviceWatchSoftware, Test-DWRunning
