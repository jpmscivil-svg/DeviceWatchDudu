#requires -Version 5.1
[CmdletBinding()]
param([switch]$Demo, [switch]$SmokeTest)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
# Shown in the header and window title so users can tell which build they are running.
$script:DWVersion = '0.4.1'
$script:DWBuild = '2026-11-28 (GPT G04-G09 fixes: catalog applicability and paging, ASUS beta filter, safer firmware claims)'
trap {
    if ($SmokeTest) { throw $_ }
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][Windows.MessageBox]::Show('DeviceWatch could not start. Run the included tests from Windows PowerShell to check the installation.', 'DeviceWatch')
    } catch {}
    exit 1
}
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'DeviceWatch requires Windows.' }
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { throw 'Start DeviceWatch using the included CMD launcher or Windows PowerShell with -STA.' }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Providers.psm1')
[xml]$markup = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui\MainWindow.xaml'))
$reader = New-Object Xml.XmlNodeReader $markup
try { $window = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Close() }
$controlNames = @(
    'NavAll','NavDrivers','NavFirmware','NavUtilities','NavIgnored','DeviceSummary','ScanTime',
    'PageHeading','PageSubtitle','CancelScan','ScanAll','OfferSummary','ReviewSummary','TotalSummary',
    'SearchBox','OnlineCheck','AddPortable','ResultCount','DeviceList','WelcomePanel','DetailKind',
    'DetailName','DetailDescription','DetailInstalled','DetailAvailable','DetailMatch','DetailCost',
    'DetailSource','DetailNotes','OpenSource','IgnoreItem','CoverageNote','StatusText','ScanProgress','ShowNotices','AppVersion','ShowSpecs'
)
$controls = @{}
foreach ($name in $controlNames) {
    $controls[$name] = $window.FindName($name)
    if ($null -eq $controls[$name]) { throw 'The DeviceWatch interface is incomplete.' }
}
$controls.AppVersion.Text = 'Version ' + $script:DWVersion + '  /  ' + $script:DWBuild
$window.Title = 'DeviceWatch ' + $script:DWVersion
$ignored = @{}
if (-not $Demo -and -not $SmokeTest) {
    foreach ($id in @((Read-DeviceWatchPreferences).IgnoredIds)) { $ignored[[string]$id] = $true }
}
$script:dw = @{
    Window=$window; Controls=$controls; Items=@(); Ignored=$ignored; Category='all'; HasScanned=$false
    Notices=@(); Busy=$false; Worker=$null; Runspace=$null; Async=$null; Progress=$null; Closing=$false
    PortablePaths=@(); SystemModel=''; Demo=[bool]$Demo; SmokeTest=[bool]$SmokeTest; Specs=@()
}

function Get-DWValue {
    param($Record, [string]$Name, $Fallback = '')
    if ($null -ne $Record -and $Record.PSObject.Properties[$Name] -and $null -ne $Record.$Name) { return $Record.$Name }
    return $Fallback
}

function Show-DWMessage {
    param([string]$Text, [string]$Title = 'DeviceWatch')
    [void][Windows.MessageBox]::Show($script:dw.Window, $Text, $Title, [Windows.MessageBoxButton]::OK, [Windows.MessageBoxImage]::Information)
}

