# Synthetic benchmark: no real hardware, no network, no arbitrary latency gate.
[CmdletBinding()]
param([ValidateRange(1,10)][int]$Repetitions=3,[string]$BaselinePath='')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\DeviceWatch.Inventory.psm1') -Force
if ($BaselinePath) { Import-Module $BaselinePath -Prefix Baseline -Force }
function Measure-Merge([string]$Command,[object[]]$Rows,$Scan,[int]$Runs) {
    $times=New-Object 'System.Collections.Generic.List[double]'
    $result=@()
    for ($i=0;$i -lt $Runs;$i++) {
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $result=@(& $Command -Items $Rows -ScanResult $Scan)
        $watch.Stop();$times.Add($watch.Elapsed.TotalMilliseconds)
    }
    $ordered=@($times | Sort-Object)
    [pscustomobject]@{MedianMs=[Math]::Round($ordered[[int][Math]::Floor(($ordered.Count-1)/2)],2);MaxMs=[Math]::Round($ordered[-1],2);Rows=$result;Samples=@($times.ToArray())}
}
foreach ($case in @(@(200,20),@(1000,100),@(2000,200))) {
    $n=$case[0];$u=$case[1]
    # First U rows have precisely one match; other rows must be NoOffer.
    $rows=@(for($i=0;$i -lt $n;$i++) {
        [pscustomobject]@{
            Id=('row-'+$i);Name=('Synthetic driver '+$i);Kind='driver';Provider='Synthetic vendor'
            InstalledVersion='1.0';AvailableVersion='Not verified';Status='Review';WindowsUpdateTitle=''
            PrivateHardwareIds=@(('PCI\QA_'+$i),('PCI\QA_EXTRA_'+$i))
        }
    })
    $offers=@(for($i=0;$i -lt $u;$i++) {
        [pscustomobject]@{Id=('offer-'+$i);Title=('Synthetic offer '+$i);DriverClass='System';HardwareIds=@(('PCI\QA_'+$i));Provider='Synthetic vendor';Model=('Synthetic '+$i);BrowseOnly=$true}
    })
    $scan=[pscustomobject]@{Success=$true;Partial=$false;Cancelled=$false;Updates=$offers;CheckedAt='synthetic'}
    $measure=Measure-Merge 'Merge-DeviceWatchUpdates' $rows $scan $Repetitions
    if ($measure.Rows.Count -ne $n) { throw 'Benchmark correctness failure: row count' }
    for($i=0;$i -lt $n;$i++) {
        if ($i -lt $u) {
            if ($measure.Rows[$i].Status -ne 'Available' -or $measure.Rows[$i].WindowsUpdateTitle -cne ('Synthetic offer '+$i)) { throw 'Benchmark correctness failure: matched offer' }
        } elseif ($measure.Rows[$i].Status -ne 'NoOffer' -or $measure.Rows[$i].WindowsUpdateTitle) { throw 'Benchmark correctness failure: false offer' }
    }
    $baseline=$null
    if ($BaselinePath -and $n -eq 200) {
        $old=Measure-Merge 'Merge-BaselineDeviceWatchUpdates' $rows $scan $Repetitions
        if ($old.Rows.Count -ne $measure.Rows.Count) { throw 'Baseline comparison row count differs' }
        for($i=0;$i -lt $n;$i++) {
            if ($old.Rows[$i].Status -cne $measure.Rows[$i].Status -or $old.Rows[$i].WindowsUpdateTitle -cne $measure.Rows[$i].WindowsUpdateTitle) { throw 'Baseline comparison semantics differ' }
        }
        $baseline=$old.MedianMs
    }
    [pscustomobject]@{Devices=$n;Offers=$u;Runs=$Repetitions;IndexedMedianMs=$measure.MedianMs;IndexedMaxMs=$measure.MaxMs;BaselineMedianMs=$baseline;SamplesMs=$measure.Samples;Correct=$true} | ConvertTo-Json -Compress
}
