Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
# Requests use static public project endpoints. No inventory is uploaded.
$script:Support = @(
 @{ Pattern='\bDell\b|Alienware'; Name='Dell'; Url='https://www.dell.com/support/home/en-us' },
 @{ Pattern='\bHP\b|Hewlett.Packard'; Name='HP'; Url='https://support.hp.com/drivers' },
 @{ Pattern='\bLenovo\b'; Name='Lenovo'; Url='https://support.lenovo.com/' },
 @{ Pattern='\bASUS\b|ASUSTeK'; Name='ASUS'; Url='https://www.asus.com/support/download-center/' },
 @{ Pattern='\bMSI\b|Micro.Star'; Name='MSI'; Url='https://www.msi.com/support/download' },
 @{ Pattern='\bGigabyte\b'; Name='Gigabyte'; Url='https://www.gigabyte.com/Support' },
 @{ Pattern='\bASRock\b'; Name='ASRock'; Url='https://www.asrock.com/support/index.asp' },
 @{ Pattern='\bAcer\b'; Name='Acer'; Url='https://www.acer.com/support' },
 @{ Pattern='\bNVIDIA\b'; Name='NVIDIA'; Url='https://www.nvidia.com/Download/index.aspx' },
 @{ Pattern='\bAMD\b|Advanced Micro Devices'; Name='AMD'; Url='https://www.amd.com/en/support' },
 @{ Pattern='\bIntel\b'; Name='Intel'; Url='https://www.intel.com/content/www/us/en/download-center/home.html' },
 @{ Pattern='\bSamsung\b'; Name='Samsung'; Url='https://semiconductor.samsung.com/consumer-storage/support/tools/' },
 @{ Pattern='Western Digital|\bWDC\b|\bWD\b|SanDisk'; Name='Western Digital'; Url='https://support-en.wd.com/' },
 @{ Pattern='\bCrucial\b|\bMicron\b'; Name='Crucial'; Url='https://www.crucial.com/support' },
 @{ Pattern='\bFocusrite\b'; Name='Focusrite'; Url='https://downloads.focusrite.com/' },
 @{ Pattern='\bLogitech\b|\bLogi\b'; Name='Logitech'; Url='https://support.logi.com/' },
 @{ Pattern='\bCorsair\b|\biCUE\b'; Name='Corsair'; Url='https://www.corsair.com/us/en/s/downloads' },
 @{ Pattern='\bRazer\b'; Name='Razer'; Url='https://mysupport.razer.com/' },
 @{ Pattern='\bSteelSeries\b'; Name='SteelSeries'; Url='https://steelseries.com/gg' },
 @{ Pattern='\bNZXT\b'; Name='NZXT'; Url='https://nzxt.com/software/cam' },
 @{ Pattern='\bSeagate\b'; Name='Seagate'; Url='https://www.seagate.com/support/' },
 @{ Pattern='\bKingston\b'; Name='Kingston'; Url='https://www.kingston.com/en/support' },
 @{ Pattern='\bBrother\b'; Name='Brother'; Url='https://support.brother.com/' },
 @{ Pattern='\bEpson\b'; Name='Epson'; Url='https://www.epson.co.uk/support' },
 @{ Pattern='\bCanon\b'; Name='Canon'; Url='https://www.canon.co.uk/support/' },
 @{ Pattern='\bRealtek\b'; Name='Realtek'; Url='https://www.realtek.com/Download/List' }
)
$script:Profiles = @(
 @{ Pattern='^Fan\s?Control(?:\s|\.exe$|$)'; Name='Fan Control'; Provider='Rem0o'; Repo='Rem0o/FanControl.Releases'; Url='https://github.com/Rem0o/FanControl.Releases/releases/latest' },
 @{ Pattern='^Libre\s?Hardware\s?Monitor(?:\s|\.exe$|$)'; Name='Libre Hardware Monitor'; Provider='LibreHardwareMonitor'; Repo='LibreHardwareMonitor/LibreHardwareMonitor'; Url='https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/latest' },
 @{ Pattern='^HWiNFO(?:32|64)?(?:\s|\.exe$|$)'; Name='HWiNFO'; Provider='REALiX'; Repo=''; Url='https://www.hwinfo.com/download/' },
 @{ Pattern='^(?:CPUID\s+)?CPU-Z(?:\s|\.exe$|$)'; Name='CPU-Z'; Provider='CPUID'; Repo=''; Url='https://www.cpuid.com/softwares/cpu-z.html' },
 @{ Pattern='^(?:TechPowerUp\s+)?GPU-Z(?:\s|\.exe$|$)'; Name='GPU-Z'; Provider='TechPowerUp'; Repo=''; Url='https://www.techpowerup.com/gpuz/' },
 @{ Pattern='^CrystalDiskInfo(?:\s|\.exe$|$)'; Name='CrystalDiskInfo'; Provider='Crystal Dew World'; Repo=''; Url='https://crystalmark.info/en/software/crystaldiskinfo/' },
 @{ Pattern='^Samsung\s+Magician(?:\s|$)'; Name='Samsung Magician'; Provider='Samsung'; Repo=''; Url='' },
 @{ Pattern='^(?:Western Digital|WD|SanDisk)\s+Dashboard(?:\s|$)'; Name='Storage Dashboard'; Provider='Western Digital'; Repo=''; Url='' },
 @{ Pattern='^Crucial\s+Storage\s+Executive(?:\s|$)'; Name='Crucial Storage Executive'; Provider='Crucial'; Repo=''; Url='' },
 @{ Pattern='^Intel.*(?:Driver.*Support Assistant|Extreme Tuning Utility|Graphics Command Center|Arc Control)'; Name=''; Provider='Intel'; Repo=''; Url='' },
 @{ Pattern='^AMD\s+(?:Software|Ryzen Master|Chipset Software)'; Name=''; Provider='AMD'; Repo=''; Url='' },
 @{ Pattern='^NVIDIA\s+(?:App|GeForce Experience|Control Panel)(?:\s|$)'; Name=''; Provider='NVIDIA'; Repo=''; Url='' },
 @{ Pattern='^(?:MSI\s+(?:Center|Afterburner|Dragon Center)|Dragon Center)(?:\s|$)'; Name=''; Provider='MSI'; Repo=''; Url='' },
 @{ Pattern='^(?:ASUS\s+)?(?:Armoury Crate|AI Suite|GPU Tweak)(?:\s|$)'; Name=''; Provider='ASUS'; Repo=''; Url='' },
 @{ Pattern='^Gigabyte\s+(?:Control Center|App Center)(?:\s|$)'; Name=''; Provider='Gigabyte'; Repo=''; Url='' },
 @{ Pattern='^(?:Corsair\s+)?iCUE(?:\s|$)'; Name='Corsair iCUE'; Provider='Corsair'; Repo=''; Url='' },
 @{ Pattern='^Logitech\s+(?:G HUB|Options|Options\+|Gaming Software)(?:\s|$)'; Name=''; Provider='Logitech'; Repo=''; Url='' },
 @{ Pattern='^NZXT\s+CAM(?:\s|$)'; Name='NZXT CAM'; Provider='NZXT'; Repo=''; Url='' },
 @{ Pattern='^Razer\s+(?:Synapse|Central|Cortex)(?:\s|$)'; Name=''; Provider='Razer'; Repo=''; Url='' },
 @{ Pattern='^SteelSeries\s+(?:GG|Engine)(?:\s|$)'; Name=''; Provider='SteelSeries'; Repo=''; Url='' },
 @{ Pattern='^Focusrite\s+(?:Control|USB|Audio)(?:\s|$)'; Name=''; Provider='Focusrite'; Repo=''; Url='' }
)
$script:Hosts = @('github.com','www.hwinfo.com','www.cpuid.com','www.techpowerup.com','crystalmark.info','getfancontrol.com')
foreach ($entry in $script:Support) { $script:Hosts += ([uri]$entry.Url).DnsSafeHost.ToLowerInvariant() }
function Get-DWProperty {
 param([object]$Item,[string]$Name)
 if ($null -eq $Item) { return $null }
 if ($Item -is [System.Collections.IDictionary]) { return $Item[$Name] }
 $property=$Item.PSObject.Properties[$Name]
 if ($null -ne $property) { return $property.Value }
 return $null
}
function Set-DWProperty {
 param([object]$Item,[string]$Name,[AllowNull()][object]$Value)
 if ($Item -is [System.Collections.IDictionary]) { $Item[$Name]=$Value; return }
 $Item | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
}
function Get-DWText {
 param([AllowNull()][object]$Value,[int]$Limit=500)
 if ($null -eq $Value) { return '' }
 $text=([string]$Value -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]','').Trim()
 if ($text.Length -gt $Limit) { return $text.Substring(0,$Limit) }
 return $text
}
function Get-DWProfile {
 param([string]$Name)
 foreach ($profile in $script:Profiles) { if ($Name -match $profile.Pattern) { return $profile } }
 return $null
}
function Test-DeviceWatchActionTarget {
 [CmdletBinding()]
 param([AllowNull()][AllowEmptyString()][string]$Target)
 if ([string]::IsNullOrWhiteSpace($Target)) { return $false }
 if ($Target -ceq 'ms-settings:windowsupdate-optionalupdates' -or $Target -ceq 'ms-settings:windowsupdate') { return $true }
 if ($Target -match '[\x00-\x20\x7F\\]') { return $false }
 if ($Target -cmatch '^https://www\.catalog\.update\.microsoft\.com/ScopedViewInline\.aspx\?updateid=[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { return $true }
 # Model-specific pages, only in the exact forms DeviceWatch builds after verifying them online.
 if ($Target -cmatch '^https://www\.asus\.com/supportonly/(?:[A-Za-z0-9._-]|%20){2,80}/HelpDesk_BIOS/$') { return $true }
 if ($Target -cmatch '^https://www\.nvidia\.com/en-us/drivers/details/[0-9]{1,9}/$') { return $true }
 if ($Target -cmatch '^https://fwupd\.org/lvfs/devices/[A-Za-z0-9._-]{3,120}$') { return $true }
 if ($Target -ceq 'https://www.rme-audio.de/downloads.html') { return $true }
 # "Search the web for this device": a plain search for the maker, model and "driver".
 if ($Target -cmatch '^https://www\.google\.com/search\?q=[A-Za-z0-9%+._-]{1,240}$') { return $true }
 $uri=$null
 if (-not [uri]::TryCreate($Target,[UriKind]::Absolute,[ref]$uri)) { return $false }
 if ($uri.Scheme -ne 'https' -or $uri.Port -ne 443 -or $uri.UserInfo -or $uri.Query -or $uri.Fragment) { return $false }
 return ($script:Hosts -contains $uri.DnsSafeHost.ToLowerInvariant())
}
function Compare-DeviceWatchVersion {
 [CmdletBinding()]
 param([AllowNull()][string]$InstalledVersion,[AllowNull()][string]$AvailableVersion)
 $parsed=@()
 foreach ($text in @($InstalledVersion,$AvailableVersion)) {
  if ([string]::IsNullOrWhiteSpace($text)) { return $null }
  $clean=$text.Trim()
  if ($clean -notmatch '^[vV]?[0-9]+(?:\.[0-9]+){0,3}$') { return $null }
  $parts=($clean -replace '^[vV]','') -split '\.'
  $numbers=@(0L,0L,0L,0L)
  for ($i=0;$i -lt $parts.Count;$i++) {
   $number=0L
   if (-not [long]::TryParse($parts[$i],[ref]$number)) { return $null }
   $numbers[$i]=$number
  }
  $parsed+=,$numbers
 }
 for ($i=0;$i -lt 4;$i++) {
  if ($parsed[0][$i] -lt $parsed[1][$i]) { return -1 }
  if ($parsed[0][$i] -gt $parsed[1][$i]) { return 1 }
 }
 return 0
}
function New-DWUtility {
 param([hashtable]$Profile,[string]$DisplayName,[string]$Version,[string]$Method)
 $name=$Profile.Name
 if ([string]::IsNullOrWhiteSpace($name)) { $name=$DisplayName }
 $provider=$Profile.Provider
 $identity=('utility|{0}|{1}' -f $name.Trim(),$provider.Trim()).ToLowerInvariant()
 $sha=[Security.Cryptography.SHA256]::Create()
 try { $id=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity))) -replace '-','').ToLowerInvariant() } finally { $sha.Dispose() }
 if ([string]::IsNullOrWhiteSpace($Version)) { $Version='Unknown' }
 $url=''; $action=''; $cost='Check publisher'
 if (Test-DeviceWatchActionTarget $Profile.Url) { $url=$Profile.Url; $action='Open publisher page' }
 if ($Profile.Repo -eq 'LibreHardwareMonitor/LibreHardwareMonitor') { $cost='Free / open source' }
 return [pscustomobject][ordered]@{
  Id=$id; Name=$name; Kind='utility'; InstalledVersion=$Version; AvailableVersion='Not verified'
  Status='Review'; StatusLabel='Not checked online'; Provider=$provider
  Description='Installed hardware utility. Online availability has not been verified.'
  MatchDetails='Recognized public program name; edition and release channel may need review.'
  Cost=$cost; SourceName=$provider; SourceUrl=$url; ActionLabel=$action; ActionTarget=$url
  ReleaseNotes=''; Method=$Method; CheckedAt=''; WindowsUpdateTitle=''; PrivateHardwareIds=@(); Category='Hardware utilities'
 }
}
function Test-DWProviderStop {
 param([hashtable]$ProgressState)
 if ($null -eq $ProgressState) { return $false }
 if ($ProgressState.ContainsKey('DeadlineUtc') -and [datetime]::UtcNow -ge [datetime]$ProgressState.DeadlineUtc) { $ProgressState['DeadlineExceeded']=$true; return $true }
 return ($ProgressState.ContainsKey('CancelRequested') -and $ProgressState.CancelRequested)
}
function Get-DeviceWatchUtilities {
 [CmdletBinding()] param([hashtable]$ProgressState)
 Invoke-DWTapePoint -Kind 'utilities' -Key 'installed' -Argument $PSBoundParameters -Live { param($a) Get-DWUtilitiesLive @a }
}
function Get-DWUtilitiesLive {
 [CmdletBinding()] param([hashtable]$ProgressState)
 $seen=@{}; $results=New-Object 'System.Collections.Generic.List[object]'
 $roots=@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')
 foreach ($root in $roots) {
  if (Test-DWProviderStop $ProgressState) { break }
  foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
   try {
    if (Test-DWProviderStop $ProgressState) { continue }
    $name=Get-DWText ($key.GetValue('DisplayName')) 200
    $profile=Get-DWProfile $name
    if ($null -eq $profile) { continue }
    $version=Get-DWText ($key.GetValue('DisplayVersion')) 80
    $item=New-DWUtility $profile $name $version 'Installed-program inventory'
    if (-not $seen.ContainsKey($item.Id)) { $seen[$item.Id]=$true; $results.Add($item) }
   } catch { } finally { if ($key -is [IDisposable]) { $key.Dispose() } }
  }
 }
 return $results.ToArray()
}
function Get-DeviceWatchPortableUtility {
 [CmdletBinding()]
 param([AllowNull()][AllowEmptyString()][string]$FilePath)
 try {
  if ([string]::IsNullOrWhiteSpace($FilePath) -or [IO.Path]::GetExtension($FilePath) -ine '.exe' -or -not [IO.File]::Exists($FilePath)) { return $null }
  $info=[Diagnostics.FileVersionInfo]::GetVersionInfo($FilePath)
  $profile=$null; $name=''
  foreach ($candidate in @($info.ProductName,$info.FileDescription,$info.OriginalFilename)) {
   $name=Get-DWText $candidate 200
   $profile=Get-DWProfile $name
   if ($null -ne $profile) { break }
  }
  if ($null -eq $profile -or -not $profile.Repo) { return $null }
  $version=Get-DWText $info.ProductVersion 80
  if ($version -match '^[vV]?[0-9]+(?:\.[0-9]+){0,3}\+[A-Za-z0-9.-]+$') { $version=($version -split '\+',2)[0] }
  if (-not $version) { $version=Get-DWText $info.FileVersion 80 }
  $item=New-DWUtility $profile $profile.Name $version 'User-selected executable metadata only'
  $item.MatchDetails='Recognized product metadata from a user-selected executable. Metadata is not proof of authenticity.'
  return $item
 } catch { return $null }
}
function Update-DeviceWatchUtilities {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[ValidateRange(1,120)][int]$TimeoutSeconds=15)
 $notices=New-Object 'System.Collections.Generic.List[string]'; $cache=@{}
 foreach ($item in $Items) {
  if (Test-DWProviderStop $ProgressState) { break }
  if ((Get-DWProperty $item 'Kind') -ne 'utility') { continue }
  $profile=Get-DWProfile ([string](Get-DWProperty $item 'Name'))
  if ($null -eq $profile -or -not $profile.Repo) { continue }
  if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking official utility releases...' }
  Set-DWProperty $item 'AvailableVersion' 'Not verified'
  Set-DWProperty $item 'ReleaseNotes' ''
  Set-DWProperty $item 'Status' 'Review'
  Set-DWProperty $item 'StatusLabel' 'Checking official release'
  Set-DWProperty $item 'SourceName' 'Official GitHub releases'
  Set-DWProperty $item 'SourceUrl' $profile.Url
  Set-DWProperty $item 'ActionTarget' $profile.Url
  Set-DWProperty $item 'ActionLabel' 'Open official releases'
  Set-DWProperty $item 'Method' 'Official GitHub Releases API; stable releases only'
  Set-DWProperty $item 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  try {
   $repo=$profile.Repo
   if (-not $cache.ContainsKey($repo)) {
    $endpoint='https://api.github.com/repos/'+$repo+'/releases/latest'
    $headers=@{ Accept='application/vnd.github+json'; 'User-Agent'='DeviceWatch'; 'X-GitHub-Api-Version'='2022-11-28' }
    [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $requestTimeout=$TimeoutSeconds
    if ($null -ne $ProgressState -and $ProgressState.ContainsKey('DeadlineUtc')) { $requestTimeout=[int][Math]::Max(1,[Math]::Min($requestTimeout,[Math]::Ceiling(([datetime]$ProgressState.DeadlineUtc-[datetime]::UtcNow).TotalSeconds))) }
    $cache[$repo]=Invoke-DWTapePoint -Kind 'http-json' -Key $endpoint -Argument @{U=$endpoint;H=$headers;T=$requestTimeout} -Live { param($a) Invoke-RestMethod -Uri $a.U -Method Get -Headers $a.H -TimeoutSec $a.T -ErrorAction Stop }
   }
   $release=$cache[$repo]
   $tag=Get-DWText (Get-DWProperty $release 'tag_name') 80
   $draft=Get-DWProperty $release 'draft'; $prerelease=Get-DWProperty $release 'prerelease'
   if ($draft -isnot [bool] -or $draft -or $prerelease -isnot [bool] -or $prerelease -or $null -eq (Compare-DeviceWatchVersion $tag $tag)) { throw 'Unverified release metadata.' }
   $url='https://github.com/'+$repo+'/releases/tag/'+[Uri]::EscapeDataString($tag)
   if (-not (Test-DeviceWatchActionTarget $url)) { throw 'Unverified release URL.' }
   $available=$tag -replace '^[vV]',''
   Set-DWProperty $item 'AvailableVersion' $available
   Set-DWProperty $item 'SourceUrl' $url
   Set-DWProperty $item 'ActionTarget' $url
   Set-DWProperty $item 'ActionLabel' 'Open release and downloads'
   Set-DWProperty $item 'ReleaseNotes' (Get-DWText (Get-DWProperty $release 'body') 6000)
   Set-DWProperty $item 'MatchDetails' 'Official project match. Choose the appropriate runtime and installation type on its release page.'
   $comparison=Compare-DeviceWatchVersion ([string](Get-DWProperty $item 'InstalledVersion')) $available
   if ($null -eq $comparison) {
    Set-DWProperty $item 'StatusLabel' 'Version comparison needs review'
    Set-DWProperty $item 'Description' 'An official stable release was found; the installed version could not be compared reliably.'
   } elseif ($comparison -lt 0) {
    Set-DWProperty $item 'Status' 'Available'
    Set-DWProperty $item 'StatusLabel' 'Newer stable release available'
    Set-DWProperty $item 'Description' 'The official project lists a newer stable release. Review its release notes and download options.'
   } elseif ($comparison -eq 0) {
    Set-DWProperty $item 'Status' 'Current'
    Set-DWProperty $item 'StatusLabel' 'Matches latest stable release'
    Set-DWProperty $item 'Description' 'The installed version matches the stable release returned by the official project.'
   } else {
    Set-DWProperty $item 'StatusLabel' 'Newer than stable release'
    Set-DWProperty $item 'Description' 'The installed version exceeds the official stable release; its channel or version format needs review.'
   }
  } catch {
   Set-DWProperty $item 'AvailableVersion' 'Not verified'
   Set-DWProperty $item 'ReleaseNotes' ''
   Set-DWProperty $item 'Status' 'Review'
   Set-DWProperty $item 'StatusLabel' 'Online check unavailable'
   Set-DWProperty $item 'Description' 'The official release could not be verified. Open the publisher page to check manually.'
   $notice='An official utility release check was unavailable. Network access, rate limits, or release metadata may need review.'
   if (-not $notices.Contains($notice)) { $notices.Add($notice) }
  }
 }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) }
}
function Add-DeviceWatchSupportLinks {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[AllowNull()][object]$SystemModel,[AllowNull()][string]$BoardModel)
 $systemText=''
 if ($SystemModel -is [string]) { $systemText=$SystemModel }
 elseif ($null -ne $SystemModel) { $systemText=([string](Get-DWProperty $SystemModel 'Manufacturer'))+' '+([string](Get-DWProperty $SystemModel 'Model')) }
 foreach ($item in $Items) {
  if (-not [string]::IsNullOrWhiteSpace([string](Get-DWProperty $item 'ActionTarget'))) { continue }
  $existingUrl=[string](Get-DWProperty $item 'SourceUrl')
  if (Test-DeviceWatchActionTarget $existingUrl) {
   Set-DWProperty $item 'ActionTarget' $existingUrl; Set-DWProperty $item 'ActionLabel' 'Open official source'; continue
  }
  $name=[string](Get-DWProperty $item 'Name'); $provider=[string](Get-DWProperty $item 'Provider')
  $profile=Get-DWProfile $name
  if ($null -ne $profile -and (Test-DeviceWatchActionTarget $profile.Url)) {
   Set-DWProperty $item 'ActionTarget' $profile.Url; Set-DWProperty $item 'ActionLabel' 'Open publisher page'
   Set-DWProperty $item 'SourceUrl' $profile.Url; Set-DWProperty $item 'SourceName' $profile.Provider
   continue
  }
  # System BIOS/firmware: prefer the motherboard maker, then the PC maker. Chip brands (Intel, AMD,
  # NVIDIA, Realtek) inside a model name describe the chipset, not who publishes the BIOS, so they
  # are only accepted when the board/system text starts with that brand (e.g. an Intel NUC).
  $systemCandidates=@()
  if ($name -match '^System (?:BIOS|Firmware)') {
   if (-not [string]::IsNullOrWhiteSpace($BoardModel)) { $systemCandidates+=$BoardModel }
   if ($systemText) { $systemCandidates+=$systemText }
  }
  $candidates=@($systemCandidates)+@($provider+' '+$name)
  $resolved=$false
  foreach ($text in $candidates) {
   $isSystemCandidate=($systemCandidates -contains $text)
   foreach ($support in $script:Support) {
    if ($isSystemCandidate -and $support.Name -in @('Intel','AMD','NVIDIA','Realtek') -and $text -notmatch ('^\s*'+[regex]::Escape($support.Name))) { continue }
    $storageRow=([string](Get-DWProperty $item 'Kind') -eq 'firmware' -and
        ([string](Get-DWProperty $item 'Method') -eq 'Windows disk firmware inventory' -or $provider -eq 'Storage manufacturer'))
    $modelMatch=$false
    if ($storageRow) {
        if ($support.Name -eq 'Western Digital') { $modelMatch=($name -match '^\s*(?:WD_BLACK|WDS[0-9])') }
        if ($support.Name -eq 'Crucial') { $modelMatch=($name -match '^\s*(?:Micron_|CT[0-9]+[A-Z][A-Z0-9-]*SSD[0-9]+\b)') }
    }
    if (($text -match $support.Pattern -or $modelMatch) -and (Test-DeviceWatchActionTarget $support.Url)) {
     Set-DWProperty $item 'ActionTarget' $support.Url; Set-DWProperty $item 'ActionLabel' 'Open manufacturer support'
     Set-DWProperty $item 'SourceUrl' $support.Url; Set-DWProperty $item 'SourceName' $support.Name
     $details=[string](Get-DWProperty $item 'MatchDetails')
     Set-DWProperty $item 'MatchDetails' ($details+' Generic manufacturer support page; no matching update has been verified here.').Trim()
     $resolved=$true; break
    }
   }
   if ($resolved) { break }
  }
 }
 return @($Items)
}
# ---------------------------------------------------------------------------------------------
# Microsoft Update Catalog lookup (read-only web pages; sends a device's vendor/device ID only).
# A result is reported as newer/current only when the catalog's own "Supported Hardware IDs"
# list for that update contains one of the device's exact hardware IDs.
# ---------------------------------------------------------------------------------------------
$script:DWCatalogFetcher = $null   # tests replace this inside the module; never exported
$script:DWCatalogSleep = $null   # tests record bounded catalog pauses instead of sleeping; never exported
function Invoke-DWCatalogGet {
 param([string]$Url,[int]$TimeoutSec,[switch]$Fresh)
 if ($null -ne $script:DWCatalogFetcher) { return [string](& $script:DWCatalogFetcher $Url) }
 # Public pages are cached in memory for this app session (shared by scan and per-device workers).
 $cache=Get-DWOnlineCache
 $hit=$null
 $replay=Test-DWTapeReplay   # a replay never reads (or fills) the live in-memory cache
 if (-not $replay -and -not $Fresh -and -not $script:DWCacheRefresh -and $cache.TryGetValue($Url,[ref]$hit) -and ([datetime]::UtcNow - $hit.Item2).TotalMinutes -lt 30) { return [string]$hit.Item1 }
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 # The page text is parsed in English, so English is asked for; the client name stays DeviceWatch.
 $content=[string](Invoke-DWTapePoint -Kind 'http' -Key $Url -Argument @{Url=$Url;T=$TimeoutSec} -Live { param($a) [string](Invoke-WebRequest -Uri $a.Url -UseBasicParsing -TimeoutSec ([Math]::Max(1,$a.T)) -Headers @{ 'User-Agent'='DeviceWatch'; 'Accept-Language'='en-US,en;q=0.8' } -ErrorAction Stop).Content })
 if ($replay) { return $content }
 # An empty search page is not remembered: the retry and the next check must ask the catalog again.
 if ($content.Length -lt 4MB -and -not ($Url -match 'Search\.aspx' -and (Get-DWCatalogPaging $content).Total -eq 0)) { $cache[$Url]=[Tuple]::Create($content,[datetime]::UtcNow) }
 return $content
}
$script:DWCacheRefresh=$false
function Get-DWOnlineCache {
 $c=[AppDomain]::CurrentDomain.GetData('DeviceWatch.OnlineCache')
 if ($null -eq $c) { $c=New-Object 'System.Collections.Concurrent.ConcurrentDictionary[string,object]'; [AppDomain]::CurrentDomain.SetData('DeviceWatch.OnlineCache',$c) }
 return ,$c
}
function Clear-DeviceWatchOnlineCache { $c=Get-DWOnlineCache; $n=$c.Count; $c.Clear(); return $n }
function Set-DeviceWatchOnlineRefresh { param([bool]$Refresh) $script:DWCacheRefresh=$Refresh }
# Seconds left for one request before a deadline (UTC); 0 = no time left. No deadline = the normal timeout.
function Get-DWRequestTimeout {
 param([AllowNull()][object]$Deadline,[int]$TimeoutSec)
 if ($null -eq $Deadline) { return $TimeoutSec }
 $left=([datetime]$Deadline - [datetime]::UtcNow).TotalSeconds
 if ($left -lt 1) { return 0 }
 return [int][Math]::Min($TimeoutSec,[Math]::Floor($left))
}
# Host platform for driver applicability. Tests set $script:DWHostPlatform inside the module.
$script:DWHostPlatform = $null
function Get-DWHostPlatform {
 if ($null -ne $script:DWHostPlatform) { return $script:DWHostPlatform }
 # CLAUDE (G25): the acceptance replay supplies the exported platform; every provider reads it here.
 $o=[AppDomain]::CurrentDomain.GetData('DeviceWatch.PlatformOverride'); if ($null -ne $o) { return $o }
 if ((Get-DWTapeMode) -ne 'Off') { return (Invoke-DWTapePoint -Kind 'platform' -Key 'host' -Live { param($a) Get-DWHostPlatformLive }) }
 return (Get-DWHostPlatformLive)
}
function Get-DWHostPlatformLive {
 $build=0; try { $build=[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuildNumber -ErrorAction Stop).CurrentBuildNumber } catch { $build=[Environment]::OSVersion.Version.Build }
 $arch=if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { [string]$env:PROCESSOR_ARCHITECTURE }
 return [pscustomobject]@{ Build=$build; Arch=$arch.ToUpperInvariant() }
}
# Catalog "Supported products" -> minimum Windows build. $null = not understood (applicability unconfirmed).
$script:DWWin11Builds=@{ '21H2'=22000; '22H2'=22621; '23H2'=22631; '24H2'=26100; '25H2'=26200 }
$script:DWWin10Builds=@{ '1507'=10240; '1511'=10586; '1607'=14393; '1703'=15063; '1709'=16299; '1803'=17134; '1809'=17763; '1903'=18362; '1909'=18363; '2004'=19041; '20H2'=19042; '21H1'=19043; '21H2'=19044; '22H2'=19045 }
function Test-DWCatalogProducts {
 param([string]$Products,[int]$Build)
 $entries=[regex]::Matches([string]$Products,'Windows (1[01])(?: Client)?(?:,? version ([0-9A-Za-z]{4}))?')
 if ($entries.Count -eq 0) { return $null }
 $unknown=$false
 foreach ($e in $entries) {
  $os=$e.Groups[1].Value; $ver=$e.Groups[2].Value
  $min=if ($os -eq '11') { if ($ver) { $script:DWWin11Builds[$ver.ToUpperInvariant()] } else { 22000 } } else { if ($ver) { $script:DWWin10Builds[$ver.ToUpperInvariant()] } else { 10240 } }
  if ($null -eq $min) { $unknown=$true; continue }
  if ($Build -ge [int]$min) { return $true }
 }
 if ($unknown) { return $null }
 return $false
}
function Test-DWCatalogArch {
 param([string]$Arch,[string]$HostArch)
 $tokens=@([regex]::Matches(([string]$Arch).ToUpperInvariant(),'AMD64|X64|ARM64|X86') | ForEach-Object { if ($_.Value -eq 'X64') {'AMD64'} else { $_.Value } })
 if ($tokens.Count -eq 0) { return $null }
 return ($tokens -contains $HostArch.ToUpperInvariant())
}
function Get-DWCatalogKey {
 param([string[]]$HardwareIds)
 foreach ($id in @($HardwareIds)) { $g=[regex]::Match([string]$id,'^UEFI\\RES_\{([0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12})\}'); if ($g.Success) { return $g.Groups[1].Value.ToLowerInvariant() } }
 foreach ($pattern in @('^PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}','^HDAUDIO\\FUNC_[0-9A-F]{2}&VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}','^USB\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}','^HID\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}','^INTELAUDIO\\FUNC_[0-9A-F]{2}&VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}','^ACPI\\[A-Z0-9]{4,12}$')) {
  foreach ($id in @($HardwareIds)) {
   $m=[regex]::Match(([string]$id).Trim(),$pattern,[Text.RegularExpressions.RegexOptions]::IgnoreCase)
   if ($m.Success) { return $m.Value.ToUpperInvariant() }
  }
 }
 return $null
}
function ConvertTo-DWCatalogVersion {
 param([AllowNull()][string]$Text)
 if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
 $clean=$Text.Trim()
 if (-not [regex]::IsMatch($clean,'^[0-9]{1,9}(\.[0-9]{1,9}){1,3}$')) { return $null }
 $v=$null; if ([version]::TryParse($clean,[ref]$v)) { return $v }; return $null
}
function Get-DWCatalogRows {
 param([string]$Html)
 $rows=New-Object 'System.Collections.Generic.List[object]'
 foreach ($m in [regex]::Matches($Html,'<tr id="([0-9a-f-]{36})_R\d+"[^>]*>([\s\S]*?)</tr>')) {
  $cells=@{}
  foreach ($c in [regex]::Matches($m.Groups[2].Value,'<td[^>]*_C(\d)_R\d+"[^>]*>([\s\S]*?)</td>')) {
   $cells[[int]$c.Groups[1].Value]=[Net.WebUtility]::HtmlDecode((($c.Groups[2].Value -replace '<[^>]+>',' ') -replace '\s+',' ').Trim())
  }
  $version=ConvertTo-DWCatalogVersion ([string]$cells[5])
  # Real PC (Round 11): the catalog often shows "n/a" in the version column and carries the version only at the
  # end of the title ("Marvell - Net - 3.1.10.0", "Intel net Driver Update (24.40.0.4)"). Such rows were dropped.
  if ($null -eq $version -and [string]$cells[5] -match '^\s*n/a\s*$') {
   $tv=[regex]::Match([string]$cells[1],'(?:-\s*|\()(\d{1,9}(?:\.\d{1,9}){1,3})\)?\s*$')
   if ($tv.Success) { $version=ConvertTo-DWCatalogVersion $tv.Groups[1].Value }
  }
  $products=[string]$cells[2]; $class=[string]$cells[3]
  if ($null -eq $version -or -not $class.StartsWith('Drivers',[StringComparison]::OrdinalIgnoreCase)) { continue }
  if (-not [regex]::IsMatch($products,'Windows 1[01]')) { continue }
  $rows.Add([pscustomobject]@{ Id=$m.Groups[1].Value; Title=[string]$cells[1]; Products=$products; Classification=$class; Date=[string]$cells[4]; Version=$version })
 }
 return ,$rows.ToArray()
}
function Get-DWCatalogPaging {
 param([string]$Html)
 $m=[regex]::Match($Html,'of\s+(\d+)\s*\(page\s+(\d+)\s+of\s+(\d+)\)')
 $raw=[regex]::Matches($Html,'<tr id="[0-9a-f-]{36}_R\d+"').Count
 $ids=@([regex]::Matches($Html,'<tr id="([0-9a-f-]{36})_R\d+"') | ForEach-Object { $_.Groups[1].Value })
 if ($m.Success) { return [pscustomobject]@{ Total=[int]$m.Groups[1].Value; Page=[int]$m.Groups[2].Value; Pages=[int]$m.Groups[3].Value; Raw=$raw; Ids=$ids; HasPaging=$true } }
 # No paging text: a short page is the whole result; a full page (25 rows) is not known to be complete.
 return [pscustomobject]@{ Total=$raw; Page=1; Pages=$(if ($raw -ge 25) { 0 } else { 1 }); Raw=$raw; Ids=$ids; HasPaging=$false }
}
function Get-DWPauseLedger([hashtable]$Cache) { if ($null -eq $Cache) { return @{} }; if (-not $Cache.ContainsKey('pauseLedger')) { $Cache['pauseLedger']=@{ spent=0 } }; return $Cache['pauseLedger'] }
function Get-DWCatalogSearch {
 param([string]$Key,[int]$TimeoutSec,[int]$MaxPages=15,[hashtable]$ProgressState,[AllowNull()][object]$Deadline,[switch]$Fresh,[hashtable]$PauseLedger)
 $url='https://www.catalog.update.microsoft.com/Search.aspx?q='+[Uri]::EscapeDataString($Key)
 $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { throw 'DeviceWatchDeadline' }
 $html=Invoke-DWCatalogGet $url $t -Fresh:$Fresh
 # Real PC replay (Round 11): the catalog intermittently answers "no results" for a device it lists. One fresh
 # retry before concluding that no driver exists.
 # Round 12, owner's PC: after many searches in a row the catalog starts answering "no results" for a while, then
 # recovers. An empty answer is asked again after a pause (5 s, then 20 s), never reused (-Fresh).
 # Round 13: pauses are bounded - at most 30 s in total per catalog stage (PauseLedger), and never past the deadline,
 # so waiting for a paused catalog cannot use up the time the remaining devices need. Retries after the cap are immediate.
 if ($null -eq $PauseLedger) { $PauseLedger=@{} }; if (-not $PauseLedger.ContainsKey('spent')) { $PauseLedger['spent']=0 }
 # 0.10 (owner's log: about 100 identical "no results" answers in a row): while the catalog is known to be pausing
 # (the check device failed in the last minute), an empty answer is not asked again twice more.
 $pausedNow=($PauseLedger -and $PauseLedger.ContainsKey('pausedAt') -and ([datetime]::UtcNow - [datetime]$PauseLedger['pausedAt']).TotalSeconds -lt 60)
 foreach ($pause in @(5, 20)) {
  if ($pausedNow) { break }
  if ((Get-DWCatalogPaging $html).Total -ne 0) { break }
  $wait=[Math]::Max(0,[Math]::Min($pause, 30-[int]$PauseLedger['spent'])); $left=if ($null -ne $Deadline) { ([datetime]$Deadline - [datetime]::UtcNow).TotalSeconds } else { [double]::MaxValue }; if ($left -le $wait + 1) { break }
  if ($wait -gt 0) { $PauseLedger['spent']=[int]$PauseLedger['spent']+$wait; if ($null -ne $script:DWCatalogSleep) { & $script:DWCatalogSleep $wait } elseif ($null -eq $script:DWCatalogFetcher -and -not (Test-DWTapeReplay)) { Start-Sleep -Seconds $wait } }
  $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -gt 0) { $html=Invoke-DWCatalogGet $url $t -Fresh } }
 $rows=New-Object 'System.Collections.Generic.List[object]'; $pageRows=Get-DWCatalogRows $html; foreach ($r in $pageRows) { $rows.Add($r) }   # Get-DWCatalogRows returns one array object; @() would nest it
 $paging=Get-DWCatalogPaging $html; $read=1; $total=$paging.Total; $pages=$paging.Pages; $consistent=$true
 $seenIds=New-Object 'System.Collections.Generic.HashSet[string]'; $rawRows=0
 foreach ($id in @($paging.Ids)) { [void]$seenIds.Add($id); $rawRows++ }
 while ($pages -gt $read -and $read -lt $MaxPages -and -not (Test-DWProviderStop $ProgressState)) {
  $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { break }   # deadline: stop paging, result is incomplete
  # The catalog pages with a zero-based "p" query parameter (Search.aspx?q=KEY&p=1 is page 2).
  try { $html=Invoke-DWCatalogGet ($url+'&p='+$read) $t } catch { break }   # later page failed: result is incomplete, not an error
  $paging=Get-DWCatalogPaging $html
  if (-not $paging.HasPaging -or $paging.Page -ne ($read+1)) { break }   # malformed or unexpected page: stop rather than double count
  if ($paging.Total -ne $total -or $paging.Pages -ne $pages) { $consistent=$false; break }   # result set changed between pages
  foreach ($id in @($paging.Ids)) { [void]$seenIds.Add($id); $rawRows++ }
  $pageRows=Get-DWCatalogRows $html; foreach ($r in $pageRows) { $rows.Add($r) }
  $read++
 }
 # Complete only if every page was read AND the distinct rows seen equal the count the catalog announced.
 $complete=($consistent -and $pages -ge 1 -and $read -ge $pages -and $seenIds.Count -eq $total -and $rawRows -eq $total)
 return [pscustomobject]@{ Rows=@($rows.ToArray()); Complete=$complete; Total=$total; PagesRead=$read; Pages=$pages; DistinctSeen=$seenIds.Count; RowsSeen=$rawRows }
}
function Get-DWCatalogDetail {
 param([string]$Html)
 $ids=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
 $start=$Html.IndexOf('id="driverhwIDs"')
 if ($start -ge 0) {
  $end=$Html.IndexOf('boxTitleDetails',$start); if ($end -lt 0) { $end=$Html.Length }
  foreach ($m in [regex]::Matches($Html.Substring($start,$end-$start),'<div[^>]*>\s*([^<>]+?)\s*</div>')) { [void]$ids.Add([Net.WebUtility]::HtmlDecode($m.Groups[1].Value).Trim()) }
 }
 $model=[regex]::Match($Html,'id="ScopedViewHandler_driverModel"[^>]*>([\s\S]*?)</span>')
 $models=@(); if ($model.Success) { $models=@(([Net.WebUtility]::HtmlDecode(($model.Groups[1].Value -replace '<[^>]+>',' ').Trim())) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
 $field={ param($id) $f=[regex]::Match($Html,'(?s)<div[^>]*id="'+$id+'"[^>]*>(.*?)</div>'); if ($f.Success) { (([Net.WebUtility]::HtmlDecode(($f.Groups[1].Value -replace '<[^>]+>',' '))) -replace '\s+',' ').Trim() } else { '' } }
 $arch=((& $field 'archDiv') -replace '^Architecture:\s*','')
 $products=((& $field 'productsDiv') -replace '^Supported products:\s*','')
 $provider=((& $field 'driverProviderDiv') -replace '^Driver Provider:\s*','')
 $title=[regex]::Match($Html,'(?s)<span[^>]*id="ScopedViewHandler_titleText"[^>]*>(.*?)</span>'); $titleText=if ($title.Success) { ([Net.WebUtility]::HtmlDecode(($title.Groups[1].Value -replace '<[^>]+>',' ')) -replace '\s+',' ').Trim() } else { '' }
 return [pscustomobject]@{ HardwareIds=$ids; Models=$models; Architecture=$arch; Products=$products; Provider=$provider; Title=$titleText }
}
function Find-DeviceWatchCatalogDriver {
 [CmdletBinding()]
 param([AllowEmptyCollection()][string[]]$HardwareIds=@(),[AllowEmptyCollection()][string[]]$CompatibleIds=@(),[AllowNull()][string]$InstalledVersion,[int]$TimeoutSec=20,[int]$MaxDetails=6,[int]$MaxPages=15,[hashtable]$ProgressState,[hashtable]$Cache,[AllowNull()][object]$Deadline)
 if ($null -eq $Cache) { $Cache=@{} }
 $key=Get-DWCatalogKey $HardwareIds
 if (-not $key) { return [pscustomobject]@{ Status='NoKey'; Key=$null } }
 try {
  $searchKey='search|'+$key
  if ((Get-DWRequestTimeout $Deadline $TimeoutSec) -le 0) { return [pscustomobject]@{ Status='Stopped'; Key=$key } }
  if (-not $Cache.ContainsKey($searchKey)) { $Cache[$searchKey]=Get-DWCatalogSearch $key $TimeoutSec $MaxPages $ProgressState $Deadline -PauseLedger (Get-DWPauseLedger $Cache) }
  $search=$Cache[$searchKey]; $rows=@($search.Rows); $complete=[bool]$search.Complete
  $platform=Get-DWHostPlatform
  if ($rows.Count -eq 0 -and $complete) {
   # Real PC replay (Round 11): some machines get "no results" for every catalog search. Before concluding that no
   # driver exists, a device the catalog always lists must return results; otherwise the catalog is unavailable.
   # Round 12, owner's PC: the catalog also pauses ("no results" for everything) after many searches, so an empty
   # answer is only "no driver" if the check device answers right now (asked fresh, never from memory) and this
   # device, asked again, is still empty. A failed check is remembered for a minute so a paused catalog costs one wait.
   $now=[datetime]::UtcNow
   if ($Cache.ContainsKey('canaryFailAt') -and ($now - [datetime]$Cache['canaryFailAt']).TotalSeconds -lt 60) { return [pscustomobject]@{ Status='Error'; Key=$key; Unavailable=$true } }
   $c=$null; try { $c=Get-DWCatalogSearch 'PCI\VEN_8086&DEV_2723' $TimeoutSec 1 $ProgressState $Deadline -Fresh -PauseLedger (Get-DWPauseLedger $Cache) } catch {}
   if ($null -eq $c -or [int]$c.Total -le 0) { $Cache['canaryFailAt']=[datetime]::UtcNow; (Get-DWPauseLedger $Cache)['pausedAt']=[datetime]::UtcNow; return [pscustomobject]@{ Status='Error'; Key=$key; Unavailable=$true } }
   $again=Get-DWCatalogSearch $key $TimeoutSec $MaxPages $ProgressState $Deadline -Fresh -PauseLedger (Get-DWPauseLedger $Cache); $Cache[$searchKey]=$again; $search=$again; $rows=@($search.Rows); $complete=[bool]$search.Complete
  }
  if ($rows.Count -eq 0) { if ($complete) { return [pscustomobject]@{ Status='NotFound'; Key=$key } } else { return [pscustomobject]@{ Status='Unverified'; Key=$key; Complete=$false; Total=$search.Total; Checked=0 } } }
  $exact=@($HardwareIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
  $compat=@($CompatibleIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
  $seen=@{}; $checked=0; $compatHit=$null; $notApplicable=0
  foreach ($row in @($rows | Sort-Object -Property @{Expression={$_.Version};Descending=$true},@{Expression={$_.Id};Descending=$false})) {
   if ($seen.ContainsKey($row.Id)) { continue }; $seen[$row.Id]=$true
   if ($checked -ge $MaxDetails) { break }
   if (Test-DWProviderStop $ProgressState) { return [pscustomobject]@{ Status='Stopped'; Key=$key } }
   $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { return [pscustomobject]@{ Status='Stopped'; Key=$key; Checked=$checked } }
   $checked++
   $detailKey='detail|'+$row.Id
   if (-not $Cache.ContainsKey($detailKey)) { $Cache[$detailKey]=Get-DWCatalogDetail (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$row.Id) $t) }
   $detail=$Cache[$detailKey]
   $hitIds=@($exact | Where-Object { $detail.HardwareIds.Contains($_) }); $hit=$hitIds.Count -gt 0
   if (-not $hit) {
    if ($null -eq $compatHit -and @($compat | Where-Object { $detail.HardwareIds.Contains($_) }).Count -gt 0) { $compatHit=$row }
    continue
   }
   # Same hardware ID is not enough: the package must also target this architecture and Windows build.
   $archOk=Test-DWCatalogArch $detail.Architecture $platform.Arch
   $osOk=Test-DWCatalogProducts $(if ($detail.Products) { $detail.Products } else { $row.Products }) $platform.Build
   if ($archOk -eq $false -or $osOk -eq $false) { $notApplicable++; continue }
   $status='Unknown'
   $installed=ConvertTo-DWCatalogVersion $InstalledVersion
   if ($null -ne $installed) { $status=if ($row.Version -gt $installed) {'Newer'} elseif ($row.Version -eq $installed) {'Current'} else {'InstalledNewer'} }
   # "Current" means nothing newer exists in the catalog for this device: only claim it after reading every result page.
   if ($status -in @('Current','InstalledNewer') -and -not $complete) { $status='Incomplete' }
   # ...and only when the package is confirmed for this architecture and Windows build.
   elseif ($status -in @('Current','InstalledNewer') -and -not ($archOk -eq $true -and $osOk -eq $true)) { $status='CurrentUnconfirmed' }
   return [pscustomobject]@{ Status=$status; Key=$key; Version=$row.Version.ToString(); Date=$row.Date; Title=$row.Title; UpdateId=$row.Id
    Url=('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$row.Id); Models=@($detail.Models); Checked=$checked
    Complete=$complete; Total=$search.Total; ArchConfirmed=($archOk -eq $true); OsConfirmed=($osOk -eq $true); Architecture=$detail.Architecture; Products=$detail.Products; NotApplicable=$notApplicable
    # Round 11 review: say whether the package names this device's own subsystem (board-specific) or only its chip.
    SubsystemMatch=(@($hitIds | Where-Object { $_ -match '&SUBSYS_' }).Count -gt 0); DeviceHasSubsystem=(@($exact | Where-Object { $_ -match '&SUBSYS_' }).Count -gt 0) }
  }
  if ($null -ne $compatHit) { return [pscustomobject]@{ Status='CompatibleOnly'; Key=$key; Version=$compatHit.Version.ToString(); Title=$compatHit.Title; Checked=$checked; Complete=$complete } }
  if ($notApplicable -gt 0 -and $complete -and $checked -lt $MaxDetails) { return [pscustomobject]@{ Status='NotFound'; Key=$key; Checked=$checked; NotApplicable=$notApplicable } }
  return [pscustomobject]@{ Status='Unverified'; Key=$key; Checked=$checked; Complete=$complete; NotApplicable=$notApplicable }
 } catch { if ([string]$_.Exception.Message -eq 'DeviceWatchDeadline') { return [pscustomobject]@{ Status='Stopped'; Key=$key } }; return [pscustomobject]@{ Status='Error'; Key=$key } }
}
function Update-DeviceWatchCatalogDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[int]$BudgetSeconds=120,[int]$TimeoutSec=20)
 $notices=New-Object 'System.Collections.Generic.List[string]'; $cache=@{}
 $stats=@{ Checked=0; Newer=0; Current=0; NotFound=0; Unverified=0; Errors=0; Skipped=0 }
 $budget=[Diagnostics.Stopwatch]::StartNew(); $deadline=[datetime]::UtcNow.AddSeconds($BudgetSeconds)
 foreach ($item in $Items) {
  $kind=[string](Get-DWProperty $item 'Kind')
  if ($kind -eq 'firmware') { Update-DWCatalogFirmwareIdentity $item $ProgressState $deadline $TimeoutSec $cache; continue }
  if ($kind -ne 'driver') { continue }
  $provider=[string](Get-DWProperty $item 'Provider')
  if ($provider -match '^(Microsoft|Microsoft Corporation|Microsoft Windows)$') { continue }
  if ((Test-DWProviderStop $ProgressState) -or $budget.Elapsed.TotalSeconds -ge $BudgetSeconds) { $stats.Skipped++; Set-DWProperty $item 'CatalogResult' 'Stopped'; Set-DWProperty $item 'MatchDetails' ((([string](Get-DWProperty $item 'MatchDetails'))+' The Microsoft Update Catalog check stopped at its time limit before this device; it was not checked.').Trim()); continue }
  if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking Microsoft Update Catalog for newer drivers...' }
  $r=Find-DeviceWatchCatalogDriver -HardwareIds @(Get-DWProperty $item 'PrivateHardwareIds') -CompatibleIds @(Get-DWProperty $item 'PrivateCompatibleIds') -InstalledVersion ([string](Get-DWProperty $item 'InstalledVersion')) -TimeoutSec $TimeoutSec -ProgressState $ProgressState -Cache $cache -Deadline $deadline
  if ($r.Status -eq 'NoKey') { continue }
  Set-DWProperty $item 'CatalogResult' ([string]$r.Status)
  if ($r.Status -eq 'Error' -and $r.PSObject.Properties['Unavailable'] -and $r.Unavailable) { Set-DWProperty $item 'CatalogUnavailable' $true }   # Round 12: lets a fresh Windows Update scan stand in (Option B)   # Round 11 review: other sources need to know whether the catalog was actually checked
  if ($r.Status -eq 'Stopped') { $stats.Skipped++; Set-DWProperty $item 'MatchDetails' ((([string](Get-DWProperty $item 'MatchDetails'))+' The Microsoft Update Catalog check stopped at its time limit before this device; it was not checked.').Trim()); continue }
  $stats.Checked++
  Set-DWProperty $item 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  $hasOffer=([string](Get-DWProperty $item 'Status') -eq 'Available')
  $details=[string](Get-DWProperty $item 'MatchDetails')
  switch ($r.Status) {
   'Newer' {
    $stats.Newer++
    Set-DWProperty $item 'AvailableVersion' $r.Version
    $idCheck=if ($r.PSObject.Properties['SubsystemMatch'] -and -not $r.SubsystemMatch -and $r.DeviceHasSubsystem) {'hardware ID: chip-level only (the package does not name this device''s board subsystem)'} else {'exact hardware ID: yes'}
    $checks=@($idCheck; ('architecture: '+$(if ($r.ArchConfirmed) {'yes ('+$r.Architecture+')'} else {'not stated'})); ('Windows version: '+$(if ($r.OsConfirmed) {'yes'} else {'not confirmed'})); ('all catalog results read: '+$(if ($r.Complete) {'yes'} else {'no (of '+$r.Total+'); a later version may exist'})))
    if (-not $hasOffer) {
     # Windows Update chooses drivers by ranking, PC-specific targeting and signatures as well as hardware ID,
     # so a catalog package it has not offered is a possible update, never a verified one.
     Set-DWProperty $item 'Status' 'Review'; Set-DWProperty $item 'StatusLabel' ('Possible update: '+$r.Version+' in Microsoft catalog'); Set-DWProperty $item 'Evidence' 'Possible'
     Set-DWProperty $item 'SourceName' 'Microsoft Update Catalog'; Set-DWProperty $item 'SourceUrl' $r.Url; Set-DWProperty $item 'ActionTarget' $r.Url; Set-DWProperty $item 'ActionLabel' 'Open catalog entry'
    }
    Set-DWProperty $item 'MatchDetails' (('Microsoft Update Catalog lists '+$r.Title+' (version '+$r.Version+', '+$r.Date+'). Checks: '+($checks -join '; ')+'. Windows Update has not offered it to this PC; the PC or device maker may target a different package, so confirm it is right for your system before installing. '+$details).Trim())
   }
   'CurrentUnconfirmed' { $stats.Unverified++; Set-DWProperty $item 'AvailableVersion' $r.Version; if (-not $hasOffer) { Set-DWProperty $item 'Status' 'Review'; Set-DWProperty $item 'StatusLabel' 'Matches catalog; compatibility not confirmed'; Set-DWProperty $item 'Evidence' 'Unavailable' }
    Set-DWProperty $item 'MatchDetails' (($details+' The newest Microsoft Update Catalog driver for this hardware ID is '+$r.Version+', but the catalog does not confirm it targets this Windows version and architecture, so DeviceWatch does not call this current.').Trim()) }
   'Incomplete' { $stats.Unverified++; Set-DWProperty $item 'AvailableVersion' 'Not verified'; if (-not $hasOffer) { Set-DWProperty $item 'StatusLabel' 'Catalog check incomplete'; Set-DWProperty $item 'Evidence' 'Unavailable' }
    Set-DWProperty $item 'MatchDetails' (($details+' The Microsoft Update Catalog has '+$r.Total+' results for this device family; DeviceWatch could not read them all, so it cannot say whether a newer driver than '+$r.Version+' exists.').Trim()) }
   # Third export: the newest catalog driver is not the maker's newest (a printer's catalog driver dated years
   # before the maker's current full package). The catalog alone shows what Windows Update distributes, so a
   # match is recorded (other sources read CatalogResult) but is not called up to date until a maker source agrees.
   'Current' { $stats.Current++; Set-DWProperty $item 'AvailableVersion' $r.Version; if (-not $hasOffer) { Set-DWProperty $item 'Status' 'Review'; Set-DWProperty $item 'StatusLabel' 'Newest Windows Update catalog driver installed; maker''s own downloads not checked'; Set-DWProperty $item 'Evidence' 'Unavailable' }
    Set-DWProperty $item 'MatchDetails' (('The installed version matches the newest Microsoft Update Catalog driver for this exact hardware ID ('+$r.Version+'). The manufacturer may publish newer releases on its own site, so DeviceWatch does not call this up to date from the catalog alone. '+$details).Trim()) }
   'InstalledNewer' { $stats.Current++; Set-DWProperty $item 'AvailableVersion' $r.Version; if (-not $hasOffer) { Set-DWProperty $item 'Status' 'Review'; Set-DWProperty $item 'StatusLabel' 'Newer than the Windows Update catalog driver; maker''s own downloads not checked'; Set-DWProperty $item 'Evidence' 'Unavailable' }
    Set-DWProperty $item 'MatchDetails' (('The installed version is newer than the newest Microsoft Update Catalog driver for this exact hardware ID ('+$r.Version+'), probably from the manufacturer; whether the manufacturer has a newer one was not checked. '+$details).Trim()) }
   'NotFound' { $stats.NotFound++; Set-DWProperty $item 'MatchDetails' (($details+' No driver for this device, Windows version and architecture was found in the Microsoft Update Catalog.').Trim()) }
   'CompatibleOnly' { $stats.Unverified++; Set-DWProperty $item 'MatchDetails' (($details+' The Microsoft Update Catalog has a generic driver ('+$r.Version+') that matches only a compatible ID; not treated as an update for this exact device.').Trim()) }
   'Error' { $stats.Errors++; if (-not $hasOffer) { Set-DWProperty $item 'Evidence' 'Unavailable' }; Set-DWProperty $item 'MatchDetails' (($details+$(if ($r.PSObject.Properties['Unavailable']) {' The Microsoft Update Catalog returned no results even for a device it always lists, so it is unavailable from this PC right now; it was not checked.'} else {' The Microsoft Update Catalog lookup for this device failed.'})).Trim()) }
   default { $stats.Unverified++
    # A lookup that ends without an answer says why, so a board-maker "current" next to it is read correctly.
    $rv={param($n) $p=$r.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) {[int]$p.Value} else {0}}
    $tot=& $rv 'Total'; $na=& $rv 'NotApplicable'
    Set-DWProperty $item 'MatchDetails' (($details+' Microsoft Update Catalog: '+(& $rv 'Checked')+' result(s) checked'+$(if ($tot) {' of '+$tot} else {''})+$(if ($na) {' ('+$na+' not for this Windows version or architecture)'} else {''})+'; none lists this exact hardware ID within the check limit, so the catalog does not show whether a newer driver exists.').Trim()) }
  }
 }
 if ($stats.Errors -gt 0) { $notices.Add('Some Microsoft Update Catalog lookups failed. Network access or the catalog site may need review.') }
 if ($stats.Skipped -gt 0) { $notices.Add('The catalog check stopped at its time limit; '+$stats.Skipped+' drivers were not checked.') }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()); Stats=[pscustomobject]$stats }
}
# ---------------------------------------------------------------------------------------------
# Samsung consumer SSD firmware: Samsung's public tools page links one firmware image per model,
# named Samsung_SSD_<MODEL>_<VERSION>.iso. Only the page is read; nothing is downloaded.
# ---------------------------------------------------------------------------------------------
$script:SamsungToolsUrl='https://semiconductor.samsung.com/consumer-storage/support/tools/'
function ConvertTo-DWSamsungSeries {
 param([string]$Text)
 $x=($Text -replace '_',' ') -replace '\s+',' '
 $x=$x.ToUpperInvariant().Trim()
 $x=[regex]::Replace($x,'^(SAMSUNG\s+)?(SSD\s+)?','')
 $x=[regex]::Replace($x,'\s+FIRMWARE$','')
 $x=[regex]::Replace($x,'\b\d+(\.\d+)?\s?(GB|TB)\b','')
 $x=[regex]::Replace($x,'\bWITH HEATSINK\b','')
 $x=[regex]::Replace($x,'\s+SERIES$','')
 return ($x -replace '\s+',' ').Trim()
}
function Get-DWSamsungFirmwareList {
 param([string]$Html)
 $map=@{}
 foreach ($m in [regex]::Matches($Html,'Samsung_SSD_([A-Za-z0-9_.]+?)_([A-Z0-9]{8})((?:_[A-Za-z]+)?)\.iso')) {
  if ($m.Groups[1].Value -match '(?i)mac' -or $m.Groups[3].Value -match '(?i)mac') { continue }
  $series=ConvertTo-DWSamsungSeries $m.Groups[1].Value
  if ($series -and -not $map.ContainsKey($series)) { $map[$series]=$m.Groups[2].Value.ToUpperInvariant() }
 }
 return $map
}
function Compare-DWSamsungFirmware {
 param([string]$Installed,[string]$Latest)
 $i=([string]$Installed).Trim().ToUpperInvariant(); $l=([string]$Latest).Trim().ToUpperInvariant()
 if (-not $i -or -not $l -or $i -eq 'NOT EXPOSED') { return 'Unknown' }
 if ($i -eq $l) { return 'Current' }
 # Samsung revisions share a model suffix and increase the leading digit (e.g. 4B2QJXD7 -> 7B2QJXD7).
 if ($i.Length -eq $l.Length -and $i.Substring(1) -eq $l.Substring(1) -and [char]::IsDigit($i[0]) -and [char]::IsDigit($l[0])) {
  if ([int][string]$i[0] -lt [int][string]$l[0]) { return 'Newer' } else { return 'InstalledNewer' }
 }
 if ($i.Length -lt $l.Length -and $i.Length -ge 4) {
  # Windows showed only part of the revision. An older release digit is still provably older,
  # but a matching prefix does not prove the hidden part matches.
  $partial=Compare-DWSamsungFirmware $i $l.Substring(0,$i.Length)
  if ($partial -eq 'Current') { return 'ProbablyCurrent' }
  # An older release digit is very likely older, but the hidden part is unknown: never a confirmed update.
  if ($partial -eq 'Newer') { return 'ProbablyNewer' }
  return $partial
 }
 return 'Unknown'
}
function Update-DeviceWatchSamsungFirmware {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[int]$TimeoutSec=20)
 $notices=New-Object 'System.Collections.Generic.List[string]'
 $rows=@($Items | Where-Object { (Get-DWProperty $_ 'Kind') -eq 'firmware' -and [string](Get-DWProperty $_ 'Method') -eq 'Windows disk firmware inventory' -and [string](Get-DWProperty $_ 'Name') -match '(?i)^Samsung' })
 if ($rows.Count -eq 0 -or (Test-DWProviderStop $ProgressState)) { return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking Samsung SSD firmware list...' }
 try { $list=Get-DWSamsungFirmwareList (Invoke-DWCatalogGet $script:SamsungToolsUrl $TimeoutSec) }
 catch { foreach ($r in $rows) { Set-DWProperty $r 'Evidence' 'Unavailable' }; $notices.Add('The Samsung SSD firmware list could not be read.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 if ($list.Count -eq 0) { $notices.Add('The Samsung SSD firmware list format was not recognised; firmware was not compared.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 foreach ($row in $rows) {
  $series=ConvertTo-DWSamsungSeries ([string](Get-DWProperty $row 'Name'))
  if (-not $list.ContainsKey($series)) { Set-DWProperty $row 'MatchDetails' ('Samsung does not list a firmware download for "'+$series+'" (OEM or unlisted model). Check the PC maker for OEM drives.'); continue }
  $latest=$list[$series]; $installed=[string](Get-DWProperty $row 'InstalledVersion')
  Set-DWProperty $row 'AvailableVersion' $latest; Set-DWProperty $row 'SourceName' 'Samsung SSD firmware list'
  Set-DWProperty $row 'SourceUrl' $script:SamsungToolsUrl; Set-DWProperty $row 'ActionTarget' $script:SamsungToolsUrl; Set-DWProperty $row 'ActionLabel' 'Open Samsung firmware page'
  Set-DWProperty $row 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  switch (Compare-DWSamsungFirmware $installed $latest) {
   'Current' { Set-DWProperty $row 'Status' 'Current'; Set-DWProperty $row 'StatusLabel' 'Latest Samsung firmware installed'; Set-DWProperty $row 'Evidence' 'Current'
    Set-DWProperty $row 'MatchDetails' ('Installed firmware '+$installed+' matches the latest firmware Samsung lists for the '+$series+' ('+$latest+').') }
   'Newer' { Set-DWProperty $row 'Status' 'Available'; Set-DWProperty $row 'StatusLabel' ('Newer Samsung firmware: '+$latest); Set-DWProperty $row 'Evidence' 'Confirmed'
    Set-DWProperty $row 'MatchDetails' ('Samsung lists firmware '+$latest+' for the '+$series+'; this drive reports '+$installed+'. Update with Samsung Magician; back up first.') }
   'ProbablyNewer' { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' ('Possible update: Samsung lists '+$latest); Set-DWProperty $row 'Evidence' 'Possible'
    Set-DWProperty $row 'MatchDetails' ('Samsung lists '+$latest+' for the '+$series+'. Windows reports only "'+$installed+'", whose release digit is lower, so an update is likely; confirm the full version in Samsung Magician.') }
   'ProbablyCurrent' { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Probably current (version shortened by Windows)'; Set-DWProperty $row 'Evidence' 'Unavailable'
    Set-DWProperty $row 'MatchDetails' ('Samsung lists '+$latest+'. Windows reports only "'+$installed+'", which matches its start; confirm the full version in Samsung Magician.') }
   'InstalledNewer' { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Newer than Samsung''s listed firmware'; Set-DWProperty $row 'Evidence' 'Unavailable'
    Set-DWProperty $row 'MatchDetails' ('This drive reports '+$installed+', newer than the '+$latest+' Samsung lists for the '+$series+'. Samsung Magician shows the authoritative status.') }
   default { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Compare with Samsung Magician'; Set-DWProperty $row 'Evidence' 'Unavailable'
    Set-DWProperty $row 'MatchDetails' ('Samsung lists '+$latest+' for the '+$series+'; this drive reports '+$installed+', which does not follow the same numbering. Samsung Magician shows the authoritative status.') }
  }
 }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) }
}
# ---------------------------------------------------------------------------------------------
# ASUS motherboard BIOS: ASUS's public support service lists BIOS releases per board model.
# Sends only the public board model name (e.g. "ProArt Z790-CREATOR WIFI"); nothing is downloaded.
# ---------------------------------------------------------------------------------------------
function Get-DWAsusBiosReleases {
 param([string]$Json)
 $data=$Json | ConvertFrom-Json
 $out=New-Object 'System.Collections.Generic.List[object]'
 foreach ($group in @($data.Result.Obj)) {
  if ([string](Get-DWProperty $group 'Name') -ne 'BIOS') { continue }
  foreach ($f in @(Get-DWProperty $group 'Files')) {
   $v=[string](Get-DWProperty $f 'Version')
   if (-not [regex]::IsMatch($v.Trim(),'^[0-9]{1,6}$')) { continue }
   # ASUS also publishes beta BIOS with ordinary numbers: require the release flag and no beta wording.
   $rel=Get-DWProperty $f 'IsRelease'; if ([string]$rel -ne '1') { continue }   # missing flag = not proven a release
   if ([regex]::IsMatch(([string](Get-DWProperty $f 'Title'))+' '+([string](Get-DWProperty $f 'Description')),'(?i)\bbeta\b')) { continue }
   $dl=Get-DWProperty $f 'DownloadUrl'; $dlText=if ($null -eq $dl) { '' } elseif ($dl -is [string]) { $dl } else { [string](Get-DWProperty $dl 'Global') }
   # Board identity from every place ASUS names it; each must parse, and all must agree (exact, not substring).
   $names=New-Object 'System.Collections.Generic.List[string]'
   # Contract: the file Id is required; a download URL and a title are optional, but if present they
   # must parse and name the same board. Anything missing, malformed or inconsistent rejects the file.
   $idText=[string](Get-DWProperty $f 'Id')
   $idFile=if ($idText.Contains('@')) { ($idText -split '@')[-1] } else { '' }
   if ([string]::IsNullOrWhiteSpace($idFile)) { $names.Add('?') }
   $sources=@($idFile); if (-not [string]::IsNullOrWhiteSpace($dlText)) { $sources+=([regex]::Match($dlText,'[^/?]+(?=\?|$)').Value) }
   foreach ($fileName in $sources) {
    $fm=[regex]::Match([string]$fileName,'^(.+?)-ASUS-[0-9A-Za-z]+\.(?:zip|cap|CAP)$'); if ($fm.Success) { $names.Add(($fm.Groups[1].Value -replace '[^A-Za-z0-9]','').ToUpperInvariant()) } else { $names.Add('?') }
   }
   $titleText=([string](Get-DWProperty $f 'Title')).Trim()
   if ($titleText) { $ft=[regex]::Match($titleText,'^(.+?)\s+BIOS\s+[0-9]+\s*$'); if ($ft.Success) { $names.Add(($ft.Groups[1].Value -replace '[^A-Za-z0-9]','').ToUpperInvariant()) } else { $names.Add('?') } }
   $distinct=@($names | Select-Object -Unique)
   $ident=if ($distinct.Count -eq 1 -and $distinct[0] -ne '?') { $distinct[0] } else { '' }
   $out.Add([pscustomobject]@{ Ident=$ident; DownloadUrl=$dlText; Sha256=([string](Get-DWProperty $f 'sha256')).Trim().ToLowerInvariant(); FileSize=[string](Get-DWProperty $f 'FileSize'); Version=[int]$v.Trim(); Date=[string](Get-DWProperty $f 'ReleaseDate'); Notes=(Get-DWText ([string](Get-DWProperty $f 'Description') -replace '<br\s*/?>',' ' -replace '<[^>]+>','') 1500) })
  }
 }
 # Plain pipeline output; callers wrap with @() (a leading comma would nest the array one level deeper).
 return @($out.ToArray() | Sort-Object Version -Descending)
}
function Update-DeviceWatchAsusBios {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[AllowNull()][string]$BoardMaker,[AllowNull()][string]$BoardProduct,[hashtable]$ProgressState,[int]$TimeoutSec=20)
 $notices=New-Object 'System.Collections.Generic.List[string]'
 $bios=@($Items | Where-Object { [string](Get-DWProperty $_ 'Name') -eq 'System BIOS / UEFI' })
 if ($bios.Count -ne 1 -or [string]::IsNullOrWhiteSpace($BoardProduct) -or -not [regex]::IsMatch([string]$BoardMaker,'(?i)\bASUS|ASUSTeK') -or (Test-DWProviderStop $ProgressState)) { return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 $row=$bios[0]
 if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking ASUS BIOS releases...' }
 try { $releases=@(Get-DWAsusBiosReleases (Invoke-DWCatalogGet ('https://www.asus.com/support/api/product.asmx/GetPDBIOS?website=global&model='+[Uri]::EscapeDataString($BoardProduct.Trim())) $TimeoutSec)) }
 catch { Set-DWProperty $row 'Evidence' 'Unavailable'; $notices.Add('The ASUS BIOS list could not be read.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 $boardKey=($BoardProduct -replace '[^A-Za-z0-9]','').ToUpperInvariant()
 # Exact board identity: "Z790-CREATOR" files never satisfy a "Z790-CREATOR WIFI" board, or the reverse.
 $releases=@($releases | Where-Object { $_.Ident -ceq $boardKey })
 if ($releases.Count -eq 0) { Set-DWProperty $row 'Evidence' 'Unavailable'; Set-DWProperty $row 'MatchDetails' ('ASUS did not return released (non-beta) BIOS files that name the "'+$BoardProduct+'". Check the ASUS support site for this board.'); return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 $latest=$releases[0]; $installedText=([string](Get-DWProperty $row 'InstalledVersion')).Trim()
 Set-DWProperty $row 'AvailableVersion' ([string]$latest.Version); Set-DWProperty $row 'SourceName' ('ASUS BIOS list for '+$BoardProduct)
 Set-DWProperty $row 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
 if (-not [regex]::IsMatch($installedText,'^[0-9]{1,6}$')) {
  Set-DWProperty $row 'StatusLabel' 'Compare with ASUS BIOS list'; Set-DWProperty $row 'Evidence' 'Unavailable'
  Set-DWProperty $row 'MatchDetails' ('ASUS lists BIOS '+$latest.Version+' ('+$latest.Date+') for the '+$BoardProduct+'; this PC reports "'+$installedText+'", which does not use the same numbering.')
 } elseif ([int]$installedText -lt $latest.Version) {
  Set-DWProperty $row 'Status' 'Available'; Set-DWProperty $row 'StatusLabel' ('Newer ASUS BIOS: '+$latest.Version+' ('+$latest.Date+')'); Set-DWProperty $row 'Evidence' 'Confirmed'
  if ($latest.DownloadUrl -and $latest.Sha256 -match '^[0-9a-f]{64}$') { Set-DWProperty $row 'DownloadUrl' $latest.DownloadUrl; Set-DWProperty $row 'DownloadSha256' $latest.Sha256; Set-DWProperty $row 'DownloadSize' $latest.FileSize }
  Set-DWProperty $row 'MatchDetails' ('ASUS lists BIOS '+$latest.Version+' released '+$latest.Date+' for the '+$BoardProduct+'; this PC has '+$installedText+'. Read the release notes first: BIOS updates can also update Intel ME or AMD AGESA and may not be reversible. Use ASUS EZ Flash or BIOS FlashBack as ASUS describes.')
  Set-DWProperty $row 'ReleaseNotes' ('ASUS release notes for '+$latest.Version+': '+$latest.Notes)
 } else {
  Set-DWProperty $row 'Status' 'Current'; Set-DWProperty $row 'StatusLabel' 'Latest ASUS BIOS installed'; Set-DWProperty $row 'Evidence' 'Current'
  Set-DWProperty $row 'MatchDetails' ('This PC has BIOS '+$installedText+'; the newest ASUS lists for the '+$BoardProduct+' is '+$latest.Version+' ('+$latest.Date+').')
 }
 # Board-specific ASUS BIOS page, linked only after the page itself confirms the exact board name.
 $page=Get-DWVerifiedAsusPage $BoardProduct $TimeoutSec
 if ($page) { Set-DWProperty $row 'SourceUrl' $page; Set-DWProperty $row 'ActionTarget' $page; Set-DWProperty $row 'ActionLabel' 'Open this board''s ASUS BIOS page' }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) }
}
function Get-DWVerifiedAsusPage {
 param([string]$BoardProduct,[int]$TimeoutSec=20)
 $model=([string]$BoardProduct).Trim()
 if ($model -notmatch '^[A-Za-z0-9 ._-]{2,60}$') { return $null }
 $url='https://www.asus.com/supportonly/'+([Uri]::EscapeDataString($model))+'/HelpDesk_BIOS/'
 if (-not (Test-DeviceWatchActionTarget $url)) { return $null }
 try { $html=Invoke-DWCatalogGet $url $TimeoutSec } catch { return $null }
 $title=[regex]::Match($html,'(?is)<title>\s*(.*?)\s*</title>').Groups[1].Value
 $named=([regex]::Match([Net.WebUtility]::HtmlDecode($title),'^(.+?)\s+-\s+Support').Groups[1].Value -replace '[^A-Za-z0-9]','').ToUpperInvariant()
 if ($named -and $named -ceq ($model -replace '[^A-Za-z0-9]','').ToUpperInvariant()) { return $url }
 return $null
}
# ---------------------------------------------------------------------------------------------
# UEFI firmware resources ("Device Firmware"): Windows exposes only a GUID. If a Microsoft Update
# Catalog package lists this exact resource ID, its title and provider identify the part.
# ---------------------------------------------------------------------------------------------
function Update-DWCatalogFirmwareIdentity {
 param($Item,[hashtable]$ProgressState,[datetime]$Deadline,[int]$TimeoutSec,[hashtable]$Cache)
 $ids=@(@(Get-DWProperty $Item 'PrivateHardwareIds') | Where-Object { [string]$_ -match '^UEFI\\RES_\{' })
 if ($ids.Count -eq 0 -or [string](Get-DWProperty $Item 'Name') -eq 'System BIOS / UEFI') { return }
 $guid=Get-DWCatalogKey $ids
 if (-not $guid -or (Test-DWProviderStop $ProgressState)) { return }
 if ($null -ne $ProgressState) { $ProgressState['Phase']='Identifying firmware components...' }
 $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { return }
 try {
  $key='fwsearch|'+$guid
  if (-not $Cache.ContainsKey($key)) { $Cache[$key]=Get-DWCatalogSearch $guid $TimeoutSec 4 $ProgressState $Deadline -PauseLedger (Get-DWPauseLedger $Cache) }
  $hit=$null
  foreach ($row in @($Cache[$key].Rows | Select-Object -First 4)) {
   $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { break }
   $detail=Get-DWCatalogDetail (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$row.Id) $t)
   if (@($ids | Where-Object { $detail.HardwareIds.Contains(([string]$_).Trim()) }).Count -gt 0 -or $detail.HardwareIds.Contains('UEFI\RES_{'+$guid+'}')) { $hit=[pscustomobject]@{ Row=$row; Detail=$detail }; break }
  }
  Set-DWProperty $Item 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  if ($null -eq $hit) {
   # Second vendor-published source: the LVFS firmware database, matched on the exact GUID.
   $lv=Get-DWLvfsIdentity $guid $Deadline $TimeoutSec
   if ($null -ne $lv) {
    if ([string](Get-DWProperty $Item 'Name') -match '^(Device Firmware|Device firmware|Firmware)$') { Set-DWProperty $Item 'Name' (($lv.Name -replace '(?i)\s+(firmware\s+)?update$','')+' firmware') }
    Set-DWProperty $Item 'Description' ((([string](Get-DWProperty $Item 'Description'))+' Identified from the LVFS firmware database (fwupd.org): "'+$lv.Name+'".').Trim())
    Set-DWProperty $Item 'SourceName' 'LVFS firmware database'; Set-DWProperty $Item 'SourceUrl' $lv.Url; Set-DWProperty $Item 'ActionTarget' $lv.Url; Set-DWProperty $Item 'ActionLabel' 'Open firmware entry'
    Set-DWProperty $Item 'MatchDetails' ('The LVFS entry "'+$lv.Name+'" lists this exact firmware resource ID. DeviceWatch does not claim an update from it; check the maker''s release notes.')
    return
   }
   Set-DWProperty $Item 'MatchDetails' ((([string](Get-DWProperty $Item 'MatchDetails'))+' Neither the Microsoft Update Catalog nor the LVFS firmware database lists this firmware resource ({'+$guid+'}), so its maker could not be confirmed.').Trim())
   return
  }
  $maker=if ($hit.Detail.Provider) { $hit.Detail.Provider } else { ([regex]::Match($hit.Row.Title,'^(.+?)\s+-\s+Firmware').Groups[1].Value) }
  if ($maker -and [string](Get-DWProperty $Item 'Name') -match '^(Device Firmware|Device firmware|Firmware)$') { Set-DWProperty $Item 'Name' ($maker+' firmware') }
  Set-DWProperty $Item 'Description' ((([string](Get-DWProperty $Item 'Description'))+' Identified from Microsoft Update Catalog: "'+$hit.Row.Title+'".').Trim())
  $url='https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$hit.Row.Id
  Set-DWProperty $Item 'SourceName' 'Microsoft Update Catalog'; Set-DWProperty $Item 'SourceUrl' $url; Set-DWProperty $Item 'ActionTarget' $url; Set-DWProperty $Item 'ActionLabel' 'Open catalog entry'
  Set-DWProperty $Item 'MatchDetails' ('The catalog package "'+$hit.Row.Title+'" (version '+$hit.Row.Version+') lists this exact firmware resource. Catalog package versions use a different numbering from the installed firmware revision, so DeviceWatch does not claim an update; check the maker''s release notes.')
 } catch {}
}
function Get-DWLvfsIdentity {
 param([string]$Guid,[AllowNull()][object]$Deadline,[int]$TimeoutSec=20)
 if ($Guid -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { return $null }
 $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { return $null }
 try { $html=Invoke-DWCatalogGet ('https://fwupd.org/lvfs/search?value='+$Guid) $t } catch { return $null }
 foreach ($m in @([regex]::Matches($html,'(?is)<a[^>]*href="/lvfs/devices/([A-Za-z0-9._-]{3,120})"[^>]*>\s*([^<]{2,160}?)\s*</a>') | Select-Object -First 3)) {
  $t=Get-DWRequestTimeout $Deadline $TimeoutSec; if ($t -le 0) { break }
  $page='https://fwupd.org/lvfs/devices/'+$m.Groups[1].Value
  try { $dev=Invoke-DWCatalogGet $page $t } catch { continue }
  if ($dev.IndexOf($Guid,[StringComparison]::OrdinalIgnoreCase) -ge 0) { return [pscustomobject]@{ Name=([Net.WebUtility]::HtmlDecode($m.Groups[2].Value)).Trim(); Url=$page } }
 }
 return $null
}
# ---------------------------------------------------------------------------------------------
# NVIDIA GPUs: NVIDIA's public driver service, for the exact product name Windows reports.
# Windows writes NVIDIA driver 582.99 as 32.0.15.8299 (last digit of the 3rd part + 4th part).
# ---------------------------------------------------------------------------------------------
function ConvertTo-DWNvidiaVersion {
 param([string]$WindowsVersion)
 $m=[regex]::Match([string]$WindowsVersion,'^\s*\d+\.\d+\.(\d+)\.(\d{1,4})\s*$')
 if (-not $m.Success) { return $null }
 $digits=([int]$m.Groups[1].Value % 10).ToString()+([int]$m.Groups[2].Value).ToString('0000')
 return ([int]$digits.Substring(0,3)).ToString()+'.'+$digits.Substring(3,2)
}
function Get-DWNvidiaProduct {
 param([string]$DeviceName,[int]$TimeoutSec=20)
 $want=(([string]$DeviceName -replace '(?i)^\s*NVIDIA\s+','') -replace '[^A-Za-z0-9]','').ToUpperInvariant()
 if (-not $want) { return @() }
 $xml=Invoke-DWCatalogGet 'https://www.nvidia.com/Download/API/lookupValueSearch.aspx?TypeID=3' $TimeoutSec
 $hits=New-Object 'System.Collections.Generic.List[object]'
 foreach ($m in [regex]::Matches($xml,'(?s)<LookupValue[^>]*ParentID="(\d+)"[^>]*>\s*<Name>([^<]+)</Name>\s*<Value>(\d+)</Value>')) {
  $name=[Net.WebUtility]::HtmlDecode($m.Groups[2].Value)
  if ((($name -replace '(?i)^\s*NVIDIA\s+','') -replace '[^A-Za-z0-9]','').ToUpperInvariant() -ceq $want) { $hits.Add([pscustomobject]@{ Psid=$m.Groups[1].Value; Pfid=$m.Groups[3].Value; Name=$name }) }
 }
 return @($hits.ToArray())
}
function Get-DWNvidiaLatest {
 param([string]$Psid,[string]$Pfid,[int]$Build,[int]$TimeoutSec=20)
 $os=if ($Build -ge 22000) { '135' } else { '57' }
 $json=Invoke-DWCatalogGet ('https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psid='+$Psid+'&pfid='+$Pfid+'&osID='+$os+'&languageCode=1033&beta=0&isWHQL=1&dltype=-1&dch=1&upCRD=0&qnf=0&sort1=0&numberOfResults=5') $TimeoutSec
 $data=$json | ConvertFrom-Json
 $best=$null
 foreach ($entry in @($data.IDS)) {
  $d=$entry.downloadInfo
  if ([string]$d.IsBeta -ne '0' -or [string]$d.IsWHQL -ne '1' -or [string]$d.Version -notmatch '^\d{3}\.\d{2}$') { continue }
  if ($null -eq $best -or [version]([string]$d.Version) -gt [version]([string]$best.Version)) { $best=$d }
 }
 if ($null -eq $best) { return $null }
 $dec={ param($s) [Uri]::UnescapeDataString([string]$s) }
 return [pscustomobject]@{ Version=[string]$best.Version; Display=(& $dec $best.DisplayVersion); Date=[string]$best.ReleaseDateTime; DetailsUrl=[string]$best.DetailsURL; DownloadUrl=[string]$best.DownloadURL; Size=[string]$best.DownloadURLFileSize; Name=(& $dec $best.Name); Os=$os }
}
function Update-DeviceWatchNvidiaDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[int]$TimeoutSec=20)
 $notices=New-Object 'System.Collections.Generic.List[string]'
 $gpus=@($Items | Where-Object { [string](Get-DWProperty $_ 'Kind') -eq 'driver' -and [string](Get-DWProperty $_ 'Provider') -match '(?i)^NVIDIA' -and @(@(Get-DWProperty $_ 'PrivateHardwareIds') | Where-Object { [string]$_ -match '^PCI\\VEN_10DE&' }).Count -gt 0 -and [string](Get-DWProperty $_ 'Category') -eq 'Graphics' })
 if ($gpus.Count -eq 0 -or (Test-DWProviderStop $ProgressState)) { return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking NVIDIA driver releases...' }
 $platform=Get-DWHostPlatform
 foreach ($gpu in $gpus) {
  if (Test-DWProviderStop $ProgressState) { break }
  $installedWin=[string](Get-DWProperty $gpu 'InstalledVersion'); $installed=ConvertTo-DWNvidiaVersion $installedWin
  try {
   if ($platform.Arch -ne 'AMD64') { continue }   # NVIDIA's service lists x64 Windows packages only
   $products=@(Get-DWNvidiaProduct ([string](Get-DWProperty $gpu 'Name')) $TimeoutSec)
   if ($products.Count -eq 0) { Set-DWProperty $gpu 'MatchDetails' ((([string](Get-DWProperty $gpu 'MatchDetails'))+' NVIDIA''s driver service has no product named exactly "'+(Get-DWProperty $gpu 'Name')+'".').Trim()); Set-DWProperty $gpu 'Evidence' 'Unavailable'; continue }
   $results=@($products | ForEach-Object { Get-DWNvidiaLatest $_.Psid $_.Pfid $platform.Build $TimeoutSec } | Where-Object { $null -ne $_ })
   $versions=@($results | ForEach-Object { $_.Version } | Select-Object -Unique)
   Set-DWProperty $gpu 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
   if ($versions.Count -ne 1) { Set-DWProperty $gpu 'MatchDetails' ((([string](Get-DWProperty $gpu 'MatchDetails'))+' NVIDIA''s driver service did not give one unambiguous release for this GPU.').Trim()); Set-DWProperty $gpu 'Evidence' 'Unavailable'; continue }
   $latest=$results[0]
   $osText=if ($latest.Os -eq '135') { 'Windows 11' } else { 'Windows 10 64-bit' }
   $nvSummary='NVIDIA lists '+$latest.Display+' ('+$latest.Date+', WHQL) for this GPU on '+$osText+'; installed '+$(if ($installed) { $installed } else { $installedWin })+'.'
   if ([string](Get-DWProperty $gpu 'WindowsUpdateTitle')) {
    # A Windows Update offer keeps its own status, version, source and action. NVIDIA's result is shown beside it.
    Set-DWProperty $gpu 'ManufacturerResult' $nvSummary
    if ($null -ne $installed -and [version]$installed -lt [version]$latest.Version -and $latest.DownloadUrl -match '^https://(?:us|international)\.download\.nvidia\.com/Windows/[A-Za-z0-9_./-]+\.exe$') { Set-DWProperty $gpu 'DownloadUrl' $latest.DownloadUrl; Set-DWProperty $gpu 'DownloadSigner' 'NVIDIA Corporation'; Set-DWProperty $gpu 'DownloadSize' $latest.Size }
    continue
   }
   Set-DWProperty $gpu 'ManufacturerResult' $nvSummary
   Set-DWProperty $gpu 'AvailableVersion' ($latest.Version+' ('+$latest.Display+')')
   Set-DWProperty $gpu 'SourceName' ('NVIDIA driver service: '+$latest.Name)
   if (Test-DeviceWatchActionTarget $latest.DetailsUrl) { Set-DWProperty $gpu 'SourceUrl' $latest.DetailsUrl; Set-DWProperty $gpu 'ActionTarget' $latest.DetailsUrl; Set-DWProperty $gpu 'ActionLabel' 'Open this driver on nvidia.com' }
   if ($null -eq $installed) {
    Set-DWProperty $gpu 'Status' 'Review'; Set-DWProperty $gpu 'StatusLabel' ('NVIDIA lists '+$latest.Version); Set-DWProperty $gpu 'Evidence' 'Unavailable'
    Set-DWProperty $gpu 'MatchDetails' ('NVIDIA lists '+$latest.Display+' ('+$latest.Date+') for this GPU on '+$osText+'; the installed version "'+$installedWin+'" could not be converted to NVIDIA numbering.')
   } elseif ([version]$installed -lt [version]$latest.Version) {
    Set-DWProperty $gpu 'Status' 'Available'
    Set-DWProperty $gpu 'StatusLabel' ('Newer NVIDIA driver: '+$latest.Version); Set-DWProperty $gpu 'Evidence' 'Confirmed'
    Set-DWProperty $gpu 'MatchDetails' ('NVIDIA lists '+$latest.Display+' ('+$latest.Date+', WHQL) for the '+(Get-DWProperty $gpu 'Name')+' on '+$osText+'. Installed: '+$installed+' (Windows shows '+$installedWin+').')
    if ($latest.DownloadUrl -match '^https://(?:us|international)\.download\.nvidia\.com/Windows/[A-Za-z0-9_./-]+\.exe$') { Set-DWProperty $gpu 'DownloadUrl' $latest.DownloadUrl; Set-DWProperty $gpu 'DownloadSigner' 'NVIDIA Corporation'; Set-DWProperty $gpu 'DownloadSize' $latest.Size }
   } else {
    Set-DWProperty $gpu 'Status' 'Current'; Set-DWProperty $gpu 'StatusLabel' ('Latest NVIDIA driver installed ('+$installed+')'); Set-DWProperty $gpu 'Evidence' 'Current'
    Set-DWProperty $gpu 'MatchDetails' ('Installed '+$installed+' (Windows shows '+$installedWin+') matches or is newer than the newest WHQL driver NVIDIA lists for this GPU on '+$osText+': '+$latest.Display+', '+$latest.Date+'.')
   }
  } catch { Set-DWProperty $gpu 'Evidence' 'Unavailable'; $notices.Add('NVIDIA''s driver service could not be read.') }
 }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray() | Select-Object -Unique) }
}
# ---------------------------------------------------------------------------------------------
# Evidence model: Confirmed / Possible / Current / Unchecked / Unavailable. Providers set it
# explicitly; anything they did not touch is derived conservatively from Status.
# ---------------------------------------------------------------------------------------------
function Set-DeviceWatchEvidence {
 param([AllowEmptyCollection()][object[]]$Items=@())
 foreach ($item in $Items) {
  $e=[string](Get-DWProperty $item 'Evidence')
  if ($e -in @('Confirmed','Possible','Current','Unavailable')) { continue }
  $status=[string](Get-DWProperty $item 'Status')
  $derived=switch ($status) { 'Available' { 'Confirmed' } 'Current' { 'Current' } default { 'Unchecked' } }
  Set-DWProperty $item 'Evidence' $derived
 }
 # Updates the rows in place and returns nothing (returning the array invites @() nesting at call sites).
}
# ---------------------------------------------------------------------------------------------
# Verified downloads: approved HTTPS manufacturer URLs only (every redirect checked), staged
# privately, verified (Authenticode signer or published SHA-256), then published to
# Downloads\DeviceWatch under a new name. Existing files are never touched.
# ---------------------------------------------------------------------------------------------
function Test-DeviceWatchDownloadUrl {
 param([AllowNull()][string]$Url)
 if ([string]::IsNullOrWhiteSpace($Url) -or $Url -match '[\x00-\x20\x7F\\]') { return $false }
 if ($Url -cmatch '^https://(?:us|international)\.download\.nvidia\.com/Windows/[A-Za-z0-9_./-]+\.exe$') { return $true }
 if ($Url -cmatch '^https://dlcdnets\.asus\.com/pub/ASUS/[A-Za-z0-9_./-]+\.(?:zip|ZIP)(?:\?[A-Za-z0-9_.=&%-]*)?$') { return $true }
 return $false
}
# Transport: no automatic redirects; tests replace $script:DWDownloadTransport inside the module.
$script:DWDownloadTransport=$null
function Invoke-DWDownloadRequest {
 param([string]$Url,[int]$HeaderTimeoutSec)
 if ($null -ne $script:DWDownloadTransport) { return (& $script:DWDownloadTransport $Url) }
 Add-Type -AssemblyName System.Net.Http
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 $handler=New-Object System.Net.Http.HttpClientHandler; $handler.AllowAutoRedirect=$false
 $client=New-Object System.Net.Http.HttpClient($handler); $client.Timeout=[System.Threading.Timeout]::InfiniteTimeSpan
 $client.DefaultRequestHeaders.UserAgent.ParseAdd('DeviceWatch')
 $cts=New-Object System.Threading.CancellationTokenSource; $cts.CancelAfter([TimeSpan]::FromSeconds($HeaderTimeoutSec))
 try { $resp=$client.GetAsync($Url,[System.Net.Http.HttpCompletionOption]::ResponseHeadersRead,$cts.Token).GetAwaiter().GetResult() }
 catch { $client.Dispose(); throw 'The download server did not respond in time.' }
 $loc=$null
 if ($null -ne $resp.Headers.Location) { $loc=if ($resp.Headers.Location.IsAbsoluteUri) { $resp.Headers.Location.AbsoluteUri } else { (New-Object Uri ([Uri]$Url),$resp.Headers.Location).AbsoluteUri } }
 $stream=$null; if ([int]$resp.StatusCode -eq 200) { $stream=$resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult() }
 $close={ try { if ($null -ne $stream) { $stream.Dispose() } } catch {}; try { $resp.Dispose() } catch {}; try { $client.Dispose() } catch {} }.GetNewClosure()
 return [pscustomobject]@{ Status=[int]$resp.StatusCode; Location=$loc; Length=$resp.Content.Headers.ContentLength; Stream=$stream; Close=$close }
}
function Test-DWSigner {
 param([string]$Path,[string]$Signer)
 $sig=Get-AuthenticodeSignature -LiteralPath $Path
 return ($sig.Status -eq 'Valid' -and $null -ne $sig.SignerCertificate -and $sig.SignerCertificate.Subject -match ('(^|,\s*)O="?'+[regex]::Escape($Signer)+'"?(,|$)'))
}
function Get-DWFreePath {
 param([string]$Folder,[string]$Name)
 $base=[IO.Path]::GetFileNameWithoutExtension($Name); $ext=[IO.Path]::GetExtension($Name)
 $candidate=Join-Path $Folder $Name; $n=1
 while ([IO.File]::Exists($candidate) -or [IO.Directory]::Exists($candidate)) { $candidate=Join-Path $Folder ($base+' ('+$n+')'+$ext); $n++; if ($n -gt 999) { throw 'Too many copies of this file already exist.' } }
 return $candidate
}
function Save-DeviceWatchDownload {
 [CmdletBinding()]
 param([Parameter(Mandatory=$true)][string]$Url,[string]$ExpectedSha256,[string]$ExpectedSigner,[hashtable]$ProgressState,[string]$Folder,[string]$StagingRoot,
  [long]$MaxBytes=0,[int]$HeaderTimeoutSec=30,[int]$StallTimeoutSec=60,[int]$OverallTimeoutSec=3600,[int]$MaxRedirects=5)
 if (-not (Test-DeviceWatchDownloadUrl $Url)) { throw 'This download address is not an approved manufacturer source.' }
 if (-not $ExpectedSha256 -and -not $ExpectedSigner) { throw 'No way to verify this file; it was not downloaded.' }
 $name=[IO.Path]::GetFileName(([uri]$Url).AbsolutePath)
 if ($name -notmatch '^[A-Za-z0-9_.-]{3,160}$') { throw 'Unexpected file name.' }
 if ($MaxBytes -le 0) { $MaxBytes=if ($name -match '\.exe$') { 3GB } else { 200MB } }
 if (-not $Folder) { $Folder=Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\DeviceWatch' }
 if (-not $StagingRoot) { $StagingRoot=Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\staging' }
 # Private, unique staging folder: nothing is visible in Downloads until it has been verified.
 $stage=Join-Path $StagingRoot ([guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($stage)
 $partial=Join-Path $stage $name
 $overall=[Diagnostics.Stopwatch]::StartNew(); $resp=$null; $current=$Url
 try {
  for ($hop=0; $true; $hop++) {
   $resp=Invoke-DWDownloadRequest $current $HeaderTimeoutSec
   if ($resp.Status -in @(301,302,303,307,308)) {
    $next=[string]$resp.Location; & $resp.Close; $resp=$null
    if ($hop -ge $MaxRedirects) { throw 'The download was redirected too many times.' }
    # Every hop must itself be an approved HTTPS manufacturer address.
    if (-not (Test-DeviceWatchDownloadUrl $next)) { throw 'The download was redirected to an unapproved address.' }
    $current=$next; continue
   }
   break
  }
  if ($resp.Status -ne 200 -or $null -eq $resp.Stream) { throw ('The server returned '+$resp.Status+'.') }
  $length=$resp.Length
  if ($null -ne $length -and [long]$length -gt $MaxBytes) { throw 'The file is larger than DeviceWatch allows for this source.' }
  $out=New-Object IO.FileStream($partial,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
  try {
   $buffer=New-Object byte[] 1048576; $done=0L
   while ($true) {
    if ($null -ne $ProgressState -and $ProgressState['CancelRequested']) { throw 'DeviceWatchCancelled' }
    if ($overall.Elapsed.TotalSeconds -gt $OverallTimeoutSec) { throw 'The download took too long and was stopped.' }
    $task=$resp.Stream.ReadAsync($buffer,0,$buffer.Length)
    if (-not $task.Wait([TimeSpan]::FromSeconds($StallTimeoutSec))) { throw 'The download stalled and was stopped.' }
    $n=$task.Result; if ($n -le 0) { break }
    $done+=$n; if ($done -gt $MaxBytes) { throw 'The file is larger than DeviceWatch allows for this source.' }
    $out.Write($buffer,0,$n)
    if ($null -ne $ProgressState) { $ProgressState['Percent']=$(if ($length) { [int](100*$done/$length) } else { 50 }); $ProgressState['Phase']=('Downloading '+$name+' - '+[Math]::Round($done/1MB)+' MB'+$(if ($length) { ' of '+[Math]::Round($length/1MB)+' MB' } else { '' })) }
   }
  } finally { $out.Dispose() }
  if ($null -ne $length -and $done -ne [long]$length) { throw 'The download was incomplete.' }
  if ($done -le 0) { throw 'The download was empty.' }
  if ($null -ne $ProgressState) { $ProgressState['Phase']='Verifying '+$name+'...' }
  # Verify in staging, before anything is published.
  if ($ExpectedSha256) { if ((Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ExpectedSha256.ToLowerInvariant()) { throw 'The file does not match the checksum the manufacturer publishes.' } }
  if ($ExpectedSigner) { if (-not (Test-DWSigner $partial $ExpectedSigner)) { throw ('The file is not validly signed by '+$ExpectedSigner+'.') } }
  # Publish under a free name: an existing file is never overwritten or deleted.
  [void][IO.Directory]::CreateDirectory($Folder)
  $target=Get-DWFreePath $Folder $name
  [IO.File]::Move($partial,$target)
  # Keep Windows' "downloaded from the internet" marking so SmartScreen and Office treat it as such.
  try { Set-Content -LiteralPath $target -Stream 'Zone.Identifier' -Value ("[ZoneTransfer]`r`nZoneId=3`r`nHostUrl="+$current) -ErrorAction Stop } catch {}
  return [pscustomobject]@{ Path=$target; Verified=$(if ($ExpectedSigner) { 'Signed by '+$ExpectedSigner } else { 'SHA-256 matches the manufacturer''s checksum' }); Signer=$ExpectedSigner }
 } finally {
  if ($null -ne $resp) { & $resp.Close }
  try { [IO.Directory]::Delete($stage,$true) } catch {}
 }
}
# ---------------------------------------------------------------------------------------------
# Install: starts a verified manufacturer installer (its own interface; it asks for admin itself).
# The signature is checked again at the moment of starting. Nothing runs silently.
# ---------------------------------------------------------------------------------------------
function Start-DeviceWatchInstaller {
 [CmdletBinding()]
 param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$ExpectedSigner)
 if (-not [IO.File]::Exists($Path)) { throw 'The downloaded file is no longer there. Download it again.' }
 if ([IO.Path]::GetExtension($Path) -ne '.exe') { throw 'Only signed installer programs can be started from DeviceWatch.' }
 if (-not (Test-DWSigner $Path $ExpectedSigner)) { throw ('The file is no longer validly signed by '+$ExpectedSigner+'; it was not started.') }
 Start-Process -FilePath $Path -ErrorAction Stop
 return 'Started'
}
# ---------------------------------------------------------------------------------------------
# Uninstall: uses the package's own Windows uninstaller (as Settings > Apps does), after the user
# confirms. Offered only when exactly one installed package matches the row.
# ---------------------------------------------------------------------------------------------
$script:DWUninstallEntries=$null   # tests inject entries here
$script:DWUninstallCache=$null
function Get-DWUninstallEntries {
 param([switch]$Fresh)
 if ($null -ne $script:DWUninstallEntries) { return @($script:DWUninstallEntries) }
 if (-not $Fresh -and $null -ne $script:DWUninstallCache -and ([datetime]::UtcNow - $script:DWUninstallCache.At).TotalSeconds -lt 60) { return @($script:DWUninstallCache.Entries) }
 $out=New-Object 'System.Collections.Generic.List[object]'
 foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')) {
  foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
   try { $p=Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop } catch { continue }
   $dn=[string](Get-DWProperty $p 'DisplayName'); $us=[string](Get-DWProperty $p 'UninstallString')
   if (-not $dn -or -not $us -or [string](Get-DWProperty $p 'SystemComponent') -eq '1') { continue }
   $out.Add([pscustomobject]@{ Key=[string]$k.PSPath; Name=$dn.Trim(); Version=[string](Get-DWProperty $p 'DisplayVersion'); Publisher=[string](Get-DWProperty $p 'Publisher'); UninstallString=$us })
  }
 }
 $script:DWUninstallCache=[pscustomobject]@{ At=[datetime]::UtcNow; Entries=@($out.ToArray()) }
 return @($out.ToArray())
}
# Known maker packages for hardware rows; utilities match their own name.
$script:DWUninstallRules=@(
 @{ Provider='(?i)^NVIDIA'; Category='^Graphics$'; Name='^NVIDIA Graphics Driver\b' },
 @{ Provider='(?i)^RME'; Category=''; Name='^RME (MADIface|Fireface|USB) .*Driver' },
 @{ Provider=''; Category=''; NameFrom='(?i)stream deck'; Name='^Elgato Stream Deck$' },
 @{ Provider=''; Category=''; NameFrom='(?i)\bjabra\b'; Name='^Jabra Direct$' },
 @{ Provider=''; Category=''; NameFrom='(?i)presonus|faderport|fender'; Name='^(Fender|PreSonus) Universal Control\b' }
)
function Find-DeviceWatchUninstallEntry {
 [CmdletBinding()]
 param($Item)
 $entries=@(Get-DWUninstallEntries); $kind=[string](Get-DWProperty $Item 'Kind'); $name=[string](Get-DWProperty $Item 'Name')
 $hits=@()
 if ($kind -eq 'utility') { $hits=@($entries | Where-Object { $_.Name -like ($name+'*') }) }
 else {
  foreach ($rule in $script:DWUninstallRules) {
   if ([string](Get-DWProperty $Item 'Provider') -notmatch $rule.Provider -or [string](Get-DWProperty $Item 'Category') -notmatch $rule.Category) { continue }
   if ($rule.ContainsKey('NameFrom') -and $name -notmatch $rule.NameFrom) { continue }
   $hits+=@($entries | Where-Object { $_.Name -match $rule.Name })
  }
 }
 $hits=@($hits | Sort-Object Key -Unique)
 if ($hits.Count -eq 1) { return $hits[0] }
 return $null   # none, or ambiguous: no button rather than a guess
}
function Start-DeviceWatchUninstall {
 [CmdletBinding()]
 param([Parameter(Mandatory=$true)][string]$Key)
 # Re-read the entry at the moment of use; never trust a stored command line.
 $entry=@(Get-DWUninstallEntries -Fresh | Where-Object { $_.Key -eq $Key })
 if ($entry.Count -ne 1) { throw 'That program is no longer installed.' }
 $cmd=([string]$entry[0].UninstallString).Trim()
 $m=[regex]::Match($cmd,'^(?:"(?<exe>[^"]+)"|(?<exe>\S+?\.exe))(?<args>.*)$','IgnoreCase')
 if (-not $m.Success) { throw 'The uninstall command could not be read safely.' }
 $exe=[Environment]::ExpandEnvironmentVariables($m.Groups['exe'].Value)
 if (-not [IO.Path]::IsPathRooted($exe)) { $exe=Join-Path ([Environment]::SystemDirectory) $exe }
 if (-not [IO.File]::Exists($exe)) { throw 'The uninstaller program is missing.' }
 $arguments=$m.Groups['args'].Value.Trim()
 if ($arguments) { Start-Process -FilePath $exe -ArgumentList $arguments -ErrorAction Stop } else { Start-Process -FilePath $exe -ErrorAction Stop }
 return [pscustomobject]@{ Name=$entry[0].Name; Program=$exe }
}
# ---------------------------------------------------------------------------------------------
# RME: rme-audio.de/downloads.html lists each Windows driver with version, date and supported
# products. Windows reports RME's own numbering (package 1.0.37 installs as 1.0.37.0; 0.9845 as
# 0.9.845.0). MADIface-series USB IDs come from RME's own driver INF.
# ---------------------------------------------------------------------------------------------
$script:RmeDownloadsUrl='https://www.rme-audio.de/downloads.html'
$script:RmeMadifacePids=@('3FCA','3FCB','3FCC','3FDA','3FC1','3FC2','3FF0','3FC3','3FF1','3FF2')
function Get-DWRmeDrivers {
 param([string]$Html)
 $out=New-Object 'System.Collections.Generic.List[object]'
 foreach ($m in [regex]::Matches($Html,'(?s)<li[^>]*data-os="windows"[^>]*data-driver="driver"[^>]*>(.*?)</li>')) {
  $b=$m.Groups[1].Value
  $title=([regex]::Match($b,'(?s)sub-row-title">\s*<div>(.*?)</div>').Groups[1].Value -replace '<[^>]+>','' -replace '\s+',' ').Trim()
  $date=[regex]::Match($b,'(?s)sub-row-title">.*?</div>\s*<div>\s*(\d{4}-\d{2}-\d{2})\s*</div>').Groups[1].Value
  $file=[regex]::Match($b,'href="(https://(?:www\.)?rme-audio\.de/downloads/(driver_[a-z]+_win_(\d+))\.zip)"')
  $ver=[regex]::Match($b,'version\s*<strong>\s*([0-9]+(?:\.[0-9]+){1,3})\s*</strong>').Groups[1].Value
  $products=@(([regex]::Match($b,'(?s)<b>Supported products</b>\s*<br\s*/?>(.*?)</div>').Groups[1].Value -replace '<[^>]+>','' -replace '\s+',' ').Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if (-not $file.Success -or -not $ver -or -not $date) { continue }
  # The version in the text must agree with the number in the file name (1.0.37 <-> 1037, 0.9845 <-> 09845).
  if (($ver -replace '\.','') -ne $file.Groups[3].Value) { continue }
  $family=if ($file.Groups[2].Value -like 'driver_madiface_*') { 'madiface' } else { $file.Groups[2].Value -replace '^driver_|_win_\d+$','' }
  $out.Add([pscustomobject]@{ Title=$title; Date=$date; Version=$ver; Family=$family; Products=$products; FileUrl=$file.Groups[1].Value })
 }
 return @($out.ToArray())
}
function ConvertTo-DWRmeVersion {
 param([string]$Text)
 $t=([string]$Text).Trim()
 if ($t -match '^0\.9\d{3}$') { $t='0.9.'+$t.Substring(3) }         # 0.9845 -> 0.9.845
 if ($t -match '^\d+\.\d+$') { $v2=[version]$t; return [version]::new($v2.Major,$v2.Minor,0) }   # Fireface USB series: 1.283
 if ($t -notmatch '^\d+\.\d+\.\d+(\.\d+)?$') { return $null }
 $v=[version]$t; return [version]::new($v.Major,$v.Minor,$v.Build)
}
function Update-DeviceWatchRmeDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[int]$TimeoutSec=30,[string]$PackageVersion='')
 $notices=New-Object 'System.Collections.Generic.List[string]'
 $rows=@($Items | Where-Object { [string](Get-DWProperty $_ 'Kind') -eq 'driver' -and ([string](Get-DWProperty $_ 'Provider') -match '(?i)^RME' -or @(@(Get-DWProperty $_ 'PrivateHardwareIds') | Where-Object { [string]$_ -match '^USB\\VID_2A39&' }).Count -gt 0) })
 if ($rows.Count -eq 0 -or (Test-DWProviderStop $ProgressState)) { return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking RME driver releases...' }
 try { $drivers=@(Get-DWRmeDrivers (Invoke-DWCatalogGet $script:RmeDownloadsUrl $TimeoutSec)) }
 catch { foreach ($r in $rows) { Set-DWProperty $r 'Evidence' 'Unavailable' }; $notices.Add('The RME downloads page could not be read.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 if ($drivers.Count -eq 0) { foreach ($r in $rows) { Set-DWProperty $r 'Evidence' 'Unavailable' }; $notices.Add('The RME downloads page format was not recognised.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 foreach ($row in $rows) {
  $ids=@(Get-DWProperty $row 'PrivateHardwareIds')
  $usbPid=@($ids | ForEach-Object { [regex]::Match([string]$_,'^USB\\VID_2A39&PID_([0-9A-F]{4})').Groups[1].Value } | Where-Object { $_ } | Select-Object -First 1)
  $name=(([string](Get-DWProperty $row 'Name')) -replace '(?i)^RME\s+','' -replace '(?i)\s+USB\s*[23](\.\d)?$','').Trim()
  $family=$null; $why=''
  if ($usbPid.Count -and $script:RmeMadifacePids -contains $usbPid[0].ToUpperInvariant()) { $family='madiface'; $why='USB ID in RME''s MADIface driver' }
  else {
   $hits=@($drivers | Where-Object { @($_.Products | Where-Object { $_ -ieq $name -or $_ -ieq ('Fireface '+$name) }).Count -gt 0 } | ForEach-Object { $_.Family } | Select-Object -Unique)
   if ($hits.Count -eq 1) { $family=$hits[0]; $why='named in RME''s supported products' }
  }
  if (-not $family) { Set-DWProperty $row 'Evidence' 'Unavailable'; Set-DWProperty $row 'MatchDetails' ((([string](Get-DWProperty $row 'MatchDetails'))+' RME''s downloads page does not identify one Windows driver for this device.').Trim()); continue }
  $latest=@($drivers | Where-Object { $_.Family -eq $family } | Sort-Object @{Expression={ ConvertTo-DWRmeVersion $_.Version }} -Descending)[0]
  $latestV=ConvertTo-DWRmeVersion $latest.Version
  $installedText=[string](Get-DWProperty $row 'InstalledVersion')
  $installedV=if ($installedText -match '^(0|1)\.0\.0\.0$') { $null } else { ConvertTo-DWRmeVersion $installedText }
  # Real PC: the INF carries the placeholder 1.0.0.0. The installed RME driver package (one registered version)
  # is RME's own version for the same driver, so it is compared instead.
  if ($null -eq $installedV -and $PackageVersion) { $pv=ConvertTo-DWRmeVersion $PackageVersion; if ($null -ne $pv) { $installedV=$pv; $installedText=$PackageVersion+' (installed RME driver package)' } }
  Set-DWProperty $row 'ManufacturerCheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  Set-DWProperty $row 'AvailableVersion' ($latest.Version+' ('+$latest.Date+')')
  Set-DWProperty $row 'SourceName' ('RME downloads: '+$latest.Title); Set-DWProperty $row 'SourceUrl' $script:RmeDownloadsUrl
  Set-DWProperty $row 'ActionTarget' $script:RmeDownloadsUrl; Set-DWProperty $row 'ActionLabel' 'Open RME downloads'
  $hasOffer=[bool][string](Get-DWProperty $row 'WindowsUpdateTitle')
  if ($null -eq $installedV -or $null -eq $latestV) {
   if (-not $hasOffer) { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' ('RME latest: '+$latest.Version+' ('+$latest.Date+') - check your version'); Set-DWProperty $row 'Evidence' 'Unavailable' }
   Set-DWProperty $row 'MatchDetails' ('RME''s newest Windows driver for this device ('+$why+') is '+$latest.Version+', released '+$latest.Date+'. Windows reports "'+$installedText+'" for this component, which is not RME''s driver version; open RME Settings (About) to compare.')
  } elseif ($installedV -lt $latestV) {
   if (-not $hasOffer) { Set-DWProperty $row 'Status' 'Available' }
   Set-DWProperty $row 'StatusLabel' ('Newer RME driver: '+$latest.Version+' ('+$latest.Date+')'); Set-DWProperty $row 'Evidence' 'Confirmed'
   Set-DWProperty $row 'MatchDetails' ('RME lists driver '+$latest.Version+' ('+$latest.Date+') for this device ('+$why+'); installed '+$installedV.ToString()+'. RME may also offer a firmware update with its Flash Update Tool on the same page.')
  } else {
   if (-not $hasOffer) { Set-DWProperty $row 'Status' 'Current'; Set-DWProperty $row 'StatusLabel' ('Latest RME driver installed ('+$installedV.ToString()+')'); Set-DWProperty $row 'Evidence' 'Current' }
   Set-DWProperty $row 'MatchDetails' ('Installed '+$installedV.ToString()+' matches RME''s newest Windows driver for this device ('+$latest.Version+', '+$latest.Date+').')
  }
 }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) }
}
Export-ModuleMember -Function Get-DeviceWatchUtilities,Get-DeviceWatchPortableUtility,Update-DeviceWatchUtilities,Add-DeviceWatchSupportLinks,Test-DeviceWatchActionTarget,Compare-DeviceWatchVersion,Find-DeviceWatchCatalogDriver,Update-DeviceWatchCatalogDrivers,Update-DeviceWatchSamsungFirmware,Update-DeviceWatchAsusBios,Update-DeviceWatchNvidiaDrivers,Set-DeviceWatchEvidence,Clear-DeviceWatchOnlineCache,Set-DeviceWatchOnlineRefresh,Test-DeviceWatchDownloadUrl,Save-DeviceWatchDownload,Start-DeviceWatchInstaller,Find-DeviceWatchUninstallEntry,Start-DeviceWatchUninstall,Update-DeviceWatchRmeDrivers
function Set-DeviceWatchPlatformOverride {
 # CLAUDE (G25): $null clears. Returns the previous value so callers can restore it.
 param([int]$Build=0,[string]$Architecture='',[switch]$Clear)
 $prev=[AppDomain]::CurrentDomain.GetData('DeviceWatch.PlatformOverride')
 if ($Clear) { [AppDomain]::CurrentDomain.SetData('DeviceWatch.PlatformOverride',$null) }
 else { [AppDomain]::CurrentDomain.SetData('DeviceWatch.PlatformOverride',[pscustomobject]@{ Build=$Build; Arch=$Architecture.ToUpperInvariant() }) }
 return $prev
}
function Restore-DeviceWatchPlatformOverride { param($Previous) [AppDomain]::CurrentDomain.SetData('DeviceWatch.PlatformOverride',$Previous) }
Export-ModuleMember -Function Set-DeviceWatchPlatformOverride,Restore-DeviceWatchPlatformOverride,Get-DWHostPlatform
