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
function Get-DWReplayVersions($Card) {
    $v = @()
    foreach ($a in @(Get-DWRV $Card 'Actions' @())) { $r = Get-DWRV $a 'Row' $null; $v += [string](Get-DWRV $r 'AvailableVersion' '') }
    foreach ($f in @(Get-DWRV $Card 'Findings' @())) { if ([string](Get-DWRV $f 'Result' '') -eq 'UpdateAvailable') { $r = Get-DWRV $f 'Row' $null; $v += [string](Get-DWRV $r 'AvailableVersion' '') } }
    @($v | Where-Object { $_ } | Select-Object -Unique)
}
function Measure-DeviceWatchReplay {
    # Expected: one entry per device: Name, Result (UpdateAvailable / UpToDate / Possible / Unverified / Unsupported /
    # NotConnected / Internal), optional Version (for updates), Verifiable (independently verifiable supported check)
    # and External (the recorded source was refused or failed: counted separately, never as a defect).
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Replay, [Parameter(Mandatory = $true)][object[]]$Expected)
    $cards = @($Replay.Cards); $byName = @{}
    foreach ($c in $cards) { $n = [string]$c.Name; if ($byName.ContainsKey($n)) { $byName[$n] = @($byName[$n]) + @($c) } else { $byName[$n] = @($c) } }
    $falseUpdate = @(); $falseCurrent = @(); $missed = @(); $mismatch = @(); $silent = @(); $unexpected = @(); $verifiable = 0; $determinate = 0; $external = @()
    $seen = @{}
    foreach ($e in @($Expected)) {
        $name = [string](Get-DWRV $e 'Name' ''); $want = [string](Get-DWRV $e 'Result' ''); $ext = [bool](Get-DWRV $e 'External' $false)
        $hit = @(if ($byName.ContainsKey($name)) { $byName[$name] })
        if ($hit.Count -ne 1) { $mismatch += ($name + ': ' + $hit.Count + ' cards'); continue }
        $seen[$name] = $true
        $card = $hit[0]; $got = Get-DWReplayCode $card
        if ($ext) { $external += ($name + ' (' + $got + ')') }
        if ($got -eq 'UpdateAvailable' -and $want -ne 'UpdateAvailable') { $falseUpdate += $name }
        elseif ($got -eq 'UpdateAvailable' -and (Get-DWRV $e 'Version' '') -and @(Get-DWReplayVersions $card) -notcontains [string]$e.Version) { $falseUpdate += ($name + ' (wrong version)') }
        if ($got -eq 'UpToDate' -and $want -ne 'UpToDate') { $falseCurrent += $name }
        if ($want -eq 'UpdateAvailable' -and $got -ne 'UpdateAvailable' -and -not $ext) { $missed += $name }
        if ([bool](Get-DWRV $e 'Verifiable' $false) -and -not $ext -and $want -in @('UpdateAvailable', 'UpToDate')) { $verifiable++; if ($got -eq $want) { $determinate++ } }
        if ($got -ne $want -and -not ($ext -and $got -in @('Unverified', 'Possible'))) { $mismatch += ($name + ': expected ' + $want + ', got ' + $got) }
        if ($got -in @('Unverified', 'Possible', 'Unsupported') -and -not ([string]$card.Reason).Trim()) { $silent += $name }
    }
    foreach ($c in $cards) { if (-not $seen.ContainsKey([string]$c.Name)) { $unexpected += ([string]$c.Name + ' (' + (Get-DWReplayCode $c) + ')') } }
    # K4: every inventory row lands in exactly one card.
    $ids = @{}; foreach ($c in $cards) { foreach ($p in @($c.Components)) { $id = [string](Get-DWRV $p 'Id' ''); if ($ids.ContainsKey($id)) { $ids[$id]++ } else { $ids[$id] = 1 } } }
    $rows = @($Replay.Items | Where-Object { [string](Get-DWRV $_ 'Kind' '') -ne 'utility' })
    $unaccounted = @($rows | Where-Object { -not $ids.ContainsKey([string]$_.Id) -or $ids[[string]$_.Id] -ne 1 } | ForEach-Object { [string]$_.Id })
    $fail = @($Replay.Tape.Failures | Where-Object { $null -ne $_ })
    $limits = @($fail | Group-Object { [string]$_.Kind + ' ' + [string]$_.Outcome } | ForEach-Object { $_.Name + ' x' + $_.Count })
    [pscustomobject]@{
        Cards = $cards.Count; Expected = @($Expected).Count
        FalseUpdateClaims = @($falseUpdate); FalseCurrentClaims = @($falseCurrent); MissedUpdates = @($missed); SilentErrors = @($silent)
        Mismatches = @($mismatch); Unexpected = @($unexpected); Unaccounted = @($unaccounted)
        Verifiable = $verifiable; Determinate = $determinate; Coverage = $(if ($verifiable) { [Math]::Round($determinate / $verifiable, 4) } else { 1.0 })
        ExternalCards = @($external); ExternalLimitations = @($limits); Error = [string]$Replay.Error
        Pass = (-not $Replay.Error -and $falseUpdate.Count -eq 0 -and $falseCurrent.Count -eq 0 -and $missed.Count -eq 0 -and $silent.Count -eq 0 -and $unaccounted.Count -eq 0 -and $mismatch.Count -eq 0 -and $unexpected.Count -eq 0 -and ($verifiable -eq 0 -or ($determinate / $verifiable) -ge 0.95))
    }
}
Export-ModuleMember -Function Invoke-DeviceWatchTapeReplay, Measure-DeviceWatchReplay, Get-DWReplayCode
