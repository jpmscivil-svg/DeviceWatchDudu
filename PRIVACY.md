# Privacy

DeviceWatch has no backend, account system, telemetry, analytics, inventory export or automatic diagnostic upload. Scans remain in application memory.

## Local data

The application reads selected hardware descriptions, manufacturer names, driver versions/dates, installed BIOS/UEFI and disk firmware versions, and supported utility version metadata. Hardware identifiers needed to match Windows driver offers are transient, in-memory data.

DeviceWatch does not deliberately collect serial numbers, service tags, system UUIDs, usernames, account details, machine names or licence keys. It does not export complete Windows management objects. Device descriptions can contain unusual or customised text, so review any screenshot or manually copied result before sharing it.

Selecting a portable utility reads its version metadata without running or uploading it. Its path is retained only for the session.

The ignore list is saved in `%LOCALAPPDATA%\DeviceWatch\preferences.json`, outside the source folder, as pseudonymous hashes. Physical-device rows use HMAC-SHA256 of a transient Windows device instance identifier with a random local key in `identity.key` beside the preferences; utility and BIOS summary rows use public product identity. Raw instance identifiers, scan inventories and executable paths are not written. The key is local, protected by the user directory's normal Windows permissions; hashes are not anonymous if the key is disclosed. Old hardware ignore hashes may no longer match after this change; reselect ignored devices if necessary. Deleting the preferences file resets preferences; deleting the identity key also invalidates existing physical-device ignore hashes. Ignoring affects the display, not Windows Update policy or the scope of aggregate checks.

## Network

A scan asks the configured Windows update service for applicable offers through Windows Update Agent. Windows performs its own matching and communication according to system settings and policy; this is not a promise that Windows sends no device information.

When online checks are enabled, DeviceWatch also looks up third-party drivers in the public Microsoft Update Catalog website. Each lookup sends only a device's vendor/device identifier (for example `PCI\VEN_8086&DEV_7A70`, a model identifier, not a serial number) and reads the catalog's public pages; Windows Update already shares device identifiers with Microsoft for driver matching. A newer version is reported only when the catalog's own supported-hardware list contains the device's exact hardware ID. Clear **Check online** to skip these lookups.

Other online checks send only public model or component identifiers, never an inventory:

- NVIDIA GPUs: the GPU product name (for example "Quadro P2200") to NVIDIA's public driver service.
- ASUS motherboards: the board model name to ASUS's public BIOS list and the board's support page.
- Samsung SSDs: no identifier is sent; Samsung's public firmware page is read and compared locally.
- Unnamed UEFI firmware: the firmware resource GUID to the Microsoft Update Catalog and, if not listed there, to the public LVFS firmware database (fwupd.org).

Public responses are kept in memory for up to 30 minutes so repeated checks do not repeat requests; "Refresh online data" and a per-device "Check online" fetch fresh copies. Nothing is written to disk.

Downloads happen only when you choose **Download and verify**: the file comes from the manufacturer's own download server, is saved to `Downloads\DeviceWatch`, and is checked (NVIDIA's Authenticode signature, or the SHA-256 checksum ASUS publishes). A file that fails verification is deleted. DeviceWatch never runs or installs a download.

The Windows Update search can optionally run in a separate PowerShell process (`-IsolatedWindowsUpdate`); results return over that process's standard output and are not written to disk.

Supported utility release checks request public publisher metadata and compare versions locally. They do not upload an inventory or selected executable. Opening a permitted support/download page contacts that website through your browser. The destination receives normal connection information such as the IP address. DeviceWatch does not append serial numbers, usernames or file paths to these links.

There is no AI service or API key requirement and no inventory upload to a language model or any third-party catalogue or database.

## Source and diagnostics

The repository should contain only source, documentation and synthetic tests. Scan data, preferences, logs, real screenshots, temporary files and build outputs are not publication material. Debug symbols can embed local paths and need a separate review if released.

Failure handling uses concise statuses rather than raw objects, environment variables or exception dumps containing local paths. Review manually shared information for identifying text.

`.gitignore` cannot remove previously committed information. Review staged files and history before publishing. Normal operating-system, browser, update-service and filesystem behaviour remains governed by those products and their settings.
