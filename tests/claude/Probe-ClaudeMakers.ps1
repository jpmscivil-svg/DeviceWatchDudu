#requires -Version 5.1
# CLAUDE-AUTHORED probe (read-only, public sources only): data needed to finish 0.6 Phase 1 comparisons.
$ErrorActionPreference = 'Continue'
$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
function Get-Body([string]$Url, [hashtable]$H = @{}) { try { $H['User-Agent'] = $ua; (Invoke-WebRequest -UseBasicParsing -TimeoutSec 40 -Uri $Url -Headers $H).Content } catch { Write-Host ('ERR ' + $_.Exception.Message + ' <= ' + $Url); '' } }
# 1. ASUS HardwareInfoList shape (public board package metadata).
$m = [Uri]::EscapeDataString('ProArt Z790-CREATOR WIFI')
$d = (Get-Body "https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=$m&osid=52") | ConvertFrom-Json
foreach ($g in @($d.Result.Obj)) { $i = 0; foreach ($f in @($g.Files)) { if (-not $f) { continue }; $i++; if ($i -gt 2) { break }
    Write-Host ('HWINFO ' + $g.Name + ' | ' + $f.Version + ' | ' + $f.Title + ' | INFDate=' + $f.INFDate + ' | Sign=' + $f.Sign + ' | sha256=' + [bool]$f.sha256 + ' | HW=' + (($f.HardwareInfoList | ConvertTo-Json -Compress -Depth 4)).Substring(0, [Math]::Min(700, (($f.HardwareInfoList | ConvertTo-Json -Compress -Depth 4)).Length))) } }
# 2. teVirtualMIDI public page.
$t = Get-Body 'https://www.tobias-erichsen.de/software/virtualmidi.html'
$tt = [Net.WebUtility]::HtmlDecode(($t -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
foreach ($x in [regex]::Matches($tt, '.{0,120}(?i)(version|v)\s*\d+\.\d+(\.\d+){1,2}.{0,80}') | Select-Object -First 8) { Write-Host ('TEVM ' + $x.Value) }
foreach ($x in [regex]::Matches($t, '(?i)href="([^"]+\.(?:zip|exe|msi))"') | Select-Object -First 6) { Write-Host ('TEVM link ' + $x.Groups[1].Value) }
$l = Get-Body 'https://www.tobias-erichsen.de/software/loopmidi.html'
$lt = [Net.WebUtility]::HtmlDecode(($l -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
foreach ($x in [regex]::Matches($lt, '.{0,120}(?i)(version|v)\s*\d+\.\d+(\.\d+){1,2}.{0,80}') | Select-Object -First 6) { Write-Host ('LOOPMIDI ' + $x.Value) }
foreach ($x in [regex]::Matches($l, '(?i)href="([^"]+\.(?:zip|exe|msi))"') | Select-Object -First 4) { Write-Host ('LOOPMIDI link ' + $x.Groups[1].Value) }
# 3. winget manifests: the installed Apps & Features DisplayName / DisplayVersion / Publisher each installer writes.
foreach ($p in @('e/Elgato/StreamDeck', 'j/Jabra/Direct', 'p/PreSonus/UniversalControl', 't/TobiasErichsen/loopMIDI', 'f/Fender/UniversalControl')) {
    $list = Get-Body ('https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/' + $p) @{ Accept = 'application/vnd.github+json' }
    if (-not $list) { continue }
    $vers = @(($list | ConvertFrom-Json) | Where-Object type -eq 'dir' | ForEach-Object name)
    $sorted = @($vers | Sort-Object { try { [version](($_ -replace '[^0-9.]', '') -replace '^\.|\.$', '') } catch { [version]'0.0' } })
    Write-Host ('WINGET ' + $p + ' versions(last 4)=' + (($sorted | Select-Object -Last 4) -join ','))
    foreach ($v in ($sorted | Select-Object -Last 2)) {
        $files = Get-Body ('https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/' + $p + '/' + $v) @{ Accept = 'application/vnd.github+json' }
        foreach ($f in @(($files | ConvertFrom-Json) | Where-Object name -like '*installer.yaml')) {
            $y = Get-Body $f.download_url
            Write-Host ('WINGET ' + $p + ' ' + $v + ' :: ' + ((($y -split "`n") | Where-Object { $_ -match '(?i)DisplayName|DisplayVersion|Publisher:|ProductCode|InstallerType|Architecture|MinimumOSVersion|PackageVersion' } | ForEach-Object { $_.Trim() }) -join ' ; '))
        }
    }
}
# 4. Release-note applicability text.
$e = Get-Body 'https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=2&sort_by=created_at&sort_order=desc'
foreach ($a in @(($e | ConvertFrom-Json).articles)) { $b = [Net.WebUtility]::HtmlDecode(($a.body -replace '<[^>]+>', ' ')) -replace '\s+', ' '; foreach ($x in [regex]::Matches($b, '.{0,100}(?i)(windows|macos|requires|minimum).{0,100}') | Select-Object -First 4) { Write-Host ('ELGATO-OS ' + $a.title + ' :: ' + $x.Value) } }
$j = Get-Body 'https://www.jabra.com/support/release-notes/release-note-jabra-direct'
$jt = [Net.WebUtility]::HtmlDecode(($j -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
foreach ($x in [regex]::Matches($jt, '.{0,100}(?i)(windows|macos|operating system).{0,100}') | Select-Object -First 5) { Write-Host ('JABRA-OS ' + $x.Value) }
$u = Get-Body 'https://intl.presonus.com/products/faderport-daw-controller'
$ut = [Net.WebUtility]::HtmlDecode(($u -replace '(?is)<script.*?</script>|<style.*?</style>', ' ' -replace '<[^>]+>', ' ')) -replace '\s+', ' '
foreach ($x in [regex]::Matches($ut, '.{0,100}(?i)Universal Control.{0,160}') | Select-Object -First 5) { Write-Host ('UC ' + $x.Value) }
foreach ($x in [regex]::Matches($ut, '.{0,80}(?i)(windows 1[01]|macos 1\d).{0,80}') | Select-Object -First 4) { Write-Host ('UC-OS ' + $x.Value) }
