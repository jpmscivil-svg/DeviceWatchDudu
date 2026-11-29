#requires -Version 5.1
# CLAUDE-AUTHORED research probe (approved: read-only DDC/CI research). NOT part of the app, not packaged, never run
# by DeviceWatch. It only READS one MCCS value, VCP 0xC9 ("display firmware level"), from each connected monitor that
# answers DDC/CI. It sends no "set" command of any kind.
# The value is the monitor's own firmware level as the monitor reports it. It is NOT the maker's firmware package
# version (Dell names packages like M3T105); no published mapping between the two exists, so the two must never be
# compared. See docs/RESEARCH-DDC-CI.md. Output contains monitor descriptions only (no serial numbers).
[CmdletBinding()] param()
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
if (-not ('DeviceWatchResearch.Ddc' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
namespace DeviceWatchResearch {
  public static class Ddc {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct PHYSICAL_MONITOR { public IntPtr hPhysicalMonitor; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string szPhysicalMonitorDescription; }
    delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdc, IntPtr rect, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonitorEnumProc cb, IntPtr data);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, out uint count);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, uint count, [Out] PHYSICAL_MONITOR[] monitors);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr hMonitor, byte code, out uint type, out uint current, out uint maximum);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool DestroyPhysicalMonitors(uint count, PHYSICAL_MONITOR[] monitors);
    public static List<string> ReadFirmwareLevel() {
      var lines = new List<string>(); var handles = new List<IntPtr>();
      EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (h, dc, r, d) => { handles.Add(h); return true; }, IntPtr.Zero);
      foreach (var h in handles) {
        uint n; if (!GetNumberOfPhysicalMonitorsFromHMONITOR(h, out n) || n == 0) { lines.Add("display: no DDC/CI physical monitor"); continue; }
        var pm = new PHYSICAL_MONITOR[n];
        if (!GetPhysicalMonitorsFromHMONITOR(h, n, pm)) { lines.Add("display: physical monitor not available"); continue; }
        try {
          foreach (var m in pm) {
            uint t, cur, max;
            if (GetVCPFeatureAndVCPFeatureReply(m.hPhysicalMonitor, 0xC9, out t, out cur, out max))
              lines.Add(m.szPhysicalMonitorDescription + ": VCP C9 = 0x" + cur.ToString("X4") + " (reported level " + ((cur >> 8) & 0xFF) + "." + (cur & 0xFF) + "; not a maker package version)");
            else lines.Add(m.szPhysicalMonitorDescription + ": VCP C9 not answered (DDC/CI off, or not supported)");
          }
        } finally { DestroyPhysicalMonitors(n, pm); }
      }
      return lines;
    }
  }
}
'@
}
$lines = [DeviceWatchResearch.Ddc]::ReadFirmwareLevel()
if (-not $lines.Count) { 'No monitors were enumerated.' } else { $lines }