function Update-DWDetails {
    $c = $script:dw.Controls
    $item = $c.DeviceList.SelectedItem
    if ($null -eq $item) {
        $c.DetailKind.Text = 'DEVICE DETAILS'
        $c.DetailName.Text = 'Select a device'
        $c.DetailDescription.Text = 'Versions, compatibility and official links will appear here.'
        foreach ($name in @('DetailInstalled','DetailAvailable','DetailMatch','DetailCost','DetailSource','DetailNotes')) { $c[$name].Text = '-' }
        $c.OpenSource.IsEnabled = $false
        $c.IgnoreItem.IsEnabled = $false
        return
    }
    $c.DetailKind.Text = ([string]$item.Kind).ToUpperInvariant()
    $c.DetailName.Text = [string]$item.Name
    $c.DetailDescription.Text = [string](Get-DWValue $item 'Description')
    $c.DetailInstalled.Text = [string](Get-DWValue $item 'InstalledVersion' 'Not reported')
    $c.DetailAvailable.Text = [string](Get-DWValue $item 'AvailableVersion' 'Not verified')
    $c.DetailMatch.Text = [string](Get-DWValue $item 'MatchDetails' 'Not verified')
    $c.DetailCost.Text = [string](Get-DWValue $item 'Cost' 'Check publisher')
    $c.DetailSource.Text = [string](Get-DWValue $item 'SourceName' 'Not checked')
    $notes = [string](Get-DWValue $item 'ReleaseNotes')
    $title = [string](Get-DWValue $item 'WindowsUpdateTitle')
    $nl = [Environment]::NewLine
    if ($title) { $notes = 'Windows update title:' + $nl + $title + $nl + $nl + $notes }
    $method = [string](Get-DWValue $item 'Method')
    if ($method) { $notes += $nl + $nl + 'Update method: ' + $method }
    $c.DetailNotes.Text = $notes.Trim()
    $target = [string](Get-DWValue $item 'ActionTarget')
    $c.OpenSource.IsEnabled = [bool](Test-DeviceWatchActionTarget -Target $target)
    $c.OpenSource.Content = [string](Get-DWValue $item 'ActionLabel' 'Open official source')
    $c.IgnoreItem.IsEnabled = $true
    if ($script:dw.Ignored.ContainsKey([string]$item.Id)) { $c.IgnoreItem.Content = 'Restore checks for this item' }
    else { $c.IgnoreItem.Content = 'Ignore this item' }
}

