#requires -Version 5.1
# CLAUDE-AUTHORED gate for the 0.10 owner requirements (dark mode, activity log, Software tab, old devices, devices
# added by hand, version label, Windows built-ins, included drivers, virtual drivers, Intel Bluetooth, status filters).
# Offline and synthetic only: every device, page and program below is invented.
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$script:n = 0; $script:fail = 0
function Check([string]$Id, [bool]$Ok, [string]$What) { $script:n++; if ($Ok) { Write-Output ('PASS ' + $Id + ' ' + $What) } else { $script:fail++; Write-Output ('FAIL ' + $Id + ' ' + $What) } }
$tmpRoot = Join-Path ([IO.Path]::GetTempPath()) ('dw010-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tmpRoot)
$env:DEVICEWATCH_DATA_ROOT = Join-Path $tmpRoot 'data'
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.PhysicalApp.psm1') -Force
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Makers.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.ProviderPipeline.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Physical.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Classify.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Settings.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Version.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.ActivityLog.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Software.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Tape.psm1')
function Key([string]$s) { $sha = [Security.Cryptography.SHA256]::Create(); try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() } }
function Row([string]$name, [string]$provider, [hashtable]$extra = @{}) {
    $h = [ordered]@{ Id = ('r-' + (Key $name).Substring(0, 12)); Name = $name; Kind = 'driver'; Provider = $provider; InstalledVersion = '1.0.0.1'; AvailableVersion = 'Not verified'; Status = 'Review'; Evidence = 'Unchecked'; MatchDetails = 'No matching offer was returned by the configured Windows Update source.'; PhysicalKey = (Key ('container|' + $name)); ConnectionState = 'Connected'; PnpClass = 'MEDIA'; Enumerator = 'USB'; PrivateHardwareIds = @() }
    foreach ($k in $extra.Keys) { $h[$k] = $extra[$k] }
    [pscustomobject]$h
}

