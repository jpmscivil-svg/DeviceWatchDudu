$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.Acceptance.psm1') -Force
$rows=@([pscustomobject]@{Name='Synthetic GPU';Provider='NVIDIA';Category='Graphics';Kind='driver';InstalledVersion='32.0.15.8299';PrivateHardwareIds=@('PCI\VEN_10DE&DEV_1234&SUBSYS_99999999\PRIVATE_SERIAL');Id='PRIVATE_ID';PrivateBaseState=@{Host='PRIVATE_HOST'}},[pscustomobject]@{Name='PRIVATE_BLUETOOTH';Provider='Bluetooth';Category='Bluetooth';Kind='driver';Enumerator='BTHENUM';ConnectionState='Disconnected'})
$r=ConvertTo-DWAcceptanceInventory -Rows $rows
$j=$r|ConvertTo-Json -Depth 6
if($r.Devices.Count -ne 1 -or $r.Devices[0].MakerVersion -ne '582.99' -or $r.ExcludedBluetoothRows -ne 1 -or $j -match 'PRIVATE_|SUBSYS_') {throw 'Acceptance export privacy/version regression'}
Write-Host 'GPT acceptance export synthetic gate PASS'
