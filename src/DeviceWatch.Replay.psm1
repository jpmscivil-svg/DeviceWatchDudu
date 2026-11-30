# Workstream B: judge a recording many times. Replays a tape through the application's own scan
# (Get-DeviceWatchPhysicalScan -Online: inventory, Windows Update, hardware providers, maker checks, discovery, Dell
# firmware, evidence gate, cards) with nothing live, then measures the result against independently written expected
# results using the frozen criteria (docs/ACCEPTANCE-CRITERIA.md, K1-K10).
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.PhysicalApp.psm1')
function Get-DWRV($o, [string]$n, $d = $null) { if ($null -ne $o) { if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($n) -and $null -ne $o[$n]) { return $o[$n] }; return $d }; $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function Invoke-DeviceWatchTapeReplay {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Tape, [hashtable]$Faults = @{}, [int]$CancelAfterReads = 0, [string]$DataRoot = '')
    $root = if ($DataRoot) { $DataRoot } else { Join-Path ([IO.Path]::GetTempPath()) ('dwreplay-' + [guid]::NewGuid().ToString('N')) }
    [void][IO.Directory]::CreateDirectory($root)
    $prev = $env:DEVICEWATCH_DATA_ROOT; $env:DEVICEWATCH_DATA_ROOT = $root   # replay never touches the user's own data
    $ps = @{ CancelRequested = $false }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Start-DWTapeReplay -Tape $Tape -Faults $Faults -ProgressState $ps -CancelAfterReads $CancelAfterReads
    $scan = $null; $err = ''; $summary = $null
    try { $scan = Get-DeviceWatchPhysicalScan -Online -ProgressState $ps -InProcessWindowsUpdate }
    catch { $err = [string]$_.Exception.Message }
    finally { $summary = Stop-DWTape; $env:DEVICEWATCH_DATA_ROOT = $prev; if (-not $DataRoot) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue } }
    [pscustomobject]@{ Scan = $scan; Cards = @(if ($scan) { $scan.Cards }); Items = @(if ($scan) { $scan.Items }); Tape = $summary; Error = $err; ElapsedMs = [int]$sw.ElapsedMilliseconds; Cancelled = [bool]$ps.CancelRequested }
}
function Get-DWReplayCode($Card) {
    if ([string](Get-DWRV $Card 'ConnectionState' '') -eq 'Disconnected') { return 'NotConnected' }
    switch ([string]$Card.Result) { 'UpdateAvailable' { return 'UpdateAvailable' } 'UpToDate' { return 'UpToDate' } 'Unsupported' { return 'Unsupported' } }
    if ([string](Get-DWRV $Card 'GroupLabel' '') -eq 'Windows internal components') { return 'Internal' }
    if ([string](Get-DWRV $Card 'GroupLabel' '') -eq 'Possible updates') { return 'Possible' }
    return 'Unverified'
}
function Get-DWReplayComponentCode($Finding) {
    switch ([string](Get-DWRV $Finding 'Result' '')) { 'UpdateAvailable' { return 'UpdateAvailable' } 'UpToDate' { return 'UpToDate' } 'Unsupported' { return 'Unsupported' } }
    if ([string](Get-DWRV $Finding 'Evidence' '') -eq 'Possible') { return 'Possible' }
    return 'Unverified'
}
function Test-DWReplayExpectations([object[]]$Expected) {
    # G34: expectations must be complete and well-formed before anything is measured.
    $codes = @('UpdateAvailable', 'UpToDate', 'Possible', 'Unverified', 'Unsupported', 'NotConnected', 'Internal')
    $problems = @(); $ids = @{}
    if (@($Expected | Where-Object { $null -ne $_ }).Count -eq 0) { return @('no expected results were given') }
    foreach ($e in @($Expected)) {
        $id = [string](Get-DWRV $e 'Id' ''); $r = [string](Get-DWRV $e 'Result' '')
        if (-not $id) { $problems += 'an expectation has no device id'; continue }
        if ($ids.ContainsKey($id)) { $problems += ('duplicate expectation for ' + $id) }; $ids[$id] = $true
        if ($r -notin $codes) { $problems += ('expectation for ' + $id + ' has no valid result') }
        $cids = @{}
        foreach ($c in @(Get-DWRV $e 'Components' @())) {
            $cid = [string](Get-DWRV $c 'Id' ''); $cr = [string](Get-DWRV $c 'Result' '')
            if (-not $cid -or $cr -notin $codes) { $problems += ('a component expectation of ' + $id + ' is empty or invalid') }
            elseif ($cids.ContainsKey($cid)) { $problems += ('duplicate component expectation ' + $cid) }
            $cids[$cid] = $true
        }
    }
    return @($problems)
}
function Measure-DeviceWatchReplay {
    # Expected: one entry per device card, keyed by its stable id (G34): Id, Result (UpdateAvailable / UpToDate /
    # Possible / Unverified / Unsupported / NotConnected / Internal), Verifiable, External, and Components: every
    # component that makes a claim, by component id, with its Result and (for updates) Version. Every card needs an
    # expectation and every expectation a card; every claiming component needs a component expectation.
    [CmdletBinding()]
    # G42: a strict replay fails on any input the recording does not hold. Only a scenario that declares them
    # (-AllowUnrecorded 'kind|key' patterns, e.g. a deliberate fault-injection run) may leave inputs unrecorded.
    # G43: K7 is measured per supported component/app check (component expectations marked Verifiable), and is
    # reported separately (Met / NotMet / NotMeasured) from whether the regression scenario passed.
    param([Parameter(Mandatory = $true)]$Replay, [AllowEmptyCollection()][object[]]$Expected = @(), [switch]$AllowUnread, [string[]]$AllowUnrecorded = @())
    $invalid = @(Test-DWReplayExpectations $Expected)
    $cards = @($Replay.Cards); $byId = @{}
    foreach ($c in $cards) { $id = [string]$c.Id; if ($byId.ContainsKey($id)) { $invalid += ('two cards share the id ' + $id) } else { $byId[$id] = $c } }
    $unresolved = @(); $falseUpdate = @(); $falseCurrent = @(); $missed = @(); $mismatch = @(); $silent = @(); $unexpected = @(); $verifiable = 0; $determinate = 0; $external = @(); $uncovered = @()
    $seen = @{}
    if (-not $invalid.Count) {
        foreach ($e in @($Expected)) {
            $id = [string]$e.Id; $label = [string](Get-DWRV $e 'Name' $id); $want = [string]$e.Result; $ext = [bool](Get-DWRV $e 'External' $false)
            if (-not $byId.ContainsKey($id)) { $mismatch += ($label + ': no card'); continue }
            $seen[$id] = $true; $card = $byId[$id]; $got = Get-DWReplayCode $card
            if ($ext) { $external += ($label + ' (' + $got + ')') }
            if ($got -eq 'UpdateAvailable' -and $want -ne 'UpdateAvailable') { $falseUpdate += $label }
            if ($got -eq 'UpToDate' -and $want -ne 'UpToDate') { $falseCurrent += $label }
            if ($want -eq 'UpdateAvailable' -and $got -ne 'UpdateAvailable' -and -not $ext) { $missed += $label }
            if ($got -ne $want -and -not ($ext -and $got -in @('Unverified', 'Possible'))) { $mismatch += ($label + ': expected ' + $want + ', got ' + $got) }
            if ($got -in @('Unverified', 'Possible', 'Unsupported') -and -not ([string]$card.Reason).Trim()) { $silent += $label }
            # Components: a correct card can still hide a wrong component (a wrong version, an unexpected claim).
            $ce = @{}; foreach ($c in @(Get-DWRV $e 'Components' @())) { $ce[[string]$c.Id] = $c }
            $fs = @{}; foreach ($f in @(Get-DWRV $card 'Findings' @())) { $fs[[string](Get-DWRV $f 'ComponentId' '')] = $f }
            foreach ($cid in @($fs.Keys)) {
                $f = $fs[$cid]; $code = Get-DWReplayComponentCode $f
                if ($code -in @('UpdateAvailable', 'UpToDate') -and -not $ce.ContainsKey($cid)) { $uncovered += ($label + ' / ' + $cid + ' (' + $code + ')'); if ($code -eq 'UpdateAvailable') { $falseUpdate += ($label + ' / ' + $cid + ' (unexpected component claim)') } else { $falseCurrent += ($label + ' / ' + $cid + ' (unexpected component claim)') } }
            }
            foreach ($cid in @($ce.Keys)) {
                $x = $ce[$cid]
                if (-not $fs.ContainsKey($cid)) { $mismatch += ($label + ' / ' + $cid + ': no such component'); continue }
                $f = $fs[$cid]; $code = Get-DWReplayComponentCode $f; $cw = [string]$x.Result
                $ver = [string](Get-DWRV (Get-DWRV $f 'Row' $null) 'AvailableVersion' '')
                if ($code -eq 'UpdateAvailable' -and $cw -ne 'UpdateAvailable') { $falseUpdate += ($label + ' / ' + $cid) }
                elseif ($code -eq 'UpdateAvailable' -and (Get-DWRV $x 'Version' '') -and $ver -ne [string]$x.Version -and -not $ver.StartsWith([string]$x.Version + ' ')) { $falseUpdate += ($label + ' / ' + $cid + ' (wrong version ' + $ver + ')') }
                if ($code -eq 'UpToDate' -and $cw -ne 'UpToDate') { $falseCurrent += ($label + ' / ' + $cid) }
                if ($cw -eq 'UpdateAvailable' -and $code -ne 'UpdateAvailable' -and -not $ext) { $missed += ($label + ' / ' + $cid) }
                if ($code -ne $cw -and -not ($ext -and $code -in @('Unverified', 'Possible'))) { $mismatch += ($label + ' / ' + $cid + ': expected ' + $cw + ', got ' + $code) }
                if ([bool](Get-DWRV $x 'Verifiable' $false) -and -not $ext -and $cw -in @('UpdateAvailable', 'UpToDate')) { $verifiable++; if ($code -eq $cw) { $determinate++ } else { $unresolved += ($label + ' / ' + $cid + ' (' + $code + ')') } }
            }
        }
        foreach ($c in $cards) { if (-not $seen.ContainsKey([string]$c.Id)) { $unexpected += ([string]$c.Name + ' [' + [string]$c.Id + '] (' + (Get-DWReplayCode $c) + ')') } }
    }
    # K4: every inventory row lands in exactly one card.
    $ids = @{}; foreach ($c in $cards) { foreach ($p in @($c.Components)) { $id = [string](Get-DWRV $p 'Id' ''); if ($ids.ContainsKey($id)) { $ids[$id]++ } else { $ids[$id] = 1 } } }
    $rows = @($Replay.Items | Where-Object { [string](Get-DWRV $_ 'Kind' '') -ne 'utility' })
    $unaccounted = @($rows | Where-Object { -not $ids.ContainsKey([string]$_.Id) -or $ids[[string]$_.Id] -ne 1 } | ForEach-Object { [string]$_.Id })
    $tape = $Replay.Tape
    $fail = @(if ($tape) { $tape.Failures | Where-Object { $null -ne $_ } })
    $limits = @($fail | Where-Object { [string]$_.Outcome -ne 'Exhausted' } | Group-Object { [string]$_.Kind + ' ' + [string]$_.Outcome } | ForEach-Object { $_.Name + ' x' + $_.Count })
    $exhausted = @(if ($tape) { $tape.Exhausted }); $unread = @(if ($tape) { $tape.Unread })
    $unrecorded = @(@(if ($tape) { $tape.Unrecorded }) | Select-Object -Unique | Where-Object { $k = [string]$_; -not @($AllowUnrecorded | Where-Object { $k -like $_ }).Count })
    $coverageStatus = if ($verifiable -eq 0) { 'NotMeasured' } elseif (($determinate / $verifiable) -ge 0.95) { 'Met' } else { 'NotMet' }
    $regression = (-not $invalid.Count -and -not $Replay.Error -and $falseUpdate.Count -eq 0 -and $falseCurrent.Count -eq 0 -and $missed.Count -eq 0 -and $silent.Count -eq 0 -and $unaccounted.Count -eq 0 -and $mismatch.Count -eq 0 -and $unexpected.Count -eq 0 -and $exhausted.Count -eq 0 -and ($AllowUnread -or $unread.Count -eq 0) -and $unrecorded.Count -eq 0)
    [pscustomobject]@{
        Cards = $cards.Count; Expected = @($Expected).Count; InvalidExpectations = @($invalid)
        FalseUpdateClaims = @($falseUpdate | Select-Object -Unique); FalseCurrentClaims = @($falseCurrent | Select-Object -Unique); MissedUpdates = @($missed); SilentErrors = @($silent)
        Mismatches = @($mismatch); Unexpected = @($unexpected); UncoveredClaims = @($uncovered); Unaccounted = @($unaccounted)
        Verifiable = $verifiable; Determinate = $determinate; Coverage = $(if ($verifiable) { [Math]::Round($determinate / $verifiable, 4) } else { $null }); CoverageStatus = $coverageStatus
        ExhaustedReads = @($exhausted); UnreadAnswers = @($unread); UnexpectedUnrecorded = @($unrecorded); UnresolvedVerifiable = @($unresolved)
        ExternalCards = @($external); ExternalLimitations = @($limits); Error = [string]$Replay.Error
        RegressionPass = $regression; Pass = $regression
    }
}
Export-ModuleMember -Function Invoke-DeviceWatchTapeReplay, Measure-DeviceWatchReplay, Get-DWReplayCode, Test-DWReplayExpectations
