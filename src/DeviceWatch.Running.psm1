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
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Software.psm1')   # install folders: which program a running file belongs to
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
function Get-DWRunValue($o, [string]$n) { if ($null -eq $o) { return '' }; $p = $o.PSObject.Properties[$n]; if ($null -eq $p -or $null -eq $p.Value) { return '' }; return $p.Value }
function Get-DWPackageIndex {
    # App packages for this user (Microsoft Store and Windows' own apps): full name -> signature kind, and the Start
    # menu name of each package family. Best effort: an empty index only means names come from the manifest.
    $ix = @{ Kind = @{}; Start = @{}; Family = @{} }
    try { foreach ($p in @(Get-AppxPackage -ErrorAction Stop)) { $ix.Kind[([string]$p.PackageFullName).ToLowerInvariant()] = [string]$p.SignatureKind; $fam = ([string]$p.PackageFamilyName).ToLowerInvariant(); if ($fam -and -not $ix.Family.ContainsKey($fam)) { $ix.Family[$fam] = [pscustomobject]@{ Location = [string]$p.InstallLocation; Kind = [string]$p.SignatureKind; Publisher = [string]$p.Publisher; FullName = [string]$p.PackageFullName } } } } catch {}
    try { foreach ($a in @(Get-StartApps -ErrorAction Stop)) { $id = [string]$a.AppID; $i = $id.IndexOf('!'); if ($i -gt 0) { $fam = $id.Substring(0, $i).ToLowerInvariant(); if (-not $ix.Start.ContainsKey($fam)) { $ix.Start[$fam] = [string]$a.Name } } } } catch {}
    return $ix
}
function Get-DWPackageInfo([string]$Path, $Index) {
    # A program inside an app package (C:\Program Files\WindowsApps\<package>\..., C:\Windows\SystemApps\...).
    # The package, not each file inside it, carries the signature; its manifest names the app and its publisher.
    $m = [regex]::Match([string]$Path, '(?i)^(.*\\(WindowsApps|SystemApps)\\([^\\]+))\\')
    if (-not $m.Success) { return $null }
    $root = $m.Groups[1].Value; $full = $m.Groups[3].Value; $sys = $m.Groups[2].Value -eq 'SystemApps'
    # An app execution alias (%LOCALAPPDATA%\Microsoft\WindowsApps\<package family>\x.exe) points into a package that is
    # installed elsewhere: its manifest is read from there.
    $aliasFam = $null; if ($Index -and $Index.Family.ContainsKey($full.ToLowerInvariant())) { $aliasFam = $Index.Family[$full.ToLowerInvariant()] }
    if ($aliasFam -and $aliasFam.Location) { $root = $aliasFam.Location; $full = $aliasFam.FullName }
    $name = ''; $pub = ''; $ver = ''; $idName = ''
    try {
        $x = New-Object Xml.XmlDocument; $x.Load((Join-Path $root 'AppxManifest.xml'))
        $idn = $x.SelectSingleNode("/*[local-name()='Package']/*[local-name()='Identity']")
        if ($idn) { $idName = [string]$idn.GetAttribute('Name'); $ver = [string]$idn.GetAttribute('Version') }
        $dn = $x.SelectSingleNode("/*[local-name()='Package']/*[local-name()='Properties']/*[local-name()='DisplayName']"); if ($dn) { $name = ([string]$dn.InnerText).Trim() }
        $pn = $x.SelectSingleNode("/*[local-name()='Package']/*[local-name()='Properties']/*[local-name()='PublisherDisplayName']"); if ($pn) { $pub = ([string]$pn.InnerText).Trim() }
    } catch {}
    $parts = $full -split '_'
    if (-not $idName) { $idName = $parts[0] }
    if (-not $ver -and $parts.Count -gt 1) { $ver = $parts[1] }
    $family = if ($parts.Count -ge 2) { ($idName + '_' + $parts[-1]).ToLowerInvariant() } else { '' }
    if (-not $name -or $name -like 'ms-resource:*') { $name = if ($Index -and $family -and $Index.Start.ContainsKey($family)) { $Index.Start[$family] } else { ($idName -replace '^[0-9A-F]{4,}\.', '') } }
    if ($pub -like 'ms-resource:*') { $pub = '' }
    if (-not $pub -and $aliasFam) { $cn = [regex]::Match([string]$aliasFam.Publisher, 'CN=([^,]+)').Groups[1].Value.Trim(); if ($cn -and $cn -notmatch '^[0-9A-F]{8}-') { $pub = $cn } }
    $kind = if ($Index -and $Index.Kind.ContainsKey($full.ToLowerInvariant())) { $Index.Kind[$full.ToLowerInvariant()] } elseif ($sys) { 'System' } else { 'Store' }
    [pscustomobject]@{ Name = $name; Publisher = $pub; Version = $ver; Kind = $kind; FullName = $full }
}
function Get-DWSignatureInfo([string]$Path, [hashtable]$Cache, $PackageIndex = $null) {
    # Signer and status for a file, cached by path (signature checks are the slow part).
    if (-not $Path) { return [pscustomobject]@{ Status = 'NoFile'; Signer = ''; Company = ''; Description = ''; Product = ''; ProductVersion = '' } }
    $k = $Path.ToLowerInvariant(); if ($Cache.ContainsKey($k)) { return $Cache[$k] }
    $r = $null
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $r = [pscustomobject]@{ Status = 'Missing'; Signer = ''; Company = ''; Description = ''; Product = ''; ProductVersion = '' } }
    else {
        $company = ''; $fd = ''; $fp = ''; $fv = ''; try { $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo($Path); $company = [string]$vi.CompanyName; $fd = ([string]$vi.FileDescription).Trim(); $fp = ([string]$vi.ProductName).Trim(); $fv = ([string]$vi.ProductVersion).Trim() } catch {}
        $status = 'Unknown'; $signer = ''
        try { $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop; $status = [string]$sig.Status; if ($sig.SignerCertificate) { $signer = ([regex]::Match([string]$sig.SignerCertificate.Subject, 'CN="?([^,"]+)')).Groups[1].Value } } catch {}
        $r = [pscustomobject]@{ Status = $status; Signer = $signer; Company = $company.Trim(); Description = $fd; Product = $fp; ProductVersion = $fv }
    }
    if ($r.Status -ne 'Missing') {
        $pk = Get-DWPackageInfo $Path $PackageIndex
        if ($pk -and $pk.Kind -ne 'None') {
            $r = [pscustomobject]@{ Status = 'Package'; Signer = $(if ($pk.Publisher) { $pk.Publisher } elseif ($r.Company) { $r.Company } else { '' }); Company = $r.Company; Description = $r.Description; Product = $r.Product; ProductVersion = $r.ProductVersion; PackageName = $pk.Name; PackageVersion = $pk.Version; PackageKind = $(if ($pk.Kind -eq 'System') { 'System' } else { 'Store' }) }
        }
    }
    $Cache[$k] = $r; return $r
}
function Get-DWRunningFlags([string]$Path, $Sig, [string[]]$InstallFolders) {
    $f = New-Object 'System.Collections.Generic.List[string]'
    if ($Sig.Status -eq 'Missing') { $f.Add('Missing file') }
    elseif ($Sig.Status -notin @('Valid', 'Unknown', 'Package', 'Hidden', 'NoFile', 'NotRead')) { $f.Add('Unsigned') }
    if ($Path -match '(?i)\\(Temp|Downloads)\\|\\AppData\\Local\\Temp\\|\\Windows\\Temp\\') { $f.Add('Unusual place') }
    # 0.10 (owner request): say so when Watch Dudu cannot tell what something is - no valid signature, not an app
    # package, the file names no maker of its own (or only repeats its own name), and no installed program owns its folder.
    if ($Path -and $Sig.Status -notin @('Valid', 'Package', 'Missing', 'NoFile')) {
        $stem = [IO.Path]::GetFileNameWithoutExtension($Path); $co = ([string](Get-DWRunValue $Sig 'Company')).Trim(); $de = ([string](Get-DWRunValue $Sig 'Description')).Trim()
        $owned = $false; $lp = $Path.ToLowerInvariant(); foreach ($fo in @($InstallFolders)) { if ($fo -and $lp.StartsWith($fo)) { $owned = $true; break } }
        if (-not $owned -and (-not $co -or $co -eq $stem -or $co -eq $de)) { $f.Add('Not identified') }
    }
    return @($f.ToArray())
}
function Test-DWMicrosoftItem($Sig, [string]$Path) {
    # Windows' own files. Drivers that Microsoft signs for other makers (the "Hardware Compatibility Publisher") are not
    # Microsoft's: their file's company name says whose they are.
    if ($Sig.Signer -match '(?i)Hardware Compatibility Publisher') { return ($Sig.Company -match '^(?i)Microsoft') }
    if ($Sig.Status -eq 'Package') { return ($Sig.Signer -match '^(?i)Microsoft') }
    return ($Sig.Signer -match '^(?i)Microsoft (Windows( Publisher| Production PCA.*)?|Corporation)$' -or ($Sig.Status -eq 'Valid' -and $Sig.Company -match '^(?i)Microsoft') -or $Path -match '(?i)^[A-Z]:\\Windows\\(System32|SysWOW64)\\(?!drivers\\)[^\\]+$')
}
function New-DWRunningItem([string]$Kind, [string]$Name, [string]$Path, $Sig, [string[]]$InstallFolders, [hashtable]$Extra = @{}) {
    $maker = if ($Sig.Status -eq 'Hidden') { 'Not shown by Windows' } elseif ($Sig.Signer -match '(?i)Hardware Compatibility Publisher' -and -not $Sig.Company) { 'Maker not named (driver signed by Microsoft)' } elseif ($Sig.Status -eq 'Package') { $(if ($Sig.Signer) { $Sig.Signer } else { 'Unknown publisher' }) + $(if ([string](Get-DWRunValue $Sig 'PackageKind') -eq 'System') { ' (Windows app package)' } else { ' (Microsoft Store app)' }) } elseif ($Sig.Signer -match '(?i)Hardware Compatibility Publisher' -and $Sig.Company) { $Sig.Company + ' (driver signed by Microsoft)' } elseif ($Sig.Signer) { $Sig.Signer } elseif ($Sig.Company) { $Sig.Company + ' (not signed)' } else { 'Unknown maker' }
    $h = [ordered]@{ Kind = $Kind; Name = $Name; Path = $Path; Maker = $maker; Signature = [string]$Sig.Status; Flags = @(Get-DWRunningFlags $Path $Sig $InstallFolders); Microsoft = (Test-DWMicrosoftItem $Sig $Path); Company = ([string](Get-DWRunValue $Sig 'Company')).Trim(); PackageName = [string](Get-DWRunValue $Sig 'PackageName'); PackageVersion = [string](Get-DWRunValue $Sig 'PackageVersion'); PackageKind = [string](Get-DWRunValue $Sig 'PackageKind'); Description = [string](Get-DWRunValue $Sig 'Description'); Product = [string](Get-DWRunValue $Sig 'Product'); ProductVersion = [string](Get-DWRunValue $Sig 'ProductVersion') }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    # For a missing file: the nearest folder of its path that still exists (why it may have gone).
    if ($Sig.Status -eq 'Missing' -and $Path) { $d = Split-Path -Parent $Path; $n = 0; while ($d -and $n -lt 8 -and -not (Test-Path -LiteralPath $d -PathType Container)) { $d = Split-Path -Parent $d; $n++ }; $h['ExistingFolder'] = [string]$d; $h['FileFolderExists'] = ($n -eq 0 -and [bool]$d) }
    [pscustomobject]$h
}
if (-not ('DeviceWatch.IndirectString' -as [type])) { Add-Type -TypeDefinition 'namespace DeviceWatch { public static class IndirectString { [System.Runtime.InteropServices.DllImport("shlwapi.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] private static extern int SHLoadIndirectString(string src, System.Text.StringBuilder buf, int cch, System.IntPtr reserved); public static string Load(string src) { var b = new System.Text.StringBuilder(1024); return SHLoadIndirectString(src, b, b.Capacity, System.IntPtr.Zero) == 0 ? b.ToString() : ""; } } }' -ErrorAction SilentlyContinue }
function Get-DWServiceRegistry([string]$Name) {
    # A service's own registry entry: which file it runs (ImagePath, or the DLL svchost loads), how it starts, and its
    # description (often "@file.dll,-123", which Windows resolves to text).
    $r = [ordered]@{ ImagePath = ''; ServiceDll = ''; Start = ''; Description = '' }
    if ($Name -notmatch '^[A-Za-z0-9_.\-@ ]{1,256}$') { return [pscustomobject]$r }
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $Name
    try {
        $p = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
        if ($p.PSObject.Properties['ImagePath']) { $r.ImagePath = [Environment]::ExpandEnvironmentVariables([string]$p.ImagePath) -replace '^\\\?\?\\', '' -replace '(?i)^\\SystemRoot\\', ($env:SystemRoot + '\') -replace '(?i)^system32\\', ($env:SystemRoot + '\System32\') }
        if ($p.PSObject.Properties['Start']) { $r.Start = switch ([int]$p.Start) { 0 { 'Boot' } 1 { 'System' } 2 { 'Auto' } 3 { 'Manual' } 4 { 'Disabled' } default { '' } } }
        if ($p.PSObject.Properties['Description']) { $d = [string]$p.Description; if ($d.StartsWith('@')) { try { $d = [DeviceWatch.IndirectString]::Load($d) } catch { $d = '' } }; $r.Description = $d.Trim() }
    } catch {}
    try { $pp = Get-ItemProperty -LiteralPath ($key + '\Parameters') -ErrorAction Stop; if ($pp.PSObject.Properties['ServiceDll']) { $r.ServiceDll = [Environment]::ExpandEnvironmentVariables([string]$pp.ServiceDll) } } catch {}
    [pscustomobject]$r
}
function Get-DWStartupApproved([string]$Hive, [string]$Leaf) {
    # Windows' own on/off switch for startup entries (Settings > Apps > Startup, Task Manager > Startup apps): a binary
    # value per entry whose first byte is even when the entry is on and odd when the owner switched it off.
    $m = @{}
    try { $p = Get-ItemProperty -LiteralPath ($Hive + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\' + $Leaf) -ErrorAction Stop } catch { return $m }
    foreach ($v in $p.PSObject.Properties) { if ($v.Name -like 'PS*') { continue }; $b = $v.Value -as [byte[]]; if ($b -and $b.Length) { $m[$v.Name] = (($b[0] % 2) -eq 0) } }
    return $m
}
function Get-DWStartupItems {
    $out = New-Object 'System.Collections.Generic.List[object]'
    $approved = @{ 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' = (Get-DWStartupApproved 'HKCU:' 'Run'); 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' = (Get-DWStartupApproved 'HKLM:' 'Run'); 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' = (Get-DWStartupApproved 'HKLM:' 'Run32') }
    $folderApproved = @{ user = (Get-DWStartupApproved 'HKCU:' 'StartupFolder'); all = (Get-DWStartupApproved 'HKLM:' 'StartupFolder') }
    foreach ($k in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce')) {
        try { $p = Get-ItemProperty -LiteralPath $k -ErrorAction Stop } catch { continue }
        foreach ($v in $p.PSObject.Properties) { if ($v.Name -like 'PS*') { continue }; $out.Add([pscustomobject]@{ Name = $v.Name; Command = [string]$v.Value; Where = $(if ($k -like 'HKCU:*') { 'Startup (this user)' } else { 'Startup (all users)' }); Registry = ($k -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE'); ValueName = $v.Name; Enabled = $(if ($approved.ContainsKey($k) -and $approved[$k].ContainsKey($v.Name)) { [bool]$approved[$k][$v.Name] } else { $true }) }) }
    }
    foreach ($dir in @([Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup'))) {
        if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $target = $f.FullName
            if ($f.Extension -eq '.lnk') { try { $sh = New-Object -ComObject WScript.Shell; $target = [string]$sh.CreateShortcut($f.FullName).TargetPath } catch {} }
            $out.Add([pscustomobject]@{ Name = [IO.Path]::GetFileNameWithoutExtension($f.Name); Command = $target; Where = 'Startup folder'; Shortcut = $f.Name; ShortcutAllUsers = ($dir -eq [Environment]::GetFolderPath('CommonStartup')); Enabled = $(if ($dir -eq [Environment]::GetFolderPath('CommonStartup')) { $fa = $folderApproved.all } else { $fa = $folderApproved.user }; if ($fa.ContainsKey($f.Name)) { [bool]$fa[$f.Name] } else { $true }) })
        }
    }
    try {
        foreach ($t in @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.State -ne 'Disabled' -and [string]$_.TaskPath -notlike '\Microsoft\*' })) {
            $logon = @($t.Triggers | Where-Object { $_.CimClass.CimClassName -in @('MSFT_TaskLogonTrigger', 'MSFT_TaskBootTrigger') }).Count
            if (-not $logon) { continue }
            foreach ($a in @($t.Actions | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskExecAction' })) { $out.Add([pscustomobject]@{ Name = [string]$t.TaskName; Command = [string]$a.Execute; Where = 'Scheduled task at log-on/start'; TaskName = [string]$t.TaskName; TaskPath = [string]$t.TaskPath; TaskHidden = $(try { [bool]$t.Settings.Hidden } catch { $false }); Enabled = $true }) }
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
    $pix = Get-DWPackageIndex
    if (-not @($InstallFolders).Count) { try { $InstallFolders = @(Get-DeviceWatchInstalledSoftware | ForEach-Object { [string]$_.InstallLocation } | Where-Object { $_ }) } catch {} }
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
        $sig = Get-DWSignatureInfo $path $cache $pix
        # A blank description (" ") is no name: then the package's app name, else the file name.
        $desc = ([string](Get-DWRunValue $sig 'Description')).Trim()
        $pname = [string](Get-DWRunValue $sig 'PackageName')
        $nm = if ($pname) { $pname } elseif ($desc) { $desc } else { [IO.Path]::GetFileNameWithoutExtension($path) }
        if (-not $nm) { $nm = $first.ProcessName }
        $items.Add((New-DWRunningItem 'Program' $nm $path $sig $folders @{ Count = $g.Count; MemoryMB = [int]($mem / 1MB) }))
    }
    if ($ProgressState) { $ProgressState['Phase'] = 'Reading startup items...' }
    foreach ($s in @(Get-DWStartupItems)) { $path = Get-DWExecutablePath $s.Command; $sig = Get-DWSignatureInfo $path $cache $pix; $ex = @{ Where = $s.Where }; foreach ($pn in @('Registry', 'ValueName', 'Shortcut', 'ShortcutAllUsers', 'TaskName', 'TaskPath', 'TaskHidden', 'Enabled')) { if ($s.PSObject.Properties[$pn]) { $ex[$pn] = $s.$pn } }; $items.Add((New-DWRunningItem 'Startup' $s.Name $path $sig $folders $ex)) }
    if ($ProgressState) { $ProgressState['Phase'] = 'Reading services and drivers...' }
    try {
        foreach ($svc in @(Get-CimInstance Win32_Service -ErrorAction Stop)) {
            # 0.10 (owner feedback): Windows hides some of its own services' details from a normal user (no file, start
            # mode "Unknown"). The service's registry entry is read instead; a service hosted by svchost is judged by its
            # DLL. Windows' own description of the service is kept - it says what the service is.
            $reg = Get-DWServiceRegistry ([string]$svc.Name)
            $path = Get-DWExecutablePath ([string]$svc.PathName); if (-not $path -and $reg.ImagePath) { $path = Get-DWExecutablePath $reg.ImagePath }
            if ($path -match '(?i)\\svchost\.exe$') { if (-not $reg.ServiceDll -or $reg.ServiceDll -match '(?i)^[A-Z]:\\Windows\\(System32|SysWOW64)\\') { continue }; $path = $reg.ServiceDll }
            $mode = [string]$svc.StartMode; if ((-not $mode -or $mode -eq 'Unknown') -and $reg.Start) { $mode = $reg.Start }
            $desc = ([string]$svc.Description).Trim(); if (-not $desc) { $desc = $reg.Description }
            $extra = @{ State = [string]$svc.State; StartMode = $mode; ServiceName = [string]$svc.Name; ServiceDescription = $desc }
            if (-not $path) {
                # Nothing says which file it runs. Not "unsigned": unknown. Listed so the owner sees it, with Windows' description.
                $items.Add((New-DWRunningItem 'Service' ([string]$svc.DisplayName) '' ([pscustomobject]@{ Status = 'Hidden'; Signer = ''; Company = '' }) $folders $extra)); continue
            }
            $sig = Get-DWSignatureInfo $path $cache $pix
            if ((Test-DWMicrosoftItem $sig $path) -and $sig.Status -ne 'Missing') { continue }
            $items.Add((New-DWRunningItem 'Service' ([string]$svc.DisplayName) $path $sig $folders $extra))
        }
    } catch { Write-DWActivity -Area 'running' -Level 'Warn' -Message 'Services could not be read.' -ErrorRecord $_ }
    try {
        foreach ($drv in @(Get-CimInstance Win32_SystemDriver -Filter "State='Running'" -ErrorAction Stop)) {
            $path = Get-DWExecutablePath ([string]$drv.PathName); if ($path -match '^\\\?\?\\') { $path = $path.Substring(4) }
            if ($path -match '(?i)^\\SystemRoot\\') { $path = Join-Path $env:SystemRoot $path.Substring(12) }
            $sig = Get-DWSignatureInfo $path $cache $pix
            if (Test-DWMicrosoftItem $sig $path) { continue }
            $items.Add((New-DWRunningItem 'Driver' ([string]$drv.DisplayName) $path $sig $folders @{ State = 'Running' }))
        }
    } catch { Write-DWActivity -Area 'running' -Level 'Warn' -Message 'Drivers could not be read.' -ErrorRecord $_ }
    $all = @($items.ToArray())
    $flagged = @($all | Where-Object { @($_.Flags).Count })
    Write-DWActivity -Area 'running' -Message ('What''s running: ' + @($all | Where-Object Kind -eq 'Program').Count + ' programs, ' + @($all | Where-Object Kind -eq 'Startup').Count + ' startup items, ' + @($all | Where-Object Kind -eq 'Service').Count + ' third-party services, ' + @($all | Where-Object Kind -eq 'Driver').Count + ' third-party drivers; ' + $flagged.Count + ' flagged (' + ((@($flagged | ForEach-Object { @($_.Flags) }) | Group-Object | ForEach-Object { $_.Name + ' ' + $_.Count }) -join ', ') + ') in ' + $sw.ElapsedMilliseconds + ' ms.')
    [pscustomobject]@{ Items = $all; CheckedAt = [datetime]::Now }
}
function Protect-DWRunningPath([string]$Path, [string]$UserProfile = $env:USERPROFILE, [string]$UserName = $env:USERNAME) {
    # Shortens the owner's own folder to %USERPROFILE% and removes the account name from what is left.
    if (-not $Path) { return '' }
    $p = $Path
    if ($UserProfile -and $p.StartsWith($UserProfile, [StringComparison]::OrdinalIgnoreCase)) { $p = '%USERPROFILE%' + $p.Substring($UserProfile.Length) }
    if ($UserName -and $UserName.Length -ge 2) { $p = [regex]::Replace($p, '(?i)(?<=\\)' + [regex]::Escape($UserName) + '(?=\\|$)', '%USERNAME%') }
    return $p
}
function ConvertTo-DWRunningReport {
    # 0.10 (owner request): the What's running list as plain text, to paste into a chat or save. Program paths only:
    # no command lines, no window titles. The owner's folder becomes %USERPROFILE%; the PC name is never included.
    param([object[]]$Items, [switch]$IncludeWindows, [string]$Version = '', [datetime]$At = [datetime]::Now, [string]$UserProfile = $env:USERPROFILE, [string]$UserName = $env:USERNAME)
    $all = @($Items | Where-Object { $_ })
    $shown = @($all | Where-Object { $IncludeWindows -or -not [bool]$_.Microsoft -or @($_.Flags).Count })
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('Watch Dudu ' + $Version + ' - What''s running (' + $At.ToString('yyyy-MM-dd HH:mm') + ')')
    [void]$sb.AppendLine('Read-only list. Program paths only (no command lines). Your user folder is shown as %USERPROFILE%.')
    [void]$sb.AppendLine($(if ($IncludeWindows) { 'Windows'' own items are included.' } else { 'Windows'' own items are left out unless something looks wrong with them.' }))
    $flagged = @($shown | Where-Object { @($_.Flags).Count }).Count
    [void]$sb.AppendLine('Items: ' + $shown.Count + ' (' + (@(foreach ($k in @('Program', 'Startup', 'Service', 'Driver')) { $k + 's ' + @($shown | Where-Object { $_.Kind -eq $k }).Count }) -join ', ') + '); look wrong: ' + $flagged)
    $titles = [ordered]@{ Program = 'RUNNING PROGRAMS'; Startup = 'STARTS WITH WINDOWS'; Service = 'SERVICES'; Driver = 'DRIVERS' }
    foreach ($k in $titles.Keys) {
        $set = @($shown | Where-Object { $_.Kind -eq $k } | Sort-Object @{ Expression = { -(@($_.Flags).Count) } }, @{ Expression = { [string]$_.Name } })
        if (-not $set.Count) { continue }
        [void]$sb.AppendLine(); [void]$sb.AppendLine('== ' + $titles[$k] + ' (' + $set.Count + ')')
        foreach ($r in $set) {
            $parts = @([string]$r.Name, [string]$r.Maker, ('signature ' + $(if ([string]$r.Signature) { [string]$r.Signature } else { 'unknown' })))
            switch ($k) {
                'Program' { $parts += ([string]$(if ($r.PSObject.Properties['MemoryMB']) { $r.MemoryMB } else { 0 }) + ' MB'); if ($r.PSObject.Properties['Count'] -and [int]$r.Count -gt 1) { $parts += ([string]$r.Count + ' processes') } }
                'Startup' { if ($r.PSObject.Properties['Where']) { $parts += [string]$r.Where } }
                'Service' { $parts += (([string]$(if ($r.PSObject.Properties['State']) { $r.State } else { '' })) + ', ' + ([string]$(if ($r.PSObject.Properties['StartMode']) { $r.StartMode } else { '' }))) }
            }
            if ([bool]$r.Microsoft) { $parts += 'Windows' }
            $parts += (Protect-DWRunningPath ([string]$r.Path) $UserProfile $UserName)
            $mark = if (@($r.Flags).Count) { '[!] ' + (@($r.Flags) -join ', ') + ' | ' } else { '' }
            [void]$sb.AppendLine('- ' + $mark + ((@($parts | Where-Object { $_ }) | ForEach-Object { ([string]$_) -replace '[\r\n]+', ' ' }) -join ' | '))
        }
    }
    return $sb.ToString()
}
Export-ModuleMember -Function Get-DWServiceRegistry, Get-DWStartupApproved, Get-DWPackageInfo, Get-DWExecutablePath, Get-DWRunningFlags, Get-DeviceWatchRunning, Get-DWStartupItems, Protect-DWRunningPath, ConvertTo-DWRunningReport
