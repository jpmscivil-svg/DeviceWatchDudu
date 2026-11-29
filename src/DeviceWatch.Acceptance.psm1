# Local model-level export; no online requests. Human privacy review is mandatory before sharing.
Set-StrictMode -Version 2.0
function Get-DWAValue($Row,[string]$Name){$p=$Row.PSObject.Properties[$Name];if($p){return $p.Value};return $null}
function ConvertTo-DWAcceptanceInventory {
 [CmdletBinding()]
 param([object[]]$Rows=@(),[string]$BoardMaker='', [string]$BoardProduct='',[int]$WindowsBuild=0,[string]$Architecture='',[object[]]$Apps=@())
 $out=New-Object 'System.Collections.Generic.List[object]';$excluded=0;$review=0
 # CLAUDE (Phase 1 item 7): every input row is accounted for. Rows whose labels cannot be exported keep a
 # nameless record (scope, class, connection, model-level IDs) so coverage counts them instead of dropping them.
 $withheld=New-Object 'System.Collections.Generic.List[object]';$inputRows=0
 $modelIds={param($r) @(@(foreach($id in @(Get-DWAValue $r 'PrivateHardwareIds')){
   # G21: whole model-level hardware IDs (subsystem and revision included) so replay matches exactly like the app.
   # Anything with an instance suffix or unknown token is cut back to vendor+device only.
   $full=[regex]::Match([string]$id,'(?i)^(?:PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(?:&SUBSYS_[0-9A-F]{8})?(?:&REV_[0-9A-F]{2})?|(?:USB|HID)\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}(?:&REV_[0-9A-F]{4})?(?:&MI_[0-9A-F]{2})?(?:&COL[0-9A-F]{2})?|HDAUDIO\\FUNC_01&VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(?:&SUBSYS_[0-9A-F]{8})?(?:&REV_[0-9A-F]{4})?)$')
   if($full.Success){$full.Value.ToUpperInvariant()}
   # Firmware resources: the ESRT GUID names the firmware type (model level, as on LVFS), never the unit.
   $fw=[regex]::Match([string]$id,'(?i)^UEFI\\RES_\{[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\}(?:&REV_[0-9A-F]{1,8})?$')
   if($fw.Success){$fw.Value.ToUpperInvariant()}
   # Round 11 review: ACPI and software-component (SWC) model IDs. The app matches board packages on them (Serial IO
   # GPIO, Thunderbolt and Intel ME components); without them the replay cannot see what the app sees. Model tokens
   # only (vendor, device or component type); anything with an instance part is dropped.
   $acpi=[regex]::Match([string]$id,'(?i)^ACPI\\(?:[A-Z]{3,4}[0-9A-F]{4}|VEN_[A-Z0-9]{3,4}&DEV_[0-9A-F]{4})$')
   if($acpi.Success){$acpi.Value.ToUpperInvariant()}
   $swc=[regex]::Match([string]$id,'(?i)^SWC\\VEN_[0-9A-F]{4}&[A-Z]{2,4}(?:_[A-Z]{2,4})?_[0-9A-F]{4}(?:&[A-Z]{2,6}_[0-9A-F]{2,8}){0,3}$')
   if($swc.Success){$swc.Value.ToUpperInvariant()}
   # Third export: vendors also name software components by a fixed component GUID (Intel ME WMI, DAL), a
   # provider/component token (Intel iCLS, Thunderbolt HSA/Toast) or a VID-prefixed token (Intel RST HSA, DTT).
   # These are constants written in the vendor's INF, the same on every PC; anything after a backslash is dropped.
   $swc2=[regex]::Match([string]$id,'(?i)^SWC\\(?:\{?[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\}?|PROVIDER_[A-Z0-9]{2,20}(?:&&|&|_)COMPONENT_[A-Z0-9_]{2,40}|VID_?[0-9A-F]{4}[&_][A-Z0-9_.&]{2,40})$')
   if($swc2.Success){$swc2.Value.ToUpperInvariant()}
   $m=[regex]::Match([string]$id,'(?i)^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}|USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|HID\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|HDAUDIO\\FUNC_01&VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})')
   if($m.Success){$m.Value.ToUpperInvariant()}
   $b=[regex]::Match([string]$id,'(?i)_VID&[0-9A-F]{4}([0-9A-F]{4})_PID&([0-9A-F]{4})');if($b.Success){('BTH\VID_'+$b.Groups[1].Value+'&PID_'+$b.Groups[2].Value).ToUpperInvariant()}
  })|Sort-Object -Unique)}
 # Physical grouping without identity: each distinct local PhysicalKey becomes a small opaque number.
 $groupIx=@{};$groupOf={param($r) $k=[string](Get-DWAValue $r 'PhysicalKey');if(-not $k){$k='row:'+$inputRows};if(-not $groupIx.ContainsKey($k)){$groupIx[$k]=$groupIx.Count+1};$groupIx[$k]}
 $enumOf={param($r) $e=([string](Get-DWAValue $r 'Enumerator')).ToUpperInvariant();if($e -in @('PCI','USB','HID','HDAUDIO','ACPI','SWD','ROOT','BTHENUM','BTHLE','BTHLEDEVICE','BTHHFENUM','DISPLAY','SCSI','STORAGE','NVME','UEFI','INTELAUDIO','USB4','MONITOR')){$e}else{''}}
 # Schema review (G21/G25): compatible IDs are class/vendor level and the catalogue lookup uses them.
 $compatIds={param($r) @(@(foreach($id in @(Get-DWAValue $r 'PrivateCompatibleIds')){
   $m=[regex]::Match([string]$id,'(?i)^(?:PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}(?:&REV_[0-9A-F]{2})?|PCI\\VEN_[0-9A-F]{4}(?:&CC_[0-9A-F]{4,6})?|PCI\\CC_[0-9A-F]{4,6}|USB\\(?:Dev)?Class_[0-9A-F]{2}(?:&SubClass_[0-9A-F]{2})?(?:&Prot_[0-9A-F]{2})?|USB\\COMPOSITE|HID_DEVICE(?:_UP:[0-9A-F]{4}_U:[0-9A-F]{4})?|HID_DEVICE_SYSTEM_[A-Z]{1,20}|HDAUDIO\\FUNC_01&VEN_[0-9A-F]{4}(?:&DEV_[0-9A-F]{4})?(?:&REV_[0-9A-F]{4})?)$')
   if($m.Success){$m.Value.ToUpperInvariant()}})|Sort-Object -Unique)}
 $scopeOf={param($k) switch($k){driver{'Driver'}firmware{'Firmware'}utility{'MakerApp'}default{'Unknown'}}}
 $withhold={param($r,[string]$why) $withheld.Add([pscustomobject]@{Reason=$why;Scope=(& $scopeOf ([string](Get-DWAValue $r 'Kind')));Class=$(if([string](Get-DWAValue $r 'Category') -match '^[A-Za-z0-9][A-Za-z0-9 ._()+,/&-]{0,59}$'){[string](Get-DWAValue $r 'Category')}else{'Withheld'});ConnectionState=$(if([string](Get-DWAValue $r 'ConnectionState') -in @('Connected','Disconnected','Unknown')){[string](Get-DWAValue $r 'ConnectionState')}else{''});ProductIds=@(& $modelIds $r);Group=(& $groupOf $r);Enumerator=(& $enumOf $r)})}
 foreach($r in $Rows){
  if($null -eq $r){continue};$inputRows++
  $name=[string](Get-DWAValue $r 'Name');$maker=[string](Get-DWAValue $r 'Provider');$enum=[string](Get-DWAValue $r 'Enumerator');$category=[string](Get-DWAValue $r 'Category');$connection=[string](Get-DWAValue $r 'ConnectionState')
  # Bluetooth friendly names can be user-chosen. Export counts and state, not names or addresses.
  if($enum -match '^BTH' -or $category -eq 'Bluetooth' -or $connection -eq 'Disconnected'){$excluded++;& $withhold $r $(if($enum -match '^BTH' -or $category -eq 'Bluetooth'){'BluetoothNameWithheld'}else{'DisconnectedNameWithheld'});continue}
  $labels=@($name,$maker,$category)
  if(@($labels|Where-Object{$_ -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._()+,/&-]{0,119}$' -or $_ -match '(?i)\b(?:[0-9A-F]{12,}|[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}|\d{1,3}(?:\.\d{1,3}){3})\b'}).Count){$review++;& $withhold $r 'LabelNeedsReview';continue}
  $ids=@(& $modelIds $r)
  $version=[string](Get-DWAValue $r 'InstalledVersion');if($version -notmatch '^[A-Za-z0-9][A-Za-z0-9. -]{0,31}$' -or $version -match '(?i)\b[0-9A-F]{12,}\b'){$version='Not established'}
  $kind=[string](Get-DWAValue $r 'Kind');if($kind -notin @('driver','firmware','utility')){$review++;& $withhold $r 'UnknownKind';continue}
  $scope=switch($kind){driver{'Driver'}firmware{'Firmware'}utility{'MakerApp'}}
  $normalized='';if($maker -match '^NVIDIA' -and $version -match '^\d+\.\d+\.(\d+)\.(\d{1,4})$'){$d=([int]$Matches[1]%10).ToString()+([int]$Matches[2]).ToString('0000');$normalized=([int]$d.Substring(0,3)).ToString()+'.'+$d.Substring(3)}
  $label='^[A-Za-z0-9][A-Za-z0-9 ._()+,/&-]{0,119}$'
  $pnp=[string](Get-DWAValue $r 'PnpClass');if($pnp -notmatch '^[A-Za-z0-9]{1,40}$'){$pnp=''}
  $method=[string](Get-DWAValue $r 'Method');if($method -notmatch $label){$method=''}
  $pname=[string](Get-DWAValue $r 'PhysicalName');if($pname -notmatch $label -or $pname -match '(?i)\b[0-9A-F]{12,}\b'){$pname=''}
  $out.Add([pscustomobject]@{Maker=$maker;Model=$name;Scope=$scope;Class=$category;ProductIds=$ids;RawVersion=$version;MakerVersion=$normalized;Group=(& $groupOf $r);PhysicalName=$pname;PnpClass=$pnp;Enumerator=(& $enumOf $r);Method=$method;HasProblem=[bool](Get-DWAValue $r 'HasProblem');CompatibleIds=@(& $compatIds $r);NameSource=$(if([string](Get-DWAValue $r 'NameSource') -in @('DeviceReported','MonitorEdid','InfDescription','FriendlyName','Unknown')){[string](Get-DWAValue $r 'NameSource')}else{'Unknown'})})
 }
 # Model records can still contain custom product labels. Never describe this as automatically anonymized.
 $safeBoard=if($BoardProduct -match '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{0,79}$' -and $BoardMaker -match '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{0,79}$'){[pscustomobject]@{Maker=$BoardMaker;Model=$BoardProduct}}else{$null}
 # Identical peripherals stay separate records (no -Unique collapse), so counts match the PC.
 $devices=@($out.ToArray()|Sort-Object Maker,Model,Scope,RawVersion)
 $groups=@($withheld.ToArray()|Group-Object Reason|ForEach-Object{[pscustomobject]@{Reason=$_.Name;Rows=$_.Count}})
 $accounting=[pscustomobject]@{InputRows=$inputRows;DeviceRecords=$devices.Count;WithheldRecords=$withheld.Count;WithheldByReason=$groups;Balanced=($inputRows -eq ($devices.Count+$withheld.Count))}
 # G20: installed companion software (exact catalogue names only) and the platform, so replay uses this PC's facts.
 $safeApps=@(foreach($a in $Apps){$n=[string](Get-DWAValue $a 'Name');$p=[string](Get-DWAValue $a 'Publisher');$v=[string](Get-DWAValue $a 'Version')
  if($n -match '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{0,59}$' -and $p -match '^[A-Za-z0-9][A-Za-z0-9 ._(),+&-]{0,79}$' -and $v -match '^[0-9][0-9A-Za-z._-]{0,40}$'){[pscustomobject]@{Name=$n;Publisher=$p;Version=$v}}})
 $platform=[pscustomobject]@{WindowsBuild=$(if($WindowsBuild -ge 7600 -and $WindowsBuild -le 99999){$WindowsBuild}else{0});Architecture=$(if($Architecture -in @('AMD64','ARM64','x86')){$Architecture}else{''})}
 [pscustomobject]@{schemaVersion=2;ReviewRequired=$true;Platform=$platform;Apps=$safeApps;ExcludedBluetoothRows=$excluded;ExcludedUnreviewableRows=$review;Board=$safeBoard;Devices=$devices;Withheld=@($withheld.ToArray());Accounting=$accounting}
}
Export-ModuleMember -Function ConvertTo-DWAcceptanceInventory
