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

# ================= Round 19 (owner's log) =================
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Labels.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Running.psm1')
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Bluetooth.psm1')
. (Join-Path $PSScriptRoot 'ClaudeRecordedMakerResponses.ps1')
# ---- settings are saved more than once (the first save creates the file, every later one replaces it) ----
$sA = Get-DeviceWatchSettings; $sA.Theme = 'Light'; Save-DeviceWatchSettings -Settings $sA
$sB = Get-DeviceWatchSettings; $sB.Theme = 'Dark'; $sB.HideUpToDate = $true; $saveErr = ''; try { Save-DeviceWatchSettings -Settings $sB } catch { $saveErr = $_.Exception.Message }
$sC = Get-DeviceWatchSettings; $sC.Theme = 'Light'; try { Save-DeviceWatchSettings -Settings $sC } catch { $saveErr += $_.Exception.Message }
$sD = Get-DeviceWatchSettings
Check 'C-010-12' (-not $saveErr -and $sD.Theme -eq 'Light' -and $sD.HideUpToDate) ('Settings are saved over an existing file, not only the first time (owner''s log: every save failed) ' + $saveErr)
# ---- ASUS board list: the bare chip ID among the compatible IDs (Intel I226-V, Marvell AQtion) ----
$boardName = 'ProArt Z790-CREATOR WIFI'
$fetchAsus = { param($url) if ($url -ceq 'https://www.asus.com/supportonly/proart%20z790-creator%20wifi/helpdesk_download/') { return '<title>ProArt Z790-CREATOR WIFI - Support</title>' }; if ($url -like '*GetPDOS*') { return $RecordedAsusOS }; if ($url -like '*osid=52') { return $RecordedAsusDrivers52 }; throw ('unexpected ' + $url) }
$board = Get-DeviceWatchAsusBoardPackages -BoardMaker 'ASUSTeK COMPUTER INC.' -BoardProduct $boardName -Architecture AMD64 -WindowsBuild 26100 -Fetcher $fetchAsus
$mv = Row 'Marvell AQtion 10Gbit Network Adapter' 'Marvell' @{ PnpClass = 'Net'; Enumerator = 'PCI'; InstalledVersion = '3.1.3.0'; PrivateHardwareIds = @('PCI\VEN_1D6A&DEV_04C0&SUBSYS_87991043&REV_03', 'PCI\VEN_1D6A&DEV_04C0&SUBSYS_87991043', 'PCI\VEN_1D6A&DEV_04C0&CC_020000', 'PCI\VEN_1D6A&DEV_04C0&CC_0200'); PrivateCompatibleIds = @('PCI\VEN_1D6A&DEV_04C0&REV_03', 'PCI\VEN_1D6A&DEV_04C0', 'PCI\VEN_1D6A&CC_020000', 'PCI\VEN_1D6A&CC_0200') }
$i226 = Row 'Intel(R) Ethernet Controller I226-V' 'Intel' @{ PnpClass = 'Net'; Enumerator = 'PCI'; InstalledVersion = '2.1.5.10'; PrivateHardwareIds = @('PCI\VEN_8086&DEV_125C&SUBSYS_88671043&REV_04', 'PCI\VEN_8086&DEV_125C&SUBSYS_88671043'); PrivateCompatibleIds = @('PCI\VEN_8086&DEV_125C&REV_04', 'PCI\VEN_8086&DEV_125C') }
$classOnly = Row 'Example NIC' 'Marvell' @{ PnpClass = 'Net'; Enumerator = 'PCI'; InstalledVersion = '3.1.3.0'; PrivateHardwareIds = @('PCI\VEN_1D6A&DEV_FFFF&SUBSYS_00001043&REV_01'); PrivateCompatibleIds = @('PCI\VEN_1D6A&CC_020000', 'PCI\VEN_1D6A&CC_0200') }
$cmp = Compare-DeviceWatchAsusBoardDrivers -Board $board -Rows @($mv, $i226, $classOnly) -BoardProduct $boardName -WindowsBuild 26100
$fb = @{}; foreach ($x in @($cmp.Findings)) { $fb[$x.RowId] = $x }
Write-Output ('ASUS chip match: Marvell=' + $(if ($fb.ContainsKey($mv.Id)) { $fb[$mv.Id].Result + '/' + $fb[$mv.Id].Published + '/' + $fb[$mv.Id].MatchedBy } else { 'none' }) + ' I226-V=' + $(if ($fb.ContainsKey($i226.Id)) { $fb[$i226.Id].Result + '/' + $fb[$i226.Id].Published + '/' + $fb[$i226.Id].MatchedBy } else { 'none' }) + ' class-only=' + $fb.ContainsKey($classOnly.Id))
Check 'C-010-13' ($fb.ContainsKey($mv.Id) -and $fb[$mv.Id].Result -eq 'UpdateAvailable' -and $fb[$mv.Id].Published -eq '3.1.7.0' -and $fb[$mv.Id].MatchedBy -eq 'chip' -and $fb[$mv.Id].Reason -match 'chip ID' -and $fb.ContainsKey($i226.Id) -and $fb[$i226.Id].MatchedBy -eq 'chip' -and -not $fb.ContainsKey($classOnly.Id)) ('ASUS board drivers also match a device by the bare chip ID that the package INF lists (Marvell AQtion, Intel I226-V); a device class ID alone never matches')
# ---- board maker's newest (B1 still applies; presentation only) ----
$bl = Row 'Realtek(R) Audio' 'Realtek Semiconductor Corp.' @{ Enumerator = 'HDAUDIO'; BoardLatest = $true; StatusLabel = 'Latest ASUS driver installed (6.0.9400.1); not confirmed as the newest' }
$blc = @(Get-DeviceWatchPhysicalCards -Rows @($bl) -ShowInternal)[0]
Check 'C-010-14' ($blc.Result -eq 'CantCheck' -and $blc.GroupLabel -eq 'Latest from your board maker' -and $blc.ResultLabel -eq 'Latest from your board maker' -and $blc.Reason -match 'newest your board maker publishes' -and (New-DWComponentFinding $bl).Result -eq 'CantCheck') ('A device whose driver is the newest the board maker publishes is shown as such (not "unable to verify"), but still not called "up to date" (B1 unchanged)')
# ---- USB network link (Remote NDIS) ----
$rn = Row 'Remote NDIS Compatible Device' 'Microsoft' @{ PnpClass = 'Net'; Enumerator = 'USB'; InstalledVersion = '10.0.26100.1' }
$rnc = @(Get-DeviceWatchPhysicalCards -Rows @($rn) -ShowInternal)[0]
Check 'C-010-15' ($rnc.Category -eq 'UsbNetworkLink' -and $rnc.Internal -and -not $rnc.Counted -and $rnc.ResultLabel -eq 'USB network link') 'A Remote NDIS link (an RME M-series unit''s USB connection, a phone sharing its connection) runs on Windows'' own driver and is filed with the internal components'
# ---- Bluetooth second source ----
$ik = [byte[]](1..32); $now = [datetime]'2026-12-05T12:00:00Z'
$pnpDevs = @([pscustomobject]@{ ContainerId = '{11111111-2222-3333-4444-555555555555}'; Name = 'Example Phone'; LastConnected = $now.AddDays(-400) }, [pscustomobject]@{ ContainerId = '{11111111-2222-3333-4444-555555555555}'; Name = 'Example Phone'; LastConnected = $null }, [pscustomobject]@{ ContainerId = '{66666666-7777-8888-9999-000000000000}'; Name = 'Example Headset'; LastConnected = $now.AddDays(-2) }, [pscustomobject]@{ ContainerId = '{aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee}'; Name = 'Example Keyboard'; LastConnected = $null })
$bs = @(ConvertTo-DWBluetoothPnpStates -Devices $pnpDevs -IdentityKey $ik -Now $now); $bsn = @{}; foreach ($b in $bs) { $bsn[$b.Name] = $b }
Check 'C-010-16' ($bs.Count -eq 3 -and $bsn['Example Phone'].ConnectionState -eq 'Disconnected' -and $bsn['Example Phone'].LastConnectedDays -eq 400 -and $bsn['Example Headset'].ConnectionState -eq 'Unknown' -and $bsn['Example Keyboard'].ConnectionState -eq 'Unknown') ('Second Bluetooth source: a pairing not connected for 400 days is "not connected"; a recent one, or one without a time, stays unknown (never guessed)')
$oldRow = Row 'Example Phone Hands-Free HF Audio' 'Microsoft' @{ ConnectionState = 'Disconnected'; LastConnectedDays = 400; LastConnected = '2025-11-01'; Enumerator = 'BTHHFENUM' }
Check 'C-010-16b' ((@(Get-DeviceWatchPhysicalCards -Rows @($oldRow) -ShowInternal)[0]).Reason -match '^Not connected for 400 days \(last connected 2025-11-01\)') 'An old pairing says how long it has not been connected'
# ---- Jabra regional redirect ----
$base = 'https://www.jabra.com/support/release-notes/release-note-jabra-direct'
Check 'C-010-17' ((Resolve-DWMakerRedirect $base '/en-gb/support/release-notes/release-note-jabra-direct') -eq 'https://www.jabra.com/en-gb/support/release-notes/release-note-jabra-direct' -and -not (Resolve-DWMakerRedirect $base 'https://evil.example.test/release-note-jabra-direct') -and -not (Resolve-DWMakerRedirect $base '/en-gb/login') -and -not (Resolve-DWMakerRedirect $base 'http://www.jabra.com/en-gb/support/release-notes/release-note-jabra-direct')) 'A maker page may redirect once to the same page name on the same https host (Jabra''s regional copy); any other redirect is refused'
# ---- "This is..." labels ----
$crua = Row 'Generic Monitor (CR300HD)' 'Microsoft' @{ PnpClass = 'Monitor'; Enumerator = 'DISPLAY'; PrivateHardwareIds = @('MONITOR\CRU3001'); NameSource = 'MonitorEdid' }
$dell = Row 'Dell U2520D(DisplayPort)' 'Microsoft' @{ PnpClass = 'Monitor'; Enumerator = 'DISPLAY'; PrivateHardwareIds = @('MONITOR\DELA1B2'); NameSource = 'MonitorEdid' }
$cc = @(Get-DeviceWatchPhysicalCards -Rows @($crua) -ShowInternal)[0]; $dc = @(Get-DeviceWatchPhysicalCards -Rows @($dell) -ShowInternal)[0]
$l1 = New-DeviceWatchDeviceLabel -Card $cc -Maker 'CRUA' -Model 'CR300HD'
$l2 = New-DeviceWatchDeviceLabel -Card $dc -Maker 'Dell' -Model 'U2520D'
$l3 = New-DeviceWatchDeviceLabel -Card $cc -Maker 'CRUA' -Model 'CR270X9'
$badUrl = $false; try { [void](New-DeviceWatchDeviceLabel -Card $cc -Maker 'CRUA' -Model 'CR300HD' -Url 'http://example.test') } catch { $badUrl = $true }
$badText = $false; try { [void](New-DeviceWatchDeviceLabel -Card $cc -Maker '<b>' -Model 'CR300HD') } catch { $badText = $true }
Check 'C-010-18a' ($l1.ModelConfirmed -and -not $l1.MakerConfirmed -and $l1.Evidence -match 'reports the model CR300HD' -and $l2.ModelConfirmed -and $l2.MakerConfirmed -and -not $l3.ModelConfirmed -and $l3.Evidence -match '^Not confirmed' -and $badUrl -and $badText -and $l1.Key -eq (Get-DWCardKey $cc)) ('A label is confirmed only by what the device reports (the monitor''s own model name, the vendor code); a model it does not report stays "your label only"')
$lt = @{}; $lt[$l1.Key] = $l1; $lt[$l2.Key] = $l2
$named = @(Get-DeviceWatchPhysicalCards -Rows @($crua, $dell) -ShowInternal -Labels $lt); $nm = @{}; foreach ($x in $named) { $nm[$x.Name] = $x }
$dtD = Get-DWDiscoveryTarget $nm['Dell U2520D'] $lt; $dtC = Get-DWDiscoveryTarget $nm['CRUA CR300HD'] $lt
Check 'C-010-18b' ($nm.ContainsKey('CRUA CR300HD') -and $nm['CRUA CR300HD'].Reason -match '^Identified by you \(confirmed; Windows calls it "Generic Monitor \(CR300HD\)"\)' -and $nm['CRUA CR300HD'].Result -eq 'CantCheck' -and $null -ne $dtD -and $dtD.Model -eq 'U2520D' -and $dtD.Maker -eq 'Dell' -and $null -eq $dtC) ('A saved label renames the card and says what was confirmed, never changes its result, and feeds official-page discovery only for a confirmed model of a maker with known official sites')
# ---- software groups ----
$ov = @{ 'Example Tool' = 'Utilities' }
Check 'C-010-19' ((Get-DWSoftwareGroup 'Microsoft Visual C++ 2015-2022 Redistributable (x64)' 'Microsoft Corporation') -eq 'Runtimes & components' -and (Get-DWSoftwareGroup 'REAPER (x64)' 'Cockos Incorporated') -eq 'Audio & music' -and (Get-DWSoftwareGroup 'NVIDIA Graphics Driver 581.57' 'NVIDIA Corporation') -eq 'Drivers & hardware tools' -and (Get-DWSoftwareGroup 'Google Chrome' 'Google LLC') -eq 'Browsers' -and (Get-DWSoftwareGroup 'Steam' 'Valve Corporation') -eq 'Games & launchers' -and (Get-DWSoftwareGroup 'Example Tool' 'Example') -eq 'Other' -and (Get-DWSoftwareGroup 'Example Tool' 'Example' $ov) -eq 'Utilities') 'Programs are grouped by type from their name and publisher; the owner''s own choice of group wins'
# ---- What's running ----
Check 'C-010-20a' ((Get-DWExecutablePath '"C:\Program Files\Example\app.exe" --start') -eq 'C:\Program Files\Example\app.exe' -and (Get-DWExecutablePath 'C:\Tools\helper.exe /min') -eq 'C:\Tools\helper.exe' -and (Get-DWExecutablePath 'rundll32.exe C:\Example\lib.dll,Start') -eq 'C:\Example\lib.dll' -and (Get-DWExecutablePath '') -eq '') 'Startup commands and service paths are read down to the program file (arguments are never kept)'
$fl1 = @(Get-DWRunningFlags 'C:\Gone\x.exe' ([pscustomobject]@{ Status = 'Missing'; Signer = ''; Company = '' }) @()); $fl2 = @(Get-DWRunningFlags 'C:\Users\a\AppData\Local\Temp\y.exe' ([pscustomobject]@{ Status = 'NotSigned'; Signer = ''; Company = '' }) @()); $fl3 = @(Get-DWRunningFlags 'C:\Program Files\Z\z.exe' ([pscustomobject]@{ Status = 'Valid'; Signer = 'Z Ltd'; Company = 'Z' }) @())
Check 'C-010-20b' (($fl1 -join ',') -eq 'Missing file' -and ($fl2 -join ',') -eq 'Unsigned,Unusual place,Not identified' -and $fl3.Count -eq 0) 'What looks wrong: a startup item pointing to a missing file, an unsigned program, a program running from a temporary folder; a signed program in Program Files is not flagged'
$rItems = @([pscustomobject]@{ Kind = 'Program'; Name = 'Example Helper'; Path = 'C:\Users\exampleuser\AppData\Local\Temp\helper.exe'; Maker = 'Unknown maker'; Signature = 'NotSigned'; Flags = @('Unsigned', 'Unusual place'); Microsoft = $false; Count = 2; MemoryMB = 40 }, [pscustomobject]@{ Kind = 'Service'; Name = 'Example Service'; Path = 'C:\Program Files\Example\svc.exe'; Maker = 'Example Ltd'; Signature = 'Valid'; Flags = @(); Microsoft = $false; State = 'Running'; StartMode = 'Auto' }, [pscustomobject]@{ Kind = 'Program'; Name = 'Windows Explorer'; Path = 'C:\Windows\explorer.exe'; Maker = 'Microsoft Windows'; Signature = 'Valid'; Flags = @(); Microsoft = $true; Count = 1; MemoryMB = 120 })
$rep = ConvertTo-DWRunningReport -Items $rItems -Version '0.10.0' -UserProfile 'C:\Users\exampleuser' -UserName 'exampleuser'
$repW = ConvertTo-DWRunningReport -Items $rItems -IncludeWindows -Version '0.10.0' -UserProfile 'C:\Users\exampleuser' -UserName 'exampleuser'
Check 'C-010-21' ($rep -match '(?m)^- \[!\] Unsigned, Unusual place \| Example Helper \| Unknown maker \| signature NotSigned \| 40 MB \| 2 processes \| %USERPROFILE%\\AppData\\Local\\Temp\\helper\.exe\r?$' -and $rep -match 'Running, Auto' -and $rep -notmatch 'exampleuser' -and $rep -notmatch 'explorer\.exe' -and $repW -match 'explorer\.exe' -and $rep -match 'look wrong: 1') 'What''s running can be copied or saved as text: flagged items first, program paths only, the user folder shown as %USERPROFILE%, Windows items only when asked'
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Explain.psm1')
function Get-DWRunValue($o, [string]$n) { if ($null -eq $o) { return '' }; $p = $o.PSObject.Properties[$n]; if ($null -eq $p -or $null -eq $p.Value) { return '' }; return $p.Value }
$swi = [pscustomobject]@{ Name = 'Example Studio'; Publisher = 'Example Ltd'; Installed = '2.0'; Available = '2.1'; WingetId = 'Example.Studio'; Status = 'Update available'; Running = $true; Scope = 'All users'; Group = 'Audio & music'; InstallLocation = 'C:\Program Files\Example Studio' }
$rni = @([pscustomobject]@{ Kind = 'Program'; Name = 'Example Studio'; Path = 'C:\Program Files\Example Studio\studio.exe'; Maker = 'Example Ltd'; Signature = 'Valid'; Flags = @(); Microsoft = $false; Count = 1; MemoryMB = 300; Description = 'Example Studio main window'; Product = 'Example Studio'; ProductVersion = '2.0' }, [pscustomobject]@{ Kind = 'Service'; Name = 'Example Studio Helper'; Path = 'C:\Program Files\Example Studio\helper.exe'; Maker = 'Example Ltd (not signed)'; Signature = 'NotSigned'; Flags = @('Unsigned'); Microsoft = $false; State = 'Running'; StartMode = 'Auto'; Description = ''; Product = ''; ProductVersion = '' }, [pscustomobject]@{ Kind = 'Startup'; Name = 'Other'; Path = 'C:\Tools\other.exe'; Maker = 'Unknown maker'; Signature = 'NotSigned'; Flags = @('Unsigned'); Microsoft = $false; Where = 'Startup (this user)' })
$sd = @(Get-DWSoftwareDetail -Item $swi -Running $rni); $sdt = @{}; foreach ($x in $sd) { $sdt[$x.Title] = $x.Body }
$sdOv = @(Get-DWSoftwareDetail -Item $swi -Overrides @{ 'Example Studio' = 'Audio & music' })
$rd = @(Get-DWRunningDetail -Item $rni[1] -Software @($swi)); $rdt = @{}; foreach ($x in $rd) { $rdt[$x.Title] = $x.Body }
$rd2 = @(Get-DWRunningDetail -Item $rni[2] -Software @($swi)); $rd3 = @(Get-DWRunningDetail -Item $rni[0])
Check 'C-010-22' ($sdt['Version and updates'] -match 'Update available: 2\.1' -and $sdt['Version and updates'] -match 'winget upgrade --id Example\.Studio' -and $sdt['On this PC now'] -match 'Running now: Example Studio \(300 MB\)' -and $sdt['On this PC now'] -match 'Services: Example Studio Helper \(Running, Auto\)' -and $sdt['On this PC now'] -match 'Looks wrong: Example Studio Helper \(Unsigned\)' -and $sdt['What it is'] -match 'worked out from its name' -and ($sdOv[0].Body -match 'you put it there') -and $rdt['What it is'] -match 'Windows service' -and $rdt['Who made it'] -match 'Not digitally signed' -and $rdt['Who made it'] -match 'Unsigned: ' -and $rdt['Installed program'] -match 'Part of Example Studio \(Example Ltd\), version 2\.0' -and $rdt['Installed program'] -match 'update is listed: 2\.1' -and (@($rd2 | Where-Object Title -eq 'Installed program')[0].Body -match 'Not matched') -and (@($rd3 | Where-Object Title -eq 'What it is')[0].Body -match 'describes itself as: Example Studio main window - Example Studio \(version 2\.0\)') -and (Get-DWLookupUrl $rni[0]) -eq ('https://www.bing.com/search?q=' + [Uri]::EscapeDataString('studio.exe Example Studio Example Ltd'))) 'Software and What''s running side panels explain the selected item from what both tabs read: what it is, maker and signature, update listed, what of it is running, which installed program a running item belongs to'
# ---- Round 19b: app packages, "Not identified", winget links ----
$pkRoot = Join-Path $tmpRoot 'Program Files\WindowsApps\5319275A.ExampleDesktop_2.2646.103.0_x64__cv1g1gvanyjgm'; New-Item -ItemType Directory -Path $pkRoot -Force | Out-Null
Set-Content -LiteralPath (Join-Path $pkRoot 'AppxManifest.xml') -Encoding UTF8 -Value '<?xml version="1.0" encoding="utf-8"?><Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"><Identity Name="5319275A.ExampleDesktop" Publisher="CN=X" Version="2.2646.103.0"/><Properties><DisplayName>Example Chat</DisplayName><PublisherDisplayName>Example Chat Inc.</PublisherDisplayName></Properties></Package>'
$pkExe = Join-Path $pkRoot 'Example.Root.exe'; Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\find.exe') -Destination $pkExe
$pkInfo = Get-DWPackageInfo $pkExe $null
$pkSig = (& (Get-Module DeviceWatch.Running) { param($p) Get-DWSignatureInfo $p @{} $null } $pkExe)
$lone = Join-Path $tmpRoot 'Tools\mystery.exe'; New-Item -ItemType Directory -Path (Split-Path $lone) -Force | Out-Null; [IO.File]::WriteAllBytes($lone, [byte[]](0x4D, 0x5A, 0, 0))
$loneFlags = @(Get-DWRunningFlags 'C:\Tools\mystery.exe' ([pscustomobject]@{ Status = 'NotSigned'; Signer = ''; Company = 'mystery'; Description = '' }) @())
$ownedFlags = @(Get-DWRunningFlags 'C:\Tools\mystery.exe' ([pscustomobject]@{ Status = 'NotSigned'; Signer = ''; Company = ''; Description = '' }) @('c:\tools\'))
$signedFlags = @(Get-DWRunningFlags 'C:\Tools\mystery.exe' ([pscustomobject]@{ Status = 'Valid'; Signer = 'Z'; Company = '' }) @())
$pkItem = [pscustomobject]@{ Kind = 'Program'; Name = 'Example Chat'; Path = $pkExe; Maker = 'Example Chat Inc. (Microsoft Store app)'; Signature = 'Package'; Flags = @(); Microsoft = $false; Count = 1; MemoryMB = 179; Description = 'Example.Root'; Product = ''; ProductVersion = ''; PackageName = 'Example Chat'; PackageVersion = '2.2646.103.0'; PackageKind = 'Store' }
$pkd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $pkItem -Software @())) { $pkd[$x.Title] = $x.Body }
$nid = [pscustomobject]@{ Kind = 'Program'; Name = 'mystery'; Path = $lone; Maker = 'mystery (not signed)'; Signature = 'NotSigned'; Flags = @('Unsigned', 'Not identified'); Microsoft = $false; Count = 1; MemoryMB = 3; Description = ''; Product = ''; ProductVersion = '' }
$nidd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $nid -Software @())) { $nidd[$x.Title] = $x.Body }
Check 'C-010-23' ($null -ne $pkInfo -and $pkInfo.Name -eq 'Example Chat' -and $pkInfo.Publisher -eq 'Example Chat Inc.' -and $pkInfo.Version -eq '2.2646.103.0' -and $pkSig.Status -eq 'Package' -and $pkSig.Signer -eq 'Example Chat Inc.' -and $pkSig.PackageName -eq 'Example Chat' -and @(Get-DWRunningFlags $pkExe $pkSig @() | Where-Object { $_ -ne 'Unusual place' }).Count -eq 0 -and $pkd['Who made it'] -match 'app package published by Example Chat Inc\.' -and $pkd['Installed program'] -match '^Microsoft Store app Example Chat, version 2\.2646\.103\.0' -and $pkd['What it is'] -match 'Part of the Microsoft Store app Example Chat') 'A program inside a Microsoft Store package is named and attributed from the package (not flagged "Unsigned": the package carries the signature)'
Check 'C-010-24' (($loneFlags -join ',') -eq 'Unsigned,Not identified' -and ($ownedFlags -join ',') -eq 'Unsigned' -and $signedFlags.Count -eq 0 -and $nidd['What it is'] -match '^Watch Dudu could not identify this item' -and $nidd['Who made it'] -match 'Not identified: Watch Dudu cannot tell what this is') 'An item Watch Dudu cannot identify (no signature, no package, no maker of its own, no installed program owning its folder) is flagged "Not identified" and the panel says so first'
$show = "Found Example Studio [Example.Studio]`r`nVersion: 2.1`r`nPublisher: Example Ltd`r`nPublisher Url: https://example.com/`r`nPublisher Support Url: https://example.com/support`r`nHomepage: https://example.com/studio`r`nRelease Notes Url: https://example.com/studio/releases`r`nLicense Url: http://example.com/license`r`n"
$lk = ConvertFrom-DWWingetShow $show; $lk2 = ConvertFrom-DWWingetShow "Homepage: http://example.com/`r`nRelease Notes Url: https://user@example.com/x`r`nPublisher Url: https://example.com/p"
$badId = $false; try { [void](Get-DeviceWatchWingetLinks -Id 'x --source evil' -Runner { param($a) [pscustomobject]@{ Out = '' } }) } catch { $badId = $true }
$seenArgs = ''; $gl = Get-DeviceWatchWingetLinks -Id 'Example.Studio' -Runner { param($a) $script:seenArgs = $a; [pscustomobject]@{ Out = $show } }
$swl = $swi.PSObject.Copy(); $swl | Add-Member NoteProperty Links $lk -Force; $swlt = @{}; foreach ($x in @(Get-DWSoftwareDetail -Item $swl)) { $swlt[$x.Title] = $x.Body }
Check 'C-010-25' ($lk.ReleaseNotes -eq 'https://example.com/studio/releases' -and $lk.Homepage -eq 'https://example.com/studio' -and -not $lk2.ReleaseNotes -and $lk2.Homepage -eq 'https://example.com/p' -and $badId -and $gl.Links.ReleaseNotes -eq 'https://example.com/studio/releases' -and $swlt['Version and updates'] -match 'Links from its Windows Package Manager entry') 'Programs with an update get release notes and maker''s page links from their winget entry (https only, package ID checked, read-only "winget show")'
# ---- Round 19c: what it is, why, and how to remove it (owner's example: a leftover mouse power agent task) ----
$gone = [pscustomobject]@{ Kind = 'Startup'; Name = 'X100PowerAgent_sdk'; Path = 'C:\Program Files (x86)\EXAMPLE\DeviceHub\dll\Plugins\Mouse\EXAMPLE X100\X100PowerAgent.exe'; Maker = 'Unknown maker'; Signature = 'Missing'; Flags = @('Missing file'); Microsoft = $false; Where = 'Scheduled task at log-on/start'; TaskName = 'X100PowerAgent_sdk'; TaskPath = '\EXAMPLE\'; TaskHidden = $true; ExistingFolder = 'C:\Program Files (x86)\EXAMPLE\DeviceHub\dll'; FileFolderExists = $false }
$hub = [pscustomobject]@{ Name = 'Example Device Hub'; Publisher = 'Example Inc.'; Installed = '4.2.0.4'; Status = 'Not checked'; InstallLocation = 'C:\Program Files (x86)\EXAMPLE\DeviceHub' }
$gd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $gone -Software @($hub))) { $gd[$x.Title] = $x.Body }
$svcGone = [pscustomobject]@{ Kind = 'Service'; Name = 'Example Updater'; Path = 'C:\Program Files\Gone\upd.exe'; Maker = 'Unknown maker'; Signature = 'Missing'; Flags = @('Missing file'); Microsoft = $false; State = 'Stopped'; StartMode = 'Auto'; ServiceName = 'ExUpd'; ExistingFolder = 'C:\Program Files'; FileFolderExists = $false }
$sgd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $svcGone -Software @())) { $sgd[$x.Title] = $x.Body }
$runKey = [pscustomobject]@{ Kind = 'Startup'; Name = 'Helper'; Path = 'C:\Tools\helper.exe'; Maker = 'Example'; Signature = 'Valid'; Flags = @(); Microsoft = $false; Where = 'Startup (this user)'; Registry = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run'; ValueName = 'Helper' }
$rkd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $runKey -Software @())) { $rkd[$x.Title] = $x.Body }
$gu = Get-DWLookupUrl $gone
Check 'C-010-26' ($gd['What it is'] -match 'From its folder: EXAMPLE > DeviceHub > dll > Plugins > Mouse > EXAMPLE X100\.' -and $gd['What it is'] -match 'tied to a device: Mouse > EXAMPLE X100' -and $gd['Why it may be like this'] -match 'Part of its folder is gone' -and $gd['Why it may be like this'] -match 'Example Device Hub, is still installed' -and $gd['Why it may be like this'] -match 'belongs to a device \(Mouse > EXAMPLE X100\)' -and $gd['How to stop or remove it'] -match 'cannot break anything' -and $gd['How to stop or remove it'] -match 'click the arrow next to "Task Scheduler Library" and open the folder EXAMPLE' -and $gd['How to stop or remove it'] -match 'Show Hidden Tasks' -and $gd['How to stop or remove it'] -match 'Right-click "X100PowerAgent_sdk"' -and $sgd['Why it may be like this'] -match 'whole program folder is gone' -and $sgd['How to stop or remove it'] -match 'sc\.exe delete "ExUpd"' -and $rkd['How to stop or remove it'] -match 'switch off "Helper"' -and $rkd['How to stop or remove it'] -notmatch 'Registry Editor' -and -not $rkd.ContainsKey('Why it may be like this') -and $gu -eq ('https://www.bing.com/search?q=' + [Uri]::EscapeDataString('X100PowerAgent.exe X100PowerAgent_sdk EXAMPLE EXAMPLE X100'))) 'The side panel says what an item belongs to (from its folders and the device they name), why a flagged item is like that (folder gone, program still installed, device add-on removed) and exactly where to turn it off or remove it'
# ---- Round 19d: startup on/off, winget description ----
$saKey = 'HKCU:\Software\DeviceWatchTest-' + [guid]::NewGuid().ToString('N')
$saPath = $saKey + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
New-Item -Path $saPath -Force | Out-Null
New-ItemProperty -Path $saPath -Name 'Example Off' -PropertyType Binary -Value ([byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) | Out-Null
New-ItemProperty -Path $saPath -Name 'Example On' -PropertyType Binary -Value ([byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) | Out-Null
$sa = Get-DWStartupApproved $saKey 'Run'; Remove-Item -Path $saKey -Recurse -Force
$offItem = [pscustomobject]@{ Kind = 'Startup'; Name = 'Example Off'; Path = 'C:\Tools\x.exe'; Maker = 'Example'; Signature = 'Valid'; Flags = @(); Microsoft = $false; Where = 'Startup (this user)'; Enabled = $false; Registry = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run'; ValueName = 'Example Off' }
$offd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $offItem -Software @())) { $offd[$x.Title] = $x.Body }
$showD = "Found Dokany [dokan-dev.Dokany]`r`nVersion: 2.3.1.1000`r`nPublisher: Dokany Project`r`nDescription: Dokan is a user mode file system library for Windows.`r`n  It lets programs create their own file systems.`r`nHomepage: https://dokan-dev.github.io/`r`nLicense: LGPL`r`n"
$dl = ConvertFrom-DWWingetShow $showD
$dk = [pscustomobject]@{ Name = 'Dokan Library 2.3.0.1000 Bundle'; Publisher = 'Dokany Project'; Installed = '2.3.0.1000'; Available = '2.3.1.1000'; WingetId = 'dokan-dev.Dokany'; Status = 'Update available'; Running = $false; Scope = 'All users'; Group = 'Other'; InstallLocation = '' }
$dk2 = $dk.PSObject.Copy(); $dk2 | Add-Member NoteProperty Links $dl -Force
$dkw = (@(Get-DWSoftwareDetail -Item $dk2) | Where-Object Title -eq 'What it is')[0].Body; $dkw0 = (@(Get-DWSoftwareDetail -Item $dk) | Where-Object Title -eq 'What it is')[0].Body
$nw = $dk.PSObject.Copy(); $nw.WingetId = ''; $nww = (@(Get-DWSoftwareDetail -Item $nw) | Where-Object Title -eq 'What it is')[0].Body
Check 'C-010-27' ($sa['Example Off'] -eq $false -and $sa['Example On'] -eq $true -and $offd['What it is'] -match 'Turned off: it is registered, but it is switched off in Startup apps' -and $dl.Description -eq 'Dokan is a user mode file system library for Windows. It lets programs create their own file systems.' -and $dl.Homepage -eq 'https://dokan-dev.github.io/' -and $dkw -match '^Dokan is a user mode file system library' -and $dkw0 -match '^Looking up its description' -and $nww -match '^Windows Package Manager does not know this program') 'Startup entries switched off in Startup apps are shown as turned off (owner: Opera); a program''s panel starts with the description from its Windows Package Manager entry, or says there is none'
# ---- Round 19e: services Windows hides, their own descriptions, app aliases ----
$lsm = Get-DWServiceRegistry 'LSM'
$hid = [pscustomobject]@{ Kind = 'Service'; Name = 'ExampleQcService'; Path = ''; Maker = 'Not shown by Windows'; Signature = 'Hidden'; Flags = @(); Microsoft = $false; State = 'Stopped'; StartMode = 'Manual'; ServiceName = 'ExampleQcService'; ServiceDescription = 'Example quality service for the security processor.' }
$hidd = @{}; foreach ($x in @(Get-DWRunningDetail -Item $hid -Software @())) { $hidd[$x.Title] = $x.Body }
$hidFlags = @(Get-DWRunningFlags '' ([pscustomobject]@{ Status = 'Hidden'; Signer = ''; Company = '' }) @())
$alias = Get-DWPackageInfo 'C:\Users\example\AppData\Local\Microsoft\WindowsApps\ExampleChat_cv1g1gvanyjgm\examplechat.exe' @{ Kind = @{}; Start = @{}; Family = @{ 'examplechat_cv1g1gvanyjgm' = [pscustomobject]@{ Location = $pkRoot; Kind = 'Store'; Publisher = 'CN=Example Chat Inc., O=Example'; FullName = '5319275A.ExampleDesktop_2.2646.103.0_x64__cv1g1gvanyjgm' } } }
Write-Output ('LSM registry: image=' + [bool]$lsm.ImagePath + ' dll=' + [IO.Path]::GetFileName($lsm.ServiceDll) + ' start=' + $lsm.Start + ' description=' + $lsm.Description)
Check 'C-010-28' ($lsm.ImagePath -match '(?i)svchost\.exe' -and $lsm.ServiceDll -match '(?i)\\System32\\lsm\.dll$' -and $lsm.Description -and $lsm.Description -notlike '@*' -and $hidFlags.Count -eq 0 -and $hidd['What it is'] -match '^Windows describes it as: "Example quality service' -and $hidd['Who made it'] -match 'does not show a normal user which file' -and (Get-DWLookupUrl $hid) -eq ('https://www.bing.com/search?q=' + [Uri]::EscapeDataString('ExampleQcService Windows service')) -and $null -ne $alias -and $alias.Name -eq 'Example Chat' -and $alias.Publisher -eq 'Example Chat Inc.') 'A service Windows hides details of is read from its registry entry (file or svchost DLL, start mode, Windows'' own description), is never called "unsigned", and can still be looked up; a Store app alias is named from its package'
$fxT = Get-DWXFixAction $gone; $fxS = Get-DWXFixAction $svcGone; $fxR = Get-DWXFixAction $runKey; $fxM = Get-DWXFixAction ([pscustomobject]@{ Kind = 'Startup'; Name = 'Old'; Flags = @('Missing file'); Registry = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run'; ValueName = 'Old' })
$howSec = @(Get-DWRunningDetail -Item $gone -Software @($hub) | Where-Object Title -eq 'How to stop or remove it')[0]
Check 'C-010-29' ($fxT.Kind -eq 'taskschd' -and $fxT.Hint -match 'open EXAMPLE' -and $fxT.Hint -match 'Show Hidden Tasks' -and $fxS.Kind -eq 'services' -and $fxR.Kind -eq 'startupapps' -and $fxM.Kind -eq 'regedit' -and $fxM.Target -eq 'Computer\HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run' -and $howSec.ActionVisibility -eq 'Visible' -and $howSec.ActionLabel -eq 'Open Task Scheduler') 'Under "How to stop or remove it" a button opens the right place for that item (Task Scheduler, Startup apps, Registry Editor at the entry, the Startup folder, Services, Device Manager, Task Manager) and says what to do there'
# ---- Round 19h: a device of any maker can be added ----
$akai = New-DeviceWatchManualDevice -Maker 'Akai Professional' -Product 'MPD218'
$akaiRow = New-DeviceWatchManualDeviceRow -Device $akai
$rmeBad = $false; try { [void](New-DeviceWatchManualDevice -Maker 'RME' -Product 'M-1620 Pro') } catch { $rmeBad = $true }
$evil = $false; try { [void](New-DeviceWatchManualDevice -Maker '<script>' -Product 'X1') } catch { $evil = $true }
Check 'C-010-30' ($akai.Maker -eq 'Akai Professional' -and $akai.Product -eq 'MPD218' -and -not $akai.InstalledVersion -and $akaiRow.Name -eq 'Akai Professional MPD218' -and $akaiRow.MatchDetails -match 'no automatic firmware or driver check for Akai Professional' -and $akaiRow.MatchDetails -match 'No installed version was entered' -and $rmeBad -and $evil -and (Test-DWManualDevice $akai)) 'Add a device accepts any maker (listed, not checked; version optional); RME still needs a firmware version to check'
$rsw = [Diagnostics.Stopwatch]::StartNew(); $live = Get-DeviceWatchRunning; $rsw.Stop()
$kinds = @($live.Items | Group-Object Kind | ForEach-Object { $_.Name + '=' + $_.Count })
Write-Output ('What''s running on this CI runner: ' + ($kinds -join ', ') + ' in ' + [int]$rsw.Elapsed.TotalSeconds + ' s; flagged ' + @($live.Items | Where-Object { @($_.Flags).Count }).Count)
Check 'C-010-20c' (@($live.Items | Where-Object { $_.Kind -eq 'Service' -and [string]$_.ServiceName -in @('LSM', 'NetSetupSvc', 'McmSvc') }).Count -eq 0 -and @($live.Items | Where-Object { $_.Kind -eq 'Service' -and @($_.Flags) -contains 'Unsigned' -and -not $_.Path }).Count -eq 0 -and @($live.Items | Where-Object Kind -eq 'Program').Count -gt 5 -and $rsw.Elapsed.TotalSeconds -lt 180 -and @($live.Items | Where-Object { $_.PSObject.Properties['CommandLine'] }).Count -eq 0) ('What''s running reads this machine''s programs, startup items, services and drivers read-only in ' + [int]$rsw.Elapsed.TotalSeconds + ' s and keeps no command lines')

Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ('CLAUDE 0.10: pass=' + ($script:n - $script:fail) + ' fail=' + $script:fail)
if ($script:fail) { exit 1 }
