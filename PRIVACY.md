# Privacy

DeviceWatch has no backend, account system, telemetry, analytics, inventory export or automatic diagnostic upload. Scans remain in application memory.

## Local data

The application reads selected hardware descriptions, manufacturer names, driver versions/dates, installed BIOS/UEFI and disk firmware versions, and supported utility version metadata. Hardware identifiers needed to match Windows driver offers are transient, in-memory data.

DeviceWatch does not deliberately collect serial numbers, service tags, system UUIDs, usernames, account details, machine names or licence keys. It does not export complete Windows management objects. Device descriptions can contain unusual or customised text, so review any screenshot or manually copied result before sharing it.

Selecting a portable utility reads its version metadata without running or uploading it. Its path is retained only for the session.

The ignore list is saved in `%LOCALAPPDATA%\DeviceWatch\preferences.json`, outside the source folder, as hashes derived from public product identity. It does not contain hardware identifiers, scan inventories or executable paths. Deleting the file resets preferences. Ignoring affects the display, not Windows Update policy or the scope of aggregate checks.

## Network

A scan asks the configured Windows update service for applicable offers through Windows Update Agent. Windows performs its own matching and communication according to system settings and policy; this is not a promise that Windows sends no device information.

Supported utility release checks request public publisher metadata and compare versions locally. They do not upload an inventory or selected executable. Opening a permitted support/download page contacts that website through your browser. The destination receives normal connection information such as the IP address. DeviceWatch does not append serial numbers, usernames or file paths to these links.

There is no AI service or API key requirement and no inventory upload to a language model or third-party driver catalogue.

## Source and diagnostics

The repository should contain only source, documentation and synthetic tests. Scan data, preferences, logs, real screenshots, temporary files and build outputs are not publication material. Debug symbols can embed local paths and need a separate review if released.

Failure handling uses concise statuses rather than raw objects, environment variables or exception dumps containing local paths. Review manually shared information for identifying text.

`.gitignore` cannot remove previously committed information. Review staged files and history before publishing. Normal operating-system, browser, update-service and filesystem behaviour remains governed by those products and their settings.
