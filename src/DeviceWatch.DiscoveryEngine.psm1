# Workstream C: universal device discovery. For a device no dedicated provider answered, the engine walks:
#   1. dedicated provider (already run by the pipeline before this engine is asked)
#   2. previously verified source (learned knowledge, by reliability)
#   3. built-in manufacturer knowledge (reviewed page templates per product family)
#   4. official product lookup (the maker's own site search, when built-in knowledge describes it)
#   5. official support indexes and sitemaps
#   6. optional external web search (own key; off by default)
#   7. optional AI-assisted investigation (off by default)
# and stops at the first official page that names the exact model and yields a readable release. Every page is
# fetched live from the maker's official domain (each redirect checked first), so a remembered method never stands
# in for a current result. Whatever the step, the answer goes through the evidence engine: generic, learned,
# search and AI readings are "Possible" at most. Successful methods are remembered and reused automatically.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Knowledge.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Evidence.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ReleaseFacts.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceMemory.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.AI.psm1')
$script:MaxCandidates = 6
function Get-DWDE($o, [string]$n, $d = $null) { if ($null -ne $o) { if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($n) -and $null -ne $o[$n]) { return $o[$n] }; return $d }; $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function ConvertTo-DWComparable([string]$t) { $v = $null; if ($t -match '^\d{1,9}(\.\d{1,9}){1,3}$' -and [version]::TryParse($t, [ref]$v)) { return $v }; return $null }
function Compare-DWDiscoveredVersion([string]$MakerId, [string]$Scope, [string]$Installed, [string]$Published) {
    # -1 installed older, 0 same, 1 installed newer, -99 not comparable (never guessed).
    if (-not $Installed -or -not $Published) { return -99 }
    $conv = Get-DWVersionConvention $MakerId $Scope
    if ($null -ne $conv) { $c = Compare-DWVersionByConvention $conv $Installed $Published; if ($null -eq $c) { return -99 }; return [int]$c }
    $a = ConvertTo-DWComparable $Installed; $b = ConvertTo-DWComparable $Published
    if ($null -eq $a -or $null -eq $b) { return -99 }
    # Different numbering schemes (part count or major far apart) are not compared.
    if (@($Installed.Split('.')).Count -ne @($Published.Split('.')).Count -or [Math]::Abs($a.Major - $b.Major) -gt 2) { return -99 }
    return [Math]::Sign($a.CompareTo($b))
}
function Get-DWSitemapCandidates {
    # Step 5: the maker's sitemap (or sitemap index, up to three child maps that look like product/support maps),
    # filtered to addresses whose path names the model.
    param($Maker, [string]$Model, [string]$Scope, [scriptblock]$Fetch, [int]$Limit = 3)
    $slug = ($Model.ToLowerInvariant() -replace '[^a-z0-9]', '')
    if ($slug.Length -lt 3) { return @() }
    $found = New-Object 'System.Collections.Generic.List[string]'
    $queue = New-Object 'System.Collections.Generic.Queue[string]'
    foreach ($u in @(Get-DWSupportIndexUrls $Maker)) { $queue.Enqueue([string]$u) }
    $maps = 0
    while ($queue.Count -and $maps -lt 4) {
        $u = $queue.Dequeue(); $maps++
        $page = $null; try { $page = & $Fetch $u } catch {}
        if ($null -eq $page -or -not $page.Content) { continue }
        $locs = @([regex]::Matches([string]$page.Content, '(?is)<loc>\s*([^<\s]+)\s*</loc>') | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups[1].Value) } | Select-Object -First 50000)
        if ($page.Content -match '(?i)<sitemapindex') {
            foreach ($child in @($locs | Sort-Object { if ($_ -match '(?i)support|product|download|driver') { 0 } else { 1 } } | Select-Object -First 3)) { if (Test-DWKnowledgeOfficialUrl $Maker $child) { $queue.Enqueue($child) } }
            continue
        }
        $scopeRx = switch ($Scope) { 'Firmware' { '(?i)firmware|download|driver|support' } 'MakerApp' { '(?i)software|download|app|support' } default { '(?i)driver|download|support' } }
        foreach ($l in @($locs | Where-Object { (($_ -replace '^https?://[^/]+', '').ToLowerInvariant() -replace '[^a-z0-9]', '').Contains($slug) } | Sort-Object { if ($_ -match $scopeRx) { 0 } else { 1 } })) {
            if ((Test-DWKnowledgeOfficialUrl $Maker $l) -and -not $found.Contains($l)) { $found.Add($l) }
            if ($found.Count -ge $Limit) { break }
        }
        if ($found.Count -ge $Limit) { break }
    }
    @($found.ToArray())
}
function Read-DWCandidatePage {
    # Reads one official page and turns what it says into evidence. Returns $null when the page does not name the model.
    param($Maker, [string]$Model, [string]$Scope, [string]$Installed, $Page, [string]$Kind, $Context, [string[]]$HardwareIds = @())
    $html = [string]$Page.Content
    $text = ConvertTo-DWPlainText $html
    # G36: the page must name this exact model (not a longer model or a variant such as "Pro" or "X").
    $modelRx = New-Object regex (Get-DWAnchorRegex $Model)
    $modelHits = @($modelRx.Matches($text))
    if (-not $modelHits.Count) { return $null }
    $facts = @(Get-DWReleaseFacts -Html $html -Model $Model -Scope $Scope)
    $conv = Get-DWVersionConvention $Maker.Id $Scope
    $usable = @($facts | Where-Object { $_.Windows -and -not $_.OtherOsOnly -and $_.ScopeMatch })
    if ($null -ne $conv) {
        # A maker convention (e.g. Dell monitor firmware M3T105) is read directly next to the model.
        $rx = '(?<![A-Za-z0-9])(' + ([string]$conv.Pattern).Trim('^', '$') + ')(?![A-Za-z0-9])'
        $win = ''
        $tokens = New-Object 'System.Collections.Generic.List[string]'
        foreach ($hm in $modelHits) { $i = $hm.Index; $w = $text.Substring($i, [Math]::Min(700, $text.Length - $i)); foreach ($m in [regex]::Matches($w, $rx)) { if (-not $tokens.Contains($m.Groups[1].Value)) { $tokens.Add($m.Groups[1].Value) } }; $win += ' ' + $w }
        if ($tokens.Count) {
            $best = @($tokens.ToArray() | Sort-Object { [int][regex]::Match($_, [string]$conv.Numeric).Value } -Descending)[0]
            $prefixes = @($tokens.ToArray() | ForEach-Object { [regex]::Match($_, [string]$conv.Prefix).Value } | Select-Object -Unique)
            $usable = @([pscustomobject]@{ Version = $best; Date = ''; Windows = [bool]($win -match '(?i)\bWindows\b'); WindowsVersions = @([regex]::Matches($win, '(?i)\bWin(?:dows)?\s?(1[01])\b') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique); Architectures = @(); OtherOsOnly = $false; Beta = [bool]($win -match '(?i)\bbeta\b'); ScopeMatch = [bool]($win -match '(?i)firmware'); Block = 0; Prefixes = $prefixes })
        }
    }
    $via = 'generic'
    if (-not @($usable).Count) {
        # Learned reading methods for this host (validated rules only).
        $hostName = ''; try { $hostName = ([uri][string]$Page.Url).Host } catch {}
        foreach ($r in @(Get-DWActiveRules -MakerId $Maker.Id -HostName $hostName -Scope $Scope -Path $Context.KnowledgePath)) {
            $v = Invoke-DWExtractionRule -Rule $r -Html $html -Anchor $Model
            if ($v) { $usable = @([pscustomobject]@{ Version = $v; Date = ''; Windows = $true; WindowsVersions = @(); Architectures = @(); OtherOsOnly = $false; Beta = $false; ScopeMatch = $true; Block = 0 }); $via = 'learned:' + $r.Id; break }
        }
    }
    $winNeeded = if ($Context.WindowsBuild -ge 22000) { '11' } elseif ($Context.WindowsBuild -ge 10240) { '10' } else { '' }
    $arch = ([string]$Context.Architecture).ToUpperInvariant()
    $tops = @($usable | Group-Object Block | ForEach-Object { @($_.Group | Sort-Object { $v = ConvertTo-DWComparable $_.Version; if ($v) { $v } else { [version]'0.0' } } -Descending)[0].Version } | Select-Object -Unique)
    $best = if ($usable.Count) { @($usable | Where-Object { $_.Version -eq @($tops)[0] })[0] } else { $null }
    if ($tops.Count -gt 1 -and $null -eq $conv) { $best = @($usable | Sort-Object { $v = ConvertTo-DWComparable $_.Version; if ($v) { $v } else { [version]'0.0' } } -Descending)[0] }
    $published = if ($best) { [string]$best.Version } else { '' }
    $conflicts = @(); if ($tops.Count -gt 1) { $conflicts += ('the page lists different versions next to this model: ' + ((@($tops) | Select-Object -First 3) -join ', ')) }
    if ($best -and $best.PSObject.Properties['Prefixes'] -and @($best.Prefixes).Count -gt 1) { $conflicts += 'firmware for more than one hardware platform is listed' }
    $osState = if (-not $best) { 'Unstated' } elseif ($winNeeded -and @($best.WindowsVersions) -contains $winNeeded) { 'Stated' } elseif (@($best.WindowsVersions).Count) { 'Conflict' } else { 'Unstated' }
    $archState = if (-not $best) { 'Unstated' } elseif ($arch -and @($best.Architectures) -contains $arch) { 'Stated' } elseif (@($best.Architectures).Count) { 'Conflict' } else { 'Unstated' }
    $kindEff = if ($via -like 'learned:*') { 'LearnedRule' } else { $Kind }
    $rule = Get-DWCompatibilityRule -Url ([string]$Page.Url) -Model $Model -Scope $Scope
    if ($null -ne $rule -and $kindEff -eq 'GenericPage' -and $Maker.Source -eq 'builtin') { $kindEff = 'ReviewedRule' }
    $cmp = Compare-DWDiscoveredVersion $Maker.Id $Scope $Installed $published
    $ev = New-DWEvidence -SourceKind $kindEff -SourceUrl ([string]$Page.Url) -OfficialSource $true -Maker $Maker.Name -Product $Model -Identity 'Exact' -HardwareIds $(if ($HardwareIds.Count) { 'NotChecked' } else { 'NotChecked' }) `
        -Revision $(if ($null -ne $rule) { 'Ok' } else { 'Unknown' }) -Os $osState -Architecture $archState -Scope $Scope -ScopeMatches ([bool]($best -and $best.ScopeMatch)) -Installed $Installed -Published $published -Comparison $cmp `
        -Channel $(if (-not $best) { 'Unknown' } elseif ($best.Beta) { 'PreRelease' } else { 'Stable' }) -ReleaseDate $(if ($best) { [string]$best.Date } else { '' }) -Conflicts $conflicts `
        -Note $(if ($Maker.Source -ne 'builtin') { 'This maker is not in DeviceWatch''s reviewed knowledge; its site was identified automatically.' } else { '' })
    $verdict = Resolve-DWEvidenceVerdict $ev
    [pscustomobject]@{ Url = [string]$Page.Url; Evidence = $ev; Verdict = $verdict; Via = $via; Published = $published; Html = $html }
}
function Invoke-DeviceWatchDiscovery {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Maker, [Parameter(Mandatory = $true)][string]$Model, [ValidateSet('Driver', 'Firmware', 'MakerApp', 'Support')][string]$Scope = 'Driver', [string]$Installed = '', [bool]$LabelTrusted = $false, [string[]]$HardwareIds = @(), $Context = $null)
    if ($null -eq $Context) { $Context = [pscustomobject]@{} }
    $ctx = [pscustomobject]@{
        KnowledgePath = [string](Get-DWDE $Context 'KnowledgePath' (Get-DWKnowledgePath)); RegistryPath = ''; SearchProvider = (Get-DWDE $Context 'SearchProvider' $null); AiProvider = (Get-DWDE $Context 'AiProvider' $null)
        DeadlineUtc = [datetime](Get-DWDE $Context 'DeadlineUtc' ([datetime]::UtcNow.AddSeconds(45))); ProgressState = (Get-DWDE $Context 'ProgressState' $null); Budget = (Get-DWDE $Context 'Budget' $null); WindowsBuild = [int](Get-DWDE $Context 'WindowsBuild' 0); Architecture = [string](Get-DWDE $Context 'Architecture' ''); Fetcher = (Get-DWDE $Context 'Fetcher' $null)
    }
    # G40: optional services share the scan's overall deadline, cancellation and request budget.
    if ($null -eq $ctx.Budget) { $ctx.Budget = [hashtable]::Synchronized(@{ Search = 3; Ai = 4 }) }
    $stop = { if ($null -ne $ctx.ProgressState -and $ctx.ProgressState.ContainsKey('CancelRequested') -and [bool]$ctx.ProgressState.CancelRequested) { 'the check was cancelled' } elseif ([datetime]::UtcNow -ge $ctx.DeadlineUtc) { 'the time budget was used up' } else { '' } }
    $left = { [int][Math]::Floor(($ctx.DeadlineUtc - [datetime]::UtcNow).TotalSeconds) }
    $spend = { param([string]$What) $why = & $stop; if ($why) { return $why }; if ((& $left) -lt 3) { return 'too little of the time budget was left' }; if ([int]$ctx.Budget[$What] -le 0) { return ('the ' + $(if ($What -eq 'Ai') { 'AI assistance' } else { 'web search' }) + ' request budget for this scan was used up') }; $ctx.Budget[$What] = [int]$ctx.Budget[$What] - 1; return '' }
    $ctx.RegistryPath = Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($ctx.KnowledgePath))) 'sources.json'
    $steps = New-Object 'System.Collections.Generic.List[object]'
    $out = [pscustomobject]@{ Found = $false; Result = 'CantCheck'; Evidence = 'Unavailable'; EvidenceKind = ''; Published = ''; Reason = ''; SourceUrl = ''; Step = ''; Steps = $null; SearchUsed = $false; AiUsed = $false; Learned = '' }
    if (-not (Test-DWSearchSafeLabel $Model)) { $out.Reason = 'This device''s name is not a public model name, so DeviceWatch does not look it up online.'; $out.Steps = @(); return $out }
    $why0 = & $stop; if ($why0) { $out.Reason = 'Unable to verify: ' + $why0 + ' before the maker''s site was checked.'; $out.Steps = @(); return $out }
    $allow = { param($u) Test-DWKnowledgeOfficialUrl $Maker $u }
    $fetch = if ($ctx.Fetcher) { $ctx.Fetcher } else { { param($u) Invoke-DWPublicFetch -Url $u -Maker '' -Allow $allow -DeadlineUtc $ctx.DeadlineUtc } }
    $tried = @{}; $failures = New-Object 'System.Collections.Generic.List[string]'
    $try = {
        param([string]$Step, [string[]]$Urls, [string]$Kind)
        foreach ($u in @($Urls | Select-Object -First $script:MaxCandidates)) {
            $why = & $stop; if ($why) { $failures.Add($why); return $null }
            if (-not $u -or $tried.ContainsKey($u)) { continue }; $tried[$u] = $true
            # G38: a page the user marked "Wrong page" for this model and scope is never fetched again.
            if (Test-DeviceWatchRejectedSource -Maker $Maker.Name -MakerId $Maker.Id -Model $Model -Scope $Scope -Url $u -RegistryPath $ctx.RegistryPath) { $steps.Add([pscustomobject]@{ Step = $Step; Url = $u; Outcome = 'marked wrong page by the user' }); continue }
            if (-not (Test-DWKnowledgeOfficialUrl $Maker $u)) { $steps.Add([pscustomobject]@{ Step = $Step; Url = $u; Outcome = 'not an official page' }); continue }
            $page = $null
            try { $page = & $fetch $u } catch { $failures.Add(($Maker.Name + ' site: ' + ([string]$_.Exception.Message -replace '\s+', ' ').Substring(0, [Math]::Min(90, ([string]$_.Exception.Message).Length)))); $steps.Add([pscustomobject]@{ Step = $Step; Url = $u; Outcome = 'fetch failed' }); continue }
            if ($null -eq $page -or -not $page.Content) { $steps.Add([pscustomobject]@{ Step = $Step; Url = $u; Outcome = 'no page' }); $failures.Add($Maker.Name + ' site did not return the page'); continue }
            $read = Read-DWCandidatePage -Maker $Maker -Model $Model -Scope $Scope -Installed $Installed -Page $page -Kind $Kind -Context $ctx -HardwareIds $HardwareIds
            if ($null -eq $read) { $steps.Add([pscustomobject]@{ Step = $Step; Url = [string]$page.Url; Outcome = 'does not name the model' }); continue }
            $steps.Add([pscustomobject]@{ Step = $Step; Url = [string]$page.Url; Outcome = $(if ($read.Published) { 'release read' } else { 'model named, no release read' }) })
            return $read
        }
        return $null
    }
    $hit = $null; $first = $null
    # 2. Previously verified sources, most reliable first (re-read live).
    $known = @((Read-DWLearnedKnowledge $ctx.KnowledgePath).Doc.sources | Where-Object { $_.MakerId -eq $Maker.Id -and $_.Model -eq $Model -and $_.Scope -eq $Scope -and (Get-DWSourceReliability $_) -ge 0.5 } | Sort-Object { Get-DWSourceReliability $_ } -Descending | ForEach-Object { [string]$_.Url })
    if ($known.Count) {
        $hit = & $try 'verified source' $known 'GenericPage'
        if ($hit) { $out.Step = 'verified source' }
        # A remembered page that no longer answers loses reliability, so a changed address is rediscovered.
        foreach ($k in @($known)) { if (-not $hit -or $hit.Url -ne $k) { if (@($steps | Where-Object { $_.Url -eq $k -and $_.Outcome -in @('no page', 'fetch failed', 'does not name the model') }).Count) { try { Add-DWSourceOutcome -MakerId $Maker.Id -Model $Model -Scope $Scope -Url $k -Success $false -Path $ctx.KnowledgePath } catch {} } } }
    }
    # 3. Built-in manufacturer knowledge.
    if (-not ($hit -and $hit.Published)) { $first = $hit; $c = @(Get-DWSupportPageCandidates $Maker $Model $Scope | ForEach-Object { $_.Url }); if ($c.Count) { $h = & $try 'built-in knowledge' $c 'GenericPage'; if ($h) { $hit = $h; $out.Step = 'built-in knowledge' } } }
    # 4. Official product lookup (the maker's own site search, when described by built-in knowledge).
    if (-not ($hit -and $hit.Published)) {
        $bk = Get-DWBuiltinKnowledge; $lookups = if ($bk.ContainsKey('ProductLookups')) { @($bk.ProductLookups) } else { @() }
        foreach ($lk in @($lookups | Where-Object { $null -ne $_ -and $_.Maker -eq $Maker.Id })) {
            $lu = ([string]$lk.Url).Replace('{model}', [uri]::EscapeDataString($Model))
            $lp = $null; try { if (Test-DWKnowledgeOfficialUrl $Maker $lu) { $lp = & $fetch $lu } } catch {}
            if ($null -ne $lp) { $links = @([regex]::Matches([string]$lp.Content, [string]$lk.LinkPattern) | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups['url'].Value) } | Select-Object -Unique -First 3); $h = & $try 'official product lookup' $links 'GenericPage'; if ($h) { $hit = $h; $out.Step = 'official product lookup' } }
        }
    }
    # 5. Official support indexes and sitemaps.
    if (-not ($hit -and $hit.Published)) { $c = @(Get-DWSitemapCandidates -Maker $Maker -Model $Model -Scope $Scope -Fetch $fetch); if ($c.Count) { $h = & $try 'official sitemap' $c 'GenericPage'; if ($h) { $hit = $h; $out.Step = 'official sitemap' } } }
    # 6. Optional web search (own key; only labels the maker itself reported).
    if (-not ($hit -and $hit.Published) -and $null -ne $ctx.SearchProvider -and $LabelTrusted) {
        $why = & $spend 'Search'
        if ($why) { $failures.Add('web search was not used: ' + $why); $steps.Add([pscustomobject]@{ Step = 'web search'; Url = ''; Outcome = ('skipped: ' + $why) }) }
        else {
            $out.SearchUsed = $true
            $q = ($Maker.Name + ' ' + $Model + ' ' + $Scope.ToLowerInvariant())
            $res = @(); $search = $ctx.SearchProvider.Search; try { $res = @(& $search $q ([Math]::Min(15, (& $left) - 1)) | Select-Object -First 5 | ForEach-Object { [string]$_.Url }) } catch { $failures.Add('web search unavailable') }
            $h = & $try 'web search' $res 'Search'; if ($h) { $hit = $h; $out.Step = 'web search' }
        }
    }
    # 7. Optional AI-assisted investigation: proposes pages and readings; both are checked deterministically.
    if (-not ($hit -and $hit.Published) -and $null -ne $ctx.AiProvider -and $LabelTrusted) {
        $out.AiUsed = $true
        try {
            $seed = if ($hit) { $hit } else { $null }
            if ($null -eq $seed) {
                $why = & $spend 'Ai'; if ($why) { throw ('AI assistance was not used: ' + $why) }
                $p = Invoke-DWAiInvestigation -Provider $ctx.AiProvider -Maker $Maker.Name -Model $Model -Scope $Scope -OfficialDomains @($Maker.Domains) -Task 'FindPages' -TimeoutSec ([Math]::Max(1, [Math]::Min(60, (& $left) - 1)))
                $seed = & $try 'AI-proposed page' @($p.Pages | Select-Object -First 3) 'AI'
            }
            if ($null -ne $seed -and -not $seed.Published) {
                $why = & $spend 'Ai'; if ($why) { throw ('AI assistance was not used: ' + $why) }
                $p2 = Invoke-DWAiInvestigation -Provider $ctx.AiProvider -Maker $Maker.Name -Model $Model -Scope $Scope -Task 'ReadRelease' -PageUrl $seed.Url -PageHtml $seed.Html -TimeoutSec ([Math]::Max(1, [Math]::Min(60, (& $left) - 1)))
                $why = Test-DWAiReleaseProposal -Proposal $p2 -PageHtml $seed.Html -Model $Model
                if (-not $why) {
                    $cmp = Compare-DWDiscoveredVersion $Maker.Id $Scope $Installed ([string]$p2.Version)
                    $ev = New-DWEvidence -SourceKind 'AI' -SourceUrl $seed.Url -OfficialSource $true -Maker $Maker.Name -Product $Model -Identity 'Exact' -Scope $Scope -ScopeMatches $true -Installed $Installed -Published ([string]$p2.Version) -Comparison $cmp -Channel $(if ($p2.Channel -eq 'stable') { 'Stable' } elseif ($p2.Channel -eq 'beta') { 'PreRelease' } else { 'Unknown' })
                    $seed = [pscustomobject]@{ Url = $seed.Url; Evidence = $ev; Verdict = (Resolve-DWEvidenceVerdict $ev); Via = 'ai'; Published = [string]$p2.Version; Html = $seed.Html }
                    # Learning: remember how this page shows releases, as a candidate rule that must validate on other pages.
                    $rule = New-DWExtractionRule -MakerId $Maker.Id -Scope $Scope -Url $seed.Url -Html $seed.Html -Anchor $Model -Version ([string]$p2.Version) -Origin 'ai'
                    try { $reg = Register-DWLearnedRule -Rule $rule -Positives @(@{ Html = $seed.Html; Anchor = $Model; Expected = [string]$p2.Version }) -Path $ctx.KnowledgePath; $out.Learned = $reg.Rule.Status } catch {}
                } else { $steps.Add([pscustomobject]@{ Step = 'AI reading'; Url = $seed.Url; Outcome = ('rejected: ' + $why) }) }
            }
            if ($null -ne $seed) { $hit = $seed; if (-not $out.Step) { $out.Step = 'AI-assisted investigation' } }
        } catch { $failures.Add($(if ([string]$_.Exception.Message -match '^AI assistance was not used') { [string]$_.Exception.Message } else { 'AI assistance unavailable (' + ([string]$_.Exception.Message).Substring(0, [Math]::Min(80, ([string]$_.Exception.Message).Length)) + ')' })) }
    }
    if ($null -eq $hit) { $hit = $first }
    $out.Steps = @($steps.ToArray())
    if ($null -eq $hit) {
        $parts = @()
        if (@($steps | Where-Object { $_.Outcome -eq 'does not name the model' }).Count) { $parts += 'official pages were found but none names this exact model' }
        if ($failures.Count) { $parts += ('the maker''s site could not be read (' + (@($failures | Select-Object -Unique -First 2) -join '; ') + ')') }
        if (-not $parts.Count) { $parts += ('no official ' + $Maker.Name + ' page for this model was found' + $(if ($null -eq $ctx.SearchProvider) { ' (web search is not configured)' } else { '' })) }
        $out.Reason = 'Unable to verify: ' + ($parts -join '; ') + '.'
        $out.EvidenceKind = 'GenericPage'
        return $out
    }
    $out.Found = $true; $out.SourceUrl = $hit.Url; $out.Published = $hit.Published
    $out.Result = $hit.Verdict.Result; $out.Evidence = $hit.Verdict.Evidence; $out.Reason = $hit.Verdict.Reason; $out.EvidenceKind = [string]$hit.Evidence.SourceKind
    if (-not $hit.Published -and $failures.Count) { $out.Reason = ($out.Reason + ' Further steps: ' + (@($failures | Select-Object -Unique -First 3) -join '; ') + '.').Trim() }
    # Remember the page that answered (method only, never the release) and its reliability.
    try { Add-DWSourceOutcome -MakerId $Maker.Id -Model $Model -Scope $Scope -Url $hit.Url -Success ([bool]$hit.Published) -Path $ctx.KnowledgePath } catch {}
    if ($out.Step -and $out.Step -ne 'verified source') { $out.Reason = ($out.Reason + ' Found through ' + $out.Step + '; this page will be checked first next time.').Trim() }
    return $out
}
Export-ModuleMember -Function Invoke-DeviceWatchDiscovery, Get-DWSitemapCandidates, Compare-DWDiscoveredVersion, Read-DWCandidatePage
