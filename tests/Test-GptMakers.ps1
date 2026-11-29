# GPT independent fixtures for publisher parsers and paired Bluetooth state; no real inventory/network.
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
$root=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\DeviceWatch.Makers.psm1') -Force
Import-Module (Join-Path $root 'src\DeviceWatch.Bluetooth.psm1') -Force
$n=0
function Assert-Q([bool]$condition,[string]$message) {$script:n++;if (-not $condition) {throw ('GPT PUBLISHER QA FAILED: '+$message)}}
$rme=@'
<li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>MADIface USB driver</div><div>2026-11-25</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_1037.zip">Download</a> Driver for Windows 10 / 11, Intel x64 and Arm, version <strong>1.0.37</strong><div><b>Supported products</b><br>Fireface UFX II, Fireface UFX+, MADIface USB</div></li>
<li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>Older MADIface USB driver</div><div>2024-12-18</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_09845.zip">Download</a> version <strong>0.9845</strong><div><b>Supported products</b><br>Fireface UFX+, MADIface USB</div></li>
'@
$fixture={param($url) $rme}.GetNewClosure()
$older={param($names,$publishers) [pscustomobject]@{Version='0.9845'}}
$equal={param($names,$publishers) [pscustomobject]@{Version='1.0.37'}}
$p=@{Names=@('RME UFX+ USB 3.0');Fetcher=$fixture;InstalledReader=$older;Architecture='AMD64';WindowsBuild=26100}
$r=Get-DeviceWatchMakerFinding @p
Assert-Q ($r.Result -eq 'UpdateAvailable' -and $r.Published -eq '1.0.37' -and $r.Installed -eq '0.9845' -and $r.Scope -eq 'Driver') 'RME maker-version comparison using baseline normalization.'
$p.InstalledReader=$equal;$r=Get-DeviceWatchMakerFinding @p
Assert-Q ($r.Result -eq 'UpToDate' -and $r.Scope -eq 'Driver') 'RME equal driver release.'
$p.InstalledReader={param($names,$publishers) @()};$r=Get-DeviceWatchMakerFinding @p
Assert-Q ($r.Result -eq 'CantCheck' -and $r.Published -eq '1.0.37') 'Missing installed RME package and no signed DriverVer cannot establish currency.'
$p.InstalledReader=$older;$p.Fetcher={param($u) throw 'offline'};$r=Get-DeviceWatchMakerFinding @p
Assert-Q ($r.Result -eq 'CantCheck' -and $r.Evidence -eq 'Unavailable') 'Publisher failure not treated as current.'
$p.Fetcher={param($u) '<html>maintenance</html>'};$r=Get-DeviceWatchMakerFinding @p
Assert-Q ($r.Result -eq 'CantCheck') 'Malformed release listing.'
$p.Fetcher=$fixture;$p.Names=@('RME UFX+ USB 3.0','Jabra Speak 410');Assert-Q ($null -eq (Get-DeviceWatchMakerFinding @p)) 'Conflicting device aliases fail closed.'
$p.Names=@('RME UFX+ USB 3.0');$p.Architecture='ARM64';Assert-Q ((Get-DeviceWatchMakerFinding @p).Result -eq 'CantCheck') 'Unverified host architecture does not establish currency.'
$bad=$rme.Replace('version <strong>1.0.37','version <strong>1.0.38');$p.Architecture='AMD64';$p.Fetcher={param($u) $bad}.GetNewClosure();Assert-Q ((Get-DeviceWatchMakerFinding @p).Result -eq 'CantCheck') 'RME filename and text must agree.'
$uc='<h1>FaderPort</h1><a>Universal Control v5.1.1.113315 Download (Windows)</a><a>Universal Control v9.0.0.1 Download (Mac)</a>'
Assert-Q ((Get-DWUniversalControlRelease $uc).Version -eq '5.1.1.113315') 'Universal Control selects Windows release, not Mac.'
$sd='{"articles":[{"title":"Elgato Stream Deck 7.6.1 Release Notes","html_url":"https://help.elgato.com/hc/en-us/articles/12345-Elgato-Stream-Deck-7-6-1-Release-Notes"},{"title":"Elgato Stream Deck 7.7 Release Notes Beta","html_url":"https://help.elgato.com/hc/en-us/articles/12346-Elgato-Stream-Deck-7-7-Beta"}]} '
Assert-Q ((Get-DWStreamDeckRelease $sd).Version -eq '7.6.1') 'Stream Deck ignores beta/unrecognized release links.'
Assert-Q ($null -eq (Get-DWStreamDeckRelease '<a>Stream Deck 8.0.0</a>')) 'Stream Deck malformed listing fails closed.'
Assert-Q ((Get-DWJabraRelease '<h1>Jabra Direct</h1><h2>Latest release notes</h2><b>Release version 6.21.12345</b>').Version -eq '6.21.12345') 'Jabra latest-release label required.'
Assert-Q ($null -eq (Get-DWJabraRelease '<h1>Jabra Direct</h1>Firmware version 9.0.0')) 'Jabra does not use unrelated firmware number.'
foreach ($case in @(@('FaderPort 2',$uc),@('Stream Deck XL',$sd),@('Jabra Speak 410','<h1>Jabra Direct</h1>Latest release notes Release version 6.21.12345'))) {
 $html=$case[1];$f={param($u) $html}.GetNewClosure();$m=Get-DeviceWatchMakerFinding -Names @($case[0]) -Fetcher $f -InstalledReader {param($n,$p) [pscustomobject]@{Version='1.0.0'}} -Architecture AMD64 -WindowsBuild 26100
 # Claude (Phase 1 item 3): a release with an explicit Windows download is now compared; without Windows evidence it stays CantCheck.
 $expectUpdate=($case[0] -eq 'FaderPort 2')
 Assert-Q ($m.Scope -eq 'MakerApp' -and $m.Published -and (($expectUpdate -and $m.Result -eq 'UpdateAvailable' -and $m.Reason -match 'firmware is a separate check') -or (-not $expectUpdate -and $m.Result -eq 'CantCheck'))) 'Companion version reported without unverified firmware/OS claim.'
}
$a=Get-DeviceWatchMakerFinding -Names @('M-Audio Axiom 61') -Fetcher {param($u) '<h1>Axiom 61</h1>Legacy products'} -Architecture AMD64 -WindowsBuild 26100
Assert-Q ($a.Result -eq 'CantCheck' -and $a.Reason -match 'legacy') 'Legacy status does not assert complete end of support.'
$board='Synthetic Board WIFI';$json='{"Result":{"Obj":[{"Name":"Audio","Files":[{"Version":"6.0.2.0","Title":"Audio driver","ReleaseDate":"2026-01-01"}]}]}}'
$fetch={param($url) if ($url -like '*HelpDesk_Download*') {'<title>Synthetic Board WIFI - Support</title>'}elseif ($url -like '*GetPDOS*') {'{"Result":{"Obj":[{"Name":"Windows 11 64-bit","Id":"987"}]}}'} elseif ($url -like '*GetPDDrivers*osid=987') {$json}else{throw 'Unexpected OS id'}}.GetNewClosure()
$b=Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
Assert-Q ($b.Complete -and $b.Packages.Count -eq 1 -and $b.Reason -match 'not yet verified') 'ASUS lists package versions without comparing INF versions.'
$b=Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct 'Synthetic Board' -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetch
Assert-Q (-not $b.Complete) 'Different motherboard variant rejected.'
$container='11111111-1111-1111-1111-111111111111';$key=[byte[]](1..32)
$endpoints=@([pscustomobject]@{ContainerId=$container;Paired=$true;Connected=$false;Name='Synthetic speaker'},[pscustomobject]@{ContainerId=$container;Paired=$true;Connected=$true;Name='Synthetic speaker'})
$bt=@(ConvertTo-DWBluetoothStates $endpoints $key);Assert-Q ($bt.Count -eq 1 -and $bt[0].ConnectionState -eq 'Connected' -and $bt[0].PhysicalKey.Length -eq 64) 'Multiple Bluetooth profiles aggregate; any connected endpoint wins.'
$endpoints[1].Connected=$null;$bt=@(ConvertTo-DWBluetoothStates $endpoints $key);Assert-Q ($bt[0].ConnectionState -eq 'Unknown') 'Unknown connection is not disconnected.'
$endpoints[1].Connected=$false;$bt=@(ConvertTo-DWBluetoothStates $endpoints $key);Assert-Q ($bt[0].ConnectionState -eq 'Disconnected') 'Only explicit disconnected state for every paired endpoint.'
# New direct signed-INF regression: no registry package needed; placeholder cannot confirm.
$p=@{Names=@('RME UFX+ USB 3.0');Fetcher=$fixture;InstalledReader={param($n,$p) @()};Architecture='AMD64';WindowsBuild=26100;InstalledDriverVersion='0.9.845.0'}
$r=Get-DeviceWatchMakerFinding @p;Assert-Q ($r.Result -eq 'UpdateAvailable' -and $r.Published -eq '1.0.37') 'Signed RME INF version 0.9.845.0 maps to older MADIface release.'
$p.InstalledDriverVersion='1.0.37.0';Assert-Q ((Get-DeviceWatchMakerFinding @p).Result -eq 'UpToDate') 'Signed RME INF version 1.0.37.0 equals package 1.0.37.'
$p.InstalledDriverVersion='1.0.0.0';Assert-Q ((Get-DeviceWatchMakerFinding @p).Result -eq 'CantCheck') 'Placeholder INF version cannot confirm.'
$j=Get-DWJabraRelease '<h1>Jabra Direct</h1>Release version 8.4.30601 Release version 8.5.32302 Firmware version 9.9.99999'
Assert-Q ($j.Version -eq '8.5.32302') 'Jabra compares labelled releases numerically and ignores firmware.'
Assert-Q ($null -eq (Get-DWStreamDeckRelease '{"articles":[{"title":"Elgato Stream Deck 9.0.0 Release Notes","html_url":"https://unapproved.invalid/hc/en-us/articles/123"}]}')) 'Nonofficial Elgato article rejected.'
$ambiguous={param($u) if ($u -like '*HelpDesk_Download*') {'<title>Synthetic Board WIFI - Support</title>'} elseif ($u -like '*GetPDOS*') {'{"Result":{"Obj":[{"Name":"Windows 11 64-bit","Id":"987"},{"Name":"Windows 11 x64","Id":"988"}]}}'} else {throw 'Ambiguous OS must not request drivers'}}
Assert-Q (-not (Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $board -Architecture AMD64 -WindowsBuild 26100 -Fetcher $ambiguous).Complete) 'Ambiguous ASUS OS list fails closed.'
Write-Output ('GPT PUBLISHER QA PASS: '+$n+' checks')
