#requires -Version 5.1
<#
  CLAUDE-AUTHORED: Windows Update process-isolation prototype on a real runner (search only, no installs).
  I1  isolated search completes and agrees with an in-process search (success, offer count)
  I2  cancellation stops the child promptly and is reported as cancelled
  I3  the child is killed mid-search (stand-in for a COM crash): this process survives and reports a failure
  Fail-closed: exit 1 if any case fails.
#>
param([Parameter(Mandatory = $true)][string]$RepoRoot)
$ErrorActionPreference = 'Stop'
$inv = (Resolve-Path (Join-Path $RepoRoot 'src\DeviceWatch.Inventory.psm1')).Path
Import-Module $inv -Force
$fail = 0
function Start-Bg { param([hashtable]$State)
    $rs = [RunspaceFactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.Open()
    $ps = [PowerShell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript({ param($m, $s) Import-Module $m -Force; Invoke-DeviceWatchUpdateSearchIsolated -ProgressState $s -TimeoutSeconds 120 }).AddArgument($inv).AddArgument($State)
    [pscustomobject]@{ PS = $ps; RS = $rs; Async = $ps.BeginInvoke() } }

$sw = [Diagnostics.Stopwatch]::StartNew(); $iso = Invoke-DeviceWatchUpdateSearchIsolated -ProgressState @{ CancelRequested = $false } -TimeoutSeconds 120; $isoMs = $sw.ElapsedMilliseconds
$sw.Restart(); $inp = Search-DeviceWatchUpdates -TimeoutSeconds 120; $inpMs = $sw.ElapsedMilliseconds
$i1 = ($iso.Success -and $inp.Success -and @($iso.Updates).Count -eq @($inp.Updates).Count -and $iso.Isolated)
Write-Output ('CLAUDE-ISO I1 ' + $(if ($i1) {'PASS'} else {'FAIL'}) + ' isolated: success=' + $iso.Success + ' offers=' + @($iso.Updates).Count + ' ms=' + $isoMs + ' | in-process: success=' + $inp.Success + ' offers=' + @($inp.Updates).Count + ' ms=' + $inpMs + ' | notices=' + (@($iso.Notices) -join ' '))
if (-not $i1) { $fail++ }
# Round 12 (Option B): the evidence fields survive the separate process, matching the in-process scan.
$i1b = ($iso.IncludesOptional -eq $inp.IncludesOptional -and $iso.PolicyRestricted -eq $inp.PolicyRestricted -and $iso.PolicyReason -eq $inp.PolicyReason -and [bool]$iso.CompletedAt -and $iso.IncludesOptional)
Write-Output ('CLAUDE-ISO I1b ' + $(if ($i1b) {'PASS'} else {'FAIL'}) + ' isolated: optional=' + $iso.IncludesOptional + ' restricted=' + $iso.PolicyRestricted + ' (' + $iso.PolicyReason + ') completed=' + [bool]$iso.CompletedAt + ' | in-process: optional=' + $inp.IncludesOptional + ' restricted=' + $inp.PolicyRestricted)
if (-not $i1b) { $fail++ }

$state = [hashtable]::Synchronized(@{ CancelRequested = $false })
$bg = Start-Bg $state
$t0 = [Diagnostics.Stopwatch]::StartNew(); while (-not $state.ContainsKey('IsolatedPid') -and $t0.ElapsedMilliseconds -lt 20000) { Start-Sleep -Milliseconds 100 }
$childPid = $state['IsolatedPid']; Start-Sleep -Milliseconds 1500
$t1 = [Diagnostics.Stopwatch]::StartNew(); $state.CancelRequested = $true
$r2 = @($bg.PS.EndInvoke($bg.Async))[-1]; $cancelMs = $t1.ElapsedMilliseconds; $bg.PS.Dispose(); $bg.RS.Dispose()
$alive = $null -ne (Get-Process -Id $childPid -ErrorAction SilentlyContinue)
$i2 = ($null -ne $childPid -and $r2.Cancelled -and -not $r2.Success -and $cancelMs -lt 8000 -and -not $alive)
Write-Output ('CLAUDE-ISO I2 ' + $(if ($i2) {'PASS'} else {'FAIL'}) + ' child=' + [bool]$childPid + ' cancelled=' + $r2.Cancelled + ' afterCancelMs=' + $cancelMs + ' childStillRunning=' + $alive)
if (-not $i2) { $fail++ }

$state = [hashtable]::Synchronized(@{ CancelRequested = $false })
$bg = Start-Bg $state
$t0 = [Diagnostics.Stopwatch]::StartNew(); while (-not $state.ContainsKey('IsolatedPid') -and $t0.ElapsedMilliseconds -lt 20000) { Start-Sleep -Milliseconds 100 }
$childPid = $state['IsolatedPid']; Start-Sleep -Milliseconds 1000
if ($childPid) { Stop-Process -Id $childPid -Force -ErrorAction SilentlyContinue }
$r3 = @($bg.PS.EndInvoke($bg.Async))[-1]; $bg.PS.Dispose(); $bg.RS.Dispose()
$i3 = ($null -ne $childPid -and -not $r3.Success -and -not $r3.Cancelled -and (@($r3.Notices) -join ' ') -match 'stopped unexpectedly')
Write-Output ('CLAUDE-ISO I3 ' + $(if ($i3) {'PASS'} else {'FAIL'}) + ' parent alive; success=' + $r3.Success + ' notice=' + (@($r3.Notices) -join ' '))
if (-not $i3) { $fail++ }
if ($fail) { Write-Output ('CLAUDE-ISO GATE FAIL: ' + $fail); exit 1 } else { Write-Output 'CLAUDE-ISO GATE PASS' }
