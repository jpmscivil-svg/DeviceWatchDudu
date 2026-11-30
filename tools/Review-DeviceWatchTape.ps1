#requires -Version 5.1
# CLAUDE-AUTHORED (G44): privacy review of a local recording before it is ever shared.
# Recordings start private and unreviewed. Automatic sanitisation reduces what they hold but does not guarantee
# anonymity. Read the summary below; only then, if you are sure nothing private remains, mark it shareable:
#   .\Review-DeviceWatchTape.ps1 -Path <tape>                                    (summary only)
#   .\Review-DeviceWatchTape.ps1 -Path <tape> -ApproveDigest <digest> -IHaveReviewedEveryEntry
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Path, [string]$ApproveDigest = '', [switch]$IHaveReviewedEveryEntry)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.Tape.psm1')
$s = Get-DWTapeReviewSummary -Path $Path
'Review status: ' + $s.Review + ' (' + $s.Entries + ' recorded inputs)'
'Inputs: ' + ($s.Kinds -join ', ')
'Withheld (not recorded): ' + $(if ($s.Withheld.Count) { $s.Withheld -join '; ' } else { 'none' })
'Web hosts: ' + ($s.WebHosts -join ', ')
'Names kept (check every one):'; $s.NamesKept | ForEach-Object { '  ' + $_ }
'Digest: ' + $s.Digest
if ($ApproveDigest) { Approve-DWTapeForSharing -Path $Path -ExpectedDigest $ApproveDigest -IHaveReviewedEveryEntry:$IHaveReviewedEveryEntry; 'Marked reviewed for sharing. Any later change makes it unreviewed again.' }
