#requires -Version 5.1
# CLAUDE-AUTHORED gate for the accelerated programme (docs/ACCEPTANCE-CRITERIA.md). Offline and synthetic only:
# every device, page and answer here is invented or a public recorded response; nothing comes from a real PC.
param([string]$RepoRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)), [string]$Only = '')
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$script:n = 0; $script:fail = 0
function Check([string]$Id, [bool]$Ok, [string]$What) { $script:n++; if ($Ok) { Write-Output ('PASS ' + $Id + ' ' + $What) } else { $script:fail++; Write-Output ('FAIL ' + $Id + ' ' + $What) } }
function Section([string]$Name) { return (-not $Only -or $Name -match $Only) }
$tmpRoot = Join-Path ([IO.Path]::GetTempPath()) ('dwprog-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tmpRoot)
$env:DEVICEWATCH_DATA_ROOT = Join-Path $tmpRoot 'data'   # nothing in this gate touches the runner's own DeviceWatch data
Import-Module (Join-Path $RepoRoot 'src\DeviceWatch.Tape.psm1') -Force

# ---- C-P000: the acceptance criteria are frozen ----
$crit = [IO.File]::ReadAllText((Join-Path $RepoRoot 'docs\ACCEPTANCE-CRITERIA.md')) -replace "`r`n", "`n"
$sha = [Security.Cryptography.SHA256]::Create()
$hash = -join ($sha.ComputeHash((New-Object Text.UTF8Encoding $false).GetBytes($crit)) | ForEach-Object { $_.ToString('x2') })
Check 'C-P000' ($hash -eq '9d599db1b91ebee561555b57704d4f7e846afd032c16e7c82742bca8edbae30a') ('Acceptance criteria are frozen (sha256 ' + $hash.Substring(0, 12) + ')')

if (Section 'tape') {
    # ---- B: sanitiser ----
    $st = @{ Salt = (New-DWTapeSalt) }
    $who = if ($env:USERNAME) { $env:USERNAME } else { 'exampleuser' }
    $row = [pscustomobject]@{ Name = "Sam's headphones"; InstanceId = 'USB\VID_1234&PID_5678\5&2A3B4C5D&0&1'; PrivateHardwareIds = @('USB\VID_1234&PID_5678&REV_0100'); SerialNumber = 'SN-00042-XYZ'
        ContainerId = '{4f1c2b3a-1111-2222-3333-444455556666}'; PhysicalKey = ('ab' * 32); Other = ('ab' * 32); Path = ('C:\Users\' + $who + '\AppData\Local\x.log'); Note = ('owner ' + $who + ' at C:\Users\' + $who); Mac = 'BTHENUM\{0000110b-0000-1000-8000-00805f9b34fb}_VID&0001_PID&0002\7&1A2B3C4D&0&C8D9D2AABBCC_C00000000'; Version = '10.0.26100.1' }
    $p = Protect-DWTapeValue $st $row
    $flat = $p | ConvertTo-Json -Depth 5 -Compress
    Check 'C-PB01' ($flat -notmatch [regex]::Escape($who) -and $flat -notmatch 'Sam' -and $flat -notmatch '5&2A3B4C5D' -and $flat -notmatch 'SN-00042' -and $flat -notmatch '4f1c2b3a' -and $flat -notmatch 'C8D9D2AABBCC' -and $p.PrivateHardwareIds[0] -eq 'USB\VID_1234&PID_5678&REV_0100' -and @($p.PrivateHardwareIds).Count -eq 1 -and $p.InstanceId -match '^tok-' -and $p.PhysicalKey -cmatch '^[0-9a-f]{64}$' -and $p.PhysicalKey -ne $row.PhysicalKey -and $p.PhysicalKey -eq $p.Other -and $p.Version -eq '10.0.26100.1' -and $p.Name -eq "<owner>'s headphones") ('Recording sanitiser removes instance paths, serials, container IDs, MAC addresses, user names, paths and owner names; keeps model IDs, versions and grouping (' + $flat.Length + ' chars)')
    $k = Protect-DWTapeKey 'https://api.example.test/v1/x?model=AB12&api_key=secret123&token=t0k'
    Check 'C-PB02' ($k -eq 'https://api.example.test/v1/x?model=AB12&api_key=<removed>&token=<removed>') ('Credentials never reach a recording key (' + $k + ')')

    # ---- B: record, then replay without running anything live ----
    $tape = Join-Path $tmpRoot 'round.tape'
    Start-DWTapeRecording -Path $tape -Note 'gate'
    $v1 = Invoke-DWTapePoint -Kind 'inventory' -Key 'all' -Live { param($a) [pscustomobject]@{ Items = @([pscustomobject]@{ Name = 'Widget'; InstalledVersion = '1.2'; PrivateHardwareIds = @('USB\VID_AAAA&PID_0001') }); SystemModel = 'Example PC' } }
    $v2 = Invoke-DWTapePoint -Kind 'http' -Key 'https://maker.example.test/downloads' -Live { param($a) '<html>Widget driver 1.3</html>' }
    $timedOut = $false; try { Invoke-DWTapePoint -Kind 'http' -Key 'https://slow.example.test/' -Live { param($a) throw (New-Object TimeoutException 'The operation has timed out.') } | Out-Null } catch { $timedOut = $true }
    $v3 = Invoke-DWTapePoint -Kind 'installed-apps' -Key 'Widget App' -Live { param($a) @([pscustomobject]@{ Name = 'Widget App'; Version = '2.0' }, [pscustomobject]@{ Name = 'Widget App'; Version = '2.0' }) }
    $sum = Stop-DWTape
    $script:liveRan = $false
    Start-DWTapeReplay -Path $tape -ProgressState @{ CancelRequested = $false }
    $r1 = Invoke-DWTapePoint -Kind 'inventory' -Key 'all' -Live { param($a) $script:liveRan = $true; 'live' }
    $r2 = Invoke-DWTapePoint -Kind 'http' -Key 'https://maker.example.test/downloads' -Live { param($a) $script:liveRan = $true; 'live' }
    $rt = ''; try { Invoke-DWTapePoint -Kind 'http' -Key 'https://slow.example.test/' -Live { param($a) $script:liveRan = $true } | Out-Null } catch { $rt = $_.Exception.GetType().Name }
    $r3 = @(Invoke-DWTapePoint -Kind 'installed-apps' -Key 'Widget App' -Live { param($a) $script:liveRan = $true })
    $ru = ''; try { Invoke-DWTapePoint -Kind 'http' -Key 'https://never.example.test/' -Live { param($a) $script:liveRan = $true } | Out-Null } catch { $ru = $_.Exception.Message }
    $rs = Stop-DWTape
    Check 'C-PB03' ($timedOut -and $sum.Entries -eq 4 -and -not $script:liveRan -and $r1.Items[0].Name -eq 'Widget' -and @($r1.Items[0].PrivateHardwareIds).Count -eq 1 -and $r2 -eq '<html>Widget driver 1.3</html>' -and $rt -eq 'TimeoutException' -and $r3.Count -eq 2 -and $r3[1].Version -eq '2.0' -and $ru -match 'Not in the recording' -and @($rs.Unrecorded).Count -eq 1) ('Record once, replay offline: values, array shapes and recorded timeouts come back; nothing live runs; unrecorded requests fail visibly (' + $rt + '; ' + @($rs.Unrecorded).Count + ' unrecorded)')

    # ---- B: injected faults and deterministic cancellation ----
    $ps = @{ CancelRequested = $false }
    Start-DWTapeReplay -Path $tape -ProgressState $ps -CancelAfterReads 2 -Faults @{ 'http|https://maker.example.test/downloads' = 'Malformed'; 'installed-apps|*' = 'Empty' }
    $f1 = Invoke-DWTapePoint -Kind 'inventory' -Key 'all' -Live { param($a) }
    $cancelAfterOne = [bool]$ps.CancelRequested
    $f2 = Invoke-DWTapePoint -Kind 'http' -Key 'https://maker.example.test/downloads' -Live { param($a) }
    $f3 = @(Invoke-DWTapePoint -Kind 'installed-apps' -Key 'Widget App' -Live { param($a) })
    $fs = Stop-DWTape
    Check 'C-PB04' (-not $cancelAfterOne -and $ps.CancelRequested -and $f1.SystemModel -eq 'Example PC' -and $f2 -match '\{\{' -and $f2 -ne $r2 -and $f3.Count -eq 0 -and @($fs.Faults).Count -eq 2) ('Fault injection (malformed page, empty answer) and cancellation after a fixed number of reads are deterministic (' + (@($fs.Faults) -join ', ') + ')')

    # ---- B: a recording that would leak is never written ----
    $leak = Join-Path $tmpRoot 'leak.tape'
    Start-DWTapeRecording -Path $leak
    Invoke-DWTapePoint -Kind 'http' -Key 'https://maker.example.test/x' -Live { param($a) ('<p>C:\Users\' + $who + '\Desktop</p>') } | Out-Null
    $refused = $false; try { Stop-DWTape | Out-Null } catch { $refused = $_.Exception.Message -match 'not written' }
    Check 'C-PB05' ($refused -and -not (Test-Path $leak)) 'A recording that would contain a user name or profile path is refused, fail-closed'
}

Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ('CLAUDE PROGRAMME: pass=' + ($script:n - $script:fail) + ' fail=' + $script:fail)
if ($script:fail) { exit 1 }
