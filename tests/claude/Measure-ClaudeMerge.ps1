#requires -Version 5.1
<#
  CLAUDE-AUTHORED benchmark: baseline (31f5ffd) vs current Merge-DeviceWatchUpdates on identical synthetic workloads.
  Pure algorithm (no CIM/WUA/network). Each case runs in a fresh runspace, bounded by -CaseLimitSeconds.
  Equivalence (Name|Kind|Status|Title per row, in order) is checked where both complete; workloads avoid UEFI
  offers and compatible IDs, i.e. the region where the baseline is correct.

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File Measure-ClaudeMerge.ps1 -BaselineModule <31f5ffd Inventory.psm1> -CurrentModule <current Inventory.psm1> -OutFile claude-merge.json
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$BaselineModule, [Parameter(Mandatory = $true)][string]$CurrentModule,
      [string]$OutFile = '', [int]$CaseLimitSeconds = 90, [int]$Runs = 7, [long]$MaxBaselineWork = 450000)
$ErrorActionPreference = 'Stop'
[AppDomain]::MonitoringIsEnabled = $true
$grid = @()
foreach ($m in 'unmatched', 'heavy') { foreach ($c in @(@(200, 20, 4), @(1000, 100, 8), @(2000, 200, 8), @(5000, 200, 8))) { $grid += , @($c[0], $c[1], $c[2], $m, 'grid') } }
$grid += , @(250, 5, 6, 'heavy', 'ordinary-pc'); $grid += , @(250, 5, 6, 'unmatched', 'ordinary-pc')
foreach ($u in 1, 20, 100, 400) { $grid += , @(1000, $u, 4, 'unmatched', 'vary-U') }
foreach ($h in 1, 4, 16) { $grid += , @(1000, 100, $h, 'unmatched', 'vary-H') }
foreach ($n in 200, 1000, 2000, 5000) { $grid += , @($n, 20, 4, 'unmatched', 'vary-N') }
$grid += , @(1000, 20, 4, 'heavy', 'heavy-1000')

$worker = @'
param($ModulePath, $N, $U, $H, $Mode, $Runs)
$ErrorActionPreference = 'Stop'
Import-Module $ModulePath -Force
$items = New-Object 'System.Collections.Generic.List[object]'
for ($i = 0; $i -lt $N; $i++) {
    $ids = New-Object 'string[]' $H
    for ($j = 0; $j -lt $H; $j++) { $ids[$j] = 'PCI\VEN_{0:X4}&DEV_{1:X4}&SUBSYS_{2:X8}' -f ($i % 65536), $j, $i }
    $items.Add([pscustomobject]@{ Id = ('{0:d64}' -f $i); Name = ('Synthetic device {0}' -f $i); Kind = 'driver'; InstalledVersion = '1.0'
        AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = 'Check publisher'; Provider = 'Synthetic vendor'; Description = ''
        MatchDetails = ''; Cost = 'Check publisher'; SourceName = 'Local Windows inventory'; SourceUrl = $null; ActionLabel = 'Check publisher'
        ActionTarget = $null; ReleaseNotes = ''; Method = 'Local inventory'; CheckedAt = $null; WindowsUpdateTitle = ''; PrivateHardwareIds = $ids })
}
$offers = New-Object 'System.Collections.Generic.List[object]'
for ($k = 0; $k -lt $U; $k++) {
    $ids = New-Object 'string[]' $H
    for ($j = 0; $j -lt $H; $j++) {
        if ($Mode -eq 'heavy') { $t = ($k * $H + $j) % $N; $ids[$j] = ([string]$items[$t].PrivateHardwareIds[$H - 1]).ToLowerInvariant() }
        else { $ids[$j] = 'USB\VID_{0:X4}&PID_{1:X4}&MI_{2:X2}' -f $k, $j, ($k % 256) }
    }
    $offers.Add([pscustomobject]@{ Id = ('offer-{0}' -f $k); Title = ('Synthetic offer {0}' -f $k); DriverClass = 'System'; HardwareIds = $ids
        Provider = 'Synthetic vendor'; Manufacturer = 'Synthetic vendor'; Model = ''; DriverDate = ''; BrowseOnly = $true; ReleaseNotes = '' })
}
$scan = [pscustomobject]@{ Success = $true; Partial = $false; Cancelled = $false; Updates = $offers.ToArray(); Notices = @(); CheckedAt = 'synthetic' }
$rows = $items.ToArray()
[GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
$heap0 = [GC]::GetTotalMemory($true); $alloc0 = [AppDomain]::CurrentDomain.MonitoringTotalAllocatedMemorySize
$sw = [Diagnostics.Stopwatch]::StartNew(); $out = @(Merge-DeviceWatchUpdates -Items $rows -ScanResult $scan); $sw.Stop()
$warm = $sw.Elapsed.TotalMilliseconds
$allocWarm = [AppDomain]::CurrentDomain.MonitoringTotalAllocatedMemorySize - $alloc0
$retained = [GC]::GetTotalMemory($true) - $heap0
$times = New-Object 'System.Collections.Generic.List[double]'
while ($times.Count -lt $Runs -and ($warm * ($times.Count + 2)) -lt 60000) { $sw.Restart(); $out = @(Merge-DeviceWatchUpdates -Items $rows -ScanResult $scan); $sw.Stop(); $times.Add($sw.Elapsed.TotalMilliseconds) }
$sig = (@($out | ForEach-Object { $_.Name + '|' + $_.Kind + '|' + $_.Status + '|' + $_.WindowsUpdateTitle }) -join "`n")
$sha = [Security.Cryptography.SHA256]::Create(); try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sig))).Replace('-', '') } finally { $sha.Dispose() }
[pscustomobject]@{ WarmupMs = $warm; Times = $times.ToArray(); RetainedBytes = $retained; AllocatedBytes = $allocWarm; Rows = $out.Count
    Available = @($out | Where-Object Status -eq 'Available').Count; SignatureSha256 = $hash }
