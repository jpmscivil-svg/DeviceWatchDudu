# Explicit local-only export; never upload automatically or write inside the repository.
$ErrorActionPreference='Stop';Set-StrictMode -Version 2.0
$root=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\DeviceWatch.Core.psm1') -Force
Import-Module (Join-Path $root 'src\DeviceWatch.Acceptance.psm1') -Force
$state=@{}
$scan=Get-DeviceWatchScan -PreserveComponents -ProgressState $state   # local only: no online checks during export
if($scan.Cancelled -or $scan.TimedOut){throw 'Incomplete inventory; export not written.'}
# CLAUDE (G20/G21): platform and the installed companion software the checks compare against.
$build=0;try{$build=[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuildNumber -ErrorAction Stop).CurrentBuildNumber}catch{}
$arch=if($env:PROCESSOR_ARCHITEW6432){$env:PROCESSOR_ARCHITEW6432}else{[string]$env:PROCESSOR_ARCHITECTURE}
Import-Module (Join-Path $root 'src\DeviceWatch.Makers.psm1')
Import-Module (Join-Path $root 'src\DeviceWatch.MakerEvidence.psm1')
$apps=@(foreach($e in (Get-DeviceWatchMakerAppCatalog).Values){@(Get-DeviceWatchInstalledMakerApps -ExactNames @($e.Names) -ExactPublishers @($e.Publishers))})
$export=ConvertTo-DWAcceptanceInventory -Rows @($scan.Items) -BoardMaker $scan.BoardMaker -BoardProduct $scan.BoardProduct -WindowsBuild $build -Architecture $arch -Apps $apps
# Diagnostics (optional, schema 2 unchanged): which inventory stages failed (type and line only, never the message)
# and where device names came from, so a real-PC replay can tell a missing name from a missing device.
$errs=@(if($state.ContainsKey('StageErrors')){$state.StageErrors.ToArray()})
$srcCount=[ordered]@{};foreach($d in @($export.Devices)){$k=[string]$d.NameSource;if(-not $k){$k='Unknown'};if($srcCount.Contains($k)){$srcCount[$k]++}else{$srcCount[$k]=1}}
# Fourth export: the shape (letters A, digits 9, punctuation kept) of every software-component ID, so a component the
# export still cannot match shows which form its IDs take without showing the IDs themselves.
$shapes=[ordered]@{};foreach($it in @($scan.Items)){$hp=$it.PSObject.Properties['PrivateHardwareIds'];foreach($id in @(if($hp){$hp.Value})){$t=[string]$id;if($t -notmatch '^(?i)SWC\\'){continue};$sh='SWC\'+(($t.Substring(4) -replace '[A-Za-z]','A') -replace '[0-9]','9');if($shapes.Contains($sh)){$shapes[$sh]++}elseif($shapes.Count -lt 40){$shapes[$sh]=1}}}
$export|Add-Member -NotePropertyName Diagnostics -NotePropertyValue ([ordered]@{Exporter='ids-2';StageErrors=@($errs|ForEach-Object{[ordered]@{Stage=$_.Stage;Type=$_.Type;Line=$_.Line}});NameSources=$srcCount;SoftwareComponentIdShapes=$shapes}) -Force
foreach($e in $errs){Write-Host ('Stage error: '+$e.Stage+' '+$e.Type+' line '+$e.Line+$(if($env:DW_CI_DIAGNOSTICS -eq '1'){' - '+$e.Message}else{''}))}
$dir=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DeviceWatch\private-acceptance';[void][IO.Directory]::CreateDirectory($dir)
$target=Join-Path $dir ('acceptance-'+[guid]::NewGuid().ToString('N')+'.json')
$bytes=[Text.Encoding]::UTF8.GetBytes(($export|ConvertTo-Json -Depth 6));$stream=[IO.File]::Open($target,[IO.FileMode]::CreateNew)
try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
# Compressed secret form ("DWGZ1:" + gzip + base64): GitHub secrets are capped at 48 KB.
$ms=New-Object IO.MemoryStream;$gz=New-Object IO.Compression.GZipStream($ms,[IO.Compression.CompressionMode]::Compress);$gz.Write($bytes,0,$bytes.Length);$gz.Dispose()
$secret=[IO.Path]::ChangeExtension($target,'.secret.txt');$text='DWGZ1:'+[Convert]::ToBase64String($ms.ToArray())
[IO.File]::WriteAllText($secret,$text)
Write-Host 'Local draft only. Review all names, excluded rows and model labels before sharing privately. Never commit this file or print it in public CI.'
Write-Host ('Readable copy: '+$target)
Write-Host ('Compressed copy for the private secret: '+$secret+' ('+[int]($text.Length/1024)+' KB'+$(if($text.Length -gt 48000){'; TOO LARGE for a GitHub secret'}else{''})+')')
Write-Host ('Devices: '+@($export.Devices).Count+'  withheld: '+@($export.Withheld).Count+'  companion apps: '+@($export.Apps).Count)
