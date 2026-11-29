# CLAUDE (Phase 1 item 4, G17-G19, G22-G23): remembered sources, official-page discovery and recovery.
# - Every official page a check actually read is remembered per maker/model/scope (Tavily's guidance permits
#   keeping URLs and data DeviceWatch fetches from the maker's site itself; search responses are never stored).
# - Remembered pages are re-read live; repeated failure triggers discovery of a replacement (source recovery).
# - Discovered pages go through release extraction and deterministic verification before any claim.
# - Only public model labels reach a search provider; user-defined or identifying names never do.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceRegistry.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Discovery.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SearchTavily.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ReleaseFacts.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Knowledge.psm1')   # G38: one rejected-source list for both stores
$script:ProfileMaker = @{ RME = 'RME'; FaderPort = 'PreSonus'; StreamDeck = 'Elgato'; Jabra = 'Jabra'; Axiom = 'M-Audio'; TeVirtualMIDI = 'teVirtualMIDI'; 'ASUS board' = 'ASUS' }
$script:KnownMakers = @('NVIDIA', 'ASUS', 'Samsung', 'RME', 'PreSonus', 'Elgato', 'Jabra', 'M-Audio', 'teVirtualMIDI')
$script:MaxPageBytes = 8000000
function Get-DWDefaultRegistryPath { Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\sources.json' }
function Get-DWSourceScope([string]$Scope) { switch ($Scope) { 'Driver' { 'Driver' } 'Firmware' { 'Firmware' } 'MakerApp' { 'MakerApp' } default { 'Support' } } }
function Test-DWSearchSafeLabel {
    # G23: a label may leave the PC only if it looks like a public product name: no possessives, e-mail,
    # addresses, GUIDs, long hex or digit runs (serials), and not a Windows placeholder.
    param([string]$Label)
    $t = (([string]$Label) -replace '\s+', ' ').Trim()
    if ($t -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._()+-]{1,79}$') { return $false }
    if ($t -match "(?i)'s\b|@|\b[0-9A-F]{8,}\b|\d{7,}|[0-9A-F]{2}([:-][0-9A-F]{2}){3,}|\{|\b(my|mine|home|office|living|bedroom|kitchen|desk|desktop|phone|laptop|pc)\b") { return $false }
    if ($t -match '(?i)^(generic|unknown|usb (input|composite)|hid-compliant|standard|high definition audio device|audio endpoint|port|device)\b') { return $false }
    return ($t -match '[A-Za-z]' -and $t -match '\d|[A-Z]{2,}')
}
function Get-DWSourceModel([string[]]$Names) {
    foreach ($n in $Names) { $t = (([string]$n) -replace '\s+', ' ').Trim(); if (Test-DWSearchSafeLabel $t) { return $t } }
    return ''
}
function Save-DeviceWatchUsedSource {
    [CmdletBinding()]
    param($Finding, [string[]]$Names, [string]$RegistryPath = (Get-DWDefaultRegistryPath))
    if ($null -eq $Finding -or -not $script:ProfileMaker.ContainsKey([string]$Finding.Product)) { return $false }
    $maker = $script:ProfileMaker[[string]$Finding.Product]; $model = Get-DWSourceModel $Names; $url = [string]$Finding.SourceUrl
    if (-not $model -or -not (Test-DWOfficialSource $maker $url)) { return $false }
    # Only a page the publisher check actually read and parsed counts as used.
    if ([string]$Finding.Reason -match '(?i)lookup unavailable|malformed|could not be identified|did not (?:show|contain)') { return $false }
    $entry = [pscustomobject]@{ Maker = $maker; Model = $model; Scope = (Get-DWSourceScope ([string]$Finding.Scope)); Url = $url; Recipe = ('maker-' + ([string]$Finding.Product -replace '[^A-Za-z0-9_-]', '')); VerifiedAt = [datetimeoffset]::UtcNow.ToString('o'); ConfirmedBy = 'auto'; Failures = 0 }
    try {
        $key = Get-DWSourceKey $entry.Maker $entry.Model $entry.Scope
        Update-DWSourceRegistry -Path $RegistryPath -Mutate ({ param($records) if ($records.ContainsKey($key) -and $records[$key].Url -eq $entry.Url) { $entry.ConfirmedBy = $records[$key].ConfirmedBy }; $records[$key] = $entry }.GetNewClosure()) | Out-Null
        return $true
    } catch { return $false }
}
function Get-DeviceWatchRememberedSource {
    [CmdletBinding()]
    param([string]$Product, [string[]]$Names, [string]$Scope, [string]$RegistryPath = (Get-DWDefaultRegistryPath))
    $maker = if ($script:ProfileMaker.ContainsKey($Product)) { $script:ProfileMaker[$Product] } else { $Product }
    $model = Get-DWSourceModel $Names; if (-not $model) { return $null }
    try { $key = Get-DWSourceKey $maker $model (Get-DWSourceScope $Scope) } catch { return $null }
    $state = Read-DWSourceRegistry $RegistryPath
    if ($state.Records.ContainsKey($key)) { return $state.Records[$key] } else { return $null }
}
function Get-DWSearchSettingsPath { Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\search-settings.json' }
function Get-DeviceWatchSearchProvider {
    # Off unless the user has run tools/Set-DeviceWatchSearchKey.ps1: own Tavily key (DPAPI-protected for this
    # Windows user) and an explicit record that they accepted Tavily's terms.
    [CmdletBinding()]
    param([string]$SettingsPath = (Get-DWSearchSettingsPath))
    # Replay: web search answers come only from the recording (result addresses), never from a live service.
    if (Test-DWTapeReplay) { if (Test-DWTapeHasKind 'search') { return (New-DWSearchProvider 'Tavily-replay' { param($q) $r = Invoke-DWTapePoint -Kind 'search' -Key $q -Live { param($a) throw 'not replayed' }; foreach ($hit in @($r.results) | Select-Object -First 5) { [pscustomobject]@{ Url = [string]$hit.url; Title = '' } } }) }; return $null }
    try {
        if (-not [IO.File]::Exists($SettingsPath)) { return $null }
        $s = [IO.File]::ReadAllText($SettingsPath) | ConvertFrom-Json
        if ($s.schemaVersion -ne 1 -or [string]$s.Provider -ne 'Tavily' -or $s.TermsAccepted -ne $true) { return $null }
        $secure = ConvertTo-SecureString ([string]$s.ProtectedKey)
        $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
        return New-DWTavilySearchProvider -ApiKey $key -TermsApproved -SessionLimit 20
    } catch { return $null }
}
function Invoke-DWPublicFetch {
    # -Allow (optional): the caller's own official-domain check for every hop, used for makers known only to the
    # knowledge engine. Without it, the 0.6 registry domains apply.
    param([string]$Url, [string]$Maker, [datetime]$DeadlineUtc = [datetime]::UtcNow.AddSeconds(20), [int]$MaxBytes = $script:MaxPageBytes, [scriptblock]$Allow = $null)
    # Workstream B: a fetched official page (final address + text) is one recorded input. Domain checks still run first.
    if ($Allow) { if (-not (& $Allow $Url)) { return $null } } elseif (-not (Test-DWOfficialSource $Maker $Url)) { return $null }
    $a = @{ Url = $Url; Maker = $Maker; DeadlineUtc = $DeadlineUtc; MaxBytes = $MaxBytes }; if ($Allow) { $a.Allow = $Allow }
    Invoke-DWTapePoint -Kind 'http-page' -Key $Url -Argument $a -Live { param($a) Invoke-DWPublicFetchLive @a }
}
function Invoke-DWPublicFetchLive {
    # G22: each redirect hop is checked against the maker's official domains BEFORE it is requested (at most 3);
    # the body is streamed with a hard byte limit and an overall deadline; the final address is returned.
    param([string]$Url, [string]$Maker, [datetime]$DeadlineUtc = [datetime]::UtcNow.AddSeconds(20), [int]$MaxBytes = $script:MaxPageBytes, [scriptblock]$Allow = $null)
    $u = $Url
    for ($hop = 0; $hop -le 3; $hop++) {
        # The first address was checked by the caller; a redirect elsewhere is refused and said so (programme: specific reasons).
        if ($Allow) { if (-not (& $Allow $u)) { if ($hop -gt 0) { throw 'the site redirected to an address outside the maker''s official domains' }; return $null } } elseif (-not (Test-DWOfficialSource $Maker $u)) { return $null }
        $left = [int]($DeadlineUtc - [datetime]::UtcNow).TotalMilliseconds; if ($left -le 0) { return $null }
        $q = [Net.HttpWebRequest]::Create($u); $q.AllowAutoRedirect = $false; $q.Timeout = [Math]::Min(15000, $left); $q.ReadWriteTimeout = [Math]::Min(15000, $left); $q.UserAgent = 'DeviceWatch'
        $q.AutomaticDecompression = [Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
        $r = $null
        try {
            try { $r = $q.GetResponse() } catch [Net.WebException] { $r = $_.Exception.Response; if ($null -eq $r) { throw } }
            $code = [int]$r.StatusCode
            if ($code -ge 300 -and $code -lt 400) { $loc = [string]$r.Headers['Location']; if (-not $loc) { return $null }; $u = ([Uri]::new([Uri]$u, $loc)).AbsoluteUri; continue }
            if ($code -ne 200 -or $r.ContentLength -gt $MaxBytes) { if ($Allow) { throw $(if ($code -ne 200) { 'the site answered HTTP ' + $code + ' to an automated request' } else { 'the page is larger than DeviceWatch reads' }) }; return $null }
            $stream = $r.GetResponseStream(); $ms = New-Object IO.MemoryStream; $buf = New-Object byte[] 65536
            try {
                while (($n = $stream.Read($buf, 0, $buf.Length)) -gt 0) {
                    if ($ms.Length + $n -gt $MaxBytes -or [datetime]::UtcNow -ge $DeadlineUtc) { return $null }
                    $ms.Write($buf, 0, $n)
                }
                return [pscustomobject]@{ Url = $u; Content = [Text.Encoding]::UTF8.GetString($ms.ToArray()) }
            } finally { $stream.Dispose(); $ms.Dispose() }
        } finally { if ($null -ne $r) { $r.Close() } }
    }
    return $null
}
function Find-DeviceWatchOfficialRelease {
    # Discovery (remembered page -> known pages -> optional search), then release extraction and the
    # deterministic verdict. The page is remembered automatically once it is verified to name the model and
    # carry a readable Windows release.
    [CmdletBinding()]
    param([string]$Maker, [string]$Model, [ValidateSet('Driver', 'Firmware', 'MakerApp', 'Support')][string]$Scope = 'Driver', [string]$Installed = '', [string[]]$KnownUrls = @(), $SearchProvider = $null, [scriptblock]$Fetcher = $null, [string]$RegistryPath = (Get-DWDefaultRegistryPath), [datetime]$DeadlineUtc = [datetime]::UtcNow.AddSeconds(30), [int]$WindowsBuild = 0, [string]$Architecture = '', [bool]$LabelTrusted = $false, [string[]]$HardwareIds = @())
    # G28: only a label with trusted provenance (maker-provided) may be sent to a search provider. Remembered and
    # known official pages are still read for any safe label, because nothing leaves for a third party.
    $searchNote = ''
    if ($null -ne $SearchProvider -and -not $LabelTrusted) { $SearchProvider = $null; $searchNote = ' This name was not provided by the maker, so it is not sent to web search.' }
    $none = [pscustomobject]@{ Product = $Maker; Scope = $Scope; Installed = $Installed; Published = ''; Result = 'CantCheck'; Evidence = 'Unavailable'; Reason = ''; SourceUrl = ''; SourceDate = ''; UpdateMethod = 'Open the official page.'; OfficialMaker = $Maker; Record = $null; SearchUsed = $false; Found = $false }
    if (-not (Test-DWSearchSafeLabel $Model)) { $none.Reason = 'This device''s name is not a public model name, so DeviceWatch does not look it up online.'; return $none }
    if (-not $Fetcher) { $Fetcher = { param($u, $m) Invoke-DWPublicFetch -Url $u -Maker $m -DeadlineUtc $DeadlineUtc }.GetNewClosure() }
    $extract = { param($page, $model, $scope) [pscustomobject]@{ Releases = @(Get-DWReleaseFacts -Html ([string]$page.Content) -Model $model -Scope $scope) } }
    $verify = { param($facts, $model, $scope) $use = @($facts.Releases | Where-Object { $_.Windows -and -not $_.Beta -and $_.ScopeMatch }); [pscustomobject]@{ IdentityConfirmed = (@($facts.Releases).Count -gt 0); ExtractionConfirmed = ($use.Count -gt 0); Recipe = 'generic-release-v1' } }
    # G29: pages the user marked "Wrong page" for this model are never fetched or remembered again.
    $excluded = @(); try { $k = Get-DWSourceKey $Maker $Model $Scope; $ex = (Read-DWSourceRegistry $RegistryPath).Exclusions; if ($ex.ContainsKey($k)) { $excluded = @($ex[$k].Keys) } } catch {}
    try { $excluded += @(Get-DWKnowledgeRejectedUrls -MakerId $Maker -Model $Model -Scope $Scope -Path (Get-DWKnowledgePathFor $RegistryPath)) } catch {}
    try { $d = Invoke-DWSourceDiscovery -Maker $Maker -Model $Model -Scope $Scope -KnownUrls $KnownUrls -SearchProvider $SearchProvider -Fetcher $Fetcher -Extractor $extract -Verifier $verify -RegistryPath $RegistryPath -ExcludedUrls $excluded }
    catch { $none.Reason = 'This maker or model label is not supported for source discovery.'; return $none }
    if (-not $d.Found) { $none.Reason = ([string]$d.Reason + $searchNote).Trim(); $none.SearchUsed = [bool]$d.SearchUsed; return $none }
    $v = Resolve-DWReleaseVerdict -Facts @($d.Facts.Releases) -Installed $Installed -Scope $Scope -Maker $Maker -Url ([string]$d.Url) -WindowsBuild $WindowsBuild -Architecture $Architecture -Model $Model -Rule (Get-DWCompatibilityRule -Url ([string]$d.Url) -Model $Model -Scope $Scope) -HardwareIds $HardwareIds
    $v | Add-Member NoteProperty OfficialMaker $Maker -Force
    $v | Add-Member NoteProperty Record $(if ($d.PSObject.Properties['Record']) { $d.Record } else { $null }) -Force
    $v | Add-Member NoteProperty SearchUsed ([bool]$d.SearchUsed) -Force
    $v | Add-Member NoteProperty Found $true -Force
    if ($d.SearchUsed) { $v.Reason = ([string]$v.Reason + ' Found through web search and remembered for next time.').Trim() }
    return $v
}
function Invoke-DeviceWatchSourceRecovery {
    # G19: the dedicated publisher check failed. Re-read the remembered page live; if it keeps failing, discovery
    # looks for a replacement. Without a verified answer the original "unable to verify" stands, with the last
    # working page linked.
    [CmdletBinding()]
    param($Finding, [string[]]$Names, [string]$Installed = '', $SearchProvider = $null, [scriptblock]$Fetcher = $null, [string]$RegistryPath = (Get-DWDefaultRegistryPath), [datetime]$DeadlineUtc = [datetime]::UtcNow.AddSeconds(30), [int]$WindowsBuild = 0, [string]$Architecture = '', [string]$TrustedLabel = '')
    if ($null -eq $Finding -or [string]$Finding.Result -ne 'CantCheck' -or [string]$Finding.Reason -notmatch '(?i)lookup unavailable|malformed') { return $Finding }
    if (-not $script:ProfileMaker.ContainsKey([string]$Finding.Product)) { return $Finding }
    $maker = $script:ProfileMaker[[string]$Finding.Product]; $model = Get-DWSourceModel $Names; if (-not $model) { return $Finding }
    $saved = Get-DeviceWatchRememberedSource -Product ([string]$Finding.Product) -Names $Names -Scope ([string]$Finding.Scope) -RegistryPath $RegistryPath
    $scope = Get-DWSourceScope ([string]$Finding.Scope)
    $r = Find-DeviceWatchOfficialRelease -Maker $maker -Model $model -Scope $scope -Installed $Installed -KnownUrls @([string]$Finding.SourceUrl) -SearchProvider $SearchProvider -Fetcher $Fetcher -RegistryPath $RegistryPath -DeadlineUtc $DeadlineUtc -WindowsBuild $WindowsBuild -Architecture $Architecture -LabelTrusted ([bool]$TrustedLabel -and $TrustedLabel -eq $model)
    if ($r.Found -and ($r.Result -ne 'CantCheck' -or $r.Evidence -eq 'Possible')) { $r.Product = $Finding.Product; $r.Reason = ('The usual publisher check failed; ' + $r.Reason).Trim(); return $r }
    if ($null -ne $saved) {
        $Finding.SourceUrl = [string]$saved.Url
        $Finding.Reason = ([string]$Finding.Reason + ' The official page that answered last time (' + ([datetimeoffset]::Parse($saved.VerifiedAt)).ToString('yyyy-MM-dd') + ') is linked below.').Trim()
    }
    return $Finding
}
function Get-DWKnowledgePathFor([string]$RegistryPath) { Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($RegistryPath))) 'knowledge.json' }
function Test-DeviceWatchRejectedSource {
    # G38: true when the user marked this page "Wrong page" for this maker, model and scope (either store).
    param([string]$Maker, [string]$MakerId = '', [string]$Model, [string]$Scope, [string]$Url, [string]$RegistryPath = (Get-DWDefaultRegistryPath))
    foreach ($id in @(@($MakerId, $Maker) | Where-Object { $_ } | Select-Object -Unique)) { try { if (Test-DWKnowledgeRejectedSource -MakerId $id -Model $Model -Scope $Scope -Url $Url -Path (Get-DWKnowledgePathFor $RegistryPath)) { return $true } } catch {} }
    try { $k = Get-DWSourceKey $Maker $Model $Scope; $ex = (Read-DWSourceRegistry $RegistryPath).Exclusions; if ($ex.ContainsKey($k) -and $ex[$k].ContainsKey($Url)) { return $true } } catch {}
    return $false
}
function Confirm-DeviceWatchSource {
    # Optional user confirmation or correction of a remembered page (never required).
    # G38: "Wrong page" is recorded in one rejected-source list that both the 0.6 registry path and the knowledge
    # engine honour; for 0.6 makers the registry exclusion is written as well.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Record, [switch]$Forget, [string]$RegistryPath = (Get-DWDefaultRegistryPath))
    $kp = Get-DWKnowledgePathFor $RegistryPath
    $engine = if ($Record.PSObject.Properties['Engine']) { [string]$Record.Engine } else { '' }
    if ($engine -eq 'knowledge') {
        $mid = [string]$Record.MakerId
        if ($Forget) { Add-DWKnowledgeRejectedSource -MakerId $mid -Model ([string]$Record.Model) -Scope ([string]$Record.Scope) -Url ([string]$Record.Url) -Path $kp; return }
        Remove-DWKnowledgeRejectedSource -MakerId $mid -Model ([string]$Record.Model) -Scope ([string]$Record.Scope) -Url ([string]$Record.Url) -Path $kp
        Add-DWSourceOutcome -MakerId $mid -Model ([string]$Record.Model) -Scope ([string]$Record.Scope) -Url ([string]$Record.Url) -Success $true -Path $kp; return
    }
    if ($Forget) { try { Add-DWKnowledgeRejectedSource -MakerId ([string]$Record.Maker) -Model ([string]$Record.Model) -Scope ([string]$Record.Scope) -Url ([string]$Record.Url) -Path $kp } catch {} }
    else { try { Remove-DWKnowledgeRejectedSource -MakerId ([string]$Record.Maker) -Model ([string]$Record.Model) -Scope ([string]$Record.Scope) -Url ([string]$Record.Url) -Path $kp } catch {} }
    $key = Get-DWSourceKey $Record.Maker $Record.Model $Record.Scope
    $ex = [pscustomobject]@{ Maker = [string]$Record.Maker; Model = [string]$Record.Model; Scope = [string]$Record.Scope; Url = [string]$Record.Url }
    if ($Forget) {
        # G29: forget it AND exclude this exact page for this model/scope, so the next search cannot bring it back.
        Update-DWSourceRegistry -Path $RegistryPath -Mutate ({ param($records, $exclusions) [void]$records.Remove($key); if (-not $exclusions.ContainsKey($key)) { $exclusions[$key] = @{} }; $exclusions[$key][$ex.Url] = $ex }.GetNewClosure()) | Out-Null; return
    }
    $entry = [pscustomobject]@{ Maker = $Record.Maker; Model = $Record.Model; Scope = $Record.Scope; Url = $Record.Url; Recipe = $Record.Recipe; VerifiedAt = [datetimeoffset]::UtcNow.ToString('o'); ConfirmedBy = 'user'; Failures = 0 }
    Update-DWSourceRegistry -Path $RegistryPath -Mutate ({ param($records, $exclusions) $records[$key] = $entry; if ($exclusions.ContainsKey($key)) { [void]$exclusions[$key].Remove($ex.Url) } }.GetNewClosure()) | Out-Null
}
function Get-DeviceWatchDiscoveryMaker([string]$Provider) {
    @($script:KnownMakers | Where-Object { $Provider -match ('^(?i)' + [regex]::Escape($_) + '\b') } | Select-Object -First 1)
}
Export-ModuleMember -Function Test-DeviceWatchRejectedSource, Save-DeviceWatchUsedSource, Get-DeviceWatchRememberedSource, Get-DeviceWatchSearchProvider, Find-DeviceWatchOfficialRelease, Invoke-DeviceWatchSourceRecovery, Confirm-DeviceWatchSource, Test-DWSearchSafeLabel, Get-DeviceWatchDiscoveryMaker, Invoke-DWPublicFetch
