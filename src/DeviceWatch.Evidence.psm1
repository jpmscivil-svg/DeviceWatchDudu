# Workstream F: evidence and compatibility engine.
# One evidence record per finding, with each dimension kept separately (identity, hardware IDs and revision,
# Windows release, architecture, scope, versions, channel and date, source, board-specific or generic, conflicts),
# and one place that turns evidence into a result. Policy, not heuristics:
#   - Only a dedicated maker provider, Windows Update, or a reviewed compatibility rule can produce a claim
#     ("Update available" / "Up to date"). Generic page reading, web search, learned rules, cached knowledge and AI
#     can raise a result to "Possible" at most, whatever they say.
#   - Any conflict, unstated Windows release or architecture, pre-release channel, scope mismatch or unknown
#     revision stops a claim.
#   - B1: an "Up to date" for a motherboard maker's newest package needs conclusive catalog evidence; a Windows Update
#     "no offer" never establishes currency.
# Invoke-DWClaimGate applies the same policy to finished rows and findings just before cards are built, so no path
# (old or new) can show a claim its evidence does not support.
Set-StrictMode -Version 2.0
$script:ClaimKinds = @('DedicatedProvider', 'WindowsUpdate', 'ReviewedRule')
$script:CappedKinds = @('GenericPage', 'LearnedRule', 'Search', 'AI', 'Cache', 'UnverifiedDomain')
# G35: validated provenance. A claim needs an evidence kind that may claim AND a provider registered for that kind.
# These are the 0.6 providers whose outcomes were approved; nothing else (missing, unknown or unregistered) claims.
$script:TrustedProviders = @{
    'windows-update' = 'WindowsUpdate'
    'microsoft-catalog' = 'DedicatedProvider'; 'samsung-ssd' = 'DedicatedProvider'; 'asus-bios' = 'DedicatedProvider'; 'nvidia' = 'DedicatedProvider'
    'rme' = 'DedicatedProvider'; 'intel-wifi' = 'DedicatedProvider'; 'github-releases' = 'DedicatedProvider'; 'maker-profiles' = 'DedicatedProvider'
    'asus-board-drivers' = 'DedicatedProvider'; 'item-check' = 'DedicatedProvider'; 'demo' = 'DedicatedProvider'
    # 0.10 (for GPT review): Intel Bluetooth (same rules as intel-wifi) and RME firmware for a device the owner added.
    'intel-bluetooth' = 'DedicatedProvider'; 'rme-manual' = 'DedicatedProvider'
}
function Test-DWTrustedProvenance([string]$Kind, [string]$Provider) {
    # ReviewedRule claims would also need a reviewed rule id; none is reviewed yet, so they never pass here.
    return ($Kind -and $Provider -and $script:TrustedProviders.ContainsKey($Provider) -and $script:TrustedProviders[$Provider] -ceq $Kind)
}
function Set-DWProvenance {
    # Stamps a row or finding with the provider that produced its claim (only registered providers are accepted).
    param($Item, [Parameter(Mandatory = $true)][string]$Provider)
    if ($null -eq $Item -or -not $script:TrustedProviders.ContainsKey($Provider)) { return }
    $Item | Add-Member NoteProperty EvidenceKind $script:TrustedProviders[$Provider] -Force
    $Item | Add-Member NoteProperty EvidenceProvider $Provider -Force
}
function Get-DWClaimState($Row) { [string](Get-DWEV $Row 'Status' '') + '|' + [string](Get-DWEV $Row 'Evidence' '') + '|' + [string](Get-DWEV $Row 'AvailableVersion' '') }
# A row claims exactly when the physical view would show it as a claim (DeviceWatch.Physical New-DWComponentFinding).
function Test-DWRowClaim($Row) { $st = [string](Get-DWEV $Row 'Status' ''); $ev = [string](Get-DWEV $Row 'Evidence' ''); return (($st -eq 'Available' -and $ev -eq 'Confirmed') -or ($st -eq 'Current' -and $ev -eq 'Current')) }
# Before Evidence is derived from Status (Set-DeviceWatchEvidence), a provider's claim shows in Status alone.
function Test-DWRowMayClaim($Row) { return ([string](Get-DWEV $Row 'Status' '') -in @('Available', 'Current')) }
function Get-DWClaimSnapshot([object[]]$Rows) { $h = @{}; foreach ($r in @($Rows)) { if ($null -ne $r) { $h[[string](Get-DWEV $r 'Id' '')] = Get-DWClaimState $r } }; return $h }
function Set-DWChangedClaimProvenance {
    # After a provider ran: every row that now makes a claim it did not make before was made by that provider.
    param([object[]]$Rows, [hashtable]$Before, [Parameter(Mandatory = $true)][string]$Provider)
    foreach ($r in @($Rows)) {
        if ($null -eq $r -or -not (Test-DWRowMayClaim $r)) { continue }
        $id = [string](Get-DWEV $r 'Id' '')
        if ($Before.ContainsKey($id) -and $Before[$id] -eq (Get-DWClaimState $r)) { continue }
        if ([string](Get-DWEV $r 'EvidenceKind' '') -in $script:CappedKinds) { continue }
        Set-DWProvenance $r $Provider
    }
}
function Get-DWEV($o, [string]$n, $d = $null) { if ($null -ne $o) { if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($n) -and $null -ne $o[$n]) { return $o[$n] }; return $d }; $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function New-DWEvidence {
    [CmdletBinding()]
    param(
        [ValidateSet('DedicatedProvider', 'WindowsUpdate', 'ReviewedRule', 'GenericPage', 'LearnedRule', 'Search', 'AI', 'Cache', 'UnverifiedDomain')][string]$SourceKind,
        [string]$SourceUrl = '', [bool]$OfficialSource = $false, [string]$Maker = '', [string]$Product = '',
        [ValidateSet('Exact', 'Family', 'Unconfirmed')][string]$Identity = 'Unconfirmed',
        [ValidateSet('Matched', 'NotChecked', 'Mismatch')][string]$HardwareIds = 'NotChecked',
        [ValidateSet('Ok', 'Unknown', 'Mismatch', 'NotApplicable')][string]$Revision = 'Unknown',
        [ValidateSet('Stated', 'Unstated', 'Conflict')][string]$Os = 'Unstated',
        [ValidateSet('Stated', 'Unstated', 'Conflict')][string]$Architecture = 'Unstated',
        [ValidateSet('Driver', 'Firmware', 'MakerApp', 'Support')][string]$Scope = 'Driver', [bool]$ScopeMatches = $false,
        [string]$Installed = '', [string]$Published = '', [int]$Comparison = -99,
        [ValidateSet('Stable', 'PreRelease', 'Unknown')][string]$Channel = 'Unknown', [string]$ReleaseDate = '',
        [ValidateSet('BoardSpecific', 'Generic', 'NotApplicable')][string]$Coverage = 'NotApplicable',
        [bool]$CatalogConclusive = $false, [bool]$FromNoOffer = $false, [bool]$Live = $true,
        [string[]]$Conflicts = @(), [string]$Note = ''
    )
    [pscustomobject]@{ SourceKind = $SourceKind; SourceUrl = $SourceUrl; OfficialSource = $OfficialSource; Maker = $Maker; Product = $Product; Identity = $Identity; HardwareIds = $HardwareIds; Revision = $Revision
        Os = $Os; Architecture = $Architecture; Scope = $Scope; ScopeMatches = $ScopeMatches; Installed = $Installed; Published = $Published; Comparison = $Comparison; Channel = $Channel; ReleaseDate = $ReleaseDate
        Coverage = $Coverage; CatalogConclusive = $CatalogConclusive; FromNoOffer = $FromNoOffer; Live = $Live; Conflicts = @($Conflicts); Note = $Note }
}
function Resolve-DWEvidenceVerdict {
    # Returns Result (UpdateAvailable / UpToDate / CantCheck), Evidence (Confirmed / Current / Possible / Unavailable),
    # Confidence (High / Medium / Low / None) and the specific reason that blocked a claim, if any.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Evidence)
    $e = $Evidence
    $label = switch ([string]$e.Scope) { 'Firmware' { 'firmware' } 'MakerApp' { 'software' } 'Driver' { 'driver' } default { 'release' } }
    $what = (@([string]$e.Maker, [string]$e.Product) | Where-Object { $_ }) -join ' '
    $blocks = New-Object 'System.Collections.Generic.List[string]'
    if (-not $e.Live) { $blocks.Add('the release information is remembered, not read live now') }
    if ([string]$e.SourceKind -in $script:CappedKinds) {
        $blocks.Add($(switch ([string]$e.SourceKind) { 'GenericPage' { 'it was read from a general product page that DeviceWatch has no reviewed rule for' } 'LearnedRule' { 'it was read with a learned reading method, which can point to a release but not confirm it' } 'Search' { 'it came from a web search result' } 'AI' { 'it was proposed by AI assistance and only checked for consistency' } 'Cache' { 'it is remembered information' } default { 'the page is not on a domain DeviceWatch has verified for this maker' } }))
    }
    if (-not $e.OfficialSource) { $blocks.Add('the source is not one of the maker''s official sites') }
    if ([string]$e.Identity -ne 'Exact') { $blocks.Add('the page does not name this exact product') }
    if ([string]$e.HardwareIds -eq 'Mismatch' -or [string]$e.Revision -eq 'Mismatch') { $blocks.Add('the release is for different hardware') }
    elseif ([string]$e.Revision -eq 'Unknown' -and [string]$e.SourceKind -ne 'WindowsUpdate') { $blocks.Add('the hardware revision it covers is not established') }
    if ([string]$e.Os -ne 'Stated') { $blocks.Add($(if ([string]$e.Os -eq 'Conflict') { 'sources disagree about which Windows releases it supports' } else { 'the source does not say it is for this Windows release' })) }
    if ([string]$e.Architecture -ne 'Stated') { $blocks.Add($(if ([string]$e.Architecture -eq 'Conflict') { 'sources disagree about the processor architecture' } else { 'the source does not state this processor architecture' })) }
    if (-not $e.ScopeMatches) { $blocks.Add('it may not be the same kind of release (driver, firmware or companion app) as the installed one') }
    if ([string]$e.Channel -eq 'PreRelease') { $blocks.Add('it is a pre-release') } elseif ([string]$e.Channel -ne 'Stable') { $blocks.Add('its release channel is not stated') }
    if (@($e.Conflicts).Count) { $blocks.Add('sources conflict (' + ((@($e.Conflicts) | Select-Object -First 2) -join '; ') + ')') }
    $cmp = [int]$e.Comparison
    if ($cmp -eq -99) { $blocks.Add('the installed and published versions cannot be compared reliably') }
    if ([string]$e.Coverage -eq 'BoardSpecific' -and $cmp -ge 0 -and -not $e.CatalogConclusive) { $blocks.Add('the newest board package is installed, but no conclusive catalog check shows nothing newer for this device') }
    if ($e.FromNoOffer -and $cmp -ge 0) { $blocks.Add('Windows Update not offering a driver never shows a driver is current') }
    $note = if ($e.Note) { ' ' + [string]$e.Note } else { '' }
    $pub = [string]$e.Published; $inst = [string]$e.Installed
    if ($blocks.Count -eq 0 -and [string]$e.SourceKind -in $script:ClaimKinds) {
        if ($cmp -lt 0) { return [pscustomobject]@{ Result = 'UpdateAvailable'; Evidence = 'Confirmed'; Confidence = 'High'; Reason = ('The maker publishes ' + $label + ' ' + $pub + ' for this exact ' + $(if ($what) { $what } else { 'product' }) + ' (installed ' + $inst + ').' + $note).Trim(); Blocks = @() } }
        return [pscustomobject]@{ Result = 'UpToDate'; Evidence = 'Current'; Confidence = 'High'; Reason = ('Installed ' + $label + ' ' + $inst + ' matches or is newer than the newest the maker publishes for this exact product (' + $pub + ').' + $note).Trim(); Blocks = @() }
    }
    $why = ($blocks | Select-Object -First 3) -join '; '
    if ($pub -and $cmp -lt 0 -and $cmp -ne -99) {
        return [pscustomobject]@{ Result = 'CantCheck'; Evidence = 'Possible'; Confidence = $(if ($blocks.Count -le 1) { 'Medium' } else { 'Low' }); Reason = ('Possible update: ' + $label + ' ' + $pub + ' is published' + $(if ($what) { ' for ' + $what } else { '' }) + $(if ($inst) { ' (installed ' + $inst + ')' } else { '' }) + ', but nothing is confirmed because ' + $why + '.' + $note).Trim(); Blocks = @($blocks) }
    }
    if ($pub) {
        $state = if ($cmp -ge 0 -and $cmp -ne -99) { 'appears current (installed ' + $inst + ', published ' + $pub + ')' } elseif ($inst) { 'published ' + $pub + ', installed ' + $inst } else { 'published ' + $pub + '; the installed version cannot be read' }
        return [pscustomobject]@{ Result = 'CantCheck'; Evidence = 'Possible'; Confidence = 'Low'; Reason = ('Unable to verify: ' + $label + ' ' + $state + ', but nothing is confirmed because ' + $why + '.' + $note).Trim(); Blocks = @($blocks) }
    }
    [pscustomobject]@{ Result = 'CantCheck'; Evidence = 'Unavailable'; Confidence = 'None'; Reason = ('Unable to verify: no published ' + $label + ' could be established' + $(if ($why) { ' (' + $why + ')' } else { '' }) + '.' + $note).Trim(); Blocks = @($blocks) }
}
function Invoke-DWClaimGate {
    # Final safety net over component rows and maker findings. A row or finding that names a capped evidence kind
    # (EvidenceKind) can never carry a claim; it is lowered to "Possible" and says why. Rows from dedicated providers
    # carry no EvidenceKind and pass unchanged.
    [CmdletBinding()]
    # -RequireProvenance (all production paths): a claim with a missing or unregistered provenance is lowered too.
    # Without it (unit tests of the view on synthetic rows) only capped and unknown kinds are lowered.
    param([AllowEmptyCollection()][object[]]$Rows = @(), [hashtable]$Findings = @{}, [switch]$RequireProvenance)
    $lowered = 0
    $blocked = {
        param($o)
        $kind = [string](Get-DWEV $o 'EvidenceKind' ''); $prov = [string](Get-DWEV $o 'EvidenceProvider' '')
        if ($kind -in $script:CappedKinds) { return $true }
        if ([string](Get-DWEV $o 'LocalRefresh' '') -in @('Failed', 'Missing')) { return $true }   # G41: installed version not re-read
        if ($kind -and $kind -notin $script:ClaimKinds) { return $true }   # unknown kind
        if ($RequireProvenance -and -not (Test-DWTrustedProvenance $kind $prov)) { return $true }
        if ($kind -and $prov -and -not (Test-DWTrustedProvenance $kind $prov)) { return $true }   # a stated provenance must be valid
        return $false
    }
    foreach ($r in @($Rows)) {
        if ($null -eq $r) { continue }
        if ((& $blocked $r) -and (Test-DWRowClaim $r)) {
            foreach ($pair in @(@('Evidence', 'Possible'), @('Status', 'Review'))) { $p = $r.PSObject.Properties[$pair[0]]; if ($p) { $p.Value = $pair[1] } else { $r | Add-Member NoteProperty $pair[0] $pair[1] } }
            $r | Add-Member NoteProperty MatchDetails ((([string](Get-DWEV $r 'MatchDetails' '')) + ' Lowered: this evidence has no provenance that may confirm a result.').Trim()) -Force
            $lowered++
        }
    }
    foreach ($k in @($Findings.Keys)) {
        $f = $Findings[$k]; if ($null -eq $f) { continue }
        if ((& $blocked $f) -and [string](Get-DWEV $f 'Result' '') -in @('UpdateAvailable', 'UpToDate')) {
            $f.Result = 'CantCheck'; $f.Evidence = 'Possible'; $f.Reason = (([string]$f.Reason) + ' Lowered: this evidence has no provenance that may confirm a result.').Trim(); $lowered++
        }
    }
    return $lowered
}
Export-ModuleMember -Function New-DWEvidence, Resolve-DWEvidenceVerdict, Invoke-DWClaimGate, Set-DWProvenance, Test-DWTrustedProvenance, Get-DWClaimSnapshot, Set-DWChangedClaimProvenance, Test-DWRowClaim
