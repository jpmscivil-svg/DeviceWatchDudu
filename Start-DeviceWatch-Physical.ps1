#requires -Version 5.1
[CmdletBinding()]
param([switch]$Demo,[switch]$SmokeTest,[switch]$InProcessWindowsUpdate,[string]$BenchmarkRows='',[string]$BenchmarkOut='')
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {throw 'Use Windows PowerShell -STA.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
if (-not ('DeviceWatch.PhysicalGroup' -as [type])) {Add-Type -TypeDefinition 'namespace DeviceWatch { public sealed class PhysicalGroup : System.ComponentModel.INotifyPropertyChanged { private bool e; public string Title {get;set;} public bool IsExpanded {get{return e;} set{if (e!=value) {e=value; var h=PropertyChanged; if (h!=null) {h(this,new System.ComponentModel.PropertyChangedEventArgs("IsExpanded"));}}}} public event System.ComponentModel.PropertyChangedEventHandler PropertyChanged; public override string ToString(){return Title;} } }'}
# 0.10: dark window title bar (Windows 10 20H1+ / 11); ignored where Windows does not support it.
if (-not ('DeviceWatch.TitleBar' -as [type])) {Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;namespace DeviceWatch { public static class TitleBar { [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h,int a,ref int v,int s); public static void SetDark(IntPtr h,bool dark){int v=dark?1:0;try{if(DwmSetWindowAttribute(h,20,ref v,4)!=0){DwmSetWindowAttribute(h,19,ref v,4);}}catch{}} } }'}
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.PhysicalApp.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Providers.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Makers.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.SourceRegistry.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.SourceMemory.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Knowledge.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Evidence.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Version.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Settings.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.ActivityLog.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Software.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Labels.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Running.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Explain.psm1')   # 0.10: side panels of Software and What's running
$script:synthetic=($Demo -or $SmokeTest)
$script:version=Get-DeviceWatchVersion -AppRoot $PSScriptRoot
# 0.10: the theme (brushes and control styles) is one resource file, placed into each window before it is loaded.
$themeXaml=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui\Theme.xaml'))
$script:themeInner=[regex]::Match($themeXaml,'(?s)<ResourceDictionary[^>]*>(.*)</ResourceDictionary>').Groups[1].Value
function LoadWindow([string]$file) {[xml]$x=([IO.File]::ReadAllText((Join-Path $PSScriptRoot ('ui\'+$file)))).Replace('<!--THEME-->',$script:themeInner);$r=New-Object Xml.XmlNodeReader $x;try {return [Windows.Markup.XamlReader]::Load($r)} finally {$r.Close()}}
$window=LoadWindow 'PhysicalWindow.xaml'
$c=@{};foreach ($name in 'Headline','Summary','Online','Scan','Cancel','Specs','AddDevice','Search','Internal','ByType','Ignored','Devices','DetailName','DetailResult','Check','Ignore','EditManual','RemoveManual','Evidence','Open','Download','Remember','Forget','Progress','Status','AppVersion','ThemeSystem','ThemeLight','ThemeDark','TabDevices','TabSoftware','TabDiagnostics','DevicesPage','SoftwarePage','DiagnosticsPage','FilterAll','FilterUpdates','FilterUnverified','FilterUpToDate','HideCurrent','SoftwareRefresh','SoftwareCheck','SoftwareSearch','SoftwareOnlyUpdates','SoftwareOnlyRunning','SoftwareSummary','SoftwareList','VirtualExpander','VirtualHeader','VirtualList','CopyDiagnostics','OpenLogs','RefreshLog','DetailedLog','LogInfo','LogView','LabelDevice','TabRunning','RunningPage','RunningRefresh','RunningCopy','RunningSave','DevicesCollapseAll','DevicesExpandAll','SoftwareCollapseAll','SoftwareExpandAll','RunningCollapseAll','RunningExpandAll','SoftwareDetailName','SoftwareDetail','SoftwareLookup','SoftwareFindLinks','SoftwareReleaseNotes','SoftwareHomepage','RunningDetailName','RunningDetail','RunningLookup','RunningTaskScheduler','RunningStartupFolder','RunningByMaker','RunningByType','RunningShowOff','GlobalSearch','GlobalSearchHint','DeviceLookup','ExportAll','RunningSearch','RunningOnlyFlagged','RunningShowWindows','RunningSummary','RunningList','RunningOpenFolder','RunningTaskManager','RunningStartupApps','RunningServices','RunningDefender','SoftwareGroupBtn') {$c[$name]=$window.FindName($name);if (-not $c[$name]) {throw ('Missing control: '+$name)}}
$window.Title='Watch Dudu '+$script:version.Title;$c.AppVersion.Text=$script:version.Display
$script:state=@{Rows=@();Makers=@{};Cards=@();Visible=$null;Groups=@{};TypeGroups=@{};Ignored=@{};Result=$null;Busy=$false;Async=$null;Worker=$null;Runspace=$null;Progress=$null;Mode='';Target=$null;Closing=$false;Software=$null;Running=$null;SoftwareGroups=@{};RunningGroups=@{};Loading=$true;Dark=$false}
$script:prefPath=Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\physical-preferences.json'
if (-not $script:synthetic) {foreach ($id in @((Read-DeviceWatchPreferences -Path $script:prefPath).IgnoredIds)) {$script:state.Ignored[$id]=$true}}
# 0.10 settings (theme, filters, logging, devices added by hand). Demo and smoke runs never read or write them.
$script:settings=if ($script:synthetic) {[pscustomobject]@{Theme='System';StatusFilter='All';HideUpToDate=$false;RunningGroupBy='Maker';DetailedLog=$false;ManualDevices=@();Labels=@();SoftwareGroups=@{}}} else {Get-DeviceWatchSettings}
function SaveSettings {if ($script:synthetic -or $script:state.Loading) {return};try {Save-DeviceWatchSettings -Settings $script:settings}catch{Write-DWActivity -Area 'settings' -Level 'Warn' -Message 'Settings could not be saved.' -ErrorRecord $_;$c.Status.Text='Your settings are kept for this session only; they could not be saved.'}}
if (-not $script:synthetic -and -not $BenchmarkRows) {try {[void](Start-DWActivityLog -Detailed:([bool]$script:settings.DetailedLog) -Version $script:version.Display)}catch{}}
# ---------------- 0.10 theme ----------------
$script:palettes=@{
 Light=@{BgBrush='#F4F7F5';CardBrush='#FFFFFF';BorderBrush='#DDE5DF';DividerBrush='#E2E8E3';TextBrush='#24332A';SubTextBrush='#65766C';AccentBrush='#346B50';AccentHoverBrush='#2A5A42';AccentTextBrush='#FFFFFF';GoodBrush='#346B50';WarnBrush='#8A6427';MutedBrush='#65766C';HoverBrush='#EEF3EF';SelectedBrush='#DCEBE1';InputBrush='#FFFFFF';ButtonBrush='#FFFFFF';ButtonBorderBrush='#CBD8CF';ThumbBrush='#C5D0C8'}
 Dark=@{BgBrush='#151A17';CardBrush='#1E2521';BorderBrush='#323E37';DividerBrush='#2A332E';TextBrush='#E4ECE7';SubTextBrush='#9EAFA5';AccentBrush='#3F8A63';AccentHoverBrush='#4C9B72';AccentTextBrush='#FFFFFF';GoodBrush='#79C69A';WarnBrush='#E0B266';MutedBrush='#9EAFA5';HoverBrush='#28312C';SelectedBrush='#2D4537';InputBrush='#151A17';ButtonBrush='#252E29';ButtonBorderBrush='#3A4840';ThumbBrush='#46544C'}
}
function Test-WindowsDark {try {return ([int](Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).AppsUseLightTheme -eq 0)}catch{return $false}}
function ApplyPalette($resources,[bool]$dark) {
 # Brushes loaded from XAML are frozen; the first time, each is replaced by a changeable copy (controls follow through
 # DynamicResource). After that the same brush objects are recoloured, so cards holding a brush update at once.
 $p=$script:palettes[$(if ($dark) {'Dark'} else {'Light'})]
 foreach ($k in $p.Keys) {$b=$resources[$k];$col=[Windows.Media.Color][Windows.Media.ColorConverter]::ConvertFromString($p[$k]);if ($b -is [Windows.Media.SolidColorBrush] -and -not $b.IsFrozen) {$b.Color=$col} else {$resources[$k]=[Windows.Media.SolidColorBrush]::new($col)}}   # ::new, not New-Object: a raw brush, never PowerShell's wrapper
}
function SetTitleBar($w) {try {$h=(New-Object Windows.Interop.WindowInteropHelper $w).Handle;if ($h -ne [IntPtr]::Zero) {[DeviceWatch.TitleBar]::SetDark($h,$script:state.Dark)}}catch{}}
function ApplyTheme {
 $mode=[string]$script:settings.Theme;$dark=if ($mode -eq 'Dark') {$true} elseif ($mode -eq 'Light') {$false} else {Test-WindowsDark}
 $script:state.Dark=$dark;ApplyPalette $window.Resources $dark;SetTitleBar $window
 Write-DWActivity -Area 'ui' -Level 'Detail' -Message ('Theme '+$mode+' ('+$(if ($dark) {'dark'} else {'light'})+')')
}
# The raw brush, not PowerShell's wrapper around it: WPF bindings cannot use a wrapped brush.
function Brush([string]$key) {return $window.Resources[$key].psobject.BaseObject}
# ---------------- cards ----------------
function Value($o,[string]$n,$default='') {if ($null -ne $o) {$p=$o.PSObject.Properties[$n];if ($p -and $null -ne $p.Value) {return $p.Value}};return $default}
function PreferenceId($card) {# Container/component namespace is included in stable digest; no raw identifier is persisted.
 $sha=[Security.Cryptography.SHA256]::Create();try {return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes([string]$card.Id)))).Replace('-','').ToLowerInvariant()}finally {$sha.Dispose()}
}
function IsIgnored($card) {return $script:state.Ignored.ContainsKey([string]$card.PreferenceKey)}
function StatusFilter {if ($c.FilterUpdates.IsChecked) {'Updates'} elseif ($c.FilterUnverified.IsChecked) {'Unverified'} elseif ($c.FilterUpToDate.IsChecked) {'UpToDate'} else {'All'}}
function ViewFilter {@{Ignored=[bool]$c.Ignored.IsChecked;Internal=[bool]$c.Internal.IsChecked;Status=(StatusFilter);Hide=[bool]$c.HideCurrent.IsChecked;Query=$c.Search.Text.Trim()}}
function IsVisible($card,$flt=$null) {
 # 0.10: the filter settings are read once per rebuild (passed in), not once per card.
 if ($null -eq $flt) {$flt=ViewFilter}
 if ((IsIgnored $card) -ne $flt.Ignored) {return $false}
 # 0.10 (owner feedback): a search looks everywhere, including Windows' own parts and virtual drivers.
 if ($card.Internal -and -not $flt.Internal -and $card.Result -ne 'UpdateAvailable' -and -not $flt.Query) {return $false}
 # 0.10: virtual drivers live in the Software tab; a confirmed update for one still shows here.
 $cat=$card.PSObject.Properties['Category'];if ($cat -and $cat.Value -eq 'Virtual' -and $card.Result -ne 'UpdateAvailable' -and -not $flt.Query) {return $false}
 $f=$flt.Status
 if ($f -ne 'All') {
  if ($f -eq 'Updates' -and $card.Result -ne 'UpdateAvailable') {return $false}
  $boardLatest=($card.GroupLabel -eq 'Latest from your board maker')
  if ($f -eq 'UpToDate' -and $card.Result -ne 'UpToDate' -and -not $boardLatest) {return $false}
  if ($f -eq 'Unverified' -and ($card.Result -ne 'CantCheck' -or $card.ConnectionState -eq 'Disconnected' -or -not $card.Counted -or $boardLatest)) {return $false}
 }
 if ($flt.Hide -and $f -ne 'UpToDate' -and $card.Result -eq 'UpToDate') {return $false}
 $q=$flt.Query;return (-not $q -or $card.SearchText.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0)
}
function SetNote($o,[string]$n,$v) {$p=$o.PSObject.Properties[$n];if ($p) {$p.Value=$v} else {$o.PSObject.Properties.Add([Management.Automation.PSNoteProperty]::new($n,$v))}}
function Decorate($card) {
 SetNote $card 'PreferenceKey' (PreferenceId $card)
 $g=$card.GroupLabel;if (-not $script:state.Groups.ContainsKey($g)) {$key=New-Object DeviceWatch.PhysicalGroup;$key.Title=$g;$key.IsExpanded=($g -eq 'Updates available');$script:state.Groups[$g]=$key}
 SetNote $card 'GroupKey' $script:state.Groups[$g]
 $t=[string](Value $card 'TypeLabel' 'Other devices');if (-not $script:state.TypeGroups.ContainsKey($t)) {$tk=New-Object DeviceWatch.PhysicalGroup;$tk.Title=$t;$tk.IsExpanded=$true;$script:state.TypeGroups[$t]=$tk}
 SetNote $card 'TypeKey' $script:state.TypeGroups[$t]
 # 0.10: theme brushes (recoloured in place when the theme changes) instead of fixed colours.
 $rb=if ($card.Result -eq 'UpdateAvailable') {Brush 'GoodBrush'} elseif ($card.Result -eq 'UpToDate') {Brush 'MutedBrush'} else {Brush 'WarnBrush'}
 SetNote $card 'ResultColor' ([Windows.Media.Brush]$rb)
 SetNote $card 'UpdateVisibility' $(if ($card.Result -eq 'UpdateAvailable') {'Visible'} else {'Collapsed'})
 $s=[string]$card.Reason;if ($s.Length -gt 180) {$s=$s.Substring(0,177)+'...'};SetNote $card 'ShortReason' $s
}
function UpdateCounters {
 $active=0;$updates=0;$current=0;$possible=0;$unknown=0;$unsupported=0;$offline=0;$board=0
 $ign=$script:state.Ignored
 foreach ($card in $script:state.Cards) {if ($ign.ContainsKey([string]$card.PreferenceKey)) {continue};if ($card.ConnectionState -eq 'Disconnected') {$offline++;continue};if ($card.Counted) {$active++;if ($card.Result -eq 'UpToDate') {$current++} elseif ($card.Result -eq 'Unsupported') {$unsupported++} elseif ($card.Result -ne 'UpdateAvailable') {if ($card.GroupLabel -eq 'Possible updates') {$possible++} elseif ($card.GroupLabel -eq 'Latest from your board maker') {$board++} else {$unknown++}}};if ($card.Result -eq 'UpdateAvailable') {$updates++}}
 $c.Headline.Text=if ($null -eq $script:state.Result) {'Check your PC for updates'} else {"$updates updates available"}
 $parts=@("$active physical devices","$current up to date");if ($board) {$parts+="$board latest from your board maker"};$parts+=@("$possible possible updates","$unknown unable to verify");if ($unsupported) {$parts+="$unsupported not supported"};$parts+="$offline disconnected"
 # 0.7.1: while a search is active the list is filtered, so say how many of the devices are shown.
 if ($c.Search.Text.Trim() -and $null -ne $script:state.Visible) {$parts=@('Showing '+$script:state.Visible.Count+' of '+@($script:state.Cards | Where-Object { -not $ign.ContainsKey([string]$_.PreferenceKey) }).Count+' devices matching "'+$c.Search.Text.Trim()+'"')+$parts}
 $c.Summary.Text=($parts -join ' · ')
}
function SetBusy([bool]$busy) {$script:state.Busy=$busy;$c.Scan.IsEnabled=-not $busy;$c.Cancel.IsEnabled=$busy;$c.Online.IsEnabled=-not $busy;$c.SoftwareCheck.IsEnabled=-not $busy;$c.SoftwareRefresh.IsEnabled=-not $busy;$c.AddDevice.IsEnabled=-not $busy;$c.RunningRefresh.IsEnabled=-not $busy;$c.LabelDevice.IsEnabled=(-not $busy -and $null -ne $c.Devices.SelectedItem -and -not (ManualId $c.Devices.SelectedItem));$c.Progress.Visibility=if ($busy) {'Visible'} else {'Collapsed'};$c.Check.IsEnabled=(-not $busy -and $null -ne $c.Devices.SelectedItem -and -not $script:synthetic);$c.Ignore.IsEnabled=(-not $busy -and $null -ne $c.Devices.SelectedItem)}
function AllowedLink([string]$url) {return ((Test-DeviceWatchMakerLink $url) -or (Test-DeviceWatchActionTarget $url) -or $url -ceq 'ms-settings:bluetooth')}
function AllowedEvidence($e) {if ($null -eq $e) {return $false};$u=[string]$e.Url;if (AllowedLink $u) {return $true};if ([string](Value $e 'Source' '') -eq 'Your label' -and $u -match '^https://[A-Za-z0-9.\-]+(/|$)') {return $true};$m=[string](Value $e 'OfficialMaker' '');if ($m -and (Test-DWOfficialSource $m $u)) {return $true};$d=@(Value $e 'OfficialDomains' @());return ($d.Count -gt 0 -and (Test-DWKnowledgeOfficialUrl ([pscustomobject]@{Domains=$d}) $u))}
function MakeEvidence($f) {
 $r=$f.Row;$src=[string](Value $r 'SourceName');$installed=[string](Value $r 'InstalledVersion');$published=[string](Value $r 'AvailableVersion')
 if ($installed -match '^10\.0\.\d+' -and [string](Value $r 'Provider') -match '^Microsoft') {$installed='Windows built-in driver (not firmware)'}
 if ([string](Value $r 'ManualDeviceId' '')) {$installed=$installed+' (entered by you)'}
 $checked=[string](Value $r 'CheckedAt');if ($checked) {$checked='Evidence time (source-specific; may be local or previous scan): '+$checked}
 [pscustomobject]@{Title=([string](Value $r 'Name' 'Component')+' · '+$f.Scope+' · '+$f.Evidence);Version=('Installed: '+$installed+' | Listed: '+$published);Reason=($f.Reason+' '+[string](Value $r 'ReleaseNotes'));Checked=$checked;Url=[string](Value $r 'ActionTarget');DownloadUrl=[string](Value $r 'DownloadUrl');Sha=[string](Value $r 'DownloadSha256');Signer=[string](Value $r 'DownloadSigner');OfficialMaker=[string](Value $r 'OfficialMaker' '');OfficialDomains=@(Value $r 'OfficialDomains' @());Record=(Value $r 'SourceRecord' $null);Result=$f.Result;Source=$src}
}
# 0.7.1: the selected evidence line may be a component with no source of its own (a Windows built-in driver); the
# button then opens the device's own official source (first allowed one in the card's evidence), if it has one.
function SourceEvidence {$e=$c.Evidence.SelectedItem;if (AllowedEvidence $e) {return $e};foreach ($x in @($c.Evidence.Items)) {if (AllowedEvidence $x) {return $x}};return $null}
function RefreshEvidenceButtons {
 $e=$c.Evidence.SelectedItem;$src=SourceEvidence;$c.Open.IsEnabled=($null -ne $src);$c.Open.ToolTip=if ($null -ne $src) {[string]$src.Url} else {'No official source is known for this device.'}
 $c.Open.Content=if ($null -ne $src -and [string]$src.Url -ceq 'ms-settings:bluetooth') {'Open Bluetooth settings'} else {'Open official source'}
 $vis=if ($null -ne $e -and $null -ne (Value $e 'Record' $null) -and -not $script:synthetic) {'Visible'} else {'Collapsed'};$c.Remember.Visibility=$vis;$c.Forget.Visibility=$vis
 # Download remains unavailable in the candidate pending the actual Windows end-to-end gate.
 $c.Download.Visibility='Collapsed'
}
function ManualId($card) {if ($null -eq $card) {return ''};$ids=@(@($card.Components) | ForEach-Object {[string](Value $_ 'ManualDeviceId' '')} | Where-Object {$_} | Select-Object -Unique);if ($ids.Count -eq 1 -and @($card.Components).Count -eq 1) {return $ids[0]};return ''}
function BoardPageEvidence {
 # 0.10: for motherboard audio, the board maker's driver page found by the scan (if any) is the place to look.
 foreach ($m in @($script:state.Makers.Values)) {if ($null -ne $m -and [string](Value $m 'Product' '') -eq 'ASUS board' -and [string](Value $m 'SourceUrl' '')) {return [pscustomobject]@{Title='Motherboard maker''s driver page';Version='';Reason='Your board maker supplies this sound driver. Open their driver page and compare the "Audio" driver with the installed version.';Checked='';Url=[string]$m.SourceUrl;DownloadUrl='';Sha='';Signer='';OfficialMaker='';OfficialDomains=@();Record=$null;Result='CantCheck';Source='Board maker'}}}
 return $null
}
function Detail {
 $card=$c.Devices.SelectedItem
 $c.DeviceLookup.IsEnabled=($null -ne $card)
 if ($null -eq $card) {$c.DetailName.Text='Select a device';$c.DetailResult.Text='';$c.Evidence.ItemsSource=$null;$c.Check.IsEnabled=$false;$c.Ignore.IsEnabled=$false;$c.EditManual.Visibility='Collapsed';$c.RemoveManual.Visibility='Collapsed';$c.LabelDevice.IsEnabled=$false;RefreshEvidenceButtons;return}
 $c.DetailName.Text=$card.Name;$c.DetailResult.Text=$card.ResultLabel+' — '+$card.Reason
 $findings=@($card.Findings | Sort-Object @{Expression={if ($_.Result -eq 'UpdateAvailable') {0} elseif ($_.ComponentId -like 'maker:*') {1} else {2}}})
 $evidence=@($findings | ForEach-Object {MakeEvidence $_});if ($card.ConnectionState -eq 'Disconnected') {$evidence=@([pscustomobject]@{Title='Bluetooth pairing';Version='Not connected';Reason='If you no longer have this device, remove it in Windows Bluetooth settings (Bluetooth & devices > Devices > the device > Remove device). Its hands-free and audio entries go with it. Watch Dudu only reads and never removes anything itself.';Checked='';Url='ms-settings:bluetooth';DownloadUrl='';Sha='';Signer='';Result='CantCheck';Source='Windows'})+$evidence}
 if ([string](Value $card 'Category' '') -eq 'OnboardAudio' -and $card.Result -eq 'CantCheck') {$bp=BoardPageEvidence;if ($bp) {$evidence=@($bp)+$evidence}}
 # 0.10: the owner's label, what was confirmed, and the page given (opened only on request).
 $ul=Value $card 'UserLabel' $null
 if ($null -ne $ul) {$evidence=@([pscustomobject]@{Title=('Your label: '+$ul.Maker+' '+$ul.Model);Version=('Windows calls it "'+[string](Value $card 'OriginalName' '')+'"');Reason=([string](Value $ul 'Evidence' '')+$(if ([string]$ul.Url) {' Page: '+[string]$ul.Url+$(if ([bool](Value $ul 'UrlOfficial' $false)) {' (on the maker''s official site).'} else {' (your link; not checked as official).'})} else {''}));Checked=('Added '+[string](Value $ul 'Date' ''));Url=[string]$ul.Url;DownloadUrl='';Sha='';Signer='';OfficialMaker='';OfficialDomains=@();Record=$null;Result='CantCheck';Source='Your label'})+$evidence}
 $c.Evidence.ItemsSource=$evidence
 if ($c.Evidence.Items.Count) {$c.Evidence.SelectedIndex=0}
 $c.Check.IsEnabled=(-not $script:state.Busy -and -not $script:synthetic -and $card.ConnectionState -ne 'Disconnected');$c.Ignore.IsEnabled=-not $script:state.Busy;$c.Ignore.Content=if (IsIgnored $card) {'Restore'} else {'Ignore'}
 $manual=if (ManualId $card) {'Visible'} else {'Collapsed'};$c.EditManual.Visibility=$manual;$c.RemoveManual.Visibility=$manual
 $c.LabelDevice.Visibility=if ($manual -eq 'Visible') {'Collapsed'} else {'Visible'};$c.LabelDevice.IsEnabled=-not $script:state.Busy;$c.LabelDevice.Content=if ($null -ne (Value $card 'UserLabel' $null)) {'Change label...'} else {'This is...'}
 RefreshEvidenceButtons
}
function FindScroll { $q=New-Object 'System.Collections.Generic.Queue[System.Windows.DependencyObject]';$q.Enqueue($c.Devices);while ($q.Count) {$node=$q.Dequeue();if ($node -is [System.Windows.Controls.ScrollViewer]) {return $node};for ($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($node);$i++) {$q.Enqueue([Windows.Media.VisualTreeHelper]::GetChild($node,$i))}};return $null }
function RebuildView {
 $id=[string](Value $c.Devices.SelectedItem 'Id');$scroll=FindScroll;$offset=if ($scroll) {$scroll.VerticalOffset}else{0}
 $visible=New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
 # Workstream A: group by result (default) or by device type; within a type, results keep their order.
 $byType=[bool]$c.ByType.IsChecked
 $sorted=if ($byType) {@($script:state.Cards | Sort-Object TypeLabel,GroupOrder,Name)} else {@($script:state.Cards | Sort-Object GroupOrder,Name)}
 $flt=ViewFilter;foreach ($card in $sorted) {if (IsVisible $card $flt) {$visible.Add($card)}}
 $script:state.Visible=$visible;$view=[Windows.Data.ListCollectionView]::new($visible);$view.GroupDescriptions.Add([Windows.Data.PropertyGroupDescription]::new($(if ($byType) {'TypeKey'} else {'GroupKey'})));$c.Devices.ItemsSource=$view
 $match=@($visible | Where-Object Id -eq $id | Select-Object -First 1);if ($match.Count) {$c.Devices.SelectedItem=$match[0]} elseif ($visible.Count) {$c.Devices.SelectedIndex=0}
 if ($scroll -and $offset -gt 0) {$restore={$scroll.ScrollToVerticalOffset($offset)}.GetNewClosure();[void]$c.Devices.Dispatcher.BeginInvoke([Action]$restore,[Windows.Threading.DispatcherPriority]::Loaded)}
 UpdateCounters;Detail
 if (Get-Command TabLabels -ErrorAction SilentlyContinue) {TabLabels}
}
function SetResult($r) {
 $script:state.Result=$r;$script:state.Rows=@($r.Items);$script:state.Makers=Value $r 'MakerFindings' @{};$script:state.Cards=@(Get-DeviceWatchPhysicalCards -Rows $script:state.Rows -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance);foreach ($card in $script:state.Cards) {Decorate $card};RebuildView;RebuildVirtual
}
function RebuildCardsFromRows {
 # After a device added by hand changes: rebuild every card from the current rows (no rescan).
 if ($null -eq $script:state.Result) {$script:state.Result=[pscustomobject]@{Items=@();MakerFindings=@{};Specs=@();BoardMaker='';BoardProduct=''}}
 $script:state.Cards=@(Get-DeviceWatchPhysicalCards -Rows $script:state.Rows -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance);foreach ($card in $script:state.Cards) {Decorate $card};RebuildView;RebuildVirtual
}
function OpenEvidence { $e=SourceEvidence;if ($null -ne $e -and (AllowedEvidence $e)) {Write-DWActivity -Area 'ui' -Message ('Opened '+$(if ([string]$e.Url -like 'http*') {([Uri][string]$e.Url).Host} else {[string]$e.Url}));Start-Process -FilePath ([string]$e.Url)} }
function RememberEvidence([switch]$Forget) { $e=$c.Evidence.SelectedItem;$p=Value $e 'Record' $null;if ($null -eq $p) {return}
 # Optional correction only: pages are remembered automatically once verified.
 try {Confirm-DeviceWatchSource -Record $p -Forget:$Forget;$e.Record=$null;$c.Status.Text=$(if ($Forget) {'Forgot this page. Watch Dudu will look for the right one on the next check.'} else {'Marked as the right official page for this device.'})} catch {$c.Status.Text='The remembered page could not be changed.';Write-DWActivity -Area 'ui' -Level 'Warn' -Message 'Remembered page could not be changed.' -ErrorRecord $_};RefreshEvidenceButtons }
function StartWorker([string]$mode,[scriptblock]$work,[object[]]$argsList) {
 if ($script:state.Busy) {return};$script:state.Progress=[hashtable]::Synchronized(@{CancelRequested=$false;Phase='Starting...';Percent=0});$script:state.Mode=$mode;SetBusy $true
 $script:state.WorkerClock=[Diagnostics.Stopwatch]::StartNew();Write-DWActivity -Area 'ui' -Message ('Started: '+$mode)
 try {$rs=[RunspaceFactory]::CreateRunspace();$script:state.Runspace=$rs;$rs.ApartmentState='MTA';$rs.Open();$ps=[PowerShell]::Create();$script:state.Worker=$ps;$ps.Runspace=$rs;[void]$ps.AddScript($work.ToString());foreach ($a in $argsList) {[void]$ps.AddArgument($a)};[void]$ps.AddArgument($script:state.Progress);$script:state.Async=$ps.BeginInvoke();$timer.Start()}
 catch {Write-DWActivity -Area 'ui' -Level 'Error' -Message ('Could not start: '+$mode) -ErrorRecord $_;if ($script:state.Worker) {$script:state.Worker.Dispose()};if ($script:state.Runspace) {$script:state.Runspace.Dispose()};$script:state.Worker=$null;$script:state.Runspace=$null;$script:state.Async=$null;SetBusy $false;$c.Status.Text='Could not start the check.'}
}
$modulePath=Join-Path $PSScriptRoot 'src\DeviceWatch.PhysicalApp.psm1'
$softwarePath=Join-Path $PSScriptRoot 'src\DeviceWatch.Software.psm1'
$timer=New-Object Windows.Threading.DispatcherTimer;$timer.Interval=[TimeSpan]::FromMilliseconds(200)
$timer.Add_Tick({if (-not $script:state.Busy) {return};$c.Status.Text=[string]$script:state.Progress.Phase;$c.Progress.Value=[Math]::Max(0,[Math]::Min(100,[double]$script:state.Progress.Percent));if (-not $script:state.Async.IsCompleted) {return};$timer.Stop()
 $mode=$script:state.Mode
 try {$res=@($script:state.Worker.EndInvoke($script:state.Async))
  foreach ($er in @($script:state.Worker.Streams.Error)) {Write-DWActivity -Area $mode -Level 'Warn' -Message 'Non-fatal error in the background task.' -ErrorRecord $er}
  if (-not $res.Count) {throw 'No result'};$r=$res[-1]
  if ($mode -eq 'scan') {if (-not $r.Cancelled -or $null -eq $script:state.Result) {SetResult $r};$c.Status.Text=if ($r.Cancelled) {'Scan cancelled; results may be incomplete.'} else {'Scan complete. Open a device to see the sources checked.'}
   Write-DWActivity -Area 'scan' -Message ('Scan '+$(if ($r.Cancelled) {'cancelled'} else {'finished'})+' in '+[int]$script:state.WorkerClock.Elapsed.TotalSeconds+' s: '+$c.Summary.Text)
   foreach ($n in @(Value $r 'Notices' @())) {Write-DWActivity -Area 'scan' -Level 'Detail' -Message ('Notice: '+[string]$n)}
   # 0.10 (owner feedback): a scan with "Check online" also asks Windows Package Manager for program updates.
   if (-not $r.Cancelled -and $c.Online.IsChecked -and -not $script:synthetic) {$script:state.ChainSoftware=$true}}
  elseif ($mode -eq 'software') {$script:state.Software=$r;RebuildSoftware;TabLabels;$c.Status.Text=if ($r.WingetMessage) {[string]$r.WingetMessage} else {'Program list updated.'}}
  elseif ($mode -eq 'running') {$script:state.Running=$r;RebuildRunning;TabLabels;$c.Status.Text='What''s running: list updated.'}
  elseif ($mode -eq 'links') {if ([string]$r.Status -eq 'Ok' -and $null -ne $r.Links) {$script:wingetLinks[[string]$r.Id]=$r.Links;$c.Status.Text=$(if ([string]$r.Links.ReleaseNotes -or [string]$r.Links.Homepage) {'Links found in the program''s Windows Package Manager entry.'} else {'The program''s Windows Package Manager entry lists no links.'})} else {$c.Status.Text='Windows Package Manager did not answer ('+[string]$r.Status+').'};ShowSoftwareDetail}
  elseif ($r.Checked) {$old=$script:state.Target;$ids=@($old.Components | ForEach-Object {$_.Id});$script:state.Rows=@($script:state.Rows | Where-Object {$_.Id -notin $ids})+@($r.Rows);if ($r.Maker) {$script:state.Makers[$old.Id]=$r.Maker};$new=@(Get-DeviceWatchPhysicalCards -Rows @($r.Rows) -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance);if ($new.Count -eq 1 -and $new[0].Id -eq $old.Id) {$card=$new[0];Decorate $card;$script:state.Cards=@($script:state.Cards | ForEach-Object {if ($_.Id -eq $old.Id) {$card}else{$_}});RebuildView}else{throw 'Physical identity changed; rescan needed.'};$c.Status.Text=(@($r.Notices) -join ' ')
   Write-DWActivity -Area 'check' -Message ('Check online for '+(Get-DWActivityName $old)+': '+[string]$card.Result+' in '+[int]$script:state.WorkerClock.Elapsed.TotalSeconds+' s')}
  else{$c.Status.Text=(@($r.Notices) -join ' ');Write-DWActivity -Area 'check' -Message ('Check online for '+(Get-DWActivityName $script:state.Target)+' did not run: '+(@($r.Notices) -join ' '))}
 }catch{Write-DWActivity -Area $mode -Level 'Error' -Message 'The background task failed; previous results were kept.' -ErrorRecord $_;$c.Status.Text=$(if ($mode -in @('software','running')) {'The list could not be read. See Diagnostics.'} else {'Check could not complete. Previous displayed results have been retained. See Diagnostics for details.'})}finally{$script:state.Worker.Dispose();$script:state.Runspace.Dispose();$script:state.Worker=$null;$script:state.Runspace=$null;$script:state.Async=$null;SetBusy $false;Detail;if ($script:state.Closing) {$window.Close()}}
 if ($script:state.ChainRunning -and $mode -eq 'software' -and -not $script:state.Busy -and $null -eq $script:state.Running) {$script:state.ChainRunning=$false;LoadRunning}
 if ($script:state.ChainSoftware -and -not $script:state.Busy) {$script:state.ChainSoftware=$false;$c.Status.Text='Scan complete. Checking program updates...';LoadSoftware $true}
})
# 0.10 (owner request): one search box for Devices, Software and What's running. It fills each tab's own (hidden)
# search, so every tab keeps its own filtering; each tab title then says how many it found. Searching also reads the
# program list and what is running if they have not been read yet (one after the other, never during another task).
function TabLabels {
 $q=$c.GlobalSearch.Text.Trim()
 $swUpd=$(if ($null -ne $script:state.Software -and [string]$script:state.Software.WingetStatus -eq 'Ok') {@($script:state.Software.Items | Where-Object Status -eq 'Update available').Count} else {0})
 if (-not $q) {$c.TabDevices.Content='Devices';$c.TabSoftware.Content=$(if ($swUpd) {'Software ('+$swUpd+' update'+$(if ($swUpd -ne 1) {'s'} else {''})+')'} else {'Software'});$c.TabRunning.Content='What''s running';return}
 $c.TabDevices.Content='Devices · '+@($script:state.Visible).Count+' found'
 $c.TabSoftware.Content=$(if ($null -eq $script:state.Software) {'Software · reading...'} else {'Software · '+[int]$script:state.SoftwareShown+' found'})
 $c.TabRunning.Content=$(if ($null -eq $script:state.Running) {'What''s running · reading...'} else {'What''s running · '+[int]$script:state.RunningShown+' found'})
}
$gsTimer=New-Object Windows.Threading.DispatcherTimer;$gsTimer.Interval=[TimeSpan]::FromMilliseconds(250)
function ApplyGlobalSearch {$t=$c.GlobalSearch.Text;$c.Search.Text=$t;$c.SoftwareSearch.Text=$t;$c.RunningSearch.Text=$t;RebuildView;RebuildSoftware;RebuildRunning;TabLabels
 if ($t.Trim() -and -not $script:synthetic -and -not $script:state.Busy) {if ($null -eq $script:state.Software) {if ($null -eq $script:state.Running) {$script:state.ChainRunning=$true};LoadSoftware $false} elseif ($null -eq $script:state.Running) {LoadRunning}}}
$gsTimer.Add_Tick({$gsTimer.Stop();ApplyGlobalSearch})
$c.GlobalSearch.Add_TextChanged({$c.GlobalSearchHint.Visibility=$(if ($c.GlobalSearch.Text) {'Collapsed'} else {'Visible'});$gsTimer.Stop();$gsTimer.Start()})
$c.DeviceLookup.Add_Click({$card=$c.Devices.SelectedItem;if ($null -eq $card) {return};$mk=@(@($card.Components) | ForEach-Object {[string](Value $_ 'Provider' '')} | Where-Object {$_ -and $_ -notmatch '^(?i)Microsoft'} | Select-Object -First 1);$q=(([string]$card.Name+' '+$(if ($mk.Count -and [string]$card.Name -notmatch [regex]::Escape($mk[0])) {$mk[0]} else {''})+' driver firmware') -replace '\s+',' ').Trim();Start-Process -FilePath ('https://www.bing.com/search?q='+[Uri]::EscapeDataString($q))})
# 0.10 (owner request): one text file with everything on the Devices, Software and What's running tabs (all of it, not
# only what the filters show). Paths shorten the user folder to %USERPROFILE%; the PC name is never written.
function FullReport {
 $sb=New-Object Text.StringBuilder;$nl=[Environment]::NewLine
 [void]$sb.AppendLine('Watch Dudu '+[string]$script:version.Display+' - everything ('+(Get-Date -Format 'yyyy-MM-dd HH:mm')+')');[void]$sb.AppendLine('Device names are as Windows or you named them; your user folder is shown as %USERPROFILE%.')
 [void]$sb.AppendLine($nl+'===== DEVICES =====')
 $cards=@($script:state.Cards)
 if (-not $cards.Count) {[void]$sb.AppendLine('No scan yet.')} else {
  [void]$sb.AppendLine([string]$c.Headline.Text+' - '+[string]$c.Summary.Text)
  foreach ($g in @($cards | Group-Object {[string]$_.GroupLabel} | Sort-Object {[int](Value $_.Group[0] 'GroupOrder' 99)})) {
   [void]$sb.AppendLine($nl+'== '+$g.Name+' ('+$g.Count+')')
   foreach ($cd in @($g.Group | Sort-Object Name)) {
    $vers=@(@($cd.Components) | ForEach-Object {$iv=[string](Value $_ 'InstalledVersion' '');$av=[string](Value $_ 'AvailableVersion' '');if ($iv -or ($av -and $av -ne 'Not verified')) {'installed '+$iv+$(if ($av -and $av -ne 'Not verified' -and $av -ne $iv) {', listed '+$av} else {''})}} | Select-Object -Unique -First 2)
    [void]$sb.AppendLine('- '+[string]$cd.Name+' | '+[string]$cd.ResultLabel+$(if ($vers.Count) {' | '+($vers -join '; ')} else {''})+$(if ([string](Value $cd 'TypeLabel' '')) {' | '+[string]$cd.TypeLabel} else {''})+' | '+(([string]$cd.Reason -replace '[\r\n]+',' ').Trim()))
   }
  }
 }
 [void]$sb.AppendLine($nl+'===== SOFTWARE =====')
 $sw=$script:state.Software
 if ($null -eq $sw) {[void]$sb.AppendLine('Not read yet (open the Software tab first).')} else {
  [void]$sb.AppendLine([string]$c.SoftwareSummary.Text)
  foreach ($g in @(@($sw.Items) | Group-Object {[string](Value $_ 'Group' 'Other')} | Sort-Object Name)) {
   [void]$sb.AppendLine($nl+'== '+$g.Name+' ('+$g.Count+')')
   foreach ($it in @($g.Group | Sort-Object Name)) {[void]$sb.AppendLine('- '+[string]$it.Name+' | '+[string]$it.Publisher+' | installed '+[string]$it.Installed+$(if ([string]$it.Available) {' | update '+[string]$it.Available} else {''})+' | '+[string]$it.Status+$(if ($it.Running) {' | running'} else {''}))}
  }
 }
 [void]$sb.AppendLine($nl+'===== WHAT''S RUNNING =====')
 $rn=$script:state.Running
 if ($null -eq $rn) {[void]$sb.AppendLine('Not read yet (open the What''s running tab first).')} else {[void]$sb.Append((ConvertTo-DWRunningReport -Items @($rn.Items) -IncludeWindows -Version ([string]$script:version.Display)))}
 return $sb.ToString()
}
$c.ExportAll.Add_Click({try {$t=FullReport;[Windows.Clipboard]::SetText($t);$d=New-Object Microsoft.Win32.SaveFileDialog;$d.FileName=('WatchDudu-everything-'+(Get-Date -Format 'yyyy-MM-dd-HHmm')+'.txt');$d.Filter='Text file (*.txt)|*.txt';$d.DefaultExt='.txt'
 if ($d.ShowDialog($window)) {[IO.File]::WriteAllText($d.FileName,$t,(New-Object Text.UTF8Encoding($true)));$c.Status.Text='Everything saved, and copied to the clipboard to paste into a chat.'} else {$c.Status.Text='Everything copied to the clipboard (not saved to a file).'}
 Write-DWActivity -Area 'ui' -Message ('Export all: '+$t.Length+' chars')} catch {$c.Status.Text='Could not export: '+$_.Exception.Message}})
$c.Scan.Add_Click({if ($script:synthetic) {return};SaveSettings;StartWorker 'scan' {param($path,$online,$inproc,$progress) Import-Module $path -Force;Get-DeviceWatchPhysicalScan -Online:$online -ProgressState $progress -InProcessWindowsUpdate:$inproc} @($modulePath,[bool]$c.Online.IsChecked,[bool]$InProcessWindowsUpdate)})
$c.Cancel.Add_Click({if ($script:state.Busy) {$script:state.Progress.CancelRequested=$true;$c.Cancel.IsEnabled=$false;$c.Status.Text='Cancelling...';Write-DWActivity -Area 'ui' -Message 'Cancel requested'}})
function StartCardCheck($card) {if ($null -eq $card -or $script:state.Busy -or $script:synthetic) {return};$script:state.Target=$card;StartWorker 'item' {param($path,$target,$maker,$product,$progress) Import-Module $path -Force;Invoke-DeviceWatchPhysicalCardCheck -Card $target -BoardMaker $maker -BoardProduct $product -ProgressState $progress} @($modulePath,$card,[string](Value $script:state.Result 'BoardMaker'),[string](Value $script:state.Result 'BoardProduct'))}
$c.Check.Add_Click({StartCardCheck $c.Devices.SelectedItem})
$c.Devices.Add_SelectionChanged({Detail});$c.Evidence.Add_SelectionChanged({RefreshEvidenceButtons});$c.Open.Add_Click({OpenEvidence});$c.Remember.Add_Click({RememberEvidence});$c.Forget.Add_Click({RememberEvidence -Forget})
$c.Devices.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$event) $b=$event.OriginalSource;if ($b -is [Windows.Controls.Button] -and $b.Tag -and $b.Content -eq 'Update') {$c.Devices.SelectedItem=$b.Tag;Detail;if (@($b.Tag.Actions).Count -eq 1) {OpenEvidence};$event.Handled=$true}})
function ToggleIgnore($card) {if ($null -eq $card) {return};$id=[string]$card.PreferenceKey;if ($script:state.Ignored.ContainsKey($id)) {$script:state.Ignored.Remove($id)}else{$script:state.Ignored[$id]=$true};if ($script:state.Visible.Contains($card)) {$script:state.Visible.Remove($card) | Out-Null};UpdateCounters;Detail;Write-DWActivity -Area 'ui' -Level 'Detail' -Message ('Ignore toggled for '+(Get-DWActivityName $card));if (-not $script:synthetic) {try {Write-DeviceWatchPreferences -Path $script:prefPath -IgnoredIds @($script:state.Ignored.Keys)}catch{$c.Status.Text='Ignore preference kept for this session; could not save.'}}}
$c.Ignore.Add_Click({ToggleIgnore $c.Devices.SelectedItem})
$c.ByType.Add_Checked({RebuildView});$c.ByType.Add_Unchecked({RebuildView});$c.Internal.Add_Checked({RebuildView});$c.Internal.Add_Unchecked({RebuildView});$c.Ignored.Add_Checked({RebuildView});$c.Ignored.Add_Unchecked({RebuildView})
# 0.10: status filter and "hide up to date" (both remembered).
foreach ($fb in @($c.FilterAll,$c.FilterUpdates,$c.FilterUnverified,$c.FilterUpToDate)) {$fb.Add_Checked({if ($script:state.Loading) {return};$script:settings.StatusFilter=StatusFilter;SaveSettings;RebuildView})}
$c.HideCurrent.Add_Checked({if ($script:state.Loading) {return};$script:settings.HideUpToDate=$true;SaveSettings;RebuildView});$c.HideCurrent.Add_Unchecked({if ($script:state.Loading) {return};$script:settings.HideUpToDate=$false;SaveSettings;RebuildView})
$searchTimer=New-Object Windows.Threading.DispatcherTimer;$searchTimer.Interval=[TimeSpan]::FromMilliseconds(200);$searchTimer.Add_Tick({$searchTimer.Stop();RebuildView});$c.Search.Add_TextChanged({$searchTimer.Stop();$searchTimer.Start()})
$c.Specs.Add_Click({$items=@(Value $script:state.Result 'Specs' @());$message=if ($items.Count) {(@($items | ForEach-Object {$_.Label+': '+$_.Value}) -join "`n")} else {'Scan first to read PC specifications.'};[void][Windows.MessageBox]::Show($window,$message,'PC specifications')})
# ---------------- 0.10 theme switch ----------------
foreach ($tb in @($c.ThemeSystem,$c.ThemeLight,$c.ThemeDark)) {$tb.Add_Checked({if ($script:state.Loading) {return};$script:settings.Theme=$(if ($c.ThemeDark.IsChecked) {'Dark'} elseif ($c.ThemeLight.IsChecked) {'Light'} else {'System'});SaveSettings;ApplyTheme})}
$window.Add_SourceInitialized({SetTitleBar $window})
# ---------------- 0.10 tabs ----------------
function ShowTab([string]$name) {
 $c.DevicesPage.Visibility=if ($name -eq 'Devices') {'Visible'} else {'Collapsed'};$c.RunningPage.Visibility=if ($name -eq 'Running') {'Visible'} else {'Collapsed'};$c.SoftwarePage.Visibility=if ($name -eq 'Software') {'Visible'} else {'Collapsed'};$c.DiagnosticsPage.Visibility=if ($name -eq 'Diagnostics') {'Visible'} else {'Collapsed'}
 if ($name -eq 'Software' -and $null -eq $script:state.Software -and -not $script:state.Busy -and -not $script:synthetic) {LoadSoftware $false}
 if ($name -eq 'Running' -and $null -eq $script:state.Running -and -not $script:state.Busy -and -not $script:synthetic) {LoadRunning}
 if ($name -eq 'Diagnostics') {RefreshLogView}
}
$c.TabDevices.Add_Checked({ShowTab 'Devices'});$c.TabRunning.Add_Checked({ShowTab 'Running'});$c.TabSoftware.Add_Checked({ShowTab 'Software'});$c.TabDiagnostics.Add_Checked({ShowTab 'Diagnostics'})
# ---------------- 0.10 Software tab ----------------
function SoftwareOverrides {$h=@{};$g=$script:settings.SoftwareGroups;if ($g -is [Collections.IDictionary]) {foreach ($k in @($g.Keys)) {$h[[string]$k]=[string]$g[$k]}};return $h}
function LoadSoftware([bool]$updates) {StartWorker 'software' {param($path,$updates,$overrides,$progress) Import-Module $path -Force;Get-DeviceWatchSoftware -CheckUpdates:$updates -GroupOverrides $overrides -ProgressState $progress} @($softwarePath,$updates,(SoftwareOverrides))}
function SoftwareItem($s) {
 $line=@();if ($s.Publisher) {$line+=$s.Publisher};$line+=('Installed '+$s.Installed);if ($s.Available) {$line+=('winget lists '+$s.Available)};if ($s.Scope -eq 'winget') {$line+='not in the Windows list under this name'}
 $grp=[string](Value $s 'Group' 'Other');if (-not $script:state.SoftwareGroups.ContainsKey($grp)) {$gk=New-Object DeviceWatch.PhysicalGroup;$gk.Title=$grp;$gk.IsExpanded=($grp -ne 'Runtimes & components');$script:state.SoftwareGroups[$grp]=$gk}
 [pscustomobject]@{Name=$s.Name;GroupKey=$script:state.SoftwareGroups[$grp];Group=$grp;Line=($line -join ' · ');Status=$s.Status;StatusColor=[Windows.Media.Brush]$(if ($s.Status -eq 'Update available') {Brush 'GoodBrush'} else {Brush 'MutedBrush'});RunningVisibility=$(if ($s.Running) {'Visible'} else {'Collapsed'});Running=[bool]$s.Running;Source=$s}
}
function RebuildSoftware {
 $sw=$script:state.Software;if ($null -eq $sw) {$c.SoftwareList.ItemsSource=$null;$c.SoftwareSummary.Text='Open this tab to list installed programs.';return}
 $q=$c.SoftwareSearch.Text.Trim()
 $items=@(@($sw.Items) | Where-Object {(-not $q -or ([string]$_.Name+' '+[string]$_.Publisher).IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0) -and (-not $c.SoftwareOnlyUpdates.IsChecked -or $_.Status -eq 'Update available') -and (-not $c.SoftwareOnlyRunning.IsChecked -or $_.Running)} | ForEach-Object {SoftwareItem $_})
 $order=@(Get-DeviceWatchSoftwareGroupNames);$items=@($items | Sort-Object @{Expression={[array]::IndexOf($order,$_.Group)}},@{Expression={if ($_.Status -eq 'Update available') {0} else {1}}},Name)
 $script:state.SoftwareShown=$items.Count;$sv=New-Object 'System.Collections.ObjectModel.ObservableCollection[object]';foreach ($it in $items) {$sv.Add($it)};$view=[Windows.Data.ListCollectionView]::new($sv);$view.GroupDescriptions.Add([Windows.Data.PropertyGroupDescription]::new('GroupKey'));$c.SoftwareList.ItemsSource=$view
 $all=@($sw.Items);$upd=@($all | Where-Object Status -eq 'Update available').Count;$run=@($all | Where-Object Running).Count
 $wg=switch ([string]$sw.WingetStatus) {'NotAsked' {'Updates not checked yet: press "Check for program updates".'};'Ok' {'' + $upd + ' update(s) listed by Windows Package Manager.'};default {[string]$sw.WingetMessage}}
 $c.SoftwareSummary.Text=('' + $all.Count + ' programs · ' + $run + ' running now · ' + $wg + $(if ($q -or $c.SoftwareOnlyUpdates.IsChecked -or $c.SoftwareOnlyRunning.IsChecked) {' Showing ' + $items.Count + '.'} else {''}))
 if (Get-Command TabLabels -ErrorAction SilentlyContinue) {TabLabels}
}
function RebuildVirtual {$v=@(foreach ($vc in $script:state.Cards) {$p=$vc.PSObject.Properties['Category'];if ($p -and $p.Value -eq 'Virtual') {$vc}}) | Sort-Object Name;$v=@($v);$c.VirtualList.ItemsSource=$v;$c.VirtualHeader.Text=('Virtual drivers installed by programs ('+$v.Count+')'+$(if (-not $v.Count) {' - scan first'} else {''}))}
$c.SoftwareRefresh.Add_Click({if (-not $script:synthetic) {LoadSoftware $false}});
$c.SoftwareList.Add_SelectionChanged({$c.SoftwareGroupBtn.IsEnabled=($null -ne $c.SoftwareList.SelectedItem);ShowSoftwareDetail})
$c.SoftwareGroupBtn.Add_Click({$it=$c.SoftwareList.SelectedItem;if ($null -eq $it) {return};$choice=ShowChoiceDialog ('Move "'+$it.Name+'" to:') @(Get-DeviceWatchSoftwareGroupNames) $it.Group;if (-not $choice -or $choice -eq $it.Group) {return}
 $g=[ordered]@{};$old=$script:settings.SoftwareGroups;if ($old -is [Collections.IDictionary]) {foreach ($k in @($old.Keys)) {$g[[string]$k]=[string]$old[$k]}};$g[[string]$it.Name]=$choice;$script:settings.SoftwareGroups=$g;SaveSettings
 foreach ($x in @($script:state.Software.Items)) {if ($x.Name -eq $it.Name) {$x.Group=$choice}};Write-DWActivity -Area 'software' -Level 'Detail' -Message ('Program moved to '+$choice);RebuildSoftware})
$c.SoftwareCheck.Add_Click({if (-not $script:synthetic) {LoadSoftware $true}})
$swTimer=New-Object Windows.Threading.DispatcherTimer;$swTimer.Interval=[TimeSpan]::FromMilliseconds(200);$swTimer.Add_Tick({$swTimer.Stop();RebuildSoftware});$c.SoftwareSearch.Add_TextChanged({$swTimer.Stop();$swTimer.Start()})
$c.SoftwareOnlyUpdates.Add_Checked({RebuildSoftware});$c.SoftwareOnlyUpdates.Add_Unchecked({RebuildSoftware});$c.SoftwareOnlyRunning.Add_Checked({RebuildSoftware});$c.SoftwareOnlyRunning.Add_Unchecked({RebuildSoftware})
# ---------------- 0.10 Diagnostics tab ----------------
function RefreshLogView {
 $file=[Environment]::GetEnvironmentVariable('DEVICEWATCH_ACTIVITY_LOG','Process')
 if (-not $file) {$c.LogInfo.Text='Logging is off in demo and test runs.';$c.LogView.Text='';return}
 $c.LogInfo.Text=('This session: '+[IO.Path]::GetFileName($file)+' in '+(Get-DWActivityLogFolder))
 try {$fs=New-Object IO.FileStream($file,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite);try {$t=(New-Object IO.StreamReader($fs)).ReadToEnd()} finally {$fs.Dispose()};$lines=@($t -split "`r?`n");$c.LogView.Text=(($lines | Select-Object -Last 400) -join "`r`n");$c.LogView.ScrollToEnd()} catch {$c.LogView.Text='The log could not be read.'}
}
$c.RefreshLog.Add_Click({RefreshLogView})
$c.CopyDiagnostics.Add_Click({try {$text=Get-DWActivityDiagnostics -Sessions 3;$text=('Watch Dudu '+$script:version.Display+"`r`n"+$text);[Windows.Clipboard]::SetText($text);$c.Status.Text='Diagnostics copied. Paste them where you need them; have a quick look first.';Write-DWActivity -Area 'ui' -Message 'Diagnostics copied to the clipboard'}catch{$c.Status.Text='The diagnostics could not be copied.'}})
$c.OpenLogs.Add_Click({$f=Get-DWActivityLogFolder;if (Test-Path -LiteralPath $f) {Start-Process -FilePath 'explorer.exe' -ArgumentList ('"'+$f+'"')}})
$c.DetailedLog.Add_Checked({if ($script:state.Loading) {return};$script:settings.DetailedLog=$true;Set-DWActivityDetail $true;SaveSettings;Write-DWActivity -Area 'ui' -Message 'Detailed logging on'});$c.DetailedLog.Add_Unchecked({if ($script:state.Loading) {return};$script:settings.DetailedLog=$false;Write-DWActivity -Area 'ui' -Message 'Detailed logging off';Set-DWActivityDetail $false;SaveSettings})
# ---------------- 0.10 devices added by hand ----------------
function ShowManualDialog($existing) {
 $dlg=LoadWindow 'ManualDeviceDialog.xaml';ApplyPalette $dlg.Resources $script:state.Dark;$dlg.Owner=$window;$dlg.Add_SourceInitialized({SetTitleBar $dlg})   # handlers run inside ShowDialog below, so they see this function's variables
 $makers=$dlg.FindName('Makers');$product=$dlg.FindName('Product');$ver=$dlg.FindName('Version');$err=$dlg.FindName('Error');$ok=$dlg.FindName('Ok')
 $other=$dlg.FindName('OtherMaker');$verLabel=$dlg.FindName('VersionLabel')
 $first=$true;foreach ($m in @(@(Get-DeviceWatchManualMakers)+@('Other maker'))) {$rb=New-Object Windows.Controls.RadioButton;$rb.Content=$m;$rb.GroupName='Maker';$rb.Style=$dlg.FindResource('Segment');$rb.IsChecked=$first;$first=$false;[void]$makers.Children.Add($rb)
  $rb.Add_Checked({$isOther=(@($makers.Children | Where-Object {$_.IsChecked} | ForEach-Object {[string]$_.Content})[0] -eq 'Other maker');$other.Visibility=$(if ($isOther) {'Visible'} else {'Collapsed'});$verLabel.Text=$(if ($isOther) {'Version installed now (optional: firmware or driver, numbers and dots)'} else {'Firmware version installed now (shown on the device or its web page)'})})}
 if ($existing) {$dlg.Title='Change installed version';$ok.Content='Save';$product.Text=$existing.Product;$product.IsEnabled=$false;$ver.Text=$existing.InstalledVersion;$known=[string]$existing.Maker -in @(Get-DeviceWatchManualMakers);foreach ($rb in $makers.Children) {$rb.IsChecked=$(if ($known) {$rb.Content -eq $existing.Maker} else {$rb.Content -eq 'Other maker'});$rb.IsEnabled=$false};if (-not $known) {$other.Text=$existing.Maker;$other.IsEnabled=$false}}
 $holder=@{Result=$null}
 $ok.Add_Click({$maker=@($makers.Children | Where-Object {$_.IsChecked} | ForEach-Object {[string]$_.Content})[0];if ($maker -eq 'Other maker') {$maker=$other.Text.Trim();if (-not $maker) {$err.Text='Enter the maker''s name.';return}};try {$holder.Result=New-DeviceWatchManualDevice -Maker $maker -Product $product.Text -InstalledVersion $ver.Text;$dlg.DialogResult=$true}catch{$err.Text=$_.Exception.Message}})
 [void]$dlg.ShowDialog();return $holder.Result
}
function ManualRowsChanged([string]$checkId) {
 SaveSettings
 $keep=@($script:state.Rows | Where-Object {-not [string](Value $_ 'ManualDeviceId' '')})
 $script:state.Rows=@($keep)+@(Get-DeviceWatchManualDeviceRows -Devices @($script:settings.ManualDevices))
 RebuildCardsFromRows
 if ($checkId -and $c.Online.IsChecked) {$card=@($script:state.Cards | Where-Object {(ManualId $_) -eq $checkId} | Select-Object -First 1);if ($card.Count) {$c.Devices.SelectedItem=$card[0];StartCardCheck $card[0]}}
}
$c.AddDevice.Add_Click({if ($script:synthetic -or $script:state.Busy) {return};$d=ShowManualDialog $null;if ($null -eq $d) {return}
 if (@($script:settings.ManualDevices | Where-Object {$_.Maker -eq $d.Maker -and $_.Product -ieq $d.Product}).Count) {$c.Status.Text=('"'+$d.Product+'" is already in your list; use Change version on it.');return}
 $script:settings.ManualDevices=@($script:settings.ManualDevices)+@($d);Write-DWActivity -Area 'manual devices' -Message ('Added '+$d.Maker+' '+$d.Product+' '+$d.InstalledVersion);$c.TabDevices.IsChecked=$true;ManualRowsChanged $d.Id})
$c.EditManual.Add_Click({$id=ManualId $c.Devices.SelectedItem;$cur=@($script:settings.ManualDevices | Where-Object {$_.Id -eq $id});if (-not $cur.Count -or $script:state.Busy) {return};$d=ShowManualDialog $cur[0];if ($null -eq $d) {return}
 $cur[0].InstalledVersion=$d.InstalledVersion;Write-DWActivity -Area 'manual devices' -Message ('Changed '+$cur[0].Product+' to '+$d.InstalledVersion);ManualRowsChanged $id})
$c.RemoveManual.Add_Click({$id=ManualId $c.Devices.SelectedItem;if (-not $id -or $script:state.Busy) {return};$cur=@($script:settings.ManualDevices | Where-Object {$_.Id -eq $id});if (-not $cur.Count) {return}
 if ([Windows.MessageBox]::Show($window,('Remove '+$cur[0].Maker+' '+$cur[0].Product+' from the devices you added?'),'Remove device','YesNo') -ne 'Yes') {return}
 $script:settings.ManualDevices=@($script:settings.ManualDevices | Where-Object {$_.Id -ne $id});Write-DWActivity -Area 'manual devices' -Message ('Removed '+$cur[0].Product);ManualRowsChanged ''})
# ---------------- 0.10 What's running ----------------
$runningPath=Join-Path $PSScriptRoot 'src\DeviceWatch.Running.psm1'
function LoadRunning {StartWorker 'running' {param($path,$progress) Import-Module $path -Force;Get-DeviceWatchRunning -ProgressState $progress} @($runningPath)}
$script:runningTitles=@{Program='Running programs';Startup='Starts with Windows';Service='Background services (not Windows'' own)';Driver='Loaded drivers (not Windows'' own)'}
function MakerKey([string]$m) {
 # One group per maker: "ASUSTeK COMPUTER INC." and "ASUSTeK Computer Inc." are the same maker.
 $d=($m -replace ' \((not signed|driver signed by Microsoft|Microsoft Store app|Windows app package)\)$','').Trim();if (-not $d -or $d -match '^(?i)Unknown (maker|publisher)$') {return @('~unknown','Unknown maker')}
 if ($d -match '^(?i)Windows or another user') {return @('~windows','Windows or another user')}
 $k=($d.ToLowerInvariant() -replace '[.,]',' ' -replace '\s+(inc|incorporated|corp|corporation|co|company|ltd|limited|llc|gmbh|ag|as|a/s|sa|s a|bv|b v|pty|plc|srl|oy|ab|kk|pbc|s r o|spa|nv|sas)\b',' ' -replace '\s+',' ').Trim()
 return @($k,$d)
}
# The maker a program names itself as (its file's company) groups it, not who signed it: Futuremark, not the company
# that signs Futuremark's files; ASUS, not Microsoft's driver-signing service. Packages go by their publisher.
function RunningMakerName($r) {$co=[string](Value $r 'Company' '');$sg=[string](Value $r 'Signature' '');if ($co -and $sg -ne 'Package' -and $co -notmatch '^(?i)(Microsoft Windows Hardware Compatibility Publisher)$') {return $co};return [string]$r.Maker}
$script:runningKindLabel=@{Program='Running';Startup='Starts with Windows';Service='Service';Driver='Driver'}
function RunningItem($r) {
 $kind=[string]$r.Kind;$byMaker=[bool]$c.RunningByMaker.IsChecked
 if ($byMaker) {$mk=MakerKey (RunningMakerName $r);$gkey='m:'+$mk[0];$title=$mk[1]} else {$gkey='k:'+$kind;$title=$script:runningTitles[$kind]}
 if (-not $script:state.RunningGroups.ContainsKey($gkey)) {$gk=New-Object DeviceWatch.PhysicalGroup;$gk.Title=$title;$gk.IsExpanded=$true;$script:state.RunningGroups[$gkey]=$gk}
 $line=@(if ($byMaker) {$script:runningKindLabel[$kind]} else {[string]$r.Maker});switch ($kind) {'Program' {$line+=(''+[int](Value $r 'MemoryMB' 0)+' MB');if ([int](Value $r 'Count' 1) -gt 1) {$line+=(''+[int]$r.Count+' processes')}} 'Startup' {$line+=[string](Value $r 'Where' '');if (-not [bool](Value $r 'Enabled' $true)) {$line+='turned off in Startup apps'}} 'Service' {$line+=([string](Value $r 'State' '')+', '+[string](Value $r 'StartMode' ''))} default {}}
 if ([string]$r.Path) {$line+=[string]$r.Path}
 [pscustomobject]@{Name=[string]$r.Name;Line=($line -join ' · ');FlagText=(@($r.Flags) -join ' · ');GroupKey=$script:state.RunningGroups[$gkey];Kind=$kind;Path=[string]$r.Path;Source=$r}
}
function RebuildRunning {
 $rn=$script:state.Running;if ($null -eq $rn) {$c.RunningList.ItemsSource=$null;$c.RunningSummary.Text='Open this tab to see what is running.';return}
 $q=$c.RunningSearch.Text.Trim();$order=@('Program','Startup','Service','Driver')
 $items=@(@($rn.Items) | Where-Object {(-not $q -or ([string]$_.Name+' '+[string]$_.Maker+' '+[string]$_.Path).IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0) -and (-not $c.RunningOnlyFlagged.IsChecked -or @($_.Flags).Count) -and ($c.RunningShowWindows.IsChecked -or -not $_.Microsoft -or @($_.Flags).Count) -and ($c.RunningShowOff.IsChecked -or [bool](Value $_ 'Enabled' $true))} | Sort-Object $(if ($c.RunningByMaker.IsChecked) {@{Expression={(MakerKey (RunningMakerName $_))[0]}}} else {@{Expression={[array]::IndexOf($order,[string]$_.Kind)}}}),@{Expression={[array]::IndexOf($order,[string]$_.Kind)}},@{Expression={if (@($_.Flags).Count) {0} else {1}}},Name | ForEach-Object {RunningItem $_})
 $script:state.RunningShown=$items.Count;$rv=New-Object 'System.Collections.ObjectModel.ObservableCollection[object]';foreach ($it in $items) {$rv.Add($it)};$view=[Windows.Data.ListCollectionView]::new($rv);$view.GroupDescriptions.Add([Windows.Data.PropertyGroupDescription]::new('GroupKey'));$c.RunningList.ItemsSource=$view
 $all=@($rn.Items);$fl=@($all | Where-Object {@($_.Flags).Count}).Count
 $c.RunningSummary.Text=(''+@($all | Where-Object Kind -eq 'Program').Count+' programs · '+@($all | Where-Object {$_.Kind -eq 'Startup' -and [bool](Value $_ 'Enabled' $true)}).Count+' start with Windows · '+$(if (@($all | Where-Object {$_.Kind -eq 'Startup' -and -not [bool](Value $_ 'Enabled' $true)}).Count) {''+@($all | Where-Object {$_.Kind -eq 'Startup' -and -not [bool](Value $_ 'Enabled' $true)}).Count+' turned off · '} else {''})+@($all | Where-Object Kind -eq 'Service').Count+' services · '+@($all | Where-Object Kind -eq 'Driver').Count+' drivers · '+$fl+' look wrong'+$(if ($q -or $c.RunningOnlyFlagged.IsChecked) {' · showing '+$items.Count} else {''}))
 if (Get-Command TabLabels -ErrorAction SilentlyContinue) {TabLabels}
}
$c.RunningRefresh.Add_Click({if (-not $script:synthetic) {LoadRunning}})
$rnTimer=New-Object Windows.Threading.DispatcherTimer;$rnTimer.Interval=[TimeSpan]::FromMilliseconds(200);$rnTimer.Add_Tick({$rnTimer.Stop();RebuildRunning});$c.RunningSearch.Add_TextChanged({$rnTimer.Stop();$rnTimer.Start()})
$c.RunningByMaker.Add_Checked({if ($script:state.Loading) {return};$script:settings.RunningGroupBy='Maker';SaveSettings;RebuildRunning});$c.RunningByMaker.Add_Unchecked({if ($script:state.Loading) {return};$script:settings.RunningGroupBy='Type';SaveSettings;RebuildRunning});$c.RunningShowOff.Add_Checked({RebuildRunning});$c.RunningShowOff.Add_Unchecked({RebuildRunning});$c.RunningOnlyFlagged.Add_Checked({RebuildRunning});$c.RunningOnlyFlagged.Add_Unchecked({RebuildRunning});$c.RunningShowWindows.Add_Checked({RebuildRunning});$c.RunningShowWindows.Add_Unchecked({RebuildRunning})
$c.RunningList.Add_SelectionChanged({ShowRunningDetail;$it=$c.RunningList.SelectedItem;$c.RunningOpenFolder.IsEnabled=($null -ne $it -and [string]$it.Path -and (Test-Path -LiteralPath ([string]$it.Path)))})
$c.RunningOpenFolder.Add_Click({$it=$c.RunningList.SelectedItem;if ($null -ne $it -and [string]$it.Path -and (Test-Path -LiteralPath ([string]$it.Path))) {Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"'+[string]$it.Path+'"')}})
# 0.10 (owner request): collapse or expand every group of a list at once (groups notify the list, so no rebuild).
# The list's items are PowerShell objects, so WPF does not see a group change by itself: the view is refreshed, which
# redraws every group header with its new state (the owner saw the buttons do nothing on 0.10 d471975).
function SetGroupsExpanded($Tables,[bool]$Open,$List=$null) {foreach ($t in @($Tables)) {if ($t -is [Collections.IDictionary]) {foreach ($g in @($t.Values)) {$g.IsExpanded=$Open}}};if ($null -ne $List -and $null -ne $List.ItemsSource) {$List.Items.Refresh()}}
$c.DevicesCollapseAll.Add_Click({SetGroupsExpanded @($script:state.Groups,$script:state.TypeGroups) $false $c.Devices})
$c.DevicesExpandAll.Add_Click({SetGroupsExpanded @($script:state.Groups,$script:state.TypeGroups) $true $c.Devices})
$c.SoftwareCollapseAll.Add_Click({SetGroupsExpanded @($script:state.SoftwareGroups) $false $c.SoftwareList})
$c.SoftwareExpandAll.Add_Click({SetGroupsExpanded @($script:state.SoftwareGroups) $true $c.SoftwareList})
$c.RunningCollapseAll.Add_Click({SetGroupsExpanded @($script:state.RunningGroups) $false $c.RunningList})
$c.RunningExpandAll.Add_Click({SetGroupsExpanded @($script:state.RunningGroups) $true $c.RunningList})
# 0.10 (owner request): side panels explaining the selected program or running item, using what both tabs already read.
$script:wingetLinks=@{}
# 0.10 (owner feedback): the description and links are looked up by themselves shortly after a program is selected
# (read-only "winget show", one at a time, never while another task runs). The button stays for a retry.
$script:linksWanted='';$linkTimer=New-Object Windows.Threading.DispatcherTimer;$linkTimer.Interval=[TimeSpan]::FromMilliseconds(700)
$linkTimer.Add_Tick({$linkTimer.Stop();if ($script:state.Busy) {return};$src=SoftwareSource;if ($null -eq $src) {return};$id=[string](Value $src 'WingetId' '');if (-not $id -or $id -ne $script:linksWanted -or $script:wingetLinks.ContainsKey($id)) {return};$script:state.LinksFor=$id
 StartWorker 'links' {param($path,$id,$progress) Import-Module $path -Force;$r=Get-DeviceWatchWingetLinks -Id $id;$r | Add-Member NoteProperty Id $id -Force;$r} @($softwareModulePath,$id)})
function SoftwareSource {$it=$c.SoftwareList.SelectedItem;if ($null -eq $it) {return $null};$src=Value $it 'Source' $null;if ($null -eq $src) {$src=$it};return $src}
function SafeLink([string]$u) {try {$x=[Uri]$u;return ($x.Scheme -eq 'https' -and -not $x.UserInfo -and $x.Host -match '\.')} catch {return $false}}
function ShowSoftwareDetail {
 $it=$c.SoftwareList.SelectedItem;if ($null -eq $it) {$c.SoftwareDetailName.Text='Select a program';$c.SoftwareDetail.ItemsSource=$null;$c.SoftwareLookup.IsEnabled=$false;$c.SoftwareFindLinks.Visibility='Collapsed';$c.SoftwareReleaseNotes.Visibility='Collapsed';$c.SoftwareHomepage.Visibility='Collapsed';return}
 $src=Value $it 'Source' $null;if ($null -eq $src) {$src=$it}
 $rn=$(if ($null -ne $script:state.Running) {@($script:state.Running.Items)} else {$null})
 $id=[string](Value $src 'WingetId' '');$lk=$(if ($id -and $script:wingetLinks.ContainsKey($id)) {$script:wingetLinks[$id]} else {$null})
 $view=$src;if ($null -ne $lk) {$view=$src.PSObject.Copy();$view | Add-Member NoteProperty Links $lk -Force}
 $c.SoftwareDetailName.Text=[string]$it.Name;$c.SoftwareDetail.ItemsSource=@(Get-DWSoftwareDetail -Item $view -Running $rn -Overrides (SoftwareOverrides));$c.SoftwareLookup.IsEnabled=[bool](Get-DWLookupUrl $src)
 if ($id -and $null -eq $lk -and -not $script:synthetic) {$script:linksWanted=$id;$linkTimer.Stop();$linkTimer.Start()};$c.SoftwareFindLinks.IsEnabled=[bool]($id -and $null -eq $lk -and -not $script:synthetic);$c.SoftwareFindLinks.Visibility=$(if ($id -and $null -eq $lk) {'Visible'} else {'Collapsed'})
 $rnU=$(if ($null -ne $lk) {[string](Value $lk 'ReleaseNotes' '')} else {''});$hpU=$(if ($null -ne $lk) {[string](Value $lk 'Homepage' '')} else {''})
 $c.SoftwareReleaseNotes.Visibility=$(if (SafeLink $rnU) {'Visible'} else {'Collapsed'});$c.SoftwareReleaseNotes.ToolTip=$rnU;$c.SoftwareHomepage.Visibility=$(if (SafeLink $hpU) {'Visible'} else {'Collapsed'});$c.SoftwareHomepage.ToolTip=$hpU
}
function ShowRunningDetail {
 $it=$c.RunningList.SelectedItem;if ($null -eq $it) {$c.RunningDetailName.Text='Select an item';$c.RunningDetail.ItemsSource=$null;$c.RunningLookup.IsEnabled=$false;return}
 $sw=$(if ($null -ne $script:state.Software) {@($script:state.Software.Items)} else {$null})
 $c.RunningDetailName.Text=[string]$it.Name;$c.RunningDetail.ItemsSource=@(Get-DWRunningDetail -Item $it.Source -Software $sw);$c.RunningLookup.IsEnabled=[bool](Get-DWLookupUrl $it.Source)
}
$softwareModulePath=Join-Path $PSScriptRoot 'src\DeviceWatch.Software.psm1'
$c.SoftwareFindLinks.Add_Click({$src=SoftwareSource;if ($null -eq $src) {return};$id=[string](Value $src 'WingetId' '');if (-not $id) {return};if ($script:state.Busy) {$c.Status.Text='Wait for the current task to finish, then try again.';return};$script:state.LinksFor=$id
 StartWorker 'links' {param($path,$id,$progress) Import-Module $path -Force;$r=Get-DeviceWatchWingetLinks -Id $id;$r | Add-Member NoteProperty Id $id -Force;$r} @($softwareModulePath,$id)})
$c.SoftwareReleaseNotes.Add_Click({$u=[string]$c.SoftwareReleaseNotes.ToolTip;if (SafeLink $u) {Start-Process -FilePath $u}})
$c.SoftwareHomepage.Add_Click({$u=[string]$c.SoftwareHomepage.ToolTip;if (SafeLink $u) {Start-Process -FilePath $u}})
$c.SoftwareLookup.Add_Click({$it=$c.SoftwareList.SelectedItem;if ($null -eq $it) {return};$src=Value $it 'Source' $null;if ($null -eq $src) {$src=$it};$u=Get-DWLookupUrl $src;if ($u -like 'https://www.bing.com/search?q=*') {Start-Process -FilePath $u}})
$c.RunningLookup.Add_Click({$it=$c.RunningList.SelectedItem;if ($null -eq $it) {return};$u=Get-DWLookupUrl $it.Source;if ($u -like 'https://www.bing.com/search?q=*') {Start-Process -FilePath $u}})
function RunningReport {
 $rn=$script:state.Running;if ($null -eq $rn -or -not @($rn.Items).Count) {$c.Status.Text='Nothing to copy yet: the list has not been read.';return $null}
 ConvertTo-DWRunningReport -Items @($rn.Items) -IncludeWindows:([bool]$c.RunningShowWindows.IsChecked) -Version ([string]$script:version.Display)
}
$c.RunningCopy.Add_Click({try {$t=RunningReport;if ($t) {[Windows.Clipboard]::SetText($t);$c.Status.Text='What''s running: list copied. Paste it into the chat.';Write-DWActivity -Area 'running' -Message ('List copied ('+$t.Length+' chars)')}} catch {$c.Status.Text='The list could not be copied: '+$_.Exception.Message}})
$c.RunningSave.Add_Click({try {$t=RunningReport;if (-not $t) {return};$d=New-Object Microsoft.Win32.SaveFileDialog;$d.FileName=('WatchDudu-running-'+(Get-Date -Format 'yyyy-MM-dd-HHmm')+'.txt');$d.Filter='Text file (*.txt)|*.txt';$d.DefaultExt='.txt';if ($d.ShowDialog($window)) {[IO.File]::WriteAllText($d.FileName,$t,(New-Object Text.UTF8Encoding($true)));$c.Status.Text='What''s running: list saved.';Write-DWActivity -Area 'running' -Message 'List saved to a file'}} catch {$c.Status.Text='The list could not be saved: '+$_.Exception.Message}})
# 0.10 (owner request): the button under "How to stop or remove it" opens the place to do it. Only these fixed
# destinations are opened; the Registry Editor one sets only Registry Editor's own "last key" so it opens at the entry.
function OpenFix($fx) {
 if ($null -eq $fx) {return};$k=[string]$fx.Kind
 try {
  switch ($k) {
   'taskschd' {Start-Process -FilePath 'taskschd.msc'}
   'startupapps' {Start-Process -FilePath 'ms-settings:startupapps'}
   'services' {Start-Process -FilePath 'services.msc'}
   'devmgmt' {Start-Process -FilePath 'devmgmt.msc'}
   'taskmgr' {Start-Process -FilePath 'taskmgr.exe'}
   'regedit' {$t=[string]$fx.Target;if ($t -notmatch '^Computer\\HKEY_(CURRENT_USER|LOCAL_MACHINE)\\Software\\(WOW6432Node\\)?Microsoft\\Windows\\CurrentVersion\\Run(Once)?$') {return};$rk='HKCU:\Software\Microsoft\Windows\CurrentVersion\Applets\Regedit';if (-not (Test-Path $rk)) {[void](New-Item -Path $rk -Force)};Set-ItemProperty -Path $rk -Name 'LastKey' -Value $t;Start-Process -FilePath 'regedit.exe'}
   'startupfolder' {$n=[string]$fx.Target;if ($n -match '[\\/]|\.\.') {return};$f=$null;foreach ($d in @([Environment]::GetFolderPath('Startup'),[Environment]::GetFolderPath('CommonStartup'))) {$p=Join-Path $d $n;if (Test-Path -LiteralPath $p) {$f=$p;break}};if ($f) {Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"'+$f+'"')} else {Start-Process -FilePath 'explorer.exe' -ArgumentList 'shell:startup'}}
   default {return}
  }
  $c.Status.Text=[string]$fx.Hint;Write-DWActivity -Area 'running' -Message ('Opened '+$k+' for a What''s running item')
 } catch {$c.Status.Text='Could not open it: '+$_.Exception.Message}
}
$c.RunningDetail.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$e) $b=$e.OriginalSource;if ($b -is [Windows.Controls.Button] -and [string]$b.Tag -eq 'fix') {$sec=$b.DataContext;if ($null -ne $sec -and $sec.PSObject.Properties['Action']) {OpenFix $sec.Action}}})
$c.RunningTaskScheduler.Add_Click({Start-Process -FilePath 'taskschd.msc'});$c.RunningStartupFolder.Add_Click({Start-Process -FilePath 'explorer.exe' -ArgumentList 'shell:startup'})
$c.RunningTaskManager.Add_Click({Start-Process -FilePath 'taskmgr.exe'});$c.RunningStartupApps.Add_Click({Start-Process -FilePath 'ms-settings:startupapps'});$c.RunningServices.Add_Click({Start-Process -FilePath 'services.msc'});$c.RunningDefender.Add_Click({Start-Process -FilePath 'windowsdefender://threat'})
# ---------------- 0.10 small dialogs ----------------
function ShowChoiceDialog([string]$intro,[string[]]$choices,[string]$current) {
 $dlg=LoadWindow 'ChoiceDialog.xaml';ApplyPalette $dlg.Resources $script:state.Dark;$dlg.Owner=$window;$dlg.Add_SourceInitialized({SetTitleBar $dlg})
 $dlg.FindName('Intro').Text=$intro;$panel=$dlg.FindName('Choices');foreach ($ch in $choices) {$rb=New-Object Windows.Controls.RadioButton;$rb.Content=$ch;$rb.GroupName='Choice';$rb.Style=$dlg.FindResource('Segment');$rb.Margin=[Windows.Thickness]::new(0,0,6,6);$rb.IsChecked=($ch -eq $current);[void]$panel.Children.Add($rb)}
 $holder=@{Result=$null};$dlg.FindName('Ok').Add_Click({$holder.Result=@($panel.Children | Where-Object {$_.IsChecked} | ForEach-Object {[string]$_.Content})[0];$dlg.DialogResult=$true})
 [void]$dlg.ShowDialog();return $holder.Result
}
function ShowLabelDialog($card) {
 $dlg=LoadWindow 'LabelDialog.xaml';ApplyPalette $dlg.Resources $script:state.Dark;$dlg.Owner=$window;$dlg.Add_SourceInitialized({SetTitleBar $dlg})
 $maker=$dlg.FindName('Maker');$model=$dlg.FindName('Model');$page=$dlg.FindName('Page');$result=$dlg.FindName('Result');$forget=$dlg.FindName('Forget')
 $orig=[string](Value $card 'OriginalName' $card.Name);$dlg.FindName('Intro').Text=('What is "'+$orig+'"? Watch Dudu checks what the device itself reports to confirm your label, and remembers it on this PC.')
 $ul=Value $card 'UserLabel' $null;if ($null -ne $ul) {$maker.Text=$ul.Maker;$model.Text=$ul.Model;$page.Text=[string]$ul.Url;$forget.Visibility='Visible';$result.Text=[string](Value $ul 'Evidence' '')}
 $holder=@{Result=$null;Forget=$false}
 $check={try {$l=New-DeviceWatchDeviceLabel -Card $card -Maker $maker.Text -Model $model.Text -Url $page.Text;$result.Foreground=$(if ($l.ModelConfirmed -or $l.MakerConfirmed) {$dlg.Resources['GoodBrush']} else {$dlg.Resources['WarnBrush']});$result.Text=$l.Evidence;return $l}catch{$result.Foreground=$dlg.Resources['WarnBrush'];$result.Text=$_.Exception.Message;return $null}}
 $dlg.FindName('CheckLabel').Add_Click({[void](& $check)})
 $dlg.FindName('Ok').Add_Click({$l=& $check;if ($null -ne $l) {$holder.Result=$l;$dlg.DialogResult=$true}})
 $forget.Add_Click({$holder.Forget=$true;$dlg.DialogResult=$true})
 [void]$dlg.ShowDialog();return $holder
}
function LabelsChanged {
 SaveSettings
 $t=@{};foreach ($l in @($script:settings.Labels)) {$t[[string]$l.Key]=$l}
 $script:state.Cards=@(Get-DeviceWatchPhysicalCards -Rows $script:state.Rows -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance -Labels $t);foreach ($card in $script:state.Cards) {Decorate $card};RebuildView;RebuildVirtual
}
$c.LabelDevice.Add_Click({$card=$c.Devices.SelectedItem;if ($null -eq $card -or $script:state.Busy) {return};$h=ShowLabelDialog $card;$key=Get-DWCardKey $card
 if ($h.Forget) {$script:settings.Labels=@($script:settings.Labels | Where-Object {$_.Key -ne $key});Write-DWActivity -Area 'labels' -Message 'Label forgotten';LabelsChanged;$c.Status.Text='Label forgotten.';return}
 if ($null -eq $h.Result) {return}
 $script:settings.Labels=@(@($script:settings.Labels | Where-Object {$_.Key -ne $key})+@($h.Result));Write-DWActivity -Area 'labels' -Message ('Label saved ('+$(if ($h.Result.ModelConfirmed) {'model confirmed'} elseif ($h.Result.MakerConfirmed) {'maker confirmed'} else {'not confirmed'})+')');LabelsChanged
 $c.Status.Text=('Saved. '+$h.Result.Evidence+' Run Check online on it to look for its official page.')})
# ---------------- start-up ----------------
$window.Dispatcher.Add_UnhandledException({param($sender,$e) Write-DWActivity -Area 'ui' -Level 'Error' -Message 'Unexpected error in the window; Watch Dudu kept running.' -ErrorRecord $e.Exception;$c.Status.Text='Something went wrong; Watch Dudu kept running. Diagnostics has the details.';$e.Handled=$true})
$window.Add_Closing({param($sender,$event) if ($script:state.Busy) {$event.Cancel=$true;$script:state.Closing=$true;$script:state.Progress.CancelRequested=$true;$c.Status.Text='Cancelling before closing...'} else {Write-DWActivity -Area 'session' -Message 'Watch Dudu closed'}})
switch ([string]$script:settings.Theme) {'Dark' {$c.ThemeDark.IsChecked=$true} 'Light' {$c.ThemeLight.IsChecked=$true} default {$c.ThemeSystem.IsChecked=$true}}
switch ([string]$script:settings.StatusFilter) {'Updates' {$c.FilterUpdates.IsChecked=$true} 'Unverified' {$c.FilterUnverified.IsChecked=$true} 'UpToDate' {$c.FilterUpToDate.IsChecked=$true} default {$c.FilterAll.IsChecked=$true}}
$c.HideCurrent.IsChecked=[bool]$script:settings.HideUpToDate;if ([string](Value $script:settings 'RunningGroupBy' 'Maker') -eq 'Type') {$c.RunningByType.IsChecked=$true} else {$c.RunningByMaker.IsChecked=$true};$c.DetailedLog.IsChecked=[bool]$script:settings.DetailedLog
ApplyTheme;$script:state.Loading=$false;RebuildSoftware;RebuildVirtual
if (@($script:settings.ManualDevices).Count -and -not $script:synthetic) {$script:state.Rows=@(Get-DeviceWatchManualDeviceRows -Devices @($script:settings.ManualDevices));RebuildCardsFromRows;$script:state.Result=$null;UpdateCounters}
if ($script:synthetic) {
 $demoResult=Get-DeviceWatchDemoResult
 # The classic demo has three Available, two Review and one NoOffer. Give the
 # physical preview an explicit synthetic Current case; do not change classic fixtures.
 $current=@($demoResult.Items | Where-Object Status -eq 'NoOffer')
 if ($current.Count -ne 1) {throw 'Physical demo expected exactly one synthetic no-offer row.'}
 $current[0].Status='Current';$current[0].Evidence='Current';$current[0].AvailableVersion=$current[0].InstalledVersion
 $current[0].StatusLabel='Synthetic current release';$current[0].MatchDetails='Demo only: synthetic installed and listed releases agree.'
 Set-DWProvenance $current[0] 'demo'   # G35: synthetic demo claims carry the demo provenance
 SetResult $demoResult
}
if ($SmokeTest) {
 if ($script:state.Cards.Count -ne 6 -or $c.Headline.Text -ne '3 updates available') {throw 'Physical UI smoke count failed.'};if (-not $script:state.Groups.ContainsKey('Up to date')) {throw 'Physical UI smoke: missing Up to date group.'};if (@($script:state.Cards | Where-Object Result -eq 'UpToDate').Count -ne 1) {throw 'Physical UI smoke: expected one current device.'};if ($script:state.Groups['Up to date'].IsExpanded) {throw 'Current devices must start collapsed.'}
 # 0.7.1: a search shows "Showing X of Y"; Open official source is enabled whenever any evidence line of the selected
 # card has an allowed official source, even when the selected line (a Windows built-in component) has none.
 $c.Search.Text='zz-no-such-device';RebuildView;if ($c.Summary.Text -notmatch '^Showing 0 of 6 devices') {throw ('Physical UI smoke: search total not shown: '+$c.Summary.Text)};$c.Search.Text='';RebuildView
 if ($c.Summary.Text -match '^Showing') {throw 'Physical UI smoke: search total shown without a search.'}
 foreach ($card in @($script:state.Visible)) {$c.Devices.SelectedItem=$card;Detail;$any=@(@($c.Evidence.Items) | Where-Object {AllowedEvidence $_}).Count -gt 0;if ($any -ne [bool]$c.Open.IsEnabled) {throw ('Physical UI smoke: Open official source enabled='+$c.Open.IsEnabled+' but allowed sources='+$any+' for '+$card.Name)}}
 if (@($script:state.Cards | Where-Object {$_.GroupLabel -match "Can't check"}).Count) {throw 'Physical UI smoke: old combined group label still used.'}
 $c.ByType.IsChecked=$true;RebuildView
 $gp=@($c.Devices.ItemsSource.GroupDescriptions)[0].PropertyName;if ($gp -ne 'TypeKey' -or $script:state.TypeGroups.Count -lt 1 -or $c.Devices.ItemsSource.Count -ne $script:state.Visible.Count) {throw ('Physical UI smoke: group by type failed ('+$gp+', '+$script:state.TypeGroups.Count+' types)')}
 $c.ByType.IsChecked=$false;RebuildView;if (@($c.Devices.ItemsSource.GroupDescriptions)[0].PropertyName -ne 'GroupKey') {throw 'Physical UI smoke: result grouping not restored.'}
 # 0.10: status filters, hide up to date, theme, tabs, Software tab and the version label.
 $all=$script:state.Visible.Count
 $c.FilterUpdates.IsChecked=$true;if ($script:state.Visible.Count -ne 3 -or @($script:state.Visible | Where-Object Result -ne 'UpdateAvailable').Count) {throw ('Physical UI smoke: Updates filter shows '+$script:state.Visible.Count)}
 $c.FilterUpToDate.IsChecked=$true;if ($script:state.Visible.Count -ne 1 -or $script:state.Visible[0].Result -ne 'UpToDate') {throw 'Physical UI smoke: Up to date filter.'}
 $c.FilterUnverified.IsChecked=$true;if (@($script:state.Visible | Where-Object Result -ne 'CantCheck').Count -or $script:state.Visible.Count -ne 2) {throw ('Physical UI smoke: Unable to verify filter shows '+$script:state.Visible.Count)}
 $c.FilterAll.IsChecked=$true;$c.HideCurrent.IsChecked=$true;if ($script:state.Visible.Count -ne ($all-1) -or @($script:state.Visible | Where-Object Result -eq 'UpToDate').Count) {throw 'Physical UI smoke: Hide up to date.'};$c.HideCurrent.IsChecked=$false
 if ($script:state.Visible.Count -ne $all) {throw 'Physical UI smoke: filters not restored.'}
 $light=[string]$window.Resources['BgBrush'].Color;$c.ThemeDark.IsChecked=$true;$dark=[string]$window.Resources['BgBrush'].Color;$res=[string]@($script:state.Cards | Where-Object Result -eq 'UpdateAvailable')[0].ResultColor.Color
 if ($dark -eq $light -or $dark -ne '#FF151A17' -or $res -ne '#FF79C69A') {throw ('Physical UI smoke: dark theme not applied ('+$light+' -> '+$dark+', result colour '+$res+')')};$c.ThemeLight.IsChecked=$true;if ([string]$window.Resources['BgBrush'].Color -ne '#FFF4F7F5') {throw 'Physical UI smoke: light theme not restored.'}
 $c.TabSoftware.IsChecked=$true;if ($c.SoftwarePage.Visibility -ne 'Visible' -or $c.DevicesPage.Visibility -ne 'Collapsed') {throw 'Physical UI smoke: Software tab.'}
 $script:state.Software=[pscustomobject]@{Items=@(Get-DeviceWatchSoftwareList -Installed @([pscustomobject]@{Name='Example Editor';Publisher='Example Ltd';Version='1.0';InstallLocation='';Scope='All users'},[pscustomobject]@{Name='Sample Player';Publisher='Sample';Version='2.0';InstallLocation='';Scope='All users'}) -Winget ([pscustomobject]@{Status='Ok';Rows=@([pscustomobject]@{Name='Example Editor';Id='Example.Editor';Installed='1.0';Available='1.2';Source='winget';Truncated=$false})}));WingetStatus='Ok';WingetMessage=''}
 RebuildSoftware;if (@($c.SoftwareList.ItemsSource).Count -ne 2 -or $c.SoftwareSummary.Text -notmatch '1 update') {throw ('Physical UI smoke: Software list ('+$c.SoftwareSummary.Text+')')};$c.SoftwareOnlyUpdates.IsChecked=$true;if (@($c.SoftwareList.ItemsSource).Count -ne 1) {throw 'Physical UI smoke: Software update filter.'}
 $c.TabDiagnostics.IsChecked=$true;if ($c.DiagnosticsPage.Visibility -ne 'Visible') {throw 'Physical UI smoke: Diagnostics tab.'};$c.TabDevices.IsChecked=$true
 if ($window.Title -notmatch '^Watch Dudu 0\.10' -or $window.Title -match '0\.9|0\.5') {throw ('Physical UI smoke: window title '+$window.Title)}
 # 0.10 round 19: software groups (runtimes start collapsed), What's running list, a label on a card, board-maker group.
 $script:state.Software=[pscustomobject]@{Items=@(Get-DeviceWatchSoftwareList -Installed @([pscustomobject]@{Name='Microsoft Visual C++ 2015-2022 Redistributable (x64)';Publisher='Microsoft Corporation';Version='14.40';InstallLocation='';Scope='All users'},[pscustomobject]@{Name='REAPER (x64)';Publisher='Cockos Incorporated';Version='7.0';InstallLocation='';Scope='All users'},[pscustomobject]@{Name='Example Tool';Publisher='Example';Version='1';InstallLocation='';Scope='All users'}) -Winget $null);WingetStatus='NotAsked';WingetMessage=''}
 $c.SoftwareOnlyUpdates.IsChecked=$false;RebuildSoftware;$sg=@($c.SoftwareList.ItemsSource.Groups | ForEach-Object {$_.Name.Title+'='+$_.Name.IsExpanded});$c.SoftwareList.SelectedItem=@($c.SoftwareList.ItemsSource)[0];if (@($c.SoftwareDetail.ItemsSource | Where-Object {$_.Title -eq 'Version and updates'}).Count -ne 1) {throw 'Physical UI smoke: software side panel.'}
 if (($sg -join ';') -ne 'Runtimes & components=False;Audio & music=True;Other=True') {throw ('Physical UI smoke: software groups '+($sg -join ';'))}
 $script:state.Running=[pscustomobject]@{Items=@([pscustomobject]@{Kind='Program';Name='Example Editor';Path='C:\Apps\Example\editor.exe';Maker='Example Ltd';Signature='Valid';Flags=@();Microsoft=$false;Count=2;MemoryMB=120},[pscustomobject]@{Kind='Startup';Name='OldHelper';Path='C:\Gone\helper.exe';Maker='Unknown maker';Signature='Missing';Flags=@('Missing file');Microsoft=$false;Where='Startup (this user)'},[pscustomobject]@{Kind='Program';Name='Host';Path='C:\Windows\System32\x.exe';Maker='Microsoft Windows';Signature='Valid';Flags=@();Microsoft=$true;Count=1;MemoryMB=5})}
 RebuildRunning;if (@($c.RunningList.ItemsSource).Count -ne 2 -or $c.RunningSummary.Text -notmatch '1 look wrong') {throw ('Physical UI smoke: running list ('+$c.RunningSummary.Text+')')};$c.RunningOnlyFlagged.IsChecked=$true;if (@($c.RunningList.ItemsSource).Count -ne 1) {throw 'Physical UI smoke: only flagged.'};$c.RunningOnlyFlagged.IsChecked=$false;$c.DevicesCollapseAll.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Primitives.ButtonBase]::ClickEvent)));if (@($script:state.Groups.Values | Where-Object {$_.IsExpanded}).Count) {throw 'Physical UI smoke: collapse all.'};$c.DevicesExpandAll.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Primitives.ButtonBase]::ClickEvent)));if (@($script:state.Groups.Values | Where-Object {-not $_.IsExpanded}).Count) {throw 'Physical UI smoke: expand all.'};$fl=@(@($c.RunningList.ItemsSource) | Where-Object {$_.FlagText})[0];$c.RunningList.SelectedItem=$fl;if ($c.RunningDetailName.Text -ne $fl.Name -or @($c.RunningDetail.ItemsSource).Count -lt 2 -or -not $c.RunningLookup.IsEnabled) {throw 'Physical UI smoke: running side panel.'};$c.RunningList.SelectedItem=$null;if ($c.RunningDetailName.Text -ne 'Select an item') {throw 'Physical UI smoke: running side panel reset.'};$c.GlobalSearch.Text='zz-no-such-thing';ApplyGlobalSearch;if (@($script:state.Visible).Count -ne 0 -or [int]$script:state.SoftwareShown -ne 0 -or [int]$script:state.RunningShown -ne 0 -or [string]$c.TabDevices.Content -ne 'Devices · 0 found') {throw ('Physical UI smoke: global search ('+[string]$c.TabDevices.Content+')')};$c.GlobalSearch.Text='';ApplyGlobalSearch;if ([string]$c.TabDevices.Content -ne 'Devices') {throw 'Physical UI smoke: global search reset.'};$full=FullReport;if ($full -notmatch '===== DEVICES =====' -or $full -notmatch '===== SOFTWARE =====' -or $full -notmatch '===== WHAT''S RUNNING =====' -or $full -notmatch '(?m)^- .+ \| ') {throw 'Physical UI smoke: export all.'};$rep=RunningReport;if ([string]$rep -notmatch '(?m)^- \[!\] ' -or [string]$rep -notmatch 'What''s running' -or [string]$rep -match '(?i)command line:') {throw 'Physical UI smoke: running report.'}
 $c.TabRunning.IsChecked=$true;if ($c.RunningPage.Visibility -ne 'Visible') {throw 'Physical UI smoke: What''s running tab.'};
 # Round 19b: the owner saw Collapse all / Expand all change nothing on screen. Check the drawn group headers, not
 # only the stored state: the window is shown off-screen for this check.
 $vis={param($root) $found=New-Object 'System.Collections.Generic.List[object]';$stack=New-Object 'System.Collections.Generic.Stack[object]';$stack.Push($root);while ($stack.Count) {$n=$stack.Pop();if ($n -is [Windows.Controls.Expander]) {$found.Add($n)};$cnt=[Windows.Media.VisualTreeHelper]::GetChildrenCount($n);for ($i=0;$i -lt $cnt;$i++) {$stack.Push([Windows.Media.VisualTreeHelper]::GetChild($n,$i))}};$found}
 $expChecked=0
 try {$window.WindowStartupLocation='Manual';$window.Left=-20000;$window.Top=-20000;$window.ShowActivated=$false;$window.Show();$window.UpdateLayout()
  $c.RunningCollapseAll.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Primitives.ButtonBase]::ClickEvent)));$window.UpdateLayout()
  $ex=@(& $vis $c.RunningList);$expChecked=$ex.Count;if (@($ex | Where-Object {$_.IsExpanded}).Count) {throw 'Physical UI smoke: Collapse all left a group open on screen.'}
  $c.RunningExpandAll.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Primitives.ButtonBase]::ClickEvent)));$window.UpdateLayout()
  $ex=@(& $vis $c.RunningList);if (@($ex | Where-Object {-not $_.IsExpanded}).Count) {throw 'Physical UI smoke: Expand all left a group closed on screen.'}
 } finally {try {$window.Hide()} catch {}}
 Write-Output ('PHYSICAL-SMOKE collapse/expand checked on screen: '+$expChecked+' group header(s)');if ($expChecked -lt 1) {throw 'Physical UI smoke: no group headers were drawn to check Collapse all.'}
