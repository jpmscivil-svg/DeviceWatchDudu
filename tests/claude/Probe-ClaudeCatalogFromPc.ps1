# CLAUDE-AUTHORED: on the owner's PC, ask the Microsoft Update Catalog for one public device the catalog always
# lists (Intel Wi-Fi 6 AX200, PCI\VEN_8086&DEV_2723), exactly as DeviceWatch does, and describe the answer.
# Read-only. Prints facts about the public page only (status, size, title, row count, notice text).
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$url = 'https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString('PCI\VEN_8086&DEV_2723')
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
# Honest client names only (no browser imitation): the app's own name, the same with its platform, the same with
# the Windows PowerShell runtime it runs on, and Windows PowerShell's own default identification (no header set).
$os = 'Windows NT ' + [Environment]::OSVersion.Version.Major + '.' + [Environment]::OSVersion.Version.Minor + '; ' + $(if ([Environment]::Is64BitOperatingSystem) { 'Win64; x64' } else { 'Win32' })
$variants = [ordered]@{ 'app-name' = @{ 'User-Agent' = 'DeviceWatch' }; 'app-with-platform' = @{ 'User-Agent' = ('DeviceWatch/0.6 (' + $os + ')') }; 'app-with-runtime' = @{ 'User-Agent' = ('DeviceWatch/0.6 (' + $os + ') WindowsPowerShell/' + $PSVersionTable.PSVersion.Major + '.' + $PSVersionTable.PSVersion.Minor) }; 'powershell-default' = @{} }
foreach ($name in $variants.Keys) {
    $h = $variants[$name]
    $label = 'PROBE catalog ' + $name + ' [' + $(if ($h.Count) { $h['User-Agent'] } else { '(PowerShell default)' }) + ']:'
    try {
        $r = if ($h.Count) { Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60 -Headers $h -ErrorAction Stop } else { Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop }
        $c = [string]$r.Content
        $title = [regex]::Match($c, '(?is)<title>\s*(.*?)\s*</title>').Groups[1].Value
        $dur = [regex]::Match($c, '(?is)id="ctl00_catalogBody_searchDuration"[^>]*>\s*([^<]*)').Groups[1].Value.Trim()
        $none = [regex]::Match($c, '(?is)id="ctl00_catalogBody_noResultText"[^>]*>\s*([^<]*)').Groups[1].Value.Trim()
        $rows = [regex]::Matches($c, '<tr id="[0-9a-f-]{36}_R\d+"').Count
        $text = (($c -replace '(?is)<(script|style)[^>]*>.*?</\1>', ' ') -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()
        $label + ' status=' + [int]$r.StatusCode + ' bytes=' + $c.Length + ' rows=' + $rows + ' title="' + $title + '" paging="' + $dur + '" noResults="' + $none + '" finalUrl=' + $r.BaseResponse.ResponseUri.AbsoluteUri
        if (-not $rows) { 'PROBE text: ' + $text.Substring(0, [Math]::Min(160, $text.Length)) }
    } catch { $label + ' failed: ' + $_.Exception.GetType().Name + ': ' + $_.Exception.Message }
    Start-Sleep -Seconds 2
}
# Same client name, with ordinary HTTP cookies kept from a first visit to the catalog's home page.
try {
    $null = Invoke-WebRequest -Uri 'https://www.catalog.update.microsoft.com/Home.aspx' -UseBasicParsing -TimeoutSec 60 -Headers @{ 'User-Agent' = 'DeviceWatch' } -SessionVariable dwSession -ErrorAction Stop
    $names = @($dwSession.Cookies.GetCookies([Uri]'https://www.catalog.update.microsoft.com/') | ForEach-Object { $_.Name }) -join ','
    Start-Sleep -Seconds 2
    $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60 -Headers @{ 'User-Agent' = 'DeviceWatch' } -WebSession $dwSession -ErrorAction Stop
    $c = [string]$r.Content
    'PROBE catalog app-name-with-cookies [' + $names + ']: status=' + [int]$r.StatusCode + ' bytes=' + $c.Length + ' rows=' + [regex]::Matches($c, '<tr id="[0-9a-f-]{36}_R\d+"').Count + ' paging="' + [regex]::Match($c, '(?is)id="ctl00_catalogBody_searchDuration"[^>]*>\s*([^<]*)').Groups[1].Value.Trim() + '"'
} catch { 'PROBE catalog app-name-with-cookies failed: ' + $_.Exception.Message }
# Where the search form sends its query, and any result table marker, from the page the app received.
try { $c = [string](Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60 -Headers @{ 'User-Agent' = 'DeviceWatch' } -ErrorAction Stop).Content
    'PROBE markers form=' + [regex]::Match($c, '(?is)<form[^>]*action="([^"]*)"').Groups[1].Value + ' updateMatches=' + ($c -match 'ctl00_catalogBody_updateMatches') + ' noResult=' + ($c -match 'noResult') + ' searchBox=' + ($c -match 'ctl00_catalogBody_searchTextBox|searchTextBox') + ' scripts=' + [regex]::Matches($c, '<script').Count
} catch { 'PROBE markers failed: ' + $_.Exception.Message }
'PROBE powershell ' + $PSVersionTable.PSVersion + ' clr ' + $PSVersionTable.CLRVersion + ' tls ' + [Net.ServicePointManager]::SecurityProtocol + ' proxy ' + $(try { $p = [Net.WebRequest]::DefaultWebProxy.GetProxy([Uri]$url); if ($p.AbsoluteUri -eq $url) { 'none' } else { 'set' } } catch { 'unknown' })
