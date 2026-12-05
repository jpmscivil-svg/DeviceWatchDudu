#requires -Version 5.1
# CLAUDE-AUTHORED acceptance replay. Rebuilds the exported model-level rows and runs them through the SAME
# provider pipeline as the application (Invoke-DeviceWatchHardwareProviders, then the physical-stage
# Invoke-DeviceWatchPhysicalProviders, then Get-DeviceWatchPhysicalCards), against live maker sources, with the
# exported platform and installed companion software instead of the runner's.
#
# Output: aggregate counts, plus one line per record with an opaque index and enum codes only (no names,
# versions, IDs, URLs or free text), so the owner-held export can be matched to results privately for the
# same-day manual check. Enforced criteria (Addendum D sections 4-5, as far as a machine can check them):
#   A1 export accounting balances;  A2 every physical device and component ends in one of the four results;
#   A3 every "Unable to verify" carries a specific reason;  A4 every claim carries Confirmed/Current evidence
#   and an approved source;  A5 expected results from the same-day manual check, one per record (complete, no
#   duplicates, in range), match exactly: 0 misses, 0 false claims. Only A5 establishes release acceptance.
#   Round 9 review: A5 also compares each record's scope, the version of every "Update available" (and of
#   "Up to date" when given), and every exported companion app's own result, privately. Mismatches are reported
#   by opaque index and kind only; versions are never printed.
# -ResultsOut writes the per-record and per-app results (with versions) to a PRIVATE local file for the owner's
# own review; it is never printed. The inventory may be the plain JSON or the compressed "DWGZ1:" secret form.
# Exit: 0 accepted; 1 a criterion failed; 2 bad input; 3 A1-A4 passed but acceptance not established.
param([Parameter(Mandatory = $true)][string]$InventoryPath, [string]$RepoRoot = '', [string]$ExpectedPath = '', [int]$BudgetSeconds = 900, [string]$ResultsOut = '', [switch]$SyntheticReasons, [switch]$ExplainMismatches, [switch]$WindowsUpdateFromThisPc)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
if (-not $RepoRoot) { $RepoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
function Say([string]$Text) { Write-Output ('REPLAY ' + $Text) }
function Read-ReplayJson([string]$Path) {
    $t = [IO.File]::ReadAllText($Path).Trim()
    if ($t.StartsWith('DWGZ1:')) {
        $ms = New-Object IO.MemoryStream (, [Convert]::FromBase64String($t.Substring(6)))
        $gz = New-Object IO.Compression.GZipStream ($ms, [IO.Compression.CompressionMode]::Decompress)
        $sr = New-Object IO.StreamReader ($gz, [Text.Encoding]::UTF8); try { $t = $sr.ReadToEnd() } finally { $sr.Dispose() }
    }
    $t | ConvertFrom-Json
}
try { $data = Read-ReplayJson $InventoryPath } catch { Say 'FAIL inventory is not readable JSON'; exit 2 }
if ($null -eq $data -or $data.schemaVersion -ne 2) { Say 'FAIL export schema is not version 2; re-export with the current tools\Export-AcceptanceInventory.ps1'; exit 2 }
foreach ($m in @('Core', 'Inventory', 'Providers', 'Makers', 'Physical', 'PhysicalApp', 'ProviderPipeline', 'SourceMemory', 'SourceRegistry')) { Import-Module (Join-Path $RepoRoot ('src\DeviceWatch.' + $m + '.psm1')) -Force }

$devices = @($data.Devices); $withheld = @(if ($data.PSObject.Properties['Withheld']) { $data.Withheld })
$apps = @(if ($data.PSObject.Properties['Apps']) { $data.Apps })
$board = $data.Board; $boardMaker = if ($board) { [string]$board.Maker } else { '' }; $boardProduct = if ($board) { [string]$board.Model } else { '' }
if (-not $data.Platform -or -not $data.Platform.WindowsBuild -or -not $data.Platform.Architecture) { Say 'FAIL export lacks the Windows build or architecture'; exit 2 }
# G24: the grouping engine only joins components under a 64-hex container key. Each exported group number becomes a
# deterministic synthetic key, so components of one physical device stay one card and identical devices stay two.
$sha = [Security.Cryptography.SHA256]::Create()
function Get-ReplayGroupKey([int]$Group) { (-join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('devicewatch-replay-group:' + $Group)) | ForEach-Object { $_.ToString('x2') })) }
$rows = New-Object 'System.Collections.Generic.List[object]'
for ($i = 0; $i -lt $devices.Count; $i++) {
    $d = $devices[$i]
    $kind = switch ([string]$d.Scope) { 'Driver' { 'driver' } 'Firmware' { 'firmware' } 'MakerApp' { 'utility' } default { 'driver' } }
    $rows.Add([pscustomobject]@{
        Id = ('replay-{0:D4}' -f $i); Name = [string]$d.Model; Kind = $kind; Provider = [string]$d.Maker; InstalledVersion = [string]$d.RawVersion; MakerVersion = [string]$d.MakerVersion
        AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = ''; Evidence = 'Unchecked'; Category = [string]$d.Class; PnpClass = [string]$d.PnpClass; Enumerator = [string]$d.Enumerator
        PhysicalKey = (Get-ReplayGroupKey ([int]$d.Group)); NameSource = $(if ($d.PSObject.Properties['NameSource']) { [string]$d.NameSource } else { 'Unknown' }); PhysicalName = [string]$d.PhysicalName; HasProblem = [bool]$d.HasProblem; Method = [string]$d.Method; ConnectionState = 'Connected'
        PrivateHardwareIds = @($d.ProductIds); PrivateCompatibleIds = @(if ($d.PSObject.Properties['CompatibleIds']) { $d.CompatibleIds }); MatchDetails = ''; SourceName = ''; SourceUrl = $null; ActionTarget = $null; WindowsUpdateTitle = ''
        Description = ''; ReleaseNotes = ''; Cost = ''; ActionLabel = ''; CheckedAt = ''; ReplayIndex = $i
    })
}
$items = @($rows.ToArray())
# Round 12 (GPT Option B): on the owner's PC only, the replay runs the same isolated Windows Update scan the app runs
# and applies it to the exported records. Refused on CI: a runner's Windows Update says nothing about the owner's PC.
$wuSummary = 'not run'
if ($WindowsUpdateFromThisPc) {
    if ($env:GITHUB_ACTIONS) { Say 'FAIL -WindowsUpdateFromThisPc is for the owner''s PC, not CI'; exit 2 }
    $scan = Invoke-DeviceWatchUpdateSearchIsolated -TimeoutSeconds 300
    $merged = @(Merge-DeviceWatchUpdates -Items $items -ScanResult $scan)
    $offerIds = @(foreach ($u in @($scan.Updates)) { foreach ($h in @($u.HardwareIds)) { ([string]$h).ToUpperInvariant() } })
    for ($i = 0; $i -lt $items.Count; $i++) {
        foreach ($fld in @('Status', 'StatusLabel', 'AvailableVersion', 'WindowsUpdateTitle', 'MatchDetails', 'SourceName', 'ActionLabel', 'ActionTarget', 'ReleaseNotes', 'Method', 'CheckedAt', 'WindowsUpdateProof', 'WindowsUpdateProofAt', 'WindowsUpdatePolicy')) {
            $pp = $merged[$i].PSObject.Properties[$fld]; if ($pp) { $items[$i] | Add-Member -NotePropertyName $fld -NotePropertyValue $pp.Value -Force }
        }
        # The export keeps model-level IDs only. A Windows Update offer for the same chip under an ID form the export
        # dropped must not be read as "no offer", so any offer sharing the chip's vendor and device blocks the proof.
        if ([string]$items[$i].WindowsUpdateProof -eq 'NoOffer') {
            $chips = @(foreach ($h in @($items[$i].PrivateHardwareIds)) { $m = [regex]::Match([string]$h, '(?i)^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}|(?:USB|HID)\\VID_[0-9A-F]{4}&PID_[0-9A-F]{4}|HDAUDIO\\FUNC_01&VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4}|ACPI\\[A-Z0-9]+|SWC\\[^&\\]+)'); if ($m.Success) { $m.Value.ToUpperInvariant() } })
            if (@($chips | Where-Object { $c = $_; @($offerIds | Where-Object { $_.StartsWith($c) }).Count }).Count) { $items[$i] | Add-Member -NotePropertyName WindowsUpdateProof -NotePropertyValue 'NotProof' -Force }
        }
    }
    $wuSummary = 'success=' + [bool]$scan.Success + ' partial=' + [bool]$scan.Partial + ' cancelled=' + [bool]$scan.Cancelled + ' timedOut=' + [bool]$scan.TimedOut + ' restricted=' + [bool]$(if ($scan.PSObject.Properties['PolicyRestricted']) { $scan.PolicyRestricted } else { $true }) + ' (' + $(if ($scan.PSObject.Properties['PolicyReason']) { [string]$scan.PolicyReason } else { 'not reported' }) + ') optional=' + [bool]$(if ($scan.PSObject.Properties['IncludesOptional']) { $scan.IncludesOptional } else { $false }) + ' offers=' + @($scan.Updates).Count + ' noOfferProofs=' + @($items | Where-Object { [string]$_.WindowsUpdateProof -eq 'NoOffer' }).Count
}
Say ('windows-update ' + $wuSummary)
# Installed companion software comes from the export, never from the runner (G20).
$reader = { param($names, $publishers) foreach ($a in $apps) { if ([string]$a.Name -in @($names) -and (@($publishers).Count -eq 0 -or [string]$a.Publisher -in @($publishers))) { [pscustomobject]@{ Name = $a.Name; Publisher = $a.Publisher; Version = $a.Version } } } }.GetNewClosure()
$progress = @{ CancelRequested = $false; DeadlineUtc = [datetime]::UtcNow.AddSeconds($BudgetSeconds); DeadlineExceeded = $false; Phase = ''; Percent = 0 }
$registry = Join-Path ([IO.Path]::GetTempPath()) ('dw-replay-' + [guid]::NewGuid().ToString('N') + '.json')
$ctx = New-DeviceWatchCheckContext -ProgressState $progress -BoardMaker $boardMaker -BoardProduct $boardProduct -WindowsBuild ([int]$data.Platform.WindowsBuild) -Architecture ([string]$data.Platform.Architecture) -InstalledReader $reader -RegistryPath $registry -PreserveComponents -PhysicalBudgetSeconds ([int]($BudgetSeconds / 2))
$sw = [Diagnostics.Stopwatch]::StartNew(); $stageError = ''; $cards = @()
try {
    $null = Invoke-DeviceWatchHardwareProviders -Items @($items | Where-Object { $_.Kind -ne 'utility' }) -Context $ctx
    if ($SyntheticReasons -and $env:GITHUB_WORKFLOW -ne 'Claude acceptance replay') { foreach ($row in $items) { Write-Output ('SYNTHETIC after hardware stage ' + $row.ReplayIndex + ' [' + $ctx.WindowsBuild + ' ' + $ctx.Architecture + ' override=' + $ctx.PlatformOverride + ']: ' + [string]$row.Evidence + ' ' + [string]$row.MatchDetails) } }
    $items = @(Add-DeviceWatchSupportLinks -Items $items -SystemModel '' -BoardModel $boardProduct)
    Set-DeviceWatchEvidence $items
    $cards0 = @(Get-DeviceWatchPhysicalCards -Rows $items -ShowInternal)
    $makers = Invoke-DeviceWatchPhysicalProviders -Rows $items -Cards $cards0 -Context $ctx
    # G35: the replay judges exactly what the app shows, so validated provenance is enforced here too.
    $cards = @(Get-DeviceWatchPhysicalCards -Rows $items -MakerFindings $makers -ShowInternal -EnforceProvenance)
} catch { $stageError = $_.Exception.GetType().Name + ' in ' + [string]$_.InvocationInfo.MyCommand.Name + $(if ($_.Exception.PSObject.Properties['ParameterName']) { ' parameter ' + [string]$_.Exception.ParameterName } else { '' }) + ' line ' + $_.InvocationInfo.ScriptLineNumber } finally { Remove-Item -LiteralPath $registry, ($registry + '.bak') -Force -ErrorAction SilentlyContinue }
$sw.Stop(); Say ('pipeline ' + $(if ($stageError) { 'error:' + $stageError } else { 'ok' }) + ' ms=' + [int]$sw.Elapsed.TotalMilliseconds)
if ($stageError) { Say 'FAIL the pipeline raised an error'; exit 1 }

