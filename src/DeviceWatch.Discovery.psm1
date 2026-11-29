# Separate discovery, direct publisher fetch and extraction. Search is a lead, never an update verdict.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceRegistry.psm1')
function New-DWSearchProvider {
 param([string]$Id,[scriptblock]$Search)
 if (-not $Id -or -not $Search) {throw 'Missing provider contract.'}
 [pscustomobject]@{Id=$Id;Search=$Search}
}
function New-DWManufacturerProvider {
 param([string]$Id,[string[]]$Makers,[scriptblock]$TestMatch,[scriptblock]$GetReleases,[scriptblock]$Verify)
 if (-not $Id -or -not $Makers.Count -or -not $TestMatch -or -not $GetReleases -or -not $Verify){throw 'Incomplete provider contract.'}
 [pscustomobject]@{Id=$Id;Makers=$Makers;TestMatch=$TestMatch;GetReleases=$GetReleases;Verify=$Verify}
}
function Invoke-DWSourceDiscovery {
 [CmdletBinding()]
 param([string]$Maker,[string]$Model,[ValidateSet('Driver','Firmware','MakerApp','Support')][string]$Scope,[string[]]$KnownUrls=@(),$SearchProvider,[scriptblock]$Fetcher,[scriptblock]$Extractor,[scriptblock]$Verifier,[string]$RegistryPath=(Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\sources.json'),[string[]]$ExcludedUrls=@())
 # Caller must supply an approved public product label, not a raw PnP/Bluetooth display name.
 $key=Get-DWSourceKey $Maker $Model $Scope
 $state=Read-DWSourceRegistry $RegistryPath;$saved=$state.Records[$key]
 $urls=@();if($saved -and $saved.Failures -lt 2){$urls+=@($saved.Url)};$urls+=@($KnownUrls)
 $attempted=@{};$searchUsed=$false
 while($true){
  foreach($url in @($urls)){
   $url=[string]$url;if($attempted.ContainsKey($url) -or $url -in $ExcludedUrls -or -not(Test-DWOfficialSource $Maker $url)){continue};$attempted[$url]=$true
   try{
    # Fetcher contract: validate redirects before connection and return final URL + content from this fetch.
    $page=& $Fetcher $url $Maker
    if(-not $page -or -not(Test-DWOfficialSource $Maker ([string]$page.Url)) -or -not $page.Content){continue}
    $facts=& $Extractor $page $Model $Scope
    $verified=& $Verifier $facts $Model $Scope
    if(-not $verified -or -not $verified.IdentityConfirmed -or -not $verified.ExtractionConfirmed){continue}
    $entry=[pscustomobject]@{Maker=$Maker;Model=$Model;Scope=$Scope;Url=[string]$page.Url;Recipe=[string]$verified.Recipe;VerifiedAt=[datetimeoffset]::UtcNow.ToString('o');ConfirmedBy=$(if($saved -and $saved.Url -eq $page.Url){$saved.ConfirmedBy}else{'auto'});Failures=0}
    # Remembered automatically. Tavily's published guidance permits keeping source URLs and data fetched from the
    # site itself; the search response is never stored. The record is returned for optional user confirmation.
    $save={param($records)$records[$key]=$entry}.GetNewClosure();$warning=''
    try{$warning=Update-DWSourceRegistry -Path $RegistryPath -Mutate $save}catch{$warning='Source could not be remembered.'}
    # Facts remain transient. No automatic promotion to Confirmed or Current, no download authorization.
    return [pscustomobject]@{Found=$true;Facts=$facts;Url=$page.Url;Evidence='Possible';Reason='Official source independently fetched and model/extraction verified; release compatibility requires separate verification.';Notice=$warning;SearchUsed=$searchUsed;Record=$entry}
   }catch{}
  }
  if($saved -and $attempted.ContainsKey([string]$saved.Url)){
   $fail={param($records)if($records.ContainsKey($key) -and $records[$key].Url -eq $saved.Url){$records[$key].Failures=[Math]::Min(2,$records[$key].Failures+1)}}.GetNewClosure()
   try{Update-DWSourceRegistry -Path $RegistryPath -Mutate $fail|Out-Null}catch{}
   if($saved.Failures -lt 1){return [pscustomobject]@{Found=$false;Facts=$null;Url='';Evidence='Unavailable';Reason='Remembered source failed this check; retry before replacing it.';Notice=$state.Notice;SearchUsed=$false}}
   $saved=$null
  }
  if($searchUsed -or -not $SearchProvider){break};$searchUsed=$true
  try{$search=$SearchProvider.Search;$urls=@(& $search ($Maker+' '+$Model+' '+$Scope.ToLowerInvariant()) | ForEach-Object { $_.Url })}catch{break}
 }
 [pscustomobject]@{Found=$false;Facts=$null;Url='';Evidence='Unavailable';Reason=$(if(-not $SearchProvider){'No verified official source; web search not configured.'}else{'No verified official source could be established.'});Notice=$state.Notice;SearchUsed=$searchUsed}
}
Export-ModuleMember -Function New-DWSearchProvider,New-DWManufacturerProvider,Invoke-DWSourceDiscovery
