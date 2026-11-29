#requires -Version 5.1
[CmdletBinding()]
param([switch]$Demo,[switch]$SmokeTest,[switch]$InProcessWindowsUpdate,[string]$BenchmarkRows='',[string]$BenchmarkOut='')
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {throw 'Use Windows PowerShell -STA.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
if (-not ('DeviceWatch.PhysicalGroup' -as [type])) {Add-Type -TypeDefinition 'namespace DeviceWatch { public sealed class PhysicalGroup { public string Title {get;set;} public bool IsExpanded {get;set;} public override string ToString(){return Title;} } }'}
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.PhysicalApp.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Core.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Providers.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Makers.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.SourceRegistry.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.SourceMemory.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Knowledge.psm1')
Import-Module (Join-Path $PSScriptRoot 'src\DeviceWatch.Evidence.psm1')
[xml]$xaml=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui\PhysicalWindow.xaml'))
$xr=New-Object Xml.XmlNodeReader $xaml;try {$window=[Windows.Markup.XamlReader]::Load($xr)}finally {$xr.Close()}
$c=@{};foreach ($name in 'Headline','Summary','Online','Scan','Cancel','Specs','Search','Internal','ByType','Ignored','Devices','DetailName','DetailResult','Check','Ignore','Evidence','Open','Download','Remember','Forget','Progress','Status') {$c[$name]=$window.FindName($name);if (-not $c[$name]) {throw ('Missing control: '+$name)}}
$script:state=@{Rows=@();Makers=@{};Cards=@();Visible=$null;Groups=@{};TypeGroups=@{};Ignored=@{};Result=$null;Busy=$false;Async=$null;Worker=$null;Runspace=$null;Progress=$null;Mode='';Target=$null;Closing=$false}
$script:prefPath=Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\physical-preferences.json'
if (-not ($Demo -or $SmokeTest)) {foreach ($id in @((Read-DeviceWatchPreferences -Path $script:prefPath).IgnoredIds)) {$script:state.Ignored[$id]=$true}}
function Value($o,[string]$n,$default='') {if ($null -ne $o) {$p=$o.PSObject.Properties[$n];if ($p -and $null -ne $p.Value) {return $p.Value}};return $default}
function PreferenceId($card) {# Container/component namespace is included in stable digest; no raw identifier is persisted.
 $sha=[Security.Cryptography.SHA256]::Create();try {return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes([string]$card.Id)))).Replace('-','').ToLowerInvariant()}finally {$sha.Dispose()}
}
function IsIgnored($card) {return $script:state.Ignored.ContainsKey([string]$card.PreferenceKey)}
function IsVisible($card) {
 if ((IsIgnored $card) -ne [bool]$c.Ignored.IsChecked) {return $false}
 if ($card.Internal -and -not $c.Internal.IsChecked -and $card.Result -ne 'UpdateAvailable') {return $false}
 $q=$c.Search.Text.Trim();return (-not $q -or $card.SearchText.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0)
}
function SetNote($o,[string]$n,$v) {$p=$o.PSObject.Properties[$n];if ($p) {$p.Value=$v} else {$o.PSObject.Properties.Add([Management.Automation.PSNoteProperty]::new($n,$v))}}
function Decorate($card) {
 SetNote $card 'PreferenceKey' (PreferenceId $card)
 $g=$card.GroupLabel;if (-not $script:state.Groups.ContainsKey($g)) {$key=New-Object DeviceWatch.PhysicalGroup;$key.Title=$g;$key.IsExpanded=($g -eq 'Updates available');$script:state.Groups[$g]=$key}
 SetNote $card 'GroupKey' $script:state.Groups[$g]
 $t=[string](Value $card 'TypeLabel' 'Other devices');if (-not $script:state.TypeGroups.ContainsKey($t)) {$tk=New-Object DeviceWatch.PhysicalGroup;$tk.Title=$t;$tk.IsExpanded=$true;$script:state.TypeGroups[$t]=$tk}
 SetNote $card 'TypeKey' $script:state.TypeGroups[$t]
 SetNote $card 'ResultColor' $(if ($card.Result -eq 'UpdateAvailable') {'#346B50'} elseif ($card.Result -eq 'UpToDate') {'#65766C'} else {'#8A6427'})
 SetNote $card 'UpdateVisibility' $(if ($card.Result -eq 'UpdateAvailable') {'Visible'} else {'Collapsed'})
 $s=[string]$card.Reason;if ($s.Length -gt 180) {$s=$s.Substring(0,177)+'...'};SetNote $card 'ShortReason' $s
}
function UpdateCounters {
 $active=0;$updates=0;$current=0;$possible=0;$unknown=0;$unsupported=0;$offline=0
 $ign=$script:state.Ignored
 foreach ($card in $script:state.Cards) {if ($ign.ContainsKey([string]$card.PreferenceKey)) {continue};if ($card.ConnectionState -eq 'Disconnected') {$offline++;continue};if ($card.Counted) {$active++;if ($card.Result -eq 'UpToDate') {$current++} elseif ($card.Result -eq 'Unsupported') {$unsupported++} elseif ($card.Result -ne 'UpdateAvailable') {if ($card.GroupLabel -eq 'Possible updates') {$possible++} else {$unknown++}}};if ($card.Result -eq 'UpdateAvailable') {$updates++}}
 $c.Headline.Text=if ($null -eq $script:state.Result) {'Check your PC for updates'} else {"$updates updates available"}
 $parts=@("$active physical devices","$current up to date","$possible possible updates","$unknown unable to verify");if ($unsupported) {$parts+="$unsupported not supported"};$parts+="$offline disconnected"
 # 0.7.1: while a search is active the list is filtered, so say how many of the devices are shown.
 if ($c.Search.Text.Trim() -and $null -ne $script:state.Visible) {$parts=@('Showing '+$script:state.Visible.Count+' of '+@($script:state.Cards | Where-Object { -not $ign.ContainsKey([string]$_.PreferenceKey) }).Count+' devices matching "'+$c.Search.Text.Trim()+'"')+$parts}
 $c.Summary.Text=($parts -join ' · ')
}
function SetBusy([bool]$busy) {$script:state.Busy=$busy;$c.Scan.IsEnabled=-not $busy;$c.Cancel.IsEnabled=$busy;$c.Online.IsEnabled=-not $busy;$c.Progress.Visibility=if ($busy) {'Visible'} else {'Collapsed'};$c.Check.IsEnabled=(-not $busy -and $null -ne $c.Devices.SelectedItem -and -not ($Demo -or $SmokeTest));$c.Ignore.IsEnabled=(-not $busy -and $null -ne $c.Devices.SelectedItem)}
function AllowedLink([string]$url) {return ((Test-DeviceWatchMakerLink $url) -or (Test-DeviceWatchActionTarget $url) -or $url -ceq 'ms-settings:bluetooth')}
function AllowedEvidence($e) {if ($null -eq $e) {return $false};$u=[string]$e.Url;if (AllowedLink $u) {return $true};$m=[string](Value $e 'OfficialMaker' '');if ($m -and (Test-DWOfficialSource $m $u)) {return $true};$d=@(Value $e 'OfficialDomains' @());return ($d.Count -gt 0 -and (Test-DWKnowledgeOfficialUrl ([pscustomobject]@{Domains=$d}) $u))}
function MakeEvidence($f) {
 $r=$f.Row;$src=[string](Value $r 'SourceName');$installed=[string](Value $r 'InstalledVersion');$published=[string](Value $r 'AvailableVersion')
 if ($installed -match '^10\.0\.\d+' -and [string](Value $r 'Provider') -match '^Microsoft') {$installed='Windows built-in driver (not firmware)'}
 $checked=[string](Value $r 'CheckedAt');if ($checked) {$checked='Evidence time (source-specific; may be local or previous scan): '+$checked}
 [pscustomobject]@{Title=([string](Value $r 'Name' 'Component')+' · '+$f.Scope+' · '+$f.Evidence);Version=('Installed: '+$installed+' | Listed: '+$published);Reason=($f.Reason+' '+[string](Value $r 'ReleaseNotes'));Checked=$checked;Url=[string](Value $r 'ActionTarget');DownloadUrl=[string](Value $r 'DownloadUrl');Sha=[string](Value $r 'DownloadSha256');Signer=[string](Value $r 'DownloadSigner');OfficialMaker=[string](Value $r 'OfficialMaker' '');OfficialDomains=@(Value $r 'OfficialDomains' @());Record=(Value $r 'SourceRecord' $null);Result=$f.Result;Source=$src}
}
# 0.7.1: the selected evidence line may be a component with no source of its own (a Windows built-in driver); the
# button then opens the device's own official source (first allowed one in the card's evidence), if it has one.
function SourceEvidence {$e=$c.Evidence.SelectedItem;if (AllowedEvidence $e) {return $e};foreach ($x in @($c.Evidence.Items)) {if (AllowedEvidence $x) {return $x}};return $null}
function RefreshEvidenceButtons {
 $e=$c.Evidence.SelectedItem;$src=SourceEvidence;$c.Open.IsEnabled=($null -ne $src);$c.Open.ToolTip=if ($null -ne $src) {[string]$src.Url} else {'No official source is known for this device.'}
 $vis=if ($null -ne $e -and $null -ne (Value $e 'Record' $null) -and -not ($Demo -or $SmokeTest)) {'Visible'} else {'Collapsed'};$c.Remember.Visibility=$vis;$c.Forget.Visibility=$vis
 # Download remains unavailable in the candidate pending the actual Windows end-to-end gate.
 $c.Download.Visibility='Collapsed'
}
function Detail {
 $card=$c.Devices.SelectedItem
 if ($null -eq $card) {$c.DetailName.Text='Select a device';$c.DetailResult.Text='';$c.Evidence.ItemsSource=$null;$c.Check.IsEnabled=$false;$c.Ignore.IsEnabled=$false;RefreshEvidenceButtons;return}
 $c.DetailName.Text=$card.Name;$c.DetailResult.Text=$card.ResultLabel+' — '+$card.Reason
 $findings=@($card.Findings | Sort-Object @{Expression={if ($_.Result -eq 'UpdateAvailable') {0} elseif ($_.ComponentId -like 'maker:*') {1} else {2}}})
 $evidence=@($findings | ForEach-Object {MakeEvidence $_});if ($card.ConnectionState -eq 'Disconnected') {$evidence=@([pscustomobject]@{Title='Bluetooth pairing';Version='Not connected';Reason='Manage or remove old pairings in Windows Bluetooth settings.';Checked='';Url='ms-settings:bluetooth';DownloadUrl='';Sha='';Signer='';Result='CantCheck';Source='Windows'})+$evidence};$c.Evidence.ItemsSource=$evidence
 if ($c.Evidence.Items.Count) {$c.Evidence.SelectedIndex=0}
 $c.Check.IsEnabled=(-not $script:state.Busy -and -not ($Demo -or $SmokeTest) -and $card.ConnectionState -ne 'Disconnected');$c.Ignore.IsEnabled=-not $script:state.Busy;$c.Ignore.Content=if (IsIgnored $card) {'Restore'} else {'Ignore'};RefreshEvidenceButtons
}
function FindScroll { $q=New-Object 'System.Collections.Generic.Queue[System.Windows.DependencyObject]';$q.Enqueue($c.Devices);while ($q.Count) {$node=$q.Dequeue();if ($node -is [System.Windows.Controls.ScrollViewer]) {return $node};for ($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($node);$i++) {$q.Enqueue([Windows.Media.VisualTreeHelper]::GetChild($node,$i))}};return $null }
function RebuildView {
 $id=[string](Value $c.Devices.SelectedItem 'Id');$scroll=FindScroll;$offset=if ($scroll) {$scroll.VerticalOffset}else{0}
 $visible=New-Object 'System.Collections.ObjectModel.ObservableCollection[object]'
 # Workstream A: group by result (default) or by device type; within a type, results keep their order.
 $byType=[bool]$c.ByType.IsChecked
 $sorted=if ($byType) {@($script:state.Cards | Sort-Object TypeLabel,GroupOrder,Name)} else {@($script:state.Cards | Sort-Object GroupOrder,Name)}
 foreach ($card in $sorted) {if (IsVisible $card) {$visible.Add($card)}}
 $script:state.Visible=$visible;$view=[Windows.Data.ListCollectionView]::new($visible);$view.GroupDescriptions.Add([Windows.Data.PropertyGroupDescription]::new($(if ($byType) {'TypeKey'} else {'GroupKey'})));$c.Devices.ItemsSource=$view
 $match=@($visible | Where-Object Id -eq $id | Select-Object -First 1);if ($match.Count) {$c.Devices.SelectedItem=$match[0]} elseif ($visible.Count) {$c.Devices.SelectedIndex=0}
 if ($scroll -and $offset -gt 0) {$restore={$scroll.ScrollToVerticalOffset($offset)}.GetNewClosure();[void]$c.Devices.Dispatcher.BeginInvoke([Action]$restore,[Windows.Threading.DispatcherPriority]::Loaded)}
 UpdateCounters;Detail
}
function SetResult($r) {
 $script:state.Result=$r;$script:state.Rows=@($r.Items);$script:state.Makers=Value $r 'MakerFindings' @{};$script:state.Cards=@(Get-DeviceWatchPhysicalCards -Rows $script:state.Rows -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance);foreach ($card in $script:state.Cards) {Decorate $card};RebuildView
}
function OpenEvidence { $e=SourceEvidence;if ($null -ne $e -and (AllowedEvidence $e)) {Start-Process -FilePath ([string]$e.Url)} }
function RememberEvidence([switch]$Forget) { $e=$c.Evidence.SelectedItem;$p=Value $e 'Record' $null;if ($null -eq $p) {return}
 # Optional correction only: pages are remembered automatically once verified.
 try {Confirm-DeviceWatchSource -Record $p -Forget:$Forget;$e.Record=$null;$c.Status.Text=$(if ($Forget) {'Forgot this page. DeviceWatch will look for the right one on the next check.'} else {'Marked as the right official page for this device.'})} catch {$c.Status.Text='The remembered page could not be changed.'};RefreshEvidenceButtons }
