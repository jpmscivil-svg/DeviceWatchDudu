# DeviceWatch architecture (accelerated programme, 0.9 development candidate)

DeviceWatch is a read-only Windows PowerShell 5.1 / WPF application. It reads what is installed, asks official
sources what is published, and shows a result per physical device. It never installs or flashes anything, and it
never changes Windows settings.

## 1. Pipeline

```mermaid
flowchart TD
    subgraph Inputs["External inputs: every one passes through the tape seam (Invoke-DWTapePoint)"]
        INV[Hardware and software inventory]
        WU[Windows Update search, isolated process]
        APPS[Installed companion apps]
        PLAT[Windows build and architecture]
        HTTP[Maker pages, APIs, Microsoft Update Catalog]
        SRCH[Optional web search]
        AI[Optional AI assistance]
    end
    INV --> MERGE[Merge Windows Update offers by exact hardware ID]
    WU --> MERGE
    MERGE --> HW[Hardware-stage providers: catalog, Samsung, ASUS BIOS, NVIDIA, RME]
    HW --> PHYS[Physical-stage providers]
    subgraph PHYS[Physical-stage providers, run per device card]
        P1[1 Dedicated maker providers: PreSonus, Elgato, Jabra, M-Audio, teVirtualMIDI, ASUS board]
        P1b[Dell monitor firmware: knowledge-driven]
        P2[Universal discovery engine]
    end
    P2 --> K[(Knowledge engine: built-in and learned)]
    P2 --> EV[Evidence engine: verdict policy]
    P1b --> P2
    PHYS --> GATE[Claim gate: Invoke-DWClaimGate]
    GATE --> CARDS[Physical device cards and groups]
    CARDS --> UI[WPF window, or Replay measurement]
```

## 2. Universal discovery (Workstream C)

```mermaid
flowchart LR
    A[Device not answered by a dedicated provider] --> M{Identify maker}
    M -->|USB/PCI vendor ID, monitor EDID code, driver manufacturer| KM[Maker record: domains, families, templates]
    M -->|unknown| U[Unable to verify]
    KM --> S2[2 Verified source, by reliability]
    S2 -->|no release| S3[3 Built-in page templates]
    S3 -->|no release| S4[4 Official product lookup]
    S4 -->|no release| S5[5 Official sitemaps and indexes]
    S5 -->|no release| S6[6 Optional web search, own key, maker-reported names only]
    S6 -->|no release| S7[7 Optional AI: proposes pages and readings]
    S2 & S3 & S4 & S5 & S6 & S7 --> F[Live fetch, every redirect checked against official domains]
    F --> R[Read: generic release facts, maker version convention, validated learned rules]
    R --> EV[Evidence record, then verdict]
    EV --> L[Remember the page and its reliability, never the release]
```

Every candidate page must be on an official domain of the identified maker and must not be a rejected source. It
must also name the exact model. Web search and AI only propose pages. DeviceWatch fetches and checks them itself.

## 3. Evidence and claims (Workstream F)

Each finding carries separate dimensions: source kind and URL, whether the source is official, identity, hardware IDs
and revision, Windows release, architecture, scope and scope match, installed and published versions with a
comparison, channel and date, board-specific or generic coverage, catalog conclusiveness, whether it was read live,
and conflicts. `Resolve-DWEvidenceVerdict` is the single policy:

| Source kind | Can it claim *Update available* or *Up to date*? |
|---|---|
| Dedicated provider, Windows Update, reviewed compatibility rule | Yes, when every dimension holds |
| Generic page, learned rule, web search, AI, cache, unverified domain | Never. At most *Possible* |

The B1 rule and the Windows Update "no offer" rule are encoded here. `Invoke-DWClaimGate` runs just before cards are
built. It lowers any row or finding whose evidence kind cannot claim, whatever code produced it.

## 4. Knowledge (Workstream D)

```mermaid
flowchart TD
    B[data/DeviceWatch.Knowledge.psd1: reviewed, versioned] --> Q[Resolve maker, domains, templates, conventions, rejected sources]
    LK[knowledge.json: learned, revisioned] --> Q
    LK --> G[knowledge.json.gen: last 10 revisions, used for rollback]
    LK --> BK[knowledge.json.bak]
    I[Investigation finds a reading] --> C[Candidate rule: anchor plus generated pattern]
    C --> V{Held-out positives and negatives all correct?}
    V -->|yes| ACT[Active]
    V -->|failed| REJ[Rejected, never proposed again]
    V -->|not enough examples| C
```

Learned rules are data, not code. Each one is an anchor plus a version pattern that DeviceWatch generates itself,
and no regular expression from a web page or an AI is ever executed. The knowledge store keeps methods (pages,
rules, reliability, history) but never release versions, so remembered information cannot appear as a live result.
Damaged files are recovered from the backup or a generation. Schema 1 migrates to schema 2, and its rules must
validate again. A file written by a newer schema is never overwritten. The tool `tools/DeviceWatch-Knowledge.ps1`
inspects, corrects, rolls back and forgets.

## 5. Record once, judge many times (Workstream B)

`Invoke-DWTapePoint` has three modes:

- **Off:** the live call runs unchanged.
- **Record:** values and failures are kept after sanitisation. A fail-closed privacy check runs before anything is
  written.
- **Replay:** nothing live runs. Recorded answers, recorded failures and injected faults (timeout, error, malformed,
  empty) are returned, and cancellation can be triggered after a fixed number of reads.

`Invoke-DeviceWatchTapeReplay` runs the production scan (`Get-DeviceWatchPhysicalScan -Online`) against a tape.
`Measure-DeviceWatchReplay` scores it against hand-written expected results using the frozen criteria.

## 6. AI assistance (Workstream E)

AI is optional and off by default. Providers are replaceable: local Ollama, any OpenAI-compatible endpoint, or a test
double. Page text is fenced as untrusted data with a random boundary. Replies are parsed against a fixed schema:
unknown fields are dropped and every value is checked. AI output is never executed. A proposed version must appear
on the official page next to the exact model, inside the quoted text, and even then the result is *Possible* at
most. Only public model labels and public page text are sent.

## 7. Packaging (Workstream H)

`DeviceWatch.exe` is a C# launcher compiled with the .NET Framework compiler that ships with Windows. It uses the GUI
subsystem (no console), an asInvoker manifest, an icon and version information. It starts the PowerShell
application from its own folder and reports start-up errors with a local log. `tools/Build-DeviceWatchPackage.ps1`
builds the portable zip and `SHA256SUMS.txt`, and CI builds and verifies both on every push. The build is unsigned.

## 8. Module map

| Module | Role |
|---|---|
| Tape, Replay | Record/replay seam, offline judging |
| Inventory, Core, Physical, PhysicalApp | Local inventory, Windows Update, scan orchestration, device cards |
| Providers, Makers, MakerEvidence, AsusInfMap | Dedicated providers from 0.6, unchanged in behaviour |
| ProviderPipeline | Ordered provider runner shared by the app and the replay |
| Knowledge (+ data psd1) | Built-in and learned knowledge |
| DiscoveryEngine, SourceMemory, SourceRegistry, Discovery, ReleaseFacts | Discovery, remembered sources, release extraction |
| Evidence | Verdict policy and claim gate |
| AI, SearchTavily | Optional assistance and search |
