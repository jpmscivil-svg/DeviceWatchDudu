#requires -Version 5.1
# Review the actual Git index, not a directory listing that might miss staged files.
[CmdletBinding()]
param([switch]$CheckCommit)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$files = @(& git -C $repo ls-files --cached)
if ($LASTEXITCODE -ne 0 -or $files.Count -eq 0) { throw 'Stage the intended source files before running this review.' }
$failures = New-Object 'System.Collections.Generic.List[string]'
$privateValues = @([Environment]::GetFolderPath('UserProfile'), [string]$env:USERNAME, [string]$env:COMPUTERNAME) |
    Where-Object { $_ -and $_.Length -ge 5 }
foreach ($file in $files) {
    if ($file -match '(^|/)(\.git|\.vs|artifacts|bin|obj|logs?|reports?|cache|scan-results|node_modules)(/|$)' -or
        $file -match '(^|/)(\.env($|\.)|preferences\.json$|identity\.key(\..*)?$)' -or
        $file -match '\.(png|jpg|jpeg|zip|exe|dll|pdb|log|csv|db|sqlite|etl|dmp|key|json|tape)$') {
        $failures.Add($file + ': generated or private file')
        continue
    }
    $content = (@(& git -C $repo show (':' + $file)) -join [Environment]::NewLine)
    if ($LASTEXITCODE -ne 0) { throw 'A staged source file could not be inspected.' }
    foreach ($value in $privateValues) {
        if ($content.IndexOf($value, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $failures.Add($file + ': local identity or path')
            break
        }
    }
    if ($content -match '(?i)\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}|AKIA[0-9A-Z]{16})\b' -or
        $content -match '-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----') {
        $failures.Add($file + ': possible credential')
    }
}
if ($CheckCommit) {
    $identity = @(& git -C $repo log -1 '--format=%an%n%ae%n%cn%n%ce')
    if ($LASTEXITCODE -ne 0 -or $identity.Count -ne 4 -or
        $identity[0] -ne 'DeviceWatch contributors' -or $identity[2] -ne 'DeviceWatch contributors' -or
        $identity[1] -ne 'devicewatch@users.noreply.github.com' -or $identity[3] -ne 'devicewatch@users.noreply.github.com') {
        $failures.Add('commit: generic project author/committer required')
    }
}
if ($failures.Count -gt 0) {
    # Never print matching content or sensitive values.
    foreach ($failure in $failures) { Write-Output ('REVIEW: ' + $failure) }
    throw 'Public source review failed. Resolve the listed files before publishing.'
}
Write-Output ('PASS: public source review - ' + $files.Count + ' staged files; no detected local identity, generated results or credentials.')
