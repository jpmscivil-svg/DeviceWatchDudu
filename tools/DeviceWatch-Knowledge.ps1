#requires -Version 5.1
# CLAUDE-AUTHORED (Workstream D): inspect, correct and forget what DeviceWatch has learned on this PC.
#   .\DeviceWatch-Knowledge.ps1                      summary (built-in version, learned rules, makers, sources, history)
#   .\DeviceWatch-Knowledge.ps1 -Disable <rule id>   stop using one learned reading rule
#   .\DeviceWatch-Knowledge.ps1 -Forget <rule id>    forget one learned rule
#   .\DeviceWatch-Knowledge.ps1 -ForgetMaker <id>    forget a learned maker, its domains, rules and sources
#   .\DeviceWatch-Knowledge.ps1 -Undo                go back to the previous revision
#   .\DeviceWatch-Knowledge.ps1 -ForgetAll           forget everything learned (built-in knowledge stays)
[CmdletBinding()]
param([string]$Disable = '', [string]$Enable = '', [string]$Forget = '', [string]$ForgetMaker = '', [switch]$Undo, [switch]$ForgetAll)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.Knowledge.psm1')
if ($Disable) { Set-DeviceWatchKnowledgeRule -Id $Disable -Status Disabled }
if ($Enable) { Set-DeviceWatchKnowledgeRule -Id $Enable -Status Active }
if ($Forget) { Remove-DeviceWatchKnowledge -RuleId $Forget }
if ($ForgetMaker) { Remove-DeviceWatchKnowledge -MakerId $ForgetMaker }
if ($Undo) { Undo-DeviceWatchKnowledge | Out-Null }
if ($ForgetAll) { Remove-DeviceWatchKnowledge -All }
$k = Get-DeviceWatchKnowledge
'Built-in knowledge ' + $k.BuiltinVersion + ' (' + $k.BuiltinMakers + ' makers); learned revision ' + $k.LearnedRevision
if ($k.Notice) { $k.Notice }
'Rules:'; $k.Rules | Format-Table -AutoSize | Out-String -Width 200
'Makers:'; $k.Makers | Format-Table -AutoSize | Out-String -Width 200
'Sources:'; $k.Sources | Format-Table -AutoSize | Out-String -Width 200
'Recent changes:'; $k.History | Format-Table -AutoSize | Out-String -Width 200
