#requires -Version 5.1
<#
  CLAUDE-AUTHORED UI filter benchmark for Start-DeviceWatch.ps1 (works on baseline and current).
  Loads the real window code through the built-in -SmokeTest path (synthetic demo data, no scan, no network),
  swaps in 200 / 1,000 / 2,000 / 5,000 synthetic rows and times the real Update-DWView work per search change.
  Current code debounces (200 ms DispatcherTimer); with no dispatcher pumping here, the script calls Update-DWView
  directly after each text change, so figures are the work done once the debounce fires. Layout/render excluded.

    powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File Measure-ClaudeView.ps1 -RepoRoot <checkout> -Label current -OutFile claude-view.json
#>
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$RepoRoot, [string]$Label = 'checkout', [string]$OutFile = '', [int[]]$Sizes = @(200, 1000, 2000, 5000), [double]$StepLimitSeconds = 10)

. (Join-Path $RepoRoot 'Start-DeviceWatch.ps1') -SmokeTest
$debounced = [bool](Get-Command Initialize-DWDisplay -ErrorAction SilentlyContinue)
$keys = @('S', 'Sy', 'Syn', 'Synt', 'Synth', 'Synthe', 'Synthet', 'Syntheti', 'Synthetic', 'Synthetic ', 'Synthetic d', 'Synthetic de',
    'Synthetic dev', 'Synthetic devi', 'Synthetic devic', 'Synthetic device', 'Synthetic device 1', 'Synthetic device 12', 'Synthetic device 1', '')
function Get-Pct { param([double[]]$V, [double]$P) if (-not $V -or $V.Count -eq 0) { return $null }; $s = @($V | Sort-Object); [Math]::Round($s[[Math]::Max(0, [int]([Math]::Ceiling($P * $s.Count) - 1))], 1) }
function Invoke-SearchStep { param([string]$Text) $controls.SearchBox.Text = $Text; if ($debounced) { Update-DWView } }

$report = New-Object 'System.Collections.Generic.List[object]'
foreach ($size in $Sizes) {
    $rows = New-Object 'System.Collections.Generic.List[object]'
    for ($i = 0; $i -lt $size; $i++) {
        $rows.Add([pscustomobject]@{ Id = ('{0:d64}' -f $i); Name = ('Synthetic device {0}' -f $i); Kind = @('driver', 'firmware', 'utility')[$i % 3]
            Provider = ('Vendor {0}' -f ($i % 37)); InstalledVersion = ('1.0.{0}' -f $i); AvailableVersion = 'Not verified'; Status = @('Available', 'Review', 'NoOffer')[$i % 3]
            StatusLabel = 'Check publisher'; Description = 'Synthetic'; MatchDetails = ''; Cost = 'Check publisher'; SourceName = 'Synthetic'; SourceUrl = $null; ActionLabel = ''
            ActionTarget = $null; ReleaseNotes = ''; Method = ''; CheckedAt = ''; WindowsUpdateTitle = ''; PrivateHardwareIds = @() })
    }
    $script:dw.Items = $rows.ToArray(); $script:dw.Ignored = @{}
    for ($i = 0; $i -lt $size; $i += 10) { $script:dw.Ignored[('{0:d64}' -f $i)] = $true }
    $script:dw.Category = 'all'; $script:dw.HasScanned = $true
    $sw = New-Object Diagnostics.Stopwatch
    $sw.Restart(); if ($debounced) { Initialize-DWDisplay }; $controls.SearchBox.Text = ''; Update-DWView; $sw.Stop(); $resultMs = $sw.Elapsed.TotalMilliseconds
    $times = New-Object 'System.Collections.Generic.List[double]'; $stopped = $false
    [GC]::Collect(); $mem0 = [GC]::GetTotalMemory($true)
    foreach ($pass in 1..2) {
        foreach ($t in $keys) { $sw.Restart(); Invoke-SearchStep $t; $sw.Stop(); if ($pass -eq 2) { $times.Add($sw.Elapsed.TotalMilliseconds) }; if ($sw.Elapsed.TotalSeconds -gt $StepLimitSeconds) { $stopped = $true; break } }
        if ($stopped) { break }
    }
    $mem1 = [GC]::GetTotalMemory($true)
    $controls.DeviceList.SelectedIndex = [Math]::Min(5, $controls.DeviceList.Items.Count - 1); $selId = [string]$controls.DeviceList.SelectedItem.Id
    Invoke-SearchStep 'Synthetic'; $kept = ([string]$controls.DeviceList.SelectedItem.Id -ceq $selId)
    # Ignore exactly as the button does in this checkout: 0.5.0+ updates one row (Set-DWIgnored); older builds rebuild everything.
    if (Get-Command Set-DWIgnored -ErrorAction SilentlyContinue) {
        Invoke-SearchStep ''
        $samples = New-Object 'System.Collections.Generic.List[double]'
        foreach ($k in 1..5) { $controls.DeviceList.SelectedIndex = [Math]::Min(3, $controls.DeviceList.Items.Count - 1); $it = $controls.DeviceList.SelectedItem; $sw.Restart(); Set-DWIgnored $it; $sw.Stop(); $samples.Add($sw.Elapsed.TotalMilliseconds) }
        $ignoreMs = Get-Pct $samples.ToArray() 0.5
    } else { $sw.Restart(); $script:dw.Ignored[('{0:d64}' -f 1)] = $true; if ($debounced) { Initialize-DWDisplay }; Update-DWView; $sw.Stop(); $ignoreMs = $sw.Elapsed.TotalMilliseconds }
    $sw.Restart(); $script:dw.Category = 'driver'; Update-DWView; $sw.Stop(); $categoryMs = $sw.Elapsed.TotalMilliseconds; $script:dw.Category = 'all'
    $report.Add([pscustomobject]@{ Label = $Label; Debounced = $debounced; Rows = $size; ResultDisplayMs = [Math]::Round($resultMs, 1)
        KeystrokeMedianMs = (Get-Pct $times.ToArray() 0.5); KeystrokeP95Ms = (Get-Pct $times.ToArray() 0.95); Steps = $times.Count
        IgnoreToggleMs = [Math]::Round($ignoreMs, 1); CategorySwitchMs = [Math]::Round($categoryMs, 1); HeapGrowthKB = [Math]::Round(($mem1 - $mem0) / 1KB)
        SelectionKept = $kept; Status = $(if ($stopped) { 'STOPPED>' + $StepLimitSeconds + 's/step' } else { 'OK' }) })
    $controls.SearchBox.Text = ''
}
$report | Format-Table -AutoSize
if ($OutFile) { [pscustomobject]@{ Author = 'Claude (Anthropic)'; PSVersion = [string]$PSVersionTable.PSVersion; Note = 'Render/layout excluded; debounce delay (200 ms) not included.'; Results = $report } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $OutFile -Encoding UTF8 }
