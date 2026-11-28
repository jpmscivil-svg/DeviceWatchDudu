#requires -Version 5.1
# CLAUDE-AUTHORED probe: records the structure of Microsoft Update Catalog search results for a
# generic (non-personal) hardware ID so a parser can be written against real pages. Read-only.
param([string[]]$Queries = @('PCI\VEN_8086&DEV_7A70', 'UEFI\RES_{00000000-0000-0000-0000-000000000000}'))
$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
foreach ($q in $Queries) {
    $url = 'https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString($q)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try { $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 30 -Headers @{ 'User-Agent' = 'DeviceWatch-probe' } } catch { Write-Output ('PROBE-ERROR ' + $q + ': ' + $_.Exception.Message); continue }
    $sw.Stop(); $h = $r.Content
    Write-Output ('PROBE ' + $q + ' status=' + $r.StatusCode + ' bytes=' + $h.Length + ' ms=' + $sw.ElapsedMilliseconds)
    $m = [regex]::Match($h, 'id="ctl00_catalogBody_searchDuration"[^>]*>([^<]*)<'); Write-Output ('  duration-span: ' + $m.Groups[1].Value.Trim())
    $rows = [regex]::Matches($h, '<tr id="([0-9a-f-]{36})_R\d+"[\s\S]*?</tr>')
    Write-Output ('  result rows: ' + $rows.Count)
    if ($rows.Count -gt 0) { $first = $rows[0].Value -replace '\s+', ' '; Write-Output ('  FIRST-ROW-HTML: ' + $first.Substring(0, [Math]::Min(4000, $first.Length))) }
    else { $i = $h.IndexOf('ctl00_catalogBody'); Write-Output ('  PAGE-SNIPPET: ' + ($h.Substring([Math]::Max(0, $i), [Math]::Min(3000, $h.Length - [Math]::Max(0, $i))) -replace '\s+', ' ')) }
}
