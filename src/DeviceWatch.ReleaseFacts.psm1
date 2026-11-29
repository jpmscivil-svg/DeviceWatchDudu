# CLAUDE (G18): Extraction and comparison stages for official pages found by source discovery.
# Extraction never trusts itself: it reports release facts found next to the exact model name. Comparison
# only claims "Update available" / "Up to date" when every deterministic check passes; otherwise the
# result stays "Unable to verify" with the facts as Possible evidence and a specific reason.
Set-StrictMode -Version 2.0
# Row-level blocks only: a table row or list item keeps its nested cells/divs together (RME rows nest divs).
$script:BlockSplit = '(?i)<(tr|li|h[1-6]|article|section|dt|dd|table)\b[^>]*>'
$script:VersionToken = '(?i)(?:\bversion\b|\bver\.?|\brelease\b|\bv)\s*[:\-]?\s*(\d{1,5}(?:\.\d{1,6}){1,3})\b'
function ConvertTo-DWBlockText([string]$Html) {
    [Net.WebUtility]::HtmlDecode(([regex]::Replace($Html, '(?is)<(script|style)\b.*?</\1>|<[^>]+>', ' '))) -replace '\s+', ' '
}
function Get-DWReleaseFacts {
    [CmdletBinding()]
    param([string]$Html, [string]$Model, [ValidateSet('Driver', 'Firmware', 'MakerApp', 'Support')][string]$Scope = 'Support')
    $out = New-Object 'System.Collections.Generic.List[object]'
    if (-not $Html -or -not $Model) { return @() }
    # Keep each block's opening tag so only headings may borrow the following block.
    $parts = [regex]::Split($Html, $script:BlockSplit)   # [text, tag, text, tag, text, ...]
    $blocks = New-Object 'System.Collections.Generic.List[string]'; $tags = New-Object 'System.Collections.Generic.List[string]'
    $tag = ''
    for ($k = 0; $k -lt $parts.Length; $k++) {
        if ($k % 2 -eq 1) { $tag = $parts[$k].ToLowerInvariant(); continue }
        $t = ConvertTo-DWBlockText $parts[$k]; if ($t.Trim()) { $blocks.Add($t); $tags.Add($tag) }
    }
    $modelRx = '(?i)(?<![A-Za-z0-9])' + ([regex]::Escape(($Model -replace '\s+', ' ').Trim()) -replace '\\ ', '\s+') + '(?![A-Za-z0-9])'
    $scopeRx = switch ($Scope) { 'Driver' { '(?i)\bdrivers?\b' } 'Firmware' { '(?i)\bfirmware\b|\bfw\b' } 'MakerApp' { '(?i)\b(software|app|application|utility)\b' } default { '.' } }
    for ($i = 0; $i -lt $blocks.Count; $i++) {
        $heading = ($tags[$i] -match '^(h[1-6]|dt)$')
        if ($blocks[$i] -notmatch $modelRx) { continue }
        # A release is read from the model's own block; only a heading without a version borrows the next block
        # (heading, then its table row/list item). Nothing further, so neighbouring products never bleed in.
        $hasVersion = [regex]::IsMatch($blocks[$i], $script:VersionToken) -or [regex]::IsMatch($blocks[$i], '(?<![\d./-])\d{1,5}(?:\.\d{1,6}){2,3}(?![\d.])')
        $window = if ($hasVersion -or -not $heading -or $i + 1 -ge $blocks.Count) { $blocks[$i] } else { $blocks[$i] + ' ' + $blocks[$i + 1] }
        if ($window.Length -gt 6000) { $window = $window.Substring(0, 6000) }
        $tokens = @([regex]::Matches($window, $script:VersionToken) | ForEach-Object { $_.Groups[1].Value })
        # Bare dotted versions with three or four parts (RME lists "1.0.37" on its own), never sizes or dotted dates.
        $tokens += @([regex]::Matches($window, '(?<![\d./-])(\d{1,5}(?:\.\d{1,6}){2,3})(?![\d.]|\s?(?:MB|GB|KB|%|MHz|GHz))') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notmatch '^(0?[1-9]|[12]\d|3[01])\.(0?[1-9]|1[0-2])\.(19|20)\d{2}$' })
        foreach ($v in @($tokens | Select-Object -Unique)) {
            if ($Model -match [regex]::Escape($v)) { continue }   # part of the model name, not a release
            $date = [regex]::Match($window, '\b(20\d{2}[-/.](?:0?[1-9]|1[0-2])[-/.](?:0?[1-9]|[12]\d|3[01])|(?:0?[1-9]|[12]\d|3[01])[-/.](?:0?[1-9]|1[0-2])[-/.]20\d{2})\b').Value
            $out.Add([pscustomobject]@{
                Version = $v; Date = $date
                Windows = [bool]($window -match '(?i)\bWindows\b|\bWin\s?(?:10|11)\b|\.(?:exe|msi)\b')
                # G26: which Windows releases and architectures the block itself states.
                WindowsVersions = @([regex]::Matches($window, '(?i)\bWin(?:dows)?\s?(1[01])(?:\s?(?:/|,|&|and|or)\s?(1[01]))?\b') | ForEach-Object { $_.Groups[1].Value; if ($_.Groups[2].Value) { $_.Groups[2].Value } } | Select-Object -Unique)
                Architectures = @(@(if ($window -match '(?i)\b(x64|x86[-_]64|amd64|64[- ]?bit|win64)\b') { 'AMD64' }; if ($window -match '(?i)\b(arm64|aarch64)\b') { 'ARM64' }; if ($window -match '(?i)\b(x86|32[- ]?bit|win32)\b' -and $window -notmatch '(?i)\bx86[-_]64\b') { 'X86' }) | Select-Object -Unique)
                OtherOsOnly = [bool](($window -match '(?i)\b(mac\s?OS|OS X|Linux|iOS|Android)\b') -and $window -notmatch '(?i)\bWindows\b')
                Beta = [bool]($window -match '(?i)\b(beta|preview|release candidate|rc\d*|alpha|pre-release)\b')
                ScopeMatch = [bool]($window -match $scopeRx)
                Block = $i
            })
        }
    }
    @($out.ToArray())
}
function ConvertTo-DWComparableVersion([string]$Text) {
    $v = $null; if ($Text -match '^\d{1,9}(\.\d{1,9}){1,3}$' -and [version]::TryParse($Text, [ref]$v)) { return $v }; return $null
}
# Round 9 review: a generic page reading never confirms on its own. Only a reviewed, code-defined compatibility
# rule may turn it into a confirmed answer, and the rule must pin the exact host, product, scope, numbering scheme
# and (when the maker ships hardware revisions) the revision. No rules ship yet; each one needs its own review.
$script:CompatibilityRules = @()
function Get-DWCompatibilityRule {
    param([string]$Url = '', [string]$Model = '', [string]$Scope = '')
    $h = ''; try { $h = ([uri]$Url).Host } catch { return $null }
    $r = @($script:CompatibilityRules | Where-Object { (Get-DWRuleValue $_ 'Host') -ieq $h -and (Get-DWRuleValue $_ 'Model') -ieq $Model -and (Get-DWRuleValue $_ 'Scope') -eq $Scope })
    if ($r.Count) { $r[0] } else { $null }
}
function Get-DWRuleValue($Rule, [string]$Name) {
    if ($Rule -is [System.Collections.IDictionary]) { if ($Rule.Contains($Name)) { return $Rule[$Name] } else { return $null } }
    $p = $Rule.PSObject.Properties[$Name]; if ($p) { $p.Value } else { $null }
}
function Test-DWCompatibilityRule {
    # Returns '' when the rule covers this exact reading, otherwise the reason it does not.
    param($Rule, [string]$Url, [string]$Model, [string]$Scope, [string]$Installed, [string]$Published, [string[]]$HardwareIds = @())
    if ($null -eq $Rule) { return 'DeviceWatch has no reviewed compatibility rule for this page, so it cannot confirm the hardware revision or that the driver numbering matches' }
    $h = ''; try { $h = ([uri]$Url).Host } catch {}
    if (-not $h -or (Get-DWRuleValue $Rule 'Host') -ine $h) { return 'The compatibility rule is for a different website' }
    if ((Get-DWRuleValue $Rule 'Model') -ine $Model -or -not $Model) { return 'The compatibility rule is for a different product' }
    if ((Get-DWRuleValue $Rule 'Scope') -ne $Scope) { return 'The compatibility rule is for a different kind of release' }
    $vp = '^(?:' + [string](Get-DWRuleValue $Rule 'VersionPattern') + ')$'
    if (-not (Get-DWRuleValue $Rule 'VersionPattern') -or $Installed -notmatch $vp -or $Published -notmatch $vp) { return 'The installed and published versions do not follow the numbering the compatibility rule covers' }
    if ((Get-DWRuleValue $Rule 'Revision') -and -not @($HardwareIds | Where-Object { $_ -match [string](Get-DWRuleValue $Rule 'Revision') }).Count) { return 'The compatibility rule covers only some hardware revisions and this device''s revision is not one of them or is unknown' }
    return ''
}
function Resolve-DWReleaseVerdict {
    [CmdletBinding()]
    param([object[]]$Facts = @(), [string]$Installed = '', [string]$Scope = 'Support', [string]$Maker = '', [string]$Url = '', [int]$WindowsBuild = 0, [string]$Architecture = '', [string]$Model = '', $Rule = $null, [string[]]$HardwareIds = @())
    $label = switch ($Scope) { 'Driver' { 'driver' } 'Firmware' { 'firmware' } 'MakerApp' { 'software' } default { 'release' } }
    $base = [ordered]@{ Product = $Maker; Scope = $Scope; Installed = $Installed; Published = ''; Result = 'CantCheck'; Evidence = 'Unavailable'; Reason = ''; SourceUrl = $Url; SourceDate = ''; UpdateMethod = 'Open the official page.'; Rule = 'generic-release-v1' }
    $usable = @($Facts | Where-Object { $_.Windows -and -not $_.OtherOsOnly -and -not $_.Beta -and $_.ScopeMatch -and (ConvertTo-DWComparableVersion $_.Version) })
    if (-not $usable.Count) { $base.Reason = 'The official page names this model but shows no Windows ' + $label + ' version DeviceWatch can read.'; return [pscustomobject]$base }
    $best = @($usable | Sort-Object { ConvertTo-DWComparableVersion $_.Version } -Descending)[0]
    $bv = ConvertTo-DWComparableVersion $best.Version
    $base.Published = $best.Version; $base.SourceDate = $best.Date
    $iv = ConvertTo-DWComparableVersion $Installed
    if ($null -eq $iv) { $base.Evidence = 'Possible'; $base.Reason = 'The official page lists ' + $label + ' ' + $best.Version + ' for this model; the installed version could not be read, so nothing is claimed.'; return [pscustomobject]$base }
    # Deterministic checks before any claim: every place the page names this model agrees on the newest version,
    # and it uses the installed driver's numbering scheme.
    $tops = @($usable | Group-Object Block | ForEach-Object { @($_.Group | Sort-Object { ConvertTo-DWComparableVersion $_.Version } -Descending)[0].Version } | Select-Object -Unique)
    $parts = { param($t) @($t.Split('.')).Count }
    $sameScheme = ((& $parts $best.Version) -eq (& $parts $Installed)) -and ([Math]::Abs($bv.Major - $iv.Major) -le 2)
    # G26: an unstructured page only proves compatibility when the release's own block states this Windows
    # release and this architecture. Similar version numbers alone are never enough.
    $winNeeded = if ($WindowsBuild -ge 22000) { '11' } elseif ($WindowsBuild -ge 10240) { '10' } else { '' }
    $arch = ([string]$Architecture).ToUpperInvariant()
    $topFacts = @($usable | Where-Object { $_.Version -eq $best.Version })
    $osOk = $winNeeded -and @($topFacts | Where-Object { @($_.WindowsVersions) -contains $winNeeded }).Count -gt 0 -and @($topFacts | Where-Object { @($_.WindowsVersions).Count -and @($_.WindowsVersions) -notcontains $winNeeded }).Count -eq 0
    $archOk = $arch -and @($topFacts | Where-Object { @($_.Architectures) -contains $arch }).Count -gt 0 -and @($topFacts | Where-Object { @($_.Architectures).Count -and @($_.Architectures) -notcontains $arch }).Count -eq 0
    $strict = $tops.Count -eq 1 -and $sameScheme -and $osOk -and $archOk
    if (-not $strict) {
        $base.Evidence = 'Possible'
        if ($tops.Count -gt 1) {
            # Different versions next to the model in different places (e.g. a driver and a mixer app): show them, pick none.
            $base.Published = ''
            $base.Reason = 'The official page names this model next to different Windows ' + $label + ' versions (' + ((@($tops | Sort-Object { ConvertTo-DWComparableVersion $_ } -Descending | Select-Object -First 3)) -join ', ') + '), so DeviceWatch cannot tell which applies and claims nothing.'
        } elseif (-not $sameScheme) {
            $base.Reason = 'The official page lists ' + $label + ' ' + $best.Version + ' for this model, but its numbering does not match the installed ' + $Installed + ', so nothing is claimed.'
        } else {
            $missing = @(@(if (-not $osOk) { 'Windows ' + $(if ($winNeeded) { $winNeeded } else { 'version' }) }; if (-not $archOk) { $(if ($arch) { $arch } else { 'architecture' }) }))
            $base.Reason = 'The official page lists ' + $label + ' ' + $best.Version + ' for this model, but does not state it is for ' + ($missing -join ' / ') + ', so nothing is claimed.'
        }
        return [pscustomobject]$base
    }
    $why = Test-DWCompatibilityRule -Rule $Rule -Url $Url -Model $Model -Scope $Scope -Installed $Installed -Published $best.Version -HardwareIds $HardwareIds
    if ($why) {
        $base.Evidence = 'Possible'
        $base.Reason = if ($iv -lt $bv) { 'Possible update: the official page lists Windows ' + $label + ' ' + $best.Version + ' for this model (installed ' + $Installed + '). ' + $why + ', so nothing is confirmed.' }
                       else { 'Appears current: installed ' + $Installed + ' matches or is newer than the newest Windows ' + $label + ' the official page lists for this model (' + $best.Version + '). ' + $why + ', so nothing is confirmed.' }
        return [pscustomobject]$base
    }
    $base.Rule = [string](Get-DWRuleValue $Rule 'Id')
    if ($iv -lt $bv) { $base.Result = 'UpdateAvailable'; $base.Evidence = 'Confirmed'; $base.Reason = 'The official page lists Windows ' + $label + ' ' + $best.Version + ' for this exact model (installed ' + $Installed + ').' }
    else { $base.Result = 'UpToDate'; $base.Evidence = 'Current'; $base.Reason = 'Installed ' + $Installed + ' matches or is newer than the newest Windows ' + $label + ' the official page lists for this model (' + $best.Version + ').' }
    [pscustomobject]$base
}
Export-ModuleMember -Function Get-DWReleaseFacts, Resolve-DWReleaseVerdict, Get-DWCompatibilityRule
