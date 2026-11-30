# DeviceWatch Dudu 0.9

0.9 completes the accelerated programme (the 0.7, 0.8 and 0.9 scope in one release). It replaces 0.6 as the stable
release. The approved 0.6 outcomes are preserved: on the private aggregate acceptance replay, all 290 per-record
results are identical to the 0.6 baseline, with zero false claims.

## Run

Unzip `DeviceWatch-0.9.0-<commit>-portable.zip` and run `DeviceWatch.exe` from the unzipped folder. Keep the folder
together. Check the download against `SHA256SUMS.txt`. DeviceWatch only reads. It never installs drivers, flashes
firmware, runs selected utilities or changes Windows settings.

## Known limitations

- **Unsigned executable.** `DeviceWatch.exe` is not code-signed, so Windows SmartScreen may warn that the publisher is
  unknown. Paid signing was deliberately not used.
- **External sources.** Results depend on public maker sites and the Microsoft Update Catalog. A source can be
  unavailable, change its pages or block automated reads; Dell support pages currently return HTTP 403. In those
  cases DeviceWatch reports the source as not checked and does not make a claim.
- **No real-PC tape validation.** The record and replay checks were validated only with synthetic and recorded-public
  tapes, plus the aggregate replay of the owner's 0.6 export. No recording of a real PC has been made, so the replay
  coverage figures do not show tested coverage on a real machine.
- **Recordings stay private until reviewed.** Sanitising a recording reduces what it holds but does not guarantee
  anonymity. Before a recording is shared, someone must inspect every recorded entry and field, not only the summary
  from `tools\Review-DeviceWatchTape.ps1`. Approval is bound to the whole document, and any later change cancels it.
