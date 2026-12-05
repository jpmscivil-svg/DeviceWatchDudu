#requires -Version 5.1
[CmdletBinding()]
param([switch]$Demo, [switch]$SmokeTest, [switch]$InProcessWindowsUpdate, [switch]$PhysicalPreview, [switch]$PhysicalSmokeTest, [switch]$ExportAcceptanceInventory)

if ($ExportAcceptanceInventory) {
    & (Join-Path $PSScriptRoot 'tools/Export-AcceptanceInventory.ps1')
    return
}
if ($PhysicalPreview -or $PhysicalSmokeTest) {
    & (Join-Path $PSScriptRoot 'Start-DeviceWatch-Physical.ps1') -Demo:$Demo -SmokeTest:$PhysicalSmokeTest -InProcessWindowsUpdate:$InProcessWindowsUpdate
    return
}

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
# Shown in the header and window title so users can tell which build they are running.
# 0.10: one version for every window (src\DeviceWatch.Version.psm1); the classic window no longer says 0.5.2.
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Version.psm1')
$script:DWVersion = (Get-DeviceWatchVersion -AppRoot $PSScriptRoot).Title
$script:DWBuild = 'classic view'
trap {
    if ($SmokeTest -or $PhysicalSmokeTest) { throw $_ }   # never show a dialog in automated runs
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][Windows.MessageBox]::Show('DeviceWatch could not start. Run the included tests from Windows PowerShell to check the installation.', 'DeviceWatch')
    } catch {}
    exit 1
}
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'DeviceWatch requires Windows.' }
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { throw 'Start DeviceWatch using the included CMD launcher or Windows PowerShell with -STA.' }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
# Group headers bind to one persistent key object per category, so collapsed groups stay collapsed.
if (-not ('DeviceWatch.UI.GroupKey' -as [type])) {
    Add-Type -TypeDefinition 'namespace DeviceWatch.UI { public sealed class GroupKey { public string Title { get; set; } public bool IsExpanded { get; set; } public override string ToString() { return Title; } } }'
}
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
    'DetailSource','DetailNotes','OpenSource','IgnoreItem','CoverageNote','StatusText','ScanProgress','ShowNotices','AppVersion','ShowSpecs',
    'DetailEvidence','DetailChecked','CheckItemOnline','DownloadItem','RefreshOnline','InstallItem','UninstallItem','SearchWeb'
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
    Mode=''; WorkItem=$null; BoardMaker=''; BoardProduct=''; GroupKeys=@{}; Visible=$null; LastViewKey=''; Scroll=$null
    InProcess=[bool]$InProcessWindowsUpdate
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
        foreach ($name in @('DetailInstalled','DetailAvailable','DetailMatch','DetailCost','DetailSource','DetailNotes','DetailEvidence')) { $c[$name].Text = '-' }
        $c.DetailChecked.Text = ''
        $c.OpenSource.IsEnabled = $false
        $c.IgnoreItem.IsEnabled = $false
        $c.CheckItemOnline.IsEnabled = $false
        $c.DownloadItem.Visibility = 'Collapsed'
        $c.InstallItem.Visibility = 'Collapsed'
        $c.UninstallItem.Visibility = 'Collapsed'
        $c.SearchWeb.IsEnabled = $false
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
    $evidence = [string](Get-DWValue $item 'Evidence' 'Unchecked')
    $c.DetailEvidence.Text = $script:DWEvidenceText[$(if ($script:DWEvidenceText.ContainsKey($evidence)) { $evidence } else { 'Unchecked' })]
    $c.DetailEvidence.Foreground = $(switch ($evidence) { 'Confirmed' { '#346B50' } 'Current' { '#346B50' } 'Possible' { '#8A6427' } 'Unavailable' { '#8A6427' } default { '#68786D' } })
    # Each source keeps its own time: a fresh manufacturer check never makes an older Windows Update result look new.
    $times = @()
    foreach ($pair in @(@('ManufacturerCheckedAt','Manufacturer checked'), @('WindowsUpdateCheckedAt','Windows Update checked'))) {
        $at = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse([string](Get-DWValue $item $pair[0]), [ref]$at)) { $times += ($pair[1] + ' ' + $at.ToLocalTime().ToString('d MMM, HH:mm')) }
    }
    $checkedText = ($times -join '  |  ')
    if ($script:dw.Mode -eq 'item' -and [object]::ReferenceEquals($script:dw.WorkItem, $item)) { $checkedText = 'Checking online now...' }
    $c.DetailChecked.Text = $(if ($checkedText) { $checkedText } else { 'Not checked online yet' })
    $c.SearchWeb.IsEnabled = ([string]$item.Kind -ne 'utility' -or [string]$item.Provider) -and -not ($script:dw.Demo -or $script:dw.SmokeTest)
    $mr = [string](Get-DWValue $item 'ManufacturerResult')
    if ($mr -and $c.DetailNotes.Text -notlike ('*' + $mr + '*')) { $c.DetailNotes.Text = ('Manufacturer: ' + $mr + [Environment]::NewLine + [Environment]::NewLine + $c.DetailNotes.Text).Trim() }
    # Install: a verified installer downloaded in this session, or the Windows Update page for a Windows offer.
    $installer = [string](Get-DWValue $item 'DownloadedPath')
    $c.InstallItem.Tag = $null
    if ($installer -and [string](Get-DWValue $item 'DownloadSigner') -and $installer -match '\.exe$') { $c.InstallItem.Content = 'Install (starts the verified installer)'; $c.InstallItem.Tag = 'installer'; $c.InstallItem.Visibility = 'Visible' }
    elseif ([string](Get-DWValue $item 'WindowsUpdateTitle') -and [string]$item.Status -eq 'Available') { $c.InstallItem.Content = 'Install with Windows Update'; $c.InstallItem.Tag = 'windowsupdate'; $c.InstallItem.Visibility = 'Visible' }
    else { $c.InstallItem.Visibility = 'Collapsed' }
    $c.InstallItem.IsEnabled = -not $script:dw.Busy
    $entry = if ($script:dw.Demo -or $script:dw.SmokeTest) { $null } else { Get-DWValue $item 'UninstallEntry' $null }
    if ($null -eq $entry -and -not ($script:dw.Demo -or $script:dw.SmokeTest) -and -not $item.PSObject.Properties['UninstallEntry']) {
        try { $entry = Find-DeviceWatchUninstallEntry $item } catch { $entry = $null }
        $item | Add-Member -NotePropertyName UninstallEntry -NotePropertyValue $entry -Force
    }
    if ($null -ne $entry) { $c.UninstallItem.Content = 'Uninstall ' + $entry.Name; $c.UninstallItem.Visibility = 'Visible'; $c.UninstallItem.IsEnabled = -not $script:dw.Busy }
    else { $c.UninstallItem.Visibility = 'Collapsed' }
    $checkable = if ($script:dw.Demo -or $script:dw.SmokeTest) { [pscustomobject]@{ Supported=$false; Reason='Online checks are not available in demo mode.' } } else { Test-DeviceWatchItemCheckable $item $script:dw.BoardMaker }
    $c.CheckItemOnline.IsEnabled = [bool]$checkable.Supported -and -not $script:dw.Busy
    $c.CheckItemOnline.ToolTip = $(if ($checkable.Supported) { 'Check only this device against its official sources (fresh data)' } else { [string]$checkable.Reason })
    $dl = [string](Get-DWValue $item 'DownloadUrl')
    $canDownload = $dl -and (Test-DeviceWatchDownloadUrl $dl) -and ([string](Get-DWValue $item 'DownloadSha256') -or [string](Get-DWValue $item 'DownloadSigner'))
    $c.DownloadItem.Visibility = $(if ($canDownload) { 'Visible' } else { 'Collapsed' })
    $c.DownloadItem.IsEnabled = -not $script:dw.Busy
    $size = [string](Get-DWValue $item 'DownloadSize'); $c.DownloadItem.Content = 'Download and verify' + $(if ($size) { ' (' + $size + ')' } else { '' })
}
$script:DWEvidenceText = @{
    Confirmed   = 'Confirmed update - the official source lists a newer release for this exact device.'
    Possible    = 'Possible update - a newer version exists, but compatibility is not confirmed.'
    Current     = 'Current - matches the newest release the source lists.'
    Unchecked   = 'Not checked online.'
    Unavailable = 'Could not be established - see Compatibility.'
}