# ---- 7, 8, 9: classification (presentation only; component findings unchanged) ----
$rows = @(
    (Row 'Microsoft Streaming Service Proxy' 'Microsoft' @{ PnpClass = 'MEDIA'; Enumerator = 'SW'; InstalledVersion = '10.0.26100.1' }),
    (Row 'Microsoft Bluetooth Enumerator' 'Microsoft' @{ PnpClass = 'Bluetooth'; Enumerator = 'BTH'; InstalledVersion = '10.0.26100.1' }),
    (Row 'Bluetooth Device (RFCOMM Protocol TDI)' 'Microsoft' @{ PnpClass = 'Bluetooth'; Enumerator = 'BTH'; InstalledVersion = '10.0.26100.1' }),
    (Row 'Bluetooth LE Generic Attribute Service' 'Microsoft' @{ PnpClass = 'Bluetooth'; Enumerator = 'BTHLEDEVICE'; InstalledVersion = '10.0.26100.1' }),
    (Row 'Example USB Headset' 'Microsoft' @{ PnpClass = 'MEDIA'; Enumerator = 'USB'; InstalledVersion = '10.0.26100.1' }),
    (Row 'teVirtualMIDI - Virtual MIDI Driver x64' 'Tobias Erichsen' @{ PnpClass = 'MEDIA'; Enumerator = 'ROOT' }),
    (Row 'Example Virtual Speakers' 'Example Audio Co' @{ PnpClass = 'MEDIA'; Enumerator = 'SWD' }),
    (Row 'NVIDIA High Definition Audio' 'NVIDIA' @{ PnpClass = 'MEDIA'; Enumerator = 'HDAUDIO' }),
    (Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' @{ PnpClass = 'MEDIA'; Enumerator = 'HDAUDIO' }),
    (Row 'Example Webcam' 'Example Cam Ltd' @{ PnpClass = 'Camera'; Enumerator = 'USB' })
)
$beforeFindings = @($rows | ForEach-Object { (New-DWComponentFinding $_).Result }) -join ','
$cards = @(Get-DeviceWatchPhysicalCards -Rows $rows -ShowInternal)
$by = @{}; foreach ($cd in $cards) { $by[$cd.Name] = $cd }
$afterFindings = @($rows | ForEach-Object { (New-DWComponentFinding $_).Result }) -join ','
$builtin = @('Microsoft Streaming Service Proxy', 'Microsoft Bluetooth Enumerator', 'Bluetooth Device (RFCOMM Protocol TDI)', 'Bluetooth LE Generic Attribute Service')
Check 'C-010-07' (@($builtin | Where-Object { $by[$_].Category -eq 'WindowsBuiltin' -and $by[$_].Internal -and -not $by[$_].Counted -and $by[$_].GroupLabel -eq 'Windows internal components' -and $by[$_].Reason -match '^Part of Windows' }).Count -eq 4 -and $by['Example USB Headset'].Category -eq 'Device' -and $by['Example USB Headset'].Counted) ('Windows'' own software devices (streaming proxy, Bluetooth enumerators and protocol layers) are filed with the Windows internal components and say "Part of Windows"; a real device that uses a Microsoft driver stays in the list')
Check 'C-010-08' ($by['NVIDIA High Definition Audio'].Category -eq 'Included' -and -not $by['NVIDIA High Definition Audio'].Counted -and $by['NVIDIA High Definition Audio'].Reason -match 'graphics driver' -and $by['Realtek(R) Audio'].Category -eq 'OnboardAudio' -and $by['Realtek(R) Audio'].Reason -match 'motherboard or PC maker' -and $by['Realtek(R) Audio'].Counted) ('NVIDIA HDMI audio is shown as included with the graphics driver (not counted as unable to verify); Realtek onboard audio points to the board maker and stays counted')
Check 'C-010-09' ($by['teVirtualMIDI - Virtual MIDI Driver x64'].Category -eq 'Virtual' -and $by['Example Virtual Speakers'].Category -eq 'Virtual' -and $by['Example Webcam'].Category -eq 'Device' -and $by['teVirtualMIDI - Virtual MIDI Driver x64'].GroupLabel -eq 'Virtual drivers') ('Virtual drivers (named ones and any non-Microsoft device on the ROOT/SWD bus) move to the Software tab; real hardware does not')
Check 'C-010-RES' ($beforeFindings -eq $afterFindings -and @($cards | Where-Object Result -ne 'CantCheck').Count -eq 0) ('Classification changes labels only: every component finding and card result is unchanged (' + $afterFindings + ')')
$upd = Row 'Microsoft Streaming Clock Proxy' 'Microsoft' @{ Status = 'Available'; Evidence = 'Confirmed'; AvailableVersion = '10.0.26100.9'; WindowsUpdateTitle = 'Example Windows offer'; ActionTarget = 'ms-settings:windowsupdate'; EvidenceKind = 'WindowsUpdate'; EvidenceProvider = 'windows-update' }
$uc = @(Get-DeviceWatchPhysicalCards -Rows @($upd) -ShowInternal -EnforceProvenance)[0]
Check 'C-010-07b' ($uc.Result -eq 'UpdateAvailable' -and $uc.GroupLabel -eq 'Updates available' -and $uc.Reason -notmatch '^Part of Windows') ('A confirmed update for a Windows part is never hidden or relabelled')

# ---- 10: Intel Bluetooth ----
$wifi = Row 'Intel(R) Wi-Fi 6E AX211 160MHz' 'Intel' @{ PnpClass = 'Net'; Enumerator = 'PCI'; InstalledVersion = '23.60.0.10'; PrivateHardwareIds = @('PCI\VEN_8086&DEV_51F1') }
$btRow = { param($v) Row 'Intel(R) Wireless Bluetooth(R)' 'Intel Corporation' @{ PnpClass = 'Bluetooth'; Enumerator = 'USB'; InstalledVersion = $v; PrivateHardwareIds = @('USB\VID_8087&PID_0033') } }
$page1 = '<html><h1>Intel Wireless Bluetooth Drivers</h1><p>Intel&reg; Wireless Bluetooth&reg; Package version 24.80.0</p><p>Driver version 24.80.0.2 : For BE200, AX211, AX210</p><p>Driver version 23.170.0.3 : For 9560, 9260</p><p>Windows 10, 64-bit* Windows 11*</p></html>'
$page2 = '<p>The 24.80.0 package installs the Bluetooth driver version 24.80.0.2 for the following Intel Wireless Adapters: BE200, AX211. Windows 11, Windows 10 64-bit</p>'
$r1 = Get-DWIntelBluetoothRelease $page1 'AX211'; $r2 = Get-DWIntelBluetoothRelease $page2 'AX211'; $r3 = Get-DWIntelBluetoothRelease $page1 'AX201'
$r4 = Get-DWIntelBluetoothRelease ($page1 + '<p>Driver version 24.90.0.1 : For AX211</p>') 'AX211'
Check 'C-010-10a' ($r1.Driver -eq '24.80.0.2' -and $r1.Package -eq '24.80.0' -and $r2.Driver -eq '24.80.0.2' -and $null -eq $r3 -and $null -eq $r4) ('Intel''s Bluetooth page: the driver stated for the exact adapter is read in both page forms; an adapter not listed, or listed with two versions, gives nothing')
$fetch = { param($u) $page1 }.GetNewClosure()
$ctxA = New-DeviceWatchCheckContext -WindowsBuild 26100 -Architecture 'AMD64' -Fetcher $fetch -PreserveComponents
$prov = @(Get-DeviceWatchHardwareProviders | Where-Object Id -eq 'intel-bluetooth')
$bOld = & $btRow '23.60.0.1'; $null = Invoke-DeviceWatchHardwareProviders -Items @($wifi, $bOld) -Context $ctxA -Providers $prov
$bCur = & $btRow '24.80.0.2'; $null = Invoke-DeviceWatchHardwareProviders -Items @($wifi, $bCur) -Context $ctxA -Providers $prov
$bNoWifi = & $btRow '23.60.0.1'; $null = Invoke-DeviceWatchHardwareProviders -Items @($bNoWifi) -Context $ctxA -Providers $prov
$wifi2 = Row 'Intel(R) Wi-Fi 6 AX201 160MHz' 'Intel' @{ PnpClass = 'Net'; Enumerator = 'PCI'; PrivateHardwareIds = @('PCI\VEN_8086&DEV_A0F0') }
$bTwo = & $btRow '23.60.0.1'; $null = Invoke-DeviceWatchHardwareProviders -Items @($wifi, $wifi2, $bTwo) -Context $ctxA -Providers $prov
$refuse = { param($u) throw 'The remote server returned an error: (403) Forbidden.' }
$ctxR = New-DeviceWatchCheckContext -WindowsBuild 26100 -Architecture 'AMD64' -Fetcher $refuse -PreserveComponents
$bRef = & $btRow '23.60.0.1'; $null = Invoke-DeviceWatchHardwareProviders -Items @($wifi, $bRef) -Context $ctxR -Providers $prov
$cOld = @(Get-DeviceWatchPhysicalCards -Rows @($wifi, $bOld) -ShowInternal -EnforceProvenance | Where-Object Name -match 'Bluetooth')[0]
$cCur = @(Get-DeviceWatchPhysicalCards -Rows @($wifi, $bCur) -ShowInternal -EnforceProvenance | Where-Object Name -match 'Bluetooth')[0]
Write-Output ('Intel BT: old=' + $bOld.Status + '/' + $bOld.Evidence + '/' + $bOld.EvidenceProvider + ' card=' + $cOld.Result + '; current=' + $bCur.Status + '/' + $bCur.Evidence + ' card=' + $cCur.Result + '; no wifi=' + $bNoWifi.Status + '; two adapters=' + $bTwo.Status + '; refused=' + $bRef.Status + ' ' + $bRef.ActionTarget)
Check 'C-010-10b' ($bOld.Status -eq 'Available' -and $bOld.Evidence -eq 'Confirmed' -and $bOld.AvailableVersion -eq '24.80.0.2' -and $bOld.EvidenceProvider -eq 'intel-bluetooth' -and $cOld.Result -eq 'UpdateAvailable' -and $bCur.Status -eq 'Current' -and $cCur.Result -eq 'UpToDate') ('Intel Bluetooth: an older installed driver gets Intel''s newer version as a confirmed update and the same version is up to date; both claims carry the intel-bluetooth provenance and survive enforcement')
Check 'C-010-10c' ($bNoWifi.Status -eq 'Review' -and $bNoWifi.MatchDetails -match 'model is not known' -and $bTwo.Status -eq 'Review' -and $bTwo.MatchDetails -match 'more than one Intel Wi-Fi' -and $bRef.Status -eq 'Review' -and $bRef.MatchDetails -match 'refused' -and $bRef.ActionTarget -match 'intel\.com/content/www/us/en/support/detect') ('No claim when the adapter model is unknown or ambiguous, or when Intel refuses the page (then Intel''s own assistant is offered)')

# ---- 5: devices added by hand (RME) ----
$rme = '<ul><li data-os="all" data-driver="firmware"><div class="sub-row-title"><div>M-1620 Pro Firmware Update</div><div>2025-04-02</div></div><a href="https://rme-audio.de/downloads/M-1620_Pro_3_0_7.zip">M-1620_Pro_3_0_7.zip</a> Firmware 3.0.7. Main update. Adds MILAN certification. Carefully read the instructions in the readme.pdf!<div><b>Supported products</b><br>M-1620 Pro</div></li>' +
    '<li data-os="all" data-driver="firmware"><div class="sub-row-title"><div>M-1620 Pro Firmware Update (old)</div><div>2024-10-01</div></div><a href="https://rme-audio.de/downloads/M-1620_Pro_3_0_2.zip">zip</a> Firmware 3.0.2.<div><b>Supported products</b><br>M-1620 Pro</div></li>' +
    '<li data-os="all" data-driver="firmware"><div class="sub-row-title"><div>M-1610 Pro Firmware Update</div><div>2025-04-02</div></div><a href="https://rme-audio.de/downloads/M-1610_Pro_9_9_9.zip">zip</a> Firmware 3.0.7.<div><b>Supported products</b><br>M-1610 Pro</div></li>' +
    '<li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>MADIface USB driver</div><div>2026-11-25</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_1037.zip">Download</a> version <strong>1.0.37</strong><div><b>Supported products</b><br>Fireface UFX+, M-1620 Pro</div></li></ul>'
$fw = Get-DWRmeFirmwareRelease $rme 'M-1620 Pro'; $fwOther = Get-DWRmeFirmwareRelease $rme 'M-1610 Pro'; $fwNone = Get-DWRmeFirmwareRelease $rme 'M-32 AD Pro'; $fwCase = Get-DWRmeFirmwareRelease $rme 'm-1620 pro'
Check 'C-010-05a' ($fw.Version -eq '3.0.7' -and $fw.Date -eq '2025-04-02' -and $null -eq $fwOther -and $null -eq $fwNone -and $fwCase.Version -eq '3.0.7') ('RME firmware for a product typed by hand: the newest entry whose supported products name it exactly; an entry whose text and file name disagree (3.0.7 vs 9_9_9) is not used; a driver entry is not firmware')
$devOld = New-DeviceWatchManualDevice -Maker 'RME' -Product 'M-1620 Pro' -InstalledVersion '3.0.2'
$devCur = New-DeviceWatchManualDevice -Maker 'RME' -Product 'M-1620 Pro' -InstalledVersion '3.0.7'
$devNo = New-DeviceWatchManualDevice -Maker 'RME' -Product 'M-32 AD Pro' -InstalledVersion '1.0'
$fetchRme = { param($u) $rme }.GetNewClosure()
$mOld = @(Get-DeviceWatchManualDeviceRows -Devices @($devOld) -Online -Fetcher $fetchRme)[0]
$mCur = @(Get-DeviceWatchManualDeviceRows -Devices @($devCur) -Online -Fetcher $fetchRme)[0]
$mNo = @(Get-DeviceWatchManualDeviceRows -Devices @($devNo) -Online -Fetcher $fetchRme)[0]
$mOff = @(Get-DeviceWatchManualDeviceRows -Devices @($devOld))[0]
$cmOld = @(Get-DeviceWatchPhysicalCards -Rows @($mOld) -ShowInternal -EnforceProvenance)[0]; $cmCur = @(Get-DeviceWatchPhysicalCards -Rows @($mCur) -ShowInternal -EnforceProvenance)[0]; $cmNo = @(Get-DeviceWatchPhysicalCards -Rows @($mNo) -ShowInternal -EnforceProvenance)[0]
Check 'C-010-05b' ($cmOld.Result -eq 'UpdateAvailable' -and $cmOld.Name -eq 'RME M-1620 Pro' -and $mOld.AvailableVersion -eq '3.0.7' -and $mOld.MatchDetails -match 'you entered' -and $cmCur.Result -eq 'UpToDate' -and $cmNo.Result -eq 'CantCheck' -and $mNo.MatchDetails -match 'exactly' -and $mOff.Status -eq 'Review' -and $mOff.MatchDetails -match 'offline') ('A device added by hand gets RME''s newer firmware as an update (3.0.2 -> 3.0.7) or up to date (3.0.7), survives provenance enforcement, says the installed version is the owner''s entry; an unknown product or an offline scan claims nothing')
$bad = 0; foreach ($t in @(@('Other', 'M-1620 Pro', '1.0'), @('RME', '', '1.0'), @('RME', 'M-1620 Pro', 'latest'), @('RME', 'x<script>', '1.0'))) { try { [void](New-DeviceWatchManualDevice -Maker $t[0] -Product $t[1] -InstalledVersion $t[2]) } catch { $bad++ } }
$s0 = Get-DeviceWatchSettings; $s0.Theme = 'Dark'; $s0.StatusFilter = 'Updates'; $s0.HideUpToDate = $true; $s0.DetailedLog = $true; $s0.ManualDevices = @($devOld, [pscustomobject]@{ Id = 'zz'; Maker = 'RME'; Product = 'Bad'; InstalledVersion = '1' })
Save-DeviceWatchSettings -Settings $s0; $s1 = Get-DeviceWatchSettings
[IO.File]::WriteAllText((Get-DeviceWatchSettingsPath), '{"Theme":"Purple","StatusFilter":"x","ManualDevices":[{"Id":"1","Maker":"RME"}]}'); $s2 = Get-DeviceWatchSettings
Check 'C-010-05c' ($bad -eq 4 -and $s1.Theme -eq 'Dark' -and $s1.StatusFilter -eq 'Updates' -and $s1.HideUpToDate -and $s1.DetailedLog -and @($s1.ManualDevices).Count -eq 1 -and $s1.ManualDevices[0].Product -eq 'M-1620 Pro' -and $s2.Theme -eq 'System' -and $s2.StatusFilter -eq 'All' -and @($s2.ManualDevices).Count -eq 0) ('Settings: theme, filters, logging and devices added by hand round-trip; invalid makers, names, versions and damaged settings are rejected and fall back to defaults')

# ---- 6: one version everywhere ----
$vr = Join-Path $tmpRoot 'app'; [void](New-Item -ItemType Directory $vr -Force)
$vSrc = Get-DeviceWatchVersion -AppRoot $vr
[IO.File]::WriteAllText((Join-Path $vr 'build-info.txt'), '0.10.0|development|abcdef1234'); $vDev = Get-DeviceWatchVersion -AppRoot $vr
[IO.File]::WriteAllText((Join-Path $vr 'build-info.txt'), '0.10.0|release|abcdef1234'); $vRel = Get-DeviceWatchVersion -AppRoot $vr
$xaml = [IO.File]::ReadAllText((Join-Path $RepoRoot 'ui\PhysicalWindow.xaml')); $classic = [IO.File]::ReadAllText((Join-Path $RepoRoot 'Start-DeviceWatch.ps1'))
Check 'C-010-06' ($vSrc.Title -eq '0.10 (from source)' -and $vDev.Title -eq '0.10 development' -and $vRel.Title -eq '0.10' -and $vRel.Display -eq '0.10.0 · abcdef1' -and $xaml -notmatch '0\.9|0\.5\.2|development' -and $classic -notmatch "DWVersion = '0\.5\.2'") ('The window title and label come from one version source ("0.10" for a release, "0.10 development" for a candidate); no window carries a typed-in 0.9 or 0.5.2 any more')

# ---- 2: activity log ----
$logDir = Join-Path $tmpRoot 'logs'; [void](New-Item -ItemType Directory $logDir -Force)
for ($i = 0; $i -lt 12; $i++) { $f = Join-Path $logDir ('session-2020010' + ($i % 9) + '-0000' + $i.ToString('00') + '-1.log'); [IO.File]::WriteAllText($f, 'old'); (Get-Item $f).LastWriteTimeUtc = [datetime]::UtcNow.AddDays(-30 + $i) }
$file = Start-DWActivityLog -Folder $logDir -Version '0.10.0 test'
$who = if ($env:USERNAME) { $env:USERNAME } else { 'nobody' }; $pc = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'nopc' }
$secret = 'User ' + $who + ' on ' + $pc + ' path ' + [Environment]::GetFolderPath('UserProfile') + '\Documents\x.txt device PCI\VEN_8086&DEV_51F1&SUBSYS_00948086&REV_01\3&11583659&0&A3 usb USB\VID_8087&PID_0033\5&2A3B4C5D&0&10 mac C8:D9:D2:AA:BB:CC guid {12345678-1234-1234-1234-1234567890AB} serial: XK55ABQ7 mail someone@example.com url https://user:pw@api.example.test/v1/x?key=abc123&model=Z'
Write-DWActivity -Area 'test' -Message $secret
Write-DWActivity -Area 'test' -Level 'Detail' -Message 'detail-line-hidden'
Set-DWActivityDetail $true; Write-DWActivity -Area 'test' -Level 'Detail' -Message 'detail-line-shown'; Set-DWActivityDetail $false
Write-DWActivity -Area 'test' -Level 'Error' -Message 'simulated' -ErrorRecord (New-Object Management.Automation.ErrorRecord((New-Object InvalidOperationException('boom at ' + [Environment]::GetFolderPath('UserProfile'))), 'x', 'NotSpecified', $null))
$ok1 = Invoke-DWTapePoint -Kind 'http' -Key 'https://maker.example.test/page?token=zzz' -Live { param($a) 'answer' }
$threw = $false; try { [void](Invoke-DWTapePoint -Kind 'http-page' -Key 'https://maker.example.test/slow' -Live { param($a) throw (New-Object TimeoutException('The service did not finish answering')) }) } catch { $threw = $true }
$text = [IO.File]::ReadAllText($file)
$kept = @(Get-ChildItem $logDir -Filter 'session-*.log').Count
$leaks = @(@($who, $pc, [Environment]::GetFolderPath('UserProfile'), '3&11583659', '5&2A3B4C5D', 'C8:D9:D2', '12345678-1234', 'XK55ABQ7', 'someone@example.com', 'pw@', 'abc123', 'zzz') | Where-Object { $_.Length -ge 3 -and $text.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
Write-Output ('Log sample: ' + (($text -split "`r?`n" | Where-Object { $_ -match '\[test\]' } | Select-Object -First 1)))
Check 'C-010-02a' ($leaks.Count -eq 0 -and $text -match '<user>' -and $text -match '%USERPROFILE%' -and $text -match 'PCI\\<id>' -and $text -match '<mac>' -and $text -match '<guid>' -and $text -match 'serial=<removed>' -and $text -match '<email>' -and $text -match 'api\.example\.test/v1/x\?<query>') ('Activity log lines never contain the user or PC name, personal paths, device instance IDs, MAC addresses, GUIDs, serials, e-mail addresses or URL query values (leaks: ' + ($leaks -join ', ') + ')')
Check 'C-010-02b' ($text -notmatch 'detail-line-hidden' -and $text -match 'detail-line-shown' -and $text -match 'ERROR\s+\[test\] simulated \| InvalidOperationException: boom at %USERPROFILE%' -and $ok1 -eq 'answer' -and $threw -and $text -match '\[http\] https://maker\.example\.test/page\?<query> ok in \d+ ms, 6 chars' -and $text -match '\[http-page\] https://maker\.example\.test/slow timed out after' -and $kept -le 10) ('Detail lines only with detailed logging; errors keep their type and message; every external input is logged once at the tape seam (ok, failed or timed out, with time); at most 10 sessions are kept (' + $kept + ')')
$diag = Get-DWActivityDiagnostics -Folder $logDir -Sessions 3
$btName = Get-DWActivityName ([pscustomobject]@{ Name = 'Ana''s phone'; PnpClass = 'Bluetooth'; Enumerator = 'BTHENUM' }); $hwName = Get-DWActivityName ([pscustomobject]@{ Name = 'Example Webcam'; PnpClass = 'Camera'; Enumerator = 'USB' })
Check 'C-010-02c' ($diag -match 'DeviceWatch diagnostics' -and $diag -match [regex]::Escape([IO.Path]::GetFileName($file)) -and $btName -match '^Bluetooth device [0-9a-f]{6}$' -and $hwName -eq 'Example Webcam') ('Copy diagnostics returns the newest sessions, already cleaned; Bluetooth names (which people choose) become a token while product names stay readable')
[Environment]::SetEnvironmentVariable('DEVICEWATCH_ACTIVITY_LOG', $null, 'Process')

# ---- 3: Software tab (winget answers are synthetic text in winget's own layout) ----
$wgOut = "   -  `r   \  `r                                                                                                                       `rName                               Id                         Version      Available    Source`n" +
    "-----------------------------------------------------------------------------------------------------------------------`n" +
    "Example Editor                     Example.Editor             1.0.0        1.2.0        winget`n" +
    "Sample Media Player Long Name Th…  Sample.MediaPlayer         7.1          7.3          winget`n" +
    "Unknown Version Tool               Unknown.Tool               Unknown      2.0          winget`n" +
    "3 upgrades available.`n"
$wgPt = "Nome           Id               Versão    Disponível  Origem`n---------------------------------------------------------------`nExample Editor Example.Editor    1.0.0     1.2.0       winget`n1 atualizações disponíveis.`n"
$t1 = @(ConvertFrom-DWWingetTable $wgOut); $t2 = @(ConvertFrom-DWWingetTable $wgPt)
Check 'C-010-03a' ($t1.Count -eq 3 -and $t1[0].Id -eq 'Example.Editor' -and $t1[0].Available -eq '1.2.0' -and $t1[1].Truncated -and $t1[1].Available -eq '7.3' -and $t1[2].Installed -eq 'Unknown' -and $t2.Count -eq 1 -and $t2[0].Available -eq '1.2.0') ('winget''s table is read by column position (works with progress spinners, names cut short and other languages)')
$inst = @([pscustomobject]@{ Name = 'Example Editor'; Publisher = 'Example Ltd'; Version = '1.0.0'; InstallLocation = 'C:\Apps\Example Editor'; Scope = 'All users' }, [pscustomobject]@{ Name = 'Sample Media Player Long Name That Is Cut'; Publisher = 'Sample'; Version = '7.1'; InstallLocation = ''; Scope = 'This user' }, [pscustomobject]@{ Name = 'Quiet Utility'; Publisher = 'Quiet'; Version = '3'; InstallLocation = 'C:\Program Files'; Scope = 'All users' })
$list = @(Get-DeviceWatchSoftwareList -Installed $inst -Winget ([pscustomobject]@{ Status = 'Ok'; Rows = $t1 }) -RunningFolders @{ 'c:\apps\example editor\bin\' = $true; 'c:\program files\other\' = $true })
$byN = @{}; foreach ($x in $list) { $byN[$x.Name] = $x }
$notAsked = @(Get-DeviceWatchSoftwareList -Installed $inst -Winget $null)
Check 'C-010-03b' ($byN['Example Editor'].Status -eq 'Update available' -and $byN['Example Editor'].Running -and $byN['Sample Media Player Long Name That Is Cut'].Available -eq '7.3' -and $byN['Quiet Utility'].Status -eq 'No update listed' -and -not $byN['Quiet Utility'].Running -and $byN['Unknown Version Tool'].Scope -eq 'winget' -and $list[0].Status -eq 'Update available' -and @($notAsked | Where-Object Status -ne 'Not checked').Count -eq 0) ('Software list: winget''s updates join Windows'' list (including a cut-short name), "running now" comes from the install folder (a broad folder like Program Files never counts), updates sort first, and nothing is "up to date" before winget is asked')
$ag = Invoke-DeviceWatchWingetUpgradeList -Runner { param($a) [pscustomobject]@{ ExitCode = -1978335212; Out = 'The msstore source requires that you view the following agreements before using. Do you agree to all the source agreements terms?'; Err = ''; TimedOut = $false } }
$fl = Invoke-DeviceWatchWingetUpgradeList -Runner { param($a) [pscustomobject]@{ ExitCode = 5; Out = 'Failed in attempting to update the source: winget'; Err = ''; TimedOut = $false } }
$none = Invoke-DeviceWatchWingetUpgradeList -Runner { param($a) [pscustomobject]@{ ExitCode = -1978335189; Out = 'No installed package found matching input criteria.'; Err = ''; TimedOut = $false } }
$argsSeen = ''; $okr = Invoke-DeviceWatchWingetUpgradeList -Runner { param($a) $script:argsSeen = $a; [pscustomobject]@{ ExitCode = 0; Out = $wgOut; Err = ''; TimedOut = $false } }
Check 'C-010-03c' ($ag.Status -eq 'NeedsAgreement' -and $ag.Message -match 'never accepts' -and $fl.Status -eq 'Failed' -and $none.Status -eq 'Ok' -and @($none.Rows).Count -eq 0 -and $okr.Status -eq 'Ok' -and @($okr.Rows).Count -eq 3 -and $script:argsSeen -match '--source winget' -and $script:argsSeen -match '--disable-interactivity' -and $script:argsSeen -notmatch 'accept|install') ('winget is only asked to list upgrades (winget source, no interaction); its terms are never accepted for the owner; "no upgrades", failures and missing agreement are reported as such')

# ---- 4: old or disconnected devices ----
$gone = Row 'Example Phone Hands-Free HF Audio' 'Microsoft' @{ PnpClass = 'MEDIA'; Enumerator = 'BTHHFENUM'; ConnectionState = 'Disconnected' }
$gc = @(Get-DeviceWatchPhysicalCards -Rows @($gone) -ShowInternal)[0]
Check 'C-010-04' ($gc.GroupLabel -eq 'Old or disconnected devices' -and $gc.ResultLabel -eq 'Not connected' -and -not $gc.Counted -and @($gc.Actions).Count -eq 0) ('A paired device that is not connected goes to "Old or disconnected devices"; the window offers Windows Bluetooth settings to remove it (DeviceWatch never removes anything itself)')

# ---- 1 and 11 are checked in the window smoke test (theme brushes, filters, tabs); the theme file must parse ----
Add-Type -AssemblyName PresentationFramework
$themeOk = $false; try { $null = [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $RepoRoot 'ui\Theme.xaml'))); $themeOk = $true } catch { Write-Output ('Theme parse: ' + $_.Exception.Message) }
Check 'C-010-01' $themeOk 'The light/dark theme resource file loads'

Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ('CLAUDE 0.10: pass=' + ($script:n - $script:fail) + ' fail=' + $script:fail)
if ($script:fail) { exit 1 }
