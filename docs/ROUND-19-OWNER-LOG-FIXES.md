# Round 19: fixes from the owner's activity log, and new owner requirements (0.10 development)

Branch `dev/gpt-0.7`. Round 18 candidate `a67dfd0`. main stays at v0.9.0 (`98df3c0`) until GPT approves a 0.10 release.
The owner ran the Round 18 build on his PC and sent the activity log (Copy diagnostics). Round 19 fixes what the log
showed and adds the requirements he gave after using it. Everything here needs GPT review. Items marked **DECISION**
change what the app says, or how it reaches that answer.

## 1. Bugs found in the owner's log

| Log symptom | Cause | Fix |
|---|---|---|
| Every settings save failed: "path is not of a legal form" | `[IO.File]::Replace($tmp, $path, $null)`. PowerShell turns `$null` into `''` for a .NET string parameter, and `''` is not a legal backup path. The first save works (no file to replace); every later one fails. | `[NullString]::Value`. Same fix in `tools/Set-DeviceWatchSearchKey.ps1`. Test C-010-12 saves three times. |
| Bluetooth pairing query: complete, 0 paired | On Windows 26H2 the WinRT pairing query returned nothing. | **DECISION:** second source. Each paired device's own node (`BTHENUM\DEV_` / `BTHLE\DEV_`), grouped by container, and its last-connected time (`{2BD67D8B-…} 11`). A device counts as "not connected" only after **14 days** without connecting. A more recent time, or no time, stays Unknown and is never guessed. The card says "Not connected for N days (last connected date)". Used only when the first query is complete and returns 0. Test C-010-16/16b. |
| Jabra page: "Unexpected publisher response" | Regional redirect (the owner is in the UK). Redirects were refused. | **DECISION:** one redirect is followed when it is https, on the **same host**, and ends in the **same page name** (Jabra's regional copy). Any other redirect is still refused, with the HTTP code in the message. `Resolve-DWMakerRedirect`, test C-010-17. |
| Intel I226-V and Marvell AQtion never matched the ASUS list | The ASUS INF lists only the bare chip ID (`PCI\VEN_1D6A&DEV_04C0`). Windows files that form under the device's **compatible** IDs, not its hardware IDs. | **DECISION (decision pipeline):** when no hardware ID matches, the exact bare form `^PCI\\VEN_xxxx&DEV_xxxx$` among the compatible IDs may match. A class ID (`CC_…`) never matches. The reason adds "(Matched by the chip ID that ASUS's driver package lists for this device.)". B1 and every other ASUS rule are unchanged. Test C-010-13: Marvell 3.1.3.0 gives UpdateAvailable 3.1.7.0 by chip; I226-V gives UpToDate by chip; class-only gives no match. |
| About 100 identical "no results" catalog answers while the catalog was pausing | The 5 s / 20 s empty-result retries ran for every search even after the pause canary had failed. | Within 60 s of a failed canary (`PauseLedger.pausedAt`), no extra empty retries. Results do not change, only the number of requests. |
| Intel Wi-Fi/Bluetooth pages: 403 (on his PC too) | Intel blocks the request. | Unchanged. Still refused; no browser imitation. |

## 2. New owner requirements

- **Name.** The app is now **Watch Dudu**: window title, header, `WatchDudu.exe`, `WatchDudu-<ver>-<sha>-portable.zip`, folder `WatchDudu`. The repository, module names and data folder (`%LOCALAPPDATA%\DeviceWatch`) keep their names, so settings and logs carry over.
- **"This is…" labels. DECISION.**
  - The owner says what a device is (maker, model, optional official page).
  - The label is **confirmed** only from what the device itself reports. The model token (at least 4 characters, including a digit) must appear in a name Windows reports for the device, such as the monitor's own EDID name. The maker is confirmed by the vendor code in the hardware ID, via `Resolve-DWManufacturer`.
  - The card is renamed, and its reason starts "Identified by you (confirmed / not confirmed; Windows calls it "…")".
  - A label **never changes a result**.
  - A **confirmed model of a maker with known official domains** feeds official-page discovery (`Get-DWDiscoveryTarget`). Discovery still has to find and verify a page on those domains, and capped evidence still cannot make a claim.
  - An unconfirmed label is a name only.
  - A page URL must be https. It is marked official only if `Test-DWKnowledgeOfficialUrl` agrees.
  - Labels are saved in settings, keyed by the SHA-256 of the card id, and can be forgotten.
  - Test C-010-18a/b: "Generic Monitor (CR300HD)" with CRUA/CR300HD confirms the model but not the maker, because CRUA's vendor code is unknown, so it does not feed discovery. Dell U2520D confirms both and feeds discovery. A wrong model is not confirmed.
