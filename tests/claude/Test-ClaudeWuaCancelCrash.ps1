#requires -Version 5.1
<#
  CLAUDE-AUTHORED: isolates the WUA cancel crash (0xC0000409) seen in Test-ClaudeWuaIsolated R2/R3.
  Each variant runs N cancel cycles in ONE child process, then idles 15 s to catch deferred crashes.
  Search only; no download/install. Runner only.
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$CurrentModule, [Parameter(Mandatory = $true)][string]$BaselineModule, [int]$Cycles = 8)
$ErrorActionPreference = 'Continue'
$productCrash = $false
$work = Join-Path $env:RUNNER_TEMP ('claude-crash-' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($work)
$child = @'
param([string]$Variant, [string]$Module, [int]$Cycles)
$ErrorActionPreference = 'Stop'
function Emit([string]$t) { [Console]::Out.WriteLine($t); [Console]::Out.Flush() }
$cb = @"
using System; using System.Runtime.InteropServices;
namespace ClaudeCrash {
  [ComVisible(true), Guid("88AEE058-D4B0-4725-A2F1-814A67AE964C"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface ISearchCompletedCallback { void Invoke([MarshalAs(UnmanagedType.IUnknown)] object j, [MarshalAs(UnmanagedType.IUnknown)] object a); }
  [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
  public sealed class Typed : ISearchCompletedCallback { public static int Calls; public void Invoke(object j, object a) { System.Threading.Interlocked.Increment(ref Calls); } }
  [ComVisible(true), Guid("7C1D2E00-0000-4000-8000-00000000C1A0"), InterfaceType(ComInterfaceType.InterfaceIsIDispatch)]
  public interface IDispCb { [DispId(0)] void Invoke([MarshalAs(UnmanagedType.IDispatch)] object j, [MarshalAs(UnmanagedType.IDispatch)] object a); }
  [ComVisible(true), ClassInterface(ClassInterfaceType.None), ComDefaultInterface(typeof(IDispCb))]
  public sealed class Disp : IDispCb { public static int Calls; public void Invoke(object j, object a) { System.Threading.Interlocked.Increment(ref Calls); } }
}
"@
Add-Type -TypeDefinition $cb
Emit ('BEGIN ' + $Variant)
for ($n = 1; $n -le $Cycles; $n++) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  if ($Variant -like '*product-*') {
    $st = [hashtable]::Synchronized(@{ CancelRequested = $false })
    $rs = [RunspaceFactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.Open(); $ps = [PowerShell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript('param($m,$s) Import-Module $m -Force; $r = Search-DeviceWatchUpdates -ProgressState $s -TimeoutSeconds 120; $r.Cancelled').AddArgument($Module).AddArgument($st)
    $a = $ps.BeginInvoke(); Start-Sleep -Milliseconds 800; $st.CancelRequested = $true; [void]$a.AsyncWaitHandle.WaitOne(120000); $c = @($ps.EndInvoke($a))[-1]; $ps.Dispose(); $rs.Dispose()
    Emit ('ITER ' + $n + ' cancelled=' + $c + ' ms=' + $sw.ElapsedMilliseconds)
  } else {
    $s = New-Object -ComObject Microsoft.Update.Session; $q = $s.CreateUpdateSearcher(); $q.Online = $true
    $callback = if ($Variant -like '*typed*') { New-Object ClaudeCrash.Typed } else { New-Object ClaudeCrash.Disp }
    $j = $q.BeginSearch("IsInstalled=0 and IsHidden=0 and Type='Driver'", $callback, $null)
    Start-Sleep -Milliseconds 800; $j.RequestAbort()
    if ($Variant -like '*wait*') {
      $w = [Diagnostics.Stopwatch]::StartNew(); while (-not $j.IsCompleted -and $w.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 100 }
      try { [void]$q.EndSearch($j) } catch {}; try { $j.CleanUp() } catch {}
      Emit ('ITER ' + $n + ' completedAfterAbortMs=' + $w.ElapsedMilliseconds + ' isCompleted=' + $j.IsCompleted)
    } else { Emit ('ITER ' + $n + ' released-immediately') }
    foreach ($o in @($j, $q, $s)) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) } catch {} }
  }
}
Emit 'LOOP-DONE; idling 15 s for deferred callbacks'
[GC]::Collect(); [GC]::WaitForPendingFinalizers(); Start-Sleep -Seconds 15
Emit ('SURVIVED typedCalls=' + [ClaudeCrash.Typed]::Calls + ' dispCalls=' + [ClaudeCrash.Disp]::Calls)
exit 0
'@
$file = Join-Path $work 'child.ps1'; Set-Content -LiteralPath $file -Value $child -Encoding UTF8
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
foreach ($v in @(
    @('X1-product-current', $CurrentModule), @('X2-product-baseline-31f5ffd', $BaselineModule),
    @('X3-direct-typed-wait', ''), @('X4-direct-dispatch-wait', ''),
    @('X5-direct-typed-release-immediately', ''), @('X6-direct-dispatch-release-immediately', ''))) {
    $name = $v[0]; $out = Join-Path $work ($name + '.out'); $start = Get-Date
    $p = Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $file, '-Variant', $name, '-Module', $(if ($v[1]) { $v[1] } else { 'none' }), '-Cycles', $Cycles) -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError ($out + '.err')
    $null = $p.Handle; $exited = $p.WaitForExit(600000); if (-not $exited) { try { $p.Kill() } catch {} }
    $code = $p.ExitCode
    if ($name -eq 'X1-product-current' -and ($code -ne 0 -or -not $exited)) { $productCrash = $true }
    Write-Output ('VARIANT {0} | exited={1} exit=0x{2:X8} | {3}' -f $name, $exited, ([int64]$code -band 0xFFFFFFFF), $(if ($code -eq 0) { 'NO CRASH' } else { 'CRASH/ABNORMAL' }))
    foreach ($l in @(Get-Content -LiteralPath $out -ErrorAction SilentlyContinue | Select-Object -Last 4)) { Write-Output ('  ' + $l) }
    foreach ($l in @(Get-Content -LiteralPath ($out + '.err') -ErrorAction SilentlyContinue | Where-Object { $_ -and $_.Trim() } | Select-Object -Last 4)) { Write-Output ('  err> ' + $l) }
    try { foreach ($e in @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $start; Id = 1000 } -ErrorAction Stop | Select-Object -First 1)) { Write-Output ('  event> ' + (($e.Message -split "`r?`n" | Where-Object { $_ -match 'Faulting module name|Exception code' }) -join ' | ')) } } catch {}
}
if ($productCrash) { Write-Output 'CLAUDE GATE FAIL: current product code crashes or hangs across repeated Windows Update cancellations (X1).'; exit 1 }
Write-Output 'CLAUDE GATE PASS: current product survived repeated cancellations (X1).'
