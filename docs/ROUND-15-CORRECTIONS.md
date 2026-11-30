# Round 15: corrective round G32–G40

- **Code under review:** `dev/gpt-0.7` at `e698644d799c9ed94c89cd3a53e2f66474eaa088`. This document was added in the
  next commit and changes documentation only.
- **Previous candidate:** `c3efd2c` (Round 14).
- **Not done in this round:** no new features, no change to main, no owner export and no manual test.
- **Frozen criteria:** `docs/ACCEPTANCE-CRITERIA.md` is unchanged. Gate C-P000 still pins its hash.

## Focused evidence

All results come from automated Windows CI (Windows PowerShell 5.1). Programme gate run 46326108793: 41 pass, 0 fail.

| Item | Change | Evidence |
|---|---|---|
| **G32** | Recording now keeps an explicit projection for each input type: component rows, Windows Update scan and offers, installed apps, platform, pages, search, AI. Unlisted fields and dictionary keys are dropped. Bluetooth, software-device and other user-settable names are replaced. Labelled serials (hex or not), MAC addresses, per-unit IDs and URL credentials (query parameters and user info) are removed. A public answer that names this PC or its user is withheld, and so is any input type without a projection. Tapes are marked `unreviewed` and cannot be written inside a repository, and `.tape` files are blocked by the public-source review. | C-G32a (private keys, Bluetooth name, non-hex serial, MAC, unit IDs), C-G32b (credential URLs), C-G32c (personalised response withheld; unprojected type withheld; refusal inside a repository) |
| **G33** | Each recorded answer is used exactly as many times as it was recorded (`Times`). An extra read throws `InvalidDataException`. Answers never read are reported per key, and the replay measurement fails on either. | C-G33 (repeated calls in order, extra read fails, missing read reported). C-PR01: the desk replay ends with 0 exhausted and 0 unread. |
| **G34** | Expectations are keyed by stable synthetic card IDs. Every card needs an expectation, and every expectation needs a card. Empty, duplicate and malformed expectations are rejected. Every claiming component must be expected, with its version where given. If there are no verifiable checks, the result is reported as **NotMeasured**, not 100%. | C-G34a (empty, duplicate, incomplete, malformed; NotMeasured), C-G34b (wrong version 9.9.9 and an unexpected component claim hidden in otherwise correct cards are both caught) |
| **G35** | Missing and unknown evidence kinds can no longer claim. A registry of validated provenance covers the approved 0.6 providers and Windows Update. Claims are stamped by the provider runners (diff per provider), by the Windows Update merge, utilities, the per-device check and the synthetic demo. Every production path (scan, per-device check, UI, replay, private acceptance replay) enforces it. | C-G35a (missing, unknown, unregistered, mismatched and unreviewed-rule provenance are lowered; RME and Windows Update are kept). C-G35b and C-PR01 (Jabra, Windows Update offer and RME current all survive enforcement). **Private 0.6 inventory replay with enforcement (run 46326108804): all 290 per-record lines are identical to the 0.6 baseline run 46320222976.** |
| **G36** | A learned reading accepts only the whole model name. Adjacent models (`NW-2000`) and variant suffixes (`X`, `Pro`, `-B`, `+`) are rejected. The reading window ends at the next model of the same shape, and a value is read only under the rule's own release scope (the nearest release label decides). Discovery identity and AI verification use the same boundaries. | C-G36 |
| **G37** | Held-out positives count only when the page is genuinely different, by a fingerprint of the normalised page. Negatives must differ from the training example. The full validation record is stored: training, held-out and negative fingerprints, counts and metadata version. Active rules are revalidated every time they are loaded. An inconsistent or missing record demotes the rule, says so, and blocks manual re-activation. | C-G37 (duplicate training pages: 3 duplicates, not activated; a tampered and a null validation record are not used after loading; re-enable refused) |
| **G38** | There is one rejected-source list, kept in the knowledge store. Both the 0.6 registry path (which also keeps writing its own exclusion) and the knowledge engine honour it. "Wrong page" now also works for pages found by knowledge discovery and for Dell firmware pages. "Right page" lifts the rejection. | C-G38 (page not fetched again for that model and scope; other models and scopes unaffected; an Elgato rejection made through the 0.6 record is honoured by both stores). C-R06 (the 0.6 "Right page" restore) still passes. |
| **G39** | The build uses a unique `.build-<guid>` work folder. It refuses a drive root or the repository itself, and refuses any existing output of the same name. It never deletes a caller's folder, only its own work folder. | Package run 46326108799: second build refused, folder unchanged, no left-over work folders; drive root refused; a file the caller left in the folder survives |
| **G40** | AI and web-search requests use a bounded POST. The timeout is taken from the remaining budget, the response size is capped, and redirects are not followed. Cancellation is checked before every external step. There is a shared per-scan request budget (search 10, AI 8 per scan; 3/4 by default inside one discovery). Per-device deadlines are capped by the scan's own deadline. | C-G40a (deadline, cancellation, budget of 1 search across 3 devices), C-G40b (300 KB reply refused at a 64 KB cap; a slow server ends in 2.0 s at a 2 s budget) |

