# Workstream B: record once, judge many times.
# Every external input the decision pipeline reads passes through Invoke-DWTapePoint: the hardware and software
# inventory, the Windows Update search, installed companion apps, the platform, maker web pages and APIs, web search
# and AI proposals. Off (normal use): the live call runs unchanged. Record: the live call runs and an explicit
# projection of its result (G32: only listed fields of each input type are kept, everything else is dropped), or its
# failure, is kept. Replay: nothing live runs; recorded results, recorded failures and injected faults are returned in
# order. Each recorded answer is used exactly as many times as it was recorded (G33): an extra read fails explicitly,
# and answers never read are reported. The state lives in the AppDomain so the app's worker runspaces share it.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')   # 0.10: activity log at the seam (no-op unless a session log is open)
$script:TapeSchema = 'devicewatch-tape/2'
$script:TapeSlot = 'DeviceWatch.Tape'
# ---------------- G32: explicit projections, one per input type ----------------
# Component rows (inventory and utilities): the only fields a recording keeps. Unlisted fields, including any
# private dictionary keys, never reach a tape.
$script:RowFields = @('Id', 'Name', 'PhysicalName', 'Kind', 'Provider', 'Manufacturer', 'InstalledVersion', 'MakerVersion', 'AvailableVersion', 'Status', 'StatusLabel', 'Evidence', 'Description', 'MatchDetails', 'Cost', 'SourceName', 'SourceUrl', 'ActionLabel', 'ActionTarget', 'ReleaseNotes', 'Method', 'CheckedAt', 'WindowsUpdateTitle', 'PrivateHardwareIds', 'PrivateCompatibleIds', 'Category', 'PhysicalKey', 'PnpClass', 'Enumerator', 'HasProblem', 'ConnectionState', 'VersionScope', 'DriverDate', 'NameSource')
$script:OfferFields = @('Id', 'Title', 'DriverClass', 'HardwareIds', 'Provider', 'Manufacturer', 'Model', 'DriverDate', 'BrowseOnly', 'IsHidden', 'ReleaseNotes')
$script:ScanFields = @('Success', 'Partial', 'Cancelled', 'TimedOut', 'Notices', 'CheckedAt', 'CompletedAt', 'IncludesOptional', 'IncludesHidden', 'PolicyRestricted', 'PolicyReason', 'Isolated')
$script:SpecLabels = @('Computer', 'Processor', 'Memory', 'Graphics', 'Windows', 'Operating system', 'Motherboard', 'Board', 'BIOS', 'Storage')
# Names are kept only when Windows or the maker supplied them (never Bluetooth or software-device names, which users
# can set). Free text that a projection keeps is still scrubbed as a second layer.
$script:TrustedNameSources = @('DeviceReported', 'MonitorEdid', 'InfDescription')
$script:PublicKinds = @('http', 'http-json', 'http-page')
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
function Get-DWTV($o, [string]$n, $d = $null) {
    if ($null -eq $o) { return $d }
    if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($n) -and $null -ne $o[$n]) { return $o[$n] }; return $d }
    $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value }; return $d
}
function Test-DWTVHas($o, [string]$n) { if ($null -eq $o) { return $false }; if ($o -is [System.Collections.IDictionary]) { return $o.Contains($n) }; return ($null -ne $o.PSObject.Properties[$n]) }
function Test-DWTapeSynthetic($State) { return [bool](Get-DWTV $State 'Synthetic' $false) }
function Get-DWTapeToken {
    # Stable within one recording (identical devices stay identical, grouping still works), unlinkable across
    # recordings (random salt, never written). Hex keeps its length and case. Synthetic fixtures are not tokenised.
    param($State, [string]$Value, [switch]$Hex)
    if (Test-DWTapeSynthetic $State) { return $Value }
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
    # Second layer for the free-text fields a projection keeps.
    param($State, [string]$Text)
    if (-not $Text) { return $Text }
    if (Test-DWTapeSynthetic $State) { return $Text }
    $t = $Text
    $t = [regex]::Replace($t, '(?i)\b((?:USB|HID|PCI|BTHENUM|BTHLE|BTHLEDEVICE|BTH|SWD|ROOT|ACPI|HDAUDIO|DISPLAY|SCSI|STORAGE|NVME|USBSTOR|MMDEVAPI|UEFI|INTELAUDIO|MEDIA|TS_USB_HUB|WPDBUSENUMROOT)\\[^\\\s"'']+\\)([^\s"'',;]+)', { param($m) $m.Groups[1].Value + 'INST-' + (Get-DWTapeToken $State $m.Groups[2].Value).Substring(4) })
    $t = [regex]::Replace($t, '(?i)\b([A-Z]:\\Users\\)([^\\"'']+)', '$1<user>')
    $t = [regex]::Replace($t, '\\\\[A-Za-z0-9._-]+\\', '\\<host>\')
    $t = [regex]::Replace($t, '(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b', '<email>')
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME, $env:USERDOMAIN)) {
        if ($v -and $v.Length -ge 3 -and $v -notmatch '^(?i)(WORKGROUP|SYSTEM|USER|ADMIN|DEFAULT)$') { $t = [regex]::Replace($t, '(?i)(?<![A-Za-z0-9])' + [regex]::Escape($v) + '(?![A-Za-z0-9])', '<id>') }
    }
    $t = [regex]::Replace($t, '(?i)\b(?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}\b', { param($m) Get-DWTapeToken $State $m.Value })   # MAC addresses
    $t = [regex]::Replace($t, '(?i)\b(serial(?:\s*(?:number|no\.?))?|s/n|sn)(\s*[:#=]?\s*)((?=[A-Z0-9-]*\d)[A-Z0-9][A-Z0-9-]{3,})', { param($m) $m.Groups[1].Value + $m.Groups[2].Value + (Get-DWTapeToken $State $m.Groups[3].Value) })   # labelled serials, hex or not
    $t = [regex]::Replace($t, '(?<![0-9A-Fa-f.])[0-9A-Fa-f]{12,}(?![0-9A-Fa-f.])', { param($m) Get-DWTapeToken $State $m.Value -Hex })
    $t = [regex]::Replace($t, "(?<![A-Za-z])[A-Z][a-z]+(?:'|\u2019)s\b", '<owner>''s')
    return $t
}
function Protect-DWTapeId($State, [string]$Value) {
    if (-not $Value) { return $Value }
    if ($Value -match '^[0-9A-Fa-f]{16,}$') { return (Get-DWTapeToken $State $Value -Hex) }
    return (Get-DWTapeToken $State $Value)
}
function Protect-DWTapeHardwareId($State, [string]$Id) {
    # Hardware and compatible IDs name a model ("USB\VID_x&PID_y&REV_z"). Anything with a third, per-unit part, a
    # MAC-like or long hex run, or an unexpected shape is replaced by a token.
    if (Test-DWTapeSynthetic $State) { return $Id }
    if ($Id -match '^[A-Za-z0-9_]{2,20}\\[^\\\s]{1,200}$' -and $Id -notmatch '(?<![0-9A-Fa-f])[0-9A-Fa-f]{12,}(?![0-9A-Fa-f])' -and $Id -notmatch '(?i)(?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}') { return $Id }
    return ('HWID-' + (Get-DWTapeToken $State $Id).Substring(4))
}
function Test-DWTapeKeptName($Row, [string]$Name) {
    # A device name is kept only when Windows or the maker reported it, and it cannot be one the user typed.
    $enum = [string](Get-DWTV $Row 'Enumerator' ''); $cat = [string](Get-DWTV $Row 'Category' ''); $src = [string](Get-DWTV $Row 'NameSource' '')
    if ($enum -match '^(?i)(BTH|SWD)' -or $cat -match '(?i)bluetooth') { return $false }
    if ($src -notin $script:TrustedNameSources) { return $false }   # G44: no provenance is not proof that a name is public
    if ($Name -match "(?i)'s\b|\u2019s\b|@|\d{7,}|[0-9A-F]{8,}|(?:[0-9A-F]{2}[:-]){3,}" -or $Name.Length -gt 120) { return $false }
    return $true
}
function ConvertTo-DWTapeRow($State, $Row) {
    $o = [ordered]@{}
    if ($null -eq $Row) { return $null }
    $syn = Test-DWTapeSynthetic $State
    foreach ($f in $script:RowFields) {
        if (-not (Test-DWTVHas $Row $f)) { continue }
        $v = Get-DWTV $Row $f $null
        switch ($f) {
            { $_ -in @('Id', 'PhysicalKey') } { $o[$f] = Protect-DWTapeId $State ([string]$v); break }
            { $_ -in @('Name', 'PhysicalName') } { $n = [string]$v; $o[$f] = $(if (-not $n -or $syn -or (Test-DWTapeKeptName $Row $n)) { Protect-DWTapeText $State $n } else { 'Device ' + (Get-DWTapeToken $State $n).Substring(4, 6) }); break }
            { $_ -in @('PrivateHardwareIds', 'PrivateCompatibleIds') } { $o[$f] = [object[]]@(@($v) | Where-Object { $null -ne $_ } | ForEach-Object { Protect-DWTapeHardwareId $State ([string]$_) }); break }
            { $_ -in @('SourceUrl', 'ActionTarget') } { $u = [string]$v; $o[$f] = $(if ($u -match '^(https://[^\s?#@]+|ms-settings:[a-z-]+)$') { $u } elseif ($u -match '^https://') { Protect-DWTapeKey $u } else { $null }); break }
            'HasProblem' { $o[$f] = [bool]$v; break }
            default { $o[$f] = $(if ($v -is [string]) { Protect-DWTapeText $State $v } elseif ($null -eq $v -or $v -is [ValueType]) { $v } else { Protect-DWTapeText $State ([string]$v) }) }
        }
    }
    [pscustomobject]$o
}
function ConvertTo-DWTapeProjection {
    # G32: the explicit projection for each input type. An input type without a projection is never recorded.
    param($State, [string]$Kind, $Value)
    if ($null -eq $Value) { return $null }
    switch ($Kind) {
        'inventory' {
            $specs = @(foreach ($s in @(Get-DWTV $Value 'Specs' @())) { $l = [string](Get-DWTV $s 'Label' ''); if ($l -in $script:SpecLabels) { [pscustomobject]@{ Label = $l; Value = (Protect-DWTapeText $State ([string](Get-DWTV $s 'Value' ''))) } } })
            return [pscustomobject]@{ Items = [object[]]@(@(Get-DWTV $Value 'Items' @()) | Where-Object { $null -ne $_ } | ForEach-Object { ConvertTo-DWTapeRow $State $_ }); Notices = [object[]]@(@(Get-DWTV $Value 'Notices' @()) | Where-Object { $null -ne $_ } | ForEach-Object { Protect-DWTapeText $State ([string]$_) })
                SystemModel = (Protect-DWTapeText $State ([string](Get-DWTV $Value 'SystemModel' ''))); BoardModel = (Protect-DWTapeText $State ([string](Get-DWTV $Value 'BoardModel' ''))); BoardMaker = (Protect-DWTapeText $State ([string](Get-DWTV $Value 'BoardMaker' ''))); BoardProduct = (Protect-DWTapeText $State ([string](Get-DWTV $Value 'BoardProduct' ''))); Specs = [object[]]$specs }
        }
        'utilities' { return ([object[]]@(@($Value) | Where-Object { $null -ne $_ } | ForEach-Object { ConvertTo-DWTapeRow $State $_ })) }
        'windows-update' {
            $o = [ordered]@{}
            foreach ($f in $script:ScanFields) { $v = Get-DWTV $Value $f $null; if ($f -eq 'Notices') { $o[$f] = [object[]]@(@($v) | Where-Object { $null -ne $_ } | ForEach-Object { Protect-DWTapeText $State ([string]$_) }) } elseif ($v -is [string]) { $o[$f] = Protect-DWTapeText $State $v } else { $o[$f] = $v } }
            $o['Updates'] = [object[]]@(foreach ($u in @(Get-DWTV $Value 'Updates' @())) { if ($null -eq $u) { continue }; $x = [ordered]@{}; foreach ($f in $script:OfferFields) { $v = Get-DWTV $u $f $null; if ($f -eq 'HardwareIds') { $x[$f] = [object[]]@(@($v) | Where-Object { $null -ne $_ } | ForEach-Object { Protect-DWTapeHardwareId $State ([string]$_) }) } elseif ($f -eq 'Id') { $x[$f] = Protect-DWTapeId $State ([string]$v) } elseif ($v -is [string]) { $x[$f] = Protect-DWTapeText $State $v } else { $x[$f] = $v } }; [pscustomobject]$x })
            return [pscustomobject]$o
        }
        'installed-apps' { return ([object[]]@(@($Value) | Where-Object { $null -ne $_ } | ForEach-Object { [pscustomobject]@{ Name = (Protect-DWTapeText $State ([string](Get-DWTV $_ 'Name' ''))); Publisher = (Protect-DWTapeText $State ([string](Get-DWTV $_ 'Publisher' ''))); Version = [string](Get-DWTV $_ 'Version' ''); Scope = [string](Get-DWTV $_ 'Scope' 'MakerApp') } })) }
        'platform' { return [pscustomobject]@{ Build = [int](Get-DWTV $Value 'Build' 0); Arch = [string](Get-DWTV $Value 'Arch' '') } }
        'http' { return [string]$Value }
        'http-json' { return $Value }
        'http-page' { return [pscustomobject]@{ Url = (Protect-DWTapeKey ([string](Get-DWTV $Value 'Url' ''))); Content = [string](Get-DWTV $Value 'Content' '') } }
        'search' { return [pscustomobject]@{ results = [object[]]@(@(Get-DWTV $Value 'results' @()) | Select-Object -First 5 | ForEach-Object { [pscustomobject]@{ url = (Protect-DWTapeKey ([string](Get-DWTV $_ 'url' ''))); title = '' } }) } }
        'ai' { return [pscustomobject]@{ Valid = [bool](Get-DWTV $Value 'Valid' $false); Pages = [object[]]@(@(Get-DWTV $Value 'Pages' @()) | ForEach-Object { Protect-DWTapeKey ([string]$_) }); Product = [string](Get-DWTV $Value 'Product' ''); Version = [string](Get-DWTV $Value 'Version' ''); VersionContext = [string](Get-DWTV $Value 'VersionContext' ''); Windows = (Get-DWTV $Value 'Windows' $null); Channel = [string](Get-DWTV $Value 'Channel' 'unknown'); Notes = '' } }
    }
    throw ('No recording projection is defined for input type "' + $Kind + '".')
}
function Test-DWTapePersonal([string]$Json) {
    # A public answer that names this PC or its user (a personalised response) is withheld from the recording.
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME)) { if ($v -and $v.Length -ge 3 -and $Json -match ('(?i)(?<![A-Za-z0-9])' + [regex]::Escape($v) + '(?![A-Za-z0-9])')) { return $true } }
    if ($Json -match '(?i)[A-Z]:\\\\Users\\\\(?!<user>)[^\\"]+' -or $Json -match '(?i)"(?:Authorization|Cookie|Set-Cookie)"\s*:') { return $true }
    return $false
}
function Protect-DWTapeKey([string]$Key) {
    # Request keys are URLs or model-level labels. Credentials never reach a tape, in a query string or as user info.
    $k = [regex]::Replace([string]$Key, '(?i)([?&;](?:key|apikey|api_key|api-key|token|access_token|id_token|auth|authorization|signature|sig|password|passwd|pwd|secret|session|sessionid|code)=)[^&#;]*', '$1<removed>')
    $k = [regex]::Replace($k, '(?i)^(https?://)[^/@\s]+@', '$1')
    return $k
}
function Protect-DWTapeValue {
    # Projects a value exactly as a recording of the named input type would keep it.
    param($State, $Value, [string]$Kind = 'inventory')
    return (ConvertTo-DWTapeProjection $State $Kind $Value)
}
function Test-DWInsideRepository([string]$Path) {
    $d = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
    while ($d) { if ([IO.Directory]::Exists((Join-Path $d '.git')) -or [IO.File]::Exists((Join-Path $d '.git'))) { return $true }; $p = [IO.Path]::GetDirectoryName($d); if (-not $p -or $p -eq $d) { break }; $d = $p }
    return $false
}
function Start-DWTapeRecording {
    # Recordings are unreviewed and stay on this PC: writing one inside a source repository is refused.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [string]$Note = '')
    if ($null -ne (Get-DWTapeState)) { throw 'A recording or replay is already active.' }
    if (Test-DWInsideRepository $Path) { throw 'Recordings are unreviewed and stay local; choose a folder outside any source repository.' }
    $state = [hashtable]::Synchronized(@{ Mode = 'Record'; Path = [IO.Path]::GetFullPath($Path); Salt = (New-DWTapeSalt); Synthetic = $false; Entries = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); StartedAt = [datetime]::UtcNow.ToString('o'); Note = $Note })
    Set-DWTapeState $state
}
function Test-DWTapePrivacy {
    param([string]$Json)
    $problems = @()
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME)) { if ($v -and $v.Length -ge 3 -and $Json -match ('(?i)(?<![A-Za-z0-9])' + [regex]::Escape($v) + '(?![A-Za-z0-9])')) { $problems += 'an account or computer name' } }
    if ($Json -match '(?i)[A-Z]:\\\\Users\\\\(?!<user>)[^\\"]+') { $problems += 'a user profile path' }
    if ($Json -match '(?i)"(?:Authorization|Cookie|Set-Cookie)"\s*:') { $problems += 'a request credential' }
    return @($problems | Select-Object -Unique)
}
function Stop-DWTape {
    [CmdletBinding()]
    param()
    $s = Get-DWTapeState
    Set-DWTapeState $null
    if ($null -eq $s) { return $null }
    if ($s.Mode -eq 'Record') {
        $doc = [ordered]@{ schema = $script:TapeSchema; review = 'unreviewed'; reviewStatus = 'unreviewed'; reviewDigest = ''; createdAt = $s.StartedAt; note = [string]$s.Note; entries = @($s.Entries.ToArray()) }
        $json = ConvertTo-Json -InputObject ([pscustomobject]$doc) -Depth 6 -Compress
        $bad = @(Test-DWTapePrivacy $json)
        if ($bad.Count) { throw ('The recording was not written because it would contain ' + ($bad -join ', ') + '.') }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($s.Path))
        [IO.File]::WriteAllText($s.Path, $json, (New-Object Text.UTF8Encoding $false))
        return [pscustomobject]@{ Mode = 'Record'; Path = $s.Path; Entries = $s.Entries.Count; Withheld = @($s.Entries.ToArray() | Where-Object { $_.Outcome -eq 'Withheld' }).Count }
    }
    # G33: every recorded answer not read is reported, with how many reads were left unused.
    $unread = @(foreach ($k in @($s.Queues.Keys)) { $total = 0; foreach ($e in @($s.Queues[$k])) { $total += [Math]::Max(1, [int](Get-DWTV $e 'Times' 1)) }; $used = if ($s.Used.ContainsKey($k)) { [int]$s.Used[$k] } else { 0 }; if ($used -lt $total) { $k + ' x' + ($total - $used) } })
    [pscustomobject]@{ Mode = 'Replay'; Reads = [int]$s.Reads; Unrecorded = @($s.Unrecorded.ToArray()); Exhausted = @($s.Exhausted.ToArray()); Unread = @($unread); Faults = @($s.FaultsUsed.ToArray()); Failures = @($s.Failures.ToArray()); ReadsByKey = $s.Used.Clone() }
}
function Read-DWTape {
    param([Parameter(Mandatory = $true)][string]$Path)
    $t = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
    if ([string]$t.schema -ne $script:TapeSchema) { throw 'Not a DeviceWatch recording, or an unsupported version.' }
    # G44: a tape kept anywhere that is shared (a source repository) must have passed an explicit privacy review.
    if ((Test-DWInsideRepository $Path) -and -not (Test-DWTapeShareable -Tape $t)) { throw 'This recording has not been reviewed for sharing, so it is not used from a shared folder.' }
    return $t
}
# ---------------- G44: private local recordings vs explicitly reviewed recordings ----------------
# Automatic sanitisation reduces what a recording holds; it is not a guarantee of anonymity (a public page can still
# be personalised in ways no rule recognises). Every recording therefore starts private and "unreviewed". Only a person
# who has read the summary (tools\Review-DeviceWatchTape.ps1) can mark it reviewed, and the mark is bound to the exact
# content by a digest: any later change makes it unreviewed again.
# G44: the review covers the whole document. Only the approval's own fields are left out of the digest.
$script:ApprovalFields = @('reviewStatus', 'reviewDigest', 'reviewedAt')
function Get-DWTapeDigest($Tape) {
    $names = if ($Tape -is [Collections.IDictionary]) { @($Tape.Keys | ForEach-Object { [string]$_ }) } else { @($Tape.PSObject.Properties | ForEach-Object { $_.Name }) }
    $doc = [ordered]@{}
    foreach ($n in @($names | Sort-Object -CaseSensitive)) { if ($n -notin $script:ApprovalFields) { $doc[$n] = $(if ($Tape -is [Collections.IDictionary]) { $Tape[$n] } else { $Tape.$n }) } }
    $json = ConvertTo-Json -InputObject $doc -Depth 12 -Compress
    $sha = [Security.Cryptography.SHA256]::Create(); try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('devicewatch-tape-review/2|' + $json)) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
}
function Test-DWTapeShareable {
    param([string]$Path = '', $Tape = $null)
    if ($null -eq $Tape) { $Tape = [IO.File]::ReadAllText($Path) | ConvertFrom-Json }
    $rv = Get-DWTV $Tape 'review' ''
    if ([string]$rv -eq 'synthetic') { return $false }
    if ([string](Get-DWTV $Tape 'reviewStatus' '') -ne 'reviewed') { return $false }
    return ([string](Get-DWTV $Tape 'reviewDigest' '') -eq (Get-DWTapeDigest $Tape))
}
function Get-DWTapeReviewSummary {
    # What a reviewer must read before approving: every input, every name kept, every web host, every withheld answer.
    param([Parameter(Mandatory = $true)][string]$Path)
    $t = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
    $names = New-Object 'System.Collections.Generic.List[string]'; $hosts = @{}
    foreach ($e in @($t.entries)) {
        if ([string]$e.Key -match '^https?://([^/]+)') { $hosts[$matches[1].ToLowerInvariant()] = $true }
        if ([string]$e.Kind -in @('inventory', 'utilities') -and $e.Json) { foreach ($m in [regex]::Matches([string]$e.Json, '"(?:Name|PhysicalName|SystemModel|BoardModel)":"([^"]*)"')) { if (-not $names.Contains($m.Groups[1].Value)) { $names.Add($m.Groups[1].Value) } } }
    }
    [pscustomobject]@{ Review = [string](Get-DWTV $t 'reviewStatus' 'unreviewed'); Entries = @($t.entries).Count
        Kinds = @(@($t.entries) | Group-Object Kind | ForEach-Object { $_.Name + ' x' + $_.Count })
        Withheld = @(@($t.entries) | Where-Object { $_.Outcome -eq 'Withheld' } | ForEach-Object { [string]$_.Kind + ' ' + [string]$_.Key })
        NamesKept = @($names.ToArray() | Sort-Object); WebHosts = @($hosts.Keys | Sort-Object); Digest = (Get-DWTapeDigest $t) }
}
function Approve-DWTapeForSharing {
    # Explicit privacy review. The summary is only an aid: it does not replace inspecting every recorded entry (and the
    # document's other fields) before sharing. The approval is bound to all substantive content of the document.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$ExpectedDigest, [switch]$IHaveReviewedEveryEntry)
    if (-not $IHaveReviewedEveryEntry) { throw 'A recording is marked shareable only after someone has inspected every recorded entry, not just the summary (-IHaveReviewedEveryEntry).' }
    $t = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
    $d = Get-DWTapeDigest $t
    if ($d -ne $ExpectedDigest) { throw 'The recording changed since it was reviewed; review it again.' }
    $t | Add-Member NoteProperty reviewStatus 'reviewed' -Force; $t | Add-Member NoteProperty reviewedAt ([datetime]::UtcNow.ToString('o')) -Force; $t | Add-Member NoteProperty reviewDigest $d -Force
    [IO.File]::WriteAllText($Path, (ConvertTo-Json -InputObject $t -Depth 8 -Compress), (New-Object Text.UTF8Encoding $false))
}
function Start-DWTapeReplay {
    # Faults: @{ 'kind|key' = 'Timeout'|'Error'|'Malformed'|'Empty' } (key may be '*'); applied instead of the recording.
    [CmdletBinding()]
    param([string]$Path, $Tape = $null, [hashtable]$Faults = @{}, [hashtable]$ProgressState = $null, [int]$CancelAfterReads = 0)
    if ($null -ne (Get-DWTapeState)) { throw 'A recording or replay is already active.' }
    if ($null -eq $Tape) { $Tape = Read-DWTape $Path }
    if ([string]$Tape.schema -ne $script:TapeSchema) { throw 'Not a DeviceWatch recording, or an unsupported version.' }
    $queues = @{}
    foreach ($e in @($Tape.entries)) { $k = [string]$e.Kind + '|' + [string]$e.Key; if (-not $queues.ContainsKey($k)) { $queues[$k] = New-Object Collections.ArrayList }; [void]$queues[$k].Add($e) }
    $state = [hashtable]::Synchronized(@{ Mode = 'Replay'; Queues = $queues; Used = @{}; Faults = $Faults; Reads = 0; ProgressState = $ProgressState; CancelAfter = $CancelAfterReads
        Unrecorded = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Exhausted = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); FaultsUsed = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Failures = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) })
    Set-DWTapeState $state
}
function ConvertTo-DWTapeEntryValue($State, [string]$Kind, $Value) {
    $v = ConvertTo-DWTapeProjection $State $Kind $Value
    $shape = if ($null -eq $Value) { 'null' } elseif ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string] -and $Value -isnot [System.Collections.IDictionary]) { 'array' } else { 'scalar' }
    $wrapped = [pscustomobject]@{ v = $null }
    if ($shape -eq 'array') { $wrapped.v = [object[]]@($v) } else { $wrapped.v = $v }
    $json = ConvertTo-Json -InputObject $wrapped -Depth 12 -Compress
    @{ Shape = $shape; Json = $json; Personal = (($Kind -in $script:PublicKinds) -and -not (Test-DWTapeSynthetic $State) -and (Test-DWTapePersonal $json)) }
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
function Get-DWTapeNextEntry($State, [string]$Key) {
    # G33: entries are consumed in order, each exactly Times times (default once). $null when exhausted.
    $q = $State.Queues[$Key]; $used = if ($State.Used.ContainsKey($Key)) { [int]$State.Used[$Key] } else { 0 }
    $State.Used[$Key] = $used + 1
    $n = 0
    foreach ($e in @($q)) { $n += [Math]::Max(1, [int](Get-DWTV $e 'Times' 1)); if ($used -lt $n) { return $e } }
    return $null
}
function Get-DWTapeLogKey([string]$Kind, [string]$Key) {
    # Web inputs: the address without its query; other inputs: a short label (never a device list).
    if ($Kind -in @('http', 'http-json', 'http-page')) { return (Protect-DWTapeKey $Key) }
    if ($Kind -in @('search', 'ai')) { return ($Kind + ' request') }
    if ($Kind -eq 'installed-apps') { return ('installed apps named ' + ((@($Key -split '\|') | Select-Object -First 3) -join ' / ')) }
    return ($Kind + ' ' + $Key).Trim()
}
function Invoke-DWTapePoint {
    # The one seam between DeviceWatch and the outside world. -Live is the real call; it receives -Argument.
    # -OnFault: for seams whose live code reports failure in its result instead of throwing (Windows Update), turns an
    # injected fault into that same result shape, so a fault replays exactly as the real failure would.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Kind, [string]$Key = '', [Parameter(Mandatory = $true)][scriptblock]$Live, $Argument = $null, [scriptblock]$Keep = $null, [scriptblock]$OnFault = $null)
    $s = Get-DWTapeState
    if ($null -eq $s) {
        if (-not $env:DEVICEWATCH_ACTIVITY_LOG) { return (& $Live $Argument) }
        # 0.10 activity log: every external input is logged here once - what was asked, how it ended, how long it took.
        $lsw = [Diagnostics.Stopwatch]::StartNew()
        try { $lv = & $Live $Argument }
        catch {
            $lmsg = [string]$_.Exception.Message
            $lout = if ($_.Exception -is [TimeoutException] -or $lmsg -match '(?i)timed? ?out|deadline') { 'timed out' } else { 'failed' }
            Write-DWActivity -Area $Kind -Level 'Warn' -Message ((Get-DWTapeLogKey $Kind $Key) + ' ' + $lout + ' after ' + $lsw.ElapsedMilliseconds + ' ms: ' + $lmsg.Substring(0, [Math]::Min(300, $lmsg.Length)))
            throw
        }
        $lsize = if ($lv -is [string]) { ', ' + $lv.Length + ' chars' } elseif ($null -eq $lv) { ', no answer' } elseif ($lv -is [Collections.ICollection]) { ', ' + $lv.Count + ' item(s)' } else { '' }
        Write-DWActivity -Area $Kind -Level $(if ($Kind -in @('platform')) { 'Detail' } else { 'Info' }) -Message ((Get-DWTapeLogKey $Kind $Key) + ' ok in ' + $lsw.ElapsedMilliseconds + ' ms' + $lsize)
        return $lv
    }
    $Key = Protect-DWTapeKey $Key
    if ($s.Mode -eq 'Record') {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try { $value = & $Live $Argument }
        catch {
            $msg = [string]$_.Exception.Message
            $outcome = if ($_.Exception -is [TimeoutException] -or $msg -match '(?i)timed? ?out|deadline') { 'Timeout' } else { 'Error' }
            [void]$s.Entries.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = $outcome; Times = 1; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = 'null'; Json = ''; Message = (Protect-DWTapeText $s ($msg.Substring(0, [Math]::Min(200, $msg.Length)))) })
            throw
        }
        $entry = $null
        try {
            $kept = if ($Keep) { & $Keep $value } else { $value }
            $ev = ConvertTo-DWTapeEntryValue $s $Kind $kept
            if ($ev.Personal) { $entry = [pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Withheld'; Times = 1; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = 'null'; Json = ''; Message = 'withheld: the answer named this PC or its user' } }
            else { $entry = [pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Ok'; Times = 1; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = $ev.Shape; Json = $ev.Json; Message = '' } }
        } catch { $entry = [pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Withheld'; Times = 1; ElapsedMs = [int]$sw.ElapsedMilliseconds; Shape = 'null'; Json = ''; Message = 'withheld: no recording projection for this input' } }
        [void]$s.Entries.Add($entry)
        return $value
    }
    # Replay: never runs -Live.
    $k = $Kind + '|' + $Key
    $s.Reads = [int]$s.Reads + 1
    if ($s.CancelAfter -gt 0 -and $s.Reads -ge $s.CancelAfter -and $null -ne $s.ProgressState) { $s.ProgressState.CancelRequested = $true }
    $fault = $null
    if ($s.Faults.ContainsKey($k)) { $fault = [string]$s.Faults[$k] } elseif ($s.Faults.ContainsKey($Kind + '|*')) { $fault = [string]$s.Faults[$Kind + '|*'] }
    $entry = $null; $known = $s.Queues.ContainsKey($k)
    if ($known) { $entry = Get-DWTapeNextEntry $s $k }
    if ($fault) {
        [void]$s.FaultsUsed.Add($k + '=' + $fault)
        [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = $fault; Injected = $true })
        $orig = if ($null -ne $entry -and $entry.Outcome -eq 'Ok') { ConvertFrom-DWTapeEntryValue $entry } else { '' }
        if ($OnFault -and $fault -ne 'Malformed') { return (& $OnFault $fault) }
        $fv = Get-DWTapeFaultValue $fault $orig
        if ($null -eq $fv) { return }
        return $fv
    }
    if (-not $known) {
        [void]$s.Unrecorded.Add($k)
        [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'NotRecorded'; Injected = $false })
        throw (New-Object Net.WebException ('Not in the recording (offline replay): ' + $Kind))
    }
    if ($null -eq $entry) {
        [void]$s.Exhausted.Add($k)
        [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Exhausted'; Injected = $false })
        throw (New-Object IO.InvalidDataException ('The recording has no further answer for this request (offline replay, ' + $Kind + '): it was read more often than it was recorded.'))
    }
    switch ([string]$entry.Outcome) {
        'Ok' { $rv = ConvertFrom-DWTapeEntryValue $entry; if ($null -eq $rv) { return }; return $rv }
        'Timeout' { [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Timeout'; Injected = $false }); throw (New-Object TimeoutException ('The operation has timed out (recorded). ' + [string]$entry.Message)) }
        'Withheld' { [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Withheld'; Injected = $false }); throw (New-Object Net.WebException ('This answer was withheld from the recording for privacy (offline replay, ' + $Kind + ').')) }
        default { [void]$s.Failures.Add([pscustomobject]@{ Kind = $Kind; Key = $Key; Outcome = 'Error'; Injected = $false }); throw (New-Object Net.WebException ('Recorded failure: ' + [string]$entry.Message)) }
    }
}
function Invoke-DWBoundedPost {
    # G40/G45: one bounded HTTP POST for optional services (AI, web search). ONE absolute deadline covers the whole
    # operation (connecting, sending, waiting for headers and streaming the body): every step waits only for the time
    # still left, and the request is aborted when it runs out. Response size is capped; redirects are not followed.
    param([Parameter(Mandatory = $true)][string]$Url, [Parameter(Mandatory = $true)][string]$Body, [hashtable]$Headers = @{}, [ValidateRange(1, 120)][int]$TimeoutSec = 30, [ValidateRange(1024, 4194304)][int]$MaxBytes = 262144)
    $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSec)
    $left = { $ms = [int][Math]::Floor(($deadline - [datetime]::UtcNow).TotalMilliseconds); if ($ms -lt 0) { 0 } else { $ms } }
    $late = { param($q) try { $q.Abort() } catch {}; throw (New-Object TimeoutException ('The service did not finish answering within ' + $TimeoutSec + ' s.')) }
    $q = [Net.HttpWebRequest]::Create($Url); $q.Method = 'POST'; $q.ContentType = 'application/json'; $q.AllowAutoRedirect = $false; $q.UserAgent = 'DeviceWatch'
    $q.Timeout = $TimeoutSec * 1000; $q.ReadWriteTimeout = $TimeoutSec * 1000
    foreach ($k in @($Headers.Keys)) { $q.Headers[[string]$k] = [string]$Headers[$k] }
    $bytes = [Text.Encoding]::UTF8.GetBytes($Body); $q.ContentLength = $bytes.Length
    $ar = $q.BeginGetRequestStream($null, $null)
    if (-not $ar.AsyncWaitHandle.WaitOne((& $left))) { & $late $q }
    $rs = $q.EndGetRequestStream($ar)
    try { $w = $rs.BeginWrite($bytes, 0, $bytes.Length, $null, $null); if (-not $w.AsyncWaitHandle.WaitOne((& $left))) { & $late $q }; $rs.EndWrite($w) } finally { $rs.Dispose() }
    $r = $null
    try {
        $ar = $q.BeginGetResponse($null, $null)
        if (-not $ar.AsyncWaitHandle.WaitOne((& $left))) { & $late $q }
        try { $r = $q.EndGetResponse($ar) } catch [Net.WebException] { $r = $_.Exception.Response; if ($null -eq $r) { if ($_.Exception.Status -in @([Net.WebExceptionStatus]::Timeout, [Net.WebExceptionStatus]::RequestCanceled)) { & $late $q }; throw } }
        $code = [int]$r.StatusCode
        if ($code -lt 200 -or $code -ge 300) { throw ('The service answered HTTP ' + $code + '.') }
        if ($r.ContentLength -gt $MaxBytes) { throw ('The answer was larger than DeviceWatch accepts (' + $MaxBytes + ' bytes).') }
        $st = $r.GetResponseStream(); $ms = New-Object IO.MemoryStream; $buf = New-Object byte[] 16384
        try {
            while ($true) {
                $rd = $st.BeginRead($buf, 0, $buf.Length, $null, $null)
                if (-not $rd.AsyncWaitHandle.WaitOne((& $left))) { & $late $q }   # a slowly trickling body cannot outlive the deadline
                $n = $st.EndRead($rd)
                if ($n -le 0) { break }
                if ($ms.Length + $n -gt $MaxBytes) { try { $q.Abort() } catch {}; throw ('The answer was larger than DeviceWatch accepts (' + $MaxBytes + ' bytes).') }
                $ms.Write($buf, 0, $n)
            }
            return [Text.Encoding]::UTF8.GetString($ms.ToArray())
        } finally { $st.Dispose(); $ms.Dispose() }
    } finally { if ($null -ne $r) { $r.Close() } }
}
function New-DWTapeEntry {
    # Builds an entry for a synthetic tape (tests and fixtures) through the same projection as a recording, with
    # synthetic identifiers kept stable (no tokens). -Times: how many reads this answer serves.
    param([string]$Kind, [string]$Key = '', $Value = $null, [ValidateSet('Ok', 'Timeout', 'Error', 'Withheld')][string]$Outcome = 'Ok', [string]$Message = '', [ValidateRange(1, 1000)][int]$Times = 1)
    $synthetic = @{ Salt = (New-DWTapeSalt); Synthetic = $true }
    $ev = if ($Outcome -eq 'Ok') { ConvertTo-DWTapeEntryValue $synthetic $Kind $Value } else { @{ Shape = 'null'; Json = '' } }
    [pscustomobject]@{ Kind = $Kind; Key = (Protect-DWTapeKey $Key); Outcome = $Outcome; Times = $Times; ElapsedMs = 0; Shape = $ev.Shape; Json = $ev.Json; Message = $Message }
}
function New-DWTape {
    param([object[]]$Entries = @(), [string]$Note = 'synthetic')
    [pscustomobject]@{ schema = $script:TapeSchema; review = 'synthetic'; createdAt = [datetime]::UtcNow.ToString('o'); note = $Note; entries = @($Entries) }
}
Export-ModuleMember -Function Get-DWTapeDigest, Test-DWTapeShareable, Get-DWTapeReviewSummary, Approve-DWTapeForSharing, Invoke-DWBoundedPost, Test-DWTapeHasKind, Invoke-DWTapePoint, Start-DWTapeRecording, Start-DWTapeReplay, Stop-DWTape, Read-DWTape, Get-DWTapeMode, Test-DWTapeReplay, Protect-DWTapeValue, Protect-DWTapeText, Protect-DWTapeKey, Test-DWTapePrivacy, New-DWTapeEntry, New-DWTape, New-DWTapeSalt, ConvertTo-DWTapeProjection
