#requires -Version 5.1
# CLAUDE-AUTHORED (Workstream H): builds the portable Windows distribution on a Windows machine or CI runner.
#   DeviceWatch.exe  native launcher (C#, .NET Framework 4.x compiler that ships with Windows), icon, version info,
#                    asInvoker manifest, GUI subsystem (no console)
#   DeviceWatch-<version>-portable.zip  the launcher plus the application files (no tests, no local data)
#   SHA256SUMS.txt   checksums of the zip and the executable
# Unsigned. Nothing here bypasses SmartScreen or antivirus; Windows may warn about an unsigned download.
[CmdletBinding()]
param([string]$OutDir = '', [string]$Version = '', [string]$Label = 'development', [string]$Commit = '')
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$repo = Split-Path -Parent $PSScriptRoot
# 0.10: the version comes from src\DeviceWatch.Version.psm1, the one place the app also reads it from.
$appVersion = [regex]::Match([IO.File]::ReadAllText((Join-Path $repo 'src\DeviceWatch.Version.psm1')), "AppVersion = '(\d+\.\d+\.\d+)'").Groups[1].Value
if (-not $appVersion) { throw 'The application version could not be read from src\DeviceWatch.Version.psm1.' }
if (-not $Version) { $Version = $appVersion }
if ($Version -ne $appVersion) { throw ('Package version ' + $Version + ' differs from the application version ' + $appVersion + '.') }
if ($Label -notmatch '^[a-z]{1,20}$') { throw 'The label must be lower-case letters (for example development or release).' }
if (-not $OutDir) { $OutDir = Join-Path $repo 'dist' }
if (-not $Commit) { $Commit = (& git -C $repo rev-parse HEAD 2>$null) }
$short = if ($Commit) { ([string]$Commit).Substring(0, [Math]::Min(7, ([string]$Commit).Length)) } else { 'local' }
$numeric = (($Version -split '[^0-9]+' | Where-Object { $_ } | Select-Object -First 3) + @('0', '0', '0') | Select-Object -First 3) -join '.'
$numeric += '.0'
# G39: never delete a caller-chosen folder. The build happens in a new, uniquely named work folder inside -OutDir;
# finished outputs are moved next to it only if nothing of that name exists there (no overwriting, no deleting).
$OutDir = [IO.Path]::GetFullPath($OutDir)
$root = [IO.Path]::GetPathRoot($OutDir)
if ($OutDir.TrimEnd('\') -eq $root.TrimEnd('\') -or $OutDir.TrimEnd('\') -ieq ([IO.Path]::GetFullPath($repo)).TrimEnd('\')) { throw 'Choose a dedicated output folder (not a drive root or the repository itself).' }
[void][IO.Directory]::CreateDirectory($OutDir)
$zipName = 'DeviceWatch-' + $Version + '-' + $short + '-portable.zip'
foreach ($final in @((Join-Path $OutDir 'DeviceWatch'), (Join-Path $OutDir $zipName), (Join-Path $OutDir 'SHA256SUMS.txt'))) { if (Test-Path -LiteralPath $final) { throw ('Refusing to overwrite an existing output: ' + $final + '. Choose an empty output folder.') } }
$work = Join-Path $OutDir ('.build-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$build = Join-Path $work 'build'; $stage = Join-Path $work 'DeviceWatch'
[void][IO.Directory]::CreateDirectory($build); [void][IO.Directory]::CreateDirectory($stage)

# ---- icon (drawn here; no binary files live in the repository) ----
Add-Type -AssemblyName System.Drawing
function New-DWIconImage([int]$s) {
    $bmp = New-Object Drawing.Bitmap $s, $s, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.Clear([Drawing.Color]::Transparent)
    $r = [Math]::Max(2, [int]($s * 0.22)); $path = New-Object Drawing.Drawing2D.GraphicsPath
    $w = $s - 1
    $path.AddArc(0, 0, 2 * $r, 2 * $r, 180, 90); $path.AddArc($w - 2 * $r, 0, 2 * $r, 2 * $r, 270, 90); $path.AddArc($w - 2 * $r, $w - 2 * $r, 2 * $r, 2 * $r, 0, 90); $path.AddArc(0, $w - 2 * $r, 2 * $r, 2 * $r, 90, 90); $path.CloseFigure()
    $brush = New-Object Drawing.Drawing2D.LinearGradientBrush ((New-Object Drawing.Point 0, 0), (New-Object Drawing.Point $s, $s), [Drawing.Color]::FromArgb(255, 31, 111, 235), [Drawing.Color]::FromArgb(255, 11, 46, 120))
    $g.FillPath($brush, $path)
    $pen = New-Object Drawing.Pen ([Drawing.Color]::White), ([Math]::Max(1.0, $s / 14.0))
    $g.DrawRectangle($pen, [float]($s * 0.2), [float]($s * 0.24), [float]($s * 0.6), [float]($s * 0.4))
    $g.DrawLine($pen, [float]($s * 0.38), [float]($s * 0.76), [float]($s * 0.62), [float]($s * 0.76))
    $g.DrawLine($pen, [float]($s * 0.5), [float]($s * 0.64), [float]($s * 0.5), [float]($s * 0.76))
    $check = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(255, 63, 220, 120)), ([Math]::Max(1.5, $s / 10.0))
    $check.StartCap = 'Round'; $check.EndCap = 'Round'
    $g.DrawLines($check, [Drawing.PointF[]]@((New-Object Drawing.PointF ([float]($s * 0.33)), ([float]($s * 0.45))), (New-Object Drawing.PointF ([float]($s * 0.46)), ([float]($s * 0.56))), (New-Object Drawing.PointF ([float]($s * 0.68)), ([float]($s * 0.34)))))
    $g.Dispose(); return $bmp
}
function Get-DWDib([Drawing.Bitmap]$bmp) {
    $s = $bmp.Width; $rect = New-Object Drawing.Rectangle 0, 0, $s, $s
    $data = $bmp.LockBits($rect, 'ReadOnly', ([Drawing.Imaging.PixelFormat]::Format32bppArgb))
    $px = New-Object byte[] ($s * $s * 4); [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $px, 0, $px.Length); $bmp.UnlockBits($data)
    $ms = New-Object IO.MemoryStream; $bw = New-Object IO.BinaryWriter $ms
    $mask = [int]([Math]::Ceiling($s / 32.0) * 4) * $s
    $bw.Write([int]40); $bw.Write([int]$s); $bw.Write([int]($s * 2)); $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int]0); $bw.Write([int]($s * $s * 4 + $mask)); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)
    for ($y = $s - 1; $y -ge 0; $y--) { $bw.Write($px, $y * $s * 4, $s * 4) }   # bottom-up BGRA
    $bw.Write((New-Object byte[] $mask)); $bw.Flush(); return , $ms.ToArray()
}
$images = @()
foreach ($s in @(16, 24, 32, 48)) { $b = New-DWIconImage $s; $images += , @($s, (Get-DWDib $b)); $b.Dispose() }
$big = New-DWIconImage 256; $pm = New-Object IO.MemoryStream; $big.Save($pm, [Drawing.Imaging.ImageFormat]::Png); $big.Dispose(); $images += , @(256, $pm.ToArray())
$ico = Join-Path $build 'DeviceWatch.ico'
$fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter $fs
$w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]$images.Count)
$offset = 6 + 16 * $images.Count
foreach ($im in $images) { $sz = [int]$im[0]; $bytes = [byte[]]$im[1]; $w.Write([byte]$(if ($sz -ge 256) { 0 } else { $sz })); $w.Write([byte]$(if ($sz -ge 256) { 0 } else { $sz })); $w.Write([byte]0); $w.Write([byte]0); $w.Write([int16]1); $w.Write([int16]32); $w.Write([int]$bytes.Length); $w.Write([int]$offset); $offset += $bytes.Length }
foreach ($im in $images) { $w.Write([byte[]]$im[1]) }
$w.Flush(); $fs.Dispose()

