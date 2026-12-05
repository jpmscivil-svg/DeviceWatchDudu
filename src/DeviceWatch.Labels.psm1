# CLAUDE-AUTHORED (0.10): "This is..." labels. The owner tells Watch Dudu what a device is (maker and model, optionally
# its official page). Watch Dudu then tries to confirm the label from what the device itself reports:
#   - the model:  the label's model appears in a name the device or its driver reports (a monitor's EDID name such as
#                 "Generic Monitor (CR300HD)", a USB product string, an INF description);
#   - the maker:  the hardware vendor ID or monitor EDID code belongs to that maker in the knowledge base.
# A label is kept on this PC only (settings.json), keyed by the same local device key as "Ignore", and can be forgotten.
# A label never creates an update claim by itself: it renames the card, says what was confirmed, offers the page, and
# (when the model is confirmed and the maker is known) lets official-page discovery look the device up.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Knowledge.psm1')
function Get-DWLV($o, [string]$n, $d = '') { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
function Get-DWCardKey($Card) {
    # The same local key the window uses for "Ignore": a digest of the card's opaque identity (no raw identifier).
    $sha = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes([string](Get-DWLV $Card 'Id' ''))))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}
function Get-DWNormalToken([string]$s) { return (([string]$s) -replace '[^A-Za-z0-9]', '').ToUpperInvariant() }
function Test-DWLabelText([string]$s) { return ([string]$s -match '^[A-Za-z0-9][A-Za-z0-9 +.\-/()&]{0,59}$') }
function Test-DWLabelEvidence {
    # What the device itself says about the label. Returns ModelConfirmed, MakerConfirmed and a sentence for the card.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Card, [Parameter(Mandatory = $true)][string]$Maker, [Parameter(Mandatory = $true)][string]$Model)
    $parts = @(@(Get-DWLV $Card 'Components' @()) | Where-Object { $null -ne $_ })
    $names = @(@([string](Get-DWLV $Card 'Name' '')) + @($parts | ForEach-Object { [string](Get-DWLV $_ 'Name' ''); [string](Get-DWLV $_ 'PhysicalName' '') }) | Where-Object { $_ } | Select-Object -Unique)
    $ids = @($parts | ForEach-Object { @(Get-DWLV $_ 'PrivateHardwareIds' @()) })
    $modelToken = Get-DWNormalToken $Model
    # The model must appear as a whole token in a reported name (CR300HD in "Generic Monitor (CR300HD)"), and be
    # specific enough (4+ letters/digits, at least one digit) that a common word cannot match by chance.
    $modelOk = $false; $where = ''
    if ($modelToken.Length -ge 4 -and $modelToken -match '\d') {
        foreach ($n in $names) {
            $tokens = @([regex]::Matches($n, '[A-Za-z0-9][A-Za-z0-9\-]*') | ForEach-Object { Get-DWNormalToken $_.Value })
            $joined = Get-DWNormalToken $n
            if ($tokens -contains $modelToken -or ($modelToken.Length -ge 6 -and $joined.Contains($modelToken))) { $modelOk = $true; $where = $n; break }
        }
    }
    $makerOk = $false; $basis = ''; $km = $null
    try { $km = Resolve-DWManufacturer -Names @() -HardwareIds $ids } catch {}
    if ($null -ne $km) {
        $kn = Get-DWNormalToken ([string]$km.Name); $mn = Get-DWNormalToken $Maker
        if ($kn -and $mn -and ($kn.Contains($mn) -or $mn.Contains($kn))) { $makerOk = $true; $basis = [string]$km.Basis }
    }
    $said = @()
    if ($modelOk) { $said += ('the device reports the model ' + $Model.Trim() + ' (in "' + $where + '")') }
    if ($makerOk) { $said += ('its ' + $basis + ' belongs to ' + [string]$km.Name) }
    $text = if ($said.Count) { 'Confirmed: ' + ($said -join '; ') + '.' } else { 'Not confirmed: nothing the device reports names this maker or model, so it is shown as your label only.' }
    [pscustomobject]@{ ModelConfirmed = $modelOk; MakerConfirmed = $makerOk; Confirmed = ($modelOk -or $makerOk); Text = $text; KnownMaker = $km }
}
function New-DeviceWatchDeviceLabel {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Card, [Parameter(Mandatory = $true)][string]$Maker, [Parameter(Mandatory = $true)][string]$Model, [string]$Url = '')
    $Maker = ($Maker.Trim() -replace '\s+', ' '); $Model = ($Model.Trim() -replace '\s+', ' '); $Url = $Url.Trim()
    if (-not (Test-DWLabelText $Maker) -or -not (Test-DWLabelText $Model)) { throw 'Use plain letters, digits and spaces (up to 60) for the maker and the model.' }
    if ($Url -and -not ($Url -match '^https://[A-Za-z0-9.\-]+(/[^\s"''<>]*)?$')) { throw 'The page must be an https:// address, or left empty.' }
    $ev = Test-DWLabelEvidence -Card $Card -Maker $Maker -Model $Model
    $official = $false
    if ($Url -and $null -ne $ev.KnownMaker -and @($ev.KnownMaker.Domains).Count) { try { $official = [bool](Test-DWKnowledgeOfficialUrl $ev.KnownMaker $Url) } catch {} }
    [pscustomobject]@{ Key = (Get-DWCardKey $Card); Maker = $Maker; Model = $Model; Url = $Url; UrlOfficial = $official; ModelConfirmed = [bool]$ev.ModelConfirmed; MakerConfirmed = [bool]$ev.MakerConfirmed; Evidence = $ev.Text; Date = [datetime]::UtcNow.ToString('yyyy-MM-dd') }
}
function Test-DWDeviceLabel($l) {
    return ($null -ne $l -and [string](Get-DWLV $l 'Key' '') -match '^[0-9a-f]{64}$' -and (Test-DWLabelText ([string](Get-DWLV $l 'Maker' ''))) -and (Test-DWLabelText ([string](Get-DWLV $l 'Model' ''))) -and ([string](Get-DWLV $l 'Url' '') -eq '' -or [string](Get-DWLV $l 'Url' '') -match '^https://'))
}
function Set-DWCardLabel {
    # Applies a stored label to a card: the card is named after it and says what was confirmed. Results are unchanged.
    param($Card, [hashtable]$Labels)
    if ($null -eq $Labels -or -not $Labels.Count) { return }
    $k = Get-DWCardKey $Card; if (-not $Labels.ContainsKey($k)) { return }
    $l = $Labels[$k]
    $orig = [string]$Card.Name
    $Card.Name = ([string]$l.Maker + ' ' + [string]$l.Model).Trim()
    $conf = if ([bool](Get-DWLV $l 'ModelConfirmed' $false) -or [bool](Get-DWLV $l 'MakerConfirmed' $false)) { 'confirmed' } else { 'not confirmed' }
    $Card | Add-Member NoteProperty UserLabel $l -Force
    $Card | Add-Member NoteProperty OriginalName $orig -Force
    $Card.Reason = ('Identified by you (' + $conf + '; Windows calls it "' + $orig + '"). ' + [string]$Card.Reason).Trim()
}
Export-ModuleMember -Function Get-DWCardKey, Test-DWLabelEvidence, New-DeviceWatchDeviceLabel, Test-DWDeviceLabel, Set-DWCardLabel
