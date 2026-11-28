#requires -Version 5.1
# CLAUDE-AUTHORED probe: Microsoft Update Catalog query forms and detail-page structure,
# generic hardware IDs only. Read-only; prints counts, titles, versions and HWID lists.
$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
function Get-Page([string]$Url) { $sw = [Diagnostics.Stopwatch]::StartNew(); try { $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30 } catch { return [pscustomobject]@{ Ok = $false; Ms = $sw.ElapsedMilliseconds; Html = ''; Err = $_.Exception.Message } }; [pscustomobject]@{ Ok = $true; Ms = $sw.ElapsedMilliseconds; Html = $r.Content; Err = '' } }
function Get-Rows([string]$Html) {
    foreach ($m in [regex]::Matches($Html, '<tr id="(?<id>[0-9a-f-]{36})_R\d+">(?<row>[\s\S]*?)</tr>')) {
        $cells = @([regex]::Matches($m.Groups['row'].Value, '<td[^>]*_C(?<c>\d)_R\d+"[^>]*>(?<v>[\s\S]*?)</td>') | ForEach-Object { ($_.Groups['v'].Value -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim() })
        [pscustomobject]@{ Id = $m.Groups['id'].Value; Title = $cells[1]; Products = $cells[2]; Class = $cells[3]; Date = $cells[4]; Version = $cells[5] }
    }
}
$forms = @(
    'PCI\VEN_8086&DEV_7A70',
    '"PCI\VEN_8086&DEV_7A70"',
    'VEN_8086&DEV_7A70',
    '"PCI\VEN_10DE&DEV_2684"',
    '"HDAUDIO\FUNC_01&VEN_10EC&DEV_0897"',
    '"USB\VID_8087&PID_0033"'
)
$firstId = $null
foreach ($q in $forms) {
    $p = Get-Page ('https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString($q))
    $count = [regex]::Match($p.Html, 'searchDuration"[^>]*>([^<]*)<').Groups[1].Value.Trim()
    $rows = @(Get-Rows $p.Html)
    Write-Output ('QUERY ' + $q + ' | ok=' + $p.Ok + ' ms=' + $p.Ms + ' | ' + $count + ' | parsed=' + $rows.Count)
    if ($rows.Count -eq 0) { $i = $p.Html.IndexOf('<tr id='); Write-Output ('  RAW-TR: ' + ($(if ($i -ge 0) { $p.Html.Substring($i, [Math]::Min(500, $p.Html.Length - $i)) } else { 'no <tr id= found' }) -replace '\s+', ' ')); $ids = @([regex]::Matches($p.Html, 'goToDetails\("([0-9a-f-]{36})"\)') | ForEach-Object { $_.Groups[1].Value }); Write-Output ('  goToDetails ids: ' + $ids.Count); if (-not $firstId -and $ids.Count) { $firstId = $ids[0] } }
    foreach ($r in ($rows | Select-Object -First 4)) { Write-Output ('   ' + $r.Title + ' | ' + $r.Class + ' | ' + $r.Date + ' | v' + $r.Version + ' | ' + ($r.Products.Substring(0, [Math]::Min(60, $r.Products.Length)))) }
    if (-not $firstId -and $rows.Count -gt 0) { $firstId = $rows[0].Id }
}
if ($firstId) {
    foreach ($u in @("https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=$firstId")) {
        $p = Get-Page $u
        Write-Output ('DETAIL ' + $u + ' ok=' + $p.Ok + ' bytes=' + $p.Html.Length + ' ms=' + $p.Ms)
        $hw = [regex]::Match($p.Html, 'id="driverHardwareIDs"[\s\S]*?</div>\s*</div>')
        Write-Output ('  HWID-BLOCK: ' + (($hw.Value -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()).Substring(0, [Math]::Min(1500, (($hw.Value -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()).Length)))
        foreach ($idName in 'ScopedViewHandler_version', 'ScopedViewHandler_manufacturer', 'ScopedViewHandler_labelDriverClass', 'ScopedViewHandler_driverModel', 'ScopedViewHandler_date') {
            $v = [regex]::Match($p.Html, 'id="' + $idName + '"[^>]*>([\s\S]*?)</span>'); Write-Output ('  ' + $idName + ': ' + (($v.Groups[1].Value -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()))
        }
        if (-not $hw.Success) { $i = $p.Html.IndexOf('Hardware'); Write-Output ('  SNIPPET: ' + ($p.Html.Substring([Math]::Max(0, $i - 200), [Math]::Min(2000, $p.Html.Length - [Math]::Max(0, $i - 200))) -replace '\s+', ' ')) }
    }
}
