# CLAUDE-AUTHORED (0.10): local activity log, one file per session in %LOCALAPPDATA%\DeviceWatch\logs.
# Purpose: when something goes wrong, the owner can copy a log that shows what DeviceWatch did (which source it asked,
# what came back, how long it took, which error) without sending anything private.
# Privacy: every line passes Protect-DWActivityText (user name, PC name, personal paths, device instance IDs, MAC
# addresses, GUIDs, serials, e-mail addresses and URL query values are removed). Device names are logged only through
# Get-DWActivityName, which replaces user-settable names (Bluetooth) with a short token. Nothing is ever sent anywhere.
# Size: the newest 10 sessions are kept, and at most 5 MB in total; a session stops writing at 2 MB.
Set-StrictMode -Version 2.0
$script:KeepSessions = 10
$script:MaxTotalBytes = 5MB
$script:MaxSessionBytes = 2MB
function Get-DWActivityLogFolder {
    $root = if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }
    Join-Path $root 'DeviceWatch\logs'
}
function Protect-DWActivityText([string]$Text) {
    if (-not $Text) { return '' }
    $t = $Text
    # Personal paths and names first (longest first, so a profile path is not half-replaced by the user name).
    $pairs = @(
        @([Environment]::GetFolderPath('LocalApplicationData'), '%LOCALAPPDATA%'),
        @([Environment]::GetFolderPath('ApplicationData'), '%APPDATA%'),
        @([Environment]::GetFolderPath('UserProfile'), '%USERPROFILE%'),
        @([string]$env:USERDOMAIN, '<domain>'),
        @([string]$env:COMPUTERNAME, '<pc>'),
        @([string]$env:USERNAME, '<user>')
    )
    foreach ($p in ($pairs | Where-Object { $_[0] -and ([string]$_[0]).Length -ge 3 } | Sort-Object { ([string]$_[0]).Length } -Descending)) {
        $t = [regex]::Replace($t, [regex]::Escape([string]$p[0]), [string]$p[1], 'IgnoreCase')
    }
    $t = [regex]::Replace($t, '(?i)\b[A-Z]:\\Users\\[^\\\s"'']+', '%USERPROFILE%')
    # Device instance paths carry serials and per-unit IDs: keep only the bus name.
    $t = [regex]::Replace($t, '(?i)\b(PCI|USB|HID|HDAUDIO|BTHENUM|BTHLEDEVICE|BTHLE|BTH|SWD|ROOT|ACPI|SCSI|USBSTOR|STORAGE|DISPLAY|MONITOR|UEFI|INTELAUDIO|SD|MMDEVAPI)\\[^\s"'',;)]+', '$1\<id>')
    $t = [regex]::Replace($t, '(?i)\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b', '<mac>')
    $t = [regex]::Replace($t, '(?i)\{?\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b\}?', '<guid>')
    $t = [regex]::Replace($t, '(?i)\b(serial(?:\s*number)?|s/n|sn)\s*[:=#]?\s*[A-Za-z0-9\-]{4,}', '$1=<removed>')
    # URLs: keep scheme, host and path; drop user info and every query value.
    $t = [regex]::Replace($t, '(?i)\b(https?://)(?:[^/@\s]+@)?([^/\s?#]+)([^\s?#"'']*)(\?[^\s#"'']*)?', { param($m) $m.Groups[1].Value + $m.Groups[2].Value + $m.Groups[3].Value + $(if ($m.Groups[4].Success) { '?<query>' } else { '' }) })
    # E-mail addresses after URLs, so the user info of a URL (user:pw@host) is not mistaken for one.
    $t = [regex]::Replace($t, '(?i)\b[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}\b', '<email>')
    return $t
}
function Get-DWActivityName($Row) {
    # A product name helps diagnosis; a Bluetooth name can be a person's ("Ana's phone"), so it becomes a token.
    $name = [string]$(if ($null -ne $Row -and $Row.PSObject.Properties['Name']) { $Row.Name } else { $Row })
    $class = if ($null -ne $Row -and $Row.PSObject -and $Row.PSObject.Properties['PnpClass']) { [string]$Row.PnpClass } else { '' }
    $enum = if ($null -ne $Row -and $Row.PSObject -and $Row.PSObject.Properties['Enumerator']) { [string]$Row.Enumerator } else { '' }
    if ($class -eq 'Bluetooth' -or $enum -match '^(?i)BTH') {
        $sha = [Security.Cryptography.SHA256]::Create(); try { $h = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($name))[0..2] | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
        return 'Bluetooth device ' + $h
    }
    return (Protect-DWActivityText $name)
}
function Remove-DWOldActivityLogs([string]$Folder) {
    # Called before a new session starts: keep room for it (the newest 9 old sessions plus the new one make 10).
    $files = @(Get-ChildItem -LiteralPath $Folder -Filter 'session-*.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending)
    $total = 0L
    for ($i = 0; $i -lt $files.Count; $i++) {
        $total += $files[$i].Length
        if ($i -ge ($script:KeepSessions - 1) -or $total -gt ($script:MaxTotalBytes - $script:MaxSessionBytes)) { Remove-Item -LiteralPath $files[$i].FullName -Force -ErrorAction SilentlyContinue }
    }
}
function Start-DWActivityLog {
    # Starts a session file and publishes it through the process environment, so worker runspaces in this process
    # (scans, checks) write to the same file. Returns the file path.
    [CmdletBinding()]
    param([switch]$Detailed, [string]$Version = '', [string]$Folder = (Get-DWActivityLogFolder))
    if (-not (Test-Path -LiteralPath $Folder)) { [void](New-Item -ItemType Directory -Path $Folder -Force) }
    Remove-DWOldActivityLogs $Folder
    $file = Join-Path $Folder ('session-' + [datetime]::Now.ToString('yyyyMMdd-HHmmss') + '-' + $PID + '.log')
    [Environment]::SetEnvironmentVariable('DEVICEWATCH_ACTIVITY_LOG', $file, 'Process')
    [Environment]::SetEnvironmentVariable('DEVICEWATCH_ACTIVITY_DETAIL', $(if ($Detailed) { '1' } else { '0' }), 'Process')
    $os = [Environment]::OSVersion.Version
    $build = ''; try { $build = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).DisplayVersion } catch {}
    Write-DWActivity -Area 'session' -Message ('DeviceWatch ' + $Version + ' started; Windows ' + $os.Major + '.' + $os.Minor + '.' + $os.Build + $(if ($build) { ' (' + $build + ')' } else { '' }) + '; ' + $env:PROCESSOR_ARCHITECTURE + '; PowerShell ' + $PSVersionTable.PSVersion + '; detailed logging ' + $(if ($Detailed) { 'on' } else { 'off' }))
    return $file
}
function Set-DWActivityDetail([bool]$Detailed) { [Environment]::SetEnvironmentVariable('DEVICEWATCH_ACTIVITY_DETAIL', $(if ($Detailed) { '1' } else { '0' }), 'Process') }
function Test-DWActivityDetail { return ([Environment]::GetEnvironmentVariable('DEVICEWATCH_ACTIVITY_DETAIL', 'Process') -eq '1') }
function Write-DWActivity {
    # Level: Info (always), Detail (only with detailed logging), Warn, Error. Never throws: logging must not break a scan.
    [CmdletBinding()]
    param([string]$Area = 'app', [string]$Message = '', [ValidateSet('Info', 'Detail', 'Warn', 'Error')][string]$Level = 'Info', $ErrorRecord = $null)
    try {
        $file = [Environment]::GetEnvironmentVariable('DEVICEWATCH_ACTIVITY_LOG', 'Process')
        if (-not $file) { return }
        if ($Level -eq 'Detail' -and -not (Test-DWActivityDetail)) { return }
        $text = $Message
        if ($null -ne $ErrorRecord) {
            $ex = if ($ErrorRecord -is [Management.Automation.ErrorRecord]) { $ErrorRecord.Exception } else { $ErrorRecord }
            $where = if ($ErrorRecord -is [Management.Automation.ErrorRecord] -and $ErrorRecord.InvocationInfo) { ' at ' + [IO.Path]::GetFileName([string]$ErrorRecord.InvocationInfo.ScriptName) + ':' + $ErrorRecord.InvocationInfo.ScriptLineNumber } else { '' }
            $text = ($text + ' | ' + $ex.GetType().Name + ': ' + $ex.Message + $where).Trim(' ', '|')
        }
        $line = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ') + ' ' + $Level.ToUpperInvariant().PadRight(6) + ' [' + $Area + '] ' + (Protect-DWActivityText (($text -replace '[\r\n]+', ' ').Trim()))
        $mutex = New-Object Threading.Mutex($false, 'Local\DeviceWatchActivityLog')
        $owned = $false
        try {
            try { $owned = $mutex.WaitOne(2000) } catch [Threading.AbandonedMutexException] { $owned = $true }
            $fi = New-Object IO.FileInfo $file
            if ($fi.Exists -and $fi.Length -gt $script:MaxSessionBytes) { return }
            [IO.File]::AppendAllText($file, $line + "`r`n", (New-Object Text.UTF8Encoding $false))
        } finally { if ($owned) { $mutex.ReleaseMutex() }; $mutex.Dispose() }
    } catch {}
}
function Get-DWActivityDiagnostics {
    # What "Copy diagnostics" puts on the clipboard: the newest sessions (current first), already sanitised.
    [CmdletBinding()]
    param([int]$Sessions = 3, [string]$Folder = (Get-DWActivityLogFolder), [int]$MaxChars = 200000)
    $files = @(Get-ChildItem -LiteralPath $Folder -Filter 'session-*.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First $Sessions)
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('DeviceWatch diagnostics (' + $files.Count + ' session(s), newest first). Personal names, paths and device IDs are removed.')
    foreach ($f in $files) {
        [void]$sb.AppendLine(''); [void]$sb.AppendLine('===== ' + $f.Name + ' =====')
        $body = ''; try { $fs = New-Object IO.FileStream($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite); try { $body = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() } } catch { $body = '(could not be read)' }
        [void]$sb.Append((Protect-DWActivityText $body))
        if ($sb.Length -gt $MaxChars) { break }
    }
    $s = $sb.ToString(); if ($s.Length -gt $MaxChars) { $s = $s.Substring(0, $MaxChars) + "`r`n(truncated)" }
    return $s
}
Export-ModuleMember -Function Get-DWActivityLogFolder, Protect-DWActivityText, Get-DWActivityName, Start-DWActivityLog, Set-DWActivityDetail, Test-DWActivityDetail, Write-DWActivity, Get-DWActivityDiagnostics
