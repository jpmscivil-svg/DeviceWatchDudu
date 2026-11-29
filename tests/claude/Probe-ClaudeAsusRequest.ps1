#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only): show the redirect chain of the public ASUS support page and API.
$ErrorActionPreference = 'Continue'
$m = [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')
foreach ($url in @("https://www.asus.com/supportonly/$m/HelpDesk_Download/", "https://www.asus.com/supportonly/$m/HelpDesk_BIOS/",
        "https://www.asus.com/support/api/product.asmx/GetPDOS?website=global&model=$m", "https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=$m&osid=52")) {
    $u = $url
    for ($hop = 0; $hop -lt 5; $hop++) {
        try {
            $q = [Net.HttpWebRequest]::Create($u); $q.AllowAutoRedirect = $false; $q.Timeout = 30000; $q.UserAgent = 'DeviceWatch'
            try { $r = $q.GetResponse() } catch [Net.WebException] { $r = $_.Exception.Response; if (-not $r) { throw } }
            $code = [int]$r.StatusCode; $loc = $r.Headers['Location']; $setc = [bool]$r.Headers['Set-Cookie']; $r.Close()
            Write-Host ('ASUSHOP ' + $hop + ' ' + $code + ' setCookie=' + $setc + ' location=' + $loc + ' <= ' + $u)
            if ($code -ge 300 -and $code -lt 400 -and $loc) { $u = ([Uri]::new([Uri]$u, $loc)).AbsoluteUri } else { break }
        } catch { Write-Host ('ASUSHOP ERR ' + $_.Exception.Message + ' <= ' + $u); break }
    }
}
