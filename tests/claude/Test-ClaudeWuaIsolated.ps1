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
if ($Mode -like 'direct-*') {
  $cbCode = @"
using System; using System.Runtime.InteropServices;
namespace ClaudeDiag {
  [ComVisible(true), Guid("88AEE058-D4B0-4725-A2F1-814A67AE964C"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface ISearchCompletedCallback { void Invoke([MarshalAs(UnmanagedType.IUnknown)] object searchJob, [MarshalAs(UnmanagedType.IUnknown)] object callbackArgs); }
  [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
  public sealed class TypedCallback : ISearchCompletedCallback { public static int Calls; public void Invoke(object a, object b) { System.Threading.Interlocked.Increment(ref Calls); } }
}
"@
  [void]$ps.AddScript('param($mode,$code,$t) $ErrorActionPreference="Stop"; $s=New-Object -ComObject Microsoft.Update.Session; $s.ClientApplicationID="ClaudeDiag"; $q=$s.CreateUpdateSearcher(); $q.Online=$true; $crit="IsInstalled=0 and IsHidden=0 and Type=''Driver''"; $sw=[Diagnostics.Stopwatch]::StartNew(); if ($mode -eq "direct-sync") { $r=$q.Search($crit); return [pscustomobject]@{ Variant=$mode; ResultCode=[int]$r.ResultCode; Offers=$r.Updates.Count; Ms=$sw.ElapsedMilliseconds } }; $cb=$null; if ($mode -eq "direct-typed") { Add-Type -TypeDefinition $code; $cb=New-Object ClaudeDiag.TypedCallback }; $j=$q.BeginSearch($crit,$cb,$null); while (-not $j.IsCompleted -and $sw.Elapsed.TotalSeconds -lt $t) { Start-Sleep -Milliseconds 200 }; $done=$j.IsCompleted; $rc=$null; $n=$null; if ($done) { $r=$q.EndSearch($j); $rc=[int]$r.ResultCode; $n=$r.Updates.Count } else { $j.RequestAbort() }; Start-Sleep -Seconds 3; $calls=$null; if ($mode -eq "direct-typed") { $calls=[ClaudeDiag.TypedCallback]::Calls }; [pscustomobject]@{ Variant=$mode; Completed=$done; ResultCode=$rc; Offers=$n; CallbackCalls=$calls; Ms=$sw.ElapsedMilliseconds; Apt=[string][Threading.Thread]::CurrentThread.GetApartmentState() }').AddArgument($Mode).AddArgument($cbCode).AddArgument($Timeout)
} elseif ($Mode -in @('scan','exit-midscan')) {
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
    $caseStart = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $psExe -ArgumentList $argList -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $errf
    $null = $p.Handle   # cache handle so ExitCode is readable after exit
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
    try {
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $caseStart } -ErrorAction Stop | Where-Object { $_.Id -in 1000, 1001, 1026 -and $_.Message -match 'powershell' })
        foreach ($e in ($ev | Select-Object -First 2)) { $m = ($e.Message -split "`r?`n" | Where-Object { $_ -match 'Faulting module name|Exception code|Exception Info|Faulting application name|Description|Fault offset' } | Select-Object -First 4) -join ' | '; Write-Output ('  event> id=' + $e.Id + ' ' + $m) }
    } catch {}
}

Write-Output ('Runner: PS {0}; OS {1}; wuauserv={2}' -f $PSVersionTable.PSVersion, [Environment]::OSVersion.Version, (Get-Service wuauserv -ErrorAction SilentlyContinue).Status)
Invoke-Child 'W1-full-MTA-fresh' 'search' 'MTA' 300
Invoke-Child 'W2-full-STA-fresh' 'search' 'STA' 300
Invoke-Child 'W3-full-MTA-again' 'search' 'MTA' 300
Invoke-Child 'W4-timeout5-MTA' 'search' 'MTA' 5
Invoke-Child 'W5-cancel1500-MTA' 'search' 'MTA' 300 1500
Invoke-Child 'W6-app-scan-MTA' 'scan' 'MTA' 300 -1 $core
Invoke-Child 'W7-host-exits-midscan' 'exit-midscan' 'MTA' 300 -1 $core
Invoke-Child 'D1-direct-null-callback-MTA' 'direct-null' 'MTA' 120
Invoke-Child 'D2-direct-typed-ISearchCompletedCallback-MTA' 'direct-typed' 'MTA' 120
Invoke-Child 'D3-direct-sync-Search-MTA' 'direct-sync' 'MTA' 120
Invoke-Child 'D4-direct-null-callback-STA' 'direct-null' 'STA' 120

$repeatChild = @'
param([string]$Mode, [string]$Module, [int]$Count)
$ErrorActionPreference = 'Stop'
trap { [Console]::Out.WriteLine('CHILD-TRAP ' + $_.Exception.GetType().FullName + ': ' + $_.Exception.Message); [Console]::Out.Flush(); exit 3 }
function Emit([string]$Text) { [Console]::Out.WriteLine($Text); [Console]::Out.Flush() }
Emit ('CHILD-BEGIN pid=' + $PID + ' mode=' + $Mode)
for ($n = 1; $n -le $Count; $n++) {
  $state = [hashtable]::Synchronized(@{ CancelRequested = $false })
  $rs = [RunspaceFactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
  $ps = [PowerShell]::Create(); $ps.Runspace = $rs
  [void]$ps.AddScript('param($m,$s) $ErrorActionPreference="Stop"; Import-Module $m -Force; $r = Search-DeviceWatchUpdates -ProgressState $s -TimeoutSeconds 120; [pscustomobject]@{ Success=$r.Success; Cancelled=$r.Cancelled; TimedOut=$r.TimedOut; Offers=@($r.Updates).Count }').AddArgument($Module).AddArgument($state)
  $sw = [Diagnostics.Stopwatch]::StartNew(); $a = $ps.BeginInvoke()
  $cancelThis = ($Mode -eq 'cancel-then-search' -and $n -lt $Count) -or ($Mode -eq 'cancel-every')
  if ($cancelThis) { Start-Sleep -Milliseconds 800; $state.CancelRequested = $true }
  [void]$a.AsyncWaitHandle.WaitOne(180000)
  $r = $null; $err = ''; try { $r = @($ps.EndInvoke($a))[-1] } catch { $err = $_.Exception.Message }
  $ps.Dispose(); $rs.Dispose()
  Emit ('CHILD-ITER ' + $n + ' cancel=' + $cancelThis + ' ms=' + $sw.ElapsedMilliseconds + ' ' + $(if ($r) { 'success=' + $r.Success + ' cancelled=' + $r.Cancelled + ' timedout=' + $r.TimedOut } else { 'error=' + $err }) + ' handles=' + (Get-Process -Id $PID).HandleCount + ' privMB=' + [Math]::Round((Get-Process -Id $PID).PrivateMemorySize64/1MB,1))
}
Emit 'CHILD-RESULT {"Completed":true}'
exit 0
'@
$repeatFile = Join-Path $work 'repeat.ps1'; Set-Content -LiteralPath $repeatFile -Value $repeatChild -Encoding UTF8
function Invoke-Repeat {
    param([string]$Name, [string]$Mode, [int]$Count)
    $out = Join-Path $work ($Name + '.out'); $errf = Join-Path $work ($Name + '.err')
    $caseStart = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $psExe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$repeatFile,'-Mode',$Mode,'-Module',$inv,'-Count',$Count) -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $errf
    $null = $p.Handle
    $exited = $p.WaitForExit($CaseLimitSeconds * 1000 * 2); if (-not $exited) { try { $p.Kill() } catch {} ; [void]$p.WaitForExit(10000) }
    $sw.Stop(); $code = $p.ExitCode
    Write-Output ('CASE {0} | mode={1} count={2} | exited={3} exit={4} (0x{5:X8}) | wall={6} ms' -f $Name, $Mode, $Count, $exited, $code, ([int64]$code -band 0xFFFFFFFF), [Math]::Round($sw.Elapsed.TotalMilliseconds))
    foreach ($l in @(Get-Content -LiteralPath $out -ErrorAction SilentlyContinue)) { Write-Output ('  ' + $l) }
    foreach ($l in @(Get-Content -LiteralPath $errf -ErrorAction SilentlyContinue | Where-Object { $_ -and $_.Trim() } | Select-Object -Last 8)) { Write-Output ('  err> ' + $l) }
    try { $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $caseStart } -ErrorAction Stop | Where-Object { $_.Id -in 1000, 1001, 1026 -and $_.Message -match 'powershell' })
        foreach ($e in ($ev | Select-Object -First 2)) { Write-Output ('  event> id=' + $e.Id + ' ' + (($e.Message -split "`r?`n" | Where-Object { $_ -match 'Faulting module|Exception code|Exception Info|Description' } | Select-Object -First 4) -join ' | ')) } } catch {}
}
Invoke-Repeat 'R1-three-searches-one-process' 'repeat' 3
Invoke-Repeat 'R2-cancel-then-search-one-process' 'cancel-then-search' 3
Invoke-Repeat 'R3-ten-cancel-cycles-one-process' 'cancel-every' 10
Write-Output ('Remaining powershell.exe processes after cases: {0}' -f @(Get-Process powershell -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $PID }).Count)
