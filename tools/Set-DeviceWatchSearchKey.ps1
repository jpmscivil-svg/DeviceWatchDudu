#requires -Version 5.1
# CLAUDE-AUTHORED: turn on optional web search for "find this device's official page" with YOUR OWN Tavily key.
# The key is stored for this Windows user only (DPAPI), never in the repository. Run with -Remove to turn it off.
[CmdletBinding()]
param([switch]$Remove)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DeviceWatch'; $path = Join-Path $dir 'search-settings.json'
if ($Remove) { if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }; Write-Host 'Web search turned off; the stored key was deleted.'; return }
Write-Host @'
DeviceWatch web search uses Tavily (https://tavily.com) with your own API key.
Before continuing, read Tavily's Search API Agreement: https://tavily.com/policy
In short, as checked on 2026-11-29 (with Tavily's help article "Storing, Caching & Retaining Output"):
 - the key is for your own use and must not be shared;
 - DeviceWatch keeps the official page addresses it then reads itself (Tavily allows keeping source URLs, and
   data fetched directly from a website is not Tavily output); it does not keep Tavily's responses;
 - searches send the maker and the public model name of the device being checked to Tavily. Names that could be
   personal (Bluetooth names, renamed devices, anything that looks like a serial) are never sent.
'@
$answer = Read-Host 'Type I ACCEPT to accept Tavily''s terms and continue'
if ($answer -cne 'I ACCEPT') { Write-Host 'Not accepted; nothing was changed.'; return }
$key = Read-Host 'Paste your Tavily API key (input hidden)' -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($key))
if ($plain -notmatch '^tvly-[A-Za-z0-9_-]{10,200}$') { throw 'That does not look like a Tavily key (tvly-...).' }
[void][IO.Directory]::CreateDirectory($dir)
$settings = [ordered]@{ schemaVersion = 1; Provider = 'Tavily'; TermsAccepted = $true; TermsCheckedAt = [datetime]::UtcNow.ToString('o'); ProtectedKey = (ConvertFrom-SecureString $key) }
$tmp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
[IO.File]::WriteAllText($tmp, ($settings | ConvertTo-Json)); if ([IO.File]::Exists($path)) { [IO.File]::Replace($tmp, $path, [NullString]::Value) } else { [IO.File]::Move($tmp, $path) }
Write-Host 'Web search turned on for this Windows user. Use a device''s "Check online" to look for its official page.'
