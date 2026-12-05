# DeviceWatch

A local Windows desktop checker for hardware drivers, firmware and selected hardware utilities. Runs with Windows PowerShell 5.1 and WPF; no installer, third-party modules or account is required.

## Run

Version 0.9: run `DeviceWatch.exe` from the portable release folder. See [docs/RELEASE-0.9.md](docs/RELEASE-0.9.md) for known limitations, including the unsigned-executable warning. From source, double-click `Start-DeviceWatch.cmd` on Windows 10 or Windows 11, then start a scan. An elevated launch is not required. Organisation policy may restrict PowerShell or update services.

## Coverage

| Area | What DeviceWatch checks |
| --- | --- |
| Drivers | Installed versions, applicable offers from the PC's configured Windows update service, the newest driver for each device's exact hardware ID in the Microsoft Update Catalog (reported as a *possible* update unless Windows offers it), and NVIDIA's own driver service for NVIDIA GPUs. Devices are shown by the name they report themselves, with one row per physical device. |
| Firmware | Installed BIOS/UEFI and disk firmware versions where Windows exposes them; matching UEFI resource offers from Windows Update; ASUS motherboard BIOS releases (release channel, exact board) and Samsung SSD firmware compared online; unnamed UEFI firmware identified from the Microsoft Update Catalog or LVFS when they list its exact GUID. Verified downloads (signature or published checksum) on request; nothing is flashed or installed. |
| Utilities | Recognised hardware utilities, including Fan Control and Libre Hardware Monitor, with supported official release checks. |
| Portable utilities | **Add portable utility** reads a supported executable's version metadata without running it. Its path remains session-only. |

DeviceWatch does not universally compare the latest firmware across manufacturer websites. A support link means further checking is needed; it does not establish a newer or compatible download. An empty Windows Update result means no update was offered by that source, not that every device has the manufacturer's latest release.

DeviceWatch reports results and opens supported official pages or Windows Update settings. It does not install drivers, flash firmware, buy upgrades or run selected portable executables. Check the named source's compatibility and installation instructions.

## Version 0.10 (development)

The app is now called **Watch Dudu** (`WatchDudu.exe`); the repository keeps its name.

- **What's running:** running programs, what starts with Windows, third-party services and drivers, each with its maker; flags unsigned files, programs in temporary folders and startup items or services that point to missing files. Read-only; not an antivirus.
- **This is...:** tell Watch Dudu what a device is; it confirms the label from what the device reports and remembers it.

- **Theme:** System (follows Windows), Light or Dark, top right.
- **Filters:** All, Updates available, Unable to verify or Up to date, plus "Hide up to date" (remembered).
- **Software tab:** the programs Windows lists as installed, which are running now, and the updates Windows Package Manager (winget) knows about. DeviceWatch only asks winget for its list; it never installs anything or accepts winget's terms for you. Virtual drivers that programs installed are listed here too.
- **Diagnostics tab:** a local activity log (last 10 sessions) with "Copy diagnostics". Personal names, paths, serials and hardware IDs are removed, and nothing is sent anywhere.
- **Add device:** for devices Windows cannot see (RME network units). You enter the installed firmware version; DeviceWatch checks RME's downloads page.
- Windows' own software parts are filed with the internal components; NVIDIA HDMI audio shows as included with the graphics driver; old Bluetooth pairings are grouped under "Old or disconnected devices", with a link to Windows Bluetooth settings to remove them.

## Results and preferences

Windows update offers retain the original title; a separate version number may be unavailable. Unknown versions, unavailable sources and cancelled checks remain distinct from a successful check with no offer.

Ignoring an item hides it from the main list and counts. It does not uninstall anything, disable Windows updates or prevent aggregate update checks. Scans and utility checks can still cover ignored items.

Ignore preferences are stored outside the repository at `%LOCALAPPDATA%\DeviceWatch\preferences.json`. Scans stay in memory; portable paths must be selected again after restarting. See [PRIVACY.md](PRIVACY.md) and [docs/SOURCES.md](docs/SOURCES.md).

## Development

Run `Invoke-Tests.cmd` for dependency-free tests with synthetic data. A WPF smoke check is available with:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Start-DeviceWatch.ps1 -SmokeTest
```

Tests must not run live inventories, access update services or save real machine data.

## Publishing

Publish reviewed source only. Exclude real scan results, screenshots, preferences, logs, credentials, local paths, editor state and build output. Use synthetic examples in documentation and issues. Review staged files and Git history before the first public push; `.gitignore` does not remove earlier commits. Run `tools/Test-PublicSource.ps1` on staged files, and use `-CheckCommit` to verify generic project commit metadata.

No repository URL or account is embedded in this source. Licensed under [MIT](LICENSE).

Physical device ignore identifiers are locally keyed, so previous hardware ignores may need to be selected again. BIOS and storage revision rows are not automatically linked to a Windows Update offer without a reliable association. Scan cancellation and the overall time budget are cooperative: a Windows system call may take longer to return.
