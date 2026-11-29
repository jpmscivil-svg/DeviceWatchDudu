#requires -Version 5.1
# CLAUDE-AUTHORED (Workstream E): optional AI assistance settings. DeviceWatch works fully without AI.
#   Local model:   .\Set-DeviceWatchAi.ps1 -Provider ollama -Model llama3.1            (model already installed in Ollama)
#   Other service: .\Set-DeviceWatchAi.ps1 -Provider openai-compatible -Endpoint https://... -Model name -AcceptTerms
#   Turn it off:   .\Set-DeviceWatchAi.ps1 -Off
# A key, if needed, is asked for here, protected with Windows DPAPI for this Windows user, and only ever sent to the
# endpoint you chose. Only public model names and public maker page text are sent; nothing from your PC.
[CmdletBinding()]
param([ValidateSet('ollama', 'openai-compatible')][string]$Provider = 'ollama', [string]$Endpoint = '', [string]$Model = '', [switch]$AcceptTerms, [switch]$Off)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version 2.0
$dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DeviceWatch'; [void][IO.Directory]::CreateDirectory($dir)
$path = Join-Path $dir 'ai-settings.json'
if ($Off) { if (Test-Path $path) { Remove-Item -LiteralPath $path -Force }; Write-Output 'AI assistance is off.'; return }
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.AI.psm1')
if (-not $Endpoint) { $Endpoint = if ($Provider -eq 'ollama') { 'http://127.0.0.1:11434' } else { throw 'Give -Endpoint for an OpenAI-compatible service.' } }
if (-not $Model) { throw 'Give -Model (the name of a model you already have).' }
if ($Provider -eq 'ollama' -and -not (Test-DWAiEndpoint $Endpoint -LocalOnly)) { throw 'Ollama must run on this PC.' }
if ($Provider -eq 'openai-compatible' -and -not (Test-DWAiEndpoint $Endpoint)) { throw 'Use https (plain http only on this PC).' }
$protected = ''
if ($Provider -eq 'openai-compatible') {
    if (-not $AcceptTerms) { throw 'Read the service''s terms first, then run again with -AcceptTerms.' }
    $sec = Read-Host -AsSecureString 'API key (leave empty if the service needs none)'
    if ($sec.Length) { $protected = ConvertFrom-SecureString $sec }
}
$o = [ordered]@{ schemaVersion = 1; Enabled = $true; Provider = $Provider; Endpoint = $Endpoint; Model = $Model; ProtectedKey = $protected; TermsAccepted = [bool]$AcceptTerms }
[IO.File]::WriteAllText($path, ([pscustomobject]$o | ConvertTo-Json))
Write-Output ('AI assistance set to ' + $Provider + ' (' + $Model + '). It can only add "possible update" leads; it never confirms results.')
