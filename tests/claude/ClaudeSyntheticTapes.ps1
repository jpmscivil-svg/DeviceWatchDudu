# CLAUDE-AUTHORED synthetic recordings for the offline replay (Workstream B). Every device is invented; maker pages are
# the recorded public responses in ClaudeRecordedMakerResponses.ps1 or invented pages. Expected results below were
# written by hand from what each invented device is, independently of the code under test.
# G34: stable synthetic identities. The physical key (and so the card id 'container:<key>') and the component id are
# derived from the invented device name alone, so expectations can name exact cards and components.
function Get-ClaudeSynKey([string]$Name) { $sha = [Security.Cryptography.SHA256]::Create(); -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('synthetic-device:' + $Name)) | ForEach-Object { $_.ToString('x2') }) }
function Get-ClaudeSynCardId([string]$Name) { 'container:' + (Get-ClaudeSynKey $Name) }
function Get-ClaudeSynComponentId([string]$Name) { 'syn-' + (Get-ClaudeSynKey $Name).Substring(0, 12) }
function New-ClaudeSynRow([string]$Name, [string]$Provider, [string]$Version, [string[]]$Ids, [hashtable]$Extra = @{}) {
    $key = Get-ClaudeSynKey $Name
    $h = [ordered]@{ Id = ('syn-' + $key.Substring(0, 12)); Name = $Name; PhysicalName = $Name; Kind = 'driver'; Provider = $Provider; Manufacturer = $Provider; InstalledVersion = $Version; MakerVersion = ''
        AvailableVersion = 'Not verified'; Status = 'Review'; StatusLabel = ''; Evidence = 'Unchecked'; Category = 'Other devices'; PnpClass = 'USB'; Enumerator = 'USB'; PhysicalKey = $key
        NameSource = 'DeviceReported'; HasProblem = $false; ConnectionState = 'Connected'; PrivateHardwareIds = @($Ids); PrivateCompatibleIds = @(); MatchDetails = ''; SourceName = ''; SourceUrl = $null
        ActionTarget = $null; WindowsUpdateTitle = ''; Description = ''; ReleaseNotes = ''; Cost = ''; ActionLabel = ''; CheckedAt = ''; DriverDate = '2025-06-01' }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    [pscustomobject]$h
}
# Synthetic RME downloads page in the published layout (same fixture as tests\Test-GptMakers.ps1).
$ClaudeRmePage = '<ul><li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>MADIface USB driver</div><div>2026-11-25</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_1037.zip">Download</a> Driver for Windows 10 / 11, Intel x64 and Arm, version <strong>1.0.37</strong><div><b>Supported products</b><br>Fireface UFX II, Fireface UFX+, MADIface USB</div></li><li data-os="windows" data-driver="driver"><div class="sub-row-title"><div>Older MADIface USB driver</div><div>2024-12-18</div></div><a href="https://www.rme-audio.de/downloads/driver_madiface_win_09845.zip">Download</a> version <strong>0.9845</strong><div><b>Supported products</b><br>Fireface UFX+, MADIface USB</div></li></ul>'
$ClaudeDellPage = '<html><body><h1>Dell UltraSharp 27 4K USB-C Hub Monitor - U2723QE</h1><table><tr><td>Dell U2723QE Monitor Firmware Update</td><td>Firmware</td><td>M3T105</td><td>Windows 11, Windows 10</td></tr><tr><td>Dell U2723QE Monitor Driver</td><td>Driver</td><td>Version 1.0.0.0</td><td>Windows 11, Windows 10 64-bit</td></tr></table></body></html>'
function New-ClaudeDeskTape {
    $rows = @(
        (New-ClaudeSynRow 'Jabra Speak 410' 'Microsoft' '10.0.26100.1' @('USB\VID_0B0E&PID_0412&REV_0100'))
        (New-ClaudeSynRow 'Elgato Stream Deck XL' 'Microsoft' '10.0.26100.1' @('USB\VID_0FD9&PID_006C&REV_0200'))
        (New-ClaudeSynRow 'Contoso Studio Webcam' 'Contoso' '2.1.0.0' @('USB\VID_ABCD&PID_1234&REV_0100') @{ Category = 'Cameras'; PnpClass = 'Camera' })
        (New-ClaudeSynRow 'Fabrikam Sensor Hub' 'Fabrikam' '1.4.0.2' @('USB\VID_ABCD&PID_9999&REV_0001'))
        (New-ClaudeSynRow 'DELL U2723QE' 'Microsoft' '10.0.26100.1' @('MONITOR\DELA1B2') @{ NameSource = 'MonitorEdid'; Category = 'Monitors'; PnpClass = 'Monitor'; Enumerator = 'DISPLAY' })
        (New-ClaudeSynRow 'Northwind Travel Headset' 'Northwind' '3.0.0.0' @('BTHENUM\{0000110b-0000-1000-8000-00805f9b34fb}_VID&0001_PID&0002') @{ ConnectionState = 'Disconnected'; Category = 'Bluetooth'; PnpClass = 'Bluetooth'; Enumerator = 'BTHENUM' })
        (New-ClaudeSynRow 'Fireface UFX+' 'RME' '1.0.0.0' @('USB\VID_2A39&PID_FFFF&REV_0100') @{ Category = 'Sound, video and game controllers'; PnpClass = 'MEDIA'; DriverDate = '2026-11-25' })
        (New-ClaudeSynRow 'PCI Express Root Port' 'Microsoft' '10.0.26100.1' @('PCI\VEN_8086&DEV_7A38') @{ PnpClass = 'System'; Enumerator = 'PCI'; Category = 'System devices' })
    )
    $inv = [pscustomobject]@{ Items = $rows; Notices = @(); SystemModel = 'Example PC'; BoardModel = ''; BoardMaker = ''; BoardProduct = ''; Specs = @() }
    $now = '2026-11-29T12:00:00.0000000Z'
    $offer = [pscustomobject]@{ Id = 'syn-offer-1'; Title = 'Contoso - Camera - 2.4.0.1'; HardwareIds = @('USB\VID_ABCD&PID_1234&REV_0100'); DriverClass = 'Camera'; Provider = 'Contoso'; Manufacturer = 'Contoso'; Model = 'Contoso Studio Webcam'; DriverDate = '2026-10-01'; IsHidden = $false; BrowseOnly = $false; ReleaseNotes = '' }
    $wu = [pscustomobject]@{ Success = $true; Partial = $false; Cancelled = $false; TimedOut = $false; Updates = @($offer); Notices = @(); CheckedAt = $now; CompletedAt = $now; IncludesOptional = $true; IncludesHidden = $false; PolicyRestricted = $false; PolicyReason = ''; Isolated = $false }
    New-DWTape -Note 'synthetic desk' -Entries @(
        (New-DWTapeEntry -Kind 'inventory' -Key 'physical' -Value $inv)
        (New-DWTapeEntry -Kind 'utilities' -Key 'installed' -Value $null)
        (New-DWTapeEntry -Kind 'platform' -Key 'host' -Value ([pscustomobject]@{ Build = 26100; Arch = 'AMD64' }) -Times 2)
        (New-DWTapeEntry -Kind 'windows-update' -Key 'search' -Value $wu)
        (New-DWTapeEntry -Kind 'installed-apps' -Key 'RME MADIface USB Driver|RME MADIface USB|RME MADIface Driver|RME MADIFace' -Value @([pscustomobject]@{ Name = 'RME MADIface USB'; Publisher = 'RME'; Version = '1.0.37'; Scope = 'MakerApp' }))
        (New-DWTapeEntry -Kind 'http' -Key 'https://www.rme-audio.de/downloads.html' -Value $ClaudeRmePage)
        (New-DWTapeEntry -Kind 'installed-apps' -Key 'Jabra Direct' -Value @([pscustomobject]@{ Name = 'Jabra Direct'; Publisher = 'GN Audio A/S'; Version = '8.4.30601'; Scope = 'MakerApp' }))
        (New-DWTapeEntry -Kind 'installed-apps' -Key 'Stream Deck|Elgato Stream Deck' -Value @([pscustomobject]@{ Name = 'Stream Deck'; Publisher = 'Elgato'; Version = '7.6.1.22093'; Scope = 'MakerApp' }))
        (New-DWTapeEntry -Kind 'http' -Key 'https://www.jabra.com/support/release-notes/release-note-jabra-direct' -Value $RecordedJabra)
        (New-DWTapeEntry -Kind 'http' -Key 'https://help.elgato.com/api/v2/help_center/en-us/sections/5162671529357/articles.json?per_page=5&sort_by=created_at&sort_order=desc' -Value $RecordedElgato)
        # G42: every input the scan reads is in the recording. The catalog was unreachable when this desk was recorded.
        (New-DWTapeEntry -Kind 'http' -Key 'https://www.catalog.update.microsoft.com/Search.aspx?q=USB%5CVID_ABCD%26PID_1234' -Outcome Error -Message 'synthetic: catalog unreachable')
        (New-DWTapeEntry -Kind 'http' -Key 'https://www.catalog.update.microsoft.com/Search.aspx?q=USB%5CVID_ABCD%26PID_9999' -Outcome Error -Message 'synthetic: catalog unreachable')
        (New-DWTapeEntry -Kind 'http' -Key 'https://www.catalog.update.microsoft.com/Search.aspx?q=USB%5CVID_2A39%26PID_FFFF' -Outcome Error -Message 'synthetic: catalog unreachable')
        (New-DWTapeEntry -Kind 'http-page' -Key 'https://www.dell.com/support/home/en-us/product-support/product/dell-u2723qe-monitor/drivers' -Value ([pscustomobject]@{ Url = 'https://www.dell.com/support/home/en-us/product-support/product/dell-u2723qe-monitor/drivers'; Content = $ClaudeDellPage }) -Times 2)   # read by the Dell firmware provider and by discovery for the monitor driver
    )
}
# Hand-written expectations. Verifiable (on a component): an independently known answer for a supported check; K7 is
# measured over these component/app checks (G43). Every card is listed by
# its stable id, and every component that makes a claim is listed with its result (and version for updates).
$ClaudeDeskExpected = @(
    @{ Id = (Get-ClaudeSynCardId 'Jabra Speak 410'); Name = 'Jabra Speak 410'; Result = 'UpdateAvailable'; Verifiable = $true; Components = @(@{ Id = 'maker:Jabra:MakerApp'; Result = 'UpdateAvailable'; Version = '8.5.32302'; Verifiable = $true }) }   # Jabra Direct 8.4.30601 installed, 8.5.32302 published
    @{ Id = (Get-ClaudeSynCardId 'Elgato Stream Deck XL'); Name = 'Elgato Stream Deck XL'; Result = 'Unverified'; Components = @(@{ Id = 'maker:StreamDeck:MakerApp'; Result = 'UpToDate'; Verifiable = $true }) }   # app current; device firmware not checkable
    @{ Id = (Get-ClaudeSynCardId 'Contoso Studio Webcam'); Name = 'Contoso Studio Webcam'; Result = 'UpdateAvailable'; Verifiable = $true; Components = @(@{ Id = (Get-ClaudeSynComponentId 'Contoso Studio Webcam'); Result = 'UpdateAvailable'; Verifiable = $true }) }   # exact-ID Windows Update offer
    @{ Id = (Get-ClaudeSynCardId 'Fabrikam Sensor Hub'); Name = 'Fabrikam Sensor Hub'; Result = 'Unverified' }   # unknown maker, no offer
    @{ Id = (Get-ClaudeSynCardId 'DELL U2723QE'); Name = 'DELL U2723QE'; Result = 'Possible' }   # firmware M3T105 published; installed firmware unreadable
    @{ Id = (Get-ClaudeSynCardId 'Northwind Travel Headset'); Name = 'Northwind Travel Headset'; Result = 'NotConnected' }
    @{ Id = (Get-ClaudeSynCardId 'Fireface UFX+'); Name = 'Fireface UFX+'; Result = 'UpToDate'; Verifiable = $true; Components = @(@{ Id = (Get-ClaudeSynComponentId 'Fireface UFX+'); Result = 'UpToDate'; Verifiable = $true }) }   # RME driver package 1.0.37 = newest listed
    @{ Id = (Get-ClaudeSynCardId 'PCI Express Root Port'); Name = 'PCI Express Root Port'; Result = 'Internal' }
)
