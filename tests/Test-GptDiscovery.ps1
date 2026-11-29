$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
$root=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\DeviceWatch.SourceRegistry.psm1') -Force
Import-Module (Join-Path $root 'src\DeviceWatch.Discovery.psm1') -Force
function Assert-Q($ok,$why){if(-not $ok){throw "Discovery regression: $why"}}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('dw-source-test-'+[guid]::NewGuid().ToString('N'));[void][IO.Directory]::CreateDirectory($dir);$path=Join-Path $dir 'sources.json'
try{
 foreach($u in @('https://rme-audio.de.evil.test/a','https://rme-audio.de@evil.test/a','http://rme-audio.de/a','https://rme-audio.de:8443/a','https://rme-audio.de/a.zip','https://rme-audio.de/a?private=x')){Assert-Q (-not(Test-DWOfficialSource RME $u)) 'Reject nonofficial or unsafe URL'}
 Assert-Q (Test-DWOfficialSource RME 'https://www.rme-audio.de/downloads.html') 'Official URL accepted'
 $counter=[pscustomobject]@{Search=0;Fetch=0;Version='1.2.3'}
 $search={param($query)$counter.Search++;[pscustomobject]@{Url='https://evil.test/a';Title='fake'};[pscustomobject]@{Url='https://www.rme-audio.de/downloads.html';Title='secret search result'}}.GetNewClosure()
 $fetch={param($u,$m)$counter.Fetch++;[pscustomobject]@{Url=$u;Content=$counter.Version}}.GetNewClosure()
 $extract={param($page,$model,$scope)[pscustomobject]@{Version=$page.Content;Model=$model}}
 $verify={param($facts,$model,$scope)[pscustomobject]@{IdentityConfirmed=($facts.Model -eq $model);ExtractionConfirmed=$true;Recipe='synthetic-v1'}}
 $args2=@{Maker='RME';Model='Synthetic Model';Scope='Driver';RegistryPath=$path;SearchProvider=(New-DWSearchProvider 'fixture' $search);Fetcher=$fetch;Extractor=$extract;Verifier=$verify}
 $r=Invoke-DWSourceDiscovery @args2;Assert-Q ($r.Found -and $r.Evidence -eq 'Possible' -and $counter.Search -eq 1 -and $counter.Fetch -eq 1) 'Search lead independently fetched; no confirmed status'
 $counter.Version='1.2.4';$r=Invoke-DWSourceDiscovery @args2;Assert-Q ($r.Facts.Version -eq '1.2.4' -and $counter.Search -eq 1 -and $counter.Fetch -eq 2) 'Remember source; always fetch live'
 $raw=[IO.File]::ReadAllText($path);Assert-Q ($raw -notmatch 'secret search result|1\.2\.4|evil\.test') 'No raw search content or cached version stored'
 [IO.File]::WriteAllText($path,'broken');$reg=Read-DWSourceRegistry $path;Assert-Q ($reg.Recovered -and $reg.Records.Count -eq 1) 'Recover backup'
 $args2.SearchProvider=$null;$args2.Model='Another synthetic product';$r=Invoke-DWSourceDiscovery @args2;Assert-Q (-not $r.Found -and $r.Reason -match 'not configured') 'No search key fails honestly'
 Write-Host 'GPT discovery synthetic gate PASS'
}finally{[IO.Directory]::Delete($dir,$true)}
