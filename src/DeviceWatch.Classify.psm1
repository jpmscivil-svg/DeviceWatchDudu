# CLAUDE-AUTHORED (0.10): what kind of thing each device card is, so the list shows real hardware first.
# Presentation only: no component finding, claim or evidence is changed here (the acceptance replay's per-record
# results are unaffected). A card is re-labelled only when EVERY one of its components fits the category.
#   WindowsBuiltin - software parts of Windows itself (streaming proxies, Bluetooth enumerators and protocol layers):
#                    no hardware and no maker; Windows Update keeps them current. Hidden with the internal components.
#   Virtual        - virtual drivers that a program installed (no hardware bus): listed in the Software tab.
#   Included       - a driver that ships inside another driver package (NVIDIA HDMI/DisplayPort audio comes with the
#                    graphics driver): shown with that note, not counted as "unable to verify".
#   OnboardAudio   - motherboard audio (Realtek): its driver comes from the board or PC maker, not from Realtek.
Set-StrictMode -Version 2.0
function Get-DWCV($o, [string]$n, $d = '') { if ($null -ne $o) { $p = $o.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) { return $p.Value } }; return $d }
# Windows' own software devices, by the names Windows gives them. A name alone is not enough: the driver must also
# come from Microsoft. Real devices that use a Microsoft driver (a USB headset, a monitor) are never in this list.
$script:BuiltinNames = '^(?:' + (@(
    'Microsoft Streaming (?:Service|Clock|Quality Manager) Proxy',
    'Microsoft Streaming Tee/Sink-to-Sink Converter',
    'Microsoft Bluetooth (?:LE )?Enumerator',
    'Microsoft Bluetooth (?:A2dp Source|Avrcp Transport Driver)',
    'Bluetooth Device \((?:RFCOMM Protocol TDI|Personal Area Network)\)',
    'Bluetooth LE Generic Attribute Service',
    'Microsoft (?:Device Association Root Enumerator|Radio Device Enumeration Bus|RRAS Root Enumerator|Virtual Drive Enumerator|Kernel Debug Network Adapter|Wi-Fi Direct Virtual Adapter(?: #\d+)?|Hypervisor Service|System Management BIOS Driver|Windows Management Interface for ACPI|Basic Display Driver|Basic Render Driver|Storage Spaces Controller|Print to PDF|GS Wavetable Synth|Input Configuration Device|Trusted Wireless Audio|Network Adapter Multiplexor Driver|Teredo Tunneling Adapter|ISATAP Adapter|6to4 Adapter)',
    'Microsoft Hyper-V [A-Za-z ]+',
    'Composite Bus Enumerator', 'UMBus Root Bus Enumerator', 'NDIS Virtual Network Adapter Enumerator',
    'Plug and Play Software Device Enumerator', 'Remote Desktop Device Redirector Bus', 'Generic software device',
    'Volume Manager', 'Charge Arbitration Driver', 'Root Print Queue', 'Local Print Queue', 'Microsoft IPP Class Driver',
    'WAN Miniport \([A-Za-z0-9 /]+\)', 'Teredo Tunneling Pseudo-Interface'
) -join '|') + ')$'
# Virtual drivers installed by programs. Any device a non-Microsoft driver creates on the ROOT or SWD bus has no
# hardware behind it; the names below cover virtual drivers that appear on other buses.
$script:VirtualNames = '(?i)\b(?:teVirtualMIDI|virtualMIDI|loopMIDI|rtpMIDI|VB-Audio|Voicemeeter|Virtual Audio Cable|Steam Streaming (?:Speakers|Microphone)|NVIDIA Virtual Audio Device|OBS Virtual|Parsec Virtual|Virtual Desktop Audio|Oculus Virtual Audio|Meta Virtual Audio|Elgato Virtual|SteelSeries Sonar|Sonar Virtual|Krisp|NVIDIA Broadcast|DroidCam|Iriun|ManyCam|Snap Camera|XSplit|vJoy|ViGEm|Virtual Gamepad)\b'
function Test-DWWindowsBuiltin($Row) {
    if ($null -eq $Row -or [string](Get-DWCV $Row 'Kind' 'driver') -ne 'driver') { return $false }
    if ([bool](Get-DWCV $Row 'HasProblem' $false)) { return $false }   # a device with a problem is always shown
    $name = ([string](Get-DWCV $Row 'Name' '')).Trim()
    return ([string](Get-DWCV $Row 'Provider' '') -match '^(?i)Microsoft' -and $name -match $script:BuiltinNames)
}
function Test-DWVirtualDriver($Row) {
    if ($null -eq $Row -or [string](Get-DWCV $Row 'Kind' 'driver') -ne 'driver') { return $false }
    $provider = [string](Get-DWCV $Row 'Provider' ''); $enum = [string](Get-DWCV $Row 'Enumerator' '')
    if ($provider -match '^(?i)Microsoft') { return $false }
    if ($enum -in @('ROOT', 'SWD')) { return $true }
    return ([string](Get-DWCV $Row 'Name' '') -match $script:VirtualNames)
}
function Test-DWUsbNetworkLink($Row) {
    # A network link over USB that Windows' own RNDIS driver runs (an RME M-series unit's USB connection, a phone
    # sharing its connection): there is nothing separate to update.
    return ([string](Get-DWCV $Row 'Kind' 'driver') -eq 'driver' -and [string](Get-DWCV $Row 'Provider' '') -match '^(?i)Microsoft' -and [string](Get-DWCV $Row 'Name' '') -match '^(?i)Remote NDIS (Compatible|based Internet Sharing) Device')
}
function Test-DWIncludedDriver($Row) {
    # NVIDIA HDMI/DisplayPort audio is installed by, and only updated through, the NVIDIA graphics driver package.
    return ([string](Get-DWCV $Row 'Kind' 'driver') -eq 'driver' -and [string](Get-DWCV $Row 'Provider' '') -match '^(?i)NVIDIA' -and [string](Get-DWCV $Row 'Name' '') -match '^(?i)NVIDIA High Definition Audio')
}
function Test-DWOnboardAudio($Row) {
    return ([string](Get-DWCV $Row 'Kind' 'driver') -eq 'driver' -and [string](Get-DWCV $Row 'Provider' '') -match '^(?i)Realtek' -and [string](Get-DWCV $Row 'Name' '') -match '^(?i)Realtek.{0,20}Audio')
}
function Get-DWCardCategory($Card) {
    # One category for the whole card, from its components (all of them must agree; otherwise it is a device).
    # Plain loops: this runs for every card on every scan, and pipelines cost a millisecond each at 1,000 cards.
    $parts = @(Get-DWCV $Card 'Components' @())
    $n = 0; $builtin = 0; $virtual = 0; $included = 0; $onboard = 0; $rndis = 0
    foreach ($p in $parts) {
        if ($null -eq $p) { continue }
        $n++
        if (Test-DWWindowsBuiltin $p) { $builtin++ }
        if (Test-DWVirtualDriver $p) { $virtual++ }
        if (Test-DWIncludedDriver $p) { $included++ }
        if (Test-DWOnboardAudio $p) { $onboard++ }
        if (Test-DWUsbNetworkLink $p) { $rndis++ }
    }
    if ($n -eq 0) { return 'Device' }
    if ($builtin -eq $n) { return 'WindowsBuiltin' }
    if ($virtual -eq $n) { return 'Virtual' }
    if ($included -eq $n) { return 'Included' }
    if ($rndis -eq $n) { return 'UsbNetworkLink' }
    if ($onboard -gt 0) { return 'OnboardAudio' }
    return 'Device'
}
Export-ModuleMember -Function Test-DWUsbNetworkLink, Test-DWWindowsBuiltin, Test-DWVirtualDriver, Test-DWIncludedDriver, Test-DWOnboardAudio, Get-DWCardCategory