'@
function Get-Pct { param([double[]]$V, [double]$P) if (-not $V -or $V.Count -eq 0) { return $null }; $s = @($V | Sort-Object); [Math]::Round($s[[Math]::Max(0, [int]([Math]::Ceiling($P * $s.Count) - 1))], 1) }
$rowsOut = New-Object 'System.Collections.Generic.List[object]'
foreach ($g in $grid) {
    $n = $g[0]; $u = $g[1]; $h = $g[2]; $mode = $g[3]; $series = $g[4]; $sigs = @{}
    foreach ($impl in 'baseline', 'current') {
        $path = if ($impl -eq 'baseline') { $BaselineModule } else { $CurrentModule }
        if ($impl -eq 'baseline' -and ($n * $u * $h) -gt $MaxBaselineWork) {
            $rowsOut.Add([pscustomobject]@{ Series = $series; N = $n; U = $u; H = $h; Mode = $mode; Impl = $impl; Status = 'SKIPPED predicted>60s'; Runs = 0; WarmupMs = $null; MedianMs = $null; P95Ms = $null; AllocatedMB = $null; RetainedMB = $null; Rows = $null; Available = $null; Equivalent = '' })
            Write-Output ('CLAUDE-MERGE-ROW ' + ($rowsOut[$rowsOut.Count - 1] | ConvertTo-Json -Compress)); continue
        }
        $rs = [RunspaceFactory]::CreateRunspace(); $rs.Open(); $ps = [PowerShell]::Create(); $ps.Runspace = $rs
        [void]$ps.AddScript($worker).AddArgument($path).AddArgument($n).AddArgument($u).AddArgument($h).AddArgument($mode).AddArgument($Runs)
        $a = $ps.BeginInvoke(); $status = 'OK'; $r = $null
        if (-not $a.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($CaseLimitSeconds))) { $status = 'STOPPED>' + $CaseLimitSeconds + 's'; try { $ps.Stop() } catch {} }
        else { try { $r = @($ps.EndInvoke($a))[-1] } catch { $status = 'ERROR ' + $_.Exception.GetType().Name } }
        $ps.Dispose(); $rs.Dispose()
        if ($r) { $sigs[$impl] = $r.SignatureSha256 }
        $rowsOut.Add([pscustomobject]@{ Series = $series; N = $n; U = $u; H = $h; Mode = $mode; Impl = $impl; Status = $status
            Runs = $(if ($r) { $r.Times.Count } else { 0 }); WarmupMs = $(if ($r) { [Math]::Round($r.WarmupMs, 1) } else { $null })
            MedianMs = $(if ($r) { Get-Pct $r.Times 0.5 } else { $null }); P95Ms = $(if ($r) { Get-Pct $r.Times 0.95 } else { $null })
            AllocatedMB = $(if ($r) { [Math]::Round($r.AllocatedBytes / 1MB, 1) } else { $null }); RetainedMB = $(if ($r) { [Math]::Round($r.RetainedBytes / 1MB, 2) } else { $null })
            Rows = $(if ($r) { $r.Rows } else { $null }); Available = $(if ($r) { $r.Available } else { $null }); Equivalent = '' })
        Write-Host ('{0,-11} {1,5} {2,4} {3,3} {4,-9} {5,-8} {6}' -f $series, $n, $u, $h, $mode, $impl, $status)
    }
    if ($sigs.ContainsKey('baseline') -and $sigs.ContainsKey('current')) { $rowsOut[$rowsOut.Count - 1].Equivalent = [string]($sigs.baseline -ceq $sigs.current) }
    foreach ($row in @($rowsOut | Where-Object { $_.N -eq $n -and $_.U -eq $u -and $_.H -eq $h -and $_.Mode -eq $mode -and $_.Series -eq $series })) { Write-Output ('CLAUDE-MERGE-ROW ' + ($row | ConvertTo-Json -Compress)) }
}
$rowsOut | Format-Table -AutoSize
$rowsOut | Format-Table -AutoSize Series, N, U, H, Mode, Impl, P95Ms, AllocatedMB, RetainedMB, Rows, Available, Equivalent
Write-Output 'CLAUDE-MERGE-JSON-BEGIN'; $rowsOut | ConvertTo-Json -Depth 3 -Compress; Write-Output 'CLAUDE-MERGE-JSON-END'
if ($OutFile) { [pscustomobject]@{ Author = 'Claude (Anthropic)'; PSVersion = [string]$PSVersionTable.PSVersion; Clr = [string][Environment]::Version; Cpus = [Environment]::ProcessorCount
    Notes = 'Median/p95 exclude warm-up; p95 with <20 runs approximates max. AllocatedMB = managed allocation during one warm-up merge.'; Results = $rowsOut } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $OutFile -Encoding UTF8 }
