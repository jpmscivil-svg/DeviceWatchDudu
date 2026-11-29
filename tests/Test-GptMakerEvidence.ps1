$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.MakerEvidence.psm1') -Force
$n=0
function Assert-Q([bool]$Condition,[string]$Message) { $script:n++;if (-not $Condition) { throw "GPT MAKER QA FAILED: $Message" } }
$p=@{Product='Synthetic companion';Scope='MakerApp';Installed='1.0';Published='2.0';IdentityConfirmed=$true;ApplicabilityConfirmed=$true;Complete=$true;SourceSucceeded=$true}
$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'UpdateAvailable' -and $r.Scope -eq 'MakerApp') 'Companion app update is not a firmware claim.'
$p.Installed='2.0.0';$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'UpToDate') 'Documented numeric version normalization.'
$p.Installed='3.0';$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'CantCheck') 'Installed newer is not falsely called exact match.'
$p.Installed='1.0';$p.IdentityConfirmed=$false;$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'CantCheck') 'Ambiguous product cannot establish an update.'
$p.IdentityConfirmed=$true;$p.SourceSucceeded=$false;$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'CantCheck') 'Source error cannot establish support or currency.'
$p.SourceSucceeded=$true;$p.Published='malformed';$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'CantCheck') 'Malformed source cannot establish a result.'
$p.Published='2.0';$p.Complete=$false;$r=Compare-DeviceWatchMakerEvidence @p
Assert-Q ($r.Result -eq 'CantCheck') 'Incomplete source cannot establish latest.'
Write-Host "GPT MAKER QA PASS: $n checks"
