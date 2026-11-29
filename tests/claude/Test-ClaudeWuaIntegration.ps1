#requires -Version 5.1
<#
  CLAUDE-AUTHORED real-integration checks. Intended for a disposable GitHub Windows runner ONLY.
  Uses the real Windows Update Agent (search only: no download, no install) and real CIM.
  Records only timings, counts, flags and HRESULT prefixes; no device names or identifiers.

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File Test-ClaudeWuaIntegration.ps1 -RepoRoot <checkout> -OutFile claude-wua.json
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$RepoRoot, [string]$OutFile = '', [int]$CaseLimitSeconds = 420)
$ErrorActionPreference = 'Continue'
$inv = Join-Path $RepoRoot 'src\DeviceWatch.Inventory.psm1'
$core = Join-Path $RepoRoot 'src\DeviceWatch.Core.psm1'
$cases = New-Object 'System.Collections.Generic.List[object]'

function Invoke-InRunspace {
    Write-Host ('CASE-START {0}/{1} {2:HH:mm:ss}' -f $args[0], $args[1], [datetime]::UtcNow)
    try { Invoke-InRunspaceCore @args } catch { $cases.Add([pscustomobject]@{ Case = ('ERROR in ' + [string]$args[0] + '/' + [string]$args[1]); Error = ($_.Exception.GetType().Name + ': ' + $_.Exception.Message) }); Write-Host ('CASE-ERROR {0}/{1}: {2}: {3}' -f $args[0], $args[1], $_.Exception.GetType().Name, $_.Exception.Message) }
}
function Invoke-InRunspaceCore {
    param([string]$Name, [string]$Apartment, [string]$Script, [object[]]$Arguments, [hashtable]$State, [int]$CancelAfterMs = -1)
    $rs = [RunspaceFactory]::CreateRunspace(); $rs.ApartmentState = $Apartment; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
    $ps = [PowerShell]::Create(); $ps.Runspace = $rs; [void]$ps.AddScript($Script)
    foreach ($a in $Arguments) { [void]$ps.AddArgument($a) }
    $p0 = Get-Process -Id $PID; $h0 = $p0.HandleCount; $m0 = $p0.PrivateMemorySize64
    $sw = [Diagnostics.Stopwatch]::StartNew(); $async = $ps.BeginInvoke(); $cancelMs = $null
    if ($CancelAfterMs -ge 0) { Start-Sleep -Milliseconds $CancelAfterMs; $State.CancelRequested = $true; $cancelMs = $sw.Elapsed.TotalMilliseconds }
    $done = $async.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($CaseLimitSeconds)); $sw.Stop()
    $out = $null; $err = ''
    if ($done) { try { $out = @($ps.EndInvoke($async))[-1] } catch { $err = $_.Exception.GetType().Name } } else { try { [void]$ps.BeginStop($null, $null) } catch {} }
    if ($done) { $ps.Dispose(); $rs.Dispose() }
    [GC]::Collect(); [GC]::WaitForPendingFinalizers(); $p1 = Get-Process -Id $PID
    $row = [ordered]@{ Case = $Name; Apartment = $Apartment; Completed = $done; ElapsedMs = [Math]::Round($sw.Elapsed.TotalMilliseconds)
        AfterCancelMs = $(if ($null -ne $cancelMs) { [Math]::Round($sw.Elapsed.TotalMilliseconds - $cancelMs) } else { $null })
        HandleDelta = $p1.HandleCount - $h0; PrivateMBDelta = [Math]::Round(($p1.PrivateMemorySize64 - $m0) / 1MB, 1); Error = $err }
    if ($null -ne $out) { foreach ($p in $out.PSObject.Properties) { $row[$p.Name] = $p.Value } }
    $cases.Add([pscustomobject]$row); Write-Host ('{0,-28} {1} completed={2} {3} ms' -f $Name, $Apartment, $done, $row.ElapsedMs)
}
$searchScript = @'
param($ModulePath, $Timeout, $State)
$ErrorActionPreference = 'Stop'
Import-Module $ModulePath -Force
$r = Search-DeviceWatchUpdates -ProgressState $State -TimeoutSeconds $Timeout
$codes = @(@($r.Notices) | ForEach-Object { if ($_ -match '0x([0-9A-F]{8})') { $Matches[1] } })
[pscustomobject]@{ Success = $r.Success; Partial = $r.Partial; Cancelled = $r.Cancelled; Offers = @($r.Updates).Count
  FirmwareOffers = @($r.Updates | Where-Object { $_.DriverClass -ieq 'Firmware' }).Count; Notices = @($r.Notices).Count; HResults = ($codes -join ',')
  ThreadApartment = [string][Threading.Thread]::CurrentThread.GetApartmentState() }