$generic = '^(|Not every relevant component could be verified\.?|Not verified|Review)$'
$fails = New-Object 'System.Collections.Generic.List[string]'
$code = @{ UpdateAvailable = 'UPD'; UpToDate = 'CUR'; Unsupported = 'UNS'; CantCheck = 'UNV' }
$comp = @{ UpdateAvailable = 0; UpToDate = 0; Unsupported = 0; CantCheck = 0 }
$recordResult = @{}; $recordDetail = @{}
# A dotted version (582.99, 1.0.37) is preferred; BIOS numbers (3301) and drive firmware (8B2QJXD7) have no dots,
# so the first word of three or more letters/digits that contains a digit is used for them.
function Get-ReplayVersion([string]$Text) {
    $m = [regex]::Match([string]$Text, '\d+(?:\.\d+)+')
    if ($m.Success) { $v = $m.Value; while ($v -match '^(.*\d)\.0$' -and @($v.Split('.')).Count -gt 2) { $v = $Matches[1] }; return $v }
    $w = [regex]::Match([string]$Text, '\b(?=[A-Za-z0-9]*\d)[A-Za-z0-9]{3,}\b')
    if ($w.Success) { return $w.Value.ToUpperInvariant() }
    ''
}
foreach ($row in $items) {
    $f = New-DWComponentFinding $row; $r = [string]$f.Result
    if (-not $comp.ContainsKey($r)) { $fails.Add('A2 component without one of the four results'); continue }
    $comp[$r]++
    if ($r -eq 'CantCheck' -and ([string]$f.Reason -match $generic)) { $fails.Add('A3 component "unable to verify" without a specific reason (record ' + $row.ReplayIndex + ')') }
    if ($r -in @('UpdateAvailable', 'UpToDate')) {
        $src = [string]$row.ActionTarget; if (-not $src) { $src = [string]$row.SourceUrl }
        $official = if ($row.PSObject.Properties['OfficialMaker']) { [string]$row.OfficialMaker } else { '' }
        $approved = ((Test-DeviceWatchMakerLink $src) -or (Test-DeviceWatchActionTarget $src) -or ($official -and (Test-DWOfficialSource $official $src)) -or ([string]$row.WindowsUpdateTitle))
        if ([string]$row.Evidence -notin @('Confirmed', 'Current') -or -not $approved) { $fails.Add('A4 component claim without Confirmed/Current evidence and an approved source (record ' + $row.ReplayIndex + ')') }
    }
    $recordResult[[int]$row.ReplayIndex] = $code[$r] + ' ' + [string]$f.Evidence
    $recordDetail[[int]$row.ReplayIndex] = [pscustomobject]@{ Result = $code[$r]; Evidence = [string]$f.Evidence; Scope = [string]$f.Scope; Version = (Get-ReplayVersion ([string]$row.AvailableVersion)); Installed = (Get-ReplayVersion ([string]$row.InstalledVersion)); WuOffer = [bool][string]$row.WindowsUpdateTitle; WuTitle = [string]$row.WindowsUpdateTitle; Why = ([string]$row.StatusLabel + ' | catalog=' + $(if ($row.PSObject.Properties['CatalogResult']) { [string]$row.CatalogResult } else { 'not checked' }) + ' | ' + [string]$f.Reason) }
}
# Physical devices. Withheld rows are physical devices too; they count as "unable to verify: name withheld".
$phys = @{ UpdateAvailable = 0; UpToDate = 0; Unsupported = 0; CantCheck = 0 }; $notConnected = 0
foreach ($c in $cards) {
    if ($c.ConnectionState -eq 'Disconnected') { $notConnected++; continue }
    if (-not $phys.ContainsKey([string]$c.Result)) { $fails.Add('A2 device without one of the four results'); continue }
    $phys[[string]$c.Result]++
    if ($c.Result -eq 'CantCheck' -and ([string]$c.Reason -match $generic)) {
        # Shape only (counts and codes), never names or reason text, so the line is safe in a public log.
        $cf = @(if ($c.PSObject.Properties['Findings']) { $c.Findings })
        $fails.Add('A3 device "unable to verify" without a specific reason (components=' + $cf.Count + ' internal=' + [bool]$c.Internal + ' results=' + ((@($cf | ForEach-Object { $code[[string]$_.Result] } | Sort-Object -Unique)) -join ',') + ')')
    }
}
# Companion apps (Round 9 review): every exported app gets its own result, from the finding the pipeline made for it.
# NONE = no connected device of that maker, so the app was not checked.
$catalog = Get-DeviceWatchMakerAppCatalog
$appResult = @{}
for ($ai = 0; $ai -lt $apps.Count; $ai++) {
    $a = $apps[$ai]; $key = ''
    foreach ($k in @($catalog.Keys)) { if ([string]$a.Name -in @($catalog[$k].Names) -and [string]$a.Publisher -in @($catalog[$k].Publishers)) { $key = [string]$k; break } }
    $products = @(if ($key -in @('LoopMIDI', 'RtpMIDI')) { 'TeVirtualMIDI' } elseif ($key) { $key })
    $hits = @($makers.Values | Where-Object { $_ -and [string]$_.Product -in $products -and (-not [string]$_.Installed -or [string]$_.Installed -eq [string]$a.Version) })
    # The RME "app" is RME's driver package: its own result is the RME driver rows' result (hardware stage).
    if (-not $hits.Count -and $key -eq 'RME') { $hits = @($items | Where-Object { [string]$_.Provider -match '(?i)^RME' -and [string]$_.Kind -eq 'driver' } | ForEach-Object { $cf = New-DWComponentFinding $_; [pscustomobject]@{ Result = $cf.Result; Evidence = $cf.Evidence; Reason = $cf.Reason; Published = [string]$_.AvailableVersion } }) }
    $codes = @($hits | ForEach-Object { $code[[string]$_.Result] } | Select-Object -Unique)
    if ($codes.Count -gt 1) { $fails.Add('A2 companion app ' + $ai + ' has conflicting results'); continue }
    if (-not $codes.Count) { $appResult[$ai] = [pscustomobject]@{ Result = 'NONE'; Evidence = ''; Version = '' }; continue }
    $h = $hits[0]
    # Shape of a failed publisher lookup (exception type and HTTP code only; no names or text).
    if ($h.PSObject.Properties['LookupFault'] -and [string]$h.LookupFault) { Say ('app ' + $ai + ' lookup fault: ' + ([string]$h.LookupFault -replace '[^A-Za-z0-9 ]', '')) }
    if (-not $codes[0]) { $fails.Add('A2 companion app ' + $ai + ' without one of the four results'); continue }
    if ($codes[0] -eq 'UNV' -and ([string]$h.Reason -match $generic)) { $fails.Add('A3 companion app ' + $ai + ' "unable to verify" without a specific reason') }
    if ($codes[0] -in @('UPD', 'CUR') -and [string]$h.Evidence -notin @('Confirmed', 'Current')) { $fails.Add('A4 companion app ' + $ai + ' claim without Confirmed/Current evidence') }
    $appResult[$ai] = [pscustomobject]@{ Result = $codes[0]; Evidence = [string]$h.Evidence; Version = (Get-ReplayVersion ([string]$h.Published)) }
}
# A withheld component of a device that also has visible components belongs to that device's card (G24).
$visibleGroups = @{}; foreach ($d in $devices) { $visibleGroups[[int]$d.Group] = $true }
$withheldGroups = @($withheld | ForEach-Object { [int]$_.Group } | Where-Object { -not $visibleGroups.ContainsKey($_) } | Select-Object -Unique).Count
$cardCount = @($cards | Where-Object { $_.ConnectionState -ne 'Disconnected' }).Count
$acc = $data.Accounting
if (-not $acc -or -not [bool]$acc.Balanced -or [int]$acc.InputRows -ne ($devices.Count + $withheld.Count)) { $fails.Add('A1 export accounting does not balance') }
Say ('records components=' + $devices.Count + ' withheld=' + $withheld.Count + ' inputRows=' + $(if ($acc) { [int]$acc.InputRows } else { 0 }))
Say ('components updateAvailable=' + $comp.UpdateAvailable + ' upToDate=' + $comp.UpToDate + ' unsupported=' + $comp.Unsupported + ' unableToVerify=' + $comp.CantCheck)
Say ('devices updateAvailable=' + $phys.UpdateAvailable + ' upToDate=' + $phys.UpToDate + ' unsupported=' + $phys.Unsupported + ' unableToVerify=' + $phys.CantCheck + ' notConnected=' + $notConnected + ' withheldDevices=' + $withheldGroups + ' (unable to verify: name withheld) totalDevices=' + ($cardCount + $withheldGroups))
foreach ($k in @($recordResult.Keys | Sort-Object)) { Say ('record ' + $k + ' ' + $recordResult[$k]) }
# Reasons contain names and versions: only for synthetic inventories in CI, never in the private replay workflow.
if ($SyntheticReasons -and $env:GITHUB_WORKFLOW -ne 'Claude acceptance replay') {
    foreach ($row in $items) { Write-Output ('SYNTHETIC record ' + $row.ReplayIndex + ': ' + [string](New-DWComponentFinding $row).Reason) }
    foreach ($k in @($makers.Keys)) { $m = $makers[$k]; if ($m) { Write-Output ('SYNTHETIC finding ' + [string]$m.Product + ' installed=' + [string]$m.Installed + ' published=' + [string]$m.Published + ' ' + [string]$m.Result + ': ' + [string]$m.Reason) } }
}
foreach ($k in @($appResult.Keys | Sort-Object)) { Say ('app ' + $k + ' ' + $appResult[$k].Result + ' ' + $appResult[$k].Evidence) }
if ($ResultsOut) {
    # PRIVATE: versions included, for the owner's own comparison. Never printed.
    $res = [ordered]@{ Records = @(foreach ($k in @($recordDetail.Keys | Sort-Object)) { [ordered]@{ Index = $k; Result = $recordDetail[$k].Result; Scope = $recordDetail[$k].Scope; Version = $recordDetail[$k].Version; Installed = $recordDetail[$k].Installed } })
                       Apps = @(foreach ($k in @($appResult.Keys | Sort-Object)) { [ordered]@{ Index = $k; Result = $appResult[$k].Result; Version = $appResult[$k].Version } }) }
    [IO.File]::WriteAllText($ResultsOut, ($res | ConvertTo-Json -Depth 5))
}
# G27: release acceptance needs an expected result for EVERY record, exactly once, from the same-day manual check.
$acceptance = 'NOT ESTABLISHED (no expected results from the same-day manual check)'
if ($ExpectedPath) {
    $bad = ''
    try { $expDoc = Read-ReplayJson $ExpectedPath } catch { $bad = 'expected results are not readable JSON' }
    if (-not $bad -and ($null -eq $expDoc -or -not $expDoc.PSObject.Properties['Records'])) { $bad = 'expected results have no Records list' }
    if (-not $bad) {
        $exp = @($expDoc.Records); $seen = @{}
        if ($exp.Count -eq 0) { $bad = 'expected results are empty' }
        foreach ($e in $exp) {
            if ($bad) { break }
            if ($null -eq $e.PSObject.Properties['Index'] -or $null -eq $e.PSObject.Properties['Result']) { $bad = 'an expected record lacks Index or Result'; break }
            $ix = 0; if (-not [int]::TryParse([string]$e.Index, [ref]$ix) -or $ix -lt 0 -or $ix -ge $devices.Count) { $bad = 'an expected Index is out of range'; break }
            if ($seen.ContainsKey($ix)) { $bad = 'an expected Index appears twice'; break }
            if ([string]$e.Result -notin @('UPD', 'CUR', 'UNS', 'UNV')) { $bad = 'an expected Result is not UPD, CUR, UNS or UNV'; break }
            if (-not $e.PSObject.Properties['Scope'] -or [string]$e.Scope -notin @('Driver', 'Firmware', 'MakerApp', 'Support')) { $bad = 'an expected record lacks its Scope (Driver, Firmware, MakerApp or Support)'; break }
            $ev = if ($e.PSObject.Properties['Version']) { Get-ReplayVersion ([string]$e.Version) } else { '' }
            # Round 12: Windows Update offers carry no version (Windows does not supply one); the expected result then
            # names the source instead, and DeviceWatch's claim must come from a Windows Update offer.
            if ($e.PSObject.Properties['Version'] -and [string]$e.Version -ceq 'Windows Update offer') { $ev = 'WU' }
            if ([string]$e.Result -eq 'UPD' -and -not $ev) { $bad = 'an expected "Update available" lacks the version that should be offered'; break }
            # Round 12: an external-source exception names a source that refuses automated clients. The expected result
            # stays the truth; a mismatch there is reported separately, and only when DeviceWatch made no claim.
            $ext = if ($e.PSObject.Properties['External']) { [string]$e.External } else { '' }
            $seen[$ix] = [pscustomobject]@{ Result = [string]$e.Result; Scope = [string]$e.Scope; Version = $ev; External = $ext }
        }
        if (-not $bad -and $seen.Count -ne $devices.Count) { $bad = 'expected results cover ' + $seen.Count + ' of ' + $devices.Count + ' records' }
    }
    $appSeen = @{}
    if (-not $bad) {
        $expApps = @(if ($expDoc.PSObject.Properties['Apps']) { $expDoc.Apps })
        if ($apps.Count -and -not $expDoc.PSObject.Properties['Apps']) { $bad = 'expected results have no Apps list for the exported companion apps' }
        foreach ($e in $expApps) {
            if ($bad) { break }
            if ($null -eq $e.PSObject.Properties['Index'] -or $null -eq $e.PSObject.Properties['Result']) { $bad = 'an expected app lacks Index or Result'; break }
            $ix = 0; if (-not [int]::TryParse([string]$e.Index, [ref]$ix) -or $ix -lt 0 -or $ix -ge $apps.Count) { $bad = 'an expected app Index is out of range'; break }
            if ($appSeen.ContainsKey($ix)) { $bad = 'an expected app Index appears twice'; break }
            if ([string]$e.Result -notin @('UPD', 'CUR', 'UNS', 'UNV', 'NONE')) { $bad = 'an expected app Result is not UPD, CUR, UNS, UNV or NONE'; break }
            $ev = if ($e.PSObject.Properties['Version']) { Get-ReplayVersion ([string]$e.Version) } else { '' }
            if ([string]$e.Result -eq 'UPD' -and -not $ev) { $bad = 'an expected app "Update available" lacks the version that should be offered'; break }
            $appSeen[$ix] = [pscustomobject]@{ Result = [string]$e.Result; Version = $ev }
        }
        if (-not $bad -and $appSeen.Count -ne $apps.Count) { $bad = 'expected results cover ' + $appSeen.Count + ' of ' + $apps.Count + ' companion apps' }
    }
    if ($bad) { $fails.Add('A5 ' + $bad); $acceptance = 'NOT ESTABLISHED (' + $bad + ')' }
    else {
        $miss = 0; $wrong = 0; $kinds = New-Object 'System.Collections.Generic.List[string]'
        # A wrong result code, a wrong scope or a wrong version on a claim is a false claim when DeviceWatch claimed
        # something, otherwise a miss. Only the opaque index and the kind of mismatch are printed.
        $judge = { param($what, $ix, $got, $want, $gotScope, $wantScope)
            $kind = ''
            if ($got.Result -ne $want.Result) { $kind = 'result' }
            elseif ($null -ne $wantScope -and $gotScope -ne $wantScope) { $kind = 'scope' }
            elseif ($want.Version -ceq 'WU' -and $got.Result -eq 'UPD') { if (-not ($got.PSObject.Properties['WuOffer'] -and $got.WuOffer)) { $kind = 'version' } }
            elseif ($want.Version -and $got.Result -in @('UPD', 'CUR') -and $got.Version -ne $want.Version) { $kind = 'version' }
            if (-not $kind) { return 0 }
            $kinds.Add($what + ' ' + $ix + ' ' + $kind)
            if ($got.Result -in @('UPD', 'CUR')) { return 2 } else { return 1 }
        }
        $exceptions = 0; $exKinds = New-Object 'System.Collections.Generic.List[string]'
        foreach ($ix in $seen.Keys) {
            $got = $recordDetail[[int]$ix]; if ($null -eq $got) { $miss++; $kinds.Add('record ' + $ix + ' result'); continue }
            $before = $kinds.Count
            $j = & $judge 'record' $ix $got $seen[$ix] $got.Scope $seen[$ix].Scope
            if ($j -eq 1 -and $seen[$ix].External -and $got.Result -eq 'UNV') { $exceptions++; $exKinds.Add('exception record ' + $ix + ' (' + $seen[$ix].External + ')'); $kinds.RemoveAt($kinds.Count - 1); continue }
            if ($j -eq 2) { $wrong++ } elseif ($j -eq 1) { $miss++ }
        }
        foreach ($ix in $appSeen.Keys) {
            $got = $appResult[[int]$ix]; if ($null -eq $got) { $miss++; $kinds.Add('app ' + $ix + ' result'); continue }
            $j = & $judge 'app' $ix $got $appSeen[$ix] $null $null
            if ($j -eq 2) { $wrong++ } elseif ($j -eq 1) { $miss++ }
        }
        foreach ($k in $kinds) { Say ('mismatch ' + $k) }
        foreach ($k in $exKinds) { Say $k }
        # PRIVATE, owner's PC only: why each mismatched record got its result (names and versions included). Never in
        # the public acceptance workflow, where only opaque codes may be printed.
        if ($ExplainMismatches -and $env:GITHUB_WORKFLOW -ne 'Claude acceptance replay') { foreach ($ix in @($recordDetail.Keys | Sort-Object)) { if ($recordDetail[$ix].WuOffer) { Write-Output ('DETAIL wu-offer record ' + $ix + ': ' + ($recordDetail[$ix].WuTitle -replace '\s+', ' ')) } } }
        if ($ExplainMismatches -and $env:GITHUB_WORKFLOW -ne 'Claude acceptance replay') { foreach ($k in $kinds) { if ($k -match '^record (\d+) ') { $d = $recordDetail[[int]$Matches[1]]; if ($d) { Write-Output ('DETAIL record ' + $Matches[1] + ' got ' + $d.Result + ': ' + $d.Why) } } } }
        Say ('expected checked=' + $seen.Count + ' apps=' + $appSeen.Count + ' misses=' + $miss + ' falseClaims=' + $wrong + ' externalExceptions=' + $exceptions)
        if ($miss -or $wrong) { $fails.Add('A5 manual check: ' + $miss + ' miss(es), ' + $wrong + ' false claim(s)'); $acceptance = 'FAILED' }
        elseif ($exceptions) { $acceptance = 'ESTABLISHED WITH ' + $exceptions + ' EXTERNAL-SOURCE EXCEPTION(S) (reported separately; see the exception lines)' }
        else { $acceptance = 'ESTABLISHED' }
    }
}
foreach ($f in @($fails | Select-Object -Unique)) { Say ('FAIL ' + $f) }
if ($fails.Count) { Say ('RELEASE ACCEPTANCE: ' + $acceptance); exit 1 }
Say 'PASS A1-A4 (pipeline integrity only; this alone is not release acceptance)'
Say ('RELEASE ACCEPTANCE: ' + $acceptance)
if ($acceptance -notlike 'ESTABLISHED*') { exit 3 }   # 3 = integrity passed, acceptance not established