$c.TabDevices.IsChecked=$true
 $lc=@($script:state.Cards | Where-Object Result -eq 'CantCheck')[0];$lt=@{};$lt[(Get-DWCardKey $lc)]=[pscustomobject]@{Key=(Get-DWCardKey $lc);Maker='Example';Model='EX100';Url='';ModelConfirmed=$false;MakerConfirmed=$false;Evidence='Not confirmed.';Date='2026-12-05'}
 $relabelled=@(Get-DeviceWatchPhysicalCards -Rows $script:state.Rows -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance -Labels $lt | Where-Object {$_.Name -eq 'Example EX100'})
 if ($relabelled.Count -ne 1 -or $relabelled[0].Reason -notmatch '^Identified by you \(not confirmed' -or $relabelled[0].Result -ne 'CantCheck') {throw 'Physical UI smoke: label not applied.'}
 $card=@($script:state.Cards | Where-Object Result -eq 'UpdateAvailable')[0];ToggleIgnore $card;if ($c.Headline.Text -ne '2 updates available') {throw 'Ignore count failed.'}
 $window.Close();Write-Output 'PASS: physical UI, update counts, collapsed groups and incremental Ignore';Write-Output 'PHYSICAL 0.7.1 SMOKE PASS';Write-Output ('PHYSICAL 0.10 SMOKE PASS (filters, hide up to date, dark/light theme, tabs, Software list and groups, What''s running, labels, title "'+$window.Title+'")');return
}
$benchSizes=@($BenchmarkRows -split '[,; ]+' | Where-Object {$_} | ForEach-Object {[int]$_})   # a string: -File cannot pass an array
if ($benchSizes.Count) {
 if (-not $Demo) {throw 'The benchmark runs only with -Demo (synthetic rows, no preference writes).'}
 # CLAUDE-AUTHORED benchmark of the physical view with synthetic rows only (no scan, no network).
 $report=New-Object 'System.Collections.Generic.List[object]'
 $template=@((Get-DeviceWatchDemoResult).Items)
 foreach ($size in $benchSizes) {
  $rows=@(for ($i=0;$i -lt $size;$i++) {$t=$template[$i % $template.Count].PSObject.Copy();$t.Id=('{0:x64}' -f $i).PadLeft(64,'0').Substring(0,64);$t.Name=('Synthetic device {0:D5}' -f $i);$t.Provider=('Vendor {0}' -f ($i % 41));$t.Status=@('Available','Review','NoOffer','Current')[$i % 4];if ($t.Status -eq 'Current') {$t.Evidence='Current';$t.AvailableVersion=$t.InstalledVersion};$t})
  foreach ($br in $rows) {if ($br.Status -in @('Available','Current')) {Set-DWProvenance $br 'demo'}}
  $script:state.Groups=@{};$script:state.Ignored=@{}
  $sw=[Diagnostics.Stopwatch]::StartNew();SetResult ([pscustomobject]@{Items=$rows;MakerFindings=@{};Specs=@()});$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Background);$sw.Stop();$display=$sw.Elapsed.TotalMilliseconds
  if ($script:state.Cards.Count -ne $size) {throw ('Benchmark: expected '+$size+' cards, got '+$script:state.Cards.Count)}
  $ign=@();for ($k=0;$k -lt 10;$k++) {$card=@($script:state.Visible)[0];$c.Devices.SelectedItem=$card;$sw.Restart();ToggleIgnore $card;$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Background);$sw.Stop();$ign+=$sw.Elapsed.TotalMilliseconds}
  $sw.Restart();$c.Search.Text='device 00';RebuildView;$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Background);$sw.Stop();$search=$sw.Elapsed.TotalMilliseconds
  $c.Search.Text='';RebuildView
  $sw.Restart();$c.Internal.IsChecked=-not [bool]$c.Internal.IsChecked;$window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Background);$sw.Stop();$filter=$sw.Elapsed.TotalMilliseconds
  $ignMedian=@($ign | Sort-Object)[[int][Math]::Floor($ign.Count/2)]
  $report.Add([pscustomobject]@{View='physical';Rows=$size;ResultDisplayMs=[Math]::Round($display,1);IgnoreToggleMedianMs=[Math]::Round($ignMedian,1);IgnoreToggleMaxMs=[Math]::Round((@($ign | Measure-Object -Maximum).Maximum),1);SearchRebuildMs=[Math]::Round($search,1);FilterToggleMs=[Math]::Round($filter,1);IgnoredCount=$script:state.Ignored.Count;Status='OK'})
 }
 $json=$report | ConvertTo-Json -Depth 3;if ($BenchmarkOut) {[IO.File]::WriteAllText($BenchmarkOut,$json)};$window.Close();Write-Output $json;return
}
try {[void]$window.ShowDialog()}finally{$timer.Stop();$searchTimer.Stop();$swTimer.Stop();$script:state.Rows=@();$script:state.Cards=@();$script:state.Makers=@{};Write-DWActivity -Area 'session' -Level 'Detail' -Message 'Window closed'}
