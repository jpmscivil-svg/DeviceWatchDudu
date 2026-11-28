#requires -Version 5.1
# CLAUDE-AUTHORED probe: why GPT 0.6 live maker sources failed on the runner (read-only).
$ErrorActionPreference = 'Continue'
function P { param($u, $ua = 'DeviceWatch')
    try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $u -MaximumRedirection 5 -Headers @{ 'User-Agent' = $ua }
        $t = [regex]::Match($r.Content, '(?is)<title>(.*?)</title>').Groups[1].Value -replace '\s+', ' '
        Write-Output ('PROBE ' + $r.StatusCode + ' len=' + $r.Content.Length + ' final=' + $(try { $r.BaseResponse.ResponseUri.AbsoluteUri } catch { '?' }) + ' title=' + $t.Trim() + ' <= ' + $u + ' [UA ' + $ua + ']'); return $r.Content }
    catch { Write-Output ('PROBE ERR ' + $_.Exception.Message + ' <= ' + $u + ' [UA ' + $ua + ']'); return '' } }
$browser = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
$e = P 'https://help.elgato.com/hc/en-us/sections/5162671529357-Elgato-Stream-Deck-Software-Release-Notes'
$e2 = P 'https://help.elgato.com/hc/en-us/sections/5162671529357-Elgato-Stream-Deck-Software-Release-Notes' $browser
Write-Output ('PROBE ELGATO titles=' + ((([regex]::Matches(($e + $e2), 'Stream Deck (\d+\.\d+(?:\.\d+)?) Release Notes') | ForEach-Object { $_.Groups[1].Value }) | Select-Object -Unique -First 5) -join ','))
$e3 = P 'https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=5&sort_by=created_at&sort_order=desc'
Write-Output ('PROBE ELGATO api titles=' + ((([regex]::Matches($e3, '"title":"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) | Select-Object -First 4) -join ' | '))
$j = P 'https://www.jabra.com/en-gb/supportpages/jabra-direct'
$j2 = P 'https://www.jabra.com/support/release-notes/release-note-jabra-direct'
Write-Output ('PROBE JABRA versions=' + ((([regex]::Matches(($j + $j2), '\b\d\.\d{1,2}\.\d{5}\b') | ForEach-Object { $_.Value }) | Select-Object -Unique -First 5) -join ','))
foreach ($os in @('52', '45', '')) { $a = P ('https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI') + $(if ($os) { '&osid=' + $os } else { '' })); Write-Output ('PROBE ASUS os=' + $os + ' head=' + ($a.Substring(0, [Math]::Min(300, $a.Length)) -replace '\s+', ' ')) }
$os = P 'https://www.asus.com/support/api/product.asmx/GetPDOS?website=global&model=ProArt%20Z790-CREATOR%20WIFI'
Write-Output ('PROBE ASUS GetPDOS head=' + ($os.Substring(0, [Math]::Min(600, $os.Length)) -replace '\s+', ' '))
