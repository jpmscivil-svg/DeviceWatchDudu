# DeviceWatch accelerated programme: frozen acceptance criteria

Frozen on 2026-11-29, before implementation testing began. The test gate `C-P000` pins this file's SHA-256
hash, so any change to these criteria fails CI. A change needs a new, separately reviewed version of this file.

## Definitions

- **Claim**: a card or component result of *Update available* (a confirmed update) or *Up to date* (confirmed current).
  *Possible update*, *Unable to verify*, *Not supported* and *Not connected* are not claims.
- **Reproducible evidence**: a recording (tape) or synthetic fixture held in the repository. Each one comes with
  expected results written independently of the code that produces the results (`expected.json`, hand-written or
  taken from the 0.6 manual checks).
- **Supported check**: a component whose maker, product and scope DeviceWatch knows a verification method for.
  That means a dedicated provider, a reviewed compatibility rule, or Windows Update for a Windows Update offer.
- **Determinate**: a supported check that ends as *Update available* or *Up to date*.
- **Independently verifiable**: the expected result for the check is known from evidence outside the pipeline under test.
- **External limitation**: a source that refused, throttled, timed out or broke during recording. These are counted
  and reported separately. They are never counted as product defects or as determinate results.

## Criteria (all measured by automated gates on Windows CI)

| # | Criterion | Target | Measured by |
|---|-----------|--------|-------------|
| K1 | False *Update available* claims | 0 | replay of every tape and fixture against expected results |
| K2 | False *Up to date* claims | 0 | same |
| K3 | Silent errors: an exception or failed source that leaves no reason on the affected card | 0 | replay fault-injection suite |
| K4 | Inventory accounting: every inventory row appears in exactly one card or one internal/withheld bucket | 100% | replay accounting check |
| K5 | Regression gates (Phase 1, GPT suites, UI smoke, benchmarks, isolation, replay) | 100% pass | CI |
| K6 | Detection of known updates in reproducible evidence | 100% | replay |
| K7 | Determinate coverage of independently verifiable supported checks, external limitations excluded | at least 95% | replay coverage report |
| K8 | Repeated searches for sources and extraction methods already learned, second run against first, in controlled replay | at least 80% fewer | knowledge replay test |
| K9 | With AI disabled: every K1–K7 result is unchanged from the AI-enabled run, and the AI-disabled suite passes | identical | AI on/off replay |
| K10 | External-source limitations reported separately, each with a reason | 100% | replay report |
| K11 | Learned rules: validated against held-out positive and negative examples before activation; a rule that fails is never activated | 100% | knowledge tests |
| K12 | Malformed, conflicting, injected or AI-only evidence never produces a claim | 0 claims | adversarial fixture suite |

## Invariants carried from 0.6

- B1: an ASUS "newest installed" result counts as *Up to date* only when the catalog evidence is conclusive
  (NotFound, Current or InstalledNewer). A Windows Update "no offer" never establishes currency.
- Generic page extraction, web search results and AI output can raise a result to *Possible update* at most.
- Cached or remembered release information is never shown as a live result. Remembered *methods* (pages and
  extraction rules) are re-read live every time.
- No browser imitation or bypassing of blocking. Nothing is installed or flashed, and no selected utility is run.
- Recordings are sanitised. They contain no credentials, no search-provider responses beyond result URLs, and no
  private identifiers.
