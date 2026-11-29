# Standalone synthetic acceptance prototype; no network, local inventory or private identifiers.
$ErrorActionPreference='Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.Physical.psm1') -Force
$n=0
function Assert-Q([bool]$Condition,[string]$Message) { $script:n++; if (-not $Condition) { throw "GPT PHYSICAL QA FAILED: $Message" } }
function Row([string]$Id,[string]$Name,[string]$Key='', [string]$Class='HIDClass',[string]$Provider='Microsoft',[string]$Status='Review',[string]$Evidence='Unchecked',[string]$Connection='Unknown') {
 [pscustomobject]@{ Id=$Id; Name=$Name; PhysicalKey=$Key; PnpClass=$Class; Enumerator='USB'; Kind='driver'; Provider=$Provider; Status=$Status; Evidence=$Evidence; ConnectionState=$Connection; MatchDetails='Synthetic evidence'; VersionScope='Driver' }
}
$fixture=@(for ($i=0;$i -lt 135;$i++) { Row ('internal'+$i) 'PCI Express Root Port' '' 'System' })
$fixture+=@(for ($i=0;$i -lt 32;$i++) { Row ('cpu'+$i) 'Synthetic logical CPU' '' 'Processor' 'Synthetic vendor' })
$fixture+=@(for ($i=0;$i -lt 24;$i++) { Row ('external'+$i) ('Synthetic peripheral '+[int][Math]::Floor($i/2)) (('{0:x64}' -f [int][Math]::Floor($i/2))) })
$fixture+=@(for ($i=0;$i -lt 9;$i++) { Row ('standalone'+$i) ('Synthetic standalone '+$i) })
$view=@(ConvertTo-DeviceWatchPhysicalView $fixture)
Assert-Q ($fixture.Count -eq 200 -and $view.Count -eq 21) '200 synthetic nodes project to 21 physical devices by default.'
Assert-Q (@(ConvertTo-DeviceWatchPhysicalView $fixture -ShowInternal).Count -eq 188) 'Hidden nodes remain accessible.'
$a=Row 'a' 'Identical controller' ('a'*64);$b=Row 'b' 'Identical controller' ('b'*64)
Assert-Q (@(ConvertTo-DeviceWatchPhysicalView @($a,$b)).Count -eq 2) 'Identical products in different containers stay distinct.'
$a=Row 'a' 'Controller' ('a'*64) 'HIDClass' 'Vendor' 'Available' 'Confirmed';$b=Row 'b' 'Interface' ('a'*64) 'HIDClass' 'Vendor' 'Available' 'Confirmed'
$one=@(ConvertTo-DeviceWatchPhysicalView @($a,$b))
Assert-Q ($one.Count -eq 1 -and $one[0].Result -eq 'UpdateAvailable' -and @($one[0].Actions).Count -eq 2) 'One device preserves two update actions.'
$a.Status='Current';$a.Evidence='Current';$b.Status='Review';$b.Evidence='Possible'
$one=@(ConvertTo-DeviceWatchPhysicalView @($a,$b))
Assert-Q ($one[0].Result -eq 'CantCheck') 'One current component cannot mask an unresolved one.'
$a.ConnectionState='Disconnected';$b.ConnectionState='Disconnected';$b.Status='Available';$b.Evidence='Confirmed'
$one=@(ConvertTo-DeviceWatchPhysicalView @($a,$b))
Assert-Q (-not $one[0].Counted -and $one[0].ConnectionState -eq 'Disconnected' -and $one[0].Result -ne 'UpdateAvailable') 'Disconnected hardware excluded from counts.'
$hidden=Row 'h' 'PCI Express Root Port' '' 'System' 'Microsoft' 'Available' 'Confirmed'
$one=@(ConvertTo-DeviceWatchPhysicalView @($hidden))
Assert-Q ($one.Count -eq 1 -and $one[0].Internal -and $one[0].Result -eq 'UpdateAvailable') 'Confirmed internal update not lost.'
$x=Row 'x' 'Synthetic legacy product';$x | Add-Member NoteProperty VendorEndOfSupportVerified $true
Assert-Q ((@(ConvertTo-DeviceWatchPhysicalView @($x)))[0].Result -eq 'Unsupported') 'Explicit vendor legacy evidence is required.'
$x.VendorEndOfSupportVerified=$false
Assert-Q ((@(ConvertTo-DeviceWatchPhysicalView @($x)))[0].Result -eq 'CantCheck') 'Absence of evidence is not end of support.'
$failed=$false;try { ConvertTo-DeviceWatchPhysicalView @($x,$x) | Out-Null } catch { $failed=$true }
Assert-Q $failed 'Duplicate input identity fails closed.'
Write-Host "GPT PHYSICAL QA PASS: $n checks"
