# Round 16: focused corrections G41–G45

- **Code under review:** `dev/gpt-0.7` at `dab5043`. This document was added in the next commit and changes
  documentation only.
- **Previous candidate:** `e698644` (Round 15). The G32–G40 corrections are kept, and their checks still pass.
- **Scope:** only G41–G45. There are no new features, no change to main, no owner export, no manual test and no paid
  service. 0.6 on main (`d2f8c86`) remains the stable release, and 0.9 remains a development preview.
- **Frozen criteria:** `docs/ACCEPTANCE-CRITERIA.md` is unchanged, and gate C-P000 still pins its hash. B1 is
  unchanged: the Makers diff against `d2f8c86` is still only the record/replay seam.

## Focused evidence

All results come from automated Windows CI (Windows PowerShell 5.1). Programme gate run 46379430678 reports 46 pass and 0 fail.

| Item | Change | Evidence |
|---|---|---|
| **G41** | If Check online cannot re-read what is installed, the affected rows become "Installed version not re-read" (Review/Unchecked). This applies when the inventory refresh fails (`LocalRefresh = Failed`) or the component is no longer present (`Missing`). The earlier result is kept only for reference (`Previous*`). Claim fields and provenance are removed. No item check runs against the stale version, and the claim gate refuses any claim on such a row. | **C-G41**, using GPT's scenario: the tape holds a Windows Update offer for a driver, and the Check online inventory read is then recorded as a failure. Result: the card is `CantCheck`, not `UpdateAvailable`, and the earlier offer title is kept for reference only. A missing component also gives `CantCheck`. Control: when the re-read succeeds and the version is unchanged, the offer is still shown (`UpdateAvailable`, `Fresh`). |
| **G42** | Strict replay acceptance now fails on any input the recording does not hold, even when the provider caught the resulting error. A scenario can allow such inputs only by declaring them (`-AllowUnrecorded` with `kind|key` patterns). The desk tape now records its three catalog lookups, as recorded failures. | **C-G42**: with one Jabra input removed, the strict measure fails and lists only Jabra inputs. The same replay passes only when the Jabra host is declared. **C-PR01**: the desk replay ends with 0 unrecorded, 0 exhausted and 0 unread. The cancellation and fault scenario (C-PR03) declares its allowance explicitly. |
| **G43** | K7 is measured per supported component or app check (`Verifiable` on a component). Card-level flags no longer count. The result reports `RegressionPass` (every regression check) separately from `CoverageStatus` (`Met` / `NotMet` / `NotMeasured`). It also lists unresolved verifiable checks. | **C-PR01**: K7 Met over 4 component/app checks. **C-G43**: one device has one confirmed check and one unresolved verifiable check. This gives 4/5 and `NotMet`, and the unresolved check is listed. **C-G34a**: with no verifiable checks the regression still passes and coverage is `NotMeasured`, not 100%. |
| **G44** | A name without positive provenance is never treated as public, so it is replaced with a token. Recordings start `unreviewed` and private. Only an explicit review makes a recording shareable (`tools/Review-DeviceWatchTape.ps1 -ApproveDigest <d> -IHaveReviewedEveryEntry`). The review shows entries, kinds, withheld items, kept names and web hosts, and it is bound to the content digest. Any later change voids it. An unreviewed tape is refused when it is read from inside a repository. The recorder wording no longer suggests that sanitising is a guarantee of anonymity. | **C-G44**: a tape starts not shareable. Approval without the switch is refused. Approval with the matching digest makes it shareable. A later edit voids the approval. An unreviewed tape copied into the repository is refused. **C-G32a**: a name with no provenance becomes `Device xxxxxx`, while maker-reported names and model IDs are kept. |
| **G45** | The bounded POST has one absolute deadline. It covers the request body, the response headers and every read of the response body. When the deadline passes, the request is aborted, and the response size cap is unchanged. | **C-G45**, GPT's fixture: a local server answers 1.5 s into a 3 s limit, then sends its body in 100-byte pieces every 0.4 s (about 16 s in total). The call is cut off after **3003 ms** with "did not finish answering within 3 s". C-G40b, from Round 15, still passes. |

## Gates, separated

| Group | Result |
|---|---|
| Synthetic and recorded-public regressions (all must pass) | **All pass at `dab5043`.** Test DeviceWatch run 46379430710 (core, GPT QA, physical, makers, publisher, Claude round 2, recorded makers, Phase 1). Programme gate 46/46. UI benchmark, WUA integration and the package workflow all pass. |
| Live public probes (informational, external sites) | Publisher evidence passes. The catalog live check runs separately. Dell still returns 403, which is an accepted limitation. |
| **Private acceptance replay (owner's 0.6 inventory, aggregate only)** | Run 46379430813. **All 290 per-record lines are identical to the 0.6 baseline run 46320222976.** There are 0 false claims and the same **4 known CI-only misses** (opaque records 21, 22, 32 and 277), caused by the Windows Update search not running on CI. The job fails by design, as the baseline job does. The G42/G43 measure applies to synthetic tape replays. The private replay keeps its frozen 0.6 acceptance logic, with provenance enforced. |

## Corrected portable candidate

The package was built from `dab5043` in Actions run 46379430938 (artifact `devicewatch-portable`, kept for 30 days):

```
8b8f49c255ef7d056d22127991567b05c12acce5f9424e713bbf9d033e0427df  DeviceWatch-0.9.0-dab5043-portable.zip
63d8f1d7a688779e1f39c4f5f91f866bfd632d5bf011eb54abfe7b4391ad9320  DeviceWatch/DeviceWatch.exe
```

The package run repeats the G39 checks: a second build is refused, a drive root is refused, no work folders are left
behind, and a file the caller left in place survives.

## Limitations (unchanged, stated plainly)

- **No real-PC recording exists.** Every replay result above comes from synthetic or recorded-public tapes, plus the
  aggregate replay of the owner's 0.6 export. Nothing here shows coverage on a live recording of the owner's PC.
- Sanitising a recording is automatic, but it does not guarantee anonymity. A recording can be shared only after the
  explicit review required by G44.
- Paid signing has not been used.
