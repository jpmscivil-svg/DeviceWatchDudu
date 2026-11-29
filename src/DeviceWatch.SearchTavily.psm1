# Optional own-key adapter candidate. NOT enabled in app; review terms and test before activation.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Discovery.psm1')
function New-DWTavilySearchProvider {
 [CmdletBinding()]
 param([string]$ApiKey,[switch]$TermsApproved,[ValidateRange(1,100)][int]$SessionLimit=20)
 if(-not $ApiKey -or -not $TermsApproved){return $null}
 if($ApiKey -notmatch '^tvly-[A-Za-z0-9_-]{10,200}$'){throw 'Invalid search key format.'}
 $budget=[pscustomobject]@{Remaining=$SessionLimit}
 # The search closure below runs outside this module's scope, so it holds the recording seam as a command object.
 $tapePoint=Get-Command Invoke-DWTapePoint
 $post=Get-Command Invoke-DWBoundedPost   # G40: bounded time and size
 $search={
  param([string]$Query,[int]$TimeoutSec=15)
  # Only public model-level queries supplied by discovery; no raw IDs or user/device names.
  if($Query -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{1,180}$'){throw 'Unapproved search query.'}
  if($budget.Remaining -le 0){throw 'Session search budget exhausted.'};$budget.Remaining--
  $body=@{query=$Query;search_depth='basic';max_results=5;include_answer=$false;include_raw_content=$false;include_images=$false;auto_parameters=$false;include_usage=$true}|ConvertTo-Json -Compress
  # Workstream B: a recording keeps only the result addresses (Tavily permits keeping URLs); never titles, snippets or the key.
  $keep={param($x)[pscustomobject]@{results=@(@($x.results)|Select-Object -First 5|ForEach-Object{[pscustomobject]@{url=[string]$_.url;title=''}})}}
  try{$r=& $tapePoint -Kind 'search' -Key $Query -Keep $keep -Argument @{K=$ApiKey;B=$body;T=$TimeoutSec} -Live {param($a)(& $post -Url 'https://api.tavily.com/search' -Body $a.B -Headers @{Authorization=('Bearer '+$a.K)} -TimeoutSec ([Math]::Max(1,[Math]::Min(15,$a.T))) -MaxBytes 524288)|ConvertFrom-Json}}catch{throw 'Search unavailable, key rejected or quota exceeded.'}
  # Do not retain snippets, raw content, request metadata or provider response objects.
  foreach($hit in @($r.results)|Select-Object -First 5){[pscustomobject]@{Url=[string]$hit.url;Title=[string]$hit.title}}
 }.GetNewClosure()
 New-DWSearchProvider 'Tavily' $search
}
Export-ModuleMember -Function New-DWTavilySearchProvider
