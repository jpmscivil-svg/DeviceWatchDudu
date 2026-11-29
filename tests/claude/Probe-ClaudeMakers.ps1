#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only): record the real public responses of the maker sources used by the
# 0.6 candidate so the parsers can be validated against actual schemas. Only public vendor pages are
# fetched; no local device data is read or sent. Raw bodies are saved as a workflow artifact.
$ErrorActionPreference = 'Continue'
$out = Join-Path $env:RUNNER_TEMP 'maker-probe'; New-Item -ItemType Directory -Force -Path $out | Out-Null
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
function Get-Body { param([string]$Name, [string]$Url)
    try {
        $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $Url -MaximumRedirection 5 -Headers @{ 'User-Agent' = $ua }
        [IO.File]::WriteAllText((Join-Path $out ($Name + '.txt')), $r.Content, (New-Object Text.UTF8Encoding $false))
        Write-Host ('PROBE ' + $Name + ' status=' + $r.StatusCode + ' len=' + $r.Content.Length + ' type=' + $r.Headers['Content-Type'] + ' <= ' + $Url)
        return [string]$r.Content
    } catch { Write-Host ('PROBE ' + $Name + ' ERR ' + $_.Exception.Message + ' <= ' + $Url); return '' }
}
function Show-Shape { param([string]$Name, [string]$Body)
    try { $j = $Body | ConvertFrom-Json -ErrorAction Stop } catch { Write-Host ('SHAPE ' + $Name + ' not JSON; head=' + ($Body.Substring(0, [Math]::Min(200, $Body.Length)) -replace '\s+', ' ')); return $null }
    Write-Host ('SHAPE ' + $Name + ' top=' + (($j.PSObject.Properties | ForEach-Object Name) -join ','))
    if ($j.PSObject.Properties['Result'] -and $j.Result) {
        Write-Host ('SHAPE ' + $Name + ' Result=' + (($j.Result.PSObject.Properties | ForEach-Object Name) -join ','))
        if ($j.Result.PSObject.Properties['Obj']) {
            $obj = @($j.Result.Obj); Write-Host ('SHAPE ' + $Name + ' Obj.count=' + $obj.Count)
            if ($obj.Count) { Write-Host ('SHAPE ' + $Name + ' Obj[0].keys=' + (($obj[0].PSObject.Properties | ForEach-Object Name) -join ',')) }
        }
    }
    return $j
}
$model = [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')
$base = 'https://www.asus.com/support/api/product.asmx/'
$page = Get-Body 'asus-page' ('https://www.asus.com/supportonly/' + $model + '/HelpDesk_Download/')
Write-Host ('ASUS page title=' + ([regex]::Match($page, '(?is)<title>(.*?)</title>').Groups[1].Value -replace '\s+', ' ').Trim())
$pdid = [regex]::Match($page, '(?i)"?pdid"?\s*[:=]\s*"?(\d{3,7})').Groups[1].Value; Write-Host ('ASUS page pdid=' + $pdid)
$os = Show-Shape 'GetPDOS' (Get-Body 'asus-getpdos' ($base + 'GetPDOS?website=global&model=' + $model))
if (-not $os -and $pdid) { $os = Show-Shape 'GetPDOS-pdid' (Get-Body 'asus-getpdos-pdid' ($base + 'GetPDOS?website=global&model=' + $model + '&pdid=' + $pdid)) }
if ($os -and $os.PSObject.Properties['Result'] -and $os.Result) { foreach ($e in @($os.Result.Obj)) { Write-Host ('ASUS OS entry ' + ($e | ConvertTo-Json -Compress -Depth 3)) } }
foreach ($id in @('52', '45')) {
    $d = Show-Shape ('GetPDDrivers-' + $id) (Get-Body ('asus-getpddrivers-' + $id) ($base + 'GetPDDrivers?website=global&model=' + $model + '&osid=' + $id))
    if (-not $d -and $pdid) { $d = Show-Shape ('GetPDDrivers-pdid-' + $id) (Get-Body ('asus-getpddrivers-pdid-' + $id) ($base + 'GetPDDrivers?website=global&model=' + $model + '&osid=' + $id + '&pdid=' + $pdid)) }
    if ($d -and $d.PSObject.Properties['Result'] -and $d.Result) {
        foreach ($g in @($d.Result.Obj)) {
            $files = if ($g.PSObject.Properties['Files']) { @($g.Files) } else { @() }
            Write-Host ('ASUS ' + $id + ' group name=' + $(if ($g.PSObject.Properties['Name']) { $g.Name } else { '?' }) + ' files=' + $files.Count + ' groupKeys=' + (($g.PSObject.Properties | ForEach-Object Name) -join ','))
            if ($files.Count) { $f = $files[0]; Write-Host ('ASUS ' + $id + '   file keys=' + (($f.PSObject.Properties | ForEach-Object Name) -join ',') + ' | Version=' + $f.Version + ' | Title=' + $f.Title + ' | ReleaseDate=' + $f.ReleaseDate + ' | IsRelease=' + $(if ($f.PSObject.Properties['IsRelease']) { $f.IsRelease } else { 'n/a' })) }
        }
    }
}
$e = Get-Body 'elgato-api' 'https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=5&sort_by=created_at&sort_order=desc'
$ej = Show-Shape 'Elgato' $e
if ($ej -and $ej.PSObject.Properties['articles']) { foreach ($a in @($ej.articles)) { Write-Host ('ELGATO article title=' + $a.title + ' | url=' + $a.html_url + ' | draft=' + $a.draft + ' | created=' + $a.created_at) } }
$j = Get-Body 'jabra-release-notes' 'https://www.jabra.com/support/release-notes/release-note-jabra-direct'
$jt = [Net.WebUtility]::HtmlDecode(($j -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
foreach ($m in [regex]::Matches($jt, '.{0,80}\b\d\.\d{1,2}\.\d{5}\b.{0,40}') | Select-Object -First 6) { Write-Host ('JABRA ctx: ' + $m.Value) }
Write-Host ('JABRA "Release version" labels=' + ([regex]::Matches($jt, '(?i)Release version').Count))
# Emit trimmed recorded fixtures (public vendor fields only) so they can be committed as test data.
function Write-Fixture { param([string]$Name, [string]$Json)
    $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Json))
    for ($i = 0; $i -lt $b.Length; $i += 3000) { Write-Host ('FIXTURE ' + $Name + ' ' + $b.Substring($i, [Math]::Min(3000, $b.Length - $i))) }
}
$osRaw = Get-Content -Raw -Encoding UTF8 (Join-Path $out 'asus-getpdos.txt'); Write-Fixture 'asus-getpdos' $osRaw
foreach ($id in @('52', '45')) {
    $d = Get-Content -Raw -Encoding UTF8 (Join-Path $out ('asus-getpddrivers-' + $id + '.txt')) | ConvertFrom-Json
    $groups = @(foreach ($g in @($d.Result.Obj)) {
        $files = @(foreach ($f in @($g.Files)) { if ($f) { [ordered]@{ Id = $f.Id; Version = $f.Version; Title = $f.Title; Description = $f.Description; ReleaseDate = $f.ReleaseDate; IsRelease = $f.IsRelease } } })
        [ordered]@{ Name = $g.Name; Count = $g.Count; Files = $(if ($null -eq $g.Files) { $null } else { $files }) }
    })
    Write-Fixture ('asus-getpddrivers-' + $id) (@{ Result = @{ Count = $d.Result.Count; Obj = $groups }; Status = $d.Status; Message = $d.Message } | ConvertTo-Json -Depth 6 -Compress)
}
Write-Fixture 'elgato-api' (Get-Content -Raw -Encoding UTF8 (Join-Path $out 'elgato-api.txt') | ConvertFrom-Json | ForEach-Object { @{ articles = @($_.articles | ForEach-Object { [ordered]@{ id = $_.id; title = $_.title; html_url = $_.html_url; draft = $_.draft; created_at = $_.created_at } }) } } | ConvertTo-Json -Depth 4 -Compress)
Write-Fixture 'jabra-text' ($jt.Substring([Math]::Max(0, $jt.IndexOf('Latest release note') - 200), [Math]::Min(6000, $jt.Length - [Math]::Max(0, $jt.IndexOf('Latest release note') - 200))))
