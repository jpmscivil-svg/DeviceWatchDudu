# Phase 1 local registry. Only public model-level records, never raw search responses or executable rules.
Set-StrictMode -Version 2.0
$script:Domains=@{
 NVIDIA=@('nvidia.com'); ASUS=@('asus.com'); Samsung=@('samsung.com'); RME=@('rme-audio.de'); PreSonus=@('presonus.com','fender.com'); Elgato=@('elgato.com'); Jabra=@('jabra.com'); 'M-Audio'=@('m-audio.com'); teVirtualMIDI=@('tobias-erichsen.de'); Microsoft=@('catalog.update.microsoft.com')
}
function Test-DWOfficialSource {
 param([string]$Maker,[string]$Url)
 if (-not $script:Domains.ContainsKey($Maker) -or $Url.Length -gt 600 -or $Url -match '[\x00-\x20\x7f\\]') {return $false}
 $u=$null;if (-not [uri]::TryCreate($Url,[UriKind]::Absolute,[ref]$u)) {return $false}
 if ($u.Scheme -cne 'https' -or $u.Port -ne 443 -or $u.UserInfo -or $u.Fragment -or $u.Query) {return $false}
 if ($u.AbsolutePath -match '(?i)\.(exe|msi|zip|cap|iso|cab|bin)$') {return $false}
 foreach($hostName in $script:Domains[$Maker]) {if ($u.IdnHost -ieq $hostName -or $u.IdnHost.EndsWith('.'+$hostName,[StringComparison]::OrdinalIgnoreCase)) {return $true}}
 return $false
}
function Get-DWSourceKey {
 param([string]$Maker,[string]$Model,[ValidateSet('Driver','Firmware','MakerApp','Support')][string]$Scope)
 if (-not $script:Domains.ContainsKey($Maker) -or $Model -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{0,119}$') {throw 'Unknown maker or unapproved model label.'}
 return ($Maker+'|'+(($Model -replace '\s+',' ').Trim())+'|'+$Scope).ToLowerInvariant()
}
function ConvertTo-DWSourceRecord {
 param($Record)
 $key=Get-DWSourceKey ([string]$Record.Maker) ([string]$Record.Model) ([string]$Record.Scope)
 if (-not (Test-DWOfficialSource $Record.Maker $Record.Url)) {throw 'Unapproved source URL.'}
 if ([string]$Record.Recipe -notmatch '^[A-Za-z0-9_-]{1,48}$' -or [string]$Record.ConfirmedBy -notin @('auto','user')) {throw 'Invalid source record.'}
 $checked=[datetimeoffset]::Parse([string]$Record.VerifiedAt,[Globalization.CultureInfo]::InvariantCulture)
 $fails=[int]$Record.Failures;if ($fails -lt 0 -or $fails -gt 2) {throw 'Invalid failure count.'}
 # Explicit projection: never serialize extra properties from arbitrary callers.
 [pscustomobject]@{Key=$key;Maker=[string]$Record.Maker;Model=[string]$Record.Model;Scope=[string]$Record.Scope;Url=[string]$Record.Url;Recipe=[string]$Record.Recipe;VerifiedAt=$checked.ToUniversalTime().ToString('o');ConfirmedBy=[string]$Record.ConfirmedBy;Failures=$fails}
}
function Read-DWSourceRegistry {
 param([string]$Path=(Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\sources.json'))
 $found=$false
 foreach($file in @($Path,($Path+'.bak'))) {
  if (-not [IO.File]::Exists($file)) {continue};$found=$true
  try {
   if ((Get-Item -LiteralPath $file).Length -gt 2MB) {throw 'Registry too large.'}
   $data=[IO.File]::ReadAllText($file)|ConvertFrom-Json -ErrorAction Stop
   if ($data.schemaVersion -ne 1 -or @($data.sources).Count -gt 2000) {throw 'Unknown schema or record count.'}
   $records=@{};foreach($record in @($data.sources)){ $r=ConvertTo-DWSourceRecord $record;if ($records.ContainsKey($r.Key)){throw 'Duplicate key.'};$records[$r.Key]=$r }
   # CLAUDE (G29): optional rejected pages ("Wrong page"), per maker/model/scope. Older files have none.
   $exclusions=@{}
   if($data.PSObject.Properties['exclusions']){foreach($x in @($data.exclusions)){$k=Get-DWSourceKey ([string]$x.Maker) ([string]$x.Model) ([string]$x.Scope);if(-not (Test-DWOfficialSource ([string]$x.Maker) ([string]$x.Url))){throw 'Unapproved excluded URL.'};if(-not $exclusions.ContainsKey($k)){$exclusions[$k]=@{}};$exclusions[$k][[string]$x.Url]=[pscustomobject]@{Maker=[string]$x.Maker;Model=[string]$x.Model;Scope=[string]$x.Scope;Url=[string]$x.Url}}}
   return [pscustomobject]@{Records=$records;Exclusions=$exclusions;Notice=$(if($file -ne $Path){'Recovered remembered sources from backup.'}else{''});Recovered=($file -ne $Path);Unreadable=$false}
  } catch {}
 }
 [pscustomobject]@{Records=@{};Exclusions=@{};Notice=$(if($found){'Remembered sources unreadable or unsupported; starting empty.'}else{''});Recovered=$false;Unreadable=$found}
}
function Update-DWSourceRegistry {
 [CmdletBinding()]
 param([Parameter(Mandatory=$true)][scriptblock]$Mutate,[string]$Path=(Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\sources.json'))
 $Path=[IO.Path]::GetFullPath($Path);$dir=[IO.Path]::GetDirectoryName($Path);[void][IO.Directory]::CreateDirectory($dir)
 # Serialize read-modify-write within and across runspaces. Lock file is never a data source.
 $lock=$null;$temp=$null
 try {
  for($i=0;$i -lt 20;$i++){try{$lock=[IO.File]::Open($Path+'.lock',[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None);break}catch [IO.IOException]{Start-Sleep -Milliseconds 50}}
  if($null -eq $lock){throw 'Source registry is busy.'}
  $state=Read-DWSourceRegistry $Path
  # Refuse to destroy a future schema. Explicit forget/recovery action must handle it.
  if($state.Unreadable){throw $state.Notice}
  & $Mutate $state.Records $state.Exclusions | Out-Null
  $records=@(foreach($r in $state.Records.Values){ConvertTo-DWSourceRecord $r})
  if($records.Count -gt 2000){throw 'Registry record limit exceeded.'}
  $excluded=@(foreach($k in $state.Exclusions.Keys){foreach($x in @($state.Exclusions[$k].Values)){[void](Get-DWSourceKey $x.Maker $x.Model $x.Scope);if(Test-DWOfficialSource $x.Maker $x.Url){[pscustomobject]@{Maker=$x.Maker;Model=$x.Model;Scope=$x.Scope;Url=$x.Url}}}})
  if($excluded.Count -gt 2000){throw 'Registry exclusion limit exceeded.'}
  # schemaVersion stays 1: "exclusions" is an optional addition older readers ignore.
  $json=[pscustomobject]@{schemaVersion=1;sources=$records;exclusions=$excluded}|ConvertTo-Json -Depth 5
  $temp=Join-Path $dir ('sources-'+[guid]::NewGuid().ToString('N')+'.tmp')
  $bytes=[Text.Encoding]::UTF8.GetBytes($json);$out=[IO.File]::Open($temp,[IO.FileMode]::CreateNew)
  try{$out.Write($bytes,0,$bytes.Length);$out.Flush($true)}finally{$out.Dispose()}
  if([IO.File]::Exists($Path)){
   # Do not overwrite a good backup with a corrupt primary during recovery.
   $backup=if($state.Recovered){$Path+'.damaged-'+[guid]::NewGuid().ToString('N')}else{$Path+'.bak'}
   [IO.File]::Replace($temp,$Path,$backup)
   if($state.Recovered){[IO.File]::Delete($backup)}
  }else{[IO.File]::Move($temp,$Path)}
  return $state.Notice
 }finally{if($temp -and [IO.File]::Exists($temp)){[IO.File]::Delete($temp)};if($lock){$lock.Dispose()}}
}
Export-ModuleMember -Function Test-DWOfficialSource,Get-DWSourceKey,Read-DWSourceRegistry,Update-DWSourceRegistry
