# 0.6 physical-device presentation layer. The existing scanner remains the source of component evidence.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Core.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Physical.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Makers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Providers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceMemory.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceRegistry.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ProviderPipeline.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Evidence.psm1')   # Workstream F: final claim gate
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Classify.psm1')   # 0.10: Windows parts, virtual drivers, included drivers
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Settings.psm1')   # 0.10: devices added by hand
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Labels.psm1')   # 0.10: "This is..." labels
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')
function Get-DWPV($Object,[string]$Name,$Default=$null) {
 if ($null -ne $Object) { $p=$Object.PSObject.Properties[$Name];if ($p -and $null -ne $p.Value) {return $p.Value} };return $Default
}
function Get-DWPhysicalLabels($Card) {
 # The card summary never exposes a Windows placeholder version as a maker version.
 # 0.7.1: distinct groups. "Possible update" = unable to verify, but a source lists a newer release whose fit for this
 # exact device is not confirmed. "Unable to verify" (no conclusive source) is never shown as "not supported".
 $possible=($Card.Result -eq 'CantCheck' -and @(@($Card.Findings) | Where-Object { $null -ne $_ -and [string](Get-DWPV $_ 'Evidence' '') -eq 'Possible' }).Count -gt 0)
 $label=switch ($Card.Result) {UpdateAvailable {'Update available'};UpToDate {'Up to date'};Unsupported {'Not supported by the maker'};default {if ($possible) {'Possible update'} else {'Unable to verify'}}}
 $group=switch ($Card.Result) {UpdateAvailable {'Updates available'};UpToDate {'Up to date'};Unsupported {'Not supported'};default {if ($possible) {'Possible updates'} else {'Unable to verify'}}}
 if ($Card.ConnectionState -eq 'Disconnected') {$label='Not connected';$group='Not connected'}
 elseif ($Card.Internal) {$group='Windows internal components';if ($Card.Result -eq 'UpdateAvailable') {$group='Updates available'}}
 # 0.10: presentation categories (Classify module). Findings and results are unchanged; only labels, grouping and
 # whether the card counts towards "unable to verify" change. A confirmed update always stays in "Updates available".
 $category=Get-DWCardCategory $Card
 $isOffline=($Card.ConnectionState -eq 'Disconnected')
 if (-not $isOffline -and $Card.Result -ne 'UpdateAvailable') {
  switch ($category) {
   'WindowsBuiltin' {$Card.Internal=$true;$Card.Counted=$false;$group='Windows internal components';$label='Part of Windows';$Card.Reason='Part of Windows itself, with no separate hardware or maker. Windows Update keeps it current, so there is nothing separate to check.'}
   'Virtual' {$Card.Counted=$false;$group='Virtual drivers';$label='Installed by a program';$Card.Reason='A virtual driver that a program installed; there is no hardware behind it. It is updated together with the program that installed it (see the Software tab). '+[string]$Card.Reason}
   'Included' {$Card.Counted=$false;$group='Included with another driver';$label='Included with the graphics driver';$Card.Reason='Installed and updated together with the NVIDIA graphics driver: updating the graphics driver updates this too, so it has no separate check. See the graphics card for the driver result.'}
   'UsbNetworkLink' {$Card.Internal=$true;$Card.Counted=$false;$group='Windows internal components';$label='USB network link';$Card.Reason='A network connection over USB, made by a device such as an RME M-series unit or a phone sharing its connection. It runs on Windows'' own driver, so there is nothing separate to update.'}
   'OnboardAudio' {if ($Card.Result -eq 'CantCheck') {$Card.Reason=('Motherboard sound chip. Realtek does not publish this driver for home users: your motherboard or PC maker supplies it, so their support page is the source to check. '+[string]$Card.Reason).Trim()}}
  }
 }
 # 0.10: a card whose drivers are all the newest the board maker publishes (ASUS), but which the 0.6 rule (B1) does not
 # call "up to date" because the Microsoft Update Catalog could not rule out a newer one. Shown as such; not a claim.
 if (-not $isOffline -and $Card.Result -eq 'CantCheck' -and $category -in @('Device','OnboardAudio')) {
  $rel=@(@($Card.Components) | Where-Object { $null -ne $_ -and -not (Test-DWInternalComponent $_) -and [string](Get-DWPV $_ 'Kind' '') -ne 'utility' })
  if ($rel.Count -and @($rel | Where-Object { -not [bool](Get-DWPV $_ 'BoardLatest' $false) }).Count -eq 0) {$group='Latest from your board maker';$label='Latest from your board maker';$Card.Reason=('The installed driver is the newest your board maker publishes for this exact device. It is not called "up to date" because the Microsoft Update Catalog could not show that nothing newer exists elsewhere. '+[string]$Card.Reason).Trim()}
 }
 if ($isOffline) {$group='Old or disconnected devices'
  $days=@(@($Card.Components) | ForEach-Object { Get-DWPV $_ 'LastConnectedDays' $null } | Where-Object { $null -ne $_ } | Sort-Object)
  if ($days.Count) {$lastDate=@(@($Card.Components) | ForEach-Object { [string](Get-DWPV $_ 'LastConnected' '') } | Where-Object { $_ } | Sort-Object -Descending)[0];$Card.Reason=('Not connected for '+$days[0]+' days (last connected '+$lastDate+'). If you no longer have it, remove the pairing in Windows Bluetooth settings.')}
 }
 $order=switch ($group) {'Updates available' {0};'Up to date' {1};'Possible updates' {2};'Unable to verify' {3};'Not supported' {4};'Latest from your board maker' {3};'Included with another driver' {5};'Old or disconnected devices' {6};'Virtual drivers' {7};default {8}}
 # Workstream A: optional grouping by device type, from the lead component's Windows device class.
 $lead=@(@($Card.Components) | Where-Object { $null -ne $_ -and -not (Test-DWInternalComponent $_) } | Select-Object -First 1);if (-not $lead.Count) {$lead=@(@($Card.Components) | Select-Object -First 1)}
 $cls=if ($lead.Count) {[string](Get-DWPV $lead[0] 'PnpClass' '')} else {''};$kind=if ($lead.Count) {[string](Get-DWPV $lead[0] 'Kind' '')} else {''}
 $type=if ($kind -eq 'utility') {'Software'} else {switch -Regex ($cls) {'^Monitor$' {'Monitors'};'^Display$' {'Graphics'};'^(Media|AudioEndpoint|MEDIA)$' {'Audio and media'};'^(Camera|Image)$' {'Cameras'};'^(Keyboard|Mouse|HIDClass)$' {'Keyboards, mice and controllers'};'^Net' {'Network'};'^(DiskDrive|SCSIAdapter|HDC|Storage|Volume)' {'Storage'};'^Bluetooth$' {'Bluetooth'};'^USB' {'USB devices'};'^(Firmware|System|Processor|Computer|SoftwareComponent|SoftwareDevice)$' {'System and firmware'};'^Printer' {'Printers'};default {'Other devices'}}}
 # Direct note properties: Add-Member costs about a millisecond per call, which matters at 1,000 cards.
 foreach ($pair in @(@('TypeLabel',$type),@('ResultLabel',$label),@('GroupLabel',$group),@('GroupOrder',$order),@('Category',$category),@('SearchText',((@($Card.Name,$Card.Reason,[string](Get-DWPV $Card 'OriginalName' ''))+@($Card.Components | ForEach-Object { $_.Name })) -join ' ')))) {
  $p=$Card.PSObject.Properties[$pair[0]];if ($p) {$p.Value=$pair[1]} else {$Card.PSObject.Properties.Add([Management.Automation.PSNoteProperty]::new($pair[0],$pair[1]))}
 }
 return $Card
}
function ConvertTo-DWPhysicalFinding {
 param($Finding)
 $action=[string]$Finding.SourceUrl
 $status=switch ($Finding.Result) {UpdateAvailable {'Available'};UpToDate {'Current'};default {'Review'}}
 $row=[pscustomobject]@{Name=($Finding.Product+' '+$Finding.Scope);Kind='utility';Provider=$Finding.Product;InstalledVersion=$Finding.Installed;AvailableVersion=$Finding.Published;Status=$status;Evidence=$Finding.Evidence;SourceName=$Finding.Product;ActionTarget=$action;ActionLabel='Open official publisher page';SourceUrl=$action;MatchDetails=($Finding.Reason+' '+$Finding.UpdateMethod);ReleaseNotes=$Finding.SourceDate;CheckedAt=[datetime]::UtcNow.ToString('o');VersionScope=$Finding.Scope;OfficialMaker=[string](Get-DWPV $Finding 'OfficialMaker' '');SourceRecord=(Get-DWPV $Finding 'Record' $null)}
 [pscustomobject]@{ComponentId=('maker:'+ $Finding.Product+':'+$Finding.Scope);Scope=$Finding.Scope;Result=$Finding.Result;Evidence=$Finding.Evidence;Reason=$row.MatchDetails;Row=$row}
}
function Add-DWPhysicalMakerFinding {
 param($Card,$Finding)
 if ($null -eq $Finding) {return $Card}
 $m=ConvertTo-DWPhysicalFinding $Finding
 $Card.Findings=@($Card.Findings)+@($m)
 if ($Card.ConnectionState -eq 'Disconnected') {return $Card}
 # Preserve WUA offers and manufacturer actions as independent records. An app release cannot establish device firmware.
 if ($m.Result -eq 'UpdateAvailable') { $Card.Actions=@($Card.Actions)+@($m);$Card.Result='UpdateAvailable' }
 if ($Card.Actions.Count -gt 0) {
  $Card.Reason=([string]$Card.Actions.Count+' confirmed component update(s). '+$m.Reason).Trim()
 } else {
  $Card.Result='CantCheck'
  $versionText=if ($Finding.Installed -and $Finding.Published) {(' Installed '+$Finding.Scope+': '+$Finding.Installed+'; published: '+$Finding.Published+'.')} elseif ($Finding.Published) {(' Published '+$Finding.Scope+': '+$Finding.Published+'.')} else {''}
  $Card.Reason=($m.Reason+$versionText).Trim()
  if ($m.Result -eq 'UpToDate') { $Card.Reason=($Finding.Scope+' is up to date. Device firmware is not verified. '+$m.Reason+$versionText).Trim() }
 }
 return $Card
}
function Get-DWLabelTable {
 # 0.10: the owner's "This is..." labels by local device key (none in tests and replays: no settings file there).
 $t=@{};try {foreach ($l in @((Get-DeviceWatchSettings).Labels)) {$t[[string]$l.Key]=$l}} catch {};return $t
}
function Get-DeviceWatchPhysicalCards {
 [CmdletBinding()]
 param([object[]]$Rows=@(),[hashtable]$MakerFindings=@{},[switch]$ShowInternal,[switch]$EnforceProvenance,[hashtable]$Labels=$null)
 if ($null -eq $Labels) {$Labels=Get-DWLabelTable}   # @{}: an @() default cannot bind to [hashtable] (found by the replay)
 # Workstream F / G35: no row or finding may carry a claim its evidence cannot support. Every production path passes
 # -EnforceProvenance, so a claim also needs a validated provenance from a registered 0.6 provider or Windows Update.
 [void](Invoke-DWClaimGate -Rows $Rows -Findings $MakerFindings -RequireProvenance:$EnforceProvenance)
 foreach ($card in @(ConvertTo-DeviceWatchPhysicalView -Rows $Rows -ShowInternal:$ShowInternal)) {
  if ($MakerFindings.ContainsKey($card.Id)) {$card=Add-DWPhysicalMakerFinding $card $MakerFindings[$card.Id]}
  if ($Labels.Count) {Set-DWCardLabel $card $Labels}
  Get-DWPhysicalLabels $card
 }
}
function Get-DeviceWatchPhysicalScan {
 [CmdletBinding()]
 param([switch]$Online,[hashtable]$ProgressState=@{},[switch]$InProcessWindowsUpdate)
 if (-not $ProgressState.ContainsKey('CancelRequested')) {$ProgressState.CancelRequested=$false}
 $base=Get-DeviceWatchScan -Online:$Online -ProgressState $ProgressState -PreserveComponents -InProcessWindowsUpdate:$InProcessWindowsUpdate
 $makers=@{}
 $cards=@(Get-DeviceWatchPhysicalCards -Rows @($base.Items) -ShowInternal)
 if ($Online -and -not $ProgressState.CancelRequested) {
  # CLAUDE: the same physical-stage pipeline the acceptance replay runs (makers, ASUS board drivers, discovery).
  $ctx=New-DeviceWatchCheckContext -ProgressState $ProgressState -BoardMaker ([string](Get-DWPV $base 'BoardMaker' '')) -BoardProduct ([string](Get-DWPV $base 'BoardProduct' '')) -SearchProvider (Get-DeviceWatchSearchProvider) -PreserveComponents -Labels (Get-DWLabelTable)
  $makers=Invoke-DeviceWatchPhysicalProviders -Rows @($base.Items) -Cards $cards -Context $ctx
 }
 # 0.10: devices the owner added by hand (Windows cannot see them); checked against the maker's page when online.
 $manual=@();try {$manual=@((Get-DeviceWatchSettings).ManualDevices)} catch {Write-DWActivity -Area 'manual devices' -Level 'Warn' -Message 'Settings could not be read.' -ErrorRecord $_}
 if ($manual.Count) {
  $mrows=@(Get-DeviceWatchManualDeviceRows -Devices $manual -Online:($Online -and -not $ProgressState.CancelRequested) -ProgressState $ProgressState)
  $base | Add-Member NoteProperty Items (@($base.Items)+$mrows) -Force
  Write-DWActivity -Area 'manual devices' -Message ('' + $mrows.Count + ' device(s) added by hand: ' + ((@($mrows | ForEach-Object { [string]$_.Name + ' ' + [string]$_.Status + '/' + [string]$_.Evidence })) -join '; '))
 }
 $base | Add-Member NoteProperty MakerFindings $makers -Force
 $base | Add-Member NoteProperty Cards @(Get-DeviceWatchPhysicalCards -Rows @($base.Items) -MakerFindings $makers -ShowInternal -EnforceProvenance) -Force
 $base | Add-Member NoteProperty Cancelled ([bool]$ProgressState.CancelRequested) -Force
 return $base
}
function Invoke-DeviceWatchPhysicalCardCheck {
 [CmdletBinding()]
 param($Card,[string]$BoardMaker='',[string]$BoardProduct='',[hashtable]$ProgressState=@{},[switch]$SkipLocalRefresh)
 if (-not $ProgressState.ContainsKey('CancelRequested')) {$ProgressState.CancelRequested=$false}
 $ProgressState.DeadlineUtc=[datetime]::UtcNow.AddSeconds(120);$ProgressState.DeadlineExceeded=$false
 $rows=@($Card.Components | ForEach-Object {$_.PSObject.Copy()});$notices=@();$names=@($Card.Name)+@($rows | ForEach-Object {$_.Name})
 $profile=Get-DWMakerProfile $names
 if ($Card.ConnectionState -eq 'Disconnected') {return [pscustomobject]@{Checked=$false;Rows=$rows;Maker=$null;Notices=@('Device is not connected.')}}
 # 0.10: a device added by hand is checked only against its maker's page (Windows does not know it).
 $manualIds=@($rows | ForEach-Object {[string](Get-DWPV $_ 'ManualDeviceId' '')} | Where-Object {$_})
 if ($manualIds.Count -and $manualIds.Count -eq $rows.Count) {
  $devs=@((Get-DeviceWatchSettings).ManualDevices | Where-Object {$_.Id -in $manualIds})
  if (-not $devs.Count) {return [pscustomobject]@{Checked=$false;Rows=$rows;Maker=$null;Notices=@('This device was removed from the devices you added.')}}
  $new=@(Get-DeviceWatchManualDeviceRows -Devices $devs -Online -ProgressState $ProgressState)
  return [pscustomobject]@{Checked=$true;Rows=$new;Maker=$null;Notices=@('Checked against the maker''s page with the version you entered.')}
 }
 # 0.7.1: re-read what is installed (drivers and firmware) before comparing, so an update installed since the last
 # scan is seen. Companion apps are re-read by the maker checks below.
 if (-not $SkipLocalRefresh) {
  try {$ProgressState.Phase='Reading what is installed on this device...';$fresh=Update-DeviceWatchInstalledState -Rows $rows -ProgressState $ProgressState;$rows=@($fresh.Rows)
   if ($fresh.Changed) {$notices+=@([string]$fresh.Changed+' component(s) changed since the last scan; their installed versions were re-read.')} else {$notices+=@('Installed versions re-read from Windows; unchanged since the last scan.')}
   if ($fresh.Missing) {$notices+=@([string]$fresh.Missing+' component(s) were not found now (disconnected or removed); their earlier results are kept for reference only and nothing is confirmed for them.')}
  } catch {
   # G41: never compare against versions that could not be re-read.
   $rows=@($rows | ForEach-Object {if ($null -ne $_ -and [string](Get-DWPV $_ 'Kind' '') -ne 'utility') {Set-DWStaleInstalledState -Row $_ -Reason Failed} else {$_}})
   $notices+=@('Installed versions could not be re-read from Windows, so nothing is confirmed for this device''s drivers and firmware; earlier results are kept for reference only.')
  }
 }
 if (-not $profile -or $profile -eq 'RME') {
  # Per-component checks with the 0.5.2 item check (Windows Update evidence kept from the full scan).
  $end=[datetime]::UtcNow.AddSeconds(120)
  for ($i=0;$i -lt $rows.Count;$i++) {
   if ($ProgressState.CancelRequested -or [datetime]::UtcNow -ge $end) {break}
   if (Test-DWInternalComponent $rows[$i]) {continue}
   if ([string](Get-DWPV $rows[$i] 'LocalRefresh' '') -in @('Failed','Missing')) {continue}   # G41: no comparison against a stale installed version
   $check=Test-DeviceWatchItemCheckable $rows[$i] $BoardMaker
   if (-not $check.Supported) {$notices+=@($check.Reason);continue}
   $before=Get-DWClaimSnapshot @($rows[$i])
   $r=Invoke-DeviceWatchItemCheck -Item $rows[$i] -BoardMaker $BoardMaker -BoardProduct $BoardProduct -ProgressState $ProgressState -Refresh
   if ($r.Checked) {$rows[$i]=$r.Item;Set-DWChangedClaimProvenance -Rows @($rows[$i]) -Before $before -Provider 'item-check'};$notices+=@($r.Notices)
  }
 }
 $maker=$null
 if (-not $ProgressState.CancelRequested) {
  # Then the same physical-stage providers as a full scan, for this one device.
  $ctx=New-DeviceWatchCheckContext -ProgressState $ProgressState -BoardMaker $BoardMaker -BoardProduct $BoardProduct -SearchProvider (Get-DeviceWatchSearchProvider) -PreserveComponents -Refresh -DiscoveryCards 1 -PhysicalBudgetSeconds 90 -Labels (Get-DWLabelTable)
  $cards=@(Get-DeviceWatchPhysicalCards -Rows $rows -ShowInternal)
  $found=Invoke-DeviceWatchPhysicalProviders -Rows $rows -Cards $cards -Context $ctx -SkipBoard:(-not ($BoardMaker -and $BoardProduct))
  foreach ($c in $cards) {if ($found.ContainsKey($c.Id) -and [string]$found[$c.Id].Product -ne 'ASUS board') {$maker=$found[$c.Id];break}}
  if (@($rows | Where-Object {[string](Get-DWPV $_ 'ManufacturerResult' '') -match '^ASUS board support'}).Count) {$notices+=@('Compared with the driver ASUS publishes for this exact device on this board.')}
 }
 if ($ProgressState.CancelRequested) {return [pscustomobject]@{Checked=$false;Rows=@($Card.Components);Maker=$null;Notices=@('Check cancelled; previous results kept.')}}
 # These are publisher-only rechecks. WUA offers remain the prior scan's evidence, not a fresh WUA result.
 $notices+=@('Publisher check complete. Windows Update evidence is from the previous full scan.')
 [pscustomobject]@{Checked=$true;Rows=$rows;Maker=$maker;Notices=@($notices | Select-Object -Unique)}
}
Export-ModuleMember -Function Get-DeviceWatchPhysicalScan,Get-DeviceWatchPhysicalCards,Invoke-DeviceWatchPhysicalCardCheck,Add-DWPhysicalMakerFinding
