# CLAUDE-AUTHORED (0.10): "What's running". A read-only look at what is loaded on this PC and what starts with it:
# running programs, startup items, third-party services and loaded third-party drivers. Each item says who made it
# (from its digital signature) and is flagged when something looks wrong:
#   Unsigned       - the file has no valid digital signature;
#   Unusual place  - it runs from a temporary or download folder;
#   Missing file   - a startup item or service points to a file that no longer exists (often left over after an uninstall);
# Nothing is ended, disabled or deleted. This is not an antivirus: for anything suspicious, run a Microsoft Defender scan.
# Privacy: command-line arguments (which can hold private paths or tokens) are never read; the log gets counts only.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')
function Get-DWRValue($o, [string]$n, $d = '') { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function Get-DWExecutablePath([string]$Command) {
    # The program file a startup command or service runs ("C:\x\y.exe" -arg, C:\x\y.exe /arg, rundll32 x.dll,Entry).
    $c = [Environment]::ExpandEnvironmentVariables(([string]$Command).Trim())
    if (-not $c) { return '' }
    if ($c.StartsWith('"')) { $e = $c.IndexOf('"', 1); if ($e -gt 1) { return $c.Substring(1, $e - 1) } }
    $m = [regex]::Match($c, '(?i)^(.+?\.(exe|dll|sys|com|bat|cmd|ps1|vbs|lnk|scr))(?=\s|,|$)')
    if ($m.Success) { $p = $m.Groups[1].Value; if ($p -match '(?i)(^|\\)rundll32\.exe$') { $d = [regex]::Match($c, '(?i)rundll32(?:\.exe)?\s+"?([^",]+\.dll)'); if ($d.Success) { return $d.Groups[1].Value } }; return $p }
    return ($c -split '\s+')[0]
}
function Get-DWSignatureInfo([string]$Path, [hashtable]$Cache) {
    # Signer and status for a file, cached by path (signature checks are the slow part).
    if (-not $Path) { return [pscustomobject]@{ Status = 'NoFile'; Signer = ''; Company = '' } }
    $k = $Path.ToLowerInvariant(); if ($Cache.ContainsKey($k)) { return $Cache[$k] }
    $r = $null
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $r = [pscustomobject]@{ Status = 'Missing'; Signer = ''; Company = '' } }
    else {
        $company = ''; try { $company = [string]([Diagnostics.FileVersionInfo]::GetVersionInfo($Path)).CompanyName } catch {}
        $status = 'Unknown'; $signer = ''
        try { $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop; $status = [string]$sig.Status; if ($sig.SignerCertificate) { $signer = ([regex]::Match([string]$sig.SignerCertificate.Subject, 'CN="?([^,"]+)')).Groups[1].Value } } catch {}
        $r = [pscustomobject]@{ Status = $status; Signer = $signer; Company = $company.Trim() }
    }
    $Cache[$k] = $r; return $r
}
function Get-DWRunningFlags([string]$Path, $Sig, [string[]]$InstallFolders) {
    $f = New-Object 'System.Collections.Generic.List[string]'
    if ($Sig.Status -eq 'Missing') { $f.Add('Missing file') }
    elseif ($Sig.Status -notin @('Valid', 'Unknown')) { $f.Add('Unsigned') }
    if ($Path -match '(?i)\\(Temp|Downloads)\\|\\AppData\\Local\\Temp\\|\\Windows\\Temp\\') { $f.Add('Unusual place') }
    return @($f.ToArray())
}
function Test-DWMicrosoftItem($Sig, [string]$Path) {
    # Windows' own files. Drivers that Microsoft signs for other makers (the "Hardware Compatibility Publisher") are not
    # Microsoft's: their file's company name says whose they are.
    if ($Sig.Signer -match '(?i)Hardware Compatibility Publisher') { return ($Sig.Company -match '^(?i)Microsoft') }
    return ($Sig.Signer -match '^(?i)Microsoft (Windows( Publisher| Production PCA.*)?|Corporation)$' -or ($Sig.Status -eq 'Valid' -and $Sig.Company -match '^(?i)Microsoft') -or $Path -match '(?i)^[A-Z]:\\Windows\\(System32|SysWOW64)\\(?!drivers\\)[^\\]+$')
}
function New-DWRunningItem([string]$Kind, [string]$Name, [string]$Path, $Sig, [string[]]$InstallFolders, [hashtable]$Extra = @{}) {
    $maker = if ($Sig.Signer -match '(?i)Hardware Compatibility Publisher' -and $Sig.Company) { $Sig.Company + ' (driver signed by Microsoft)' } elseif ($Sig.Signer) { $Sig.Signer } elseif ($Sig.Company) { $Sig.Company + ' (not signed)' } else { 'Unknown maker' }
    $h = [ordered]@{ Kind = $Kind; Name = $Name; Path = $Path; Maker = $maker; Signature = [string]$Sig.Status; Flags = @(Get-DWRunningFlags $Path $Sig $InstallFolders); Microsoft = (Test-DWMicrosoftItem $Sig $Path) }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    [pscustomobject]$h
}
function Get-DWStartupItems {
    $out = New-Object 'System.Collections.Generic.List[object]'
    foreach ($k in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce')) {
        try { $p = Get-ItemProperty -LiteralPath $k -ErrorAction Stop } catch { continue }
        foreach ($v in $p.PSObject.Properties) { if ($v.Name -like 'PS*') { continue }; $out.Add([pscustomobject]@{ Name = $v.Name; Command = [string]$v.Value; Where = $(if ($k -like 'HKCU:*') { 'Startup (this user)' } else { 'Startup (all users)' }) }) }
    }
    foreach ($dir in @([Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup'))) {
        if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $target = $f.FullName
            if ($f.Extension -eq '.lnk') { try { $sh = New-Object -ComObject WScript.Shell; $target = [string]$sh.CreateShortcut($f.FullName).TargetPath } catch {} }
            $out.Add([pscustomobject]@{ Name = [IO.Path]::GetFileNameWithoutExtension($f.Name); Command = $target; Where = 'Startup folder' })
        }
    }
    try {
        foreach ($t in @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.State -ne 'Disabled' -and [string]$_.TaskPath -notlike '\Microsoft\*' })) {
            $logon = @($t.Triggers | Where-Object { $_.CimClass.CimClassName -in @('MSFT_TaskLogonTrigger', 'MSFT_TaskBootTrigger') }).Count
            if (-not $logon) { continue }
            foreach ($a in @($t.Actions | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskExecAction' })) { $out.Add([pscustomobject]@{ Name = [string]$t.TaskName; Command = [string]$a.Execute; Where = 'Scheduled task at log-on/start' }) }
        }
    } catch {}
    @($out.ToArray())
}
function Get-DeviceWatchRunning {
    # Everything the What's running view shows. Takes a few seconds (signature checks). -InstallFolders: install
    # locations of installed programs (lower case, ending in \), to spot leftovers.
    [CmdletBinding()]
    param([string[]]$InstallFolders = @(), [hashtable]$ProgressState = @{})
    $sw = [Diagnostics.Stopwatch]::StartNew(); $cache = @{}
    $folders = @($InstallFolders | Where-Object { $_ -and $_.Length -gt 12 } | ForEach-Object { $_.ToLowerInvariant().TrimEnd('\') + '\' } | Select-Object -Unique)
    $items = New-Object 'System.Collections.Generic.List[object]'
    if ($ProgressState) { $ProgressState['Phase'] = 'Reading running programs...' }
    # Running programs, grouped by file: one line per program with its process count and memory.
    $procs = @(Get-Process -ErrorAction SilentlyContinue)
    $byPath = @{}
    foreach ($p in $procs) { $path = ''; try { $path = [string]$p.Path } catch {}; $k = if ($path) { $path.ToLowerInvariant() } else { 'name:' + $p.ProcessName }; if (-not $byPath.ContainsKey($k)) { $byPath[$k] = New-Object 'System.Collections.Generic.List[object]' }; $byPath[$k].Add($p) }
    foreach ($k in $byPath.Keys) {
        $g = $byPath[$k]; $first = $g[0]; $path = ''; try { $path = [string]$first.Path } catch {}
        $mem = 0L; foreach ($p in $g) { try { $mem += [long]$p.WorkingSet64 } catch {} }
        if (-not $path) { $items.Add([pscustomobject]@{ Kind = 'Program'; Name = $first.ProcessName; Path = ''; Maker = 'Windows or another user (details need administrator rights)'; Signature = 'NotRead'; Flags = @(); Microsoft = $true; Count = $g.Count; MemoryMB = [int]($mem / 1MB) }); continue }
        $sig = Get-DWSignatureInfo $path $cache
        $desc = ''; try { $desc = [string]$first.MainModule.FileVersionInfo.FileDescription } catch {}
        $items.Add((New-DWRunningItem 'Program' $(if ($desc) { $desc } else { $first.ProcessName }) $path $sig $folders @{ Count = $g.Count; MemoryMB = [int]($mem / 1MB) }))
    }
    if ($ProgressState) { $ProgressState['Phase'] = 'Reading startup items...' }
    foreach ($s in @(Get-DWStartupItems)) { $path = Get-DWExecutablePath $s.Command; $sig = Get-DWSignatureInfo $path $cache; $items.Add((New-DWRunningItem 'Startup' $s.Name $path $sig $folders @{ Where = $s.Where })) }
    if ($ProgressState) { $ProgressState['Phase'] = 'Reading services and drivers...' }
    try {
        foreach ($svc in @(Get-CimInstance Win32_Service -ErrorAction Stop)) {
            $path = Get-DWExecutablePath ([string]$svc.PathName); if ($path -match '(?i)\\svchost\.exe$') { continue }
            $sig = Get-DWSignatureInfo $path $cache
            if ((Test-DWMicrosoftItem $sig $path) -and $sig.Status -ne 'Missing') { continue }
            $items.Add((New-DWRunningItem 'Service' ([string]$svc.DisplayName) $path $sig $folders @{ State = [string]$svc.State; StartMode = [string]$svc.StartMode }))
        }
    } catch { Write-DWActivity -Area 'running' -Level 'Warn' -Message 'Services could not be read.' -ErrorRecord $_ }
    try {
        foreach ($drv in @(Get-CimInstance Win32_SystemDriver -Filter "State='Running'" -ErrorAction Stop)) {
            $path = Get-DWExecutablePath ([string]$drv.PathName); if ($path -match '^\\\?\?\\') { $path = $path.Substring(4) }
            if ($path -match '(?i)^\\SystemRoot\\') { $path = Join-Path $env:SystemRoot $path.Substring(12) }
            $sig = Get-DWSignatureInfo $path $cache
            if (Test-DWMicrosoftItem $sig $path) { continue }
            $items.Add((New-DWRunningItem 'Driver' ([string]$drv.DisplayName) $path $sig $folders @{ State = 'Running' }))
        }
    } catch { Write-DWActivity -Area 'running' -Level 'Warn' -Message 'Drivers could not be read.' -ErrorRecord $_ }
    $all = @($items.ToArray())
    $flagged = @($all | Where-Object { @($_.Flags).Count })
    Write-DWActivity -Area 'running' -Message ('What''s running: ' + @($all | Where-Object Kind -eq 'Program').Count + ' programs, ' + @($all | Where-Object Kind -eq 'Startup').Count + ' startup items, ' + @($all | Where-Object Kind -eq 'Service').Count + ' third-party services, ' + @($all | Where-Object Kind -eq 'Driver').Count + ' third-party drivers; ' + $flagged.Count + ' flagged (' + ((@($flagged | ForEach-Object { @($_.Flags) }) | Group-Object | ForEach-Object { $_.Name + ' ' + $_.Count }) -join ', ') + ') in ' + $sw.ElapsedMilliseconds + ' ms.')
    [pscustomobject]@{ Items = $all; CheckedAt = [datetime]::Now }
}
Export-ModuleMember -Function Get-DWExecutablePath, Get-DWRunningFlags, Get-DeviceWatchRunning, Get-DWStartupItems