function StartWorker([string]$mode,[scriptblock]$work,[object[]]$argsList) {
 if ($script:state.Busy) {return};$script:state.Progress=[hashtable]::Synchronized(@{CancelRequested=$false;Phase='Starting...';Percent=0});$script:state.Mode=$mode;SetBusy $true
 try {$rs=[RunspaceFactory]::CreateRunspace();$script:state.Runspace=$rs;$rs.ApartmentState='MTA';$rs.Open();$ps=[PowerShell]::Create();$script:state.Worker=$ps;$ps.Runspace=$rs;[void]$ps.AddScript($work.ToString());foreach ($a in $argsList) {[void]$ps.AddArgument($a)};[void]$ps.AddArgument($script:state.Progress);$script:state.Async=$ps.BeginInvoke();$timer.Start()}
 catch {if ($script:state.Worker) {$script:state.Worker.Dispose()};if ($script:state.Runspace) {$script:state.Runspace.Dispose()};$script:state.Worker=$null;$script:state.Runspace=$null;$script:state.Async=$null;SetBusy $false;$c.Status.Text='Could not start the check.'}
}
$modulePath=Join-Path $PSScriptRoot 'src\DeviceWatch.PhysicalApp.psm1'
$timer=New-Object Windows.Threading.DispatcherTimer;$timer.Interval=[TimeSpan]::FromMilliseconds(200)
$timer.Add_Tick({if (-not $script:state.Busy) {return};$c.Status.Text=[string]$script:state.Progress.Phase;$c.Progress.Value=[Math]::Max(0,[Math]::Min(100,[double]$script:state.Progress.Percent));if (-not $script:state.Async.IsCompleted) {return};$timer.Stop()
 try {$res=@($script:state.Worker.EndInvoke($script:state.Async));if (-not $res.Count) {throw 'No result'};$r=$res[-1]
  if ($script:state.Mode -eq 'scan') {if (-not $r.Cancelled -or $null -eq $script:state.Result) {SetResult $r};$c.Status.Text=if ($r.Cancelled) {'Scan cancelled; results may be incomplete.'} else {'Scan complete. Open a device to see the sources checked.'}}
  elseif ($r.Checked) {$old=$script:state.Target;$ids=@($old.Components | ForEach-Object {$_.Id});$script:state.Rows=@($script:state.Rows | Where-Object {$_.Id -notin $ids})+@($r.Rows);if ($r.Maker) {$script:state.Makers[$old.Id]=$r.Maker};$new=@(Get-DeviceWatchPhysicalCards -Rows @($r.Rows) -MakerFindings $script:state.Makers -ShowInternal -EnforceProvenance);if ($new.Count -eq 1 -and $new[0].Id -eq $old.Id) {$card=$new[0];Decorate $card;$script:state.Cards=@($script:state.Cards | ForEach-Object {if ($_.Id -eq $old.Id) {$card}else{$_}});RebuildView}else{throw 'Physical identity changed; rescan needed.'};$c.Status.Text=(@($r.Notices) -join ' ')}else{$c.Status.Text=(@($r.Notices) -join ' ')}
 }catch{$c.Status.Text='Check could not complete. Previous displayed results have been retained.'}finally{$script:state.Worker.Dispose();$script:state.Runspace.Dispose();$script:state.Worker=$null;$script:state.Runspace=$null;$script:state.Async=$null;SetBusy $false;Detail;if ($script:state.Closing) {$window.Close()}}
})
$c.Scan.Add_Click({if ($Demo -or $SmokeTest) {return};StartWorker 'scan' {param($path,$online,$inproc,$progress) Import-Module $path -Force;Get-DeviceWatchPhysicalScan -Online:$online -ProgressState $progress -InProcessWindowsUpdate:$inproc} @($modulePath,[bool]$c.Online.IsChecked,[bool]$InProcessWindowsUpdate)})
$c.Cancel.Add_Click({if ($script:state.Busy) {$script:state.Progress.CancelRequested=$true;$c.Cancel.IsEnabled=$false;$c.Status.Text='Cancelling...'}})
$c.Check.Add_Click({$card=$c.Devices.SelectedItem;if ($null -eq $card -or $script:state.Busy) {return};$script:state.Target=$card;StartWorker 'item' {param($path,$target,$maker,$product,$progress) Import-Module $path -Force;Invoke-DeviceWatchPhysicalCardCheck -Card $target -BoardMaker $maker -BoardProduct $product -ProgressState $progress} @($modulePath,$card,[string](Value $script:state.Result 'BoardMaker'),[string](Value $script:state.Result 'BoardProduct'))})
$c.Devices.Add_SelectionChanged({Detail});$c.Evidence.Add_SelectionChanged({RefreshEvidenceButtons});$c.Open.Add_Click({OpenEvidence});$c.Remember.Add_Click({RememberEvidence});$c.Forget.Add_Click({RememberEvidence -Forget})
$c.Devices.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,[Windows.RoutedEventHandler]{param($sender,$event) $b=$event.OriginalSource;if ($b -is [Windows.Controls.Button] -and $b.Tag -and $b.Content -eq 'Update') {$c.Devices.SelectedItem=$b.Tag;Detail;if (@($b.Tag.Actions).Count -eq 1) {OpenEvidence};$event.Handled=$true}})
function ToggleIgnore($card) {if ($null -eq $card) {return};$id=[string]$card.PreferenceKey;if ($script:state.Ignored.ContainsKey($id)) {$script:state.Ignored.Remove($id)}else{$script:state.Ignored[$id]=$true};if ($script:state.Visible.Contains($card)) {$script:state.Visible.Remove($card) | Out-Null};UpdateCounters;Detail;if (-not ($Demo -or $SmokeTest)) {try {Write-DeviceWatchPreferences -Path $script:prefPath -IgnoredIds @($script:state.Ignored.Keys)}catch{$c.Status.Text='Ignore preference kept for this session; could not save.'}}}
$c.Ignore.Add_Click({ToggleIgnore $c.Devices.SelectedItem})
$c.ByType.Add_Checked({RebuildView});$c.ByType.Add_Unchecked({RebuildView});$c.Internal.Add_Checked({RebuildView});$c.Internal.Add_Unchecked({RebuildView});$c.Ignored.Add_Checked({RebuildView});$c.Ignored.Add_Unchecked({RebuildView})
$searchTimer=New-Object Windows.Threading.DispatcherTimer;$searchTimer.Interval=[TimeSpan]::FromMilliseconds(200);$searchTimer.Add_Tick({$searchTimer.Stop();RebuildView});$c.Search.Add_TextChanged({$searchTimer.Stop();$searchTimer.Start()})
$c.Specs.Add_Click({$items=@(Value $script:state.Result 'Specs' @());$message=if ($items.Count) {(@($items | ForEach-Object {$_.Label+': '+$_.Value}) -join "`n")} else {'Scan first to read PC specifications.'};[void][Windows.MessageBox]::Show($window,$message,'PC specifications')})
$window.Add_Closing({param($sender,$event) if ($script:state.Busy) {$event.Cancel=$true;$script:state.Closing=$true;$script:state.Progress.CancelRequested=$true;$c.Status.Text='Cancelling before closing...'}})
if ($Demo -or $SmokeTest) {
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
if ($SmokeTest) {if ($script:state.Cards.Count -ne 6 -or $c.Headline.Text -ne '3 updates available') {throw 'Physical UI smoke count failed.'};if (-not $script:state.Groups.ContainsKey('Up to date')) {throw 'Physical UI smoke: missing Up to date group.'};if (@($script:state.Cards | Where-Object Result -eq 'UpToDate').Count -ne 1) {throw 'Physical UI smoke: expected one current device.'};if ($script:state.Groups['Up to date'].IsExpanded) {throw 'Current devices must start collapsed.'};$card=@($script:state.Cards | Where-Object Result -eq 'UpdateAvailable')[0];ToggleIgnore $card;if ($c.Headline.Text -ne '2 updates available') {throw 'Ignore count failed.'};$window.Close();Write-Output 'PASS: physical UI, update counts, collapsed groups and incremental Ignore';return}
if ($SmokeTest) {
 # 0.7.1: a search shows "Showing X of Y"; Open official source is enabled whenever any evidence line of the selected
 # card has an allowed official source, even when the selected line (a Windows built-in component) has none.
 $c.Search.Text='zz-no-such-device';RebuildView;if ($c.Summary.Text -notmatch '^Showing 0 of 6 devices') {throw ('Physical UI smoke: search total not shown: '+$c.Summary.Text)};$c.Search.Text='';RebuildView
 if ($c.Summary.Text -match '^Showing') {throw 'Physical UI smoke: search total shown without a search.'}
 foreach ($card in @($script:state.Visible)) {$c.Devices.SelectedItem=$card;Detail;$any=@(@($c.Evidence.Items) | Where-Object {AllowedEvidence $_}).Count -gt 0;if ($any -ne [bool]$c.Open.IsEnabled) {throw ('Physical UI smoke: Open official source enabled='+$c.Open.IsEnabled+' but allowed sources='+$any+' for '+$card.Name)}}
 if (@($script:state.Cards | Where-Object {$_.GroupLabel -match "Can't check"}).Count) {throw 'Physical UI smoke: old combined group label still used.'}
 $c.ByType.IsChecked=$true;RebuildView
 $gp=@($c.Devices.ItemsSource.GroupDescriptions)[0].PropertyName;if ($gp -ne 'TypeKey' -or $script:state.TypeGroups.Count -lt 1 -or $c.Devices.ItemsSource.Count -ne $script:state.Visible.Count) {throw ('Physical UI smoke: group by type failed ('+$gp+', '+$script:state.TypeGroups.Count+' types)')}
 $c.ByType.IsChecked=$false;RebuildView;if (@($c.Devices.ItemsSource.GroupDescriptions)[0].PropertyName -ne 'GroupKey') {throw 'Physical UI smoke: result grouping not restored.'}
 Write-Output 'PHYSICAL 0.7.1 SMOKE PASS'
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
try {[void]$window.ShowDialog()}finally{$timer.Stop();$searchTimer.Stop();$script:state.Rows=@();$script:state.Cards=@();$script:state.Makers=@{}}