$script:DWCategoryOrder = @('System firmware (BIOS/UEFI)','Storage firmware','Device firmware','Graphics','Processor','Motherboard and chipset','Storage','Network','Bluetooth','Audio','USB controllers and devices','Keyboards, mice and input','Monitors','Cameras and imaging','Printers','Power and battery','Security and sensors','Hardware utilities','Software components','Other devices')
# Compute labels once for each result, rather than at every search keystroke.
function Initialize-DWDisplay {
    foreach ($item in @($script:dw.Items)) {
        $label = [string](Get-DWValue $item 'StatusLabel' 'Needs checking')
        $colour = switch ([string]$item.Status) { 'Available' { '#346B50' } 'Current' { '#346B50' } 'Review' { '#8A6427' } default { '#68786D' } }
        if ($script:dw.Ignored.ContainsKey([string]$item.Id)) { $label = 'Ignored - excluded from the main list'; $colour = '#68786D' }
        $kindLabel = switch ([string]$item.Kind) { 'driver' {'Driver'} 'firmware' {'Firmware'} default {'Utility'} }
        $item | Add-Member NoteProperty DescriptionLine ($kindLabel + ' / ' + [string]$item.Provider) -Force
        $item | Add-Member NoteProperty VersionLine ([string]$item.InstalledVersion + '  ->  ' + [string]$item.AvailableVersion) -Force
        $item | Add-Member NoteProperty DisplayStatus $label -Force
        $item | Add-Member NoteProperty StatusColor $colour -Force
        $category = [string](Get-DWValue $item 'Category' '')
        if (-not $category) { $category = switch ([string]$item.Kind) { 'utility' { 'Hardware utilities' } 'firmware' { 'Device firmware' } default { 'Other devices' } } }
        $item | Add-Member NoteProperty Category $category -Force
        $order = [array]::IndexOf($script:DWCategoryOrder, $category); if ($order -lt 0) { $order = 99 }
        $item | Add-Member NoteProperty CategoryOrder $order -Force
        $item | Add-Member NoteProperty SearchText (@($item.Name,$item.Provider,$item.InstalledVersion,$item.AvailableVersion,$category) -join ' ') -Force
    }
}
function Update-DWView {
    $c = $script:dw.Controls
    $selectedId = ''
    if ($null -ne $c.DeviceList.SelectedItem) { $selectedId = [string]$c.DeviceList.SelectedItem.Id }
    $query = $c.SearchBox.Text.Trim()
    $visible = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in @($script:dw.Items)) {
        $isIgnored = $script:dw.Ignored.ContainsKey([string]$item.Id)
        $inCategory = switch ($script:dw.Category) {
            'ignored' { $isIgnored }
            'offers' { -not $isIgnored -and [string]$item.Status -eq 'Available' }
            'review' { -not $isIgnored -and [string]$item.Status -eq 'Review' }
            'all' { -not $isIgnored }
            default { -not $isIgnored -and $script:dw.Category -eq $item.Kind }
        }
        if (-not $inCategory) { continue }
        if ($query -and $item.SearchText.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $visible.Add($item)
    }
    $sorted = New-Object 'System.Collections.Generic.List[object]'
    foreach ($entry in @($visible | Sort-Object CategoryOrder, Category, Name)) { $sorted.Add($entry) }
    $visible = $sorted
    $view = [System.Windows.Data.ListCollectionView]::new($visible)
    $view.GroupDescriptions.Add([System.Windows.Data.PropertyGroupDescription]::new('Category'))
    $c.DeviceList.ItemsSource = $view
    $selected = @($visible | Where-Object { $_.Id -eq $selectedId })
    if ($selected.Count -gt 0) { $c.DeviceList.SelectedItem = $selected[0] }
    elseif ($visible.Count -gt 0) { $c.DeviceList.SelectedIndex = 0 }
    Update-DWDetails
    $c.ResultCount.Text = [string]$visible.Count + ' items'
    $active = @($script:dw.Items | Where-Object { -not $script:dw.Ignored.ContainsKey([string]$_.Id) })
    $c.OfferSummary.Text = [string]@($active | Where-Object Status -eq 'Available').Count + ' update offers'
    $c.ReviewSummary.Text = [string]@($active | Where-Object Status -eq 'Review').Count + ' to review'
    $c.TotalSummary.Text = [string]$active.Count + ' items'
    $navMap = @{NavAll='all';NavDrivers='driver';NavFirmware='firmware';NavUtilities='utility';NavIgnored='ignored'}
    $navNames = @{all='All devices';driver='Drivers';firmware='Firmware';utility='Utilities';ignored='Ignored';offers='Update offers';review='To review'}
    foreach ($nav in $navMap.Keys) {
        $category = $navMap[$nav]
        $count = if ($category -eq 'ignored') { @($script:dw.Items | Where-Object { $script:dw.Ignored.ContainsKey([string]$_.Id) }).Count } elseif ($category -eq 'all') { $active.Count } else { @($active | Where-Object Kind -eq $category).Count }
        $c[$nav].Content = $navNames[$category] + '  ' + [string]$count
        $c[$nav].Background = if ($script:dw.Category -eq $category) { '#E7F0EA' } else { 'Transparent' }
        $c[$nav].Foreground = if ($script:dw.Category -eq $category) { '#346B50' } else { '#5D7063' }
    }
    if ($script:dw.HasScanned) { $c.PageHeading.Text = if ($script:dw.Category -eq 'all') { 'Your updates' } else { $navNames[$script:dw.Category] } }
    $c.WelcomePanel.Visibility = if ($visible.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    if ($script:dw.HasScanned) {
        $c.WelcomePanel.Children[0].Text = 'No matching items.'
        $c.WelcomePanel.Children[1].Text = 'Try another category or clear the Find field.'
        $c.WelcomePanel.Children[2].Text = 'Unsupported or unavailable sources stay marked for review.'
        $c.WelcomePanel.Children[3].Text = ''
    }
}

function Show-DWSpecs {
    $c = $script:dw.Controls
    $script:dw.ShowingSpecs = $true
    $c.DetailKind.Text = 'THIS PC'
    $c.DetailName.Text = if ($script:dw.SystemModel) { $script:dw.SystemModel } else { 'This PC' }
    $c.DetailDescription.Text = 'Hardware summary read from Windows on this PC. Serial numbers, user and computer names are not collected.'
    $lines = @(foreach ($s in @($script:dw.Specs)) { [string](Get-DWValue $s 'Label') + ':  ' + [string](Get-DWValue $s 'Value') })
    if ($lines.Count -eq 0) { $lines = @('Run a scan to read this PC''s specifications.') }
    foreach ($name in @('DetailInstalled','DetailAvailable','DetailMatch','DetailCost','DetailSource')) { $c[$name].Text = '-' }
    $c.DetailNotes.Text = ($lines -join [Environment]::NewLine)
    $c.OpenSource.IsEnabled = $false
    $c.IgnoreItem.IsEnabled = $false
}

function Set-DWResult {
    param($Result)
    $script:dw.Items = @($Result.Items)
    Initialize-DWDisplay
    $script:dw.Notices = @($Result.Notices)
    $script:dw.SystemModel = [string]$Result.SystemModel
    $script:dw.Specs = @($(if ($Result.PSObject.Properties['Specs']) { $Result.Specs } else { @() }))
    $script:dw.HasScanned = $true
    $c = $script:dw.Controls
    $c.DeviceSummary.Text = if ($script:dw.SystemModel) { $script:dw.SystemModel } else { 'This PC' }
    $c.ScanTime.Text = 'Checked ' + [DateTime]::Now.ToString('HH:mm')
    $c.PageSubtitle.Text = [string]$Result.WindowsUpdateStatus
    $c.StatusText.Text = if (Get-DWValue $Result 'TimedOut' $false) { 'Time limit reached - results may be incomplete. See scan notes.' } elseif ($Result.Cancelled) { 'Cancelled - results may be incomplete. See scan notes.' } else { 'Scan finished. Review sources and compatibility before updating.' }
    $c.CoverageNote.Text = 'No Windows offer is not a guarantee of the latest vendor release. Unverified firmware needs a manufacturer check.'
    if ($script:dw.Demo -or $script:dw.SmokeTest) {
        $c.StatusText.Text = 'DEMO - synthetic examples; no hardware scan or network request.'
        $c.PageSubtitle.Text = 'Demo data - example versions only.'
    }
    Update-DWView
}

function Start-DWScan {
    if ($script:dw.Busy) { return }
    if ($script:dw.Demo) { Set-DWResult (Get-DeviceWatchDemoResult); return }
    $c = $script:dw.Controls
    $script:dw.Busy = $true
    $script:dw.Progress = [hashtable]::Synchronized(@{Phase='Starting scan...';Percent=0;CancelRequested=$false})
    $c.ScanAll.IsEnabled = $false
    $c.AddPortable.IsEnabled = $false
    $c.OnlineCheck.IsEnabled = $false
    $c.CancelScan.Visibility = 'Visible'
    $c.CancelScan.IsEnabled = $true
    $c.ScanProgress.Visibility = 'Visible'
    $c.StatusText.Text = 'Starting scan...'
    $script:dw.Runspace = [RunspaceFactory]::CreateRunspace()
    $script:dw.Runspace.ApartmentState = 'MTA'
    $script:dw.Runspace.ThreadOptions = 'ReuseThread'
    $script:dw.Runspace.Open()
    $script:dw.Worker = [PowerShell]::Create()
    $script:dw.Worker.Runspace = $script:dw.Runspace
    $workerScript = {
        param($ModulePath, $CheckOnline, $Progress, $PortablePaths)
        $ErrorActionPreference = 'Stop'
        Import-Module $ModulePath -Force
        Get-DeviceWatchScan -Online:$CheckOnline -ProgressState $Progress -PortablePaths $PortablePaths
    }
    [void]$script:dw.Worker.AddScript($workerScript.ToString()).AddArgument((Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1')).AddArgument([bool]$c.OnlineCheck.IsChecked).AddArgument($script:dw.Progress).AddArgument([string[]]$script:dw.PortablePaths)
    $script:dw.Async = $script:dw.Worker.BeginInvoke()
    $script:dw.Timer.Start()
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(200)
$script:dw.Timer = $timer
$timer.Add_Tick({
    if ($script:dw.Closing -or -not $script:dw.Busy) { return }
    $c = $script:dw.Controls
    $c.StatusText.Text = [string]$script:dw.Progress.Phase
    $c.ScanProgress.Value = [double]$script:dw.Progress.Percent
    if (-not $script:dw.Async.IsCompleted) { return }
    $script:dw.Timer.Stop()
    try {
        $results = @($script:dw.Worker.EndInvoke($script:dw.Async))
        if ($results.Count -eq 0 -or -not $results[-1].PSObject.Properties['Items']) { throw 'No scan result.' }
        Set-DWResult $results[-1]
    } catch {
        $script:dw.Notices = @('The scan could not complete. A system inventory or update service may be unavailable. Try a local-only scan by clearing Check online.')
        $c.StatusText.Text = 'Scan incomplete. See scan notes. Previous results have been kept.'
    } finally {
        $script:dw.Worker.Dispose()
        $script:dw.Runspace.Dispose()
        $script:dw.Worker = $null; $script:dw.Runspace = $null; $script:dw.Async = $null
        $script:dw.Busy = $false
        $c.ScanAll.IsEnabled = $true
        $c.AddPortable.IsEnabled = $true
        $c.OnlineCheck.IsEnabled = $true
        $c.CancelScan.Visibility = 'Collapsed'
        $c.ScanProgress.Visibility = 'Collapsed'
    }
})

foreach ($navName in @('NavAll','NavDrivers','NavFirmware','NavUtilities','NavIgnored')) {
    $controls[$navName].Add_Click({
        param($sender, $eventArgs)
        $script:dw.Category = [string]$sender.Tag
        Update-DWView
    })
}
$searchTimer=New-Object Windows.Threading.DispatcherTimer
$searchTimer.Interval=[TimeSpan]::FromMilliseconds(200)
$script:dw.SearchTimer=$searchTimer
$searchTimer.Add_Tick({ $script:dw.SearchTimer.Stop(); if (-not $script:dw.Closing) { Update-DWView } })
$controls.SearchBox.Add_TextChanged({ $script:dw.SearchTimer.Stop(); $script:dw.SearchTimer.Start() })
$controls.DeviceList.Add_SelectionChanged({ $script:dw.ShowingSpecs = $false; Update-DWDetails })
$controls.OfferSummary.Add_MouseLeftButtonUp({ $script:dw.Category = 'offers'; Update-DWView })
$controls.ReviewSummary.Add_MouseLeftButtonUp({ $script:dw.Category = 'review'; Update-DWView })
$controls.TotalSummary.Add_MouseLeftButtonUp({ $script:dw.Category = 'all'; Update-DWView })
$controls.DeviceSummary.Add_MouseLeftButtonUp({ Show-DWSpecs })
$controls.ShowSpecs.Add_MouseLeftButtonUp({ Show-DWSpecs })
$controls.ScanAll.Add_Click({
    try { Start-DWScan } catch {
        $script:dw.Timer.Stop()
        if ($null -ne $script:dw.Worker) { try { if ($null -eq $script:dw.Async -or $script:dw.Async.IsCompleted) { $script:dw.Worker.Dispose() } else { [void]$script:dw.Worker.BeginStop($null,$null) } } catch {} }
        if ($null -ne $script:dw.Runspace -and ($null -eq $script:dw.Async -or $script:dw.Async.IsCompleted)) { try { $script:dw.Runspace.Dispose() } catch {} }
        $script:dw.Worker=$null; $script:dw.Runspace=$null; $script:dw.Async=$null
        $script:dw.Busy = $false
        $script:dw.Controls.ScanAll.IsEnabled = $true
        $script:dw.Controls.AddPortable.IsEnabled = $true
        $script:dw.Controls.OnlineCheck.IsEnabled = $true
        $script:dw.Controls.CancelScan.Visibility = 'Collapsed'
        $script:dw.Controls.ScanProgress.Visibility = 'Collapsed'
        Show-DWMessage 'The scanner could not start. Close DeviceWatch and open it again.'
    }
})
$controls.CancelScan.Add_Click({
    if ($null -ne $script:dw.Progress) {
        $script:dw.Progress.CancelRequested = $true
        $script:dw.Controls.StatusText.Text = 'Cancelling - waiting for the active check to stop...'
        $script:dw.Controls.CancelScan.IsEnabled = $false
    }
})
$controls.IgnoreItem.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($null -eq $item) { return }
    $id = [string]$item.Id
    if ($script:dw.Ignored.ContainsKey($id)) { $script:dw.Ignored.Remove($id) } else { $script:dw.Ignored[$id] = $true }
    Initialize-DWDisplay
    Update-DWView
    if (-not $script:dw.Demo -and -not $script:dw.SmokeTest) {
        try { Write-DeviceWatchPreferences -IgnoredIds @($script:dw.Ignored.Keys) }
        catch { Show-DWMessage 'Ignore preferences could not be saved. They remain active for this session.' }
    }
})
$controls.OpenSource.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    $target = [string](Get-DWValue $item 'ActionTarget')
    if (-not (Test-DeviceWatchActionTarget -Target $target)) { return }
    try { Start-Process -FilePath $target -ErrorAction Stop }
    catch { Show-DWMessage 'The official source could not be opened. Check your default browser or Windows settings access.' }
})
$controls.AddPortable.Add_Click({
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Title = 'Choose a supported hardware utility executable'
    $dialog.Filter = 'Programs (*.exe)|*.exe'
    $dialog.CheckFileExists = $true
    if ($dialog.ShowDialog($script:dw.Window) -ne $true) { return }
    try {
        $item = Get-DeviceWatchPortableUtility -FilePath $dialog.FileName
        if ($null -eq $item) { Show-DWMessage 'This executable is not a recognized hardware utility. See the README for supported utilities.'; return }
        $script:dw.PortablePaths = @($script:dw.PortablePaths + $dialog.FileName | Select-Object -Unique)
        $enriched = @(Add-DeviceWatchSupportLinks -Items @($item) -SystemModel $script:dw.SystemModel)
        $script:dw.Items = @($script:dw.Items | Where-Object Id -ne $item.Id) + $enriched
        Initialize-DWDisplay
        $script:dw.HasScanned = $true
        $script:dw.Category = 'utility'
        Update-DWView
        $script:dw.Controls.StatusText.Text = 'Portable utility added for this session. Scan all devices to check online.'
    } catch { Show-DWMessage 'The selected executable metadata could not be read. The program was not run.' }
})
$controls.ShowNotices.Add_Click({
    $notes = @($script:dw.Notices)
    if ($notes.Count -eq 0) {
        $notes = @('DeviceWatch reads local hardware and utility versions. Online scans use the configured Windows update service and supported publishers. It never downloads or installs updates. Firmware support links are not proof of an available compatible release.')
    }
    Show-DWMessage ($notes -join ([Environment]::NewLine + [Environment]::NewLine)) 'Scan notes'
})
$window.Add_Closing({
    $script:dw.Closing = $true
    $script:dw.Timer.Stop()
    $script:dw.SearchTimer.Stop()
    if ($script:dw.Busy -and $null -ne $script:dw.Progress) {
        $script:dw.Progress.CancelRequested = $true
        try { [void]$script:dw.Worker.BeginStop($null, $null) } catch {}
    }
})

