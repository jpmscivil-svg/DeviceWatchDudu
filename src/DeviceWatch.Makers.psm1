# Publisher adapters. No device identifiers, serials or registry data are sent online.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.MakerEvidence.psm1')
# Reuse the existing 0.5.2 publisher implementation, not a second RME parser.
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.AsusInfMap.psm1')
$script:LegacyProviders=Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Providers.psm1') -PassThru
# CLAUDE (G25): every platform read below goes through Get-DWHostPlatform, which honours the replay's exported platform.
$script:Pages=@{
 RME='https://rme-audio.de/downloads.html'
 FaderPort='https://intl.presonus.com/products/faderport-daw-controller'
 StreamDeck='https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=5&sort_by=created_at&sort_order=desc'
 Jabra='https://www.jabra.com/support/release-notes/release-note-jabra-direct'
 Axiom='https://www.m-audio.com/legacy/axiom-61.html'
 LoopMIDI='https://www.tobias-erichsen.de/software/loopmidi.html'
 RtpMIDI='https://www.tobias-erichsen.de/software/rtpmidi.html'
 IntelBluetooth='https://www.intel.com/content/www/us/en/download/18649/intel-wireless-bluetooth-drivers-for-windows-10-and-windows-11.html'
 IntelWifi='https://www.intel.com/content/www/us/en/download/19351/intel-wireless-wi-fi-drivers-for-windows-10-and-windows-11.html';IntelDsa='https://www.intel.com/content/www/us/en/support/detect.html'
}
# Companion software each profile reads from Apps & Features (also used by the acceptance export, G20).
$script:AppCatalog=[ordered]@{
 RME=@{Names=@('RME MADIface USB Driver','RME MADIface USB','RME MADIface Driver','RME MADIFace');Publishers=@('RME','RME Audio','RME GmbH','RME Intelligent Audio Solutions')}
 FaderPort=@{Names=@('Universal Control','PreSonus Universal Control','Fender Universal Control');Publishers=@('PreSonus','PreSonus Audio Electronics','PreSonus Audio Electronics, Inc.','Fender','Fender Musical Instruments Corporation')}
 StreamDeck=@{Names=@('Stream Deck','Elgato Stream Deck');Publishers=@('Elgato','Elgato Systems GmbH','Corsair Memory, Inc.','CORSAIR')}
 Jabra=@{Names=@('Jabra Direct');Publishers=@('GN Audio A/S','GN Netcom A/S','Jabra')}
 LoopMIDI=@{Names=@('loopMIDI');Publishers=@('Tobias Erichsen')}
 RtpMIDI=@{Names=@('rtpMIDI');Publishers=@('Tobias Erichsen')}
}
function Get-DeviceWatchMakerAppCatalog { $script:AppCatalog }
# Exact, code-defined product aliases (also the only labels trusted for external search, G28).
$script:ProfileAliases=[ordered]@{
 RME=@('RME UFX+ USB 3.0','Fireface UFX+ USB 3.0','RME Fireface UFX+ USB 3.0','RME UFX+ USB','Fireface UFX+ USB','RME Fireface UFX+ USB')
 FaderPort=@('PreSonus FaderPort 2','FaderPort 2','PreSonus FaderPort (2018)','FaderPort (2018)')
 StreamDeck=@('Elgato Stream Deck','Elgato Stream Deck XL','Stream Deck XL','Stream Deck','Elgato Stream Deck MK.2','Stream Deck MK.2','Elgato Stream Deck Mini','Stream Deck Mini','Elgato Stream Deck +','Stream Deck +')
 Jabra=@('Jabra Speak 410','Jabra SPEAK 410 USB')
 Axiom=@('M-Audio Axiom 61','Axiom 61')
 TeVirtualMIDI=@('teVirtualMIDI','teVirtualMIDI64','teVirtualMIDI Driver','virtualMIDI','loopMIDI','rtpMIDI')
}
function Get-DWMakerProfile {
 param([string[]]$Names)
 # Exact aliases only. Unknown models remain unknown; VID alone is never enough.
 $keys=@($Names | ForEach-Object { ($_ -replace '\s+',' ').Trim() })
 $hits=@(foreach ($k in $script:ProfileAliases.Keys) { if (@($keys | Where-Object { $_ -in $script:ProfileAliases[$k] }).Count) { $k } })
 if ($hits.Count -eq 1) { return $hits[0] };return $null
}
function Get-DWMakerProfileLabel {
 # The code-defined alias a device name matched: a public product label, never a user-chosen string.
 param([string[]]$Names)
 $p=Get-DWMakerProfile $Names;if (-not $p) {return ''}
 foreach ($n in $Names) {$t=(([string]$n) -replace '\s+',' ').Trim();foreach ($al in $script:ProfileAliases[$p]) {if ($t -eq $al) {return $al}}}
 return ''
}
function Convert-DWPublisherText([string]$Html) {
 $s=[regex]::Replace($Html,'(?is)<(?:script|style)\b[^>]*>.*?</(?:script|style)>',' ')
 $s=[regex]::Replace($s,'(?is)<[^>]+>',' ')
 return (([Net.WebUtility]::HtmlDecode($s) -replace '\s+',' ').Trim())
}
function Get-DWRmeRelease {
 param([string]$Html,[string]$Product='Fireface UFX+')
 # Reject contradictory text/filename in this family before delegating parsing.
 foreach ($m in [regex]::Matches($Html,'(?s)<li[^>]*data-os="windows"[^>]*data-driver="driver"[^>]*>(.*?)</li>')) {
  $part=$m.Groups[1].Value
  $file=[regex]::Match($part,'driver_madiface_win_(\d+)\.zip')
  $ver=[regex]::Match($part,'version\s*<strong>\s*([0-9]+(?:\.[0-9]+){1,3})\s*</strong>')
  if ($file.Success -and $ver.Success -and ($ver.Groups[1].Value -replace '\.','') -cne $file.Groups[1].Value) {throw 'RME release text and filename disagree.'}
 }
 & $script:LegacyProviders {
  param($body,$product)
  $rows=@(Get-DWRmeDrivers $body | Where-Object {$_.Family -eq 'madiface' -and @($_.Products | Where-Object {$_ -ieq $product}).Count -gt 0})
  if ($rows.Count) { $r=@($rows | Sort-Object @{Expression={ConvertTo-DWRmeVersion $_.Version}} -Descending)[0]; [pscustomobject]@{Version=$r.Version;Date=$r.Date;Url=$script:RmeDownloadsUrl} }
 } $Html $Product
}
function Get-DWRmeComparison {
 param([string]$Installed,[string]$Published)
 # The INF DriverVer is the manufacturer's own version on this driver family.
 # Placeholder values remain unreadable. Use the original maker normalization.
 if (-not $Installed -or $Installed -match '^(?:0|1)\.0(?:\.0){0,2}$') {return 'Unknown'}
 & $script:LegacyProviders {param($a,$b) $x=ConvertTo-DWRmeVersion $a;$y=ConvertTo-DWRmeVersion $b;if ($null -eq $x -or $null -eq $y) {'Unknown'} elseif ($x -lt $y) {'Newer'} elseif ($x -eq $y) {'Equal'} else {'InstalledNewer'}} $Installed $Published
}
function Get-DWAppComparableVersion([string]$Product,[string]$Installed,[string]$Published) {
 if ($Product -ne 'StreamDeck' -or $Installed -notmatch '^\d+(\.\d+){1,3}$' -or $Published -notmatch '^\d+(\.\d+){1,3}$') {return $Installed}
 $n=@($Published.Split('.')).Count;$parts=@($Installed.Split('.'))
 return (@($parts[0..([Math]::Min($n,$parts.Count)-1)]) -join '.')
}
function Get-DWUniversalControlRelease([string]$Html) {
 $text=Convert-DWPublisherText $Html
 if ($text -notmatch '(?i)\bFaderPort\b') { return $null }
 $versions=@([regex]::Matches($text,'(?i)\bUniversal Control\s+v?(\d+\.\d+\.\d+(?:\.\d+)?)\s+Download\s*\(Windows\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
 if (-not $versions.Count) { return $null }
 [pscustomobject]@{Version=@($versions | Sort-Object {[version]$_} -Descending)[0];Date='';Url=$script:Pages.FaderPort}
}
function Get-DWStreamDeckRelease([string]$Html) {
 # The official Zendesk JSON endpoint works without relying on rendered HTML.
 try {$data=$Html | ConvertFrom-Json -ErrorAction Stop} catch {return $null}
 if (-not $data -or -not $data.PSObject.Properties['articles']) {return $null}
 $rows=@(foreach ($a in @($data.articles)) {
  if (-not $a -or -not $a.PSObject.Properties['title'] -or -not $a.PSObject.Properties['html_url']) {continue}
  $v=[regex]::Match([string]$a.title,'^Elgato Stream Deck (\d+\.\d+(?:\.\d+)?) Release Notes(?: \(Windows\))?$')
  if (-not $v.Success -or [string]$a.html_url -cnotmatch '^https://help\.elgato\.com/hc/en-us/articles/[0-9]+(?:-[A-Za-z0-9-]+)?$') {continue}
  if ($a.PSObject.Properties['draft'] -and $a.draft) {continue}
  $body=if ($a.PSObject.Properties['body']) {[string]$a.body} else {''}
  # Recorded article bodies list "Windows Elgato Stream Deck 7.6.1.msi" under Download Links.
  $windows=[regex]::IsMatch((Convert-DWPublisherText $body),'(?i)\bWindows\b[^.]{0,80}?Stream Deck '+[regex]::Escape($v.Groups[1].Value)+'\.msi\b')
  [pscustomobject]@{Version=$v.Groups[1].Value;Date=$(if ($a.PSObject.Properties['created_at']) {[string]$a.created_at} else {''});Url=[string]$a.html_url;Windows=$windows}
 })
 if (-not $rows.Count) {return $null}
 $latest=@($rows | Sort-Object {[version]$_.Version} -Descending)[0]
 if (@($rows | Where-Object Version -eq $latest.Version | Select-Object -ExpandProperty Url -Unique).Count -ne 1) {return $null}
 return $latest
}
function Get-DWJabraRelease([string]$Html) {
 $text=Convert-DWPublisherText $Html
 if ($text -notmatch '(?i)\bJabra Direct\b') {return $null}
 # The vendor release-note page contains a history, with explicit Release version labels.
 $versions=@([regex]::Matches($text,'(?i)\bRelease version\s*:?\s*(\d\.\d{1,2}\.\d{5})(?![\d.])') | ForEach-Object {$_.Groups[1].Value} | Sort-Object -Unique)
 if (-not $versions.Count) {return $null}
 [pscustomobject]@{Version=@($versions | Sort-Object {[version]$_} -Descending)[0];Date='';Url=$script:Pages.Jabra;Windows=[bool]($text -match '(?i)\bWindows\b')}
}
function Get-DWTobiasRelease([string]$Html,[string]$Product) {
 # Recorded 2026-11-29: the download link carries the version (loopMIDISetup_1_0_16_27.zip); the page text
 # states "Windows 7 up to Windows 10, 32 and 64 bit" and names no Windows 11 support.
 $m=[regex]::Matches($Html,'(?i)href="https://www\.tobias-erichsen\.de/wp-content/uploads/\d{4}/\d{2}/'+[regex]::Escape($Product)+'Setup_(\d+)_(\d+)_(\d+)_(\d+)\.zip"')
 $versions=@($m | ForEach-Object {($_.Groups[1].Value,$_.Groups[2].Value,$_.Groups[3].Value,$_.Groups[4].Value) -join '.'} | Sort-Object -Unique)
 if ($versions.Count -ne 1) {return $null}
 $text=Convert-DWPublisherText $Html
 $range=[regex]::Match($text,'(?i)Windows\s+(\d+)\s+up to\s+Windows\s+(\d+)')
 [pscustomobject]@{Version=$versions[0];MaxWindows=$(if ($range.Success) {[int]$range.Groups[2].Value} else {0})}
}
function Get-DWTeVirtualMidiFinding {
 param([hashtable]$Cache=@{},[hashtable]$ProgressState=@{},[switch]$Refresh,[scriptblock]$Fetcher,[scriptblock]$InstalledReader,[int]$WindowsBuild=0)
 # teVirtualMIDI has no release of its own: it ships inside Tobias Erichsen's loopMIDI and rtpMIDI.
 $method='Install the newest loopMIDI or rtpMIDI from tobias-erichsen.de; it carries the teVirtualMIDI driver.'
 try {
  if (-not $WindowsBuild) { $WindowsBuild=[int](& $script:LegacyProviders { Get-DWHostPlatform }).Build }
  $winMajor=if ($WindowsBuild -ge 22000) {11} else {10}
  $found=@(foreach ($product in @('loopMIDI','rtpMIDI')) {
   $entry=if ($product -eq 'loopMIDI') {$script:AppCatalog.LoopMIDI} else {$script:AppCatalog.RtpMIDI}
   $apps=if ($InstalledReader) {@(& $InstalledReader @($entry.Names) @($entry.Publishers))} else {@(Get-DeviceWatchInstalledMakerApps -ExactNames @($entry.Names) -ExactPublishers @($entry.Publishers))}
   $v=@($apps | ForEach-Object {$_.Version} | Select-Object -Unique)
   if ($v.Count -eq 1) {[pscustomobject]@{Product=$product;Installed=[string]$v[0]}}
  })
  if ($found.Count -ne 1) {
   $why=if ($found.Count) {'Both loopMIDI and rtpMIDI are installed; the teVirtualMIDI driver could have come from either.'} else {'Neither loopMIDI nor rtpMIDI is installed, so the teVirtualMIDI driver came with another program; that program''s publisher is the update source.'}
   return [pscustomobject]@{Product='TeVirtualMIDI';Scope='MakerApp';Installed='';Published='';Result='CantCheck';Evidence='Unavailable';Reason=$why;SourceUrl=$script:Pages.LoopMIDI;SourceDate='';UpdateMethod=$method}
  }
  $app=$found[0];$page=if ($app.Product -eq 'loopMIDI') {$script:Pages.LoopMIDI} else {$script:Pages.RtpMIDI}
  $latest=Get-DWTobiasRelease (Invoke-DWMakerPage $page $Cache $ProgressState -Refresh:$Refresh -Fetcher $Fetcher) $app.Product
  if ($null -eq $latest) {return [pscustomobject]@{Product='TeVirtualMIDI';Scope='MakerApp';Installed=$app.Installed;Published='';Result='CantCheck';Evidence='Unavailable';Reason=('The '+$app.Product+' page did not show one release.');SourceUrl=$page;SourceDate='';UpdateMethod=$method}}
  $f=Compare-DeviceWatchMakerEvidence -Product 'TeVirtualMIDI' -Scope 'MakerApp' -Installed $app.Installed -Published $latest.Version -SourceUrl $page -SourceDate '' -UpdateMethod $method -IdentityConfirmed $true -ApplicabilityConfirmed $true -Complete $true -SourceSucceeded $true
  $osNote=if ($latest.MaxWindows -and $winMajor -gt $latest.MaxWindows) {' The maker lists Windows '+$latest.MaxWindows+' as the newest supported version.'} else {''}
  if ($f.Result -eq 'UpToDate') {$f.Reason=($app.Product+' '+$app.Installed+' is the newest release the maker publishes; it carries the teVirtualMIDI driver.'+$osNote);return $f}
  if ($f.Result -eq 'UpdateAvailable' -and -not $osNote) {$f.Reason=($app.Product+' '+$latest.Version+' is available (installed '+$app.Installed+'); it carries the teVirtualMIDI driver.');return $f}
  $reason=if ($f.Result -eq 'UpdateAvailable') {$app.Product+' '+$latest.Version+' exists (installed '+$app.Installed+'), but the maker does not list this Windows version.'+$osNote} else {$f.Reason}
  return [pscustomobject]@{Product='TeVirtualMIDI';Scope='MakerApp';Installed=$app.Installed;Published=$latest.Version;Result='CantCheck';Evidence=$(if ($f.Result -eq 'UpdateAvailable') {'Possible'} else {'Unavailable'});Reason=$reason;SourceUrl=$page;SourceDate='';UpdateMethod=$method}
 } catch {return [pscustomobject]@{Product='TeVirtualMIDI';Scope='MakerApp';Installed='';Published='';Result='CantCheck';Evidence='Unavailable';Reason='Publisher lookup unavailable or malformed; no currency claim made.';SourceUrl=$script:Pages.LoopMIDI;SourceDate='';UpdateMethod=$method}}
}
function Test-DeviceWatchMakerLink([string]$Url) {
 if ($Url -in @($script:Pages.Values)) { return $true }
 if ($Url -cmatch '^https://www\.asus\.com/supportonly/(?:[A-Za-z0-9._-]|%20){2,180}/HelpDesk_Download/$') {return $true}
 if ($Url -cmatch '^https://www\.asus\.com/supportonly/(?:[a-z0-9._-]|%20){2,180}/helpdesk_download/$') {return $true}
 if ($Url -cmatch '^https://help\.elgato\.com/hc/en-us/articles/[0-9]+(?:-[A-Za-z0-9-]+)?$') { return $true }
 return $false
}
function Resolve-DWMakerRedirect([string]$From,[string]$Location) {
 # The redirect target, if it is https, on the same host, and ends with the same page name; otherwise ''.
 if (-not $Location) { return '' }
 try { $base=[Uri]$From; $to=New-Object Uri($base,$Location) } catch { return '' }
 if ($to.Scheme -ne 'https' -or $to.Host -ne $base.Host -or $to.UserInfo) { return '' }
 $leaf={param($u) ($u.AbsolutePath.TrimEnd('/') -split '/')[-1].ToLowerInvariant()}
 if ((& $leaf $to) -ne (& $leaf $base)) { return '' }
 return $to.AbsoluteUri
}
function Invoke-DWMakerPage {
 param([string]$Url,[hashtable]$Cache,[hashtable]$ProgressState,[switch]$Refresh,[scriptblock]$Fetcher)
 if (-not (Test-DeviceWatchMakerLink $Url)) { throw 'Unapproved publisher URL.' }
 if ($ProgressState.ContainsKey('CancelRequested') -and $ProgressState.CancelRequested) { throw 'Cancelled' }
 if ($Fetcher) { return [string](& $Fetcher $Url) }
 if (-not $Refresh -and $Cache.ContainsKey($Url) -and ([datetime]::UtcNow-$Cache[$Url].At).TotalMinutes -lt 30) { return $Cache[$Url].Html }
 $timeout=15
 if ($ProgressState -and $ProgressState.ContainsKey('DeadlineUtc')) { $timeout=[int][Math]::Min(15,[Math]::Floor(([datetime]$ProgressState.DeadlineUtc-[datetime]::UtcNow).TotalSeconds));if ($timeout -lt 1) { throw 'Deadline exceeded' } }
 # Redirects are disabled here. A changed publisher endpoint must be verified before adding it.
 $html=[string](Invoke-DWTapePoint -Kind 'http' -Key $Url -Argument @{U=$Url;T=$timeout} -Live { param($a)
  # 0.10: up to three redirects are followed, each one https, on the same host and ending in the same page name as the
  # address asked for (Jabra sends visitors to a regional copy of the same release notes and sets its region with a
  # cookie, so the cookies it sets are kept for those requests only). Anything else is still refused.
  $ws=New-Object Microsoft.PowerShell.Commands.WebRequestSession;$at=$a.U;$r=$null
  for ($hop=0;$hop -le 3;$hop++) {
   $rerr=$null;$r=Invoke-WebRequest -Uri $at -WebSession $ws -UseBasicParsing -MaximumRedirection 0 -TimeoutSec $a.T -Headers @{'User-Agent'='DeviceWatch'} -ErrorAction SilentlyContinue -ErrorVariable rerr
   if ($null -eq $r) { throw $(if (@($rerr).Count) { $rerr[0].Exception } else { 'Publisher page could not be read.' }) }
   if ([int]$r.StatusCode -notin @(301,302,303,307,308)) { break }
   $loc=[string]$r.Headers['Location'];$to=Resolve-DWMakerRedirect $a.U $loc
   $where='?';try {$where=(New-Object Uri(([Uri]$at),$loc)).AbsolutePath} catch {}
   if (-not $to) { throw ('Unexpected publisher response (redirect to '+$where+', HTTP '+[int]$r.StatusCode+').') }
   if ($hop -eq 3) { throw ('Unexpected publisher response (more than 3 redirects, last to '+$where+').') }
   $at=$to
  }
  if ([int]$r.StatusCode -ne 200 -or ([string]$r.Content).Length -gt 8000000) { throw ('Unexpected publisher response (HTTP '+[int]$r.StatusCode+').') }; [string]$r.Content })
 $Cache[$Url]=@{At=[datetime]::UtcNow;Html=$html};return $html
}
function Get-DeviceWatchMakerFinding {
 [CmdletBinding()]
 param([string[]]$Names,[hashtable]$Cache=@{},[hashtable]$ProgressState=@{},[switch]$Refresh,[scriptblock]$Fetcher,[scriptblock]$InstalledReader,[string]$Architecture='', [int]$WindowsBuild=0,[string]$InstalledDriverVersion='')
 $profile=Get-DWMakerProfile $Names
 if (-not $profile) { return $null }
 if ($profile -eq 'TeVirtualMIDI') { return Get-DWTeVirtualMidiFinding -Cache $Cache -ProgressState $ProgressState -Refresh:$Refresh -Fetcher $Fetcher -InstalledReader $InstalledReader -WindowsBuild $WindowsBuild }
 $scope=if ($profile -eq 'RME') {'Driver'} else {'MakerApp'}
 $evidence='Unavailable'
 $appNames=@();$publishers=@();$method='';$reason='';$lookupFault='';$latest=$null;$installed='';$source=$script:Pages[$profile]
 switch ($profile) {
  RME { $appNames=@($script:AppCatalog.RME.Names);$publishers=@($script:AppCatalog.RME.Publishers);$method='Open RME downloads. Firmware: use RME Flash Update Tool; installed firmware is not established.' }
  FaderPort { $appNames=@($script:AppCatalog.FaderPort.Names);$publishers=@($script:AppCatalog.FaderPort.Publishers);$method='Update Universal Control, then open it to check FaderPort firmware.' }
  StreamDeck { $appNames=@($script:AppCatalog.StreamDeck.Names);$publishers=@($script:AppCatalog.StreamDeck.Publishers);$method='Open Stream Deck release notes; check device firmware separately in Stream Deck.' }
  Jabra { $appNames=@($script:AppCatalog.Jabra.Names);$publishers=@($script:AppCatalog.Jabra.Publishers);$method='Open Jabra Direct; check Speak 410 firmware separately.' }
  Axiom { $scope='Support';$method='Open the official Axiom 61 legacy product page.' }
 }
 try {
  if (-not $Architecture) { $Architecture=[string](& $script:LegacyProviders { Get-DWHostPlatform }).Arch }
  if (-not $WindowsBuild) { $WindowsBuild=[int](& $script:LegacyProviders { Get-DWHostPlatform }).Build }
  $html=Invoke-DWMakerPage $source $Cache $ProgressState -Refresh:$Refresh -Fetcher $Fetcher
  if ($profile -eq 'Axiom') {
   if ((Convert-DWPublisherText $html) -match '(?i)\bAxiom\s+61\b') { $reason='Official legacy product. Current Windows support and firmware availability are not established; use the manufacturer legacy page.' } else { $reason='Legacy product page could not be identified.' }
  } else {
   # Real PC: the RME INF reports the placeholder 1.0.0.0, so the signed INF cannot be compared. The installed RME
   # driver package (registered program) then carries the version, as it did before the INF path existed.
   $driverVer=if ($profile -eq 'RME' -and $InstalledDriverVersion -and $InstalledDriverVersion -notmatch '^(?:0|1)\.0(?:\.0){0,2}$') {$InstalledDriverVersion} else {''}
   $apps=if ($driverVer) { @() } elseif ($InstalledReader) { @(& $InstalledReader $appNames $publishers) } else { @(Get-DeviceWatchInstalledMakerApps -ExactNames $appNames -ExactPublishers $publishers) }
   $versions=@($apps | ForEach-Object {$_.Version} | Select-Object -Unique)
   if ($versions.Count -eq 1) { $installed=[string]$versions[0] }
   if ($driverVer) { $installed=$driverVer } elseif ($profile -eq 'RME' -and -not $installed -and $InstalledDriverVersion) { $installed=$InstalledDriverVersion }
   $latest=switch ($profile) { RME { Get-DWRmeRelease $html };FaderPort { Get-DWUniversalControlRelease $html };StreamDeck { Get-DWStreamDeckRelease $html };Jabra { Get-DWJabraRelease $html } }
   # Windows applicability per publisher, from the recorded public sources (2026-11-29):
   #  RME: the parser requires the Windows driver row. Universal Control: only "vX Download (Windows)" rows are read.
   #  Stream Deck: the release article must list a Windows .msi download. Jabra Direct: one release line for
   #  Windows and macOS; 32-bit Windows was dropped, so x64 only.
   $win=($Architecture -eq 'AMD64' -and $WindowsBuild -ge 10240)
   $listsWindows=($null -ne $latest -and $null -ne $latest.PSObject.Properties['Windows'] -and [bool]$latest.Windows)
   $applicable=switch ($profile) { RME {$win};FaderPort {$win};StreamDeck {$win -and $listsWindows};Jabra {$win -and $listsWindows};default {$false} }
   if ($null -ne $latest) {
    $source=$latest.Url
    if ($profile -eq 'RME') {
     $comparison=if ($applicable) {Get-DWRmeComparison $installed $latest.Version} else {'Unknown'}
     $result=switch ($comparison) {'Newer' {'UpdateAvailable'};'Equal' {'UpToDate'};default {'CantCheck'}}
     $ev=switch ($comparison) {'Newer' {'Confirmed'};'Equal' {'Current'};default {'Unavailable'}}
     $why=switch ($comparison) {'Newer' {'A newer RME driver exists for this exact product.'};'Equal' {'Installed RME driver matches the listed release.'};'InstalledNewer' {'Installed RME driver is newer than the listed release; channel not established.'};default {'Installed RME driver version missing, placeholder, or platform not confirmed. Read the signed RME DriverVer or exact package version.'}}
     return [pscustomobject]@{Product=$profile;Scope=$scope;Installed=$installed;Published=$latest.Version;Result=$result;Evidence=$ev;Reason=$why;SourceUrl=$source;SourceDate=$latest.Date;UpdateMethod=$method}
    }
    # Elgato publishes 7.6.1 while the installer registers 7.6.1.<build>; compare only the parts it publishes.
    $compareInstalled=Get-DWAppComparableVersion $profile $installed $latest.Version
    $appLabel=switch ($profile) {FaderPort {'Universal Control'};StreamDeck {'Stream Deck app'};Jabra {'Jabra Direct'};default {'Companion software'}}
    $f=Compare-DeviceWatchMakerEvidence -Product $profile -Scope $scope -Installed $compareInstalled -Published $latest.Version -SourceUrl $source -SourceDate $latest.Date -UpdateMethod $method -IdentityConfirmed $true -ApplicabilityConfirmed $applicable -Complete $true -SourceSucceeded $true
    if ($f.Result -ne 'CantCheck') {
     $f.Installed=$installed
     $f.Reason=if ($f.Result -eq 'UpdateAvailable') {$appLabel+' '+$latest.Version+' is available for Windows (installed '+$installed+'). Device firmware is a separate check.'} else {$appLabel+' is the latest Windows release ('+$latest.Version+'). Device firmware is a separate check.'}
     return $f
    }
    $reason=if ($versions.Count -gt 1) {'More than one '+$appLabel+' version is registered; no comparison made.'} elseif ($versions.Count -eq 0) {$appLabel+' is not installed (or registers no version). Published Windows release: '+$latest.Version+'.'} elseif (-not $applicable) {'Publisher lists a release; Windows x64 applicability is not established.'} else {$f.Reason}
   } else { $reason='Publisher response did not contain a recognizable applicable release.' }
  }
 } catch { $reason='Publisher lookup unavailable or malformed; no currency claim made.'
  # Shape of the failure only (exception type and HTTP code), for diagnostics; never shown as the reason.
  $lookupFault=$_.Exception.GetType().Name+$(if ([string]$_.Exception.Message -match 'HTTP (\d{3})|\((\d{3})\)') {' HTTP '+$(if ($Matches[1]) {$Matches[1]} else {$Matches[2]})} else {''}) }
 [pscustomobject]@{Product=$profile;Scope=$scope;Installed=$installed;Published=$(if ($latest) {$latest.Version} else {''});Result='CantCheck';Evidence=$evidence;Reason=$reason;SourceUrl=$source;SourceDate=$(if ($latest) {$latest.Date} else {''});UpdateMethod=$method;LookupFault=$lookupFault}
}
Export-ModuleMember -Function Get-DeviceWatchMakerFinding,Get-DWMakerProfile,Get-DWRmeRelease,Get-DWUniversalControlRelease,Get-DWStreamDeckRelease,Get-DWJabraRelease,Test-DeviceWatchMakerLink
# ASUS's board-specific endpoint is a preview adapter. Exact page identity is checked first.
# The package version is NOT compared with a PnP INF version; that requires a verified mapping.
function Get-DWAsusField($o,[string[]]$Names) {
 if ($null -eq $o) {return ''}
 foreach ($name in $Names) {$p=$o.PSObject.Properties[$name];if ($p -and $null -ne $p.Value -and [string]$p.Value) {return [string]$p.Value}}
 return ''
}
function Get-DWAsusOSId($Data,[int]$Build) {
 if (-not $Data -or -not $Data.PSObject.Properties['Result'] -or -not $Data.Result -or -not $Data.Result.PSObject.Properties['Obj']) {return $null}
 $version=if ($Build -ge 22000) {'11'}else{'10'}
 $ids=@(foreach ($entry in @($Data.Result.Obj)) {
  $name=Get-DWAsusField $entry @('Name','OSName','OS','Title','DisplayName')
  $id=Get-DWAsusField $entry @('Id','OSId','Value')
  if ($name -match ('(?i)^Windows\s*'+$version+'\s*(?:\(?\s*(?:64\s*[- ]?\s*bit|x64|AMD64)\s*\)?)$') -and $id -match '^\d{1,6}$') {$id}
 })
 $unique=@($ids | Select-Object -Unique);if ($unique.Count -eq 1) {return $unique[0]};return $null
}
function Get-DWAsusPackageRows($Data) {
 if (-not $Data -or -not $Data.PSObject.Properties['Result'] -or -not $Data.Result -or -not $Data.Result.PSObject.Properties['Obj']) {throw 'Missing driver result list'}
 foreach ($group in @($Data.Result.Obj)) {
  $category=Get-DWAsusField $group @('Name','Title','Category')
  if (-not $category -or -not $group.PSObject.Properties['Files']) {continue}
  # Recorded categories (2026-11-29): LAN, Wireless, Chipset, Audio, VGA Drivers, Bluetooth, Thunderbolt, SATA,
  # plus 'Software and Utility' and 'Utilities: Armoury Crate', which are not drivers and stay out.
  if ($category -notmatch '(?i)^(Chipset|Audio|LAN|Wireless(?: LAN)?|Wi-?Fi|Bluetooth|Thunderbolt|Intel(?:\(R\))? ME(?: Firmware)?|Management Engine|SATA|VGA|Graphics|Network|RAID|USB)(?:\s+Drivers?)?$') {continue}
  foreach ($file in @($group.Files)) {
   $v=Get-DWAsusField $file @('Version','DriverVersion');$n=Get-DWAsusField $file @('Title','Name','Description');$date=Get-DWAsusField $file @('ReleaseDate','Date')
   if ($v -notmatch '^\d{1,9}(\.\d{1,9}){1,3}$' -or -not $n -or ($n+' '+(Get-DWAsusField $file @('Description'))) -match '(?i)\bbeta\b') {continue}
   # Same rule as the 0.5.2 BIOS reader: a file ASUS does not mark as released is not a release.
   if ($file.PSObject.Properties['IsRelease'] -and [string]$file.IsRelease -ne '1') {continue}
   [pscustomobject]@{Category=$category;Name=$n;Version=$v;Date=$date;Id=(Get-DWAsusField $file @('Id'))}
  }
 }
}
function Get-DeviceWatchAsusBoardPackages {
 [CmdletBinding()]
 param([string]$BoardMaker,[string]$BoardProduct,[int]$WindowsBuild=0,[string]$Architecture='', [scriptblock]$Fetcher,[hashtable]$ProgressState=@{})
 $result=[pscustomobject]@{Complete=$false;Packages=@();Url='';Reason='ASUS board identity or platform not established.'}
 if ($BoardMaker -notmatch '^(?i)(?:ASUS|ASUSTeK(?: COMPUTER INC\.)?)$' -or $BoardProduct -notmatch '^[A-Za-z0-9 ._-]{2,60}$') {return $result}
 try {
  if (-not $Architecture) {$Architecture=[string](& $script:LegacyProviders { Get-DWHostPlatform }).Arch}
  if (-not $WindowsBuild) {$WindowsBuild=[int](& $script:LegacyProviders { Get-DWHostPlatform }).Build}
  if ($Architecture -ne 'AMD64' -or $WindowsBuild -lt 10240) {return $result}
  $model=[Uri]::EscapeDataString($BoardProduct.Trim())
  # ASUS answers the mixed-case page address with a 301 to its lower-case form (recorded on the runner,
  # 2026-11-29). Requests refuse redirects, so ask for the canonical lower-case address directly.
  $page='https://www.asus.com/supportonly/'+$model.ToLowerInvariant()+'/helpdesk_download/'
  $stage='board page'
  $osApi='https://www.asus.com/support/api/product.asmx/GetPDOS?website=global&model='+$model
  $read={param($url)
   if ($ProgressState.ContainsKey('CancelRequested') -and $ProgressState.CancelRequested) {throw 'Cancelled'}
   if ($Fetcher) {return [string](& $Fetcher $url)}
   $t=15;if ($ProgressState.ContainsKey('DeadlineUtc')) {$t=[int][Math]::Min(15,[Math]::Floor(([datetime]$ProgressState.DeadlineUtc-[datetime]::UtcNow).TotalSeconds));if ($t -lt 1) {throw 'Deadline'}}
   return [string](Invoke-DWTapePoint -Kind 'http' -Key $url -Argument @{U=$url;T=$t} -Live { param($a) $r=Invoke-WebRequest -Uri $a.U -UseBasicParsing -MaximumRedirection 0 -TimeoutSec $a.T -ErrorAction Stop
    if ([int]$r.StatusCode -ne 200 -or ([string]$r.Content).Length -gt 8000000) {throw 'Unexpected response'};[string]$r.Content })
  }
  $html=& $read $page
  $title=[regex]::Match($html,'(?is)<title>\s*(.*?)\s*</title>').Groups[1].Value
  $named=([regex]::Match([Net.WebUtility]::HtmlDecode($title),'^(.+?)\s+-\s+Support').Groups[1].Value -replace '[^A-Za-z0-9]','').ToUpperInvariant()
  if ($named -cne ($BoardProduct -replace '[^A-Za-z0-9]','').ToUpperInvariant()) {throw 'Board page identity not verified'}
  $result.Url=$page
  $stage='OS list'
  $osData=(& $read $osApi) | ConvertFrom-Json -ErrorAction Stop
  $os=Get-DWAsusOSId $osData $WindowsBuild
  if (-not $os) {throw 'OS choice unavailable or ambiguous'}
  $stage='driver list'
  $api='https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model='+$model+'&osid='+$os
  $data=(& $read $api) | ConvertFrom-Json -ErrorAction Stop
  $packages=@(Get-DWAsusPackageRows $data)
  if (-not $packages.Count) {throw 'Board driver list was empty or unrecognized'}
  $result.Packages=$packages;$result.Complete=$true;$result.Reason='Board-specific packages listed. Installed package-to-INF mapping is not yet verified, so no update or current claim is made.'
 } catch {$result.Reason='ASUS board-driver source unavailable, unverified or malformed at '+$(if (Get-Variable stage -ErrorAction SilentlyContinue) {$stage}else{'platform detection'})+'.'}
 return $result
}
Export-ModuleMember -Function Get-DeviceWatchAsusBoardPackages
# ---------------------------------------------------------------------------------------------
# CLAUDE: ASUS package -> installed driver mapping (Phase 1 item 2).
# The map is built on a runner from ASUS's own packages (tools/claude/Build-ClaudeAsusInfMap.ps1): for
# each package, every INF's DriverVer and the exact hardware IDs it installs on. A device is matched
# only when one of its own Windows hardware IDs equals an INF hardware ID, and the INF DriverVer is
# compared with the installed driver version. Package version numbers are never compared directly.
# ---------------------------------------------------------------------------------------------
$script:AsusInfMap=$null
function Get-DWAsusInfMap { if (-not $script:AsusInfMap) {$script:AsusInfMap=Get-DWAsusInfMapData};return $script:AsusInfMap }
function Get-DWAsusRowValue($o,[string]$n,$d=$null) {if ($null -ne $o) {$p=$o.PSObject.Properties[$n];if ($p -and $null -ne $p.Value) {return $p.Value}};return $d}
function ConvertTo-DWAsusVersion([string]$Text) {$v=$null;if ($Text -match '^\d{1,9}(\.\d{1,9}){1,3}$' -and [version]::TryParse($Text,[ref]$v)) {return [version]::new($v.Major,$v.Minor,[Math]::Max(0,$v.Build),[Math]::Max(0,$v.Revision))};return $null}
function Compare-DeviceWatchAsusBoardDrivers {
 [CmdletBinding()]
 param($Board,[AllowEmptyCollection()][object[]]$Rows=@(),[string]$BoardProduct='',[int]$WindowsBuild=0,$Map=$null)
 $out=New-Object 'System.Collections.Generic.List[object]'
 if ($null -eq $Board -or -not $Board.Complete) {return [pscustomobject]@{Findings=@();Unmapped=0;Mapped=0}}
 if ($null -eq $Map) {$Map=Get-DWAsusInfMap}
 $norm={param($t) (([string]$t) -replace '[^A-Za-z0-9]','').ToUpperInvariant()}
 if ((& $norm $Map.Board) -cne (& $norm $BoardProduct)) {return [pscustomobject]@{Findings=@();Unmapped=@($Board.Packages).Count;Mapped=0}}
 $os=if ($WindowsBuild -ge 22000) {'52'} else {'45'}
 $byId=@{};foreach ($p in @($Map.Packages)) {$byId[[string]$p.Id]=$p}
 $index=@{};$unmapped=0;$mapped=0;$stale=@{}
 # A listed package missing from the map matters only if ASUS published it after every mapped package of its
 # category (a new release since the map was built). Older history packages are superseded and skipped.
 $newest=@{};foreach ($lp in @($Board.Packages)) {$mp=$byId[[string]$lp.Id];if ($mp -and [string]$mp.Version -eq [string]$lp.Version) {$c=[string]$lp.Category;if (-not $newest.ContainsKey($c) -or [string]$lp.Date -gt $newest[$c]) {$newest[$c]=[string]$lp.Date}}}
 foreach ($lp in @($Board.Packages)) {
  $mp=$byId[[string]$lp.Id]
  if ($null -eq $mp -or -not $mp.Read -or [string]$mp.Version -ne [string]$lp.Version) {if (-not $newest.ContainsKey([string]$lp.Category) -or [string]$lp.Date -gt $newest[[string]$lp.Category]) {$unmapped++;$stale[[string]$lp.Category]=$true};continue}
  if (@($mp.Os) -notcontains $os) {continue}
  $mapped++
  $infs=[object[]]$mp.Infs
  for ($ii=0;$ii -lt $infs.Length;$ii++) {$inf=$infs[$ii];$dv=ConvertTo-DWAsusVersion ([string]$inf.DriverVer);if ($null -eq $dv) {continue}
   $ids=[string[]]$inf.Ids
   foreach ($id in $ids) {$k=([string]$id).ToUpperInvariant();if (-not $index.ContainsKey($k)) {$index[$k]=New-Object 'System.Collections.Generic.List[object]'};$index[$k].Add([pscustomobject]@{Package=$lp;DriverVer=$dv;DriverText=[string]$inf.DriverVer;InfProvider=$(if ($inf.PSObject.Properties['Provider']) {[string]$inf.Provider} else {''})})}}
 }
 foreach ($row in $Rows) {
  if ($null -eq $row -or [string](Get-DWAsusRowValue $row 'Kind' '') -ne 'driver') {continue}
  $hits=@(foreach ($h in @(Get-DWAsusRowValue $row 'PrivateHardwareIds' @())) {$k=([string]$h).ToUpperInvariant();if ($index.ContainsKey($k)) {$index[$k].ToArray()}})
  # 0.10 (owner's log: Intel I226-V and Marvell AQtion never matched): some ASUS INFs name a chip only by its bare
  # PCI vendor and device ID (PCI\VEN_1D6A&DEV_04C0). Windows lists that form among the device's compatible IDs, not its
  # hardware IDs. Only that exact bare PCI form is used, and only when no hardware ID matched.
  $byChip=$false
  if (-not $hits.Count) {$hits=@(foreach ($h in @(Get-DWAsusRowValue $row 'PrivateCompatibleIds' @())) {$k=([string]$h).ToUpperInvariant();if ($k -cmatch '^PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}$' -and $index.ContainsKey($k)) {$index[$k].ToArray()}});$byChip=($hits.Count -gt 0)}
  if (-not $hits.Count) {continue}
  $vendor=([string]$hits[0].Package.Name -split '\s+')[0] -replace '\(R\)$',''
  # Round 12: whose driver it is comes from the INF's own provider when the map has it; an Intel Thunderbolt package
  # also carries ITE's and Texas Instruments' USB-C drivers. One provider for all matching INFs, or the package name.
  $infVendors=@($hits | Where-Object {$_.InfProvider} | ForEach-Object {(([string]$_.InfProvider -split '[\s,]+')[0]) -replace '\(R\)$',''} | Select-Object -Unique)
  if ($infVendors.Count -eq 1 -and $infVendors[0]) {$vendor=$infVendors[0]}
  $provider=[string](Get-DWAsusRowValue $row 'Provider' '');$installedText=[string](Get-DWAsusRowValue $row 'InstalledVersion' '');$installed=ConvertTo-DWAsusVersion $installedText
  $base=[ordered]@{RowId=[string](Get-DWAsusRowValue $row 'Id' '');Installed=$installedText;Published='';Package='';PackageDate='';Result='CantCheck';Evidence='Unavailable';Reason='';MatchedBy=$(if ($byChip) {'chip'} else {'hardware'})}
  if ($provider -notmatch ('^(?i)'+[regex]::Escape($vendor))) {
   $best=@($hits | Sort-Object DriverVer -Descending)[0]
   $base.Published=$best.DriverText;$base.Package=$best.Package.Name;$base.PackageDate=$best.Package.Date
   $base.Reason=('ASUS offers '+$best.Package.Name+' (driver '+$best.DriverText+') for this exact device; the installed driver is from '+$(if ($provider) {$provider} else {'another provider'})+', so the versions are not comparable.')
   $out.Add([pscustomobject]$base);continue
  }
  if ($null -eq $installed) {$base.Reason='The installed driver version could not be read, so ASUS''s package cannot be compared.';$out.Add([pscustomobject]$base);continue}
  # Real PC: Windows's own drivers carry the Windows build number (10.0.26100.x). A board package INF for the same
  # device (Intel PMT 10.1.49.10) uses a different numbering scheme and is not "newer".
  $winNum={param($t) [string]$t -match '^10\.0\.[12][0-9]{4}\.'}
  $same=@($hits | Where-Object {(& $winNum $_.DriverText) -eq (& $winNum $installedText)})
  if (-not $same.Count) {$best=@($hits | Sort-Object DriverVer -Descending)[0];$base.Published=$best.DriverText;$base.Package=$best.Package.Name;$base.PackageDate=$best.Package.Date
   $base.Reason=('The installed driver '+$installedText+' uses Windows''s own version numbering; ASUS''s '+$best.Package.Name+' installs '+$best.DriverText+', a different numbering scheme, so the versions are not compared.');$out.Add([pscustomobject]$base);continue}
  $hits=$same
  # One package may carry two driver branches for the same device (Intel I226: 1.1.4.x and 2.1.x in one zip).
  # Only then compare within the installed branch; different versions across packages are just release history.
  $multi=@($hits | Group-Object {[string]$_.Package.Id} | Where-Object {@($_.Group | ForEach-Object {[string]$_.DriverVer} | Select-Object -Unique).Count -gt 1})
  $branchKey=''+$installed.Major+'.'+$installed.Minor
  $branches=@($hits | Group-Object {''+$_.DriverVer.Major+'.'+$_.DriverVer.Minor})
  $pool=@(if (-not $multi.Count) {$hits} else {$hits | Where-Object {(''+$_.DriverVer.Major+'.'+$_.DriverVer.Minor) -eq $branchKey}})   # @() outside: an if-statement unwraps one item
  if (-not $pool.Count) {$base.Reason=('ASUS''s packages carry more than one driver branch for this device ('+((@($branches | ForEach-Object Name)) -join ', ')+') and none matches the installed '+$installedText+'.');$out.Add([pscustomobject]$base);continue}
  $best=@($pool | Sort-Object DriverVer,{[string]$_.Package.Date} -Descending)[0]
  $base.Published=$best.DriverText;$base.Package=$best.Package.Name;$base.PackageDate=$best.Package.Date
  if ($installed -lt $best.DriverVer) {$base.Result='UpdateAvailable';$base.Evidence='Confirmed';$base.Reason=('ASUS''s '+$best.Package.Name+' ('+$best.Package.Date+') installs driver '+$best.DriverText+' on this exact device; installed '+$installedText+'.')}
  elseif ($stale.ContainsKey([string]$best.Package.Category)) {$base.Reason=('ASUS lists a newer '+$best.Package.Category+' package that is not in the local package map yet, so "up to date" cannot be confirmed (mapped newest: '+$best.DriverText+').')}
  else {$base.Result='UpToDate';$base.Evidence='Current';$base.Reason=('Installed '+$installedText+' matches or is newer than the newest driver ASUS publishes for this exact device on this board ('+$best.DriverText+', '+$best.Package.Name+').')}
  $out.Add([pscustomobject]$base)
 }
 foreach ($f in $out) {if ($f.MatchedBy -eq 'chip') {$f.Reason=($f.Reason+' (Matched by the chip ID that ASUS''s driver package lists for this device.)').Trim()}}
 [pscustomobject]@{Findings=@($out.ToArray());Unmapped=$unmapped;Mapped=$mapped}
}
function Set-DeviceWatchAsusBoardFindings {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Rows=@(),$Comparison,[string]$PageUrl='')
 $byId=@{};foreach ($f in @($Comparison.Findings)) {$byId[$f.RowId]=$f}
 foreach ($row in $Rows) {
  $id=[string](Get-DWAsusRowValue $row 'Id' '');if (-not $byId.ContainsKey($id)) {continue};$f=$byId[$id]
  $summary='ASUS board support: '+$f.Reason
  $wu=[string](Get-DWAsusRowValue $row 'WindowsUpdateTitle' '')
  $confirmed=([string](Get-DWAsusRowValue $row 'Status' '') -eq 'Available' -and [string](Get-DWAsusRowValue $row 'Evidence' '') -eq 'Confirmed')
  # Never overwrite a Windows Update offer or another confirmed update; show ASUS's answer beside it.
  $row | Add-Member NoteProperty ManufacturerResult $summary -Force
  # Round 11 review: "ASUS's newest is installed" is board-maker evidence, not proof that no newer compatible
  # driver exists. A possible newer driver from another source (Microsoft Update Catalog) or another source's
  # own "current" claim stays, with ASUS's answer added beside it.
  $prevEv=[string](Get-DWAsusRowValue $row 'Evidence' ''); $prevSt=[string](Get-DWAsusRowValue $row 'Status' '')
  # A board-maker "latest installed" is up to date only when the global source (Microsoft Update Catalog) was
  # actually checked for this device and showed nothing newer; otherwise a newer compatible driver is not ruled out.
  $cat=[string](Get-DWAsusRowValue $row 'CatalogResult' '')
  # Final review: only conclusive catalog evidence counts - nothing listed for this exact device (NotFound, after the
  # check device confirmed the catalog answers), or the installed version equals/exceeds the newest exact match for
  # this Windows and architecture. A compatible-ID-only match or an unconfirmed platform match is not conclusive.
  $catChecked=($cat -in @('NotFound','Current','InstalledNewer'))
  # Round 13 (GPT decision E, option B1): ASUS's newest plus no Windows Update offer does not establish that the
  # installed driver is globally current. Only a completed catalog check does; otherwise each source's own result is
  # reported and the device stays "Unable to verify". (Option B's "verified sources" claim is withdrawn.)
  if ($f.Result -eq 'UpToDate' -and $prevEv -ne 'Possible' -and -not ($prevSt -eq 'Current' -and $prevEv -eq 'Current') -and -not $catChecked) {
   $catWhy=if ($cat -eq 'CompatibleOnly') {' The Microsoft Update Catalog matched this device only by a compatible ID, which does not show whether a newer driver for this exact device exists.'} elseif ($cat -eq 'CurrentUnconfirmed') {' The Microsoft Update Catalog''s newest match is not confirmed for this Windows version and architecture, so it does not show the installed driver is the newest.'} elseif ($cat -eq 'Stopped') {' The Microsoft Update Catalog check stopped at its time limit before this device, so a newer compatible driver is not ruled out.'} elseif ([bool](Get-DWAsusRowValue $row 'CatalogUnavailable' $false)) {' The Microsoft Update Catalog was unavailable from this PC, so a newer compatible driver is not ruled out.'} else {' The Microsoft Update Catalog was not checked for this device here, so a newer compatible driver is not ruled out.'}
   $wp=[string](Get-DWAsusRowValue $row 'WindowsUpdateProof' '')
   $wuWhy=switch ($wp) { 'NoOffer' {' Windows Update (complete scan of this PC, optional drivers included, hidden offers not searched) offered no driver for this device; it offers only drivers targeted at this PC, so that does not show the driver is the newest.'} 'HiddenOffer' {' Windows Update has a driver offer for this device that was hidden on this PC.'} 'Restricted' {' Windows Update on this PC is restricted ('+[string](Get-DWAsusRowValue $row 'WindowsUpdatePolicy' '')+'), so a missing offer shows nothing.'} 'NotProof' {' The Windows Update scan did not complete, so a missing offer shows nothing.'} default {''} }
   $row | Add-Member NoteProperty MatchDetails ((([string](Get-DWAsusRowValue $row 'MatchDetails' ''))+' '+$summary+$catWhy+$wuWhy).Trim()) -Force
   $row | Add-Member NoteProperty StatusLabel ('Latest ASUS driver installed ('+$f.Published+'); not confirmed as the newest') -Force
   $row | Add-Member NoteProperty BoardLatest $true -Force   # 0.10: presentation only ("Latest from your board maker"); not a claim
   continue
  }
  if ($f.Result -eq 'UpToDate' -and ($prevEv -eq 'Possible' -or ($prevSt -eq 'Current' -and $prevEv -eq 'Current'))) {
   $row | Add-Member NoteProperty MatchDetails ((([string](Get-DWAsusRowValue $row 'MatchDetails' ''))+' '+$summary).Trim()) -Force
   if ($prevEv -eq 'Possible') {$row | Add-Member NoteProperty StatusLabel ('Latest ASUS driver installed ('+$f.Published+'); a newer driver may exist') -Force}
   continue
  }
  if ($wu -or $confirmed -or $f.Result -eq 'CantCheck') {if ($f.Result -eq 'CantCheck' -and -not $wu -and -not $confirmed) {$row | Add-Member NoteProperty MatchDetails ((([string](Get-DWAsusRowValue $row 'MatchDetails' ''))+' '+$summary).Trim()) -Force};continue}
  $row | Add-Member NoteProperty Status $(if ($f.Result -eq 'UpdateAvailable') {'Available'} else {'Current'}) -Force
  $row | Add-Member NoteProperty Evidence $f.Evidence -Force
  $row | Add-Member NoteProperty AvailableVersion $f.Published -Force
  $row | Add-Member NoteProperty StatusLabel $(if ($f.Result -eq 'UpdateAvailable') {'Newer ASUS driver: '+$f.Published} else {'Latest ASUS driver installed'}) -Force
  $row | Add-Member NoteProperty SourceName ('ASUS board support: '+$f.Package) -Force
  # Other sources' findings for this row (Microsoft Update Catalog, Intel) stay beside ASUS's answer.
  $prior=[string](Get-DWAsusRowValue $row 'MatchDetails' '')
  $row | Add-Member NoteProperty MatchDetails (($f.Reason+$(if ($prior -and $prior -notmatch '^(Not verified|Review)$') {' Other sources: '+$prior} else {''})).Trim()) -Force
  if ($PageUrl -and (Test-DeviceWatchMakerLink $PageUrl)) {$row | Add-Member NoteProperty ActionTarget $PageUrl -Force;$row | Add-Member NoteProperty SourceUrl $PageUrl -Force;$row | Add-Member NoteProperty ActionLabel 'Open the board''s driver page' -Force}
  $row | Add-Member NoteProperty ManufacturerCheckedAt ([datetime]::UtcNow.ToString('o')) -Force
 }
}
# ---------------------------------------------------------------------------------------------
# Intel Wi-Fi (Round 11 review): Intel's current Windows Wi-Fi package page states which driver version the
# package installs on which adapters. Only an adapter the page lists by name, on 64-bit Windows 10/11, is
# compared. Nothing is downloaded. If Intel's site refuses the request, no claim is made and the reason says so.
# ---------------------------------------------------------------------------------------------
function Get-DWIntelWifiAdapter([string]$Name) {
 $m=[regex]::Match([string]$Name,'(?i)\b(BE2\d{2}|AX\d{3}|9560|9462|9461|9260)\b')
 if ($m.Success -and $Name -match '(?i)Wi-?Fi|Wireless' -and $Name -notmatch '(?i)Bluetooth') { return $m.Groups[1].Value.ToUpperInvariant() }
 return ''
}
function Get-DWIntelWifiRelease {
 param([string]$Html,[string]$Adapter)
 $t=Convert-DWPublisherText $Html
 if (-not $Adapter) { return $null }
 $rx='(?i)(?<![A-Z0-9])'+[regex]::Escape($Adapter)+'(?![0-9])'
 $hits=New-Object 'System.Collections.Generic.List[object]'
 # Form 1: "The 24.80.0 package installs the Wi-Fi driver version 24.80.0.2 for the following Intel(R) Wireless Adapters: ... - Intel(R) Wi-Fi 6E AX211 ..."
 foreach ($m in [regex]::Matches($t,'(?i)The (\d+\.\d+\.\d+) package installs the Wi-Fi driver version (\d+(?:\.\d+){3}) for the following Intel\W{0,3}\s*Wireless Adapters:(.{0,2500}?)(?=Notes|Purpose|The \d+\.\d+\.\d+ package|$)')) {
  $list=$m.Groups[3].Value
  if ($list -match $rx) { $hits.Add([pscustomobject]@{Package=$m.Groups[1].Value;Driver=$m.Groups[2].Value;Windows11=($list -match '(?i)Windows\s*11');Windows64=($list -match '(?i)64-bit')}) }
 }
 # Form 2: "The 24.20.2 package installs ... - 24.20.2.1 for BE213, BE211, ..., AX211, ..."
 foreach ($m in [regex]::Matches($t,'(?i)The (\d+\.\d+\.\d+) package installs the Windows.{0,60}?Wi-Fi drivers? for the following Intel\W{0,3}\s*Wireless Adapters:(.{0,2500}?)(?=Notes|Purpose|The \d+\.\d+\.\d+ package|$)')) {
  $sec=$m.Groups[2].Value
  foreach ($l in [regex]::Matches($sec,'(\d+(?:\.\d+){3}) for ([A-Z0-9 ,]+)')) { if ($l.Groups[2].Value -match $rx) { $hits.Add([pscustomobject]@{Package=$m.Groups[1].Value;Driver=$l.Groups[1].Value;Windows11=($sec -match '(?i)Windows\s*11');Windows64=($sec -match '(?i)64-bit')}) } }
 }
 $drivers=@($hits | ForEach-Object Driver | Select-Object -Unique)
 if ($drivers.Count -ne 1) { return $null }   # not listed, or listed with two different versions
 $h=$hits[0]; [pscustomobject]@{Package=$h.Package;Driver=$h.Driver;Windows11=$h.Windows11;Windows64=$h.Windows64;Url=$script:Pages.IntelWifi}
}
function Update-DeviceWatchIntelWifiDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState=@{},[hashtable]$Cache=@{},[scriptblock]$Fetcher,[int]$WindowsBuild=0,[string]$Architecture='')
 $rows=@($Items | Where-Object { [string](Get-DWAsusRowValue $_ 'Kind' '') -eq 'driver' -and [string](Get-DWAsusRowValue $_ 'Provider' '') -match '(?i)^Intel' -and (Get-DWIntelWifiAdapter ([string](Get-DWAsusRowValue $_ 'Name' ''))) -and @(@(Get-DWAsusRowValue $_ 'PrivateHardwareIds' @()) | Where-Object { [string]$_ -match '^(?i)PCI\\VEN_8086&' }).Count })
 if (-not $rows.Count) { return }
 if (-not $Architecture) { $Architecture=[string](& $script:LegacyProviders { Get-DWHostPlatform }).Arch }
 if (-not $WindowsBuild) { $WindowsBuild=[int](& $script:LegacyProviders { Get-DWHostPlatform }).Build }
 $note={param($r,$text) $r | Add-Member NoteProperty MatchDetails ((([string](Get-DWAsusRowValue $r 'MatchDetails' ''))+' '+$text).Trim()) -Force}
 $html=$null;$why=''
 try { if ($ProgressState) { $ProgressState['Phase']='Checking Intel Wi-Fi driver release...' }; $html=Invoke-DWMakerPage $script:Pages.IntelWifi $Cache $ProgressState -Fetcher $Fetcher }
 catch { $why=if ([string]$_.Exception.Message -match '403|Forbidden') {'Intel''s Wi-Fi driver page refused the request'} else {'Intel''s Wi-Fi driver page could not be read'} }
 foreach ($row in $rows) {
  $adapter=Get-DWIntelWifiAdapter ([string](Get-DWAsusRowValue $row 'Name' ''))
  if ($null -eq $html) {& $note $row ($why+', so Intel''s version for the '+$adapter+' was not checked. Intel''s Driver & Support Assistant checks it on this PC.')
   # Round 12: stays "Unable to verify"; the action points to Intel's official update assistant unless another source already set one.
   if (-not [string](Get-DWAsusRowValue $row 'ActionTarget' '')) {$row | Add-Member NoteProperty ActionTarget $script:Pages.IntelDsa -Force;$row | Add-Member NoteProperty ActionLabel 'Open Intel Driver & Support Assistant' -Force;$row | Add-Member NoteProperty SourceUrl $script:Pages.IntelDsa -Force}
   continue}
  $rel=Get-DWIntelWifiRelease $html $adapter
  if ($null -eq $rel) {& $note $row ('Intel''s current Wi-Fi package page does not name one driver version for the '+$adapter+'.');continue}
  $applicable=($Architecture -eq 'AMD64' -and $WindowsBuild -ge 10240 -and $rel.Windows64 -and ($WindowsBuild -lt 22000 -or $rel.Windows11))
  if (-not $applicable) {& $note $row ('Intel''s Wi-Fi package '+$rel.Package+' (driver '+$rel.Driver+') is for 64-bit Windows 10/11 on x64; it is not confirmed for this Windows and processor.');continue}
  $inst=$null;$pub=$null;[void][version]::TryParse([string](Get-DWAsusRowValue $row 'InstalledVersion' ''),[ref]$inst);[void][version]::TryParse($rel.Driver,[ref]$pub)
  if ($null -eq $inst -or $null -eq $pub) {& $note $row ('Intel lists driver '+$rel.Driver+' for the '+$adapter+', but the installed version could not be read.');continue}
  $hasOffer=[bool][string](Get-DWAsusRowValue $row 'WindowsUpdateTitle' '')
  # A possible newer driver from another source (Microsoft Update Catalog) stays; Intel's answer is added beside it.
  $other=$null;[void][version]::TryParse([string](Get-DWAsusRowValue $row 'AvailableVersion' ''),[ref]$other)
  if ([string](Get-DWAsusRowValue $row 'Evidence' '') -eq 'Possible' -and $null -ne $other -and $other -gt $pub) {& $note $row ('Intel''s current Wi-Fi package '+$rel.Package+' installs driver '+$rel.Driver+' on the '+$adapter+'.');continue}
  $src={param($r) $r | Add-Member NoteProperty SourceName ('Intel Wi-Fi package '+$rel.Package) -Force; $r | Add-Member NoteProperty SourceUrl $rel.Url -Force; $r | Add-Member NoteProperty ActionTarget $rel.Url -Force; $r | Add-Member NoteProperty ActionLabel 'Open Intel''s Wi-Fi driver page' -Force; $r | Add-Member NoteProperty ManufacturerCheckedAt ([datetime]::UtcNow.ToString('o')) -Force}
  if ($inst -lt $pub) {
   if (-not $hasOffer) {$row | Add-Member NoteProperty Status 'Available' -Force; $row | Add-Member NoteProperty Evidence 'Confirmed' -Force; $row | Add-Member NoteProperty AvailableVersion $rel.Driver -Force; $row | Add-Member NoteProperty StatusLabel ('Newer Intel Wi-Fi driver: '+$rel.Driver) -Force; & $src $row}
   $row | Add-Member NoteProperty MatchDetails ('Intel''s Wi-Fi package '+$rel.Package+' installs driver '+$rel.Driver+' on the '+$adapter+'; installed '+$inst.ToString()+'.') -Force
  } elseif ($inst -eq $pub) {
   if (-not $hasOffer) {$row | Add-Member NoteProperty Status 'Current' -Force; $row | Add-Member NoteProperty Evidence 'Current' -Force; $row | Add-Member NoteProperty AvailableVersion $rel.Driver -Force; $row | Add-Member NoteProperty StatusLabel 'Latest Intel Wi-Fi driver installed' -Force; & $src $row}
   $row | Add-Member NoteProperty MatchDetails ('Installed '+$inst.ToString()+' is the driver Intel''s current Wi-Fi package '+$rel.Package+' installs on the '+$adapter+'.') -Force
  } else {& $note $row ('The installed '+$inst.ToString()+' is newer than the driver in Intel''s current Wi-Fi package ('+$rel.Driver+'); its release channel is not established.')}
 }
}
# ---------------------------------------------------------------------------------------------
# 0.10 Intel Bluetooth: the Bluetooth half of an Intel Wi-Fi/Bluetooth card has its own driver package and page. The
# Bluetooth device's name does not say which adapter it is, so the adapter comes from the Intel Wi-Fi device of the
# same PC (one combo card); with no single Intel Wi-Fi adapter, nothing is compared. Same rules as Wi-Fi: only a
# version the page states for that adapter, on 64-bit Windows 10/11, is compared; a refused page makes no claim.
# ---------------------------------------------------------------------------------------------
function Test-DWIntelBluetoothRow($Row) {
 return ([string](Get-DWAsusRowValue $Row 'Kind' '') -eq 'driver' -and [string](Get-DWAsusRowValue $Row 'Provider' '') -match '(?i)^Intel' -and [string](Get-DWAsusRowValue $Row 'Name' '') -match '(?i)^Intel.{0,4}\s*Wireless Bluetooth' -and @(@(Get-DWAsusRowValue $Row 'PrivateHardwareIds' @()) | Where-Object { [string]$_ -match '^(?i)USB\\VID_8087&' }).Count -gt 0)
}
function Get-DWIntelBluetoothRelease {
 param([string]$Html,[string]$Adapter)
 if (-not $Adapter) { return $null }
 $t=Convert-DWPublisherText $Html
 $rx='(?i)(?<![A-Z0-9])'+[regex]::Escape($Adapter)+'(?![0-9])'
 $pkg=[regex]::Match($t,'(?i)Bluetooth\W{0,3}\s*Package version\s*(\d+\.\d+\.\d+)')
 if (-not $pkg.Success) { $pkg=[regex]::Match($t,'(?i)The (\d+\.\d+\.\d+) package installs the (?:Intel\W{0,3}\s*)?(?:Wireless )?Bluetooth') }
 $hits=New-Object 'System.Collections.Generic.List[string]'
 # Form 1: "Driver version 24.80.0.2 : For BE213, BE211, ..., AX211, ..."
 foreach ($m in [regex]::Matches($t,'(?i)Driver version\s*(\d+(?:\.\d+){3})\s*:?\s*For\s+(.{1,600}?)(?=Driver version|Note|Purpose|Installs|Which file|$)')) { if ($m.Groups[2].Value -match $rx) { $hits.Add($m.Groups[1].Value) } }
 # Form 2 (as on the Wi-Fi page): "The 24.80.0 package installs the Bluetooth driver version 24.80.0.2 for the following ... adapters: ..."
 foreach ($m in [regex]::Matches($t,'(?i)package installs the (?:Intel\W{0,3}\s*)?(?:Wireless )?Bluetooth\W{0,3}\s*driver version (\d+(?:\.\d+){3}) for the following (.{0,2500}?)(?=Notes|Purpose|The \d+\.\d+\.\d+ package|$)')) { if ($m.Groups[2].Value -match $rx) { $hits.Add($m.Groups[1].Value) } }
 $drivers=@($hits | Select-Object -Unique)
 if ($drivers.Count -ne 1) { return $null }   # not listed, or listed with two different versions
 [pscustomobject]@{Package=$(if ($pkg.Success) {$pkg.Groups[1].Value} else {''});Driver=$drivers[0];Windows11=($t -match '(?i)Windows\W{0,3}\s*11');Windows64=($t -match '(?i)64-bit');Url=$script:Pages.IntelBluetooth}
}
function Update-DeviceWatchIntelBluetoothDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState=@{},[hashtable]$Cache=@{},[scriptblock]$Fetcher,[int]$WindowsBuild=0,[string]$Architecture='')
 $rows=@($Items | Where-Object { Test-DWIntelBluetoothRow $_ })
 if (-not $rows.Count) { return }
 $note={param($r,$text) $r | Add-Member NoteProperty MatchDetails ((([string](Get-DWAsusRowValue $r 'MatchDetails' ''))+' '+$text).Trim()) -Force}
 $adapters=@($Items | Where-Object { [string](Get-DWAsusRowValue $_ 'Provider' '') -match '(?i)^Intel' } | ForEach-Object { Get-DWIntelWifiAdapter ([string](Get-DWAsusRowValue $_ 'Name' '')) } | Where-Object { $_ } | Select-Object -Unique)
 if ($adapters.Count -ne 1) { foreach ($row in $rows) { & $note $row $(if ($adapters.Count) {'This PC has more than one Intel Wi-Fi adapter, so which card this Bluetooth belongs to is not known; Intel''s Bluetooth driver page was not compared.'} else {'No Intel Wi-Fi adapter with a known model was found, so the Bluetooth adapter''s model is not known; Intel''s Bluetooth driver page was not compared.'}) }; return }
 $adapter=$adapters[0]
 if (-not $Architecture) { $Architecture=[string](& $script:LegacyProviders { Get-DWHostPlatform }).Arch }
 if (-not $WindowsBuild) { $WindowsBuild=[int](& $script:LegacyProviders { Get-DWHostPlatform }).Build }
 $html=$null;$why=''
 try { if ($ProgressState) { $ProgressState['Phase']='Checking Intel Bluetooth driver release...' }; $html=Invoke-DWMakerPage $script:Pages.IntelBluetooth $Cache $ProgressState -Fetcher $Fetcher }
 catch { $why=if ([string]$_.Exception.Message -match '403|Forbidden') {'Intel''s Bluetooth driver page refused the request'} else {'Intel''s Bluetooth driver page could not be read'} }
 foreach ($row in $rows) {
  if ($null -eq $html) {& $note $row ($why+', so Intel''s Bluetooth version for the '+$adapter+' was not checked. Intel''s Driver & Support Assistant checks it on this PC.')
   if (-not [string](Get-DWAsusRowValue $row 'ActionTarget' '')) {$row | Add-Member NoteProperty ActionTarget $script:Pages.IntelDsa -Force;$row | Add-Member NoteProperty ActionLabel 'Open Intel Driver & Support Assistant' -Force;$row | Add-Member NoteProperty SourceUrl $script:Pages.IntelDsa -Force}
   continue}
  $rel=Get-DWIntelBluetoothRelease $html $adapter
  if ($null -eq $rel) {& $note $row ('Intel''s current Bluetooth driver page does not name one driver version for the '+$adapter+'.');continue}
  $applicable=($Architecture -eq 'AMD64' -and $WindowsBuild -ge 10240 -and $rel.Windows64 -and ($WindowsBuild -lt 22000 -or $rel.Windows11))
  if (-not $applicable) {& $note $row ('Intel''s Bluetooth driver '+$rel.Driver+' is for 64-bit Windows 10/11 on x64; it is not confirmed for this Windows and processor.');continue}
  $inst=$null;$pub=$null;[void][version]::TryParse([string](Get-DWAsusRowValue $row 'InstalledVersion' ''),[ref]$inst);[void][version]::TryParse($rel.Driver,[ref]$pub)
  if ($null -eq $inst -or $null -eq $pub) {& $note $row ('Intel lists Bluetooth driver '+$rel.Driver+' for the '+$adapter+', but the installed version could not be read.');continue}
  $hasOffer=[bool][string](Get-DWAsusRowValue $row 'WindowsUpdateTitle' '')
  $other=$null;[void][version]::TryParse([string](Get-DWAsusRowValue $row 'AvailableVersion' ''),[ref]$other)
  if ([string](Get-DWAsusRowValue $row 'Evidence' '') -eq 'Possible' -and $null -ne $other -and $other -gt $pub) {& $note $row ('Intel''s current Bluetooth driver for the '+$adapter+' is '+$rel.Driver+'.');continue}
  $pkgText=if ($rel.Package) {' package '+$rel.Package} else {''}
  $src={param($r) $r | Add-Member NoteProperty SourceName ('Intel Bluetooth'+$pkgText) -Force; $r | Add-Member NoteProperty SourceUrl $rel.Url -Force; $r | Add-Member NoteProperty ActionTarget $rel.Url -Force; $r | Add-Member NoteProperty ActionLabel 'Open Intel''s Bluetooth driver page' -Force; $r | Add-Member NoteProperty ManufacturerCheckedAt ([datetime]::UtcNow.ToString('o')) -Force}
  if ($inst -lt $pub) {
   if (-not $hasOffer) {$row | Add-Member NoteProperty Status 'Available' -Force; $row | Add-Member NoteProperty Evidence 'Confirmed' -Force; $row | Add-Member NoteProperty AvailableVersion $rel.Driver -Force; $row | Add-Member NoteProperty StatusLabel ('Newer Intel Bluetooth driver: '+$rel.Driver) -Force; & $src $row}
   $row | Add-Member NoteProperty MatchDetails ('Intel''s Bluetooth'+$pkgText+' installs driver '+$rel.Driver+' on the '+$adapter+' (the adapter of this PC''s Intel Wi-Fi card); installed '+$inst.ToString()+'.') -Force
  } elseif ($inst -eq $pub) {
   if (-not $hasOffer) {$row | Add-Member NoteProperty Status 'Current' -Force; $row | Add-Member NoteProperty Evidence 'Current' -Force; $row | Add-Member NoteProperty AvailableVersion $rel.Driver -Force; $row | Add-Member NoteProperty StatusLabel 'Latest Intel Bluetooth driver installed' -Force; & $src $row}
   $row | Add-Member NoteProperty MatchDetails ('Installed '+$inst.ToString()+' is the Bluetooth driver Intel''s current'+$pkgText+' installs on the '+$adapter+'.') -Force
  } else {& $note $row ('The installed Bluetooth driver '+$inst.ToString()+' is newer than Intel''s current one ('+$rel.Driver+'); its release channel is not established.')}
 }
}
# ---------------------------------------------------------------------------------------------
# 0.10 devices added by hand (RME network units such as the M-series, which Windows does not see as devices).
# The owner types the product name and the installed firmware version; RME's downloads page is read for a firmware
# entry whose "Supported products" names exactly that product. The version in the entry text and in its file name
# must agree. The installed version is the owner's own entry, and the card says so.
# ---------------------------------------------------------------------------------------------
function Get-DWRmeFirmwareRelease {
 param([string]$Html,[string]$Product)
 $want=(([string]$Product) -replace '\s+',' ').Trim()
 if (-not $want) { return $null }
 $out=New-Object 'System.Collections.Generic.List[object]'
 foreach ($m in [regex]::Matches([string]$Html,'(?is)<li\b[^>]*>(.*?)</li>')) {
  $b=$m.Groups[1].Value
  if ($b -notmatch '(?i)Supported products') { continue }
  $title=(([regex]::Match($b,'(?s)sub-row-title">\s*<div>(.*?)</div>').Groups[1].Value) -replace '<[^>]+>','' -replace '\s+',' ').Trim()
  $text=Convert-DWPublisherText $b
  if (($title+' '+$text) -notmatch '(?i)\bfirmware\b') { continue }
  $products=@((([regex]::Match($b,'(?is)<b>\s*Supported products\s*</b>\s*(?:<br\s*/?>)?(.*?)(?:</div>|$)').Groups[1].Value) -replace '<[^>]+>',',' -replace '\s+',' ').Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if (-not @($products | Where-Object { $_ -ieq $want }).Count) { continue }
  $tv=[regex]::Match($text,'(?i)\bFirmware\s+(?:version\s+)?(\d+(?:\.\d+){1,3})\b'); if (-not $tv.Success) { $tv=[regex]::Match($text,'(?i)\bversion\s+(\d+(?:\.\d+){1,3})\b') }
  $fm=[regex]::Match($b,'(?i)href="(https://(?:www\.)?rme-audio\.de/downloads/[A-Za-z0-9_\-]*?(\d+)_(\d+)_(\d+)(?:_(\d+))?\.(?:zip|swu))"')
  $fv=if ($fm.Success) { (@($fm.Groups[2].Value,$fm.Groups[3].Value,$fm.Groups[4].Value)+@(if ($fm.Groups[5].Success) {$fm.Groups[5].Value})) -join '.' } else { '' }
  $ver=if ($tv.Success) { $tv.Groups[1].Value } else { $fv }
  if (-not $ver) { continue }
  if ($fv -and $tv.Success -and $fv -ne $tv.Groups[1].Value) { continue }   # text and file name disagree: not used
  $date=[regex]::Match($b,'(\d{4}-\d{2}-\d{2})').Groups[1].Value
  $v=$null; if (-not [version]::TryParse(($(if ($ver -notmatch '\.') {$ver+'.0'} else {$ver})),[ref]$v)) { continue }
  $out.Add([pscustomobject]@{Product=$want;Version=$ver;Parsed=$v;Date=$date;Title=$title;Url=$script:Pages.RME})
 }
 $all=@($out.ToArray()); if (-not $all.Count) { return $null }
 return @($all | Sort-Object Parsed -Descending)[0]
}
function New-DeviceWatchManualDeviceRow {
 # A component row for a device the owner added. Its result comes only from the maker page; Windows is not involved.
 [CmdletBinding()]
 param([Parameter(Mandatory = $true)]$Device,$Html=$null,[string]$Why='')   # $Html untyped: [string] would turn not read ($null) into an empty page
 $sha=[Security.Cryptography.SHA256]::Create();try {$key=-join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('manual-device|'+[string]$Device.Id)) | ForEach-Object { $_.ToString('x2') })} finally {$sha.Dispose()}
 $name=([string]$Device.Maker+' '+[string]$Device.Product).Trim()
 $row=[pscustomobject]@{Id=('manual-'+[string]$Device.Id);Name=$name;PhysicalName=$name;Kind='firmware';Provider=[string]$Device.Maker;InstalledVersion=[string]$Device.InstalledVersion;AvailableVersion='Not verified';Status='Review';Evidence='Unchecked';StatusLabel='Not checked';MatchDetails='';PhysicalKey=$key;ConnectionState='Unknown';Category='Added by you';PnpClass='Manual';Enumerator='MANUAL';ManualDeviceId=[string]$Device.Id;VersionScope='Firmware';PrivateHardwareIds=@();CheckedAt=[datetime]::UtcNow.ToString('o')}
 $entered='The installed version '+[string]$Device.InstalledVersion+' is the one you entered when you added this device; DeviceWatch cannot read it from the unit. Update it here after you install new firmware.'
 if ([string]$Device.Maker -ne 'RME') { $row.MatchDetails=('Added by you. Watch Dudu has no automatic firmware or driver check for '+[string]$Device.Maker+'; use "Look it up online" or the maker''s own app to check. '+$(if ([string]$Device.InstalledVersion) {$entered} else {'No installed version was entered.'})); return $row }
 if ($null -eq $Html) { $row.MatchDetails=((($(if ($Why) {$Why} else {'RME''s downloads page was not checked (offline scan).'}))+' '+$entered).Trim()); $row | Add-Member NoteProperty ActionTarget $script:Pages.RME -Force; $row | Add-Member NoteProperty SourceUrl $script:Pages.RME -Force; return $row }
 $rel=Get-DWRmeFirmwareRelease $Html ([string]$Device.Product)
 $row | Add-Member NoteProperty ActionTarget $script:Pages.RME -Force; $row | Add-Member NoteProperty SourceUrl $script:Pages.RME -Force; $row | Add-Member NoteProperty ActionLabel 'Open RME downloads' -Force; $row | Add-Member NoteProperty SourceName 'RME downloads' -Force
 if ($null -eq $rel) { $row.MatchDetails=('RME''s downloads page lists no firmware whose supported products name "'+[string]$Device.Product+'" exactly. Check the spelling of the product name. '+$entered); return $row }
 $inst=$null; [void][version]::TryParse(($(if ([string]$Device.InstalledVersion -notmatch '\.') {[string]$Device.InstalledVersion+'.0'} else {[string]$Device.InstalledVersion})),[ref]$inst)
 $row.AvailableVersion=$rel.Version; $row | Add-Member NoteProperty ReleaseNotes $(if ($rel.Date) {'RME release date '+$rel.Date} else {''}) -Force
 if ($null -eq $inst) { $row.MatchDetails=('RME''s newest firmware for the '+$rel.Product+' is '+$rel.Version+'; the version you entered could not be compared.'); return $row }
 if ($inst -lt $rel.Parsed) { $row.Status='Available';$row.Evidence='Confirmed';$row.StatusLabel=('Newer RME firmware: '+$rel.Version);$row.MatchDetails=('RME lists firmware '+$rel.Version+$(if ($rel.Date) {' ('+$rel.Date+')'} else {''})+' for the '+$rel.Product+'. Read RME''s instructions before updating. '+$entered) }
 elseif ($inst -eq $rel.Parsed) { $row.Status='Current';$row.Evidence='Current';$row.StatusLabel='Latest RME firmware';$row.MatchDetails=('Firmware '+$rel.Version+' is the newest RME lists for the '+$rel.Product+'. '+$entered) }
 else { $row.MatchDetails=('The version you entered ('+[string]$Device.InstalledVersion+') is newer than RME''s newest listed firmware ('+$rel.Version+'); check the number you entered. '+$entered) }
 if ($row.Status -in @('Available','Current')) { $row | Add-Member NoteProperty EvidenceKind 'DedicatedProvider' -Force; $row | Add-Member NoteProperty EvidenceProvider 'rme-manual' -Force }
 return $row
}
function Get-DeviceWatchManualDeviceRows {
 [CmdletBinding()]
 param([object[]]$Devices=@(),[switch]$Online,[hashtable]$Cache=@{},[hashtable]$ProgressState=@{},[scriptblock]$Fetcher)
 $list=@($Devices | Where-Object { $null -ne $_ }); if (-not $list.Count) { return @() }
 $html=$null;$why=''
 if ($Online -and @($list | Where-Object { [string]$_.Maker -eq 'RME' }).Count) {
  try { if ($ProgressState) { $ProgressState['Phase']='Checking RME firmware for devices you added...' }; $html=Invoke-DWMakerPage $script:Pages.RME $Cache $ProgressState -Fetcher $Fetcher }
  catch { $why='RME''s downloads page could not be read ('+$_.Exception.Message+').'; $html=$null }
 }
 @(foreach ($d in $list) { New-DeviceWatchManualDeviceRow -Device $d -Html $html -Why $why })
}
Export-ModuleMember -Function Resolve-DWMakerRedirect,Get-DWRmeFirmwareRelease,New-DeviceWatchManualDeviceRow,Get-DeviceWatchManualDeviceRows
Export-ModuleMember -Function Get-DWIntelWifiAdapter,Get-DWIntelWifiRelease,Update-DeviceWatchIntelWifiDrivers,Test-DWIntelBluetoothRow,Get-DWIntelBluetoothRelease,Update-DeviceWatchIntelBluetoothDrivers
Export-ModuleMember -Function Get-DWMakerProfileLabel,Get-DeviceWatchMakerAppCatalog,Get-DeviceWatchAsusBoardPackages,Compare-DeviceWatchAsusBoardDrivers,Set-DeviceWatchAsusBoardFindings,Get-DWAsusInfMap,Test-DeviceWatchMakerLink
