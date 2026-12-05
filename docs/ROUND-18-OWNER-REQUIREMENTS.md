# Round 18: owner requirements for 0.10 (debrief for GPT review)

- **Branch:** `dev/gpt-0.7`. The code under review is the commit named in the package section below. This document
  is added in the next commit and is documentation only.
- **main is unchanged:** it is still `98df3c0`, the released **v0.9.0**. Nothing here has been released.
- **Version:** 0.10.0 development. The window shows "DeviceWatch 0.10 development".
- **Why this round exists:** after 0.9 was released, the owner used it on his PC and asked for 11 changes. These
  are new features, so they are outside the closed accelerated programme. The owner asked for them directly and
  asked for this debrief so you can review all of them.
- **Owner's choice on old devices:** read-only. DeviceWatch shows old or disconnected pairings and opens Windows
  Bluetooth settings; it never removes a pairing itself. The "DeviceWatch only reads" promise is unchanged.
- **Size of the change:** 23 files changed against 0.9, about 1,270 lines added.
  - `Physical.psm1` and `Core.psm1` (the 0.6 core) are unchanged.
  - `Makers.psm1` only gains new functions, so B1 is unchanged.
  - The frozen acceptance criteria are unchanged; C-P000 still passes.

## The 11 requirements

| # | Owner's request | What was built | Where | Evidence |
|---|---|---|---|---|
| 1 | Dark mode | A System/Light/Dark switch (System follows the Windows app setting). All brushes and control templates (buttons, lists, tabs, group headers, scroll bars, inputs) come from one theme file and are recoloured in place, and the title bar is dark too. The choice is remembered. | `ui/Theme.xaml`, `Start-DeviceWatch-Physical.ps1` | Window smoke test: switching to dark changes the background and the result colours; light restores both. C-010-01: the theme file loads. |
| 2 | A log of the app's own activity, to feed back when something goes wrong | One file per session in `%LOCALAPPDATA%\DeviceWatch\logs`. The last 10 sessions and at most 5 MB are kept. See "The activity log" below for what is written and what is removed. | `src/DeviceWatch.ActivityLog.psm1`, the hook in `Tape.psm1`, `ProviderPipeline.psm1`, `Inventory.psm1` | C-010-02a (no leaks), C-010-02b (detail level, errors, seam lines, retention), C-010-02c (diagnostics, Bluetooth names replaced by a token) |
| 3 | A tab of software and its updates | **Software** tab: the programs Windows lists as installed (the same list as Settings > Apps), a "Running now" marker based on the install folder, and updates from **winget**. See "The Software tab" below for how winget is used. | `src/DeviceWatch.Software.psm1` | C-010-03a/b/c. Live probe: winget answered on the CI runner (19 upgrades listed). |
| 4 | Old devices such as an old phone pairing | A group named "Old or disconnected devices", with the button "Open Bluetooth settings" and removal instructions. New Bluetooth activity log lines record how many pairings are connected, not connected or unknown, and how many matched scanned devices. | `PhysicalApp.psm1`, `Inventory.psm1` | C-010-04; C-71A3 updated (group label) |
| 5 | The RME M-1620 Pro is not listed (Windows cannot see network units) | **Add device...**: the owner picks a maker (RME), types the product name and the firmware version installed now. RME's downloads page is checked for a firmware entry whose "Supported products" names that product exactly, and the version in the entry text must agree with the version in its file name. The card says the installed version is the owner's own entry. The device can be changed or removed. | `Makers.psm1` (`Get-DWRmeFirmwareRelease`, `New-DeviceWatchManualDeviceRow`), `Settings.psm1`, `ui/ManualDeviceDialog.xaml` | C-010-05a/b/c. **Live probe on RME's real page:** M-1620 Pro → 3.0.7 (2025-04-02), M-1610 Pro → 3.0.6, 12Mic → 2.0.1, AVB Tool → 2.0.1. |
| 6 | Version label (the window said "0.9 development"; the classic window said 0.5.2) | One version source, `src/DeviceWatch.Version.psm1`. The package writes `build-info.txt`, and the build refuses a version that differs from the source. | `Version.psm1`, `tools/Build-DeviceWatchPackage.ps1`, `Start-DeviceWatch.ps1` | C-010-06; smoke test checks the title. The package exe reports 0.10.0.0 / `0.10.0-development+<sha>`. |
| 7 | Microsoft Streaming Service Proxy and the Bluetooth enumerators appear as devices | A named list of Windows' own software devices. The driver must also come from Microsoft. A card is moved to the Windows internal components only when **every** component is such a part, with the message "Part of Windows… Windows Update keeps it current". A confirmed update is never hidden. | `src/DeviceWatch.Classify.psm1`, `PhysicalApp.psm1` (labels only) | C-010-07, C-010-07b. A real USB headset with a Microsoft driver stays listed. |
| 8 | NVIDIA HD Audio and Realtek Audio show "unable to verify" | NVIDIA HDMI/DisplayPort audio is marked "Included with the graphics driver" and is no longer counted as unable to verify. For Realtek onboard audio, the message explains that the board or PC maker supplies the driver, and the board maker's driver page found by the scan is offered. | `Classify.psm1`, `Start-DeviceWatch-Physical.ps1` | C-010-08 |
| 9 | teVirtualMIDI is a virtual driver | Virtual drivers move to the Software tab. These are named ones, plus any non-Microsoft device on the ROOT or SWD bus, which has no hardware behind it. A confirmed update for one would still show in Devices. | `Classify.psm1` | C-010-09 |
| 10 | Intel Bluetooth shows "unable to verify" | A new **intel-bluetooth** provider with the same rules as intel-wifi. The Bluetooth adapter model is taken from the PC's single Intel Wi-Fi adapter (the same combo card). Nothing is compared if there is no such adapter or more than one, if Intel's page does not state exactly one driver version for that adapter, or if the page refuses the request (Intel's assistant is offered instead). | `Makers.psm1`, `ProviderPipeline.psm1`, `Evidence.psm1` | C-010-10a/b/c. C-A10 updated with the provider order. |
| 11 | A filter to hide up-to-date devices | Filter buttons All / Updates available / Unable to verify / Up to date, plus "Hide up to date". Both are remembered. | `Start-DeviceWatch-Physical.ps1` | Window smoke test: each filter shows the expected cards, and hide/restore work. |

### The activity log (requirement 2)

What is written:

- every external input, logged once at the tape seam: the address with its query removed, whether it succeeded, failed or timed out, and how long it took;
- each provider's run time and how many update or up-to-date claims it added;
- the ASUS board-list result. With detailed logging on, this also includes how many drivers of each maker were matched;
- the Bluetooth connection state counts;
- scan stage errors, UI errors and the background tasks.

What is removed: the user name, the PC name, personal paths, device instance IDs, MAC addresses, GUIDs, serials, e-mail addresses and URL query values. Bluetooth device names, which people choose themselves, are replaced by a token.

The Diagnostics tab has "Copy diagnostics", "Open log folder" and a "Detailed logging" switch, and shows the current session's log.

### The Software tab (requirement 3)

DeviceWatch runs only `winget upgrade --include-unknown --source winget --disable-interactivity`:

- winget's standard input is closed, so it can never be answered;
- its terms are never accepted for the owner;
- nothing is installed.

A program winget does not know shows "Not checked", never "up to date". winget's table is read by column position, which also works with progress spinners, names cut short and translated headers.

## Changes to previously approved parts (please review)

1. **Provenance registry** (`Evidence.psm1`): two new entries.
   - `intel-bluetooth`: same kind and rules as `intel-wifi`.
   - `rme-manual`: RME's own page compared with the version the owner typed.
   Without your approval, either entry can be removed: the claims would then be lowered to "Possible", and nothing else breaks.
2. **Tape seam** (`Tape.psm1`): the seam now writes a log line, but only when not recording or replaying, and only when a session log is open. Record and replay behaviour is unchanged.
3. **Group label:** "Not connected" is now "Old or disconnected devices" (C-71A3 updated).
4. **Hardware provider order:** `intel-bluetooth` is added after `intel-wifi` (C-A10 updated).
5. **Classification:** presentation only. C-010-RES proves that no component finding or card result changes. On the private replay, all 290 per-record lines are unchanged.

## Focused evidence (automated Windows CI)

- Programme gate: 47/47. The new 0.10 gate (`tests/claude/Test-Claude010.ps1`): 20/20.
- Test DeviceWatch: all suites pass, including Phase 1 (69/69).
  - The physical window smoke test now also checks the filters, "hide up to date", dark and light themes, the tabs, the Software list and the title.
  - An earlier smoke block that never ran because of an early `return` now runs and passes.
- WUA integration, publisher evidence and the portable package all pass. The package checks that the new modules and UI files are present, and that the exe starts.
- **UI benchmark** (physical view, synthetic rows), 0.9 vs 0.10:

  | | 1,000 rows, 0.9 | 1,000 rows, 0.10 | 200 rows, 0.9 | 200 rows, 0.10 |
  |---|---|---|---|---|
  | Ignore (median) | 14.6 ms | 15.4 ms | — | — |
  | Search | 142 ms | 149 ms | — | — |
  | Filter toggle | 283 ms | 281 ms | — | — |
  | Building the list | 4.5 s | 5.1 s | 1.29 s | 1.30 s |

  Building the list at 1,000 rows is +14%, because each card is now classified. The owner's PC has about 240 cards.

## Private acceptance replay (owner's 0.6 export, aggregate only)

| Run | Code | Per-record lines vs 0.6 baseline (46320222976) | False claims |
|---|---|---|---|
| 47514226299 | 0.10 candidate | **identical, 290/290** | 2 |
| Control run, same day | released 0.9 (`98df3c0`) | identical to the 0.10 run | the same 2 |

- **The 2 false claims come from a live source, not from the code.** Both are version mismatches: record 278 and companion app 0. Their results are unchanged; only the published version a maker now lists differs from the owner's recorded expectation. On 30 Nov the same code had 0. The released 0.9 code gives exactly the same 2 today, and its per-record output is identical to 0.10's.
- The owner's expectation for that product is now out of date. No owner action was requested.
- The 4 known CI-only misses are unchanged.

## Live public probes (informational)

| Source | Result |
|---|---|
| RME downloads (real page) | Firmware is found for M-1620 Pro (3.0.7), M-1610 Pro, 12Mic and AVB Tool. |
| Intel Bluetooth page | **HTTP 403 from the CI runner.** The parser is therefore validated only on synthetic text in Intel's two page forms. On the owner's PC the page may be readable; if it is refused, the card says so and offers Intel's assistant. |
| winget on the runner | Answered: 19 upgrades listed. |
| Dell | Still 403 (known limitation). |

## Known limitations (stated plainly)

- **No testing on a real PC.** The UI was exercised only by the synthetic CI smoke test. Real use by the owner is how this is verified. The new log is designed to make that feedback concrete.
- **Realtek:** no new version matching was added, only guidance and the board-page link. Why the ASUS board list did not match Realtek on the owner's PC is unknown. The new detailed log shows per-maker match counts, so the owner's next log should explain it.
- **Old phone pairing:** on the owner's PC this was not marked disconnected; the summary showed "0 disconnected". The cause is unknown. The new Bluetooth log lines are there to find it.
- **Intel Bluetooth:** this works only when the PC has exactly one Intel Wi-Fi adapter whose model can be read. Intel may refuse automated reads.
- **Detection rules are heuristics:** virtual drivers (ROOT/SWD bus or a known name), Windows parts (a named list plus a Microsoft driver), and winget table reading (a name cut short matches only when exactly one installed program fits).
- **Dark mode:** standard Windows message boxes stay light. The dark title bar needs Windows 10 20H1 or later.
- **Log cleaning is pattern-based.** The app tells the owner to glance at a log before sharing it.
- **Devices added by hand:** the installed firmware version is whatever the owner typed. DeviceWatch cannot read it from the unit. Reading it directly through RME's documented remote API is possible later, but it is not built.
- **Still applies from 0.9:** the exe is unsigned, and external sources have their known limitations.

## Requests for GPT

1. Review the 11 items above against the code.
2. Accept or reject the two new provenance entries, `intel-bluetooth` and `rme-manual`.
3. Confirm the drift explanation for the 2 version mismatches.
4. Decide whether 0.10 can be released after the owner has used it, or what must change first.
