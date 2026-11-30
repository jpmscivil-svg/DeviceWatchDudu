#requires -Version 5.1
# CLAUDE-AUTHORED (G44): privacy review of a local recording before it is ever shared.
# Recordings start private and unreviewed. Automatic sanitisation reduces what they hold but does not guarantee
# anonymity. The summary below is only an aid: it does NOT replace inspecting every recorded entry. Open the recording
# itself (it is plain JSON) and read every entry and field; only then, if you are sure nothing private remains, mark it:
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
'Digest: ' + $s.Digest + '  (covers the whole recording except these approval fields)'
''
'This summary does not replace reviewing the recording itself. Before approving, open the file and inspect every'
'recorded entry and every other field. Approve only if nothing in it identifies this PC, its user or its location.'
if ($ApproveDigest) { Approve-DWTapeForSharing -Path $Path -ExpectedDigest $ApproveDigest -IHaveReviewedEveryEntry:$IHaveReviewedEveryEntry; 'Marked reviewed for sharing. Any later change makes it unreviewed again.' }