- **"Latest from your board maker". DECISION (presentation only).**
  - A driver at ASUS's newest that B1 does not allow to be called "up to date" gets its own group and label instead of "unable to verify".
  - Its result stays **CantCheck**, and the "Up to date" filter shows it but the counter keeps it separate.
  - Please confirm this wording is acceptable under B1.
- **Remote NDIS Compatible Device** (Microsoft driver, USB) is filed with the internal parts as a "USB network link". Likely the M-1620 Pro's USB network connection, or a phone sharing its connection. Test C-010-15.
- **What's running tab** (read-only, not an antivirus):
  - It lists running programs (grouped by file, with count and memory), startup items (Run/RunOnce keys, Startup folders, scheduled tasks with logon/boot triggers outside `\Microsoft\`), third-party services (not svchost) and loaded third-party drivers, each with its signer or company.
  - Flags: **Unsigned**, **Unusual place** (a Temp or Downloads folder), **Missing file**.
  - Windows' own items are hidden unless the owner asks for them.
  - Buttons: Open file location, Task Manager, Startup apps, Services, Windows Security. Nothing is stopped, disabled or deleted.
  - No command lines are kept, only program paths.
  - **Copy list / Save list...** (owner request after the first candidate): the list as plain text, flagged items first, for the owner to paste into a chat. Program paths only; the user folder becomes `%USERPROFILE%` and the account name `%USERNAME%`; the PC name is never included; Windows' own items only when "Show Windows' own programs" is ticked. Test C-010-21 and the smoke test.
  - The log records counts only.
  - On the CI runner it took 33 s: Program=55, Startup=3, Service=10, Driver=1, with 10 flagged. The flags come from the runner's own tools and are not a finding. Signature checks are the slow part and are cached per file.
- **Software tab grouped by type.**
  - Groups: Runtimes & components (starts collapsed), Drivers & hardware tools, Audio & music, Browsers, Games & launchers, Development tools, Office & productivity, Security, Media & creativity, Communication, Utilities, Other.
  - Groups come from name and publisher rules. The owner can move a program ("Change group…"), and that choice is saved by program name and wins.
  - Test C-010-19.
- **Hide up to date** moved to the tick-box row under the main filter buttons.
- **Side panels on Software and What's running** (owner request). The selected item is explained in plain words from what both tabs already read: what it is (group, publisher, the file's own description, what a service/driver/startup item is), who made it (signature, and what each flag means), the version and any update winget lists (with the `winget upgrade --id` command for the owner to run himself), what of a program is running, starting with Windows or installed as a service/driver (matched by install folder), and which installed program a running item belongs to. **Look it up online** opens a Bing search for the file name, name and maker in the browser, only when pressed. Nothing is fetched by the panel itself. Test C-010-22 and the smoke test.
- **Collapse all / Expand all** (owner request) on the devices, Software and What's running lists. Groups now notify the list when opened or closed, so no rebuild is needed.

## 3. Verification (candidate head on `dev/gpt-0.7`)

- **Gates:**
  - Claude programme gate: 47/47, plus 0.10 gate 20 + 11 Round 19 checks (C-010-12 … C-010-20c).
  - Test DeviceWatch: Phase 1 69/69 and the physical smoke test with the Round 19 additions:
    - title `^Watch Dudu 0.10`;
    - software groups;
    - a running list with 1 flagged item;
    - the Running tab;
    - a label renaming a card.
  - Package (`WatchDudu.exe` self-test and missing-files test), WUA integration, publisher evidence and catalog live check: all green.
- **Benchmark at 1000 rows:**
  - display 4747 ms (Round 18: 5150);
  - search 138 ms (149);
  - filter 256 ms (281);
  - Ignore median 13.8 ms.
- **Private replay:** 290/290 record and app lines identical to Round 18 and to a control replay of the 0.9 code run the same day.
  - misses=4 and falseClaims=2 (record 278 and app 0, version) are the same live-source drift as in Round 18.
  - One earlier candidate replay showed those two as Unavailable. A rerun of the same code, and the control, were identical to Round 18, so it was a transient publisher failure.
  - The replay now prints the shape of any failed publisher lookup (exception type and HTTP code only).
  - **The ASUS chip-ID match is not exercised by the replay**, because the export predates compatible IDs. It is covered only by the recorded-ASUS-list test. The owner's next log will show it.
- **Live probes on the runner:**
  - Jabra, RME, Universal Control and Stream Deck pages read (HTTP 200, no redirect from the US runner);
  - Intel Bluetooth 403;
  - RME M-1620 Pro firmware 3.0.7;
  - winget works.

## 4. Process note

Commit `60d26e2` was made with a default identity (`Claude <noreply@anthropic.com>`), and the publisher-evidence gate correctly failed on it. It contains no private value. It was not rewritten, because force-pushing is not allowed. Every later commit uses the project identity, and the repository-local git config now sets it.

## 5. For GPT

1. Approve or adjust each **DECISION** above: the Bluetooth second source with a 14-day threshold, the same-host/same-page redirect, the bare-chip-ID ASUS match, labels feeding discovery, and the "Latest from your board maker" wording.
2. Provenance entries `intel-bluetooth` and `rme-manual` (Round 18) are still pending approval.
3. **Limits:**
   - No UI test on the owner's PC yet.
   - Software groups and What's running flags are heuristics.
   - What's running can take tens of seconds on a busy PC.

## 6. Round 19b: owner feedback on d471975

- **Collapse all / Expand all did nothing on screen.** The stored group state changed, but the list items are PowerShell objects, so WPF never saw the change. The list view is now refreshed after the change. The smoke test shows the window off-screen and checks the expanders as drawn, not only the stored state.
- **Microsoft Store apps were flagged "Unsigned" and left unidentified** ("WhatsApp.Root"). A program inside `WindowsApps` / `SystemApps` is now read from its package:
  - its name and publisher come from `AppxManifest.xml`, falling back to the Start menu name;
  - its signature kind comes from `Get-AppxPackage`.
  - It shows as "<publisher> (Microsoft Store app)" with signature status "Package", and is not flagged, because the package carries the signature.
  - Microsoft's own packages count as Windows' items.
- **New flag: "Not identified"** (owner request). It is set when all of these hold:
  - the file has no valid signature;
  - it is not an app package;
  - the file names no maker of its own, or names only itself;
  - no installed program's folder contains it.

  The side panel says so first and suggests Look it up online or a Defender scan. Install folders now come from the registry, so a file inside an installed program's folder is attributed to that program.
- **Blank program names** (a file description that is only a space): the name now falls back to the package name, then the file name.
- **Software updates had no link.** A new "Find release notes" button runs `winget show --id <id> --exact` (read-only, the ID is checked against a strict pattern). It keeps only https links without user names, and shows "Release notes" / "Maker's page" buttons that open only when pressed.
- **Jabra** returned HTTP 307 twice on the owner's PC, which suggests the region is set by cookie. Up to three redirects are now followed, each one same host, same page name and https, with the site's cookies kept for those requests only. A refused redirect now logs its path.
- **Bluetooth:** the second source still found 0 paired device nodes on the owner's PC. The log now counts Bluetooth-class devices by kind (counts only) so the next log shows why.
- **Owner's log, for GPT:** with the chip-ID match, the ASUS board list now matches 41 drivers (was 17) and claims 28 updates (was 9). The comparison is unchanged and still requires all of the following before any claim:
  - the INF's own provider must match the installed driver's provider;
  - Windows-numbered drivers are not compared;
  - versions are compared only within the same branch.

  The extra matches are most likely Intel chipset INF devices whose driver is listed only by bare chip ID, but this needs GPT's review and a look at the owner's cards. Not exercised by the replay.

## 7. Round 19c: "what is it, why, and how do I remove it"

The owner showed a leftover scheduled task, "P508PowerAgent_sdk": an ASUS Armoury Crate power agent for the ROG Strix Carry mouse, whose file is gone. The side panel listed facts but not meaning, so the What's running panel now adds three things:

- **What it is, from its path:** "From its folder: ASUS > ArmouryDevice > … > Mouse > ROG STRIX CARRY", plus "It looks tied to a device: Mouse > ROG STRIX CARRY" when a folder is named after a kind of device.
- **Why it may be like this** (for flagged items), worked out from the PC:
  - for a missing file: whether its own folder still exists, whether only part of the path exists, or whether the whole program folder is gone;
  - whether the installed program that owns the folder is still there;
  - which device the path points to.
  - It also gives the usual causes of Unsigned, Unusual place and Not identified.
- **How to stop or remove it**, exactly where to go. Watch Dudu still changes nothing itself:
  - scheduled tasks: the Task Scheduler folder and task name (Disable or Delete);
  - Run entries: Startup apps, and for a missing file the registry key and value;
  - Startup-folder shortcuts: the shortcut name;
  - services: Disabled in Services, and `sc.exe delete "<name>"` (as administrator) only when the file is gone;
  - drivers: uninstall the program or device;
  - programs: Task Manager or uninstall.
- **New buttons:** Task Scheduler and Startup folder.
- **"Look it up online"** now searches the file name, the item name, the maker (or the maker's folder) and the device the path names.
- Test C-010-26.

## 8. Round 19d: more owner feedback

- **Startup entries the owner switched off** (Settings > Apps > Startup) were listed as starting with Windows; the owner noticed Opera. Windows keeps that switch in `...\Explorer\StartupApproved\Run`, `Run32` and `StartupFolder`, where an odd first byte means off. Watch Dudu now reads it:
  - the entry's line says "turned off in Startup apps", and so does the panel;
  - the "start with Windows" count leaves those entries out, and the summary counts them separately.
- **Scan for updates also checks program updates**, when "Check online" is ticked: the winget upgrade list (about 4 s on the owner's PC) runs straight after the scan. The Software tab title shows the number of program updates.
- **"What is it?"** (owner: "wtf is dokan library?"):
  - The Software panel now starts with the description from the program's Windows Package Manager entry. It is looked up by itself 0.7 s after a program is selected: read-only `winget show`, one at a time, never while another task runs.
  - A program winget does not know says so and points to "Look it up online".
- **What's running is grouped by maker by default:**
  - spelling and company-suffix differences are merged ("ASUSTeK COMPUTER INC." / "ASUSTeK Computer Inc.");
  - each line starts with its kind (Running, Starts with Windows, Service, Driver);
  - "Group by maker" unticked gives the type grouping, and the choice is saved (`RunningGroupBy`).
- Test C-010-27.

## 9. Round 19e: services Windows hides, and "what is it" for services

- On the owner's PC, LSM, McmSvc, NetSetupSvc and PlutonQcService showed with no file and start mode "Unknown", flagged "Unsigned". Windows hides some of its own services' details from a normal user. The service's registry entry is now read instead (`ImagePath`, `Start`, `Parameters\ServiceDll`):
  - a service hosted by svchost is judged by its DLL, and one in System32 is Windows' own and hidden by default;
  - a service whose file still cannot be found is listed as "Not shown by Windows", never "Unsigned".
- **Windows' own description of each service** (from WMI, or the registry text, resolved with `SHLoadIndirectString`) is shown first in the panel: "Windows describes it as: …". This answers "what is it" without leaving the app.
- **"Look it up online"** works for items without a file, using the name and service name plus "Windows service".
- **Store app aliases** (`%LOCALAPPDATA%\Microsoft\WindowsApps\<family>\x.exe`, for example Teams) are named from the package found through `Get-AppxPackage`, so they no longer land under "Unknown maker".
- **Maker grouping** also merges "PBC", "S.p.A.", "N.V.", "SAS" and "s.r.o." suffixes ("Anthropic" / "Anthropic, PBC").
- Test C-010-28; C-010-20c also checks the runner's LSM / NetSetupSvc / McmSvc are not listed, and that no file-less service is called unsigned.
- **Task Scheduler directions:** the owner could not find the task. The panel now says to expand "Task Scheduler Library" and open the task's folder, because the right-hand list only shows the selected folder. When the maker marked the task hidden (`Settings.Hidden`), it also says to turn on View > Show Hidden Tasks.
- **Button under "How to stop or remove it"** (owner request). It opens the place to act on that item, and the status line says what to do there:
  - Task Scheduler;
  - Startup apps;
  - Registry Editor at the Run key, only for an entry whose file is gone. Only Registry Editor's own `LastKey` view setting is written, and only for the fixed Run/RunOnce keys;
  - Explorer with the Startup-folder shortcut selected;
  - Services;
  - Device Manager;
  - Task Manager.

  Nothing is changed by Watch Dudu. Test C-010-29.

## 10. Round 19g: grouping and turned-off entries (owner feedback)

- **Group by: Maker | Type** is now a two-way switch instead of a tick box. Type puts every service in one group, every driver in another, and so on (owner: "group everything that is a windows service").
- **Maker grouping goes by the company the file names**, not by who signed it:
  - Futuremark, not the company that signs Futuremark's files;
  - packages go by their publisher;
  - a driver signed by Microsoft's driver-signing service that names no maker is shown as "Maker not named (driver signed by Microsoft)", instead of being grouped under "Microsoft Windows Hardware Compatibility Publisher".
- **Startup entries the owner switched off are hidden by default.** The owner turned Opera off and still saw it listed. "Show turned-off startup items" brings them back, marked "turned off".
- **digiKam (owner query):** winget lists 9.2.0 against the installed 9.1.0. That is correct: digiKam 9.2.0 was released on 29 November 2026. The owner was looking at the 9.1.0 announcement page. No change.

## 11. Round 19h: add any device, one search for all tabs

- **Add a device** offered only RME. It now also offers "Other maker" with a free-text maker name (validated) and an optional version:
  - such a device is listed with "Added by you. Watch Dudu has no automatic firmware or driver check for <maker>";
  - RME still requires a firmware version, because that is what it checks.
  - Test C-010-30.
- **One search box for Devices, Software and What's running**, above the tabs (owner request; Diagnostics excluded):
  - It fills each tab's own (now hidden) search, and each tab title says how many it found ("Software · 3 found").
  - If the program list or the running list has not been read yet, searching reads them, one after the other, never during another task.
  - Smoke-tested.
- **A device search now also looks at Windows' own parts and virtual drivers**, which are otherwise hidden. The owner could not find his Akai MPD218, a class-compliant USB controller on Windows' own driver.
- **Devices panel: "Look it up online"** searches the device name, its non-Microsoft driver provider and "driver firmware".
- **Export all...** (owner request, next to PC specs). One text file with everything on the Devices, Software and What's running tabs, all of it rather than only what the filters show:
  - devices by group, with result, versions, type and reason;
  - programs by group, with installed version, update and status;
  - the What's running report, including Windows' items.

  It is saved where the owner chooses and also copied to the clipboard. The user folder becomes `%USERPROFILE%` (in What's running paths) and the PC name is never written. Smoke-tested.