$script:DWCategoryOrder = @('System firmware (BIOS/UEFI)','Storage firmware','Device firmware','Graphics','Processor','Motherboard and chipset','Storage','Network','Bluetooth','Audio','USB controllers and devices','Keyboards, mice and input','Monitors','Cameras and imaging','Printers','Power and battery','Security and sensors','Hardware utilities','Software components','Other devices')
# Compute labels once for each result, rather than at every search keystroke.
function Initialize-DWDisplay {
    foreach ($item in @($script:dw.Items)) { Set-DWItemDisplay $item }
}
function Get-DWGroupKey {
    param([string]$Category)
    if (-not $script:dw.GroupKeys.ContainsKey($Category)) { $k = New-Object DeviceWatch.UI.GroupKey; $k.Title = $Category; $k.IsExpanded = $true; $script:dw.GroupKeys[$Category] = $k }
    return $script:dw.GroupKeys[$Category]
}
function Set-DWItemDisplay {
    param($item)
    if ($true) {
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
        $item | Add-Member NoteProperty CategoryKey (Get-DWGroupKey $category) -Force
    }
}
function Test-DWInView {
    param($item, [string]$query)
    $isIgnored = $script:dw.Ignored.ContainsKey([string]$item.Id)
    $inCategory = switch ($script:dw.Category) {
        'ignored' { $isIgnored }
        'offers' { -not $isIgnored -and [string]$item.Status -eq 'Available' }
        'review' { -not $isIgnored -and [string]$item.Status -eq 'Review' }
        'all' { -not $isIgnored }
        default { -not $isIgnored -and $script:dw.Category -eq $item.Kind }
    }
    if (-not $inCategory) { return $false }
    if ($query -and $item.SearchText.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
    return $true
}
# Counters and navigation in one pass over the items (no per-counter pipelines).
function Update-DWCounters {
    $c = $script:dw.Controls
    $n = @{ all=0; driver=0; firmware=0; utility=0; ignored=0; offers=0; review=0 }
    foreach ($item in $script:dw.Items) {
        if ($script:dw.Ignored.ContainsKey([string]$item.Id)) { $n.ignored++; continue }
        $n.all++
        $k = [string]$item.Kind; if ($n.ContainsKey($k)) { $n[$k]++ }
        $st = [string]$item.Status; if ($st -eq 'Available') { $n.offers++ } elseif ($st -eq 'Review') { $n.review++ }
    }
    $c.OfferSummary.Text = [string]$n.offers + ' update offers'
    $c.ReviewSummary.Text = [string]$n.review + ' to review'
    $c.TotalSummary.Text = [string]$n.all + ' items'
    $navMap = @{NavAll='all';NavDrivers='driver';NavFirmware='firmware';NavUtilities='utility';NavIgnored='ignored'}
    foreach ($nav in $navMap.Keys) {
        $category = $navMap[$nav]
        $c[$nav].Content = $script:DWNavNames[$category] + '  ' + [string]$n[$category]
        $c[$nav].Background = if ($script:dw.Category -eq $category) { '#E7F0EA' } else { 'Transparent' }
        $c[$nav].Foreground = if ($script:dw.Category -eq $category) { '#346B50' } else { '#5D7063' }
    }
    $count = if ($null -ne $script:dw.Visible) { $script:dw.Visible.Count } else { 0 }
    $c.ResultCount.Text = [string]$count + ' items'
}
$script:DWNavNames = @{all='All devices';driver='Drivers';firmware='Firmware';utility='Utilities';ignored='Ignored';offers='Update offers';review='To review'}
function Get-DWScrollViewer {
    if ($null -ne $script:dw.Scroll) { return $script:dw.Scroll }
    $queue = New-Object 'System.Collections.Generic.Queue[System.Windows.DependencyObject]'; $queue.Enqueue($script:dw.Controls.DeviceList)
    while ($queue.Count -gt 0) {
        $node = $queue.Dequeue()
        if ($node -is [System.Windows.Controls.ScrollViewer]) { $script:dw.Scroll = $node; return $node }
        for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($node); $i++) { $queue.Enqueue([System.Windows.Media.VisualTreeHelper]::GetChild($node, $i)) }
    }
    return $null
}
# Ignore/restore: the row always leaves the current list, so update only that row and the counters.
function Set-DWIgnored {
    param($item)
    $c = $script:dw.Controls
    $id = [string]$item.Id
    if ($script:dw.Ignored.ContainsKey($id)) { $script:dw.Ignored.Remove($id) } else { $script:dw.Ignored[$id] = $true }
    Set-DWItemDisplay $item
    $position = $c.DeviceList.SelectedIndex
    if ($null -ne $script:dw.Visible) {
        $index = $script:dw.Visible.IndexOf($item)
        if ($index -ge 0) { $script:dw.Visible.RemoveAt($index) }
    }
    if ($c.DeviceList.Items.Count -gt 0) { $c.DeviceList.SelectedIndex = [Math]::Max(0, [Math]::Min($position, $c.DeviceList.Items.Count - 1)) }
    Update-DWCounters
    $c.WelcomePanel.Visibility = if ($script:dw.Visible.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    Update-DWDetails
}
# Replace one row after a per-device check, without rebuilding the list.
function Set-DWItemResult {
    param($old, $new)
    Set-DWItemDisplay $new
    $list = New-Object 'System.Collections.Generic.List[object]'
    foreach ($i in $script:dw.Items) { if ([object]::ReferenceEquals($i, $old)) { $list.Add($new) } else { $list.Add($i) } }
    $script:dw.Items = $list.ToArray()
    $c = $script:dw.Controls
    $wasSelected = [object]::ReferenceEquals($c.DeviceList.SelectedItem, $old)
    if ($null -ne $script:dw.Visible) {
        $index = $script:dw.Visible.IndexOf($old)
        if ($index -ge 0) {
            if (Test-DWInView $new $c.SearchBox.Text.Trim()) { $script:dw.Visible[$index] = $new } else { $script:dw.Visible.RemoveAt($index); $wasSelected = $false }
        }
    }
    if ($wasSelected) { $c.DeviceList.SelectedItem = $new }
    Update-DWCounters
    Update-DWDetails
}
function Update-DWView {
    $c = $script:dw.Controls
    $selectedId = ''
    if ($null -ne $c.DeviceList.SelectedItem) { $selectedId = [string]$c.DeviceList.SelectedItem.Id }
    $query = $c.SearchBox.Text.Trim()
    $viewKey = $script:dw.Category + '|' + $query
    $sameView = ($viewKey -eq $script:dw.LastViewKey)
    $scroll = if ($sameView) { Get-DWScrollViewer } else { $null }
    $offset = if ($null -ne $scroll) { $scroll.VerticalOffset } else { 0.0 }
    $visible = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in @($script:dw.Items)) { if (Test-DWInView $item $query) { $visible.Add($item) } }
    $sorted = New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
    foreach ($entry in @($visible | Sort-Object CategoryOrder, Category, Name)) { $sorted.Add($entry) }
    $script:dw.Visible = $sorted
    $view = [System.Windows.Data.ListCollectionView]::new($sorted)
    $view.GroupDescriptions.Add([System.Windows.Data.PropertyGroupDescription]::new('CategoryKey'))
    $c.DeviceList.ItemsSource = $view
    $script:dw.LastViewKey = $viewKey
    $selected = $null
    if ($selectedId) { foreach ($entry in $sorted) { if ([string]$entry.Id -eq $selectedId) { $selected = $entry; break } } }
    if ($null -ne $selected) { $c.DeviceList.SelectedItem = $selected }
    elseif ($sorted.Count -gt 0) { $c.DeviceList.SelectedIndex = 0 }
    if ($null -ne $scroll -and $offset -gt 0) {
        $restore = { $scroll.ScrollToVerticalOffset($offset) }.GetNewClosure()
        [void]$c.DeviceList.Dispatcher.BeginInvoke([Action]$restore, [System.Windows.Threading.DispatcherPriority]::Loaded)
    } elseif (-not $sameView -and $null -ne $selected) { $c.DeviceList.ScrollIntoView($selected) }
    Update-DWDetails
    Update-DWCounters
    if ($script:dw.HasScanned) { $c.PageHeading.Text = if ($script:dw.Category -eq 'all') { 'Your updates' } else { $script:DWNavNames[$script:dw.Category] } }
    $c.WelcomePanel.Visibility = if ($sorted.Count -eq 0) { 'Visible' } else { 'Collapsed' }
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
    $c.CheckItemOnline.IsEnabled = $false
    $c.DownloadItem.Visibility = 'Collapsed'
    $c.DetailEvidence.Text = '-'; $c.DetailChecked.Text = ''
}