## Other checks requested

- **B1 matches the approved 0.6 baseline.** `git diff d2f8c86 -- src/DeviceWatch.Makers.psm1` shows only the
  record/replay seam: two web calls now go through `Invoke-DWTapePoint`, and their status and size checks are
  unchanged. The B1 set (`NotFound`, `Current`, `InstalledNewer`) and its tests (C-C10 to C-C12, C-M18 to C-M22) are
  unchanged and pass. The private replay results are identical to the baseline.
- **Frozen criteria:** unchanged. The private acceptance replay script differs from 0.6 only by
  `-EnforceProvenance`.
- **Dell:** the external limitation is accepted. The live probe still gets HTTP 403, and the reason is shown in the
  app.
- **DDC/CI research (read-only):** see `docs/RESEARCH-DDC-CI.md` and `tools/claude/Probe-MonitorVcp.ps1`. The probe
  only reads VCP 0xC9 and labels the value "not a maker package version". It is not wired into the app and not
  packaged. CI compiles and runs it: on the runner's virtual display it reported "VCP C9 not answered".
- **Paid signing:** not used.

## Gates, separated

| Group | Result |
|---|---|
| Synthetic and recorded-public regressions (all must pass) | **All pass.** Core 193, GPT QA 88 / physical 10 / makers 7 / publisher 28, Claude round 2 81 (gate), recorded makers 9, Phase 1 69, programme 41, both UI smoke tests, UI benchmark, WUA integration, package (with G39), public-source review |
| Live public probes (informational, external sites) | Catalog and publisher evidence run on every push. A transient RME live failure seen earlier passed on re-run. Dell returns 403 (accepted limitation). |
| **Private acceptance replay (owner's 0.6 inventory, aggregate only)** | The job **fails by design**, exactly as the approved 0.6 baseline does. Result: 0 false claims and the **4 known CI-only misses** (opaque records 21, 22, 32, 277). On CI the replay cannot run this PC's Windows Update search ("windows-update not run"), so answers that depend on it on the owner's PC cannot be reproduced there. The 0.6 baseline run shows exactly the same four misses. The log prints opaque indexes only, so the cause of each miss is not identified here. Per-record results are identical to the baseline (290/290). |

## Corrected portable candidate

The package was built from `e698644` in Actions run 46326108799 (artifact `devicewatch-portable`, kept for 30 days):

```
c3b2e411d9da28a9e117706963a12216d0da67876de6f9097b71a5384c6af6d9  DeviceWatch-0.9.0-e698644-portable.zip
38200ad77255b136e2578a334ad6b68205b45bbd8b8d7ba33e24d0d55849c539  DeviceWatch/DeviceWatch.exe
```

The exe is version 0.9.0.0 / `0.9.0-development+e698644`, GUI subsystem, asInvoker, with an icon. Launching the
smoke test through the exe exits 0. An exe without its files exits 2 with a message.
