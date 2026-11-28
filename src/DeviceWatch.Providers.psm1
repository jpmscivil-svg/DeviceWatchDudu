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
 @{ Pattern='Western Digital|\bWDC\b|\bWD\b|(?:^|[\s])WD_BLACK|(?:^|[\s])WDS[0-9]|SanDisk'; Name='Western Digital'; Url='https://support-en.wd.com/' },
 @{ Pattern='\bCrucial\b|\bMicron\b|(?:^|[\s])Micron_|(?:^|[\s])CT[0-9]'; Name='Crucial'; Url='https://www.crucial.com/support' },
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
  ReleaseNotes=''; Method=$Method; CheckedAt=''; WindowsUpdateTitle=''; PrivateHardwareIds=@()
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
  if ($version -match '^[vV]?[0-9]+(?:\.[0-9]+){0,3}\+[A-Za-z0-9.-]+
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
 param([AllowEmptyCollection()][object[]]$Items=@(),[AllowNull()][object]$SystemModel)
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
  $candidates=@($provider+' '+$name)
  # Prefer the PC maker for system BIOS; never let it override a known SSD/peripheral maker.
  if ($name -match '^System (?:BIOS|Firmware)' -and $systemText) { $candidates=@($systemText)+$candidates }
  $resolved=$false
  foreach ($text in $candidates) {
   foreach ($support in $script:Support) {
    if ($text -match $support.Pattern -and (Test-DeviceWatchActionTarget $support.Url)) {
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
Export-ModuleMember -Function Get-DeviceWatchUtilities,Get-DeviceWatchPortableUtility,Update-DeviceWatchUtilities,Add-DeviceWatchSupportLinks,Test-DeviceWatchActionTarget,Compare-DeviceWatchVersion
) { $version=($version -split '\+',2)[0] }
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
  if ($null -ne $ProgressState -and $ProgressState.ContainsKey('CancelRequested') -and $ProgressState.CancelRequested) { break }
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
    $cache[$repo]=Invoke-RestMethod -Uri $endpoint -Method Get -Headers $headers -TimeoutSec $TimeoutSeconds -ErrorAction Stop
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
 param([AllowEmptyCollection()][object[]]$Items=@(),[AllowNull()][object]$SystemModel)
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
  $candidates=@($provider+' '+$name)
  # Prefer the PC maker for system BIOS; never let it override a known SSD/peripheral maker.
  if ($name -match '^System (?:BIOS|Firmware)' -and $systemText) { $candidates=@($systemText)+$candidates }
  $resolved=$false
  foreach ($text in $candidates) {
   foreach ($support in $script:Support) {
    if ($text -match $support.Pattern -and (Test-DeviceWatchActionTarget $support.Url)) {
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
Export-ModuleMember -Function Get-DeviceWatchUtilities,Get-DeviceWatchPortableUtility,Update-DeviceWatchUtilities,Add-DeviceWatchSupportLinks,Test-DeviceWatchActionTarget,Compare-DeviceWatchVersion