# ---- launcher ----
$display = if ($Label -eq 'release') { $Version + '+' + $short } else { $Version + '-' + $Label + '+' + $short }
$gen = Join-Path $build 'BuildInfo.Generated.cs'
[IO.File]::WriteAllText($gen, ('namespace DeviceWatchLauncher { internal static partial class BuildInfo { public const string NumericVersion = "' + $numeric + '"; public const string DisplayVersion = "' + $display + '"; } }'))
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$exe = Join-Path $stage 'DeviceWatch.exe'
& $csc /nologo /target:winexe /optimize+ /platform:anycpu ('/out:' + $exe) ('/win32icon:' + $ico) ('/win32manifest:' + (Join-Path $repo 'launcher\DeviceWatchLauncher.manifest')) /reference:System.Windows.Forms.dll (Join-Path $repo 'launcher\DeviceWatchLauncher.cs') $gen
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $exe)) { throw 'The launcher did not compile.' }

# ---- application files (exactly what the app needs; never tests, local data or generated results) ----
foreach ($f in @('Start-DeviceWatch.ps1', 'Start-DeviceWatch-Physical.ps1', 'Start-DeviceWatch.cmd', 'LICENSE', 'README.md', 'PRIVACY.md')) { Copy-Item -LiteralPath (Join-Path $repo $f) -Destination $stage }
foreach ($d in @('src', 'ui', 'data', 'docs')) { Copy-Item -LiteralPath (Join-Path $repo $d) -Destination (Join-Path $stage $d) -Recurse }
[void][IO.Directory]::CreateDirectory((Join-Path $stage 'tools'))
foreach ($t in @('Set-DeviceWatchSearchKey.ps1', 'Set-DeviceWatchAi.ps1', 'Record-DeviceWatchTape.ps1', 'Review-DeviceWatchTape.ps1', 'DeviceWatch-Knowledge.ps1')) { $src = Join-Path $repo ('tools\' + $t); if (-not (Test-Path $src)) { throw ('Packaged tool missing: ' + $t) }; Copy-Item -LiteralPath $src -Destination (Join-Path $stage 'tools') }
$readme = "DeviceWatch Dudu $Version ($Label, commit $short)`r`n`r`nRun DeviceWatch.exe from this folder. Keep the folder together: the program needs the files next to it.`r`nWindows may warn that the publisher is unknown, because this build is not code-signed. That is expected.`r`nDeviceWatch only reads: it never installs drivers, flashes firmware or changes Windows settings.`r`n"
[IO.File]::WriteAllText((Join-Path $stage 'READ-ME-FIRST.txt'), $readme)
# 0.10: what the window and the diagnostics show as the version (read by src\DeviceWatch.Version.psm1).
[IO.File]::WriteAllText((Join-Path $stage 'build-info.txt'), ($Version + '|' + $Label + '|' + $(if ($Commit -match '^[0-9a-f]{7,40}$') { $Commit } else { '0000000' })))

# ---- zip and checksums ----
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipWork = Join-Path $work $zipName
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipWork, [IO.Compression.CompressionLevel]::Optimal, $true)
# Move the finished outputs out of the work folder (fails rather than replace anything), then remove only our own work folder.
$zip = Join-Path $OutDir $zipName
[IO.File]::Move($zipWork, $zip)
[IO.Directory]::Move($stage, (Join-Path $OutDir 'DeviceWatch'))
$stage = Join-Path $OutDir 'DeviceWatch'; $exe = Join-Path $stage 'DeviceWatch.exe'
if ((Split-Path -Leaf $work) -match '^\.build-[0-9a-f]{32}$' -and (Split-Path -Parent $work) -eq $OutDir) { Remove-Item -LiteralPath $work -Recurse -Force }
$sum = foreach ($f in @($zip, $exe)) { (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLowerInvariant() + '  ' + $(if ($f -eq $exe) { 'DeviceWatch/DeviceWatch.exe' } else { Split-Path -Leaf $f }) }
$sums = Join-Path $OutDir 'SHA256SUMS.txt'
$fs2 = [IO.File]::Open($sums, [IO.FileMode]::CreateNew); try { $b = [Text.Encoding]::ASCII.GetBytes((($sum -join "`n") + "`n")); $fs2.Write($b, 0, $b.Length) } finally { $fs2.Dispose() }
Write-Output ('PACKAGE ' + $zip)
Write-Output ('PACKAGE exe ' + $exe + ' version ' + $numeric + ' (' + $display + ')')
$sum | ForEach-Object { Write-Output ('SHA256 ' + $_) }
