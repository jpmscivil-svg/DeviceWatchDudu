# Read-only paired Bluetooth association endpoints. No pairing, connection or device removal.
Set-StrictMode -Version 2.0
function Get-DWBluetoothContainerKey([string]$Container,[byte[]]$Key) {
 $v=$Container.Trim('{}').ToLowerInvariant()
 if ($Key.Length -ne 32 -or $v -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' -or $v -in @('00000000-0000-0000-0000-000000000000','00000000-0000-0000-ffff-ffffffffffff')) {return $null}
 $h=New-Object Security.Cryptography.HMACSHA256;try {$h.Key=$Key;return ([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes('container|'+$v)))).Replace('-','').ToLowerInvariant()}finally {$h.Dispose()}
}
function ConvertTo-DWBluetoothStates {
 param([object[]]$Endpoints=@(),[byte[]]$IdentityKey)
 $groups=@{}
 foreach ($e in $Endpoints) {
  if ($e.Paired -isnot [bool] -or -not $e.Paired) {continue}
  $key=Get-DWBluetoothContainerKey ([string]$e.ContainerId) $IdentityKey;if (-not $key) {continue}
  if (-not $groups.ContainsKey($key)) {$groups[$key]=New-Object 'System.Collections.Generic.List[object]'}
  $groups[$key].Add($e)
 }
 foreach ($key in $groups.Keys) {
  $entries=$groups[$key];$known=@($entries | Where-Object {$_.Connected -is [bool]})
  $state=if (@($known | Where-Object Connected -eq $true).Count) {'Connected'} elseif ($known.Count -eq $entries.Count) {'Disconnected'} else {'Unknown'}
  $names=@($entries | ForEach-Object {[string]$_.Name} | Where-Object {$_} | Select-Object -Unique)
  [pscustomobject]@{PhysicalKey=$key;Name=$(if ($names.Count -eq 1) {$names[0]} else {'Paired Bluetooth device'});ConnectionState=$state}
 }
}
function Get-DeviceWatchPairedBluetooth {
 [CmdletBinding()]
 param([byte[]]$IdentityKey,[hashtable]$ProgressState)
 $records=New-Object 'System.Collections.Generic.List[object]'
 try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null=[Windows.Devices.Enumeration.DeviceInformation,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
  $null=[Windows.Devices.Enumeration.DeviceInformationCollection,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
  $null=[Windows.Devices.Enumeration.DeviceInformationKind,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
  $null=[Windows.Devices.Bluetooth.BluetoothDevice,Windows.Devices.Bluetooth,ContentType=WindowsRuntime]
  $null=[Windows.Devices.Bluetooth.BluetoothLEDevice,Windows.Devices.Bluetooth,ContentType=WindowsRuntime]
  $methods=@([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {$_.Name -eq 'AsTask' -and $_.IsGenericMethodDefinition -and $_.GetGenericArguments().Length -eq 1 -and $_.GetParameters().Length -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})
  if ($methods.Count -ne 1) {throw 'WinRT async bridge unavailable'}
  $asTask=$methods[0].MakeGenericMethod([Windows.Devices.Enumeration.DeviceInformationCollection])
  $props=[string[]]@('System.Devices.Aep.ContainerId','System.Devices.Aep.IsConnected','System.Devices.Aep.IsPaired')
  $selectors=@([Windows.Devices.Bluetooth.BluetoothDevice]::GetDeviceSelectorFromPairingState($true),[Windows.Devices.Bluetooth.BluetoothLEDevice]::GetDeviceSelectorFromPairingState($true))
  $end=[datetime]::UtcNow.AddSeconds(12)
  if ($ProgressState -and $ProgressState.ContainsKey('DeadlineUtc') -and [datetime]$ProgressState.DeadlineUtc -lt $end) {$end=[datetime]$ProgressState.DeadlineUtc}
  foreach ($selector in $selectors) {
   if ([datetime]::UtcNow -ge $end -or ($ProgressState -and $ProgressState.CancelRequested)) {throw 'Bluetooth enumeration incomplete'}
   $op=[Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($selector,$props,[Windows.Devices.Enumeration.DeviceInformationKind]::AssociationEndpoint)
   $task=$asTask.Invoke($null,@($op))
   while (-not $task.IsCompleted) {if ([datetime]::UtcNow -ge $end -or ($ProgressState -and $ProgressState.CancelRequested)) {try {$op.Cancel()}catch{};throw 'Bluetooth enumeration incomplete'};Start-Sleep -Milliseconds 100}
   $result=$task.GetAwaiter().GetResult()
   foreach ($e in $result) {
    $p=$e.Properties;$container=$null;$connected=$null;$paired=$null
    if ($p.ContainsKey('System.Devices.Aep.ContainerId')) {$container=$p['System.Devices.Aep.ContainerId']}
    if ($p.ContainsKey('System.Devices.Aep.IsConnected')) {$connected=$p['System.Devices.Aep.IsConnected']}
    if ($p.ContainsKey('System.Devices.Aep.IsPaired')) {$paired=$p['System.Devices.Aep.IsPaired']}
    $records.Add([pscustomobject]@{ContainerId=[string]$container;Connected=$connected;Paired=$paired;Name=[string]$e.Name})
   }
  }
  return [pscustomobject]@{Complete=$true;States=@(ConvertTo-DWBluetoothStates -Endpoints $records.ToArray() -IdentityKey $IdentityKey)}
 } catch {return [pscustomobject]@{Complete=$false;States=@()}}
}
Export-ModuleMember -Function Get-DeviceWatchPairedBluetooth,ConvertTo-DWBluetoothStates
