# Research note: reading monitor firmware over DDC/CI (read-only)

GPT approved read-only research in Round 14. Nothing here is wired into DeviceWatch, and no app behaviour changes.

## What can be read

- Windows can read MCCS values from a monitor that has DDC/CI turned on. It uses `dxva2.dll`
  (`GetPhysicalMonitorsFromHMONITOR`, then `GetVCPFeatureAndVCPFeatureReply`). The research probe
  `tools/claude/Probe-MonitorVcp.ps1` reads one value, VCP 0xC9 "display firmware level". It only calls the *get*
  function, never a *set* function.
- MCCS defines 0xC9 as read-only. How its two bytes are encoded is left to the maker. The probe shows the raw value
  and a "high.low" reading, and labels it as the monitor-reported level.

## What it is not

- It is **not** the maker's firmware package version. Dell names its packages like `M3T105` (platform letters plus a
  revision). No mapping between the 0xC9 value and Dell's package names is published, and neither CI nor this
  research has hardware to establish one.
- So the two values must never be compared. A future feature could show "Monitor reports firmware level X (DDC/CI)" as
  a separate local fact. It must never use that value to decide that a published Dell package is newer or current.

## Known limits

- DDC/CI is often off by default. Some docks, KVMs and adapters do not pass it through, and some laptops' built-in
  panels do not answer.
- GitHub runners have no monitors. CI can only check that the probe compiles and runs when no monitor is present.
  The probe has not been run against real hardware, and the owner has not been asked to run it.

## Status

Research only. The probe is not packaged and not documented for users. Turning this into a feature needs separate
approval and a reviewed mapping per maker, if such a mapping ever becomes available.
