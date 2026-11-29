#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only): which request options does the public ASUS support page accept?
$ErrorActionPreference = 'Continue'
$u = 'https://www.asus.com/supportonly/' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI') + '/HelpDesk_Download/'
$b = 'https://www.asus.com/supportonly/' + [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI') + '/HelpDesk_BIOS/'
foreach ($url in @($u, $b)) { foreach ($ua in @('', 'DeviceWatch')) { foreach ($redir in @(0, 5)) {
    try {
        $p = @{ Uri = $url; UseBasicParsing = $true; TimeoutSec = 30; MaximumRedirection = $redir; ErrorAction = 'Stop' }
        if ($ua) { $p.Headers = @{ 'User-Agent' = $ua } }
        $r = Invoke-WebRequest @p
        $t = [regex]::Match($r.Content, '(?is)<title>\s*(.*?)\s*</title>').Groups[1].Value
        Write-Host ('ASUSREQ ok status=' + $r.StatusCode + ' len=' + $r.Content.Length + ' title=' + $t + ' ua=' + $ua + ' redir=' + $redir + ' url=' + $url)
    } catch { Write-Host ('ASUSREQ ERR ' + $_.Exception.GetType().Name + ': ' + $_.Exception.Message + ' ua=' + $ua + ' redir=' + $redir + ' url=' + $url) }
} } }
