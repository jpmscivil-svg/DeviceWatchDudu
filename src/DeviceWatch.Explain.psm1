Set-StrictMode -Version 2.0
# 0.10 (owner request): the side panel of the Software and What's running tabs. It explains, in plain words, what the
# selected item is, what Windows and its maker say about it, whether an update is listed, and how it relates to the
# other tab. Everything comes from what was already read; nothing is fetched and nothing is changed.

function Get-DWXValue($Object, [string]$Name, $Default = '') {
    if ($null -eq $Object) { return $Default }
    $p = $Object.PSObject.Properties[$Name]; if ($null -eq $p -or $null -eq $p.Value) { return $Default }; return $p.Value
}
function New-DWXSection([string]$Title, [string[]]$Lines) {
    $l = @($Lines | Where-Object { $_ }); if (-not $l.Count) { return $null }
    [pscustomobject]@{ Title = $Title; Body = ($l -join [Environment]::NewLine); ActionLabel = ''; ActionVisibility = 'Collapsed'; Action = $null }
}
function Get-DWXFixAction($Item) {
    # 0.10 (owner request): the one place to go for this item, opened by a button under "How to stop or remove it".
    # Kind is one of a fixed list the app knows how to open; Hint says what to do once it is open.
    $kind = [string](Get-DWXValue $Item 'Kind'); $name = [string](Get-DWXValue $Item 'Name'); $missing = @(Get-DWXValue $Item 'Flags' @()) -contains 'Missing file'
    $a = { param($k, $label, $target, $hint) [pscustomobject]@{ Kind = $k; Label = $label; Target = $target; Hint = $hint } }
    switch ($kind) {
        'Startup' {
            $tn = [string](Get-DWXValue $Item 'TaskName'); $rk = [string](Get-DWXValue $Item 'Registry'); $sc = [string](Get-DWXValue $Item 'Shortcut')
            if ($tn) { $folder = (@(([string](Get-DWXValue $Item 'TaskPath') -split '\\') | Where-Object { $_ }) -join ' > '); return (& $a 'taskschd' 'Open Task Scheduler' '' ('In Task Scheduler: expand "Task Scheduler Library"' + $(if ($folder) { ', open ' + $folder } else { '' }) + $(if ([bool](Get-DWXValue $Item 'TaskHidden' $false)) { ' (turn on View > Show Hidden Tasks)' } else { '' }) + ', then right-click "' + $tn + '".')) }
            if ($rk -and $missing) { return (& $a 'regedit' 'Open Registry Editor at this entry' ('Computer\' + $rk) ('In Registry Editor: delete the value "' + [string](Get-DWXValue $Item 'ValueName' $name) + '" on the right.')) }
            if ($rk) { return (& $a 'startupapps' 'Open Startup apps' '' ('In Startup apps: switch off "' + $name + '".')) }
            if ($sc) { return (& $a 'startupfolder' 'Show the shortcut' $sc ('The Startup folder is open with "' + $sc + '" selected: delete it to stop it starting.')) }
        }
        'Service' { return (& $a 'services' 'Open Services' '' ('In Services: double-click "' + $name + '" and set Startup type to Disabled.')) }
        'Driver' { return (& $a 'devmgmt' 'Open Device Manager' '' 'In Device Manager: find the device this driver belongs to; or uninstall its program in Settings > Apps.') }
        'Program' { return (& $a 'taskmgr' 'Open Task Manager' '' ('In Task Manager: find "' + $name + '" under Processes to close it.')) }
    }
    return $null
}
function Test-DWXUnder([string]$Path, [string]$Folder) {
    if (-not $Path -or -not $Folder -or $Folder.Length -lt 4) { return $false }
    return $Path.StartsWith($Folder.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}
$script:KindText = @{
    Program = 'A program running now. Programs with a window show in the taskbar; others run in the background or in the notification area.'
    Startup = 'Starts by itself when you sign in to Windows. You can turn startup items on or off in Settings > Apps > Startup (Startup apps settings below).'
    Service = 'A Windows service: it runs in the background without a window, often before anyone signs in. "Auto" means it starts with Windows; "Manual" means it starts only when something needs it.'
    Driver  = 'A driver: low-level software that lets Windows talk to a piece of hardware or adds a system feature (audio routing, virtual devices, security tools). Drivers load with Windows.'
}
$script:FlagText = @{
    'Unsigned'      = 'Unsigned: the file carries no valid digital signature, so Windows cannot confirm who made it or that it is unchanged. Common for small free tools and home-made scripts; unusual for big-name software.'
    'Unusual place' = 'Unusual place: it runs from a temporary or downloads folder. Installed software normally lives in Program Files. Programs that run from Temp are often installers still running, but malware also uses these folders.'
    'Missing file'  = 'Missing file: Windows is set to start a file that no longer exists, usually left behind by an uninstalled program. It does nothing, but you can switch it off in Startup apps or Services.'
    'Not identified' = 'Not identified: Watch Dudu cannot tell what this is. It has no valid digital signature, it is not an app package, its file names no maker of its own, and no installed program owns its folder. That does not make it harmful, but check it: "Look it up online" searches for its file name, and a Microsoft Defender scan checks the file itself.'
}

# 0.10 (owner feedback): a path usually says what something belongs to - the maker's folder, the program, sometimes the
# device (...\Mouse\ROG STRIX CARRY\...). These helpers read that story from the path; they guess nothing else.
$script:DeviceWords = '^(?i)(mouse|mice|keyboard|keyboards|headset|headsets|headphones?|keypad|monitor|monitors|webcam|camera|controller|gamepad|printer|printers|speaker|speakers|microphone|mic|dock|docking|tablet|pen|wheel|joystick|router|charger)$'
function Get-DWXPathParts([string]$Path) {
    if (-not $Path) { return @() }
    $p = $Path -replace '^(?i)[A-Z]:\\(Program Files( \(x86\))?|ProgramData|Windows\\System32\\DriverStore\\FileRepository)\\', '' -replace '^(?i)[A-Z]:\\Users\\[^\\]+\\AppData\\(Local|Roaming|LocalLow)\\', '' -replace '^(?i)[A-Z]:\\', ''
    $parts = @($p -split '\\' | Where-Object { $_ })
    if ($parts.Count) { $parts = @($parts[0..([Math]::Max(0, $parts.Count - 2))]) }   # folders only
    if (@($p -split '\\' | Where-Object { $_ }).Count -le 1) { return @() }
    return $parts
}
function Get-DWXDeviceHint([string]$Path) {
    $parts = @(Get-DWXPathParts $Path)
    for ($i = 0; $i -lt $parts.Count; $i++) { if ($parts[$i] -match $script:DeviceWords) { return (@($parts[$i..([Math]::Min($i + 1, $parts.Count - 1))]) -join ' > ') } }
    return ''
}
function Get-DWXHowTo($Item) {
    # Where to turn it off or remove it yourself. Watch Dudu itself never changes any of these.
    $kind = [string](Get-DWXValue $Item 'Kind'); $name = [string](Get-DWXValue $Item 'Name'); $missing = @(Get-DWXValue $Item 'Flags' @()) -contains 'Missing file'
    $l = @()
    if ($missing) { $l += 'It points to a file that no longer exists, so switching it off or deleting it cannot break anything.' }
    switch ($kind) {
        'Startup' {
            $tn = [string](Get-DWXValue $Item 'TaskName'); $tp = [string](Get-DWXValue $Item 'TaskPath'); $rk = [string](Get-DWXValue $Item 'Registry'); $sc = [string](Get-DWXValue $Item 'Shortcut')
            if ($tn) {
                $folder = (@(($tp -split '\\') | Where-Object { $_ }) -join ' > ')
                $l += ('It is a scheduled task. Open Task Scheduler (button below). ' + $(if ($folder) { 'On the left, click the arrow next to "Task Scheduler Library" and open the folder ' + $folder + ' (the list on the right only shows tasks of the folder selected on the left). ' } else { 'Select "Task Scheduler Library" on the left. ' }) + $(if ([bool](Get-DWXValue $Item 'TaskHidden' $false)) { 'Its maker marked it hidden: turn on View > Show Hidden Tasks first. ' } else { '' }) + 'Right-click "' + $tn + '" and choose Disable (you can turn it back on) or Delete.')
            } elseif ($rk) {
                $l += ('Turn it off in Startup apps settings (button below): switch off "' + $name + '".' + $(if ($missing) { ' Windows sometimes hides entries whose file is gone; then remove it in Registry Editor: ' + $rk + ', delete the value "' + [string](Get-DWXValue $Item 'ValueName' $name) + '".' } else { '' }))
            } elseif ($sc) {
                $l += ('It is a shortcut in the ' + $(if ([bool](Get-DWXValue $Item 'ShortcutAllUsers' $false)) { 'all-users ' } else { '' }) + 'Startup folder. Open Startup folder (button below) and delete "' + $sc + '".')
            }
        }
        'Service' {
            $sn = [string](Get-DWXValue $Item 'ServiceName')
            $l += ('Open Services (button below), double-click "' + $name + '" and set Startup type to Disabled (you can set it back later).')
            if ($missing -and $sn) { $l += ('To delete a service whose file is gone: open Terminal as administrator and run: sc.exe delete "' + $sn + '"') }
        }
        'Driver' { $l += 'A driver is best removed with the program or device it came with: uninstall that program in Settings > Apps > Installed apps, or remove the device in Device Manager. Do not delete driver files by hand.' }
        'Program' { $l += 'To close it now, use Task Manager (button below). To stop it coming back, look for it under "Starts with Windows" and "Services", or uninstall the program it belongs to in Settings > Apps > Installed apps.' }
    }
    if ($l.Count) { $l += 'Watch Dudu shows the way; it never changes these for you.' }
    return $l
}
function Get-DWXWhy($Item, [string]$Owner) {
    # Likely reasons for each flag, from what the path and the PC show.
    $flags = @(Get-DWXValue $Item 'Flags' @()); $path = [string](Get-DWXValue $Item 'Path'); $dev = Get-DWXDeviceHint $path; $l = @()
    if ($flags -contains 'Missing file') {
        $ef = [string](Get-DWXValue $Item 'ExistingFolder')
        if ([bool](Get-DWXValue $Item 'FileFolderExists' $false)) { $l += 'Its folder is still there but the file is gone. Usually an update of the program replaced or dropped this part and left the startup entry behind.' }
        elseif ($ef -and $ef -match '^(?i)[A-Z]:\\(Program Files( \(x86\))?|ProgramData|Users\\[^\\]+\\AppData\\(Local|Roaming))?\\?$') { $l += 'The whole program folder is gone, so the program was most likely uninstalled and left this entry behind.' }
        elseif ($ef) { $l += ('Part of its folder is gone; ' + $ef + ' still exists. Usually the program, or an add-on of it, was removed or reorganised and left this entry behind.') }
        if ($Owner) { $l += ('The program that owns the folder, ' + $Owner + ', is still installed, so it was an add-on or an old part of it that went.') }
        if ($dev) { $l += ('It belongs to a device (' + $dev + '). If you no longer use that device, or its add-on was removed from the maker''s app, that explains it.') }
    }
    if ($flags -contains 'Unsigned' -and -not ($flags -contains 'Missing file')) { $l += 'Unsigned files are common for small tools, older programs and add-ons that makers did not bother to sign; less so for big-name software.' }
    if ($flags -contains 'Unusual place') { $l += 'Programs run from Temp or Downloads are usually installers or updaters still running; anything else from there deserves a look.' }
    if ($flags -contains 'Not identified') { $l += 'Nothing on this PC says what it is: no signature, no maker in the file, and no installed program owns its folder.' }
    return $l
}
function Get-DWSoftwareDetail {
    # Sections for one program on the Software tab. -Running: the What's running items, when that list has been read.
    [CmdletBinding()]
    param($Item, [object[]]$Running = $null, [hashtable]$Overrides = @{})
    if ($null -eq $Item) { return @() }
    $name = [string](Get-DWXValue $Item 'Name'); $pub = [string](Get-DWXValue $Item 'Publisher'); $grp = [string](Get-DWXValue $Item 'Group' 'Other')
    $loc = [string](Get-DWXValue $Item 'InstallLocation'); $scope = [string](Get-DWXValue $Item 'Scope')
    $out = New-Object 'System.Collections.Generic.List[object]'
    $lk0 = Get-DWXValue $Item 'Links' $null; $pkgDesc = if ($null -ne $lk0) { [string](Get-DWXValue $lk0 'Description') } else { '' }
    $what = @(
        $(if ($pkgDesc) { $pkgDesc + ' (description from its Windows Package Manager entry)' } elseif ([string](Get-DWXValue $Item 'WingetId') -and $null -eq $lk0) { 'Looking up its description in Windows Package Manager...' } elseif (-not [string](Get-DWXValue $Item 'WingetId')) { 'Windows Package Manager does not know this program, so there is no description to show. "Look it up online" searches for it.' } else { '' }),
        $(if ($pub) { 'Made by ' + $pub + ' (as the program registers itself with Windows).' } else { 'The program does not register a publisher with Windows.' }),
        $(if ($Overrides.ContainsKey($name)) { 'Group: ' + $grp + ' - you put it there.' } else { 'Group: ' + $grp + ' - worked out from its name and publisher. Use "Change group..." if that is wrong.' }),
        $(switch ($scope) { 'All users' { 'Installed for everyone on this PC.' } 'This user' { 'Installed for your account only.' } 'winget' { 'Windows Package Manager lists it, but it is not in Windows'' list of installed programs under this name (often a Microsoft Store app or a renamed program).' } default { '' } })
    )
    if ($grp -eq 'Runtimes & components') { $what += 'Runtimes are shared parts other programs need (Visual C++, .NET and similar). Several versions side by side is normal; removing one can break the program that uses it.' }
    $out.Add((New-DWXSection 'What it is' $what))
    $installed = [string](Get-DWXValue $Item 'Installed' 'Unknown'); $avail = [string](Get-DWXValue $Item 'Available'); $id = [string](Get-DWXValue $Item 'WingetId')
    $upd = @('Installed version: ' + $installed + '.')
    switch ([string](Get-DWXValue $Item 'Status')) {
        'Update available' { $upd += ('Update available: ' + $avail + ', listed by Windows Package Manager (winget).'); $upd += $(if ($id) { 'To update: use the program''s own "check for updates", or in Terminal run: winget upgrade --id ' + $id + ' (Watch Dudu never installs anything itself).' } else { 'To update: use the program''s own "check for updates".' }) }
        'No update listed' { $upd += 'Windows Package Manager lists no update. That is not proof it is the newest: winget only knows programs in its catalogue, and some makers publish there late.' }
        default { $upd += 'Updates not checked yet: press "Check for program updates".' }
    }
    $lk = Get-DWXValue $Item 'Links' $null
    if ($null -ne $lk) {
        if ([string](Get-DWXValue $lk 'ReleaseNotes') -or [string](Get-DWXValue $lk 'Homepage')) { $upd += 'Links from its Windows Package Manager entry are below (Release notes, Maker''s page). They come from the package catalogue, not from Watch Dudu.' }
        else { $upd += 'Its Windows Package Manager entry lists no release notes or maker''s page.' }
    } elseif ($id) { $upd += 'Press "Find release notes" for the links its Windows Package Manager entry lists.' }
    $out.Add((New-DWXSection 'Version and updates' $upd))
    $now = @()
    if ($null -ne $Running -and $loc) {
        $mine = @($Running | Where-Object { Test-DWXUnder ([string](Get-DWXValue $_ 'Path')) $loc })
        foreach ($k in @('Program', 'Startup', 'Service', 'Driver')) {
            $set = @($mine | Where-Object { [string](Get-DWXValue $_ 'Kind') -eq $k }); if (-not $set.Count) { continue }
            $label = switch ($k) { 'Program' { 'Running now' } 'Startup' { 'Starts with Windows' } 'Service' { 'Services' } 'Driver' { 'Drivers' } }
            $now += ($label + ': ' + (@($set | ForEach-Object { [string]$_.Name + $(if ($k -eq 'Program') { ' (' + [int](Get-DWXValue $_ 'MemoryMB' 0) + ' MB)' } elseif ($k -eq 'Service') { ' (' + [string](Get-DWXValue $_ 'State') + ', ' + [string](Get-DWXValue $_ 'StartMode') + ')' } else { '' }) }) -join '; ') + '.')
        }
        $flagged = @($mine | Where-Object { @(Get-DWXValue $_ 'Flags' @()).Count })
        if ($flagged.Count) { $now += ('Looks wrong: ' + (@($flagged | ForEach-Object { [string]$_.Name + ' (' + (@($_.Flags) -join ', ') + ')' }) -join '; ') + '. See What''s running for details.') }
        if (-not $mine.Count) { $now += 'Nothing from its folder is running, starting with Windows, or installed as a service or driver.' }
    } elseif ([bool](Get-DWXValue $Item 'Running' $false)) { $now += 'Running now. Open What''s running for its services, drivers and startup items.' }
    elseif (-not $loc) { $now += 'Windows does not record where it is installed, so Watch Dudu cannot tell what of it is running.' }
    else { $now += 'Not running now. Open What''s running to see whether it starts with Windows or has services.' }
    $out.Add((New-DWXSection 'On this PC now' $now))
    if ($loc) { $out.Add((New-DWXSection 'Where it is' @($loc))) }
    return @($out | Where-Object { $_ })
}

function Get-DWRunningDetail {
    # Sections for one item on the What's running tab. -Software: the Software tab's programs, when read.
    [CmdletBinding()]
    param($Item, [object[]]$Software = $null)
    if ($null -eq $Item) { return @() }
    $kind = [string](Get-DWXValue $Item 'Kind'); $path = [string](Get-DWXValue $Item 'Path')
    $out = New-Object 'System.Collections.Generic.List[object]'
    $ownerName = ''
    $flags = @(Get-DWXValue $Item 'Flags' @())
    $what = @()
    if ($flags -contains 'Not identified') { $what += 'Watch Dudu could not identify this item (see "Who made it").' }
    $pkName = [string](Get-DWXValue $Item 'PackageName')
    if ($pkName) { $what += ($(if ([string](Get-DWXValue $Item 'PackageKind') -eq 'System') { 'Part of the Windows app ' } else { 'Part of the Microsoft Store app ' }) + $pkName + $(if ([string](Get-DWXValue $Item 'PackageVersion')) { ' (package version ' + [string]$Item.PackageVersion + ')' } else { '' }) + '.') }
    $sdesc = [string](Get-DWXValue $Item 'ServiceDescription')
    if ($sdesc) { $what += ('Windows describes it as: "' + $sdesc + '"') }
    $what += [string]$script:KindText[$kind]
    $desc = [string](Get-DWXValue $Item 'Description'); $prod = [string](Get-DWXValue $Item 'Product'); $pv = [string](Get-DWXValue $Item 'ProductVersion')
    if ($desc -or $prod) { $what += ('The file describes itself as: ' + (@($desc, $prod | Where-Object { $_ } | Select-Object -Unique) -join ' - ') + $(if ($pv) { ' (version ' + $pv + ')' } else { '' }) + '.') }
    switch ($kind) {
        'Program' { $n = [int](Get-DWXValue $Item 'Count' 1); $what += ('Using about ' + [int](Get-DWXValue $Item 'MemoryMB' 0) + ' MB of memory' + $(if ($n -gt 1) { ' across ' + $n + ' processes' } else { '' }) + '.') }
        'Startup' { $w = [string](Get-DWXValue $Item 'Where'); if ($w) { $what += ('Registered: ' + $w + '.') }; if (-not [bool](Get-DWXValue $Item 'Enabled' $true)) { $what += 'Turned off: it is registered, but it is switched off in Startup apps, so Windows does not start it.' } }
        'Service' { $what += ('State: ' + [string](Get-DWXValue $Item 'State') + '; starts: ' + [string](Get-DWXValue $Item 'StartMode') + '.') }
    }
    if ([bool](Get-DWXValue $Item 'Microsoft' $false)) { $what += 'Part of Windows (signed by Microsoft).' }
    $parts = @(Get-DWXPathParts $path); if ($parts.Count -ge 2 -and -not $pkName) { $what += ('From its folder: ' + ($parts -join ' > ') + '.') }
    $devHint = Get-DWXDeviceHint $path; if ($devHint) { $what += ('It looks tied to a device: ' + $devHint + '.') }
    $out.Add((New-DWXSection 'What it is' $what))
    $sig = [string](Get-DWXValue $Item 'Signature'); $maker = [string](Get-DWXValue $Item 'Maker')
    $trust = @(switch ($sig) {
        'Valid' { 'Digitally signed by ' + $maker + '. The signature is valid, so the file is unchanged since its maker signed it.' }
        'Package' { 'Installed as an app package published by ' + ($maker -replace ' \((Microsoft Store app|Windows app package)\)$', '') + '. Windows checks the package''s signature when it installs or updates it; the program files inside a package are not signed one by one, which is normal.' }
        'NotSigned' { 'Not digitally signed. ' + $(if ($maker -and $maker -ne 'Unknown maker') { 'The file names its maker as ' + ($maker -replace ' \(not signed\)$', '') + ', but without a signature that cannot be checked.' } else { 'The file does not name its maker.' }) }
        'Missing' { 'The file is not there any more.' }
        'Hidden' { 'Windows does not show a normal user which file this service runs, so its maker cannot be checked here. Windows does this for some of its own protected services. To see the file, open Services as administrator, or look it up online.' }
        default { 'Signature status: ' + $(if ($sig) { $sig } else { 'unknown' }) + '. ' + $(if ($sig -match 'HashMismatch') { 'The file was changed after it was signed. Run a Microsoft Defender scan.' } elseif ($sig -match 'NotTrusted|UnknownError') { 'Windows does not trust the signature.' } else { '' }) }
    })
    foreach ($f in @(Get-DWXValue $Item 'Flags' @())) { if ($script:FlagText.ContainsKey([string]$f)) { $trust += $script:FlagText[[string]$f] } }
    if (@(Get-DWXValue $Item 'Flags' @()).Count) { $trust += 'Watch Dudu is not an antivirus. If you do not recognise it, run a Microsoft Defender scan (Windows Security below) before doing anything else.' }
    $out.Add((New-DWXSection 'Who made it' $trust))
    if ($pkName) {
        $out.Add((New-DWXSection 'Installed program' @(($(if ([string](Get-DWXValue $Item 'PackageKind') -eq 'System') { 'Windows app ' } else { 'Microsoft Store app ' }) + $pkName + $(if ([string](Get-DWXValue $Item 'PackageVersion')) { ', version ' + [string]$Item.PackageVersion } else { '' }) + '.'), $(if ([string](Get-DWXValue $Item 'PackageKind') -eq 'System') { 'Updated with Windows.' } else { 'Updated through the Microsoft Store (Library > Get updates). Store apps are not in the Software tab''s list of installed programs.' }))))
    } elseif ($null -ne $Software -and $path) {
        $own = @($Software | Where-Object { Test-DWXUnder $path ([string](Get-DWXValue $_ 'InstallLocation')) } | Sort-Object { -([string](Get-DWXValue $_ 'InstallLocation')).Length } | Select-Object -First 1)
        $belongs = if ($own.Count) {
            $s = $own[0]; $ownerName = [string]$s.Name
            @('Part of ' + [string]$s.Name + $(if ([string](Get-DWXValue $s 'Publisher')) { ' (' + [string]$s.Publisher + ')' } else { '' }) + ', version ' + [string](Get-DWXValue $s 'Installed' 'unknown') + '.',
              $(switch ([string](Get-DWXValue $s 'Status')) { 'Update available' { 'An update is listed: ' + [string]$s.Available + '. See the Software tab.' } 'No update listed' { 'Windows Package Manager lists no update for it.' } default { 'Program updates not checked yet (Software tab).' } }))
        } else { @('Not matched to an installed program (Windows records no install folder that contains it).') }
        $out.Add((New-DWXSection 'Installed program' $belongs))
    } elseif ($null -eq $Software -and -not $pkName) { $out.Add((New-DWXSection 'Installed program' @('Open the Software tab once to see which installed program this belongs to and whether it has an update.'))) }
    $why = @(Get-DWXWhy $Item $ownerName); if ($why.Count) { $out.Add((New-DWXSection 'Why it may be like this' $why)) }
    $how = @(Get-DWXHowTo $Item); if ($how.Count) { $hs = New-DWXSection 'How to stop or remove it' $how; $fx = Get-DWXFixAction $Item; if ($null -ne $fx -and $null -ne $hs) { $hs.ActionLabel = $fx.Label; $hs.ActionVisibility = 'Visible'; $hs.Action = $fx }; $out.Add($hs) }
    if ($path) { $out.Add((New-DWXSection 'Where it is' @($path))) }
    return @($out | Where-Object { $_ })
}
function Get-DWLookupUrl($Item) {
    # A web search for the file and its maker, opened only when the owner presses "Look it up online".
    $name = [string](Get-DWXValue $Item 'Name'); $path = [string](Get-DWXValue $Item 'Path'); $file = if ($path) { [IO.Path]::GetFileName($path) } else { '' }
    $maker = ([string](Get-DWXValue $Item 'Maker')) -replace ' \((not signed|driver signed by Microsoft|Microsoft Store app|Windows app package)\)$', '' -replace '^(Unknown (maker|publisher)|Not shown by Windows)$', ''
    if (-not $maker) { $maker = [string](Get-DWXValue $Item 'Publisher') }
    # The file name, the maker (or the maker's folder) and the device the path names make the best search.
    $parts = @(Get-DWXPathParts $path); $vendor = if ($parts.Count) { $parts[0] } else { '' }
    $dev = (Get-DWXDeviceHint $path) -replace '^[^>]+>\s*', ''
    $who = if ($maker) { $maker } else { $vendor }
    $sn = [string](Get-DWXValue $Item 'ServiceName'); $isSvc = [string](Get-DWXValue $Item 'Kind') -eq 'Service'
    $q = (@($file, $(if ($name -and (-not $file -or $name -ne [IO.Path]::GetFileNameWithoutExtension($file))) { $name } else { '' }), $(if ($isSvc -and $sn -and $sn -ne $name) { $sn } else { '' }), $(if ($who -ne 'Not shown by Windows') { $who } else { '' }), $dev, $(if ($isSvc -and -not $file) { 'Windows service' } else { '' }) | Where-Object { $_ } | Select-Object -Unique) -join ' ').Trim()
    if (-not $q) { return '' }
    return 'https://www.bing.com/search?q=' + [Uri]::EscapeDataString($q)
}
Export-ModuleMember -Function Get-DWXFixAction, Get-DWSoftwareDetail, Get-DWRunningDetail, Get-DWLookupUrl
