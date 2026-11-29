# DeviceWatch accelerated programme: independent review package

- **Branch:** `dev/gpt-0.7`. Code under review: commit `c3efd2c17516f91eda2919b8c71bcaec0f5b6d1a`. This document and
  `docs/ARCHITECTURE.md` were added in the commit after it, which changes documentation only.
- **Product version:** 0.9.0 development candidate. It covers the 0.7, 0.8 and 0.9 scope in one programme.
- **Baseline:** the approved 0.6 release candidate `d2f8c86` (`dev/gpt-0.6-rc`, PR #2). Neither main nor PR #1 was
  touched. Every commit uses the generic `DeviceWatch contributors` identity.
- **Owner involvement:** none. No exports, installations or manual tests were requested.

## 1. Frozen criteria and results

The criteria are in `docs/ACCEPTANCE-CRITERIA.md`. They were frozen before implementation testing, and gate `C-P000`
pins them by SHA-256. Every gate below runs automatically on Windows CI (Windows PowerShell 5.1).

| # | Criterion | Result | Evidence |
|---|---|---|---|
| K1 | 0 false *Update available* | **0** | C-PR01 (synthetic desk replay), C-PR03 (faults), private 0.6 inventory replay: falseClaims=0 |
| K2 | 0 false *Up to date* | **0** | same; C-PF01 (B1 and "no offer" rules) |
| K3 | 0 silent errors | **0** | C-PR01, C-PR03: every unresolved card carries a specific reason under injected faults |
| K4 | 100% inventory accounting | **100%** | C-PR01 (each row in exactly one card); private replay A1 balanced (288 + 37 = 325) |
| K5 | 100% regression gate pass | **100%** | core 192, GPT QA 88 / physical 10 / makers 7 / publisher 28, Claude round 2 81, recorded makers 9, Phase 1 69, programme 31, UI smoke (both windows), UI benchmark, WUA integration, isolation, package |
| K6 | 100% detection of known updates in reproducible evidence | **100%** (3/3 synthetic; the recorded-response suites all pass) | C-PR01; Phase 1 C-M* and Round 2 recorded catalog/maker suites |
| K7 | ≥95% determinate coverage of verifiable supported checks | **100%** (3/3 in the replay) | C-PR01 |
| K8 | ≥80% fewer repeated searches once a source is learned | **100% fewer** | C-PC03 |
| K9 | AI disabled: verified results unchanged | **identical** | C-PC06; with no AI configured the replay does not change |
| K10 | External limitations reported separately | **yes** | C-PR03 lists them by kind (Windows Update timeout, malformed pages, refused pages, unrecorded lookups) |
| K11 | Learned rules validated on held-out positive and negative examples before activation | **yes** | C-PD02: valid → Active; misread → Rejected; one example → Candidate; manual activation of an unvalidated rule refused |
| K12 | Malformed, conflicting, injected or AI-only evidence never claims | **0 claims** | C-PC05 (prompt injection), C-PF01, C-PF03 (claim gate), C-PR03 |

**Regression on the owner's real 0.6 evidence (aggregate only).** The private acceptance replay was run twice on CI,
against live maker sources: once with this candidate and once with the approved 0.6 commit (`baseline:` option).
Both produced the same 290 per-record lines, for example 288 components, 14 device updates and 0 false claims. Both
also show the same 4 CI-only misses: Windows Update cannot run on a CI runner, so offers that only Windows Update
provides are not found there. That is the known 0.6 position, not a regression. Runs: candidate 46319759638,
baseline 46320222976.

## 2. Workstreams: intended against implemented

| Workstream | Implemented | Not done, or partial |
|---|---|---|
| **A. Bugs and usability** | Check online re-reads installed versions (rows matched by Id, or by device plus hardware IDs; stale findings dropped). Live installed-app reader fixed. Stale Apps & Features entries handled. Source button falls back to the device's official page. Seven distinct result groups. Specific reasons on cards. "Showing X of Y". Optional *Group by type*. Search debounce and the 1,000-row benchmark kept. | No further responsiveness work beyond the existing benchmark gate. |
| **B. Record once, judge many times** | A seam at every external input: inventory, Windows Update, apps, utilities, platform, maker pages and APIs, catalog, official pages, search, AI. Sanitiser with a fail-closed privacy check. Search keeps URLs only, and credentials are never recorded. Replay is deterministic: recorded failures, injected faults (timeout, error, malformed, empty) and cancellation after N reads. Full offline replay through `Get-DeviceWatchPhysicalScan`. Independent expected results. Frozen-criteria measurement. `tools/Record-DeviceWatchTape.ps1`. | No real-PC tape yet, because an owner capture was not requested. The replay evidence is synthetic devices plus recorded public responses. |
| **C. Universal discovery** | The seven-step engine: dedicated provider → verified source → built-in knowledge → product lookup → sitemaps → optional search → optional AI. Makers identified by USB/PCI vendor ID, monitor EDID code or manufacturer name. Unseen makers, changed URLs and unfamiliar layouts tested. Works without a key. | Step 4 (official product lookup) has the mechanism but no verified entries: none was checked against a live maker site. |
| **D. Knowledge and learning** | Reviewed built-in knowledge (26 makers, families, templates, conventions, rejected sources). Learned store with revisions, generations, rollback, corruption recovery, schema migration, refusal to overwrite a newer schema, and inspect/correct/forget (`tools/DeviceWatch-Knowledge.ps1`). Learned rules are generated data, validated before use. No release versions are stored. | Learned rules can only produce *Possible*, by design. No UI screen for knowledge yet (tool only). |
| **E. AI assistance** | Replaceable providers (local Ollama, OpenAI-compatible, test double). Untrusted-data fencing, strict schema, deterministic verification. Off by default. `tools/Set-DeviceWatchAi.ps1`. Real local HTTP round trip tested. | Not tested against a real model, and none is bundled. |
| **F. Evidence engine** | Separate evidence dimensions, one verdict policy, B1 and "no offer" preserved, a final claim gate before cards. | The 0.6 dedicated providers still compute their own verdicts. They are unchanged, and the gate sits after them. |
| **G. Coverage (Dell monitors)** | Dell monitor firmware built on the knowledge and discovery engines, with the Dell firmware version convention (M3T105-style, compared only within one prefix). Firmware is never confused with the monitor driver. | **Live: dell.com answers HTTP 403 to an automated request** (CI probe, 3 models). Without imitating a browser (not allowed), Dell monitors stay *Unable to verify*, with the reason shown and the official page linked. Windows cannot read a monitor's installed firmware, so Dell firmware can never be confirmed, only *Possible*. |
| **H. Packaging** | `DeviceWatch.exe`: GUI subsystem (no console), asInvoker, icon, version 0.9.0.0 / `0.9.0-development+<sha>`, start-up error dialog with a local log. Portable zip and SHA256SUMS. CI verifies the exe, launches the app through it, and checks missing-file handling. | Unsigned; SmartScreen will warn. Paid signing needs separate approval. |

## 3. Portable distribution (commit c3efd2c)

The package is the artifact `devicewatch-portable` from Actions run 46320268189 (kept for 30 days):

```
d6aff6aa0bea71895205e424495b0b0758c43087829623f4248c39074c59380f  DeviceWatch-0.9.0-c3efd2c-portable.zip
43b5465caf01ea3662d839c3a53ba0b92544b775dcf93156a6d6b495729d439f  DeviceWatch/DeviceWatch.exe
```

CI checks on the package:

- Product "DeviceWatch Dudu", file version 0.9.0.0.
- Subsystem 2 (GUI, no console).
- asInvoker manifest, with no elevation strings.
- Icon present.
- Expected files present, with no tests or local data.
- Checksum matches.
- Launching through the exe runs the synthetic smoke test (exit 0).
- An exe without its files exits 2 with a clear message.

## 4. Privacy and security assessment

- **Repository and artifacts:** no real inventory, names, IDs, serials, usernames, hostnames or paths. The
  public-source review passes on every push. All fixtures are synthetic or recorded public maker responses.
- **Recordings:**
  - Instance paths, serials, container IDs, MAC addresses, user and computer names, profile paths and owner names
    become per-tape tokens, which cannot be linked across tapes.
  - Credentials in query strings are removed.
  - A tape that would still contain a user name, profile path or credential header is refused before writing.
  - Search keeps result URLs only, and AI keeps parsed proposals only.
- **Network:**
  - Official-domain check before every request and every redirect, with a byte limit and a deadline.
  - Honest `DeviceWatch` user agent; no browser imitation. A 403 is reported, not worked around.
  - Third-party download and forum sites are rejected whoever proposes them.
- **AI:**
  - Off by default. Only public model labels and public page text are sent.
  - Page text is fenced as untrusted data, and the reply schema is a whitelist.
  - Nothing from AI is executed or fetched without an official-domain check.
  - AI output can never claim. Plain-http endpoints are allowed only on this PC.
  - A key is protected with DPAPI.
- **Learned rules:**
  - Patterns are generated by DeviceWatch from a version string (digits and literals only), with a shape check and a
    200 ms regex timeout.
  - No regex from the web or from AI runs.
- **Launcher:**
  - No elevation. It does not change execution policy on the PC: `-ExecutionPolicy Bypass` applies to its own
    process only, as the existing .cmd launcher does.
  - It does not bypass SmartScreen or antivirus.
  - The start-up log stays on the PC.
- **Unchanged guarantees:** nothing is installed, flashed or run, and no update policy is changed.

## 5. Known limitations and outstanding work

1. There is no real-PC recording yet. Recording one is optional (`tools/Record-DeviceWatchTape.ps1`) and would
   strengthen K6 and K7 beyond synthetic evidence.
2. Dell's support site refuses automated requests (HTTP 403), so Dell firmware remains *Unable to verify* in
   practice. Installed monitor firmware is not readable from Windows. Reading it through DDC/CI (VCP 0xC9) is
   possible, but how that value maps to Dell's version names is not established, so it was not implemented.
3. Learned knowledge, discovery, search and AI raise only *Possible* results. Coverage of confirmed results grows only
   through dedicated providers or reviewed compatibility rules. No compatibility rule has been reviewed yet.
4. Official product lookups (step 4) contain no verified entries.
5. Windows Update evidence on CI is not available, as in 0.6.
6. There is no UI for knowledge management (a tool script covers it). The "Wrong page" action still acts on the 0.6
   remembered-source registry.
7. The build is unsigned.

## 6. Decisions requested from GPT

1. Accept this development candidate for independent review against the frozen criteria.
2. Dell: accept *Unable to verify, with the official page linked* as the correct outcome while Dell refuses automated
   requests, or name an approved official alternative.
3. Whether to approve research into DDC/CI firmware reading (read-only) for monitors.
4. Whether the first reviewed compatibility rules should be added. Each needs its own review.
5. Code signing (paid) remains unapproved, and no approval is requested now.
