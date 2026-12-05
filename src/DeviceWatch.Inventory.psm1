# Local inventory and Windows Update metadata only. No collected data is persisted.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Tape.psm1')   # Workstream B: record/replay seam
Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.ActivityLog.psm1')   # 0.10: activity log (no-op unless a session log is open)
function Get-DWValue {
    param($Object,[string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    try { $value=$Object.$Name; if ($null -eq $value) { return $Default }; return $value }
    catch { return $Default }
}
function Get-DWPublicId {
    param([string]$Kind,[string]$Name,[string]$Provider,[string]$Instance='', [byte[]]$IdentityKey)
    if ($Instance -and $IdentityKey -and $IdentityKey.Length -eq 32) {
        $hmac = New-Object Security.Cryptography.HMACSHA256
        try { $hmac.Key=$IdentityKey; return ([BitConverter]::ToString($hmac.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Kind+'|'+$Instance).ToLowerInvariant())))).Replace('-','').ToLowerInvariant() }
        finally { $hmac.Dispose() }
    }
    $identity=('{0}|{1}|{2}' -f $Kind.Trim(),$Name.Trim(),$Provider.Trim()).ToLowerInvariant()
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function New-DWItem {
    param([hashtable]$Values)
    $fields=[ordered]@{
        Id='';Name='Unknown device';Kind='driver';InstalledVersion='Not exposed'
        AvailableVersion='Not verified';Status='Review';StatusLabel='Check publisher'
        Provider='Unknown';Description='';MatchDetails='';Cost='Check publisher'
        SourceName='Local Windows inventory';SourceUrl=$null;ActionLabel='Check publisher'
        ActionTarget=$null;ReleaseNotes='';Method='Local inventory';CheckedAt=$null
        WindowsUpdateTitle='';PrivateHardwareIds=@();PrivateCompatibleIds=@();Category='Other devices'
        PhysicalKey='';PhysicalName='';PnpClass='';Enumerator='';HasProblem=$false;ConnectionState='Unknown';VersionScope=''
    }
    foreach ($key in @($fields.Keys)) { if ($Values.ContainsKey($key)) { $fields[$key]=$Values[$key] } }
    if (-not $fields.VersionScope) { $fields.VersionScope=switch ([string]$fields.Kind) { 'firmware' {'Firmware'}; 'utility' {'MakerApp'}; default {'Driver'} } }
    if ([string]::IsNullOrWhiteSpace([string]$fields.Id)) { $fields.Id=Get-DWPublicId $fields.Kind $fields.Name $fields.Provider }
    return [pscustomobject]$fields
}
function ConvertTo-DWDate {
    param($Value)
    if ($null -eq $Value) { return '' }
    try {
        if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd') }
        $text=[string]$Value
        if ($text -match '^\d{14}\.') { return [Management.ManagementDateTimeConverter]::ToDateTime($text).ToString('yyyy-MM-dd') }
        return ([datetime]::Parse($text,[Globalization.CultureInfo]::InvariantCulture)).ToString('yyyy-MM-dd')
    } catch { return '' }
}
function Test-DeviceWatchHardwareMatch {
    [CmdletBinding()]
    param([AllowEmptyCollection()][string[]]$HardwareIds,[AllowNull()][AllowEmptyString()][string]$CandidateHardwareId)
    if ([string]::IsNullOrWhiteSpace($CandidateHardwareId)) { return $false }
    foreach ($id in @($HardwareIds)) {
        if (![string]::IsNullOrWhiteSpace($id) -and [string]::Equals($id.Trim(),$CandidateHardwareId.Trim(),[StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}
function Get-DWCategory {
    param([string]$Class,[string]$Kind)
    if ($Kind -eq 'firmware') { return 'Device firmware' }
    switch -Regex ([string]$Class) {
        '^Display$' { return 'Graphics' }
        '^(Net|NetTrans|NetService)$' { return 'Network' }
        '^(MEDIA|AudioEndpoint|AudioProcessingObject)$' { return 'Audio' }
        '^Bluetooth$' { return 'Bluetooth' }
        '^(USB|USBDevice)$' { return 'USB controllers and devices' }
        '^(HIDClass|Keyboard|Mouse)$' { return 'Keyboards, mice and input' }
        '^(DiskDrive|SCSIAdapter|HDC|Volume|CDROM|SDHost)$' { return 'Storage' }
        '^(System|ACPI|Computer)$' { return 'Motherboard and chipset' }
        '^Processor$' { return 'Processor' }
        '^Monitor$' { return 'Monitors' }
        '^(Camera|Image)$' { return 'Cameras and imaging' }
        '^(Printer|PrintQueue)$' { return 'Printers' }
        '^(Battery|Power)$' { return 'Power and battery' }
        '^(Sensor|Biometric|SmartCardReader|SecurityDevices)$' { return 'Security and sensors' }
        '^(SoftwareComponent|SoftwareDevice|Extension)$' { return 'Software components' }
        '^Firmware$' { return 'Device firmware' }
    }
    return 'Other devices'
}
function Get-DeviceWatchInventory {
    # Workstream B: the inventory is one recorded input (sanitised); in replay nothing is read from this PC.
    [CmdletBinding()] param([hashtable]$ProgressState,[byte[]]$IdentityKey,[switch]$PreserveComponents)
    Invoke-DWTapePoint -Kind 'inventory' -Key $(if ($PreserveComponents) { 'physical' } else { 'all' }) -Argument $PSBoundParameters -Live { param($a) Get-DWInventoryLive @a }
}
function Get-DWInventoryLive {
    [CmdletBinding()] param([hashtable]$ProgressState,[byte[]]$IdentityKey,[switch]$PreserveComponents)
    if (-not $IdentityKey -or $IdentityKey.Length -ne 32) {
        $IdentityKey=New-Object byte[] 32; $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($IdentityKey) } finally { $rng.Dispose() }
    }
    $items=New-Object 'System.Collections.Generic.List[object]'
    $notices=New-Object 'System.Collections.Generic.List[string]'
    $model='Windows PC';$now=[datetime]::UtcNow.ToString('o');$memoryBytes=0
    $diskIndex=0
    $diskSizes=New-Object 'System.Collections.Generic.List[object]'
    if (Test-DWCancelled $ProgressState) { return [pscustomobject]@{Items=@();Notices=@('Inventory cancelled.');SystemModel=$model;BoardModel='';Specs=@()} }
    try {
        $system=Get-CimInstance -ClassName Win32_ComputerSystem -Property Manufacturer,Model,TotalPhysicalMemory -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop
        $parts=@(@([string]$system.Manufacturer,[string]$system.Model) | Where-Object { ![string]::IsNullOrWhiteSpace($_) })
        if ($parts.Count -gt 0) { $model=($parts -join ' ').Trim() }
        $memoryBytes=[double](Get-DWValue $system 'TotalPhysicalMemory' 0)
    } catch { $notices.Add('The computer manufacturer and model could not be read.') }
    # Always read the motherboard: PC builders (e.g. boutique system integrators) put their own
    # name and the chipset brand in the system model, while BIOS updates come from the board maker.
    $boardModel='';$boardMaker='';$boardProduct=''
    if (-not (Test-DWCancelled $ProgressState)) {
        try {
            $board=Get-CimInstance -ClassName Win32_BaseBoard -Property Manufacturer,Product -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop
            $candidateBoard=([string]$board.Manufacturer+' '+[string]$board.Product).Trim()
            if ($candidateBoard -and $candidateBoard -notmatch '^(Default string|To Be Filled By O\.E\.M\.|Unknown|Base Board)(\s|$)') { $boardModel=$candidateBoard;$boardMaker=([string]$board.Manufacturer).Trim();$boardProduct=([string]$board.Product).Trim() }
        } catch {}
    }
    if ($boardModel -and $model -match '^(Windows PC|System manufacturer|To Be Filled By O\.E\.M\.|Default string|System Product Name|Unknown)(\s|$)') { $model=$boardModel }
    $driverByDevice=@{}
    try {
        if (Test-DWCancelled $ProgressState) { throw 'Inventory cancelled' }
        $drivers=@(Get-CimInstance -ClassName Win32_PnPSignedDriver -Property DeviceID,DeviceName,DeviceClass,DriverVersion,DriverDate,DriverProviderName,Manufacturer,InfName,IsSigned -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)
        foreach ($driver in $drivers) { if (![string]::IsNullOrWhiteSpace([string]$driver.DeviceID)) { $driverByDevice[[string]$driver.DeviceID]=$driver } }
    } catch { $notices.Add('Installed driver details could not be read. Some devices may have no version information.') }
    $entities=@()
    try {
        if (Test-DWCancelled $ProgressState) { throw 'Inventory cancelled' }
        $entities=@(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'Present = TRUE' -Property DeviceID,Name,Manufacturer,PNPClass,HardwareID,CompatibleID,ConfigManagerErrorCode -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)
    } catch { $notices.Add('The connected-device list could not be read. BIOS and disk checks are still available.') }
    foreach ($entity in $entities) {
        if (Test-DWCancelled $ProgressState) { break }
        $instanceId=[string]$entity.DeviceID;$driver=$null
        $rowIdentity=$instanceId
        if ([string]::IsNullOrWhiteSpace($rowIdentity)) { $rowIdentity='unknown-instance:'+ [guid]::NewGuid().ToString('N') }
        if ($driverByDevice.ContainsKey($instanceId)) { $driver=$driverByDevice[$instanceId] }
        $name=[string]$entity.Name
        if ([string]::IsNullOrWhiteSpace($name) -and $null -ne $driver) { $name=[string]$driver.DeviceName }
        if ([string]::IsNullOrWhiteSpace($name)) { $name='Unnamed connected device' }
        $class=[string]$entity.PNPClass
        if ([string]::IsNullOrWhiteSpace($class) -and $null -ne $driver) { $class=[string]$driver.DeviceClass }
        $provider=[string](Get-DWValue $driver 'DriverProviderName' '')
        if ([string]::IsNullOrWhiteSpace($provider)) { $provider=[string]$entity.Manufacturer }
        if ([string]::IsNullOrWhiteSpace($provider)) { $provider='Unknown' }
        $isFirmware=($class -ieq 'Firmware' -or $instanceId -match '^UEFI\\')
        $isMicrosoft=($provider -match '^(Microsoft|Microsoft Corporation|Microsoft Windows)$')
        $isHardware=($instanceId -match '^(PCI|USB|USBSTOR|ACPI|HDAUDIO|INTELAUDIO|DISPLAY|SCSI|IDE|SD|HID|BTH|BTHENUM|BTHLE|BTHLEDEVICE|BTHHFENUM|UEFI)\\')
        if (-not $PreserveComponents -and !$isFirmware -and $isMicrosoft -and !$isHardware -and [int]$entity.ConfigManagerErrorCode -eq 0) { continue }
        if (-not $PreserveComponents -and !$isFirmware -and $isMicrosoft -and $class -in @('SoftwareDevice','SoftwareComponent','AudioEndpoint','Volume','VolumeSnapshot')) { continue }
        if (-not $PreserveComponents -and !$isFirmware -and $isMicrosoft -and $name -match '^(WAN Miniport|Microsoft (Kernel Debug|Wi-Fi Direct Virtual|Virtual|Hyper-V)|Remote Desktop|Generic volume|Storage volume)') { continue }
        $hardwareIds=@(@(Get-DWValue $entity 'HardwareID' @()) | Where-Object { ![string]::IsNullOrWhiteSpace([string]$_) } | Sort-Object -Unique)
        $compatibleIds=@(@(Get-DWValue $entity 'CompatibleID' @()) | Where-Object { ![string]::IsNullOrWhiteSpace([string]$_) } | Sort-Object -Unique)
        $installedVersion=[string](Get-DWValue $driver 'DriverVersion' '')
        if ([string]::IsNullOrWhiteSpace($installedVersion)) { $installedVersion='Not exposed' }
        $kind='driver';$description=if ([string]::IsNullOrWhiteSpace($class)) { 'Connected hardware driver.' } else { $class+' device driver.' }
        $method='Windows PnP and signed-driver inventory';$details='Installed version reported by Windows. Publisher releases have not been checked.';$statusLabel='Check publisher'
        if ($isFirmware) {
            $kind='firmware';$installedVersion='Not exposed'
            foreach ($hardwareId in $hardwareIds) {
                if ([string]$hardwareId -match '^UEFI\\RES_\{[0-9A-Fa-f-]+\}&REV_([0-9A-Fa-f]+)$') { $installedVersion='Resource 0x'+$Matches[1].ToUpperInvariant();break }
            }
            $description='Firmware resource reported by Windows. Resource revision uses the device manufacturer format.'
            $esrtGuid=[regex]::Match(($hardwareIds -join ' '),'UEFI\\RES_(\{[0-9A-Fa-f-]{36}\})').Groups[1].Value
            if ($esrtGuid) {
                $description+=' Firmware resource ID '+$esrtGuid.ToLowerInvariant()+'.'
                try { $esrtType=[int](Get-ItemProperty -LiteralPath ('HKLM:\HARDWARE\UEFI\ESRT\'+$esrtGuid) -Name Type -ErrorAction Stop).Type
                    $description+=' The UEFI firmware table classes it as '+$(switch ($esrtType) { 1 {'system firmware'} 2 {'device firmware'} 3 {'a UEFI driver'} default {'unknown firmware'} })+'.' } catch {}
            }
            $details='A firmware driver-package version is not the actual firmware version. Check the device publisher for release availability.'
            $method='Windows UEFI firmware resource';$statusLabel='Vendor check needed'
        } else {
            $date=ConvertTo-DWDate (Get-DWValue $driver 'DriverDate')
            if ($date) { $description+=' Driver date: '+$date+'.' }
            $signed=Get-DWValue $driver 'IsSigned'
            if ($null -ne $signed) { if ($signed) { $description+=' Windows reports a signed driver.' } else { $description+=' Windows does not report this driver as signed.' } }
        }
        if ([int]$entity.ConfigManagerErrorCode -ne 0) { $description+=' Windows reports device problem code '+[string]$entity.ConfigManagerErrorCode+'.' }
        $newItem=(New-DWItem @{
            Id=(Get-DWPublicId $kind $name $provider $rowIdentity $IdentityKey)
            Name=$name;Kind=$kind;InstalledVersion=$installedVersion;Provider=$provider
            Description=$description;MatchDetails=$details;Method=$method;CheckedAt=$now
            StatusLabel=$statusLabel;PrivateHardwareIds=$hardwareIds;PrivateCompatibleIds=$compatibleIds
            PnpClass=$class;Enumerator=($instanceId -split '\\',2)[0];HasProblem=([int]$entity.ConfigManagerErrorCode -ne 0);VersionScope=$(if ($isFirmware) {'Firmware'} else {'Driver'})
            Category=$(if ($isFirmware -and $name -match '^System Firmware$') { 'System firmware (BIOS/UEFI)' } else { Get-DWCategory $class $kind })
        })
        if ($PreserveComponents -and $class -eq 'DiskDrive' -and $instanceId) { $newItem.PhysicalKey=Get-DWPublicId 'disk' '' '' $instanceId $IdentityKey }
        # 0.7.1: the driver's own date, so a stale Apps & Features package entry can be told apart from the installed driver.
        $newItem | Add-Member -NotePropertyName DriverDate -NotePropertyValue $(if ($isFirmware) {''} else {ConvertTo-DWDate (Get-DWValue $driver 'DriverDate')})
        $newItem | Add-Member -NotePropertyName TmpInstanceId -NotePropertyValue $instanceId
        $items.Add($newItem)
    }
    try {
        if (Test-DWCancelled $ProgressState) { throw 'Inventory cancelled' }
        $bios=Get-CimInstance -ClassName Win32_BIOS -Property Manufacturer,SMBIOSBIOSVersion,ReleaseDate -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop
        $version=[string]$bios.SMBIOSBIOSVersion;if ([string]::IsNullOrWhiteSpace($version)) { $version='Not exposed' }
        $provider=[string]$bios.Manufacturer;if ([string]::IsNullOrWhiteSpace($provider)) { $provider='Computer manufacturer' }
        $date=ConvertTo-DWDate $bios.ReleaseDate;$description='System BIOS / UEFI version reported by SMBIOS.'
        if ($date) { $description+=' Release date: '+$date+'.' }
        $items.Add((New-DWItem @{
            Name='System BIOS / UEFI';Kind='firmware';InstalledVersion=$version;Provider=$provider;Category='System firmware (BIOS/UEFI)'
            Description=$description;StatusLabel='Vendor check needed';Method='SMBIOS inventory';CheckedAt=$now
            MatchDetails='Check the computer manufacturer for the exact model. Age alone does not establish whether firmware is current.'
        }))
    } catch { $notices.Add('The system BIOS / UEFI version could not be read.') }
    try {
        if (Test-DWCancelled $ProgressState) { throw 'Inventory cancelled' }
        $fullFirmware=@{}
        try {
            if (-not (Test-DWCancelled $ProgressState)) {
                foreach ($pd in @(Get-CimInstance -Namespace 'root/Microsoft/Windows/Storage' -ClassName MSFT_PhysicalDisk -Property DeviceId,FirmwareVersion,FriendlyName,Size -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)) {
                    $fw=[string](Get-DWValue $pd 'FirmwareVersion' ''); $dev=[string](Get-DWValue $pd 'DeviceId' '')
                    if ($fw.Trim() -and $dev) { $fullFirmware[$dev]=[pscustomobject]@{ Firmware=$fw.Trim(); Name=[string](Get-DWValue $pd 'FriendlyName' ''); Size=[double](Get-DWValue $pd 'Size' 0) } }
                }
            }
        } catch {}
        $disks=@(Get-CimInstance -ClassName Win32_DiskDrive -Property Model,FirmwareRevision,Manufacturer,PNPDeviceID,Index,Size -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)
        foreach ($disk in $disks) {
            if (Test-DWCancelled $ProgressState) { break }
            $diskIndex++
            $diskName=[string]$disk.Model;if ([string]::IsNullOrWhiteSpace($diskName)) { $diskName='Storage device' }
            $version=[string]$disk.FirmwareRevision;if ([string]::IsNullOrWhiteSpace($version)) { $version='Not exposed' }
            # Win32_DiskDrive can truncate NVMe firmware revisions (e.g. 4 of 8 characters); prefer the storage API's value when it extends it.
            # The two APIs share the disk number, but that is not treated as proof on its own: the storage
            # record must also name the same model or report the same capacity before its firmware is used.
            $storageFw=$null; $diskKey=[string](Get-DWValue $disk 'Index' '')
            if ($diskKey -and $fullFirmware.ContainsKey($diskKey)) {
                $pdRec=$fullFirmware[$diskKey]; $w32Size=[double](Get-DWValue $disk 'Size' 0)
                $sameName=(($pdRec.Name -replace '\s','') -ne '' -and ($pdRec.Name -replace '\s','') -eq ($diskName -replace '\s',''))
                $sameSize=($w32Size -gt 0 -and $pdRec.Size -gt 0 -and [Math]::Abs($pdRec.Size-$w32Size) -le [Math]::Max([double]67108864,0.005*$pdRec.Size))
                # [double] above: an Int32 first argument makes PowerShell pick Max(int,int), which overflows on large disks.
                $nameKnown=(($pdRec.Name -replace '\s','') -ne '' -and ($diskName -replace '\s','') -ne '')
                # Capacity can corroborate only when one side has no model name; two different names never match.
                if ($sameName -or (-not $nameKnown -and $sameSize)) { $storageFw=$pdRec.Firmware }
            }
            if ($storageFw -and ($version -eq 'Not exposed' -or ($storageFw.Length -gt $version.Trim().Length -and $storageFw.StartsWith($version.Trim(),[StringComparison]::OrdinalIgnoreCase)))) { $version=$storageFw }
            $diskSizes.Add([pscustomobject]@{ Model=$diskName.Trim(); SizeGB=[Math]::Round(([double](Get-DWValue $disk 'Size' 0))/1e9) })
            $provider=[string]$disk.Manufacturer
            if ([string]::IsNullOrWhiteSpace($provider) -or $provider -match '^\(Standard disk drives\)$') { $provider='Storage manufacturer' }
            $diskIdentity=[string](Get-DWValue $disk 'PNPDeviceID' '')
            if (-not $diskIdentity) { $diskIdentity='unknown-disk:'+ [guid]::NewGuid().ToString('N') }
            $items.Add((New-DWItem @{
                Id=(Get-DWPublicId 'disk-firmware' $diskName $provider $diskIdentity $IdentityKey)
                PhysicalKey=$(if ($PreserveComponents -and $diskIdentity -notlike 'unknown-disk:*') { Get-DWPublicId 'disk' '' '' $diskIdentity $IdentityKey } else {''})
                Name=($diskName.Trim()+' firmware');Kind='firmware';InstalledVersion=$version.Trim();Provider=$provider
                Description='Storage firmware revision reported by Windows.';StatusLabel='Vendor check needed';Category='Storage firmware'
                MatchDetails='Storage firmware availability requires a model-specific manufacturer check.';Method='Windows disk firmware inventory';CheckedAt=$now
            }))
        }
    } catch { $notices.Add('Storage firmware revisions could not be read.') }
    # One system firmware, two Windows views: SMBIOS version (BIOS row) and the UEFI 'System Firmware'
    # resource. Merge them so Windows Update capsule offers attach to the row people recognise.
    $sysFw=@($items | Where-Object { $_.Kind -eq 'firmware' -and $_.Name -eq 'System Firmware' })
    $biosRow=@($items | Where-Object { $_.Name -eq 'System BIOS / UEFI' })
    if ($sysFw.Count -eq 1 -and $biosRow.Count -eq 1) {
        $biosRow[0].PrivateHardwareIds=@(@($biosRow[0].PrivateHardwareIds)+@($sysFw[0].PrivateHardwareIds) | Sort-Object -Unique)
        $biosRow[0].PrivateCompatibleIds=@(@($biosRow[0].PrivateCompatibleIds)+@($sysFw[0].PrivateCompatibleIds) | Sort-Object -Unique)
        $biosRow[0].Description=$biosRow[0].Description+' UEFI firmware resource: '+$sysFw[0].InstalledVersion+'.'
        [void]$items.Remove($sysFw[0])
    }
    # Workstation summary (model names only; no serial numbers, user or computer names).
    $specs=New-Object 'System.Collections.Generic.List[object]'
    $specs.Add([pscustomobject]@{ Label='Computer'; Value=$model })
    if ($boardModel) { $specs.Add([pscustomobject]@{ Label='Motherboard'; Value=$boardModel }) }
    if (-not (Test-DWCancelled $ProgressState)) {
        try { foreach ($cpu in @(Get-CimInstance -ClassName Win32_Processor -Property Name,NumberOfCores,NumberOfLogicalProcessors -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)) {
            $specs.Add([pscustomobject]@{ Label='Processor'; Value=(([string]$cpu.Name).Trim()+' ('+[string]$cpu.NumberOfCores+' cores, '+[string]$cpu.NumberOfLogicalProcessors+' threads)') }) } } catch {}
    }
    if ($memoryBytes -gt 0) { $specs.Add([pscustomobject]@{ Label='Memory'; Value=([string][Math]::Round($memoryBytes/1GB)+' GB') }) }
    if (-not (Test-DWCancelled $ProgressState)) {
        try { foreach ($gpu in @(Get-CimInstance -ClassName Win32_VideoController -Property Name -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop)) { if ([string]$gpu.Name) { $specs.Add([pscustomobject]@{ Label='Graphics'; Value=([string]$gpu.Name).Trim() }) } } } catch {}
    }
    foreach ($biosItem in @($items | Where-Object { $_.Name -eq 'System BIOS / UEFI' })) { $specs.Add([pscustomobject]@{ Label='BIOS / UEFI'; Value=($biosItem.Provider+' '+$biosItem.InstalledVersion) }) }
    foreach ($d in $diskSizes) { $specs.Add([pscustomobject]@{ Label='Storage'; Value=($d.Model+$(if ($d.SizeGB -gt 0) { ' ('+[string]$d.SizeGB+' GB)' } else { '' })) }) }
    if (-not (Test-DWCancelled $ProgressState)) {
        try { $os=Get-CimInstance -ClassName Win32_OperatingSystem -Property Caption,Version,BuildNumber -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 15) -ErrorAction Stop
            $specs.Add([pscustomobject]@{ Label='Windows'; Value=(([string]$os.Caption).Trim()+' (build '+[string]$os.BuildNumber+')') }) } catch {}
    }
    if (-not (Test-DWCancelled $ProgressState)) { try { Update-DWDeviceNames $items $ProgressState -IdentityKey $IdentityKey -PreserveComponents:$PreserveComponents } catch { Add-DWStageError $ProgressState 'device-names' $_ } }
    if ($PreserveComponents -and -not (Test-DWCancelled $ProgressState)) { try { Set-DWNameProvenance $items $ProgressState } catch { Add-DWStageError $ProgressState 'name-provenance' $_ } }
    if ($PreserveComponents -and -not (Test-DWCancelled $ProgressState)) {
        try {
            Import-Module (Join-Path $PSScriptRoot 'DeviceWatch.Bluetooth.psm1')
            $bt=Get-DeviceWatchPairedBluetooth -IdentityKey $IdentityKey -ProgressState $ProgressState
            if ($bt.Complete -and @($bt.States).Count -eq 0) {
                # 0.10: the Windows pairing query answered with nothing (owner's PC); ask each paired device's own node.
                $pnp=Get-DeviceWatchBluetoothFromPnp -IdentityKey $IdentityKey
                Write-DWActivity -Area 'bluetooth' -Message ('Pairing query returned '+[int](Get-DWValue $bt 'Endpoints' 0)+' endpoint(s); second source (device nodes): '+[int]$pnp.Devices+' paired device node(s), '+[int]$pnp.WithTime+' with a last-connected time, complete='+$pnp.Complete+'; Bluetooth-class devices by kind: '+$(if ([string](Get-DWValue $pnp 'Enumerators' '')) {[string]$pnp.Enumerators} else {'none'})+'.')
                if ($pnp.Complete) { $bt=$pnp }
            }
            if ($bt.Complete) {
                $btStates=@($bt.States);$btMatched=@($btStates | Where-Object { $k=$_.PhysicalKey; @($items | Where-Object { $_.PhysicalKey -eq $k }).Count }).Count
                Write-DWActivity -Area 'bluetooth' -Message ('Paired devices: '+$btStates.Count+' ('+@($btStates | Where-Object ConnectionState -eq 'Connected').Count+' connected, '+@($btStates | Where-Object ConnectionState -eq 'Disconnected').Count+' not connected, '+@($btStates | Where-Object ConnectionState -eq 'Unknown').Count+' unknown); '+$btMatched+' matched to devices found by the scan.')
                foreach ($state in @($bt.States)) {
                    $matches=@($items | Where-Object { $_.PhysicalKey -eq $state.PhysicalKey })
                    if ($matches.Count) { foreach ($item in $matches) { $item.ConnectionState=$state.ConnectionState; if ($state.Name -ne 'Paired Bluetooth device') { $item.PhysicalName=$state.Name }; if ($state.PSObject.Properties['LastConnectedDays'] -and $null -ne $state.LastConnectedDays) { $item | Add-Member NoteProperty LastConnectedDays $state.LastConnectedDays -Force; $item | Add-Member NoteProperty LastConnected $state.LastConnected -Force } } }
                    else { $items.Add((New-DWItem @{Id=(Get-DWPublicId 'bluetooth' '' '' $state.PhysicalKey $IdentityKey);Name=$state.Name;Kind='driver';Provider='Bluetooth device';Category='Bluetooth';PhysicalKey=$state.PhysicalKey;PhysicalName=$state.Name;ConnectionState=$state.ConnectionState;InstalledVersion='Not exposed';MatchDetails='Paired Bluetooth endpoint; device firmware version is not exposed.'})) }
                }
            } else { $notices.Add('Bluetooth connection state could not be established; no devices were marked disconnected.'); Write-DWActivity -Area 'bluetooth' -Level 'Warn' -Message 'Paired Bluetooth devices could not be listed completely (timeout or Windows refused), so none were marked not connected.' }
        } catch { $notices.Add('Bluetooth connection state unavailable.'); Write-DWActivity -Area 'bluetooth' -Level 'Warn' -Message 'Bluetooth connection state unavailable.' -ErrorRecord $_ }
    }
    $grouped=@{}
    foreach ($item in $items) {
        $key=$item.Id+'|'+$item.InstalledVersion
        if ($grouped.ContainsKey($key)) { $existing=$grouped[$key];$existing.PrivateHardwareIds=@(@($existing.PrivateHardwareIds)+@($item.PrivateHardwareIds) | Sort-Object -Unique);$existing.PrivateCompatibleIds=@(@($existing.PrivateCompatibleIds)+@($item.PrivateCompatibleIds) | Sort-Object -Unique) }
        else { $grouped[$key]=$item }
    }
    $final=if ($PreserveComponents) { @($grouped.Values) } else { @(Merge-DWIdenticalRows @($grouped.Values)) }
    foreach ($item in $final) { if ($item.PSObject.Properties['TmpInstanceId']) { $item.PSObject.Properties.Remove('TmpInstanceId') } }
    return [pscustomobject]@{Items=@($final | Sort-Object Kind,Name,InstalledVersion);Notices=@($notices.ToArray());SystemModel=$model;BoardModel=$boardModel;BoardMaker=$boardMaker;BoardProduct=$boardProduct;Specs=@($specs.ToArray())}
}
function Set-DWProgress {
    param([hashtable]$State,[string]$Message,[int]$Percent=0)
    if ($null -ne $State) { $State['Phase']=$Message;$State['Message']=$Message;$State['Percent']=$Percent }
}
function Test-DWCancelled {
    param([hashtable]$State)
    if ($null -eq $State) { return $false }
    if ($State.ContainsKey('DeadlineUtc') -and [datetime]::UtcNow -ge [datetime]$State.DeadlineUtc) { $State['DeadlineExceeded']=$true; return $true }
    foreach ($key in @('CancelRequested','CancellationRequested','Cancel')) { if ($State.ContainsKey($key) -and [bool]$State[$key]) { return $true } }
    return $false
}
function Get-DWRemainingSeconds {
    param([hashtable]$State,[int]$Maximum)
    if ($null -eq $State -or -not $State.ContainsKey('DeadlineUtc')) { return $Maximum }
    return [int][Math]::Max(1,[Math]::Min($Maximum,[Math]::Ceiling(([datetime]$State.DeadlineUtc-[datetime]::UtcNow).TotalSeconds)))
}
function Initialize-DWSearchCallback {
    if ($null -ne ('DeviceWatch.Native.SearchCompletedCallback' -as [type])) { return }
    $callbackCode=@'
using System;
using System.Runtime.InteropServices;
namespace DeviceWatch.Native {
    [ComVisible(true)]
    [Guid("34F33EAC-426F-4FD7-9B8C-03B92B7E3267")]
    [InterfaceType(ComInterfaceType.InterfaceIsIDispatch)]
    public interface ISearchCallback {
        [DispId(0)]
        void Invoke([MarshalAs(UnmanagedType.IDispatch)] object searchJob,
                    [MarshalAs(UnmanagedType.IDispatch)] object callbackArgs);
    }
    [ComVisible(true)]
    [Guid("C52AB9A1-4308-4E90-B2CB-39111D95B5AE")]
    [ClassInterface(ClassInterfaceType.None)]
    [ComDefaultInterface(typeof(ISearchCallback))]
    public sealed class SearchCompletedCallback : ISearchCallback {
        public void Invoke(object searchJob, object callbackArgs) { }
    }
}
'@
    Add-Type -TypeDefinition $callbackCode -Language CSharp -ErrorAction Stop
}
# Searches whose abort had not settled are parked (see Search-DeviceWatchUpdates). Finish and release any
# that have since completed; return how many are still pending.
function Clear-DWParkedSearches {
    param([bool]$Synthetic=$false)
    $parked=[AppDomain]::CurrentDomain.GetData('DeviceWatch.UnsettledSearches')
    if ($null -eq $parked) { return 0 }
    foreach ($entry in @($parked.ToArray())) {
        $job=$entry[0]; $searcher=$entry[1]; $done=$false
        try { $done=[bool]$job.IsCompleted } catch { $done=$false }
        if (-not $done) { continue }
        try { if ($null -eq $entry[4] -and $null -ne $searcher) { $entry[4]=$searcher.EndSearch($job) } } catch {}
        try { $job.CleanUp() } catch {}
        foreach ($comObject in @($entry[4],$job,$searcher,$entry[2])) { if ($null -ne $comObject -and [Runtime.InteropServices.Marshal]::IsComObject($comObject)) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($comObject) } catch {} } }
        $parked.Remove($entry)
    }
    return @($parked.ToArray() | Where-Object { $_.Count -gt 5 -and [bool]$_[5] -eq $Synthetic }).Count
}
# Round 12 (GPT Option B): Windows Update can stand in for the unavailable Microsoft Update Catalog only when it is
# Microsoft's own service delivering drivers to this PC. Managed or driver-excluding configurations are reported,
# so a missing offer is never read as "nothing newer". Read-only registry reads; nothing is changed.
function Get-DWWindowsUpdateDriverPolicy {
    $reasons=New-Object 'System.Collections.Generic.List[string]'
    $read={ param($path,$name) try { $v=Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction Stop; [string]$v.$name } catch { '' } }
    $wu='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    if ((& $read $wu 'ExcludeWUDriversInQualityUpdate') -eq '1') { $reasons.Add('policy excludes drivers from Windows Update') }
    if ((& $read 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update' 'ExcludeWUDriversInQualityUpdate') -eq '1') { $reasons.Add('device management excludes drivers from Windows Update') }
    if ((& $read ($wu+'\AU') 'UseWUServer') -eq '1') { $reasons.Add('updates come from a managed update server') }
    if ((& $read $wu 'DoNotConnectToWindowsUpdateInternetLocations') -eq '1') { $reasons.Add('policy blocks Windows Update internet locations') }
    if ((& $read 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching' 'SearchOrderConfig') -eq '0') { $reasons.Add('driver downloads from Windows Update are turned off') }
    [pscustomobject]@{ Restricted=($reasons.Count -gt 0); Reason=($reasons -join '; ') }
}
function Get-DWUpdateFaultResult([string]$Fault) {
    # The result a failed or timed-out Windows Update scan really returns (the scan reports failure; it never throws).
    $t = ($Fault -eq 'Timeout')
    [pscustomobject]@{ Success = $false; Partial = $false; Cancelled = $false; TimedOut = $t; Updates = @(); Notices = @($(if ($t) { 'The Windows Update scan timed out. Availability remains unverified.' } else { 'The Windows Update scan failed. Availability remains unverified.' })); CheckedAt = [datetime]::UtcNow.ToString('o'); Isolated = $false; IncludesOptional = $false; IncludesHidden = $false; PolicyRestricted = $false; PolicyReason = ''; CompletedAt = '' }
}
function Search-DeviceWatchUpdates {
    [CmdletBinding()]
    param([hashtable]$ProgressState,[ValidateRange(5,600)][int]$TimeoutSeconds=120,[scriptblock]$SessionFactory,[scriptblock]$PolicyReader)
    if ($SessionFactory -or $PolicyReader) { return (Search-DWUpdatesLive @PSBoundParameters) }   # unit tests drive the live code directly
    Invoke-DWTapePoint -Kind 'windows-update' -Key 'search' -Argument $PSBoundParameters -Live { param($a) Search-DWUpdatesLive @a } -OnFault ${function:Get-DWUpdateFaultResult}
}
function Search-DWUpdatesLive {
    [CmdletBinding()]
    param([hashtable]$ProgressState,[ValidateRange(5,600)][int]$TimeoutSeconds=120,[scriptblock]$SessionFactory,[scriptblock]$PolicyReader)
    $notices=New-Object 'System.Collections.Generic.List[string]';$updates=New-Object 'System.Collections.Generic.List[object]'
    $checkedAt=[datetime]::UtcNow.ToString('o');$success=$false;$partial=$false;$cancelled=$false;$timedOut=$false
    $session=$null;$searcher=$null;$job=$null;$result=$null;$callback=$null;$scanStage='initialization'
    if ((Clear-DWParkedSearches ($null -ne $SessionFactory)) -ge 2) {
        $notices.Add('Earlier cancelled Windows Update searches have not finished closing. Restart DeviceWatch to search Windows Update again.')
        if ($null -ne $ProgressState) { $ProgressState['Completed']=$true;$ProgressState['Cancelled']=$false;$ProgressState['Percent']=84;$ProgressState['Phase']='Scan incomplete; review notices.';$ProgressState['Message']=$ProgressState['Phase'] }
        return [pscustomobject]@{Success=$false;Partial=$false;Cancelled=$false;TimedOut=$false;Updates=@();Notices=@($notices.ToArray());CheckedAt=$checkedAt}
    }
    try {
        if (Test-DWCancelled $ProgressState) { $cancelled=$true;throw 'DeviceWatchCancelled' }
        Set-DWProgress $ProgressState 'Preparing Windows Update metadata scan...' 35
        if ($null -ne $SessionFactory) {
            # Synthetic dependency injection for tests; the UI never passes a factory.
            $session=& $SessionFactory
        } else {
            Initialize-DWSearchCallback
            $callback=New-Object DeviceWatch.Native.SearchCompletedCallback
            $session=New-Object -ComObject Microsoft.Update.Session
        }
        $session.ClientApplicationID='DeviceWatch'
        $searcher=$session.CreateUpdateSearcher()
        $searcher.CanAutomaticallyUpgradeService=$false
        $searcher.Online=$true
        if (Test-DWCancelled $ProgressState) { $cancelled=$true;throw 'DeviceWatchCancelled' }
        Set-DWProgress $ProgressState 'Checking the configured Windows Update source...' 38
        $scanStage='starting search'
        $timer=[Diagnostics.Stopwatch]::StartNew()
        # Optional (browse-only) offers are included: the criterion does not filter on BrowseOnly. Offers the owner
        # hid in Windows are not searched (GPT's reviewed criterion); the result says so where it matters.
        $job=$searcher.BeginSearch("IsInstalled=0 and IsHidden=0 and Type='Driver'",$callback,$null)
        while (!$job.IsCompleted) {
            if (Test-DWCancelled $ProgressState) {
                $cancelled=$true;$job.RequestAbort()
                if ($null -ne $ProgressState -and $ProgressState.ContainsKey('DeadlineExceeded') -and $ProgressState.DeadlineExceeded) {
                    $cancelled=$false;$timedOut=$true
                    $notices.Add('The Windows Update scan exceeded its time budget. Availability remains unverified.')
                } else { $notices.Add('The Windows Update scan was cancelled. No conclusion was drawn about update availability.') }
                break
            }
            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                $timedOut=$true;$job.RequestAbort()
                $notices.Add('Windows Update did not finish within the time limit. Try again later; availability remains unverified.')
                break
            }
            $percent=[Math]::Min(82,38+[int](44*$timer.Elapsed.TotalSeconds/$TimeoutSeconds))
            Set-DWProgress $ProgressState 'Checking the configured Windows Update source...' $percent
            Start-Sleep -Milliseconds 200
        }
        $timer.Stop()
        if (!$cancelled -and !$timedOut -and $job.IsCompleted) {
            if (Test-DWCancelled $ProgressState) { $cancelled=$true;throw 'DeviceWatchCancelled' }
            $scanStage='reading search results'
            $result=$searcher.EndSearch($job)
            $resultCode=[int]$result.ResultCode;$success=($resultCode -eq 2);$partial=($resultCode -eq 3)
            if ($partial) { $notices.Add('Windows Update returned incomplete results. Listed offers can be reviewed, but missing offers are not a complete check.') }
            elseif (!$success) { $notices.Add('Windows Update could not complete the scan. Update availability remains unverified.') }
            for ($i=0;$i -lt $result.Updates.Count;$i++) {
                if (Test-DWCancelled $ProgressState) { $cancelled=$true;throw 'DeviceWatchCancelled' }
                $update=$result.Updates.Item($i)
                try {
                    $hardwareIds=New-Object 'System.Collections.Generic.List[string]'
                    $primaryId=[string](Get-DWValue $update 'DriverHardwareID' '')
                    if ($primaryId) { $hardwareIds.Add($primaryId) }
                    # PowerShell enumerates COM collections returned through a function.
                    # Normalize zero/one/many entries before reading individual metadata.
                    $entries=@(Get-DWValue $update 'WindowsDriverUpdateEntries')
                    foreach ($entry in $entries) {
                        $entryId=[string](Get-DWValue $entry 'DriverHardwareID' '')
                        if ($entryId) { $hardwareIds.Add($entryId) }
                    }
                    $identity=Get-DWValue $update 'Identity'
                    $updates.Add([pscustomobject]@{
                        Id=[string](Get-DWValue $identity 'UpdateID' '')
                        Title=[string](Get-DWValue $update 'Title' 'Windows driver offer')
                        DriverClass=[string](Get-DWValue $update 'DriverClass' '')
                        HardwareIds=@($hardwareIds.ToArray() | Sort-Object -Unique)
                        Provider=[string](Get-DWValue $update 'DriverProvider' '')
                        Manufacturer=[string](Get-DWValue $update 'DriverManufacturer' '')
                        Model=[string](Get-DWValue $update 'DriverModel' '')
                        DriverDate=(ConvertTo-DWDate (Get-DWValue $update 'DriverVerDate'))
                        BrowseOnly=[bool](Get-DWValue $update 'BrowseOnly' $false)
                        IsHidden=[bool](Get-DWValue $update 'IsHidden' $false)
                        ReleaseNotes=[string](Get-DWValue $update 'Description' '')
                    })
                } finally {
                    if ($null -ne $update -and [Runtime.InteropServices.Marshal]::IsComObject($update)) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($update) } catch {} }
                }
            }
            if (Test-DWCancelled $ProgressState) { $cancelled=$true;throw 'DeviceWatchCancelled' }
            if ($result.Warnings.Count -gt 0) { $notices.Add('Windows Update reported scan warnings. Some offers may be missing.');$partial=$true;$success=$false }
        }
    } catch {
        $success=$false;$partial=$false;$updates.Clear()
        if (!$cancelled -and (Test-DWCancelled $ProgressState)) { $cancelled=$true }
        if ($null -ne $ProgressState -and $ProgressState.ContainsKey('DeadlineExceeded') -and $ProgressState.DeadlineExceeded) { $cancelled=$false;$timedOut=$true }
        if ($timedOut) { if ($notices.Count -eq 0) { $notices.Add('The Windows Update scan exceeded its time budget. Availability remains unverified.') } }
        elseif ($cancelled) { if ($notices.Count -eq 0) { $notices.Add('The Windows Update scan was cancelled. Availability remains unverified.') } }
        else {
            $cause=$_.Exception
            while ($null -ne $cause.InnerException) { $cause=$cause.InnerException }
            $code=$cause.HResult.ToString('X8')
            $notices.Add('Windows Update could not be queried (0x'+$code+', '+$scanStage+'). Check the connection or managed update policy, then try again.')
        }
    } finally {
        # Windows Update finishes an aborted search asynchronously and then calls back into this
        # process. Releasing the job, searcher or session before that completes crashes the host
        # (0xC0000409, reproduced on Windows runners). Let the abort settle, end the search and
        # clean up before releasing; if it does not settle in time, keep the objects alive instead.
        $settled=$true
        if ($null -ne $job) {
            try {
                if (-not $job.IsCompleted) {
                    try { $job.RequestAbort() } catch {}
                    $settle=[Diagnostics.Stopwatch]::StartNew()
                    while (-not $job.IsCompleted -and $settle.Elapsed.TotalMilliseconds -lt 2000) { Start-Sleep -Milliseconds 50 }
                }
                if ($job.IsCompleted) {
                    if ($null -eq $result -and $null -ne $searcher) { try { $result=$searcher.EndSearch($job) } catch {} }
                    try { $job.CleanUp() } catch {}
                } else { $settled=$false }
            } catch { $settled=$false }
        }
        if ($settled) {
            foreach ($comObject in @($result,$job,$searcher,$session)) {
                if ($null -ne $comObject -and [Runtime.InteropServices.Marshal]::IsComObject($comObject)) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($comObject) } catch {} }
            }
        } else {
            # Process-wide parking list: survives this runspace so finalizers cannot release early.
            $parked=[AppDomain]::CurrentDomain.GetData('DeviceWatch.UnsettledSearches')
            if ($null -eq $parked) { $parked=New-Object 'System.Collections.ArrayList'; [AppDomain]::CurrentDomain.SetData('DeviceWatch.UnsettledSearches',$parked) }
            [void]$parked.Add(@($job,$searcher,$session,$callback,$result,($null -ne $SessionFactory)))
        }
        if ($null -ne $ProgressState) {
            $ProgressState['Completed']=$true;$ProgressState['Cancelled']=$cancelled;$ProgressState['Percent']=84
            $ProgressState['Phase']=if ($timedOut) { 'Windows Update time budget exceeded.' } elseif ($cancelled) { 'Scan cancelled.' } elseif ($success) { 'Windows Update scan complete.' } else { 'Scan incomplete; review notices.' }
            $ProgressState['Message']=$ProgressState['Phase']
        }
    }
    $policy=try { if ($null -ne $PolicyReader) { & $PolicyReader } else { Get-DWWindowsUpdateDriverPolicy } } catch { [pscustomobject]@{ Restricted=$true; Reason='the update configuration could not be read' } }
    return [pscustomobject]@{Success=$success;Partial=$partial;Cancelled=$cancelled;TimedOut=$timedOut;Updates=@($updates.ToArray());Notices=@($notices.ToArray());CheckedAt=$checkedAt;IncludesOptional=$true;IncludesHidden=$false;PolicyRestricted=[bool]$policy.Restricted;PolicyReason=[string]$policy.Reason;CompletedAt=[datetime]::UtcNow.ToString('o')}
}
function Merge-DeviceWatchUpdates {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][AllowEmptyCollection()][object[]]$Items,[Parameter(Mandatory=$true)]$ScanResult)
    $merged=New-Object 'System.Collections.Generic.List[object]';$matchedUpdateIds=New-Object 'System.Collections.Generic.HashSet[int]'
    $complete=[bool](Get-DWValue $ScanResult 'Success' $false);$partial=[bool](Get-DWValue $ScanResult 'Partial' $false)
    $offers=@()
    if ($complete -or $partial) { $offers=@(Get-DWValue $ScanResult 'Updates' @()) }
    # Classify once; StartsWith avoids the automatic $Matches variable entirely.
    $classifiedOffers = @(foreach ($offer in $offers) {
        $ids = @(Get-DWValue $offer 'HardwareIds' @())
        $isFirmware = ([string](Get-DWValue $offer 'DriverClass' '') -ieq 'Firmware')
        if (-not $isFirmware) {
            foreach ($id in $ids) {
                if (([string]$id).Trim().StartsWith('UEFI\',[StringComparison]::OrdinalIgnoreCase)) { $isFirmware=$true; break }
            }
        }
        [pscustomobject]@{ Offer=$offer; Ids=$ids; IsFirmware=$isFirmware; IsHidden=[bool](Get-DWValue $offer 'IsHidden' $false) }
    })
    # Round 12: whether "no offer" can count as evidence. Only a complete, uncancelled scan of Microsoft's own service
    # that included optional offers and is not restricted by policy; anything else is never proof. (A hidden offer,
    # if a scan reports one, still blocks the proof below.)
    $proofScan=($complete -and -not $partial -and -not [bool](Get-DWValue $ScanResult 'Cancelled' $false) -and -not [bool](Get-DWValue $ScanResult 'TimedOut' $false) -and [bool](Get-DWValue $ScanResult 'IncludesOptional' $false))
    $restricted=[bool](Get-DWValue $ScanResult 'PolicyRestricted' $true)
    $proofAt=[string](Get-DWValue $ScanResult 'CompletedAt' '')
    # Index exact identifiers by offer kind. OrdinalIgnoreCase matches the public
    # hardware comparison; HashSet prevents repeated IDs duplicating an offer.
    $offerIndexById=[System.Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)
    for ($i=0;$i -lt $classifiedOffers.Count;$i++) {
        $entry=$classifiedOffers[$i]
        $kind=if ($entry.IsFirmware) {'firmware'} else {'driver'}
        foreach ($id in $entry.Ids) {
            if ([string]::IsNullOrWhiteSpace([string]$id)) { continue }
            $key=$kind+'|'+([string]$id).Trim()
            if (-not $offerIndexById.ContainsKey($key)) { $offerIndexById[$key]=[System.Collections.Generic.HashSet[int]]::new() }
            [void]$offerIndexById[$key].Add($i)
        }
    }
    $checkedAt=Get-DWValue $ScanResult 'CheckedAt'
    foreach ($item in $Items) {
        $values=@{}
        foreach ($field in @('Id','Name','Kind','InstalledVersion','AvailableVersion','Status','StatusLabel','Provider','Description','MatchDetails','Cost','SourceName','SourceUrl','ActionLabel','ActionTarget','ReleaseNotes','Method','CheckedAt','WindowsUpdateTitle','PrivateHardwareIds','PrivateCompatibleIds','Category','PhysicalKey','PhysicalName','PnpClass','Enumerator','HasProblem','ConnectionState','VersionScope')) {
            $value=Get-DWValue $item $field;if ($null -ne $value) { $values[$field]=$value }
        }
        $copy=New-DWItem $values
        $matchedOffers=New-Object 'System.Collections.Generic.List[object]'
        $hardwareMatches=[System.Collections.Generic.HashSet[int]]::new()
        $allMatches=[System.Collections.Generic.HashSet[int]]::new()
        $kind=if ($copy.Kind -eq 'firmware') {'firmware'} else {'driver'}
        foreach ($id in @($copy.PrivateHardwareIds)) {
            if ([string]::IsNullOrWhiteSpace([string]$id)) { continue }
            $key=$kind+'|'+([string]$id).Trim()
            if ($offerIndexById.ContainsKey($key)) {
                $hardwareMatches.UnionWith($offerIndexById[$key])
                $allMatches.UnionWith($offerIndexById[$key])
            }
        }
        foreach ($id in @($copy.PrivateCompatibleIds)) {
            if ([string]::IsNullOrWhiteSpace([string]$id)) { continue }
            $key=$kind+'|'+([string]$id).Trim()
            if ($offerIndexById.ContainsKey($key)) { $allMatches.UnionWith($offerIndexById[$key]) }
        }
        $compatibleOnly=($allMatches.Count -gt $hardwareMatches.Count)
        $hiddenMatch=$false
        foreach ($offerIndex in @($allMatches | Sort-Object)) {
            [void]$matchedUpdateIds.Add($offerIndex)
            if ($classifiedOffers[$offerIndex].IsHidden) { $hiddenMatch=$true; continue }
            $matchedOffers.Add($classifiedOffers[$offerIndex].Offer)
        }
        $proof=if ($matchedOffers.Count -gt 0) {'Offer'} elseif ($hiddenMatch) {'HiddenOffer'} elseif (-not $proofScan) {'NotProof'} elseif ($restricted) {'Restricted'} else {'NoOffer'}
        $copy | Add-Member -NotePropertyName WindowsUpdateProof -NotePropertyValue $proof -Force
        $copy | Add-Member -NotePropertyName WindowsUpdateProofAt -NotePropertyValue $proofAt -Force
        if ($proof -eq 'Restricted') { $copy | Add-Member -NotePropertyName WindowsUpdatePolicy -NotePropertyValue ([string](Get-DWValue $ScanResult 'PolicyReason' '')) -Force }
        if ($matchedOffers.Count -gt 0) {
            $copy.Status='Available';$copy.StatusLabel='Windows offer available';$copy.AvailableVersion='Not supplied by Windows'
            $copy.WindowsUpdateTitle=(@($matchedOffers | ForEach-Object { [string](Get-DWValue $_ 'Title' '') }) -join [Environment]::NewLine)
            $copy.MatchDetails='Windows Update offered a package matching an exact hardware or compatible ID. The offer may be an alternative or older driver; review it in Windows Settings.'
            if ($copy.Kind -eq 'firmware') { $copy.MatchDetails='Windows Update offered a matching firmware package. Its package version is not the currently installed firmware revision. Review manufacturer guidance before installing.' }
            $copy.SourceName='Windows Update';$copy.ActionLabel='Open Windows Update';$copy.ActionTarget='ms-settings:windowsupdate-optionalupdates'
            $copy.ReleaseNotes=(@($matchedOffers | ForEach-Object { [string](Get-DWValue $_ 'ReleaseNotes' '') } | Where-Object { $_ }) -join [Environment]::NewLine)
            $copy.Method='Windows Update hardware ID match';$copy.CheckedAt=$checkedAt
            if ($compatibleOnly) {
                $copy.MatchDetails+=' At least one offer matches only a compatible ID; this is not unique device identification.'
                $copy.Method='Windows Update hardware / compatible ID association'
                if ($hardwareMatches.Count -eq 0) { $copy.Status='Review';$copy.StatusLabel='Possible offer - compatible ID only' }
            }
            if (@($matchedOffers | Where-Object { -not [bool](Get-DWValue $_ 'BrowseOnly' $false) }).Count -gt 0) { $copy.ActionTarget='ms-settings:windowsupdate' }
            $dates=@($matchedOffers | ForEach-Object { ConvertTo-DWDate (Get-DWValue $_ 'DriverDate') } | Where-Object { $_ } | Sort-Object -Unique)
            if ($dates.Count -gt 0) { $copy.ReleaseNotes=($copy.ReleaseNotes+[Environment]::NewLine+'Windows offer driver date(s): '+($dates -join ', ')).Trim() }
        } elseif ($hiddenMatch) {
            $copy.MatchDetails=(([string]$copy.MatchDetails)+' Windows Update has a driver offer for this device that was hidden on this PC; it is not shown as an offer.').Trim();$copy.CheckedAt=$checkedAt
        } elseif ($complete -and $copy.Kind -eq 'driver') {
            $copy.Status='NoOffer';$copy.StatusLabel='No Windows offer';$copy.AvailableVersion='Not verified';$copy.WindowsUpdateTitle=''
            $copy.MatchDetails='No matching offer was returned by the configured Windows Update source. The manufacturer may have other releases.';$copy.CheckedAt=$checkedAt
        } elseif ($complete -and $copy.Kind -eq 'firmware') {
            $copy.Status='Review';$copy.StatusLabel='Vendor check needed'
            $copy.MatchDetails='No matching Windows Update offer was returned. Firmware availability still requires a model-specific manufacturer check.';$copy.CheckedAt=$checkedAt
        }
        # G35: a claim carries its provenance. This one is a Windows Update offer matched by hardware ID.
        if ($copy.Status -eq 'Available') { $copy | Add-Member -NotePropertyName EvidenceKind -NotePropertyValue 'WindowsUpdate' -Force; $copy | Add-Member -NotePropertyName EvidenceProvider -NotePropertyValue 'windows-update' -Force }
        $merged.Add($copy)
    }
    for ($offerIndex=0;$offerIndex -lt $offers.Count;$offerIndex++) {
        if ($matchedUpdateIds.Contains($offerIndex) -or $classifiedOffers[$offerIndex].IsHidden) { continue }
        $entry=$classifiedOffers[$offerIndex];$offer=$entry.Offer;$ids=$entry.Ids;$kind='driver'
        if ($entry.IsFirmware) { $kind='firmware' }
        $provider=[string](Get-DWValue $offer 'Provider' '')
        if ([string]::IsNullOrWhiteSpace($provider)) { $provider=[string](Get-DWValue $offer 'Manufacturer' 'Windows Update') }
        if ([string]::IsNullOrWhiteSpace($provider)) { $provider='Windows Update' }
        $name=[string](Get-DWValue $offer 'Model' '')
        if ([string]::IsNullOrWhiteSpace($name)) { $name=[string](Get-DWValue $offer 'Title' 'Windows driver offer') }
        $merged.Add((New-DWItem @{
            Id=(Get-DWPublicId ('offer-'+$kind) ([string](Get-DWValue $offer 'Id' $name)) $provider)
            Name=$name;Kind=$kind;Provider=$provider;InstalledVersion='Unknown';AvailableVersion='Not supplied by Windows'
            Category=$(if ($kind -eq 'firmware') { 'Device firmware' } else { Get-DWCategory ([string](Get-DWValue $offer 'DriverClass' '')) 'driver' })
            Status='Available';StatusLabel='Windows offer available';Description='An applicable Windows Update offer could not be linked to a displayed local inventory row.'
            MatchDetails='Windows Update applicability only; no local version comparison was made. Review the offer in Windows Settings.'
            SourceName='Windows Update';ActionLabel='Open Windows Update';ActionTarget=$(if ([bool](Get-DWValue $offer 'BrowseOnly' $false)) {'ms-settings:windowsupdate-optionalupdates'} else {'ms-settings:windowsupdate'})
            ReleaseNotes=(([string](Get-DWValue $offer 'ReleaseNotes' ''))+$(if (Get-DWValue $offer 'DriverDate') { [Environment]::NewLine+'Windows offer driver date: '+(ConvertTo-DWDate (Get-DWValue $offer 'DriverDate')) } else {''})).Trim();Method='Windows Update offer; local row unmatched';CheckedAt=$checkedAt
            WindowsUpdateTitle=[string](Get-DWValue $offer 'Title' '');PrivateHardwareIds=$ids
        }))
        $merged[$merged.Count-1] | Add-Member -NotePropertyName EvidenceKind -NotePropertyValue 'WindowsUpdate' -Force
        $merged[$merged.Count-1] | Add-Member -NotePropertyName EvidenceProvider -NotePropertyValue 'windows-update' -Force
    }
    return @($merged.ToArray())
}
# ---------------------------------------------------------------------------------------------
# Device naming. Windows often shows inbox-driver devices by class ("USB Input Device",
# "Generic PnP Monitor"). The device's own reported product string (bus-reported description)
# and a monitor's EDID name are trustworthy, local and specific. Parts of one physical device
# (same container ID) that only use Windows' own drivers are shown as one row.
# ---------------------------------------------------------------------------------------------
$script:DWGenericName='^(USB (Input|Composite|Audio|Mass Storage|Serial|Video|Printing Support) Device.*|USB Audio Class.*|HID[- ]compliant .+|HID Keyboard Device|Generic (PnP |Non-PnP )?Monitor|Generic USB (Hub|Audio)|USB Root Hub.*|Generic Bluetooth .+|Bluetooth (LE )?(Device|Peripheral).*|Unknown USB Device.*|Standard (PS/2 )?Keyboard|Microsoft Bluetooth .+|Device Firmware|USB Serial Device.*|Audio Endpoint|Digital Audio Interface.*)$'
# A stage that fails must not fail the scan, but it must not vanish either: the error's type and line are kept
# (never its message, which can contain device names) so an export or a test can show which stage broke.
function Add-DWStageError {
    param([hashtable]$ProgressState, [string]$Stage, $ErrorRecord)
    Write-DWActivity -Area 'scan' -Level 'Error' -Message ('Scan stage "' + $Stage + '" failed; the scan continued without it.') -ErrorRecord $ErrorRecord
    if ($null -eq $ProgressState) { return }
    if (-not $ProgressState.ContainsKey('StageErrors')) { $ProgressState.StageErrors = New-Object 'System.Collections.Generic.List[object]' }
    $line = 0; try { $line = [int]$ErrorRecord.InvocationInfo.ScriptLineNumber } catch {}
    $ProgressState.StageErrors.Add([pscustomobject]@{ Stage = $Stage; Type = [string]$ErrorRecord.Exception.GetType().Name; Line = $line; Message = [string]$ErrorRecord.Exception.Message })
}
function Get-DWDeviceProperties {
    param([string[]]$InstanceIds,[hashtable]$ProgressState)
    $out=@{}
    if ($InstanceIds.Count -eq 0 -or -not (Get-Command Get-PnpDeviceProperty -ErrorAction SilentlyContinue)) { return $out }
    for ($i=0; $i -lt $InstanceIds.Count; $i+=40) {
        if ((Test-DWCancelled $ProgressState) -or (Get-DWRemainingSeconds $ProgressState 30) -lt 3) { break }
        $chunk=@($InstanceIds[$i..([Math]::Min($i+39,$InstanceIds.Count-1))])
        try {
            foreach ($p in @(Get-PnpDeviceProperty -InstanceId $chunk -KeyName 'DEVPKEY_Device_BusReportedDeviceDesc','DEVPKEY_Device_ContainerId' -ErrorAction SilentlyContinue)) {
                $id=([string]$p.InstanceId).ToUpperInvariant(); if (-not $out.ContainsKey($id)) { $out[$id]=@{} }
                # A property the device does not have comes back without a Data member; under StrictMode reading it
                # threw and discarded the whole batch of 40 devices (found on a real PC: no names, no grouping).
                $dp=$p.PSObject.Properties['Data']; if ($dp -and $null -ne $dp.Value -and [string]$dp.Value) { $out[$id][[string]$p.KeyName]=([string]$dp.Value).Trim() }
            }
        } catch { Add-DWStageError $ProgressState 'device-properties' $_ }
    }
    return $out
}
function Get-DWMonitorNames {
    param([hashtable]$ProgressState)
    $out=@{}
    try {
        foreach ($m in @(Get-CimInstance -Namespace 'root/wmi' -ClassName WmiMonitorID -OperationTimeoutSec (Get-DWRemainingSeconds $ProgressState 10) -ErrorAction Stop)) {
            $decode={ param($codes) (-join @(@($codes) | Where-Object { [int]$_ -gt 31 } | ForEach-Object { [char][int]$_ })).Trim() }
            $name=& $decode $m.UserFriendlyName; $maker=& $decode $m.ManufacturerName
            $inst=([string]$m.InstanceName -replace '_\d+$','').ToUpperInvariant()
            if ($inst -and $name) { $out[$inst]=[pscustomobject]@{ Name=$name; Maker=$maker } }
        }
    } catch {}
    return $out
}
function Set-DWNameProvenance {
    # CLAUDE (G28): record where each remaining device name came from. Only a name equal to the driver's own
    # device description (DEVPKEY_Device_DeviceDesc, written by the maker's INF) with no differing friendly name
    # set counts as maker-provided ('InfDescription'). A friendly name may be user-chosen and stays local.
    param($Items,[hashtable]$ProgressState)
    if (-not (Get-Command Get-PnpDeviceProperty -ErrorAction SilentlyContinue)) { return }
    $cand=@($Items | Where-Object { $_.PSObject.Properties['TmpInstanceId'] -and -not $_.PSObject.Properties['NameSource'] -and [string]$_.TmpInstanceId -match '^(PCI|USB|HID|HDAUDIO|DISPLAY|SCSI|ACPI|INTELAUDIO)\\' })
    $props=@{}
    for ($i=0; $i -lt $cand.Count; $i+=40) {
        if ((Test-DWCancelled $ProgressState) -or (Get-DWRemainingSeconds $ProgressState 30) -lt 3) { break }
        $chunk=@($cand[$i..([Math]::Min($i+39,$cand.Count-1))] | ForEach-Object { [string]$_.TmpInstanceId })
        try { foreach ($p in @(Get-PnpDeviceProperty -InstanceId $chunk -KeyName 'DEVPKEY_Device_DeviceDesc','DEVPKEY_Device_FriendlyName' -ErrorAction SilentlyContinue)) {
            $id=([string]$p.InstanceId).ToUpperInvariant(); if (-not $props.ContainsKey($id)) { $props[$id]=@{} }
            $dp=$p.PSObject.Properties['Data']; if ($dp -and $null -ne $dp.Value -and [string]$dp.Value) { $props[$id][[string]$p.KeyName]=([string]$dp.Value).Trim() } } } catch { Add-DWStageError $ProgressState 'provenance-properties' $_ }
    }
    foreach ($item in $cand) {
        $id=([string]$item.TmpInstanceId).ToUpperInvariant(); if (-not $props.ContainsKey($id)) { continue }
        $desc=[string]$props[$id]['DEVPKEY_Device_DeviceDesc']; $friendly=[string]$props[$id]['DEVPKEY_Device_FriendlyName']
        $src=if ($desc -and [string]$item.Name -ceq $desc -and (-not $friendly -or $friendly -ceq $desc)) { 'InfDescription' } elseif ($friendly -and [string]$item.Name -ceq $friendly) { 'FriendlyName' } else { 'Unknown' }
        $item | Add-Member -NotePropertyName NameSource -NotePropertyValue $src -Force
    }
}
function Update-DWDeviceNames {
    param($Items,[hashtable]$ProgressState,[byte[]]$IdentityKey,[switch]$PreserveComponents)
    $cand=@($Items | Where-Object { $_.PSObject.Properties['TmpInstanceId'] -and [string]$_.TmpInstanceId -match '^(USB|HID|BTHENUM|BTHLE|BTHLEDEVICE|BTHHFENUM|DISPLAY|SWD)\\' })
    if ($cand.Count -eq 0) { return }
    $props=Get-DWDeviceProperties @($cand | ForEach-Object { [string]$_.TmpInstanceId }) $ProgressState
    $monitors=if (@($cand | Where-Object { [string]$_.TmpInstanceId -match '^DISPLAY\\' }).Count) { Get-DWMonitorNames $ProgressState } else { @{} }
    foreach ($item in $cand) {
        $id=([string]$item.TmpInstanceId).ToUpperInvariant(); $p=if ($props.ContainsKey($id)) { $props[$id] } else { @{} }
        $item | Add-Member -NotePropertyName TmpContainer -NotePropertyValue ([string]$p['DEVPKEY_Device_ContainerId']) -Force
        $container=([string]$item.TmpContainer).Trim('{}').ToLowerInvariant()
        if ($IdentityKey -and $container -match '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' -and $container -notin @('00000000-0000-0000-0000-000000000000','00000000-0000-0000-ffff-ffffffffffff')) { $item.PhysicalKey=Get-DWPublicId 'container' '' '' $container $IdentityKey }
        if ([string]$item.Name -notmatch $script:DWGenericName) { continue }
        $better=''
        if ($monitors.ContainsKey($id)) { $mon=$monitors[$id]; $better=$mon.Name }
        elseif ($p.ContainsKey('DEVPKEY_Device_BusReportedDeviceDesc')) { $better=$p['DEVPKEY_Device_BusReportedDeviceDesc'] }
        if ($better -and $better -notmatch $script:DWGenericName -and $better -ne [string]$item.Name -and $better.Length -le 120) {
            $item.Description=('Windows lists this as "'+$item.Name+'"; the device reports its own name. '+$item.Description).Trim()
            $item.Name=$better; if ($PreserveComponents) { $item.PhysicalName=$better }
            # CLAUDE (G28): this name comes from the device itself (USB descriptor or monitor EDID), not from the user.
            $item | Add-Member -NotePropertyName NameSource -NotePropertyValue $(if ($monitors.ContainsKey($id)) { 'MonitorEdid' } else { 'DeviceReported' }) -Force
        }
    }
    if ($PreserveComponents) {
        foreach ($item in $cand) { if ($item.PSObject.Properties['TmpContainer']) { $item.PSObject.Properties.Remove('TmpContainer') } }
        return
    }
    # One row per physical device for parts that only use Windows' own drivers.
    $nullContainer='{00000000-0000-0000-ffff-ffffffffffff}'
    $byContainer=@{}
    foreach ($item in $cand) {
        $c=([string]$item.TmpContainer).ToLowerInvariant()
        if (-not $c -or $c -eq $nullContainer) { continue }
        if (-not $byContainer.ContainsKey($c)) { $byContainer[$c]=New-Object System.Collections.ArrayList }
        [void]$byContainer[$c].Add($item)
    }
    foreach ($key in @($byContainer.Keys)) {
        $group=$byContainer[$key]
        if ($group.Count -lt 2) { continue }
        # Lead row: a specifically named part, preferring the USB device itself over its interfaces.
        $leadIndex=-1
        for ($i=0; $i -lt $group.Count; $i++) {
            if ([string]$group[$i].Name -match $script:DWGenericName) { continue }
            if ($leadIndex -lt 0 -or ([string]$group[$i].TmpInstanceId -match '^USB\\' -and [string]$group[$leadIndex].TmpInstanceId -notmatch '^USB\\')) { $leadIndex=$i }
        }
        if ($leadIndex -lt 0) { $leadIndex=0 }
        $lead=$group[$leadIndex]
        $parts=New-Object System.Collections.ArrayList
        for ($i=0; $i -lt $group.Count; $i++) {
            if ($i -eq $leadIndex) { continue }
            $part=$group[$i]
            if ([string]$part.Provider -match '^(Microsoft|Microsoft Corporation|Microsoft Windows)$' -and [string]$part.Kind -eq 'driver') {
                $lead.PrivateHardwareIds=@(@($lead.PrivateHardwareIds)+@($part.PrivateHardwareIds) | Sort-Object -Unique)
                $lead.PrivateCompatibleIds=@(@($lead.PrivateCompatibleIds)+@($part.PrivateCompatibleIds) | Sort-Object -Unique)
                [void]$parts.Add([string]$part.Name); [void]$Items.Remove($part)
            } elseif ([string]$part.Name -match $script:DWGenericName) { $part.Name=[string]$lead.Name+': '+[string]$part.Name }
        }
        if ($parts.Count) { $lead.Description=([string]$lead.Description+' Includes '+$parts.Count+' more Windows entr'+$(if ($parts.Count -eq 1) {'y'} else {'ies'})+' for the same physical device: '+((@($parts) | Select-Object -Unique) -join ', ')+'.').Trim() }
    }
    foreach ($item in $cand) { if ($item.PSObject.Properties['TmpContainer']) { $item.PSObject.Properties.Remove('TmpContainer') } }
}
# Windows lists one Processor entry per logical processor; identical ones are shown once with a count.
function Merge-DWIdenticalRows {
    param([object[]]$Rows)
    $byKey=[ordered]@{}
    foreach ($r in $Rows) {
        $k=@([string]$r.Kind,[string]$r.Name,[string]$r.Provider,[string]$r.InstalledVersion,[string]$r.Category,(@($r.PrivateHardwareIds | Sort-Object) -join ';')) -join '|'
        if ($byKey.Contains($k)) { $byKey[$k].Add($r) } else { $l=New-Object 'System.Collections.Generic.List[object]'; $l.Add($r); $byKey[$k]=$l }
    }
    foreach ($list in $byKey.Values) {
        $first=$list[0]
        # Only logical processors are folded: they are threads of one CPU package. Identical
        # peripherals stay separate rows - each is a physical device that can be ignored on its own.
        if ($list.Count -gt 1 -and [string]$first.Kind -eq 'driver' -and [string]$first.Category -eq 'Processor') {
            $first.Name=[string]$first.Name+' ('+$list.Count+' logical processors)'
            $first.Description=([string]$first.Description+' Windows lists one entry per logical processor ('+$list.Count+'); they are shown once.').Trim()
            $first
        } else { foreach ($r in $list) { $r } }
    }
}
# ---------------------------------------------------------------------------------------------
# Prototype: run the Windows Update search in a separate powershell.exe process, so a COM
# failure (or a hung search) can only end that process. Results come back on stdout as JSON.
# ---------------------------------------------------------------------------------------------
function Invoke-DeviceWatchUpdateSearchIsolated {
    # The same recorded input as the in-process search: in replay no child process is started.
    [CmdletBinding()]
    param([hashtable]$ProgressState,[ValidateRange(5,600)][int]$TimeoutSeconds=120)
    Invoke-DWTapePoint -Kind 'windows-update' -Key 'search' -Argument $PSBoundParameters -Live { param($a) Invoke-DWUpdateSearchIsolatedLive @a } -OnFault ${function:Get-DWUpdateFaultResult}
}
function Invoke-DWUpdateSearchIsolatedLive {
    [CmdletBinding()]
    param([hashtable]$ProgressState,[ValidateRange(5,600)][int]$TimeoutSeconds=120)
    $notices=New-Object 'System.Collections.Generic.List[string]';$checkedAt=[datetime]::UtcNow.ToString('o')
    $fail={ param($msg,$cancelled,$timedOut) if ($msg) { $notices.Add($msg) }; [pscustomobject]@{Success=$false;Partial=$false;Cancelled=[bool]$cancelled;TimedOut=[bool]$timedOut;Updates=@();Notices=@($notices.ToArray());CheckedAt=$checkedAt;Isolated=$true} }
    if (Test-DWCancelled $ProgressState) { return (& $fail 'The Windows Update scan was cancelled. Availability remains unverified.' $true $false) }
    $module=(Join-Path $PSScriptRoot 'DeviceWatch.Inventory.psm1').Replace("'","''")
    $child="`$ErrorActionPreference='Stop'; Import-Module '$module'; `$r=Search-DeviceWatchUpdates -TimeoutSeconds $TimeoutSeconds; `$j=`$r | ConvertTo-Json -Depth 6 -Compress; [Console]::Out.WriteLine('DWRESULT:'+[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(`$j)))"
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=Join-Path $PSHOME 'powershell.exe'
    $psi.Arguments='-NoProfile -NonInteractive -MTA -ExecutionPolicy Bypass -EncodedCommand '+[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($child))
    $psi.UseShellExecute=$false;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true;$psi.CreateNoWindow=$true
    Set-DWProgress $ProgressState 'Checking the configured Windows update source (separate process)...' 38
    $proc=[Diagnostics.Process]::Start($psi)
    if ($null -ne $ProgressState) { $ProgressState['IsolatedPid']=$proc.Id }
    $outTask=$proc.StandardOutput.ReadToEndAsync(); $errTask=$proc.StandardError.ReadToEndAsync()
    $sw=[Diagnostics.Stopwatch]::StartNew(); $stopReason=''
    try {
        while (-not $proc.WaitForExit(200)) {
            if (Test-DWCancelled $ProgressState) { $stopReason=$(if ($null -ne $ProgressState -and $ProgressState.ContainsKey('DeadlineExceeded') -and $ProgressState.DeadlineExceeded) {'deadline'} else {'cancel'}); break }
            if ($sw.Elapsed.TotalSeconds -gt ($TimeoutSeconds+30)) { $stopReason='timeout'; break }
            Set-DWProgress $ProgressState 'Checking the configured Windows update source (separate process)...' ([Math]::Min(68,38+[int]($sw.Elapsed.TotalSeconds/[Math]::Max(1,$TimeoutSeconds)*30)))
        }
        if ($stopReason) { try { $proc.Kill() } catch {}; [void]$proc.WaitForExit(5000) }
        $text=''; try { if ($outTask.Wait(5000)) { $text=$outTask.Result } } catch {}
    } finally { if ($null -ne $ProgressState) { $ProgressState.Remove('IsolatedPid') } }
    if ($stopReason -eq 'cancel') { return (& $fail 'The Windows Update scan was cancelled. Availability remains unverified.' $true $false) }
    if ($stopReason) { return (& $fail 'The Windows Update scan exceeded its time budget. Availability remains unverified.' $false $true) }
    $line=@($text -split "`r?`n" | Where-Object { $_.StartsWith('DWRESULT:') } | Select-Object -Last 1)
    if ($line.Count -eq 0) { return (& $fail ('The Windows Update check process stopped unexpectedly (exit 0x'+([int]$proc.ExitCode).ToString('X8')+'). DeviceWatch itself was not affected; availability remains unverified.') $false $false) }
    try { $r=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line[0].Substring(9))) | ConvertFrom-Json }
    catch { return (& $fail 'The Windows Update check process returned an unreadable result. Availability remains unverified.' $false $false) }
    $updates=@(foreach ($u in @($r.Updates)) { if ($null -ne $u) { $u | Add-Member -NotePropertyName HardwareIds -NotePropertyValue @($u.HardwareIds) -Force; $u } })
    # Round 12: the Option B evidence fields travel with the result; a missing field reads as "not proof".
    $rv={param($n,$d) $p=$r.PSObject.Properties[$n]; if ($p -and $null -ne $p.Value) {$p.Value} else {$d}}
    return [pscustomobject]@{Success=[bool]$r.Success;Partial=[bool]$r.Partial;Cancelled=[bool]$r.Cancelled;TimedOut=[bool]$r.TimedOut;Updates=$updates;Notices=@(@($r.Notices) | Where-Object { $_ });CheckedAt=[string]$r.CheckedAt;Isolated=$true
        IncludesOptional=[bool](& $rv 'IncludesOptional' $false);IncludesHidden=[bool](& $rv 'IncludesHidden' $false);PolicyRestricted=[bool](& $rv 'PolicyRestricted' $true);PolicyReason=[string](& $rv 'PolicyReason' '');CompletedAt=[string](& $rv 'CompletedAt' '')}
}
Export-ModuleMember -Function Get-DeviceWatchInventory,Search-DeviceWatchUpdates,Merge-DeviceWatchUpdates,Test-DeviceWatchHardwareMatch,Invoke-DeviceWatchUpdateSearchIsolated