function Set-DWResult {
    param($Result)
    $script:dw.Items = @($Result.Items)
    Initialize-DWDisplay
    $script:dw.Notices = @($Result.Notices)
    $script:dw.SystemModel = [string]$Result.SystemModel
    $script:dw.BoardMaker = [string](Get-DWValue $Result 'BoardMaker' '')
    $script:dw.BoardProduct = [string](Get-DWValue $Result 'BoardProduct' '')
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

# One background worker at a time: a full scan, a single-device check or a verified download.
function Set-DWBusyUi {
    param([bool]$Busy)
    $c = $script:dw.Controls
    $c.ScanAll.IsEnabled = -not $Busy
    $c.AddPortable.IsEnabled = -not $Busy
    $c.OnlineCheck.IsEnabled = -not $Busy
    $c.CancelScan.Visibility = if ($Busy) { 'Visible' } else { 'Collapsed' }
    $c.CancelScan.IsEnabled = $Busy
    $c.ScanProgress.Visibility = if ($Busy) { 'Visible' } else { 'Collapsed' }
    if (-not $Busy) { $c.ScanProgress.Value = 0 }
}
function Start-DWWorker {
    param([string]$Mode, [scriptblock]$Script, [object[]]$Arguments, [string]$StartText)
    $script:dw.Busy = $true
    $script:dw.Mode = $Mode
    $script:dw.Progress = [hashtable]::Synchronized(@{Phase=$StartText;Percent=0;CancelRequested=$false})
    Set-DWBusyUi $true
    $script:dw.Controls.StatusText.Text = $StartText
    $script:dw.Runspace = [RunspaceFactory]::CreateRunspace()
    $script:dw.Runspace.ApartmentState = 'MTA'
    $script:dw.Runspace.ThreadOptions = 'ReuseThread'
    $script:dw.Runspace.Open()
    $script:dw.Worker = [PowerShell]::Create()
    $script:dw.Worker.Runspace = $script:dw.Runspace
    [void]$script:dw.Worker.AddScript($Script.ToString())
    foreach ($a in $Arguments) { [void]$script:dw.Worker.AddArgument($a) }
    [void]$script:dw.Worker.AddArgument($script:dw.Progress)
    $script:dw.Async = $script:dw.Worker.BeginInvoke()
    $script:dw.Timer.Start()
    Update-DWDetails
}
function Start-DWScan {
    if ($script:dw.Busy) { return }
    if ($script:dw.Demo) { Set-DWResult (Get-DeviceWatchDemoResult); return }
    $c = $script:dw.Controls
    $workerScript = {
        param($ModulePath, $CheckOnline, $PortablePaths, $InProcess, $Progress)
        $ErrorActionPreference = 'Stop'
        Import-Module $ModulePath -Force
        Get-DeviceWatchScan -Online:$CheckOnline -ProgressState $Progress -PortablePaths $PortablePaths -InProcessWindowsUpdate:$InProcess
    }
    Start-DWWorker 'scan' $workerScript @((Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1'), [bool]$c.OnlineCheck.IsChecked, [string[]]$script:dw.PortablePaths, [bool]$script:dw.InProcess) 'Starting scan...'
}
function Start-DWItemCheck {
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($script:dw.Busy -or $null -eq $item) { return }
    $script:dw.WorkItem = $item
    $workerScript = {
        param($ModulePath, $Item, $BoardMaker, $BoardProduct, $Progress)
        $ErrorActionPreference = 'Stop'
        Import-Module $ModulePath -Force
        Invoke-DeviceWatchItemCheck -Item $Item -BoardMaker $BoardMaker -BoardProduct $BoardProduct -ProgressState $Progress -Refresh
    }
    Start-DWWorker 'item' $workerScript @((Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1'), $item, $script:dw.BoardMaker, $script:dw.BoardProduct) ('Checking ' + [string]$item.Name + ' online...')
}
function Start-DWDownload {
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($script:dw.Busy -or $null -eq $item) { return }
    $url = [string](Get-DWValue $item 'DownloadUrl'); if (-not (Test-DeviceWatchDownloadUrl $url)) { return }
    $signer = [string](Get-DWValue $item 'DownloadSigner'); $sha = [string](Get-DWValue $item 'DownloadSha256')
    $size = [string](Get-DWValue $item 'DownloadSize')
    $how = if ($signer) { 'DeviceWatch checks that the file is validly signed by ' + $signer + '.' } else { 'DeviceWatch checks the file against the SHA-256 checksum the manufacturer publishes.' }
    $answer = [Windows.MessageBox]::Show($script:dw.Window, ('Download ' + [IO.Path]::GetFileName(([uri]$url).AbsolutePath) + $(if ($size) { ' (' + $size + ')' } else { '' }) + ' from ' + ([uri]$url).Host + ' to Downloads\DeviceWatch?' + [Environment]::NewLine + [Environment]::NewLine + $how + ' Nothing is installed or run - you install it yourself afterwards.'), 'Download and verify', [Windows.MessageBoxButton]::OKCancel, [Windows.MessageBoxImage]::Question)
    if ($answer -ne [Windows.MessageBoxResult]::OK) { return }
    $script:dw.WorkItem = $item
    $workerScript = {
        param($ModulePath, $Url, $Sha, $Signer, $Progress)
        $ErrorActionPreference = 'Stop'
        Import-Module $ModulePath -Force
        try { Save-DeviceWatchDownload -Url $Url -ExpectedSha256 $Sha -ExpectedSigner $Signer -ProgressState $Progress }
        catch { [pscustomobject]@{ Path = $null; Error = $(if ([string]$_.Exception.Message -eq 'DeviceWatchCancelled') { 'Download cancelled.' } else { [string]$_.Exception.Message }) } }
    }
    Start-DWWorker 'download' $workerScript @((Join-Path $PSScriptRoot 'src\DeviceWatch.Providers.psm1'), $url, $sha, $signer) 'Starting download...'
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
    $mode = $script:dw.Mode
    try {
        $results = @($script:dw.Worker.EndInvoke($script:dw.Async))
        if ($mode -eq 'scan') {
            if ($results.Count -eq 0 -or -not $results[-1].PSObject.Properties['Items']) { throw 'No scan result.' }
            $script:dw.Busy = $false; $script:dw.Mode = ''
            Set-DWResult $results[-1]
        } elseif ($mode -eq 'item') {
            $r = $results[-1]
            $script:dw.Busy = $false; $script:dw.Mode = ''
            if ($r.Checked) { Set-DWItemResult $script:dw.WorkItem $r.Item }
            $c.StatusText.Text = if (@($r.Notices).Count) { (@($r.Notices) -join ' ') } else { 'Online check finished for ' + [string]$r.Item.Name + '.' }
        } else {
            $r = $results[-1]
            $script:dw.Busy = $false; $script:dw.Mode = ''
            if ($r.Path) {
                if ($null -ne $script:dw.WorkItem) { $script:dw.WorkItem | Add-Member -NotePropertyName DownloadedPath -NotePropertyValue $r.Path -Force }
                $c.StatusText.Text = 'Downloaded and verified: ' + $r.Path
                $open = [Windows.MessageBox]::Show($script:dw.Window, ('Saved to ' + $r.Path + [Environment]::NewLine + 'Verification: ' + $r.Verified + '.' + [Environment]::NewLine + [Environment]::NewLine + 'Show the file in its folder?'), 'Download complete', [Windows.MessageBoxButton]::YesNo, [Windows.MessageBoxImage]::Information)
                if ($open -eq [Windows.MessageBoxResult]::Yes) { Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $r.Path + '"') }
            } else { $c.StatusText.Text = 'Download not completed: ' + [string]$r.Error; Show-DWMessage ('The download was not completed. ' + [string]$r.Error) 'Download' }
        }
    } catch {
        if ($mode -eq 'scan') {
            $script:dw.Notices = @('The scan could not complete. A system inventory or update service may be unavailable. Try a local-only scan by clearing Check online.')
            $c.StatusText.Text = 'Scan incomplete. See scan notes. Previous results have been kept.'
        } else { $c.StatusText.Text = 'The ' + $(if ($mode -eq 'item') { 'online check' } else { 'download' }) + ' could not complete. Previous results have been kept.' }
    } finally {
        $script:dw.Worker.Dispose()
        $script:dw.Runspace.Dispose()
        $script:dw.Worker = $null; $script:dw.Runspace = $null; $script:dw.Async = $null
        $script:dw.Busy = $false; $script:dw.Mode = ''; $script:dw.WorkItem = $null
        Set-DWBusyUi $false
        Update-DWDetails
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
        $script:dw.Mode = ''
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
        $script:dw.Controls.StatusText.Text = 'Cancelling - waiting for the active step to stop...'
        $script:dw.Controls.CancelScan.IsEnabled = $false
    }
})
$controls.IgnoreItem.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($null -eq $item) { return }
    Set-DWIgnored $item
    if (-not $script:dw.Demo -and -not $script:dw.SmokeTest) {
        try { Write-DeviceWatchPreferences -IgnoredIds @($script:dw.Ignored.Keys) }
        catch { Show-DWMessage 'Ignore preferences could not be saved. They remain active for this session.' }
    }
})
$controls.CheckItemOnline.Add_Click({
    try { Start-DWItemCheck } catch { $script:dw.Busy = $false; $script:dw.Mode = ''; Set-DWBusyUi $false; Show-DWMessage 'The online check could not start. Close DeviceWatch and open it again.' }
})
$controls.DownloadItem.Add_Click({
    try { Start-DWDownload } catch { $script:dw.Busy = $false; $script:dw.Mode = ''; Set-DWBusyUi $false; Show-DWMessage 'The download could not start.' }
})
$controls.InstallItem.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($null -eq $item -or $script:dw.Busy) { return }
    if ([string]$script:dw.Controls.InstallItem.Tag -eq 'windowsupdate') { try { Start-Process -FilePath 'ms-settings:windowsupdate-optionalupdates' } catch { Show-DWMessage 'Windows Update settings could not be opened.' }; return }
    $path = [string](Get-DWValue $item 'DownloadedPath'); $signer = [string](Get-DWValue $item 'DownloadSigner')
    $ok = [Windows.MessageBox]::Show($script:dw.Window, ('Start the ' + $signer + ' installer?' + [Environment]::NewLine + [Environment]::NewLine + $path + [Environment]::NewLine + [Environment]::NewLine + 'DeviceWatch checks the signature again, then starts the manufacturer''s own installer. You complete the installation in that window; it may ask for administrator permission and a restart.'), 'Install', [Windows.MessageBoxButton]::OKCancel, [Windows.MessageBoxImage]::Question)
    if ($ok -ne [Windows.MessageBoxResult]::OK) { return }
    try { [void](Start-DeviceWatchInstaller -Path $path -ExpectedSigner $signer); $script:dw.Controls.StatusText.Text = 'Installer started. Scan again when it has finished.' }
    catch { Show-DWMessage ([string]$_.Exception.Message) 'Install' }
})
$controls.UninstallItem.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($null -eq $item -or $script:dw.Busy) { return }
    $entry = Get-DWValue $item 'UninstallEntry' $null; if ($null -eq $entry) { return }
    $ok = [Windows.MessageBox]::Show($script:dw.Window, ('Uninstall ' + $entry.Name + $(if ($entry.Version) { ' ' + $entry.Version } else { '' }) + $(if ($entry.Publisher) { ' (' + $entry.Publisher + ')' } else { '' }) + '?' + [Environment]::NewLine + [Environment]::NewLine + 'DeviceWatch starts this program''s own Windows uninstaller, the same one Settings > Apps uses. The device may stop working until a driver is installed again.'), 'Uninstall', [Windows.MessageBoxButton]::OKCancel, [Windows.MessageBoxImage]::Warning)
    if ($ok -ne [Windows.MessageBoxResult]::OK) { return }
    try { $r = Start-DeviceWatchUninstall -Key $entry.Key; $script:dw.Controls.StatusText.Text = 'Uninstaller for ' + $r.Name + ' started. Scan again when it has finished.'; $item.PSObject.Properties.Remove('UninstallEntry') }
    catch { Show-DWMessage ([string]$_.Exception.Message) 'Uninstall' }
})
$controls.SearchWeb.Add_Click({
    $item = $script:dw.Controls.DeviceList.SelectedItem
    if ($null -eq $item) { return }
    $maker = [string]$item.Provider; if ($maker -match '^(Microsoft|Microsoft Corporation|Microsoft Windows|Unknown|Storage manufacturer)$') { $maker = '' }
    $words = (@($maker, ([string]$item.Name -replace '\s*\(\d+ logical processors\)$', ''), $(if ($item.Kind -eq 'firmware') { 'firmware update' } else { 'latest driver download' })) | Where-Object { $_ }) -join ' '
    $url = 'https://www.google.com/search?q=' + ([Uri]::EscapeDataString(($words -replace '[^A-Za-z0-9 ._+-]', ' ').Trim()) -replace '%20', '+')
    if (Test-DeviceWatchActionTarget -Target $url) { try { Start-Process -FilePath $url } catch { Show-DWMessage 'The browser could not be opened.' } }
})
$controls.RefreshOnline.Add_MouseLeftButtonUp({
    if ($script:dw.Busy) { return }
    $n = Clear-DeviceWatchOnlineCache
    $script:dw.Controls.OnlineCheck.IsChecked = $true
    $script:dw.Controls.StatusText.Text = 'Saved online answers cleared (' + $n + '). Scanning with fresh data...'
    $script:dw.Controls.ScanAll.RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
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
        $notes = @('DeviceWatch reads local hardware and utility versions. Online scans use the configured Windows update service and supported publishers. It never installs anything on its own: downloads, Install and Uninstall happen only when you choose them and confirm. Each result shows its evidence: confirmed, possible, current, not checked or could not be established.')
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
    # Ignore updates only the row and counters; restore brings it back.
    $before = $controls.DeviceList.Items.Count; $target = $controls.DeviceList.SelectedItem
    Set-DWIgnored $target
    if ($controls.DeviceList.Items.Count -ne $before - 1 -or $controls.NavIgnored.Content -notmatch '1$' -or $controls.TotalSummary.Text -ne ([string]($before - 1) + ' items')) { throw 'UI smoke test: incremental ignore failed.' }
    $script:dw.Category = 'ignored'; Update-DWView
    if ($controls.DeviceList.Items.Count -ne 1) { throw 'UI smoke test: ignored filter failed.' }
    Set-DWIgnored $controls.DeviceList.SelectedItem
    if ($controls.DeviceList.Items.Count -ne 0 -or $controls.NavIgnored.Content -notmatch '0$') { throw 'UI smoke test: restore failed.' }
    $script:dw.Category = 'all'; Update-DWView
    # Collapsed groups stay collapsed across a rebuild.
    $firstGroup = @($controls.DeviceList.Items.Groups)[0].Name; $firstGroup.IsExpanded = $false; Update-DWView
    if (@($controls.DeviceList.Items.Groups)[0].Name.IsExpanded) { throw 'UI smoke test: collapsed group was not kept.' }
    $firstGroup.IsExpanded = $true
    if (-not $controls.DetailEvidence.Text -or $controls.DetailEvidence.Text -eq '-') { throw 'UI smoke test: evidence not shown.' }
    if ($controls.CheckItemOnline.IsEnabled) { throw 'UI smoke test: per-device check must be off in demo mode.' }
    if ($controls.UninstallItem.Visibility -ne 'Collapsed' -or ($controls.InstallItem.Visibility -eq 'Visible' -and [string]$controls.InstallItem.Tag -eq 'installer')) { throw 'UI smoke test: install/uninstall must not offer real actions in demo mode.' }
    Show-DWSpecs
    if ($controls.DetailName.Text -ne 'Example PC' -or $controls.DetailNotes.Text -notmatch 'Processor') { throw 'UI smoke test: PC specifications view failed.' }
    $window.Close()
    Write-Output 'PASS: native UI loaded; category filter, search, detail selection, summary filters, groups (kept collapsed), incremental ignore/restore, evidence and specs work.'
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
