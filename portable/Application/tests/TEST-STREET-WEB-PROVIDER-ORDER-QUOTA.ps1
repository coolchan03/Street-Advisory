[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$PortableRoot=Split-Path -Parent $PackRoot
$env:STREET_ADVISORY_PORTABLE_ROOT=$PortableRoot
. (Join-Path $PackRoot 'lib\AtomicFiles.ps1')
. (Join-Path $PackRoot 'lib\SearXNGPortable.ps1')
. (Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1')
try {
    $stateRoot=Join-Path $PortableRoot 'StreetAdvisoryData'
    $providers=@(Get-StreetPortableWebProviderPortfolio -StateRoot $stateRoot)
    $ids=@($providers|ForEach-Object{[string]$_.Id})
    $expected=@('searxng-local','parallel-free','duckduckgo','exa','brave','tavily')
    # Optional adapters need not be installed. Preserve the certified relative
    # order of every available provider and require the local no-key baseline.
    $enabledExpected=@($expected|Where-Object{$_ -in $ids})
    if(@($ids).Count -lt 1 -or $ids[0] -cne 'searxng-local' -or ($ids -join '|') -ne ($enabledExpected -join '|')){throw ('Enabled provider order mismatch: '+($ids -join ' > '))}
    Write-Host ('[PASS] Provider order: '+($ids -join ' > '))
    $missingState=Join-Path $stateRoot ('missing-provider-status-'+[guid]::NewGuid().ToString('N'))
    $noCredentialIds=@(Get-StreetPortableWebProviderPortfolio -StateRoot $missingState|ForEach-Object{[string]$_.Id})
    $expectedNoCredential=@('searxng-local','parallel-free','duckduckgo')
    $enabledFree=@($expectedNoCredential|Where-Object{$_ -in $noCredentialIds})
    if(@($noCredentialIds).Count -lt 1 -or $noCredentialIds[0] -cne 'searxng-local' -or ($noCredentialIds -join '|') -ne ($enabledFree -join '|')){throw ('Unconfigured-provider fallback mismatch: '+($noCredentialIds -join ' > '))}
    Write-Host '[PASS] Unconfigured credentialed providers are omitted without breaking no-key search.'
    $webSource=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[Text.Encoding]::UTF8)
    if($webSource -notmatch '\$completedSearchQueries\s+-lt\s+3\s+-or\s+\$freshForReserve\s+-ge\s+\$minimumEvidenceSources'){throw 'Emergency-only credentialed-provider gate is missing.'}
    if($webSource -notmatch 'Invoke-StreetCredentialedSearchQuotaLedger\s+-ProviderId\s+\$providerId'){throw 'Credentialed rolling quota enforcement is missing from live search.'}
    Write-Host '[PASS] Credentialed providers remain emergency-only and quota-gated in live search.'

    $testRoot=Join-Path $stateRoot ('quota-test-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $testRoot -Force|Out-Null
    $oldPortable=[string]$env:STREET_ADVISORY_PORTABLE_ROOT
    try {
        $env:STREET_ADVISORY_PORTABLE_ROOT=$testRoot
        $syntheticState=Join-Path $testRoot 'StreetAdvisoryData'
        $path=Get-StreetCredentialedSearchUsagePath -StateRoot $syntheticState
        $base=[datetime]'2026-09-27T12:00:00Z'
        $entries=@()
        for($i=0;$i -lt 100;$i++){$entries+=[pscustomobject]@{provider='exa';atUtc=$base.AddMinutes($i).ToString('o');reservationId=('seed'+$i)}}
        Write-StreetJsonAtomic -Path $path -Object ([pscustomobject]@{schemaVersion=1;updatedAtUtc=$base.ToString('o');windowHours=24;limitPerProvider=100;entries=$entries}) -Depth 12 -Durable
        $blocked=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId exa -StateRoot $syntheticState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(2) -Reserve
        if([bool]$blocked.Allowed -or [int]$blocked.Used -ne 100){throw 'Exa request 101 was not blocked.'}
        Write-Host '[PASS] Exa request 101 is blocked in the rolling 24-hour window.'
        $brave=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId brave -StateRoot $syntheticState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(2) -Reserve
        if(-not[bool]$brave.Allowed -or [int]$brave.Used -ne 1){throw 'Brave independent quota bucket failed.'}
        Write-Host '[PASS] Brave has an independent 100-call bucket.'
        $reset=Invoke-StreetCredentialedSearchQuotaLedger -ProviderId exa -StateRoot $syntheticState -Limit 100 -WindowHours 24 -NowUtc $base.AddHours(26) -Reserve
        if(-not[bool]$reset.Allowed -or [int]$reset.Used -ne 1){throw 'Rolling-window expiry did not restore Exa capacity.'}
        Write-Host '[PASS] Rolling 24-hour expiry restores capacity.'
    } finally {
        $env:STREET_ADVISORY_PORTABLE_ROOT=$oldPortable
        if(Test-Path $testRoot){Remove-Item $testRoot -Recurse -Force -ErrorAction SilentlyContinue}
    }
    Write-Host '[PASS] WEB PROVIDER ORDER + QUOTA TEST COMPLETE.'
} finally {
    Remove-Item Env:STREET_ADVISORY_PORTABLE_ROOT -ErrorAction SilentlyContinue
}