'@
# 1. Cold search with the minimum per-search timeout: exercises the real timeout/RequestAbort path if WUA is slow.
Invoke-InRunspace 'cold-timeout-5s' 'MTA' $searchScript @($inv, 5, @{ CancelRequested = $false }) $null
# 2/3. Full searches in each apartment (MTA = shipped setting since 87f07bf; STA = baseline setting).
Invoke-InRunspace 'full-search' 'MTA' $searchScript @($inv, 300, @{ CancelRequested = $false }) $null
Invoke-InRunspace 'full-search' 'STA' $searchScript @($inv, 300, @{ CancelRequested = $false }) $null
# 4. Cancellation responsiveness against the real agent.
$st = [hashtable]::Synchronized(@{ CancelRequested = $false })
Invoke-InRunspace 'cancel-after-1500ms' 'MTA' $searchScript @($inv, 300, $st) $st 1500
# 5. Repeated start/cancel cycles: handle and memory drift.
$p0 = Get-Process -Id $PID; $h0 = $p0.HandleCount; $m0 = $p0.PrivateMemorySize64
foreach ($n in 1..10) { $s = [hashtable]::Synchronized(@{ CancelRequested = $false }); Invoke-InRunspace ('cycle-' + $n) 'MTA' $searchScript @($inv, 60, $s) $s 300 }
[GC]::Collect(); [GC]::WaitForPendingFinalizers(); $p1 = Get-Process -Id $PID
$cases.Add([pscustomobject]@{ Case = '10-cycle total'; HandleDelta = $p1.HandleCount - $h0; PrivateMBDelta = [Math]::Round(($p1.PrivateMemorySize64 - $m0) / 1MB, 1) })
# 6. Full app scan in a worker runspace (as the UI does), with overall deadline accounting.
$scanScript = @'
param($CorePath, $State)
$ErrorActionPreference = 'Stop'
Import-Module $CorePath -Force
$r = Get-DeviceWatchScan -Online -ProgressState $State
[pscustomobject]@{ Rows = @($r.Items).Count; Available = @($r.Items | Where-Object Status -eq 'Available').Count; Status = $r.WindowsUpdateStatus; Cancelled = $r.Cancelled; Notices = @($r.Notices).Count }
'@
Invoke-InRunspace 'Get-DeviceWatchScan -Online' 'MTA' $scanScript @($core, [hashtable]::Synchronized(@{ CancelRequested = $false })) $null
# 7. Process lifetime: host script exits while a scan is still running (models closing the window mid-scan).
$child = @"
`$rs=[RunspaceFactory]::CreateRunspace(); `$rs.ApartmentState='MTA'; `$rs.ThreadOptions='ReuseThread'; `$rs.Open()
`$ps=[PowerShell]::Create(); `$ps.Runspace=`$rs; `$st=[hashtable]::Synchronized(@{CancelRequested=`$false})
[void]`$ps.AddScript('param(`$c,`$s) Import-Module `$c -Force; Get-DeviceWatchScan -Online -ProgressState `$s').AddArgument('$core').AddArgument(`$st)
`$a=`$ps.BeginInvoke(); Start-Sleep -Seconds 3; `$st.CancelRequested=`$true; try { [void]`$ps.BeginStop(`$null,`$null) } catch {}
"@
$childFile = Join-Path $env:TEMP ('claude-child-' + [guid]::NewGuid().ToString('N') + '.ps1'); Set-Content -LiteralPath $childFile -Value $child -Encoding UTF8
$sw = [Diagnostics.Stopwatch]::StartNew()
$proc = Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $childFile) -PassThru -WindowStyle Hidden
$exited = $proc.WaitForExit(90000); $sw.Stop()
if (-not $exited) { try { $proc.Kill() } catch {} }
$cases.Add([pscustomobject]@{ Case = 'host exits mid-scan'; ProcessExitedWithin90s = $exited; ExitMs = [Math]::Round($sw.Elapsed.TotalMilliseconds) })
Remove-Item -LiteralPath $childFile -Force -ErrorAction SilentlyContinue

$cases | Format-List
Write-Output 'CLAUDE-WUA-JSON-BEGIN'; $cases | ConvertTo-Json -Depth 4 -Compress; Write-Output 'CLAUDE-WUA-JSON-END'
if ($OutFile) { [pscustomobject]@{ Author = 'Claude (Anthropic)'; PSVersion = [string]$PSVersionTable.PSVersion; OS = [string][Environment]::OSVersion.Version; Cases = $cases } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $OutFile -Encoding UTF8 }
