# CLAUDE (Phase 1 item 1): reusable provider architecture, refactored incrementally.
# Every provider declares Id, Makers, Stage, TestMatch and Invoke. The provider bodies are the existing,
# tested checkers (unchanged); this module only lists them and runs them in order. The app (Core scan and
# the physical view) and the acceptance replay call the SAME two runners, so the replay exercises the
# application's own decision pipeline.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Providers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Physical.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Makers.psm1')
# 0.7.1: the installed-apps reader lives in MakerEvidence. Makers imports it but does not re-export it, so the live
# app (which passes no reader) could not see it and silently read no package version. Import it here directly.
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.MakerEvidence.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.SourceMemory.psm1')
# Programme workstreams C-F: knowledge, universal discovery, evidence policy and optional AI assistance.
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Knowledge.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.DiscoveryEngine.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.AI.psm1')
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Evidence.psm1')   # G35: every claim is stamped with the provider that made it
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')   # 0.10: per-provider activity log lines
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Labels.psm1')   # 0.10: the owner's confirmed device labels feed discovery
function Get-DWClaimChangeSummary($Rows, $Before) {
    # How many rows a provider moved to "update available" / "up to date" (counts only; for the activity log).
    $now = Get-DWClaimSnapshot $Rows; $upd = 0; $cur = 0
    foreach ($k in @($now.Keys)) { if (-not $Before.ContainsKey($k) -or [string]$Before[$k] -ne [string]$now[$k]) { if ([string]$now[$k] -match '^Available\|Confirmed\|') { $upd++ } elseif ([string]$now[$k] -match '^Current\|Current\|') { $cur++ } } }
    return ('' + $upd + ' new update claim(s), ' + $cur + ' new up-to-date claim(s)')
}
function Get-DWPPValue($o, [string]$n, $d = $null) { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
# 0.7.1: Apps & Features keeps old driver-package entries after an upgrade. A "Windows Driver Package - <name>
# (<date> <version>)" entry whose date is not the installed driver's date shows the list is stale, and then nothing
# from it is used; otherwise the package version is used only when exactly one version remains. '' = not established.
function Select-DWInstalledPackageVersion {
    param([object[]]$Apps = @(), [string[]]$DriverDates = @())
    # A plain loop: "return" inside @(...) would discard its value and return nothing at all.
    $keep = New-Object 'System.Collections.Generic.List[object]'
    foreach ($a in @($Apps)) {
        if ($null -eq $a) { continue }
        $text = ([string](Get-DWPPValue $a 'Name' '')) + ' ' + ([string](Get-DWPPValue $a 'Version' ''))
        $m = [regex]::Match($text, '(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d+(?:\.\d+){1,3})')
        if ($m.Success -and @($DriverDates).Count) {
            # Driver packages write the date as MM/dd/yyyy; DriverDate is yyyy-MM-dd.
            $iso = $m.Groups[3].Value + '-' + $m.Groups[1].Value.PadLeft(2, '0') + '-' + $m.Groups[2].Value.PadLeft(2, '0')
            # A dated package entry that is not the installed driver means the list is out of date: then no entry,
            # dated or not, can be trusted to say what is installed.
            if ($iso -notin @($DriverDates)) { return '' }
        }
        $keep.Add($a)
    }
    $v = @($keep | ForEach-Object { $t = [string](Get-DWPPValue $_ 'Version' ''); $mm = [regex]::Match($t, '\d+(?:\.\d+){1,3}$'); if ($mm.Success) { $mm.Value } } | Select-Object -Unique)
    if ($v.Count -eq 1) { return $v[0] }
    return ''
}
function New-DWPipelineProvider {
    param([string]$Id, [string[]]$Makers, [ValidateSet('Hardware', 'Physical')][string]$Stage, [scriptblock]$TestMatch, [scriptblock]$Invoke)
    if (-not $Id -or -not $Makers.Count -or -not $TestMatch -or -not $Invoke) { throw 'Incomplete provider contract.' }
    [pscustomobject]@{ Id = $Id; Makers = $Makers; Stage = $Stage; TestMatch = $TestMatch; Invoke = $Invoke }
}
function New-DeviceWatchCheckContext {
    # Everything a provider may depend on that is not the device itself. The app fills it from this PC;
    # the acceptance replay fills it from the export (OS build, architecture, installed companion apps).
    [CmdletBinding()]
    param([hashtable]$ProgressState = @{}, [string]$BoardMaker = '', [string]$BoardProduct = '', [int]$WindowsBuild = 0, [string]$Architecture = '', [scriptblock]$InstalledReader = $null, [scriptblock]$Fetcher = $null, [scriptblock]$PageFetcher = $null, $SearchProvider = $null, [string]$RegistryPath = '', [switch]$PreserveComponents, [switch]$Refresh, [int]$DiscoveryCards = 15, [int]$PhysicalBudgetSeconds = 120, [hashtable]$Labels = @{})
    if (-not $ProgressState.ContainsKey('CancelRequested')) { $ProgressState.CancelRequested = $false }
    # G25: a platform given here (the replay's exported one) is applied to EVERY provider while the runners run.
    $override = [bool]($WindowsBuild -and $Architecture)
    $host0 = Get-DWHostPlatform
    if (-not $WindowsBuild) { $WindowsBuild = [int]$host0.Build }
    if (-not $Architecture) { $Architecture = [string]$host0.Arch }
    $Architecture = $Architecture.ToUpperInvariant()
    if (-not $RegistryPath) { $RegistryPath = Join-Path $(if ($env:DEVICEWATCH_DATA_ROOT) { $env:DEVICEWATCH_DATA_ROOT } else { [Environment]::GetFolderPath('LocalApplicationData') }) 'DeviceWatch\sources.json' }
    # Knowledge lives next to the remembered sources; AI assistance is whatever the user configured (normally none).
    $knowledgePath = Join-Path ([IO.Path]::GetDirectoryName($RegistryPath)) 'knowledge.json'
    $ai = $null; try { $ai = Get-DeviceWatchAiProvider } catch {}
    # G40: one request budget for optional services per scan (or per-device check), shared by every discovery.
    $budget = [hashtable]::Synchronized(@{ Search = 10; Ai = 8 })
    [pscustomobject]@{ ProgressState = $ProgressState; BoardMaker = $BoardMaker; BoardProduct = $BoardProduct; WindowsBuild = $WindowsBuild; Architecture = $Architecture; InstalledReader = $InstalledReader; Fetcher = $Fetcher; PageFetcher = $PageFetcher; SearchProvider = $SearchProvider; RegistryPath = $RegistryPath; KnowledgePath = $knowledgePath; AiProvider = $ai; Budget = $budget; PreserveComponents = [bool]$PreserveComponents; Refresh = [bool]$Refresh; DiscoveryCards = $DiscoveryCards; PhysicalBudgetSeconds = $PhysicalBudgetSeconds; Cache = @{}; PlatformOverride = $override; Labels = $Labels }
}
function Use-DWPlatform($ctx, [scriptblock]$Body) {
    if (-not $ctx.PlatformOverride) { return (& $Body) }
    $prev = Set-DeviceWatchPlatformOverride -Build $ctx.WindowsBuild -Architecture $ctx.Architecture
    try { return (& $Body) } finally { Restore-DeviceWatchPlatformOverride $prev }
}
function Get-DWPPDeadline($ctx, [int]$Seconds) {
    # G40: a per-device budget never runs past the scan's own overall deadline.
    $d = [datetime]::UtcNow.AddSeconds($Seconds); $p = $ctx.ProgressState
    if ($null -ne $p -and $p.ContainsKey('DeadlineUtc') -and [datetime]$p.DeadlineUtc -lt $d) { $d = [datetime]$p.DeadlineUtc }
    return $d
}
function Test-DWPPStop($ctx) { $p = $ctx.ProgressState; return ([bool]$p.CancelRequested -or ($p.ContainsKey('DeadlineUtc') -and [datetime]::UtcNow -ge [datetime]$p.DeadlineUtc)) }
# ---------------- Hardware stage: component rows (the 0.5.2 providers, unchanged) ----------------
function Get-DeviceWatchHardwareProviders {
    @(
        (New-DWPipelineProvider 'microsoft-catalog' @('*') 'Hardware' { param($items, $ctx) $true } {
            param($items, $ctx)
            $ctx.ProgressState.Phase = 'Checking Microsoft Update Catalog for newer drivers...'; $ctx.ProgressState.Percent = 70
            $budget = [int][Math]::Max(5, [Math]::Min(150, ([datetime]$ctx.ProgressState.DeadlineUtc - [datetime]::UtcNow).TotalSeconds - 25))
            $sel = if ($ctx.PreserveComponents) { @($items | Where-Object { -not (Test-DWInternalComponent $_) -and ((Get-DWMakerProfile @($_.Name)) -in @($null, 'RME')) }) } else { $items }
            Update-DeviceWatchCatalogDrivers -Items $sel -ProgressState $ctx.ProgressState -BudgetSeconds $budget }),
        (New-DWPipelineProvider 'samsung-ssd' @('Samsung') 'Hardware' { param($items, $ctx) $true } { param($items, $ctx) Update-DeviceWatchSamsungFirmware -Items $items -ProgressState $ctx.ProgressState }),
        (New-DWPipelineProvider 'asus-bios' @('ASUS') 'Hardware' { param($items, $ctx) [bool]$ctx.BoardMaker } { param($items, $ctx) Update-DeviceWatchAsusBios -Items $items -BoardMaker $ctx.BoardMaker -BoardProduct $ctx.BoardProduct -ProgressState $ctx.ProgressState }),
        (New-DWPipelineProvider 'nvidia' @('NVIDIA') 'Hardware' { param($items, $ctx) $true } { param($items, $ctx) Update-DeviceWatchNvidiaDrivers -Items $items -ProgressState $ctx.ProgressState }),
        (New-DWPipelineProvider 'rme' @('RME') 'Hardware' { param($items, $ctx) $true } { param($items, $ctx)
            # The installed RME driver package version, from the context's reader (export or this PC).
            $pkg = ''
            try {
                $e = (Get-DeviceWatchMakerAppCatalog).RME
                $apps = if ($ctx.InstalledReader) { @(& $ctx.InstalledReader @($e.Names) @($e.Publishers)) } elseif (Get-Command Get-DeviceWatchInstalledMakerApps -ErrorAction SilentlyContinue) { @(Get-DeviceWatchInstalledMakerApps -ExactNames @($e.Names) -ExactPublishers @($e.Publishers)) } else { @() }
                $dates = @($items | Where-Object { [string](Get-DWPPValue $_ 'Provider' '') -match '(?i)^RME' } | ForEach-Object { [string](Get-DWPPValue $_ 'DriverDate' '') } | Where-Object { $_ } | Select-Object -Unique)
                $pkg = Select-DWInstalledPackageVersion -Apps $apps -DriverDates $dates
            } catch {}
            Update-DeviceWatchRmeDrivers -Items $items -ProgressState $ctx.ProgressState -PackageVersion $pkg }),
        (New-DWPipelineProvider 'intel-wifi' @('Intel') 'Hardware' { param($items, $ctx) $true } { param($items, $ctx)
            $a = @{ Items = $items; ProgressState = $ctx.ProgressState; Cache = $ctx.Cache; WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture }; if ($ctx.Fetcher) { $a.Fetcher = $ctx.Fetcher }
            Update-DeviceWatchIntelWifiDrivers @a }),
        (New-DWPipelineProvider 'intel-bluetooth' @('Intel') 'Hardware' { param($items, $ctx) @($items | Where-Object { Test-DWIntelBluetoothRow $_ }).Count -gt 0 } { param($items, $ctx)
            $a = @{ Items = $items; ProgressState = $ctx.ProgressState; Cache = $ctx.Cache; WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture }; if ($ctx.Fetcher) { $a.Fetcher = $ctx.Fetcher }
            Update-DeviceWatchIntelBluetoothDrivers @a })
    )
}
function Invoke-DeviceWatchHardwareProviders {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Items = @(), $Context, [object[]]$Providers = @(Get-DeviceWatchHardwareProviders))
    $notices = New-Object 'System.Collections.Generic.List[string]'
    $null = Use-DWPlatform $Context {
        foreach ($p in $Providers) {
            if (Test-DWPPStop $Context) { break }
            if (-not (& $p.TestMatch $Items $Context)) { continue }
            $before = Get-DWClaimSnapshot $Items
            $psw = [Diagnostics.Stopwatch]::StartNew()
            try { $r = @(& $p.Invoke $Items $Context) | Where-Object { $null -ne $_ -and $_.PSObject.Properties['Notices'] } | Select-Object -Last 1 }
            catch { Write-DWActivity -Area ('provider ' + $p.Id) -Level 'Error' -Message ('failed after ' + $psw.ElapsedMilliseconds + ' ms') -ErrorRecord $_; throw }
            Set-DWChangedClaimProvenance -Rows $Items -Before $before -Provider $p.Id
            Write-DWActivity -Area ('provider ' + $p.Id) -Message ('finished in ' + $psw.ElapsedMilliseconds + ' ms; ' + (Get-DWClaimChangeSummary $Items $before) + $(if (@(Get-DWPPValue $r 'Notices' @()).Count) { '; notices: ' + ((@(Get-DWPPValue $r 'Notices' @()) | Select-Object -First 3) -join ' / ') } else { '' }))
            foreach ($n in @(Get-DWPPValue $r 'Notices' @())) { if ($n) { $notices.Add([string]$n) } }
        }
    }
    @($notices.ToArray())
}
# ---------------- Physical stage: one answer per physical device ----------------
function Get-DWCardNames($card) { @($card.Name) + @($card.Components | ForEach-Object { $_.Name }) }
function Test-DWCardAnswered($card, [hashtable]$makers) {
    if ($makers.ContainsKey($card.Id) -and [string]$makers[$card.Id].Result -in @('UpdateAvailable', 'UpToDate')) { return $true }
    return (@($card.Components | Where-Object { [string](Get-DWPPValue $_ 'Evidence' '') -in @('Confirmed', 'Current') }).Count -gt 0)
}
function Get-DWDellMonitorTarget($card) {
    # A connected Dell or Alienware monitor, identified by its EDID manufacturer code (MONITOR\DELxxxx) and a model
    # that matches Dell's monitor naming. Returns the model and the reviewed support page for it.
    if ($card.Internal -or [string](Get-DWPPValue $card 'ConnectionState' '') -eq 'Disconnected') { return $null }
    $dell = Resolve-DWManufacturer -HardwareIds @(@($card.Components) | ForEach-Object { @(Get-DWPPValue $_ 'PrivateHardwareIds' @()) })
    if ($null -eq $dell -or $dell.Id -ne 'dell' -or $dell.Basis -ne 'monitor EDID code') { return $null }
    foreach ($n in @(Get-DWCardNames $card)) {
        $pages = @(Get-DWSupportPageCandidates $dell ([string]$n -replace '\s*\(.*\)\s*$', '') 'Firmware')
        if ($pages.Count) {
            $src = @($card.Components | Where-Object { [string](Get-DWPPValue $_ 'NameSource' '') -eq 'MonitorEdid' }).Count -gt 0
            return [pscustomobject]@{ Maker = $dell; Model = [string]$pages[0].Model; Page = [string]$pages[0].Url; LabelTrusted = [bool]$src; HardwareIds = @(@($card.Components) | ForEach-Object { @(Get-DWPPValue $_ 'PrivateHardwareIds' @()) }) }
        }
    }
    return $null
}
function Get-DWDiscoveryTarget($card, $Labels = $null) {
    # Which component to look up, in which scope, with which installed version. Never Bluetooth or software
    # devices: their names can be chosen by the user (G23).
    if ($card.Internal -or [string](Get-DWPPValue $card 'ConnectionState' '') -eq 'Disconnected') { return $null }
    # 0.10: the owner's label, only when the device itself confirmed the model and the maker is known with official
    # domains. Discovery still finds and verifies the page on those domains; capped evidence can still never claim.
    if ($null -ne $Labels -and $Labels.Count) {
        $k = Get-DWCardKey $card
        if ($Labels.ContainsKey($k) -and [bool](Get-DWPPValue $Labels[$k] 'ModelConfirmed' $false)) {
            $l = $Labels[$k]; $km = Resolve-DWManufacturer -Names @([string]$l.Maker) -HardwareIds @()
            $c0 = @($card.Components | Select-Object -First 1)
            if ($null -ne $km -and @($km.Domains).Count -and $c0.Count -and (Test-DWSearchSafeLabel ([string]$l.Model))) {
                $scope = if ([string](Get-DWPPValue $c0[0] 'Kind' '') -eq 'firmware') { 'Firmware' } else { 'Driver' }
                return [pscustomobject]@{ Maker = [string]$km.Name; Model = [string]$l.Model; Scope = $scope; Installed = [string](Get-DWPPValue $c0[0] 'InstalledVersion' ''); RowId = [string](Get-DWPPValue $c0[0] 'Id' ''); LabelTrusted = $true; KMaker = $km; HardwareIds = @(Get-DWPPValue $c0[0] 'PrivateHardwareIds' @()) }
            }
        }
    }
    foreach ($c in @($card.Components)) {
        $enum = [string](Get-DWPPValue $c 'Enumerator' ''); $cat = [string](Get-DWPPValue $c 'Category' '')
        if ($enum -match '^(BTH|SWD|ROOT)' -or $cat -match '(?i)bluetooth') { return $null }
    }
    foreach ($c in @($card.Components | Where-Object { [string](Get-DWPPValue $_ 'Evidence' '') -notin @('Confirmed', 'Current') })) {
        $maker = @(Get-DeviceWatchDiscoveryMaker ([string](Get-DWPPValue $c 'Provider' '')))
        # Workstream C: makers beyond the 0.6 list are identified from what Windows reports (hardware vendor ID,
        # monitor EDID code, driver manufacturer/provider) through the knowledge engine. Inbox Microsoft drivers are
        # never looked up as if Microsoft made the device.
        $km = $null
        if (-not $maker.Count) {
            $km = Resolve-DWManufacturer -Names @([string](Get-DWPPValue $c 'Manufacturer' ''), [string](Get-DWPPValue $c 'Provider' '')) -HardwareIds @(Get-DWPPValue $c 'PrivateHardwareIds' @())
            if ($null -eq $km -or $km.Id -eq 'microsoft' -or -not @($km.Domains).Count) { continue }
            $maker = @($km.Name)
        }
        $scope = if ([string](Get-DWPPValue $c 'Kind' '') -eq 'firmware') { 'Firmware' } else { 'Driver' }
        # G28: the label sent to a search provider must come from the maker (device descriptor, EDID or the
        # driver's own INF description), never from a name the user could have set.
        $src = [string](Get-DWPPValue $c 'NameSource' '')
        $cname = [string](Get-DWPPValue $c 'Name' '')
        $trusted = ($src -in @('DeviceReported', 'MonitorEdid', 'InfDescription')) -and (Test-DWSearchSafeLabel $cname)
        $model = if ($trusted) { $cname } else { @(@($cname, $card.Name) | Where-Object { Test-DWSearchSafeLabel ([string]$_) } | Select-Object -First 1) }
        if (-not $model) { return $null }
        $installed = [string](Get-DWPPValue $c 'MakerVersion' ''); if (-not $installed) { $installed = [string](Get-DWPPValue $c 'InstalledVersion' '') }
        return [pscustomobject]@{ Maker = $maker[0]; Model = [string]@($model)[0]; Scope = $scope; Installed = $installed; RowId = [string](Get-DWPPValue $c 'Id' ''); LabelTrusted = [bool]$trusted; KMaker = $km; HardwareIds = @(Get-DWPPValue $c 'PrivateHardwareIds' @()) }
    }
    return $null
}
function Get-DeviceWatchPhysicalProviders {
    @(
        (New-DWPipelineProvider 'maker-profiles' @('PreSonus', 'Elgato', 'Jabra', 'M-Audio', 'teVirtualMIDI') 'Physical' {
            param($card, $ctx) $p = Get-DWMakerProfile (Get-DWCardNames $card); [bool]($p -and $p -ne 'RME')   # RME: the 0.5.2 hardware provider keeps its verified evidence
        } {
            param($card, $ctx, $rows, $makers)
            $names = Get-DWCardNames $card
            $ctx.ProgressState.Phase = 'Checking publisher for ' + $card.Name + '...'
            $a = @{ Names = $names; Cache = $ctx.Cache; ProgressState = $ctx.ProgressState; Refresh = $ctx.Refresh; Architecture = $ctx.Architecture; WindowsBuild = $ctx.WindowsBuild }
            if ($ctx.InstalledReader) { $a.InstalledReader = $ctx.InstalledReader }; if ($ctx.Fetcher) { $a.Fetcher = $ctx.Fetcher }
            $f = Get-DeviceWatchMakerFinding @a
            if ($null -eq $f) { return }
            $rec = @{ Finding = $f; Names = $names; Installed = [string]$f.Installed; SearchProvider = $ctx.SearchProvider; RegistryPath = $ctx.RegistryPath; DeadlineUtc = [datetime]::UtcNow.AddSeconds(20); WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture; TrustedLabel = (Get-DWMakerProfileLabel $names) }
            if ($ctx.PageFetcher) { $rec.Fetcher = $ctx.PageFetcher }
            $f = Invoke-DeviceWatchSourceRecovery @rec
            [void](Save-DeviceWatchUsedSource $f $names -RegistryPath $ctx.RegistryPath)
            $makers[$card.Id] = $f
        }),
        (New-DWPipelineProvider 'asus-board-drivers' @('ASUS') 'Physical' { param($card, $ctx) $false } { param($card, $ctx, $rows, $makers) }),   # runs once per scan, see below
        # Workstream G: Dell monitor firmware, built on the knowledge and discovery engines (no Dell-specific parser).
        # Firmware is its own scope: the monitor's Windows driver (an INF) is never read as its firmware.
        (New-DWPipelineProvider 'dell-monitor-firmware' @('Dell') 'Physical' { param($card, $ctx) $null -ne (Get-DWDellMonitorTarget $card) } {
            param($card, $ctx, $rows, $makers)
            if ($makers.ContainsKey($card.Id)) { return }
            $t = Get-DWDellMonitorTarget $card; if ($null -eq $t) { return }
            $ctx.ProgressState.Phase = 'Checking Dell firmware for ' + $t.Model + '...'
            $dc = @{ KnowledgePath = $ctx.KnowledgePath; SearchProvider = $ctx.SearchProvider; AiProvider = $ctx.AiProvider; Budget = $ctx.Budget; ProgressState = $ctx.ProgressState; DeadlineUtc = (Get-DWPPDeadline $ctx 25); WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture }
            if ($ctx.PageFetcher) { $dc.Fetcher = $ctx.PageFetcher }
            $r = Invoke-DeviceWatchDiscovery -Maker $t.Maker -Model $t.Model -Scope 'Firmware' -Installed '' -LabelTrusted $t.LabelTrusted -HardwareIds @($t.HardwareIds) -Context $dc
            $page = if ($r.SourceUrl) { $r.SourceUrl } else { [string]$t.Page }
            $how = ' Windows cannot read a monitor''s firmware version, so compare it on the monitor (Menu > Others > Display Info) or in Dell Display and Peripheral Manager. Nothing is installed by DeviceWatch.'
            $makers[$card.Id] = [pscustomobject]@{ Product = 'Dell ' + $t.Model; Scope = 'Firmware'; Installed = ''; Published = [string]$r.Published; Result = $(if ($r.Result -eq 'UpdateAvailable') { 'UpdateAvailable' } else { 'CantCheck' }); Evidence = $(if ($r.Evidence -in @('Possible', 'Confirmed')) { $r.Evidence } else { 'Unavailable' })
                Reason = (([string]$r.Reason) + $how).Trim(); SourceUrl = $page; SourceDate = ''; UpdateMethod = 'Dell Display and Peripheral Manager, or the firmware package on Dell''s page.'; OfficialMaker = 'Dell'; OfficialDomains = @($t.Maker.Domains); EvidenceKind = $(if ($r.EvidenceKind) { [string]$r.EvidenceKind } else { 'GenericPage' })
                Record = $(if ($r.Found -and $r.SourceUrl) { [pscustomobject]@{ Engine = 'knowledge'; Maker = 'Dell'; MakerId = 'dell'; Model = $t.Model; Scope = 'Firmware'; Url = [string]$r.SourceUrl; Recipe = 'discovery' } } else { $null }) }
        }),
        (New-DWPipelineProvider 'official-page-discovery' @('*') 'Physical' {
            param($card, $ctx) $null -ne (Get-DWDiscoveryTarget $card (Get-DWPPValue $ctx 'Labels' $null))
        } {
            param($card, $ctx, $rows, $makers)
            if (Test-DWCardAnswered $card $makers) { return }
            $t = Get-DWDiscoveryTarget $card (Get-DWPPValue $ctx 'Labels' $null); if ($null -eq $t) { return }
            $row = @($rows | Where-Object { [string](Get-DWPPValue $_ 'Id' '') -eq $t.RowId } | Select-Object -First 1)
            if (-not $row.Count) { return }; $row = $row[0]
            $note = { param($o, $n, $v) $o | Add-Member NoteProperty $n $v -Force }
            $ctx.ProgressState.Phase = 'Looking for ' + $card.Name + ' on ' + $t.Maker + '''s site...'
            if ($null -ne $t.KMaker) {
                # Universal discovery (knowledge, sitemaps, optional search and AI), capped by the evidence policy.
                $dc = @{ KnowledgePath = $ctx.KnowledgePath; SearchProvider = $ctx.SearchProvider; AiProvider = $ctx.AiProvider; Budget = $ctx.Budget; ProgressState = $ctx.ProgressState; DeadlineUtc = (Get-DWPPDeadline $ctx 30); WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture }
                if ($ctx.PageFetcher) { $dc.Fetcher = $ctx.PageFetcher }
                $r = Invoke-DeviceWatchDiscovery -Maker $t.KMaker -Model $t.Model -Scope $t.Scope -Installed $t.Installed -LabelTrusted $t.LabelTrusted -HardwareIds @($t.HardwareIds) -Context $dc
                & $note $row 'EvidenceKind' ([string]$r.EvidenceKind)
                if ($r.Result -in @('UpdateAvailable', 'UpToDate') -and -not [string](Get-DWPPValue $row 'WindowsUpdateTitle' '')) {
                    & $note $row 'Status' $(if ($r.Result -eq 'UpdateAvailable') { 'Available' } else { 'Current' }); & $note $row 'Evidence' $r.Evidence; & $note $row 'AvailableVersion' $r.Published
                } elseif ($r.Evidence -eq 'Possible' -and [string](Get-DWPPValue $row 'Evidence' '') -in @('Unchecked', 'Unavailable', '')) { & $note $row 'Evidence' 'Possible'; if ($r.Published) { & $note $row 'AvailableVersion' $r.Published } }
                & $note $row 'MatchDetails' ((([string](Get-DWPPValue $row 'MatchDetails' '')) + ' ' + [string]$r.Reason).Trim())
                if ($r.Found -and $r.SourceUrl) { & $note $row 'SourceName' ($t.KMaker.Name + ' official page'); & $note $row 'SourceUrl' $r.SourceUrl; & $note $row 'ActionTarget' $r.SourceUrl; & $note $row 'ActionLabel' 'Open the official page'; & $note $row 'OfficialMaker' $t.KMaker.Name; & $note $row 'OfficialDomains' @($t.KMaker.Domains)
                    # G38: the page can be marked "Wrong page" in the app; that rejection is kept per maker, model and scope.
                    & $note $row 'SourceRecord' ([pscustomobject]@{ Engine = 'knowledge'; Maker = $t.KMaker.Name; MakerId = $t.KMaker.Id; Model = $t.Model; Scope = $t.Scope; Url = [string]$r.SourceUrl; Recipe = 'discovery' }) }
                & $note $row 'ManufacturerCheckedAt' ([datetime]::UtcNow.ToString('o'))
                return
            }
            $saved = Get-DeviceWatchRememberedSource -Product $t.Maker -Names @($t.Model) -Scope $t.Scope -RegistryPath $ctx.RegistryPath
            if ($null -eq $saved -and $null -eq $ctx.SearchProvider) {
                & $note $row 'MatchDetails' ((([string](Get-DWPPValue $row 'MatchDetails' '')) + ' Unable to verify: no official ' + $t.Maker + ' page is known for this model yet and web search is not configured.').Trim()); return
            }
            $a = @{ Maker = $t.Maker; Model = $t.Model; Scope = $t.Scope; Installed = $t.Installed; SearchProvider = $ctx.SearchProvider; RegistryPath = $ctx.RegistryPath; DeadlineUtc = (Get-DWPPDeadline $ctx 25); WindowsBuild = $ctx.WindowsBuild; Architecture = $ctx.Architecture; LabelTrusted = $t.LabelTrusted }
            if ($ctx.PageFetcher) { $a.Fetcher = $ctx.PageFetcher }
            $r = Find-DeviceWatchOfficialRelease @a
            # The verdict lands on the component row itself, so the card's answer follows the normal rules.
            if ($r.Result -in @('UpdateAvailable', 'UpToDate') -and -not [string](Get-DWPPValue $row 'WindowsUpdateTitle' '')) {
                & $note $row 'Status' $(if ($r.Result -eq 'UpdateAvailable') { 'Available' } else { 'Current' })
                & $note $row 'Evidence' $r.Evidence
                & $note $row 'AvailableVersion' $r.Published
                & $note $row 'StatusLabel' $(if ($r.Result -eq 'UpdateAvailable') { 'Newer ' + $t.Maker + ' ' + $t.Scope.ToLowerInvariant() + ': ' + $r.Published } else { 'Latest ' + $t.Maker + ' ' + $t.Scope.ToLowerInvariant() + ' installed' })
            } elseif ($r.Evidence -eq 'Possible' -and [string](Get-DWPPValue $row 'Evidence' '') -in @('Unchecked', 'Unavailable', '')) { & $note $row 'Evidence' 'Possible' }
            & $note $row 'MatchDetails' $(if ($r.Result -in @('UpdateAvailable', 'UpToDate')) { [string]$r.Reason } else { ((([string](Get-DWPPValue $row 'MatchDetails' '')) + ' ' + [string]$r.Reason).Trim()) })
            if ($r.Found -and $r.SourceUrl) { & $note $row 'SourceName' ($t.Maker + ' official page'); & $note $row 'SourceUrl' $r.SourceUrl; & $note $row 'ActionTarget' $r.SourceUrl; & $note $row 'ActionLabel' 'Open the official page'; & $note $row 'OfficialMaker' $t.Maker; & $note $row 'SourceRecord' $r.Record }
            & $note $row 'ManufacturerCheckedAt' ([datetime]::UtcNow.ToString('o'))
        })
    )
}
function Invoke-DeviceWatchPhysicalProviders {
    # Runs the physical-stage providers over the cards built from the component rows. Returns the per-card
    # findings (the app passes them to Get-DeviceWatchPhysicalCards). Rows are updated in place by the
    # ASUS board-driver provider. Bounded by its own deadline; baseline results are never lost.
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Rows = @(), [AllowEmptyCollection()][object[]]$Cards = @(), $Context, [object[]]$Providers = @(Get-DeviceWatchPhysicalProviders), [switch]$SkipBoard)
    $makers = @{}; $ps = $Context.ProgressState
    $null = Use-DWPlatform $Context {
    $ps.DeadlineUtc = [datetime]::UtcNow.AddSeconds($Context.PhysicalBudgetSeconds); $ps.DeadlineExceeded = $false
    $boardCardId = $null
    if (-not $SkipBoard -and $Context.BoardMaker -and -not (Test-DWPPStop $Context)) {
        $ps.Phase = 'Checking the motherboard maker''s driver list...'
        $ba = @{ BoardMaker = $Context.BoardMaker; BoardProduct = $Context.BoardProduct; WindowsBuild = $Context.WindowsBuild; Architecture = $Context.Architecture; ProgressState = $ps }
        if ($Context.Fetcher) { $ba.Fetcher = $Context.Fetcher }
        $board = Get-DeviceWatchAsusBoardPackages @ba
        $cmp = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows $Rows -BoardProduct $Context.BoardProduct -WindowsBuild $Context.WindowsBuild
        if ($board.Complete) { [void](Save-DeviceWatchUsedSource ([pscustomobject]@{ Product = 'ASUS board'; Scope = 'Driver'; SourceUrl = $board.Url; Reason = 'listed' }) @($Context.BoardProduct) -RegistryPath $Context.RegistryPath) }
        $beforeBoard = Get-DWClaimSnapshot $Rows
        Set-DeviceWatchAsusBoardFindings -Rows $Rows -Comparison $cmp -PageUrl $board.Url
        Set-DWChangedClaimProvenance -Rows $Rows -Before $beforeBoard -Provider 'asus-board-drivers'
        Write-DWActivity -Area 'provider asus-board-drivers' -Message ('Board driver list ' + $(if ($board.Complete) { 'read: ' + @($board.Packages).Count + ' packages, ' + $cmp.Mapped + ' compared, ' + $cmp.Unmapped + ' newer than the local package map; ' + @($cmp.Findings).Count + ' installed driver(s) matched by hardware ID' } else { 'not read: ' + [string]$board.Reason }) + '; ' + (Get-DWClaimChangeSummary $Rows $beforeBoard))
        if ($board.Complete) {
            # Detail: which installed drivers (by vendor) the board list did and did not cover. Vendor names are public.
            $matchedIds = @{}; foreach ($bf in @($cmp.Findings)) { $matchedIds[[string]$bf.RowId] = [string]$bf.Result }
            $byVendor = @($Rows | Where-Object { [string](Get-DWPPValue $_ 'Kind' '') -eq 'driver' -and [string](Get-DWPPValue $_ 'Provider' '') -notmatch '^(?i)Microsoft' } | Group-Object { ([string](Get-DWPPValue $_ 'Provider' 'unknown') -split '[\s,]+')[0] })
            foreach ($g in $byVendor) { $hit = @($g.Group | Where-Object { $matchedIds.ContainsKey([string]$_.Id) }); Write-DWActivity -Area 'provider asus-board-drivers' -Level 'Detail' -Message ($g.Name + ': ' + $g.Count + ' driver(s), ' + $hit.Count + ' matched on the board list' + $(if ($hit.Count) { ' (' + ((@($hit | ForEach-Object { $matchedIds[[string]$_.Id] }) | Group-Object | ForEach-Object { $_.Name + ' ' + $_.Count }) -join ', ') + ')' } else { '' })) }
        }
        $boardCard = @($Cards | Where-Object { $_.Name -eq 'System BIOS / UEFI' } | Select-Object -First 1)
        if ($boardCard.Count -eq 1 -and $board.Url) {
            $f = @($cmp.Findings); $upd = @($f | Where-Object Result -eq 'UpdateAvailable').Count; $cur = @($f | Where-Object Result -eq 'UpToDate').Count
            $summary = if ($cmp.Mapped) { 'ASUS lists ' + @($board.Packages).Count + ' driver packages for this board; ' + $f.Count + ' installed device(s) matched by hardware ID: ' + $upd + ' with a newer ASUS driver, ' + $cur + ' current.' + $(if ($cmp.Unmapped) { ' ' + $cmp.Unmapped + ' package(s) are newer than the local package map and were not compared.' } else { '' }) } else { $board.Reason }
            $boardCardId = $boardCard[0].Id
            $makers[$boardCardId] = [pscustomobject]@{ Product = 'ASUS board'; Scope = 'Driver packages'; Installed = 'Per device'; Published = 'Per device'; Result = 'CantCheck'; Evidence = 'Unavailable'; Reason = $summary; SourceUrl = $board.Url; SourceDate = ''; UpdateMethod = 'Open the board''s driver page.' }
        }
    }
    # Cards rebuilt after the board step so its row updates count as answers.
    $current = @(ConvertTo-DeviceWatchPhysicalView -Rows $Rows -ShowInternal)   # Physical module: no dependency on the UI layer
    $byId = @{}; foreach ($c in $Cards) { $byId[$c.Id] = $c }
    $discovered = 0
    foreach ($card in $current) {
        if (Test-DWPPStop $Context) { $ps.DeadlineExceeded = $true; break }
        if ($card.Id -eq $boardCardId -or [string](Get-DWPPValue $card 'ConnectionState' '') -eq 'Disconnected') { continue }
        foreach ($p in $Providers) {
            if ($p.Id -eq 'official-page-discovery' -and $discovered -ge $Context.DiscoveryCards) { continue }
            if (-not (& $p.TestMatch $card $Context)) { continue }
            if ($p.Id -eq 'official-page-discovery') { if (Test-DWCardAnswered $card $makers) { continue }; $discovered++ }
            $beforeRows = Get-DWClaimSnapshot $Rows; $beforeFinding = if ($makers.ContainsKey($card.Id)) { $makers[$card.Id] } else { $null }
            $csw = [Diagnostics.Stopwatch]::StartNew()
            try { $null = & $p.Invoke $card $Context $Rows $makers }   # providers report through $makers and the rows only
            catch { Write-DWActivity -Area ('provider ' + $p.Id) -Level 'Error' -Message ('failed for ' + (Get-DWActivityName $card) + ' after ' + $csw.ElapsedMilliseconds + ' ms') -ErrorRecord $_; throw }
            Write-DWActivity -Area ('provider ' + $p.Id) -Message ((Get-DWActivityName $card) + ': ' + $(if ($makers.ContainsKey($card.Id) -and -not [object]::ReferenceEquals($makers[$card.Id], $beforeFinding)) { [string]$makers[$card.Id].Result + ' (' + [string]$makers[$card.Id].Evidence + ')' } else { 'no answer' }) + ' in ' + $csw.ElapsedMilliseconds + ' ms')
            Set-DWChangedClaimProvenance -Rows $Rows -Before $beforeRows -Provider $p.Id   # unregistered providers (discovery) never gain provenance
            if ($makers.ContainsKey($card.Id) -and -not [object]::ReferenceEquals($makers[$card.Id], $beforeFinding) -and -not [string](Get-DWPPValue $makers[$card.Id] 'EvidenceKind' '')) { Set-DWProvenance $makers[$card.Id] $p.Id }
            if ($makers.ContainsKey($card.Id) -and $p.Id -ne 'official-page-discovery' -and [string]$makers[$card.Id].Result -in @('UpdateAvailable', 'UpToDate')) { break }
        }
    }
    }
    return , $makers
}
Export-ModuleMember -Function Select-DWInstalledPackageVersion, New-DWPipelineProvider, New-DeviceWatchCheckContext, Get-DeviceWatchHardwareProviders, Invoke-DeviceWatchHardwareProviders, Get-DeviceWatchPhysicalProviders, Invoke-DeviceWatchPhysicalProviders, Get-DWDiscoveryTarget
