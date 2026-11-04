[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$PortableRoot=Split-Path -Parent $PackRoot
$oldPortableRoot=[string]$env:STREET_ADVISORY_PORTABLE_ROOT
$env:STREET_ADVISORY_PORTABLE_ROOT=$PortableRoot
. (Join-Path $PackRoot 'lib\AtomicFiles.ps1')
. (Join-Path $PackRoot 'lib\SearXNGPortable.ps1')
. (Join-Path $PackRoot 'lib\ReleaseProfile.ps1')
. (Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1')
try {
    $releasePolicy=Get-StreetAdvisoryReleaseProfile
    if([int]$releasePolicy.WebSearchCredentialedRescueMaxQueriesPerProvider -ne 1){throw 'Per-question credentialed rescue limit is not 1.'}
    if([int]$releasePolicy.WebSearchCredentialedRollingLimitPerProvider -ne 100){throw 'Rolling credentialed limit is not 100.'}
    if([int]$releasePolicy.WebSearchCredentialedRollingWindowHours -ne 24){throw 'Rolling credentialed window is not 24 hours.'}
    Write-Host '[PASS] Release policy = one rescue/provider/question + 100/provider/rolling-24h.'
    $stateRoot=Join-Path $PortableRoot 'StreetAdvisoryData'
    $ids=@(Get-StreetPortableWebProviderPortfolio -StateRoot $stateRoot|ForEach-Object{[string]$_.Id})
    $expected=@('searxng-local','parallel-free','duckduckgo','exa','brave','tavily')
    $expectedEnabled=@($expected|Where-Object{$_ -in $ids})
    if(@($ids).Count -lt 1 -or $ids[0] -cne 'searxng-local' -or ($ids -join '|') -ne ($expectedEnabled -join '|')){throw ('Enabled provider order mismatch: '+($ids -join ','))}
    Write-Host ('[PASS] Provider order: '+($ids -join ' > '))
    $webSource=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[Text.Encoding]::UTF8)
    if(-not $webSource.Contains('if($completedSearchQueries -lt 3 -or $freshForReserve -ge $minimumEvidenceSources)')){throw 'Credentialed providers are no longer held behind the free-provider rescue gate.'}
    if(-not $webSource.Contains('Invoke-StreetCredentialedSearchQuotaLedger -ProviderId $providerId -StateRoot $streetStateRoot')){throw 'Credentialed rolling quota reservation is not wired into web research.'}
    Write-Host '[PASS] Credentialed providers remain emergency-only and quota-reserved before requests.'
    $scratch=Join-Path $stateRoot ('test-scratch\provider-policy-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $scratch -Force|Out-Null
    $env:STREET_ADVISORY_PORTABLE_ROOT=$scratch
    $testState=Join-Path $scratch 'state'
    $usagePath=Get-StreetCredentialedSearchUsagePath -StateRoot $testState
    $base=[datetime]'2026-09-27T12:00:00Z';$entries=@()
    for($i=0;$i -lt 100;$i++){$entries+=[pscustomobject]@{provider='exa';atUtc=$base.AddMinutes($i).ToString('o');reservationId=('seed'+$i)}}
    $seed=[pscustomobject]@{schemaVersion=1;updatedAtUtc=$base.ToString('o');windowHours=24;limitPerProvider=100;entries=$entries}
    Write-StreetJsonAtomic -Path $usagePath -Object $seed -Depth 12 -Durable
    $blocked=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId exa -StateRoot $testState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(2) -Reserve
    if($blocked.Allowed -or [int]$blocked.Used -ne 100){throw 'Exa call 101 was not blocked.'}
    $brave=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId brave -StateRoot $testState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(2) -Reserve
    if(-not$brave.Allowed -or [int]$brave.Used -ne 1){throw 'Independent Brave quota failed.'}
    $reset=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId exa -StateRoot $testState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(26) -Reserve
    if(-not$reset.Allowed -or [int]$reset.Used -ne 1){throw 'Rolling 24-hour expiry failed.'}
    Write-Host '[PASS] 100-call block, independent provider buckets, and rolling expiry verified.'
    Write-Host '[PASS] STREET WEB PROVIDER POLICY TEST COMPLETE.'
} finally {
    if([string]::IsNullOrWhiteSpace($oldPortableRoot)){Remove-Item Env:STREET_ADVISORY_PORTABLE_ROOT -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_PORTABLE_ROOT=$oldPortableRoot}
    if($scratch -and (Test-Path -LiteralPath $scratch -PathType Container)){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue}
}
