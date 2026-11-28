Set-StrictMode -Version 2.0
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
  Set-DWProperty $item 'CheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  try {
   $repo=$profile.Repo
   if (-not $cache.ContainsKey($repo)) {
    $endpoint='https://api.github.com/repos/'+$repo+'/releases/latest'
    $headers=@{ Accept='application/vnd.github+json'; 'User-Agent'='DeviceWatch'; 'X-GitHub-Api-Version'='2022-11-28' }
    [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $requestTimeout=$TimeoutSeconds
    if ($null -ne $ProgressState -and $ProgressState.ContainsKey('DeadlineUtc')) { $requestTimeout=[int][Math]::Max(1,[Math]::Min($requestTimeout,[Math]::Ceiling(([datetime]$ProgressState.DeadlineUtc-[datetime]::UtcNow).TotalSeconds))) }
    $cache[$repo]=Invoke-RestMethod -Uri $endpoint -Method Get -Headers $headers -TimeoutSec $requestTimeout -ErrorAction Stop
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
function Invoke-DWCatalogGet {
 param([string]$Url,[int]$TimeoutSec,[hashtable]$Form)
 if ($null -ne $script:DWCatalogFetcher) { return [string](& $script:DWCatalogFetcher $Url $Form) }
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 if ($null -ne $Form) { return [string](Invoke-WebRequest -Uri $Url -Method Post -Body $Form -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing -TimeoutSec $TimeoutSec -Headers @{ 'User-Agent'='DeviceWatch' } -ErrorAction Stop).Content }
 return [string](Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec $TimeoutSec -Headers @{ 'User-Agent'='DeviceWatch' } -ErrorAction Stop).Content
}
# Host platform for driver applicability. Tests set $script:DWHostPlatform inside the module.
$script:DWHostPlatform = $null
function Get-DWHostPlatform {
 if ($null -ne $script:DWHostPlatform) { return $script:DWHostPlatform }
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
 $form=@{}
 foreach ($name in @('__VIEWSTATE','__VIEWSTATEGENERATOR','__EVENTVALIDATION')) {
  $f=[regex]::Match($Html,'<input[^>]*name="'+$name+'"[^>]*value="([^"]*)"'); if ($f.Success) { $form[$name]=[Net.WebUtility]::HtmlDecode($f.Groups[1].Value) }
 }
 if ($m.Success) { return [pscustomobject]@{ Total=[int]$m.Groups[1].Value; Page=[int]$m.Groups[2].Value; Pages=[int]$m.Groups[3].Value; Raw=$raw; Form=$form } }
 # No paging text: a short page is the whole result; a full page (25 rows) is not known to be complete.
 return [pscustomobject]@{ Total=$raw; Page=1; Pages=$(if ($raw -ge 25) { 0 } else { 1 }); Raw=$raw; Form=$form }
}
function Get-DWCatalogSearch {
 param([string]$Key,[int]$TimeoutSec,[int]$MaxPages=15,[hashtable]$ProgressState)
 $url='https://www.catalog.update.microsoft.com/Search.aspx?q='+[Uri]::EscapeDataString($Key)
 $html=Invoke-DWCatalogGet $url $TimeoutSec
 $rows=New-Object 'System.Collections.Generic.List[object]'; $pageRows=Get-DWCatalogRows $html; foreach ($r in $pageRows) { $rows.Add($r) }   # Get-DWCatalogRows returns one array object; @() would nest it
 $paging=Get-DWCatalogPaging $html; $read=1; $total=$paging.Total; $pages=$paging.Pages
 while ($pages -gt $read -and $read -lt $MaxPages -and -not (Test-DWProviderStop $ProgressState)) {
  if (-not $paging.Form.ContainsKey('__VIEWSTATE')) { break }
  $form=@{ '__EVENTTARGET'='ctl00$catalogBody$nextPageLinkText'; '__EVENTARGUMENT'='' }; foreach ($k in $paging.Form.Keys) { $form[$k]=$paging.Form[$k] }
  try { $html=Invoke-DWCatalogGet $url $TimeoutSec $form } catch { break }   # later page failed: result is incomplete, not an error
  $paging=Get-DWCatalogPaging $html
  if ($paging.Page -ne ($read+1)) { break }   # unexpected page: stop rather than double count
  $pageRows=Get-DWCatalogRows $html; foreach ($r in $pageRows) { $rows.Add($r) }
  $read++
 }
 return [pscustomobject]@{ Rows=@($rows.ToArray()); Complete=($pages -ge 1 -and $read -ge $pages); Total=$total; PagesRead=$read; Pages=$pages }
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
 return [pscustomobject]@{ HardwareIds=$ids; Models=$models; Architecture=$arch; Products=$products }
}
function Find-DeviceWatchCatalogDriver {
 [CmdletBinding()]
 param([AllowEmptyCollection()][string[]]$HardwareIds=@(),[AllowEmptyCollection()][string[]]$CompatibleIds=@(),[AllowNull()][string]$InstalledVersion,[int]$TimeoutSec=20,[int]$MaxDetails=6,[int]$MaxPages=15,[hashtable]$ProgressState,[hashtable]$Cache)
 if ($null -eq $Cache) { $Cache=@{} }
 $key=Get-DWCatalogKey $HardwareIds
 if (-not $key) { return [pscustomobject]@{ Status='NoKey'; Key=$null } }
 try {
  $searchKey='search|'+$key
  if (-not $Cache.ContainsKey($searchKey)) { $Cache[$searchKey]=Get-DWCatalogSearch $key $TimeoutSec $MaxPages $ProgressState }
  $search=$Cache[$searchKey]; $rows=@($search.Rows); $complete=[bool]$search.Complete
  $platform=Get-DWHostPlatform
  if ($rows.Count -eq 0) { if ($complete) { return [pscustomobject]@{ Status='NotFound'; Key=$key } } else { return [pscustomobject]@{ Status='Unverified'; Key=$key; Complete=$false; Total=$search.Total; Checked=0 } } }
  $exact=@($HardwareIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
  $compat=@($CompatibleIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
  $seen=@{}; $checked=0; $compatHit=$null; $notApplicable=0
  foreach ($row in @($rows | Sort-Object -Property @{Expression={$_.Version};Descending=$true},@{Expression={$_.Id};Descending=$false})) {
   if ($seen.ContainsKey($row.Id)) { continue }; $seen[$row.Id]=$true
   if ($checked -ge $MaxDetails) { break }
   if (Test-DWProviderStop $ProgressState) { return [pscustomobject]@{ Status='Stopped'; Key=$key } }
   $checked++
   $detailKey='detail|'+$row.Id
   if (-not $Cache.ContainsKey($detailKey)) { $Cache[$detailKey]=Get-DWCatalogDetail (Invoke-DWCatalogGet ('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$row.Id) $TimeoutSec) }
   $detail=$Cache[$detailKey]
   $hit=@($exact | Where-Object { $detail.HardwareIds.Contains($_) }).Count -gt 0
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
   return [pscustomobject]@{ Status=$status; Key=$key; Version=$row.Version.ToString(); Date=$row.Date; Title=$row.Title; UpdateId=$row.Id
    Url=('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid='+$row.Id); Models=@($detail.Models); Checked=$checked
    Complete=$complete; Total=$search.Total; ArchConfirmed=($archOk -eq $true); OsConfirmed=($osOk -eq $true); Architecture=$detail.Architecture; Products=$detail.Products; NotApplicable=$notApplicable }
  }
  if ($null -ne $compatHit) { return [pscustomobject]@{ Status='CompatibleOnly'; Key=$key; Version=$compatHit.Version.ToString(); Title=$compatHit.Title; Checked=$checked; Complete=$complete } }
  if ($notApplicable -gt 0 -and $complete -and $checked -lt $MaxDetails) { return [pscustomobject]@{ Status='NotFound'; Key=$key; Checked=$checked; NotApplicable=$notApplicable } }
  return [pscustomobject]@{ Status='Unverified'; Key=$key; Checked=$checked; Complete=$complete; NotApplicable=$notApplicable }
 } catch { return [pscustomobject]@{ Status='Error'; Key=$key } }
}
function Update-DeviceWatchCatalogDrivers {
 [CmdletBinding()]
 param([AllowEmptyCollection()][object[]]$Items=@(),[hashtable]$ProgressState,[int]$BudgetSeconds=120,[int]$TimeoutSec=20)
 $notices=New-Object 'System.Collections.Generic.List[string]'; $cache=@{}
 $stats=@{ Checked=0; Newer=0; Current=0; NotFound=0; Unverified=0; Errors=0; Skipped=0 }
 $budget=[Diagnostics.Stopwatch]::StartNew()
 foreach ($item in $Items) {
  if ((Get-DWProperty $item 'Kind') -ne 'driver') { continue }
  $provider=[string](Get-DWProperty $item 'Provider')
  if ($provider -match '^(Microsoft|Microsoft Corporation|Microsoft Windows)$') { continue }
  if ((Test-DWProviderStop $ProgressState) -or $budget.Elapsed.TotalSeconds -ge $BudgetSeconds) { $stats.Skipped++; continue }
  if ($null -ne $ProgressState) { $ProgressState['Phase']='Checking Microsoft Update Catalog for newer drivers...' }
  $r=Find-DeviceWatchCatalogDriver -HardwareIds @(Get-DWProperty $item 'PrivateHardwareIds') -CompatibleIds @(Get-DWProperty $item 'PrivateCompatibleIds') -InstalledVersion ([string](Get-DWProperty $item 'InstalledVersion')) -TimeoutSec $TimeoutSec -ProgressState $ProgressState -Cache $cache
  if ($r.Status -eq 'NoKey') { continue }
  $stats.Checked++
  $hasOffer=([string](Get-DWProperty $item 'Status') -eq 'Available')
  $details=[string](Get-DWProperty $item 'MatchDetails')
  switch ($r.Status) {
   'Newer' {
    $stats.Newer++
    Set-DWProperty $item 'AvailableVersion' $r.Version
    $checks=@('exact hardware ID: yes'; ('architecture: '+$(if ($r.ArchConfirmed) {'yes ('+$r.Architecture+')'} else {'not stated'})); ('Windows version: '+$(if ($r.OsConfirmed) {'yes'} else {'not confirmed'})); ('all catalog results read: '+$(if ($r.Complete) {'yes'} else {'no (of '+$r.Total+'); a later version may exist'})))
    if (-not $hasOffer) {
     # Windows Update chooses drivers by ranking, PC-specific targeting and signatures as well as hardware ID,
     # so a catalog package it has not offered is a possible update, never a verified one.
     Set-DWProperty $item 'Status' 'Review'; Set-DWProperty $item 'StatusLabel' ('Possible update: '+$r.Version+' in Microsoft catalog')
     Set-DWProperty $item 'SourceName' 'Microsoft Update Catalog'; Set-DWProperty $item 'SourceUrl' $r.Url; Set-DWProperty $item 'ActionTarget' $r.Url; Set-DWProperty $item 'ActionLabel' 'Open catalog entry'
    }
    Set-DWProperty $item 'MatchDetails' (('Microsoft Update Catalog lists '+$r.Title+' (version '+$r.Version+', '+$r.Date+'). Checks: '+($checks -join '; ')+'. Windows Update has not offered it to this PC; the PC or device maker may target a different package, so confirm it is right for your system before installing. '+$details).Trim())
   }
   'Incomplete' { $stats.Unverified++; Set-DWProperty $item 'AvailableVersion' 'Not verified'; if (-not $hasOffer) { Set-DWProperty $item 'StatusLabel' 'Catalog check incomplete' }
    Set-DWProperty $item 'MatchDetails' (($details+' The Microsoft Update Catalog has '+$r.Total+' results for this device family; DeviceWatch could not read them all, so it cannot say whether a newer driver than '+$r.Version+' exists.').Trim()) }
   'Current' { $stats.Current++; Set-DWProperty $item 'AvailableVersion' $r.Version; if (-not $hasOffer) { Set-DWProperty $item 'Status' 'Current'; Set-DWProperty $item 'StatusLabel' 'Matches newest catalog driver' }
    Set-DWProperty $item 'MatchDetails' (('The installed version matches the newest Microsoft Update Catalog driver for this exact hardware ID ('+$r.Version+'). The manufacturer may publish other releases. '+$details).Trim()) }
   'InstalledNewer' { $stats.Current++; Set-DWProperty $item 'AvailableVersion' $r.Version; if (-not $hasOffer) { Set-DWProperty $item 'Status' 'Current'; Set-DWProperty $item 'StatusLabel' 'Newer than catalog driver' }
    Set-DWProperty $item 'MatchDetails' (('The installed version is newer than the newest Microsoft Update Catalog driver for this exact hardware ID ('+$r.Version+'), probably from the manufacturer. '+$details).Trim()) }
   'NotFound' { $stats.NotFound++; Set-DWProperty $item 'MatchDetails' (($details+' No driver for this device, Windows version and architecture was found in the Microsoft Update Catalog.').Trim()) }
   'CompatibleOnly' { $stats.Unverified++; Set-DWProperty $item 'MatchDetails' (($details+' The Microsoft Update Catalog has a generic driver ('+$r.Version+') that matches only a compatible ID; not treated as an update for this exact device.').Trim()) }
   'Error' { $stats.Errors++ }
   default { $stats.Unverified++ }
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
 catch { $notices.Add('The Samsung SSD firmware list could not be read.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 if ($list.Count -eq 0) { $notices.Add('The Samsung SSD firmware list format was not recognised; firmware was not compared.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 foreach ($row in $rows) {
  $series=ConvertTo-DWSamsungSeries ([string](Get-DWProperty $row 'Name'))
  if (-not $list.ContainsKey($series)) { Set-DWProperty $row 'MatchDetails' ('Samsung does not list a firmware download for "'+$series+'" (OEM or unlisted model). Check the PC maker for OEM drives.'); continue }
  $latest=$list[$series]; $installed=[string](Get-DWProperty $row 'InstalledVersion')
  Set-DWProperty $row 'AvailableVersion' $latest; Set-DWProperty $row 'SourceName' 'Samsung SSD firmware list'
  Set-DWProperty $row 'SourceUrl' $script:SamsungToolsUrl; Set-DWProperty $row 'ActionTarget' $script:SamsungToolsUrl; Set-DWProperty $row 'ActionLabel' 'Open Samsung firmware page'
  Set-DWProperty $row 'CheckedAt' ([DateTimeOffset]::Now.ToString('o'))
  switch (Compare-DWSamsungFirmware $installed $latest) {
   'Current' { Set-DWProperty $row 'Status' 'Current'; Set-DWProperty $row 'StatusLabel' 'Latest Samsung firmware installed'
    Set-DWProperty $row 'MatchDetails' ('Installed firmware '+$installed+' matches the latest firmware Samsung lists for the '+$series+' ('+$latest+').') }
   'Newer' { Set-DWProperty $row 'Status' 'Available'; Set-DWProperty $row 'StatusLabel' ('Newer Samsung firmware: '+$latest)
    Set-DWProperty $row 'MatchDetails' ('Samsung lists firmware '+$latest+' for the '+$series+'; this drive reports '+$installed+'. Update with Samsung Magician; back up first.') }
   'ProbablyCurrent' { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Probably current (version shortened by Windows)'
    Set-DWProperty $row 'MatchDetails' ('Samsung lists '+$latest+'. Windows reports only "'+$installed+'", which matches its start; confirm the full version in Samsung Magician.') }
   'InstalledNewer' { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Newer than Samsung''s listed firmware'
    Set-DWProperty $row 'MatchDetails' ('This drive reports '+$installed+', newer than the '+$latest+' Samsung lists for the '+$series+'. Samsung Magician shows the authoritative status.') }
   default { Set-DWProperty $row 'Status' 'Review'; Set-DWProperty $row 'StatusLabel' 'Compare with Samsung Magician'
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
   $rel=Get-DWProperty $f 'IsRelease'; if ($null -ne $rel -and [string]$rel -ne '1') { continue }
   if ([regex]::IsMatch(([string](Get-DWProperty $f 'Title'))+' '+([string](Get-DWProperty $f 'Description')),'(?i)\bbeta\b')) { continue }
   $dl=Get-DWProperty $f 'DownloadUrl'; $dlText=if ($null -eq $dl) { '' } elseif ($dl -is [string]) { $dl } else { [string](Get-DWProperty $dl 'Global') }
   $ident=([string](Get-DWProperty $f 'Id'))+' '+([string](Get-DWProperty $f 'Title'))+' '+$dlText
   $out.Add([pscustomobject]@{ Ident=($ident -replace '[^A-Za-z0-9]','').ToUpperInvariant(); Version=[int]$v.Trim(); Date=[string](Get-DWProperty $f 'ReleaseDate'); Notes=(Get-DWText ([string](Get-DWProperty $f 'Description') -replace '<br\s*/?>',' ' -replace '<[^>]+>','') 1500) })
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
 catch { $notices.Add('The ASUS BIOS list could not be read.'); return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) } }
 $boardKey=($BoardProduct -replace '[^A-Za-z0-9]','').ToUpperInvariant()
 $releases=@($releases | Where-Object { $_.Ident.Contains($boardKey) })
 if ($releases.Count -eq 0) { Set-DWProperty $row 'MatchDetails' ('ASUS did not return released (non-beta) BIOS files that name the "'+$BoardProduct+'". Check the ASUS support site for this board.'); return [pscustomobject]@{ Items=@($Items); Notices=@() } }
 $latest=$releases[0]; $installedText=([string](Get-DWProperty $row 'InstalledVersion')).Trim()
 Set-DWProperty $row 'AvailableVersion' ([string]$latest.Version); Set-DWProperty $row 'SourceName' ('ASUS BIOS list for '+$BoardProduct)
 Set-DWProperty $row 'CheckedAt' ([DateTimeOffset]::Now.ToString('o'))
 if (-not [regex]::IsMatch($installedText,'^[0-9]{1,6}$')) {
  Set-DWProperty $row 'StatusLabel' 'Compare with ASUS BIOS list'
  Set-DWProperty $row 'MatchDetails' ('ASUS lists BIOS '+$latest.Version+' ('+$latest.Date+') for the '+$BoardProduct+'; this PC reports "'+$installedText+'", which does not use the same numbering.')
 } elseif ([int]$installedText -lt $latest.Version) {
  Set-DWProperty $row 'Status' 'Available'; Set-DWProperty $row 'StatusLabel' ('Newer ASUS BIOS: '+$latest.Version+' ('+$latest.Date+')')
  Set-DWProperty $row 'MatchDetails' ('ASUS lists BIOS '+$latest.Version+' released '+$latest.Date+' for the '+$BoardProduct+'; this PC has '+$installedText+'. Read the release notes first: BIOS updates can also update Intel ME or AMD AGESA and may not be reversible. Use ASUS EZ Flash or BIOS FlashBack as ASUS describes.')
  Set-DWProperty $row 'ReleaseNotes' ('ASUS release notes for '+$latest.Version+': '+$latest.Notes)
 } else {
  Set-DWProperty $row 'Status' 'Current'; Set-DWProperty $row 'StatusLabel' 'Latest ASUS BIOS installed'
  Set-DWProperty $row 'MatchDetails' ('This PC has BIOS '+$installedText+'; the newest ASUS lists for the '+$BoardProduct+' is '+$latest.Version+' ('+$latest.Date+').')
 }
 return [pscustomobject]@{ Items=@($Items); Notices=@($notices.ToArray()) }
}
Export-ModuleMember -Function Get-DeviceWatchUtilities,Get-DeviceWatchPortableUtility,Update-DeviceWatchUtilities,Add-DeviceWatchSupportLinks,Test-DeviceWatchActionTarget,Compare-DeviceWatchVersion,Find-DeviceWatchCatalogDriver,Update-DeviceWatchCatalogDrivers,Update-DeviceWatchSamsungFirmware,Update-DeviceWatchAsusBios
