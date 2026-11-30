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
 $order=switch ($group) {'Updates available' {0};'Up to date' {1};'Possible updates' {2};'Unable to verify' {3};'Not supported' {4};'Not connected' {5};default {6}}
 # Workstream A: optional grouping by device type, from the lead component's Windows device class.
 $lead=@(@($Card.Components) | Where-Object { $null -ne $_ -and -not (Test-DWInternalComponent $_) } | Select-Object -First 1);if (-not $lead.Count) {$lead=@(@($Card.Components) | Select-Object -First 1)}
 $cls=if ($lead.Count) {[string](Get-DWPV $lead[0] 'PnpClass' '')} else {''};$kind=if ($lead.Count) {[string](Get-DWPV $lead[0] 'Kind' '')} else {''}
 $type=if ($kind -eq 'utility') {'Software'} else {switch -Regex ($cls) {'^Monitor$' {'Monitors'};'^Display$' {'Graphics'};'^(Media|AudioEndpoint|MEDIA)$' {'Audio and media'};'^(Camera|Image)$' {'Cameras'};'^(Keyboard|Mouse|HIDClass)$' {'Keyboards, mice and controllers'};'^Net' {'Network'};'^(DiskDrive|SCSIAdapter|HDC|Storage|Volume)' {'Storage'};'^Bluetooth$' {'Bluetooth'};'^USB' {'USB devices'};'^(Firmware|System|Processor|Computer|SoftwareComponent|SoftwareDevice)$' {'System and firmware'};'^Printer' {'Printers'};default {'Other devices'}}}
 # Direct note properties: Add-Member costs about a millisecond per call, which matters at 1,000 cards.
 foreach ($pair in @(@('TypeLabel',$type),@('ResultLabel',$label),@('GroupLabel',$group),@('GroupOrder',$order),@('SearchText',((@($Card.Name,$Card.Reason)+@($Card.Components | ForEach-Object { $_.Name })) -join ' ')))) {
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
function Get-DeviceWatchPhysicalCards {
 [CmdletBinding()]
 param([object[]]$Rows=@(),[hashtable]$MakerFindings=@{},[switch]$ShowInternal,[switch]$EnforceProvenance)   # @{}: an @() default cannot bind to [hashtable] (found by the replay)
 # Workstream F / G35: no row or finding may carry a claim its evidence cannot support. Every production path passes
 # -EnforceProvenance, so a claim also needs a validated provenance from a registered 0.6 provider or Windows Update.
 [void](Invoke-DWClaimGate -Rows $Rows -Findings $MakerFindings -RequireProvenance:$EnforceProvenance)
 foreach ($card in @(ConvertTo-DeviceWatchPhysicalView -Rows $Rows -ShowInternal:$ShowInternal)) {
  if ($MakerFindings.ContainsKey($card.Id)) {$card=Add-DWPhysicalMakerFinding $card $MakerFindings[$card.Id]}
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
  $ctx=New-DeviceWatchCheckContext -ProgressState $ProgressState -BoardMaker ([string](Get-DWPV $base 'BoardMaker' '')) -BoardProduct ([string](Get-DWPV $base 'BoardProduct' '')) -SearchProvider (Get-DeviceWatchSearchProvider) -PreserveComponents
  $makers=Invoke-DeviceWatchPhysicalProviders -Rows @($base.Items) -Cards $cards -Context $ctx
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
  $ctx=New-DeviceWatchCheckContext -ProgressState $ProgressState -BoardMaker $BoardMaker -BoardProduct $BoardProduct -SearchProvider (Get-DeviceWatchSearchProvider) -PreserveComponents -Refresh -DiscoveryCards 1 -PhysicalBudgetSeconds 90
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
