#requires -Version 5.1
<#
  CLAUDE-AUTHORED real Windows Update Agent checks, one child powershell.exe per case, so a host crash or hang
  in one case is recorded (exit code, duration, last output) instead of killing the harness.
  GitHub Windows runner only. Search only: no download, no install. Prints timings, counts, flags, HRESULTs only.
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$RepoRoot, [int]$CaseLimitSeconds = 360)
$ErrorActionPreference = 'Continue'
$RepoRoot = (Resolve-Path $RepoRoot).Path
$inv = Join-Path $RepoRoot 'src\DeviceWatch.Inventory.psm1'
$core = Join-Path $RepoRoot 'src\DeviceWatch.Core.psm1'
$work = Join-Path $env:RUNNER_TEMP ('claude-wua-' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($work)

$prelude = @'
param([string]$Mode, [string]$Apartment, [int]$Timeout, [int]$CancelAfterMs, [string]$Module)
$ErrorActionPreference = 'Stop'
trap { Write-Output ('CHILD-TRAP ' + $_.Exception.GetType().FullName + ': ' + $_.Exception.Message); exit 3 }
[AppDomain]::CurrentDomain.add_UnhandledException({ param($s, $e) [Console]::Out.WriteLine('CHILD-UNHANDLED ' + $e.ExceptionObject.GetType().FullName + ': ' + $e.ExceptionObject.Message); [Console]::Out.Flush() })
function Emit([string]$Text) { [Console]::Out.WriteLine($Text); [Console]::Out.Flush() }
$state = [hashtable]::Synchronized(@{ CancelRequested = $false })
$rs = [RunspaceFactory]::CreateRunspace(); $rs.ApartmentState = $Apartment; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
$ps = [PowerShell]::Create(); $ps.Runspace = $rs
if ($Mode -in @('scan','exit-midscan')) {
  [void]$ps.AddScript('param($m,$s) $ErrorActionPreference="Stop"; Import-Module $m -Force; $r = Get-DeviceWatchScan -Online -ProgressState $s; [pscustomobject]@{ Rows=@($r.Items).Count; Available=@($r.Items | Where-Object Status -eq "Available").Count; Status=$r.WindowsUpdateStatus; Cancelled=$r.Cancelled; TimedOut=$r.TimedOut; Notices=@($r.Notices).Count; Apt=[string][Threading.Thread]::CurrentThread.GetApartmentState() }').AddArgument($Module).AddArgument($state)
} else {
  [void]$ps.AddScript('param($m,$t,$s) $ErrorActionPreference="Stop"; Import-Module $m -Force; $r = Search-DeviceWatchUpdates -ProgressState $s -TimeoutSeconds $t; $codes=@(@($r.Notices) | ForEach-Object { if ($_ -match "0x([0-9A-F]{8})") { $Matches[1] } }); [pscustomobject]@{ Success=$r.Success; Partial=$r.Partial; Cancelled=$r.Cancelled; TimedOut=$r.TimedOut; Offers=@($r.Updates).Count; FirmwareOffers=@($r.Updates | Where-Object { $_.DriverClass -ieq "Firmware" }).Count; Notices=@($r.Notices).Count; HResults=($codes -join ","); Apt=[string][Threading.Thread]::CurrentThread.GetApartmentState() }').AddArgument($Module).AddArgument($Timeout).AddArgument($state)
}
$sw = [Diagnostics.Stopwatch]::StartNew(); Emit ('CHILD-BEGIN pid=' + $PID + ' apt=' + $Apartment + ' mode=' + $Mode)
$a = $ps.BeginInvoke(); $cancelAt = $null
if ($CancelAfterMs -ge 0) { Start-Sleep -Milliseconds $CancelAfterMs; $state.CancelRequested = $true; $cancelAt = $sw.Elapsed.TotalMilliseconds; Emit ('CHILD-CANCEL-SET ms=' + [Math]::Round($cancelAt)) }
if ($Mode -eq 'exit-midscan') { Start-Sleep -Seconds 3; $state.CancelRequested = $true; try { [void]$ps.BeginStop($null, $null) } catch {}; Emit 'CHILD-EXITING-WITH-SCAN-RUNNING'; exit 0 }
while (-not $a.AsyncWaitHandle.WaitOne(5000)) { Emit ('CHILD-WAIT ms=' + [Math]::Round($sw.Elapsed.TotalMilliseconds) + ' phase=' + [string]$state.Phase) }
$r = $null; $err = ''
try { $r = @($ps.EndInvoke($a))[-1] } catch { $err = $_.Exception.GetType().Name + ': ' + $_.Exception.Message }
foreach ($e in @($ps.Streams.Error)) { Emit ('CHILD-STREAM-ERROR ' + $e.Exception.GetType().Name + ': ' + $e.Exception.Message) }
$sw.Stop()
$o = [ordered]@{ ElapsedMs = [Math]::Round($sw.Elapsed.TotalMilliseconds); AfterCancelMs = $(if ($null -ne $cancelAt) { [Math]::Round($sw.Elapsed.TotalMilliseconds - $cancelAt) } else { $null }); Error = $err }
if ($r) { foreach ($p in $r.PSObject.Properties) { $o[$p.Name] = $p.Value } }
$ps.Dispose(); $rs.Dispose()
Emit ('CHILD-RESULT ' + ([pscustomobject]$o | ConvertTo-Json -Compress))
exit 0
'@
$childFile = Join-Path $work 'child.ps1'; Set-Content -LiteralPath $childFile -Value $prelude -Encoding UTF8
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

function Invoke-Child {
    param([string]$Name, [string]$Mode, [string]$Apartment, [int]$Timeout = 300, [int]$CancelAfterMs = -1, [string]$Module = $inv)
    $out = Join-Path $work ($Name + '.out'); $errf = Join-Path $work ($Name + '.err')
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $childFile, '-Mode', $Mode, '-Apartment', $Apartment, '-Timeout', $Timeout, '-CancelAfterMs', $CancelAfterMs, '-Module', $Module)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $psExe -ArgumentList $argList -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $errf
    $exited = $p.WaitForExit($CaseLimitSeconds * 1000); if (-not $exited) { try { $p.Kill() } catch {}; [void]$p.WaitForExit(10000) }
    $sw.Stop()
    $code = $null; try { $code = $p.ExitCode } catch {}
    $lines = @(); if (Test-Path $out) { $lines = @(Get-Content -LiteralPath $out) }
    $errLines = @(); if (Test-Path $errf) { $errLines = @(Get-Content -LiteralPath $errf | Where-Object { $_ -and $_.Trim() }) }
    $result = @($lines | Where-Object { $_ -like 'CHILD-RESULT *' }) | Select-Object -Last 1
    $hex = if ($null -ne $code) { '0x{0:X8}' -f ([int64]$code -band 0xFFFFFFFF) } else { 'n/a' }
    Write-Output ('CASE {0} | mode={1} apt={2} | exited={3} exit={4} ({5}) | wall={6} ms' -f $Name, $Mode, $Apartment, $exited, $code, $hex, [Math]::Round($sw.Elapsed.TotalMilliseconds))
    if ($result) { Write-Output ('  ' + $result) } else { Write-Output '  (no CHILD-RESULT line)' }
    foreach ($l in @($lines | Where-Object { $_ -notlike 'CHILD-RESULT *' } | Select-Object -Last 6)) { Write-Output ('  out> ' + $l) }
    foreach ($l in @($errLines | Select-Object -Last 8)) { Write-Output ('  err> ' + $l) }
}

Write-Output ('Runner: PS {0}; OS {1}; wuauserv={2}' -f $PSVersionTable.PSVersion, [Environment]::OSVersion.Version, (Get-Service wuauserv -ErrorAction SilentlyContinue).Status)
Invoke-Child 'W1-full-MTA-fresh' 'search' 'MTA' 300
Invoke-Child 'W2-full-STA-fresh' 'search' 'STA' 300
Invoke-Child 'W3-full-MTA-again' 'search' 'MTA' 300
Invoke-Child 'W4-timeout5-MTA' 'search' 'MTA' 5
Invoke-Child 'W5-cancel1500-MTA' 'search' 'MTA' 300 1500
Invoke-Child 'W6-app-scan-MTA' 'scan' 'MTA' 300 -1 $core
Invoke-Child 'W7-host-exits-midscan' 'exit-midscan' 'MTA' 300 -1 $core
Write-Output ('Remaining powershell.exe processes after cases: {0}' -f @(Get-Process powershell -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $PID }).Count)
