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
    [pscustomobject]@{ Title = $Title; Body = ($l -join [Environment]::NewLine) }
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

function Get-DWSoftwareDetail {
    # Sections for one program on the Software tab. -Running: the What's running items, when that list has been read.
    [CmdletBinding()]
    param($Item, [object[]]$Running = $null, [hashtable]$Overrides = @{})
    if ($null -eq $Item) { return @() }
    $name = [string](Get-DWXValue $Item 'Name'); $pub = [string](Get-DWXValue $Item 'Publisher'); $grp = [string](Get-DWXValue $Item 'Group' 'Other')
    $loc = [string](Get-DWXValue $Item 'InstallLocation'); $scope = [string](Get-DWXValue $Item 'Scope')
    $out = New-Object 'System.Collections.Generic.List[object]'
    $what = @(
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
    $flags = @(Get-DWXValue $Item 'Flags' @())
    $what = @()
    if ($flags -contains 'Not identified') { $what += 'Watch Dudu could not identify this item (see "Who made it").' }
    $pkName = [string](Get-DWXValue $Item 'PackageName')
    if ($pkName) { $what += ($(if ([string](Get-DWXValue $Item 'PackageKind') -eq 'System') { 'Part of the Windows app ' } else { 'Part of the Microsoft Store app ' }) + $pkName + $(if ([string](Get-DWXValue $Item 'PackageVersion')) { ' (package version ' + [string]$Item.PackageVersion + ')' } else { '' }) + '.') }
    $what += [string]$script:KindText[$kind]
    $desc = [string](Get-DWXValue $Item 'Description'); $prod = [string](Get-DWXValue $Item 'Product'); $pv = [string](Get-DWXValue $Item 'ProductVersion')
    if ($desc -or $prod) { $what += ('The file describes itself as: ' + (@($desc, $prod | Where-Object { $_ } | Select-Object -Unique) -join ' - ') + $(if ($pv) { ' (version ' + $pv + ')' } else { '' }) + '.') }
    switch ($kind) {
        'Program' { $n = [int](Get-DWXValue $Item 'Count' 1); $what += ('Using about ' + [int](Get-DWXValue $Item 'MemoryMB' 0) + ' MB of memory' + $(if ($n -gt 1) { ' across ' + $n + ' processes' } else { '' }) + '.') }
        'Startup' { $w = [string](Get-DWXValue $Item 'Where'); if ($w) { $what += ('Registered: ' + $w + '.') } }
        'Service' { $what += ('State: ' + [string](Get-DWXValue $Item 'State') + '; starts: ' + [string](Get-DWXValue $Item 'StartMode') + '.') }
    }
    if ([bool](Get-DWXValue $Item 'Microsoft' $false)) { $what += 'Part of Windows (signed by Microsoft).' }
    $out.Add((New-DWXSection 'What it is' $what))
    $sig = [string](Get-DWXValue $Item 'Signature'); $maker = [string](Get-DWXValue $Item 'Maker')
    $trust = @(switch ($sig) {
        'Valid' { 'Digitally signed by ' + $maker + '. The signature is valid, so the file is unchanged since its maker signed it.' }
        'Package' { 'Installed as an app package published by ' + ($maker -replace ' \((Microsoft Store app|Windows app package)\)$', '') + '. Windows checks the package''s signature when it installs or updates it; the program files inside a package are not signed one by one, which is normal.' }
        'NotSigned' { 'Not digitally signed. ' + $(if ($maker -and $maker -ne 'Unknown maker') { 'The file names its maker as ' + ($maker -replace ' \(not signed\)$', '') + ', but without a signature that cannot be checked.' } else { 'The file does not name its maker.' }) }
        'Missing' { 'The file is not there any more.' }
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
            $s = $own[0]
            @('Part of ' + [string]$s.Name + $(if ([string](Get-DWXValue $s 'Publisher')) { ' (' + [string]$s.Publisher + ')' } else { '' }) + ', version ' + [string](Get-DWXValue $s 'Installed' 'unknown') + '.',
              $(switch ([string](Get-DWXValue $s 'Status')) { 'Update available' { 'An update is listed: ' + [string]$s.Available + '. See the Software tab.' } 'No update listed' { 'Windows Package Manager lists no update for it.' } default { 'Program updates not checked yet (Software tab).' } }))
        } else { @('Not matched to an installed program (Windows records no install folder that contains it).') }
        $out.Add((New-DWXSection 'Installed program' $belongs))
    } elseif ($null -eq $Software -and -not $pkName) { $out.Add((New-DWXSection 'Installed program' @('Open the Software tab once to see which installed program this belongs to and whether it has an update.'))) }
    if ($path) { $out.Add((New-DWXSection 'Where it is' @($path))) }
    return @($out | Where-Object { $_ })
}
function Get-DWLookupUrl($Item) {
    # A web search for the file and its maker, opened only when the owner presses "Look it up online".
    $name = [string](Get-DWXValue $Item 'Name'); $path = [string](Get-DWXValue $Item 'Path'); $file = if ($path) { [IO.Path]::GetFileName($path) } else { '' }
    $maker = ([string](Get-DWXValue $Item 'Maker')) -replace ' \((not signed|driver signed by Microsoft)\)$', '' -replace '^Unknown maker$', ''
    if (-not $maker) { $maker = [string](Get-DWXValue $Item 'Publisher') }
    $q = (@($file, $name, $maker | Where-Object { $_ } | Select-Object -Unique) -join ' ').Trim()
    if (-not $q) { return '' }
    return 'https://www.bing.com/search?q=' + [Uri]::EscapeDataString($q + ' what is it')
}
Export-ModuleMember -Function Get-DWSoftwareDetail, Get-DWRunningDetail, Get-DWLookupUrl
