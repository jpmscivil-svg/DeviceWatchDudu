# Sources and matching

DeviceWatch distinguishes installed information, applicable update offers and manufacturer lookup links. Each provides different evidence.

## Installed information

Windows management queries select specific properties; they do not export whole objects.

- [Win32_PnPSignedDriver](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/whqlprov/win32-pnpsigneddriver): descriptions, driver providers, installed versions/dates and matching hardware identifiers.
- [Win32_BIOS](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-bios): installed SMBIOS BIOS version and release date.
- [Win32_DiskDrive](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-diskdrive): disk model and reported firmware revision. Some controllers do not expose useful values.

Installed metadata does not establish the newest compatible release. Generic BIOS platform vendors do not establish a PC or motherboard support site. When the computer model is a known placeholder, the baseboard manufacturer and product are used for support routing only; this does not prove update compatibility. BIOS/UEFI summary and firmware resource rows remain separate when Windows does not expose a trustworthy association. Disk firmware rows do not infer applicability from model names. Unknown manufacturers remain unresolved.

## Windows Update

Windows Update Agent searches `IsInstalled=0 and IsHidden=0 and Type='Driver'` against the configured default update service. DeviceWatch does not register another service or change update policy. Windows determines applicability.

Local association uses exact case-insensitive hardware identifiers, with compatible-ID-only matches explicitly marked as non-unique associations. Similar names, partial identifiers and a shared manufacturer are insufficient. Unmatched offers remain separate, rather than being assigned to a guessed device.

The original offer title is retained. Driver metadata supplies matching information and a version date, but not a guaranteed separate version number. Missing versions must remain unavailable rather than inferred from unrelated numbers.

A successful empty result means no offer was returned by that source. It does not prove the manufacturer has no newer release. Failed, partial and cancelled checks remain distinct from successful empty checks.

References: [search API](https://learn.microsoft.com/en-us/windows/win32/api/wuapi/nf-wuapi-iupdatesearcher-search), [driver update properties](https://learn.microsoft.com/en-us/windows/win32/wua_sdk/iwindowsdriverupdateentry-properties), [source selection](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/aa387280(v=vs.85)), [asynchronous operations](https://learn.microsoft.com/en-us/windows/win32/wua_sdk/guidelines-for-asynchronous-wua-operations).

## Utility releases

Registry discovery is limited to recognised hardware utilities. Portable selection reads supported executable identity/version metadata without execution.

Public sources include [Fan Control's official releases](https://github.com/Rem0o/FanControl.Releases) and [Libre Hardware Monitor's official releases](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor).

Only reliably comparable numeric versions should produce a newer/equal/older conclusion. Unrecognised suffixes or editions remain unverified. A release tag does not establish the identity of an arbitrary executable with a similar name.

## Firmware and actions

Firmware uses vendor-specific versioning, hardware revisions and update methods. DeviceWatch currently reports installed BIOS/UEFI and disk versions, Windows Update offers where available, and recognised official support pages. It does not provide universal manufacturer firmware comparison.

A support page is a lookup, not evidence of an available compatible update or paid-upgrade entitlement. OEM-customised hardware and exact device revisions may need manual checking.

Action targets are restricted to permitted HTTPS hosts and exact supported Windows Update settings URIs. Arbitrary websites, credentials in URLs, custom protocols and local executables are rejected. The application does not launch driver or firmware installers.
