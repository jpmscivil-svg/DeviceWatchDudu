# Workstream B: record once, judge many times.
# Every external input the decision pipeline reads passes through Invoke-DWTapePoint: the hardware and software
# inventory, the Windows Update search, installed companion apps, the platform, maker web pages and APIs, web search
# and AI proposals. Off (normal use): the live call runs unchanged. Record: the live call runs and its result, or its
# failure, is kept after sanitisation. Replay: nothing live runs; recorded results, recorded failures and injected
# faults are returned in order, so the production pipeline can be judged offline, deterministically, many times.
# The state lives in the AppDomain so that the app's worker runspaces share one recording.
Set-StrictMode -Version 2.0
$script:TapeSchema = 'devicewatch-tape/1'
$script:TapeSlot = 'DeviceWatch.Tape'
# Kinds whose values are public pages or API answers from a maker or Microsoft. They are kept as fetched (parsers need
# them byte for byte) and never hold anything from this PC.
$script:PublicKinds = @('http', 'http-json', 'http-page')
# Property names whose values identify this PC, its user or one physical unit. Values become stable per-tape tokens.
$script:PrivateNames = @('InstanceId', 'TmpInstanceId', 'PnpDeviceId', 'DeviceInstanceId', 'SerialNumber', 'Serial', 'ContainerId', 'UserName', 'ComputerName', 'MachineName', 'Hostname', 'InstallLocation', 'UninstallString', 'InstallSource', 'FilePath', 'ProtectedKey', 'ApiKey', 'Key', 'Token', 'Password', 'MacAddress', 'BluetoothAddress', 'Address')
function Get-DWTapeState { [AppDomain]::CurrentDomain.GetData($script:TapeSlot) }
function Set-DWTapeState($State) { [AppDomain]::CurrentDomain.SetData($script:TapeSlot, $State) }
function Get-DWTapeMode { $s = Get-DWTapeState; if ($null -eq $s) { 'Off' } else { [string]$s.Mode } }
function Test-DWTapeReplay { (Get-DWTapeMode) -eq 'Replay' }
function Test-DWTapeHasKind([string]$Kind) {
    # In a replay: does the recording hold any answer of this kind (for example web search or AI proposals)?
    $s = Get-DWTapeState; if ($null -eq $s -or $s.Mode -ne 'Replay') { return $false }
    foreach ($k in @($s.Queues.Keys)) { if (([string]$k).StartsWith($Kind + '|')) { return $true } }
    return $false
}
function New-DWTapeSalt { $b = New-Object byte[] 32; $r = [Security.Cryptography.RandomNumberGenerator]::Create(); try { $r.GetBytes($b) } finally { $r.Dispose() }; , $b }
function Get-DWTapeToken {
    # Stable within one recording (so identical devices stay identical and grouping still works), unlinkable across
    # recordings (the salt is random and never written). Hex keeps its length and case so parsers still accept it.
    param($State, [string]$Value, [switch]$Hex)
    $h = New-Object Security.Cryptography.HMACSHA256 (, [byte[]]$State.Salt)
    try { $d = -join ($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value)) | ForEach-Object { $_.ToString('x2') }) } finally { $h.Dispose() }
    if ($Hex) {
        while ($d.Length -lt $Value.Length) { $d += $d }
        $d = $d.Substring(0, $Value.Length)
        if ($Value -cmatch '^[0-9A-F]+$') { $d = $d.ToUpperInvariant() }
        return $d
    }
    return ('tok-' + $d.Substring(0, 12))
}
function Protect-DWTapeText {
    param($State, [string]$Text)
    if (-not $Text) { return $Text }
    $t = $Text
    # Device instance paths: the first two parts name the model; the third identifies one physical unit.
    $t = [regex]::Replace($t, '(?i)\b((?:USB|HID|PCI|BTHENUM|BTHLE|BTHLEDEVICE|BTH|SWD|ROOT|ACPI|HDAUDIO|DISPLAY|SCSI|STORAGE|NVME|USBSTOR|MMDEVAPI|UEFI|INTELAUDIO|MEDIA|TS_USB_HUB|WPDBUSENUMROOT)\\[^\\\s"'']+\\)([^\s"'',;]+)', { param($m) $m.Groups[1].Value + 'INST-' + (Get-DWTapeToken $State $m.Groups[2].Value).Substring(4) })
    $t = [regex]::Replace($t, '(?i)\b([A-Z]:\\Users\\)([^\\"'']+)', '$1<user>')
    $t = [regex]::Replace($t, '\\\\[A-Za-z0-9._-]+\\', '\\<host>\')
    $t = [regex]::Replace($t, '(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b', '<email>')
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME, $env:USERDOMAIN)) {
        if ($v -and $v.Length -ge 3 -and $v -notmatch '^(?i)(WORKGROUP|SYSTEM|USER|ADMIN|DEFAULT)$') { $t = [regex]::Replace($t, '(?i)(?<![A-Za-z0-9])' + [regex]::Escape($v) + '(?![A-Za-z0-9])', '<id>') }
    }
    # Long hex runs (serials, MAC addresses, keys), never dotted versions. Length-preserving.
    $t = [regex]::Replace($t, '(?<![0-9A-Fa-f.])[0-9A-Fa-f]{12,}(?![0-9A-Fa-f.])', { param($m) Get-DWTapeToken $State $m.Value -Hex })
    # Owner names in user-assigned device names ("Sam's headphones").
    $t = [regex]::Replace($t, "(?<![A-Za-z])[A-Z][a-z]+(?:'|\u2019)s\b", '<owner>''s')
    return $t
}
function Protect-DWTapeValue {
    # Deep copy with private values replaced. Unknown objects become property bags, so nothing live is kept.
    param($State, $Value, [int]$Depth = 0)
    if ($null -eq $Value) { return $null }
    if ($Depth -gt 12) { return $null }
    if ($Value -is [string]) { return (Protect-DWTapeText $State $Value) }
    if ($Value -is [ValueType]) { if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString('o') }; return $Value }
    if ($Value -is [byte[]]) { return $null }
    if ($Value -is [System.Collections.IDictionary]) {
        $o = [ordered]@{}
        foreach ($k in @($Value.Keys)) { $o[[string]$k] = Protect-DWTapeNamed $State ([string]$k) $Value[$k] $Depth }
        return [pscustomobject]$o
    }
    if ($Value -is [System.Collections.IEnumerable]) { return , @(foreach ($x in $Value) { Protect-DWTapeValue $State $x ($Depth + 1) }) }
    $o = [ordered]@{}
    foreach ($p in @($Value.PSObject.Properties)) { if ($p.MemberType -in @('NoteProperty', 'Property')) { $v = $null; try { $v = $p.Value } catch {}; $o[$p.Name] = Protect-DWTapeNamed $State $p.Name $v $Depth } }
    return [pscustomobject]$o
}
function Protect-DWTapeNamed($State, [string]$Name, $Value, [int]$Depth) {
    if ($Name -in $script:PrivateNames -and $null -ne $Value -and $Value -isnot [bool]) {
        if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) { return , @(foreach ($x in $Value) { if ($null -ne $x) { Get-DWTapeToken $State ([string]$x) } }) }
        $s = [string]$Value; if (-not $s) { return $s }
        if ($s -match '^[0-9A-Fa-f]{16,}$') { return (Get-DWTapeToken $State $s -Hex) }
        return (Get-DWTapeToken $State $s)
    }
    $r = Protect-DWTapeValue $State $Value ($Depth + 1)
    if ($r -is [array]) { return , $r }   # keep arrays (even of one) as arrays
    return $r
}
function Protect-DWTapeKey([string]$Key) {
    # Request keys are URLs or model-level labels. Credentials never reach a tape, even inside a query string.
    [regex]::Replace([string]$Key, '(?i)([?&](?:key|apikey|api_key|token|access_token|auth|signature|sig|password|secret)=)[^&#]*', '$1<removed>')
}
function Start-DWTapeRecording {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [string]$Note = '')
    if ($null -ne (Get-DWTapeState)) { throw 'A recording or replay is already active.' }
    $state = [hashtable]::Synchronized(@{ Mode = 'Record'; Path = [IO.Path]::GetFullPath($Path); Salt = (New-DWTapeSalt); Entries = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); StartedAt = [datetime]::UtcNow.ToString('o'); Note = $Note })
    Set-DWTapeState $state
}
function Test-DWTapePrivacy {
    # Fail-closed check on the serialized tape: nothing that names this PC or its user may be written.
    param([string]$Json)
    $problems = @()
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME)) { if ($v -and $v.Length -ge 3 -and $Json -match ('(?i)(?<![A-Za-z0-9])' + [regex]::Escape($v) + '(?![A-Za-z0-9])')) { $problems += 'an account or computer name' } }
    if ($Json -match '(?i)[A-Z]:\\\\Users\\\\(?!<user>)[^\\"]+') { $problems += 'a user profile path' }
    if ($Json -match '(?i)"(?:Authorization|Cookie|Set-Cookie)"\s*:') { $problems += 'a request credential' }
    return @($problems | Select-Object -Unique)
}
function Stop-DWTape {
    # Ends recording (writes the tape) or replay (returns what was read and what was missing).
    [CmdletBinding()]
    param()
    $s = Get-DWTapeState
    Set-DWTapeState $null
    if ($null -eq $s) { return $null }
    if ($s.Mode -eq 'Record') {
        $doc = [ordered]@{ schema = $script:TapeSchema; createdAt = $s.StartedAt; note = [string]$s.Note; entries = @($s.Entries.ToArray()) }
        $json = ConvertTo-Json -InputObject ([pscustomobject]$doc) -Depth 6 -Compress
        $bad = @(Test-DWTapePrivacy $json)
        if ($bad.Count) { throw ('The recording was not written because it would contain ' + ($bad -join ', ') + '.') }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($s.Path))
        [IO.File]::WriteAllText($s.Path, $json, (New-Object Text.UTF8Encoding $false))
        return [pscustomobject]@{ Mode = 'Record'; Path = $s.Path; Entries = $s.Entries.Count }
    }
    [pscustomobject]@{ Mode = 'Replay'; Reads = [int]$s.Reads; Unrecorded = @($s.Unrecorded.ToArray()); Faults = @($s.FaultsUsed.ToArray()); Failures = @($s.Failures.ToArray()) }
}
function Read-DWTape {
    param([Parameter(Mandatory = $true)][string]$Path)
    $t = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
    if ([string]$t.schema -ne $script:TapeSchema) { throw 'Not a DeviceWatch recording, or an unsupported version.' }
    return $t
}
function Start-DWTapeReplay {
    # Faults: @{ 'kind|key' = 'Timeout'|'Error'|'Malformed'|'Empty' } (key may be '*'); applied instead of the recording.
    [CmdletBinding()]
    param([string]$Path, $Tape = $null, [hashtable]$Faults = @{}, [hashtable]$ProgressState = $null, [int]$CancelAfterReads = 0)
    if ($null -ne (Get-DWTapeState)) { throw 'A recording or replay is already active.' }
    if ($null -eq $Tape) { $Tape = Read-DWTape $Path }
    $queues = @{}
    foreach ($e in @($Tape.entries)) { $k = [string]$e.Kind + '|' + [string]$e.Key; if (-not $queues.ContainsKey($k)) { $queues[$k] = New-Object Collections.ArrayList }; [void]$queues[$k].Add($e) }
    $state = [hashtable]::Synchronized(@{ Mode = 'Replay'; Queues = $queues; Used = @{}; Faults = $Faults; Reads = 0; ProgressState = $ProgressState; CancelAfter = $CancelAfterReads
        Unrecorded = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); FaultsUsed = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Failures = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) })
    Set-DWTapeState $state
}
function ConvertTo-DWTapeEntryValue($State, [string]$Kind, $Value) {
    $v = if ($Kind -in $script:PublicKinds) { $Value } else { Protect-DWTapeValue $State $Value }
    $shape = if ($null -eq $Value) { 'null' } elseif ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string] -and $Value -isnot [System.Collections.IDictionary]) { 'array' } else { 'scalar' }
    $wrapped = [pscustomobject]@{ v = $null }
    if ($shape -eq 'array') { $wrapped.v = [object[]]@($v) } else { $wrapped.v = $v }
    @{ Shape = $shape; Json = (ConvertTo-Json -InputObject $wrapped -Depth 12 -Compress) }
}
function ConvertFrom-DWTapeEntryValue($Entry) {
    if ([string]$Entry.Shape -eq 'null' -or -not $Entry.Json) { return $null }
    $v = ([string]$Entry.Json | ConvertFrom-Json).v
    if ([string]$Entry.Shape -eq 'array') { return , @($v) }
    return $v
}
function Get-DWTapeFaultValue([string]$Fault, $Original) {
    switch ($Fault) {
        'Timeout' { throw (New-Object TimeoutException 'The operation has timed out (injected fault).') }
        'Error' { throw (New-Object Net.WebException 'The remote server returned an error: (503) Server Unavailable (injected fault).') }
        'Empty' { if ($Original -is [string]) { return '' }; return $null }
        'Malformed' { if ($Original -is [string] -or $null -eq $Original) { return '<html><body><table><tr><td>{{ "version": 9' + [char]0 + '</td' }; return [pscustomobject]@{ Unexpected = 'malformed' } }
    }
    return $Original
}
function Invoke-DWTapePoint {
    # The one seam between DeviceWatch and the outside world. -Live is the real call; it receives -Argument.
    [CmdletBinding()]
    # -OnFault: for seams whose live code reports failure in its result instead of throwing (Windows Update), turns an
    # injected fault into that same result shape, so a fault replays exactly as the real failure would.
    param([Parameter(Mandatory = $true)][string]$Kind, [string]$Key = '', [Parameter(Mandatory = $true)][scriptblock]$Live, $Argument = $null, [scriptblock]$Keep = $null, [scriptblock]$OnFault = $null)
    $s = Get-DWTapeState
    if ($null -eq $s) { return (& $Live $Argument) }
    $Key = Protect-DWTapeKey $Key
    if ($s.Mode -eq 'Record') {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try {
            $value = & $Live $Argument
            $kept = if ($Keep) { & $Keep $value } else { $value }   # -Keep reduces what is retained (e.g. search: URLs only)
            $ev = ConvertTo-DWTapeEntryValue $s $Kind $kept
            [void]$s.Entries.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Ok'; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = $ev.Shape; Json = $ev.Json; Message = '' })
            return $value
        } catch {
            $msg = [string]$_.Exception.Message
            $outcome = if ($_.Exception -is [TimeoutException] -or $msg -match '(?i)timed? ?out|deadline') { 'Timeout' } else { 'Error' }
            [void]$s.Entries.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = $outcome; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = 'null'; Json = ''; Message = (Protect-DWTapeText $s ($msg.Substring(0, [Math]::Min(200, $msg.Length)))) })
            throw
        }
    }
    # Replay: never runs -Live.
    $k = $Kind + '|' + $Key
    $s.Reads = [int]$s.Reads + 1
    if ($s.CancelAfter -gt 0 -and $s.Reads -ge $s.CancelAfter -and $null -ne $s.ProgressState) { $s.ProgressState.CancelRequested = $true }
    $fault = $null
    if ($s.Faults.ContainsKey($k)) { $fault = [string]$s.Faults[$k] } elseif ($s.Faults.ContainsKey($Kind + '|*')) { $fault = [string]$s.Faults[$Kind + '|*'] }
    $entry = $null
    if ($s.Queues.ContainsKey($k)) {
        $q = $s.Queues[$k]; $i = if ($s.Used.ContainsKey($k)) { [int]$s.Used[$k] } else { 0 }; $s.Used[$k] = $i + 1
        $entry = $q[[Math]::Min($i, $q.Count - 1)]
    }
    if ($fault) {
        [void]$s.FaultsUsed.Add($k + '=' + $fault)
        [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = $fault; Injected = $true })
        $orig = if ($null -ne $entry -and $entry.Outcome -eq 'Ok') { ConvertFrom-DWTapeEntryValue $entry } else { '' }
        if ($OnFault -and $fault -ne 'Malformed') { return (& $OnFault $fault) }
        $fv = Get-DWTapeFaultValue $fault $orig
        if ($null -eq $fv) { return }   # nothing, exactly like a live call that returned nothing
        return $fv
    }
    if ($null -eq $entry) {
        [void]$s.Unrecorded.Add($k)
        [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'NotRecorded'; Injected = $false })
        throw (New-Object Net.WebException ('Not in the recording (offline replay): ' + $Kind))
    }
    switch ([string]$entry.Outcome) {
        'Ok' { $rv = ConvertFrom-DWTapeEntryValue $entry; if ($null -eq $rv) { return }; return $rv }
        'Timeout' { [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Timeout'; Injected = $false }); throw (New-Object TimeoutException ('The operation has timed out (recorded). ' + [string]$entry.Message)) }
        default { [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Error'; Injected = $false }); throw (New-Object Net.WebException ('Recorded failure: ' + [string]$entry.Message)) }
    }
}
function New-DWTapeEntry {
    # Builds an entry for a synthetic tape (tests and fixtures), in exactly the recorded form.
    param([string]$Kind, [string]$Key = '', $Value = $null, [ValidateSet('Ok', 'Timeout', 'Error')][string]$Outcome = 'Ok', [string]$Message = '')
    $fake = @{ Salt = (New-DWTapeSalt) }
    $ev = if ($Outcome -eq 'Ok') { ConvertTo-DWTapeEntryValue $fake $Kind $Value } else { @{ Shape = 'null'; Json = '' } }
    [pscustomobject]@{ Kind = $Kind; Key = (Protect-DWTapeKey $Key); Outcome = $Outcome; ElapsedMs = 0; Shape = $ev.Shape; Json = $ev.Json; Message = $Message }
}
function New-DWTape {
    param([object[]]$Entries = @(), [string]$Note = 'synthetic')
    [pscustomobject]@{ schema = $script:TapeSchema; createdAt = [datetime]::UtcNow.ToString('o'); note = $Note; entries = @($Entries) }
}
Export-ModuleMember -Function Test-DWTapeHasKind, Invoke-DWTapePoint, Start-DWTapeRecording, Start-DWTapeReplay, Stop-DWTape, Read-DWTape, Get-DWTapeMode, Test-DWTapeReplay, Protect-DWTapeValue, Protect-DWTapeText, Protect-DWTapeKey, Test-DWTapePrivacy, New-DWTapeEntry, New-DWTape, New-DWTapeSalt
