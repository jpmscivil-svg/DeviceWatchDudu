# Only run on a trusted branch, with an account that has confirmed the terms. No user inventory involved.
$ErrorActionPreference='Stop'
if(-not $env:DW_TAVILY_TEST_KEY -or $env:DW_TAVILY_TERMS_APPROVED -ne 'yes'){Write-Host 'SEARCH LIVE SKIPPED: key or terms approval absent';exit 0}
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\DeviceWatch.SearchTavily.psm1') -Force
$p=New-DWTavilySearchProvider -ApiKey $env:DW_TAVILY_TEST_KEY -TermsApproved -SessionLimit 1
$search=$p.Search;$hits=@(& $search 'RME Fireface UFX+ driver')
if(-not $hits.Count){throw 'Search returned no leads.'}
# Print aggregate result only. No credentials, queries from real inventory, or raw response bodies.
Write-Host ('SEARCH LIVE PASS: '+$hits.Count+' leads returned; downstream official-source verification still required.')