Update-DWView
if ($Demo -or $SmokeTest) { Set-DWResult (Get-DeviceWatchDemoResult) }
if ($SmokeTest) {
    if ($window.Title -ne ('DeviceWatch ' + $script:DWVersion) -or $controls.AppVersion.Text -notlike ('Version ' + $script:DWVersion + '*')) { throw 'UI smoke test: version label missing.' }
    if ($controls.DeviceList.Items.Count -ne 6) { throw 'UI smoke test: initial list failed.' }
    $script:dw.Category = 'firmware'; Update-DWView
    if ($controls.DeviceList.Items.Count -ne 2) { throw 'UI smoke test: firmware filter failed.' }
    $controls.SearchBox.Text = 'Northstar'; Update-DWView
    if ($controls.DeviceList.Items.Count -ne 1 -or $controls.DetailName.Text -ne 'Northstar NV500 SSD') { throw 'UI smoke test: search or details failed.' }
    $controls.SearchBox.Text = ''; $script:dw.Category = 'offers'; Update-DWView
    if ($controls.DeviceList.Items.Count -ne 3) { throw 'UI smoke test: update-offer filter failed.' }
    $script:dw.Category = 'review'; Update-DWView
    if ($controls.DeviceList.Items.Count -ne 2) { throw 'UI smoke test: review filter failed.' }
    $script:dw.Category = 'all'; Update-DWView
    if (@($controls.DeviceList.Items.Groups).Count -lt 3) { throw 'UI smoke test: category groups missing.' }
    Show-DWSpecs
    if ($controls.DetailName.Text -ne 'Example PC' -or $controls.DetailNotes.Text -notmatch 'Processor') { throw 'UI smoke test: PC specifications view failed.' }
    $window.Close()
    Write-Output 'PASS: native UI loaded; category filter, search, detail selection, summary filters, groups and specs work.'
    return
}
try { [void]$window.ShowDialog() }
finally {
    $script:dw.Timer.Stop()
    $script:dw.SearchTimer.Stop()
    if ($null -ne $script:dw.Async -and $script:dw.Async.AsyncWaitHandle.WaitOne(500)) {
        try { [void]$script:dw.Worker.EndInvoke($script:dw.Async) } catch {}
        try { $script:dw.Worker.Dispose() } catch {}
        try { $script:dw.Runspace.Dispose() } catch {}
    }
    # Matching IDs, selected executable paths and results are discarded on exit.
    $script:dw.Items = @()
    $script:dw.PortablePaths = @()
}
