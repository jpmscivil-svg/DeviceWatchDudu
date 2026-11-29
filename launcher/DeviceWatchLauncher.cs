// CLAUDE-AUTHORED native launcher for DeviceWatch Dudu (Workstream H).
// It starts the existing Windows PowerShell 5.1 application from the same folder, with no console window and no
// elevation (the manifest asks for asInvoker). It never changes execution policy settings on the PC: -ExecutionPolicy
// Bypass applies to the one PowerShell process it starts, exactly as the existing Start-DeviceWatch.cmd does.
// Startup errors are shown in a dialog with the path of a local log; nothing is sent anywhere.
// Unsigned for personal use (code signing needs separate approval).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("DeviceWatch Dudu")]
[assembly: AssemblyDescription("Checks drivers, firmware and maker utilities for updates (read-only).")]
[assembly: AssemblyCompany("DeviceWatch contributors")]
[assembly: AssemblyProduct("DeviceWatch Dudu")]
[assembly: AssemblyCopyright("DeviceWatch contributors. MIT License.")]
[assembly: AssemblyVersion(DeviceWatchLauncher.BuildInfo.NumericVersion)]
[assembly: AssemblyFileVersion(DeviceWatchLauncher.BuildInfo.NumericVersion)]
[assembly: AssemblyInformationalVersion(DeviceWatchLauncher.BuildInfo.DisplayVersion)]

namespace DeviceWatchLauncher
{
    internal static partial class BuildInfo { }

    internal static class Program
    {
        private const string Title = "DeviceWatch Dudu";

        [STAThread]
        private static int Main(string[] args)
        {
            bool selfTest = Array.IndexOf(args, "--self-test") >= 0;
            try
            {
                string dir = AppDomain.CurrentDomain.BaseDirectory;
                string script = Path.Combine(dir, "Start-DeviceWatch.ps1");
                if (!File.Exists(script) || !Directory.Exists(Path.Combine(dir, "src")))
                {
                    return Fail(selfTest, 2, "DeviceWatch's files are missing next to DeviceWatch.exe.\n\nExtract the whole folder from the zip file (not just the .exe) and run DeviceWatch.exe from there.", null);
                }
                string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
                if (!File.Exists(ps))
                {
                    return Fail(selfTest, 3, "Windows PowerShell 5.1 was not found on this PC. DeviceWatch needs the Windows PowerShell that comes with Windows 10 and 11.", null);
                }
                string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"DeviceWatch\logs");
                Directory.CreateDirectory(logDir);
                string log = Path.Combine(logDir, "startup.log");
                if (File.Exists(log)) { File.Delete(log); }
                string mode = selfTest ? "-PhysicalSmokeTest" : "-PhysicalPreview";
                // Any terminating error before or while the window opens is written to the local log, then the process exits 1.
                string command = "& { try { & '" + Quote(script) + "' " + mode + " } catch { ($_ | Out-String) | Set-Content -LiteralPath '" + Quote(log) + "' -Encoding UTF8; exit 1 } }";
                var psi = new ProcessStartInfo(ps, "-NoLogo -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand " + Convert.ToBase64String(Encoding.Unicode.GetBytes(command)));
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.WorkingDirectory = dir;
                using (Process p = Process.Start(psi))
                {
                    if (selfTest)
                    {
                        if (!p.WaitForExit(300000)) { try { p.Kill(); } catch { } return 4; }
                        return p.ExitCode;
                    }
                    // Wait briefly: a start-up failure ends the process quickly; a running app keeps it alive.
                    // (No log means the app already showed its own message before exiting.)
                    if (p.WaitForExit(20000) && p.ExitCode != 0 && File.Exists(log))
                    {
                        string detail = File.Exists(log) ? File.ReadAllText(log) : "";
                        if (detail.Length > 900) { detail = detail.Substring(0, 900) + "..."; }
                        return Fail(false, 5, "DeviceWatch could not start.\n\n" + detail + "\n\nDetails were saved to:\n" + log, log);
                    }
                }
                return 0;
            }
            catch (Exception e)
            {
                return Fail(selfTest, 6, "DeviceWatch could not start: " + e.Message, null);
            }
        }

        private static string Quote(string s) { return s.Replace("'", "''"); }

        private static int Fail(bool selfTest, int code, string message, string log)
        {
            if (!selfTest) { MessageBox.Show(message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error); }
            return code;
        }
    }
}
