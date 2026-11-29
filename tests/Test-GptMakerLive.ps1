# Opt-in Windows runner probes. No local inventory, installations or downloads.
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.Makers.psm1') -Force
$failed=0
foreach ($name in @('RME UFX+ USB 3.0','FaderPort 2','Stream Deck XL','Jabra Speak 410','M-Audio Axiom 61')) {
 $r=Get-DeviceWatchMakerFinding -Names @($name) -Architecture AMD64 -WindowsBuild 26100 -InstalledReader {param($n,$p) @()}
 if ($null -eq $r) {throw ('No recognized probe: '+$name)}
 Write-Output ('LIVE '+$name+': '+$r.Result+' published='+$r.Published+' reason='+$r.Reason)
 if ($name -eq 'M-Audio Axiom 61') {if ($r.Reason -notmatch 'Official legacy product') {$failed++}} elseif (-not $r.Published) {$failed++}
}
$b=Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'ProArt Z790-CREATOR WIFI' -Architecture AMD64 -WindowsBuild 26100
Write-Output ('LIVE ASUS: complete='+$b.Complete+' packages='+$b.Packages.Count+' reason='+$b.Reason)
if (-not $b.Complete) {$failed++}
# An actual board package list is evidence of published packages only, not installed component compatibility.
if ($failed) {throw ('One or more manufacturer probes unavailable: '+$failed+'. Do not claim live validation.')}
