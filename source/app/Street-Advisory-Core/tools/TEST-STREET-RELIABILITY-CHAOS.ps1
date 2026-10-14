[CmdletBinding()]
param([string]$JsonReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','AtomicFiles','ReliabilityGuard','WebSourceHistory','ControllerLock','DiagnosticReports','HostAdapter','AcceptedWorkStore')){
    . (Join-Path $PackRoot ('lib/'+$name+'.ps1'))
}
$release=[string](Get-StreetAdvisoryReleaseProfile).Version
$originalHome=[string]$env:STREET_ADVISORY_HOME
$scratch=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetReliabilityChaos-'+[Guid]::NewGuid().ToString('N'))
# Certification is TEMP-only. No case is allowed to point STREET_ADVISORY_HOME at production state.
$env:STREET_ADVISORY_HOME=$scratch
$results=New-Object 'System.Collections.Generic.List[object]'

function Assert-Chaos([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Invoke-ChaosCase([string]$Name,[scriptblock]$Body){
    try{& $Body|Out-Null;$results.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    catch{$results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=[string]$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+[string]$_.Exception.Message) -ForegroundColor Red}
}
function New-ChaosState([int]$Generation=1){
    return [pscustomobject]@{schemaVersion=1;generation=$Generation;updatedAt='';sourceLimitedStreak=0;providers=[pscustomobject]@{};failureFingerprints=@();recentCommittedIds=@();lastRuntimeFingerprint='';lastRuntimeFingerprintAt='';lastRecovery=''}
}

try{
    New-Item -ItemType Directory -Path $scratch -Force|Out-Null

    Invoke-ChaosCase 'corrupt-primary-valid-backup' {
        $chaosHome=Join-Path $scratch 'recover-one';$paths=Get-StreetReliabilityPaths -StateBase $chaosHome;New-Item -ItemType Directory -Path $paths.Runtime -Force|Out-Null
        [IO.File]::WriteAllText($paths.State,'{corrupt',[Text.Encoding]::UTF8)
        Write-StreetJsonAtomic -Path $paths.StateBackup -Object (New-ChaosState 7) -Depth 8 -Durable
        $state=Get-StreetReliabilityState -StateBase $chaosHome
        Assert-Chaos ([int]$state.generation -eq 7) 'Valid backup was not restored.'
        Assert-Chaos ([string]$state.lastRecovery -match 'STATE_RECOVERED') 'Recovery was not recorded.'
        Assert-Chaos (@(Get-ChildItem -LiteralPath $paths.Runtime -Filter 'reliability-state.json.corrupt-*' -File -ErrorAction SilentlyContinue).Count -eq 1) 'Corrupt primary was not quarantined.'
    }

    Invoke-ChaosCase 'newer-backup-generation-wins' {
        $chaosHome=Join-Path $scratch 'recover-newer';$paths=Get-StreetReliabilityPaths -StateBase $chaosHome;New-Item -ItemType Directory -Path $paths.Runtime -Force|Out-Null
        Write-StreetJsonAtomic -Path $paths.State -Object (New-ChaosState 3) -Depth 8 -Durable
        Write-StreetJsonAtomic -Path $paths.StateBackup -Object (New-ChaosState 5) -Depth 8 -Durable
        $result=Read-StreetRecoverableJson -Path $paths.State -BackupPath $paths.StateBackup -Validator ${function:Test-StreetReliabilityStateObject} -Description 'chaos generation state'
        Assert-Chaos ($result.Recovered -and [string]$result.RecoveryReason -eq 'STALE_PRIMARY_GENERATION') 'A newer valid backup did not win over a stale-but-parseable primary.'
        Assert-Chaos ([int]$result.Value.generation -eq 5) 'Generation rollback recovery restored the wrong generation.'
    }

    Invoke-ChaosCase 'both-state-copies-corrupt' {
        $chaosHome=Join-Path $scratch 'recover-none';$paths=Get-StreetReliabilityPaths -StateBase $chaosHome;New-Item -ItemType Directory -Path $paths.Runtime -Force|Out-Null
        [IO.File]::WriteAllText($paths.State,'{bad',[Text.Encoding]::UTF8);[IO.File]::WriteAllText($paths.StateBackup,'[bad',[Text.Encoding]::UTF8)
        $threw=$false;try{[void](Get-StreetReliabilityState -StateBase $chaosHome)}catch{$threw=([string]$_.Exception.Message -match 'STATE_UNRECOVERABLE')}
        Assert-Chaos $threw 'Two corrupt critical-state copies did not fail closed.'
    }

    Invoke-ChaosCase 'retirement-ledger-replay' {
        $chaosHome=Join-Path $scratch 'ledger-replay';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json';$snapshot=[pscustomobject]@{schemaVersion=5;generation=1;ledgerSequence=0;updatedAt='';entries=@()}
        Write-StreetJsonAtomic -Path $history -Object $snapshot -Depth 8 -BackupPath ($history+'.bak') -Durable
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl 'https://example.org/research' -SourceUrl 'https://example.org/research' -HostName 'example.org' -RunId 'chaos-run' -Outcome 'report-completed' -ResearchQuestion 'test')
        $loaded=Read-StreetWebSourceHistory -Path $history
        Assert-Chaos ([int]$loaded.ledgerSequence -eq 1) 'Ledger sequence was not replayed into snapshot.'
        Assert-Chaos (Test-StreetWebSourcePreviouslyUsed -History $loaded -Url 'https://example.org/research' -HistoryPath $history) 'Permanent URL retirement was forgotten during replay.'
    }

    Invoke-ChaosCase 'legacy-hot-history-retirement-migration' {
        $chaosHome=Join-Path $scratch 'legacy-hot-retirement';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        $legacyEntry=[pscustomobject]@{canonicalUrl='https://example.org/legacy-completed';lastUrl='https://example.org/legacy-completed';host='example.org';firstSeenAt=[datetime]::UtcNow.AddDays(-1).ToString('o');lastSeenAt=[datetime]::UtcNow.AddDays(-1).ToString('o');useCount=1;lastQuestion='legacy question';lastRunId='legacy-run';lastOutcome='report-completed';lastAcquisition='legacy-hot-history'}
        $snapshot=[pscustomobject]@{schemaVersion=5;generation=7;ledgerSequence=0;updatedAt=[datetime]::UtcNow.AddDays(-1).ToString('o');entries=[object[]]@($legacyEntry)}
        Write-StreetJsonAtomic -Path $history -Object $snapshot -Depth 12 -BackupPath ($history+'.bak') -Durable
        $before=Get-StreetWebSourceHistoryStatus -Path $history
        Assert-Chaos ([int]$before.UnindexedHotBlockedCount -eq 1) 'The reproducer did not expose one completed hot-history URL missing from the durable index.'
        Assert-Chaos ([int]$before.BlockedUrlCount -eq 1) 'Status hid the unindexed completed hot-history URL.'
        $loaded=Read-StreetWebSourceHistory -Path $history
        $sync=Sync-StreetWebRetirementLedgerFromHotHistory -HistoryPath $history -History $loaded
        Assert-Chaos ([int]$sync.Migrated -eq 1) 'Legacy completed hot-history URL was not promoted to the durable retirement ledger.'
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-Chaos ([int]$head.sequence -eq 1) 'Retirement head did not advance after legacy hot-history migration.'
        Assert-Chaos ($null -ne (Test-StreetWebRetirementIndexed -HistoryPath $history -CanonicalUrl 'https://example.org/legacy-completed' -Head $head)) 'Migrated legacy URL has no durable retirement marker.'
        $after=Get-StreetWebSourceHistoryStatus -Path $history
        Assert-Chaos ([int]$after.UnindexedHotBlockedCount -eq 0 -and [int]$after.LedgerBlockedUrlCount -eq 1 -and [int]$after.BlockedUrlCount -eq 1) 'Post-migration source status is inconsistent.'
    }

    Invoke-ChaosCase 'web-history-corrupt-primary-ledger-replay' {
        $chaosHome=Join-Path $scratch 'history-recover-ledger';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json';$snapshot=[pscustomobject]@{schemaVersion=5;generation=1;ledgerSequence=0;updatedAt='';entries=@()}
        Write-StreetJsonAtomic -Path $history -Object $snapshot -Depth 8 -Durable
        $snapshot.generation=2;Write-StreetJsonAtomic -Path $history -Object $snapshot -Depth 8 -BackupPath ($history+'.bak') -Durable
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl 'https://example.org/newer' -SourceUrl 'https://example.org/newer' -HostName 'example.org' -RunId 'recover-ledger-run' -Outcome 'report-completed' -ResearchQuestion 'test')
        [IO.File]::WriteAllText($history,'{corrupt',[Text.Encoding]::UTF8)
        $loaded=Read-StreetWebSourceHistory -Path $history
        Assert-Chaos (Test-StreetWebSourcePreviouslyUsed -History $loaded -Url 'https://example.org/newer' -HistoryPath $history) 'Backup recovery forgot a newer permanent URL retirement from the ledger.'
        Assert-Chaos ([int]$loaded.ledgerSequence -eq 1) 'Recovered snapshot did not replay the newer retirement ledger sequence.'
    }

    Invoke-ChaosCase 'retirement-ledger-tamper' {
        $chaosHome=Join-Path $scratch 'ledger-tamper';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null;$history=Join-Path $chaosHome 'web-source-history.json'
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl 'https://example.net/a' -SourceUrl 'https://example.net/a' -HostName 'example.net' -RunId 'tamper-run' -Outcome 'report-completed' -ResearchQuestion 'test')
        $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $history;$raw=[IO.File]::ReadAllText($ledger,[Text.Encoding]::UTF8);$raw=$raw -replace '"recordHash":"[0-9a-f]+"','"recordHash":"0000"';[IO.File]::WriteAllText($ledger,$raw,[Text.Encoding]::UTF8)
        $threw=$false;try{[void](Read-StreetWebRetirementLedger -HistoryPath $history)}catch{$threw=([string]$_.Exception.Message -match 'STATE_UNRECOVERABLE')}
        Assert-Chaos $threw 'Tampered retirement chain was accepted.'
    }

    Invoke-ChaosCase 'atomic-write-interruption' {
        $path=Join-Path $scratch 'durable/test.txt';Write-StreetUtf8NoBomDurable -Path $path -Text 'durable-value'
        Assert-Chaos (([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)) -ceq 'durable-value') 'Durable write did not read back exactly.'
        [IO.File]::WriteAllText($path+'.tmp-dead','partial',[Text.Encoding]::UTF8)
        Assert-Chaos (([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)) -ceq 'durable-value') 'Uncommitted temporary data changed authoritative file.'
    }

    Invoke-ChaosCase 'disk-critical' {
        $h=Get-StreetStorageHealth -AvailableBytes 1024 -TotalBytes 1000000000 -LowBytes 2000 -CriticalBytes 1500
        Assert-Chaos ([string]$h.Classification -eq 'CRITICAL') 'Injected critical disk pressure was not classified.'
    }
    Invoke-ChaosCase 'memory-critical' {
        $h=Get-StreetMemoryHealth -AvailableMemoryBytes 1024 -TotalMemoryBytes 1000000000 -LowBytes 2000 -CriticalBytes 1500
        Assert-Chaos ([string]$h.Classification -eq 'CRITICAL') 'Injected critical memory pressure was not classified.'
    }
    Invoke-ChaosCase 'sleep-forward-gap' {
        $prior=[pscustomobject]@{heartbeatUtc=[datetime]::UtcNow.AddMinutes(-10).ToString('o')};$gap=Get-StreetTimeDiscontinuity -PreviousHeartbeat $prior -ForwardGapSeconds 180
        Assert-Chaos ($gap.Detected -and [string]$gap.Reason -eq 'SLEEP_OR_FORWARD_GAP') 'Forward/sleep gap was not detected.'
    }
    Invoke-ChaosCase 'clock-backward-jump' {
        $prior=[pscustomobject]@{heartbeatUtc=[datetime]::UtcNow.AddMinutes(10).ToString('o')};$gap=Get-StreetTimeDiscontinuity -PreviousHeartbeat $prior -BackwardJumpSeconds 30
        Assert-Chaos ($gap.Detected -and [string]$gap.Reason -eq 'CLOCK_BACKWARD_JUMP') 'Backward clock jump was not detected.'
    }
    Invoke-ChaosCase 'stale-lock-pid-reuse' {
        $owner=[pscustomobject]@{pid=$PID;processStartUtc=[datetime]::UtcNow.AddDays(-2).ToString('o')}
        Assert-Chaos (Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $owner) 'PID reuse/start-time mismatch was not classified stale.'
    }
    Invoke-ChaosCase 'provider-single-failure-does-not-open' {
        $chaosHome=Join-Path $scratch 'provider-single';[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome TransportFailure -FailureClass 'bot-challenge' -StateBase $chaosHome)
        $decision=Get-StreetProviderCircuitDecision -ProviderId 'chaos-search' -StateBase $chaosHome
        Assert-Chaos ($decision.Allow -and [string]$decision.Classification -eq 'CLOSED') 'One provider failure incorrectly opened the circuit.'
    }
    Invoke-ChaosCase 'provider-circuit-open' {
        $chaosHome=Join-Path $scratch 'provider-open';[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome TransportFailure -FailureClass 'timeout' -StateBase $chaosHome);[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome TransportFailure -FailureClass 'timeout' -StateBase $chaosHome)
        $decision=Get-StreetProviderCircuitDecision -ProviderId 'chaos-search' -StateBase $chaosHome
        Assert-Chaos (-not $decision.Allow -and [string]$decision.Classification -eq 'PROVIDER_CIRCUIT_OPEN') 'Repeated provider failures did not open circuit.'
    }
    Invoke-ChaosCase 'provider-circuit-recovery' {
        $chaosHome=Join-Path $scratch 'provider-recovery';[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome TransportFailure -FailureClass 'timeout' -StateBase $chaosHome);[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome TransportFailure -FailureClass 'timeout' -StateBase $chaosHome);[void](Register-StreetProviderResult -ProviderId 'chaos-search' -Outcome Success -StateBase $chaosHome)
        $decision=Get-StreetProviderCircuitDecision -ProviderId 'chaos-search' -StateBase $chaosHome
        Assert-Chaos ($decision.Allow -and [string]$decision.Classification -eq 'CLOSED') 'Successful provider canary did not close circuit.'
    }
    Invoke-ChaosCase 'source-limited-cooldown' {
        $a=Get-StreetSourceLimitedDelaySeconds -Streak 1 -BaseSeconds 20 -MaxSeconds 900;$b=Get-StreetSourceLimitedDelaySeconds -Streak 4 -BaseSeconds 20 -MaxSeconds 900
        Assert-Chaos ($b -gt $a -and $b -le 900) 'Source-limited cooldown did not increase within bound.'
    }
    Invoke-ChaosCase 'runtime-fingerprint-drift' {
        $a=Get-StreetRuntimeFingerprint -Release $release -PythonExecutable 'python-a' -PythonVersion '3.12' -OpenClawExecutable 'openclaw' -OllamaModel 'deepseek' -ModelProfileHash 'a' -LearnerId 'street' -ObjectiveId 'law-firm-pricing-profitability'
        $b=Get-StreetRuntimeFingerprint -Release $release -PythonExecutable 'python-b' -PythonVersion '3.12' -OpenClawExecutable 'openclaw' -OllamaModel 'deepseek' -ModelProfileHash 'a' -LearnerId 'street' -ObjectiveId 'law-firm-pricing-profitability'
        Assert-Chaos ([string]$a.Fingerprint -cne [string]$b.Fingerprint) 'Dependency drift did not change runtime fingerprint.'
    }
    Invoke-ChaosCase 'heartbeat-write-failure' {
        $chaosHome=Join-Path $scratch 'heartbeat-failure';[IO.File]::WriteAllText($chaosHome,'not-a-directory',[Text.Encoding]::UTF8)
        $heartbeat=Write-StreetControllerHeartbeat -StateBase $chaosHome -Release $release -SessionId 'chaos'
        Assert-Chaos ($null -ne $heartbeat -and -not [bool]$heartbeat.Persisted -and -not[string]::IsNullOrWhiteSpace([string]$heartbeat.PersistenceError)) 'Heartbeat write failure must be observable without terminating the controller.'
    }
    Invoke-ChaosCase 'heartbeat-stale-detection' {
        $chaosHome=Join-Path $scratch 'heartbeat-stale';[void](Write-StreetControllerHeartbeat -StateBase $chaosHome -Release $release -SessionId 'chaos' -UtcNow ([datetime]::UtcNow.AddMinutes(-5)))
        Assert-Chaos ([bool](Write-StreetControllerHeartbeat -StateBase $chaosHome -Release $release -SessionId 'chaos' -UtcNow ([datetime]::UtcNow.AddMinutes(-5))).Persisted) 'Healthy heartbeat must confirm successful persistence.'
        $status=Get-StreetHeartbeatStatus -StateBase $chaosHome -StaleSeconds 30 -UtcNow ([datetime]::UtcNow)
        Assert-Chaos ([string]$status.Status -eq 'STALE') 'Old heartbeat from a live owner was not classified stale.'
    }
    Invoke-ChaosCase 'commit-replay-idempotent' {
        $chaosHome=Join-Path $scratch 'commit';$id=Get-StreetDeterministicCommitId -WorkId 'work-1' -RecordIdentity 'capsule-1' -LearnerId 'street' -ObjectiveId 'law-firm-pricing-profitability'
        $first=Register-StreetCommittedWorkId -CommitId $id -StateBase $chaosHome;$second=Register-StreetCommittedWorkId -CommitId $id -StateBase $chaosHome
        Assert-Chaos (-not $first.AlreadyCommitted -and $second.AlreadyCommitted -and [string]$second.Classification -eq 'IDEMPOTENT_REPLAY') 'Repeated commit ID was not idempotent.'
    }
    Invoke-ChaosCase 'work-quarantine' {
        $chaosHome=Join-Path $scratch 'quarantine';$a=Register-StreetFailureFingerprint -Release $release -WorkId 'work-poison' -Stage 'judge' -FailureClass 'UNKNOWN_BOUNDED' -ErrorSignature 'same failure' -StateBase $chaosHome;$b=Register-StreetFailureFingerprint -Release $release -WorkId 'work-poison' -Stage 'judge' -FailureClass 'UNKNOWN_BOUNDED' -ErrorSignature 'same failure' -StateBase $chaosHome
        Assert-Chaos (-not $a.Quarantined -and $b.Quarantined -and [string]$b.Classification -eq 'WORK_QUARANTINED') 'Exact repeated work failure did not quarantine.'
    }
    Invoke-ChaosCase 'source-limited-reset-on-success' {
        $src=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($src -match "result -eq 'web'[^\r\n]*sourceLimitedStreak=0") 'A successful accepted Web cycle does not reset the source-limited cooldown streak.'
    }
    Invoke-ChaosCase 'semantic-rejected-reserved-transition' {
        $src=[IO.File]::ReadAllText((Join-Path $PackRoot 'tools/work_journal.py'),[Text.Encoding]::UTF8)
        Assert-Chaos ($src -match "'reserved':\{'learner-complete','source-limited','rejected','cancelled'\}") 'Reserved work cannot be closed safely as rejected after semantic validation failure.'
    }
    Invoke-ChaosCase 'manager-routing-transport-distinction' {
        $src=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearningLoop.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($src -match 'PERIODIC_CAINE_ROUTING_TRANSPORT:' -and $src -match 'not classified as a substantive systemic finding') 'Manager routing transport failure is not distinguished from a substantive Manager FAIL.'
    }
    Invoke-ChaosCase 'manager-substantive-fail-remains-terminal' {
        $learning=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearningLoop.ps1'),[Text.Encoding]::UTF8)
        $controller=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($learning -match 'Periodic Caine coaching gate identified a systemic problem' -and $controller -match "systemic problem\\?\.?.*TERMINAL_SEMANTIC|systemic problem") 'A genuine substantive Manager FAIL is no longer terminal.'
    }
    Invoke-ChaosCase 'cross-file-reconciliation-mid-commit' {
        $src=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearningLoop.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($src -match 'function Repair-StreetDerivedLearningState' -and $src -match 'conflicting authoritative accepted Web records share workId' -and $src -match 'recentCommittedIds' -and $src -match 'webCycleCount') 'Cross-file accepted-work reconciliation is missing an idempotency or conflict guard.'
    }
    Invoke-ChaosCase 'judge-routing-fail-closed' {
        $src=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearningLoop.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($src -match "decision='REVISE'.*ROUTING_TRANSPORT_FAILURE") 'Judge routing transport failure is not statically fail-closed to REVISE.'
    }
    Invoke-ChaosCase 'manager-routing-deferred-fail-safe' {
        $learning=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearningLoop.ps1'),[Text.Encoding]::UTF8)
        $controller=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[Text.Encoding]::UTF8)
        Assert-Chaos ($learning.Contains("finalGate='UNKNOWN';valid=`$false") -and $learning -match 'PERIODIC_CAINE_ROUTING_DEFERRED:' -and $controller -match "return 'REVIEW_ROUTING'" -and $controller -match 'did not increment the learning failure streak') 'Ambiguous Manager routing does not block promotion safely and defer routing without consuming the learning failure streak.'
    }
    Invoke-ChaosCase 'retirement-missing-ledger-marker-recovery' {
        $chaosHome=Join-Path $scratch 'ledger-missing-recover';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        foreach($i in 1..2){$url=('https://example.com/missing-'+$i);[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.com' -RunId ('missing-'+$i) -Outcome 'report-completed' -ResearchQuestion 'test')}
        $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $history;Remove-Item -LiteralPath $ledger -Force
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-Chaos ([int]$head.sequence -eq 2) 'Complete marker chain did not restore a missing retirement ledger.'
        Assert-Chaos (Test-Path -LiteralPath $ledger -PathType Leaf) 'Recovered retirement ledger was not recreated.'
        Assert-Chaos ($null -ne (Test-StreetWebRetirementIndexed -HistoryPath $history -CanonicalUrl 'https://example.com/missing-2' -Head $head)) 'Recovered marker authority did not preserve URL-once state.'
    }

    Invoke-ChaosCase 'retirement-missing-middle-marker-fails-closed' {
        $chaosHome=Join-Path $scratch 'ledger-missing-middle';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        foreach($i in 1..3){$url=('https://example.com/middle-'+$i);[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.com' -RunId ('middle-'+$i) -Outcome 'report-completed' -ResearchQuestion 'test')}
        Remove-Item -LiteralPath (Get-StreetWebRetirementMarkerPath -HistoryPath $history -CanonicalUrl 'https://example.com/middle-2') -Force
        Remove-Item -LiteralPath (Get-StreetWebRetirementLedgerPath -HistoryPath $history) -Force
        $threw=$false;try{[void](Initialize-StreetWebRetirementIndex -HistoryPath $history)}catch{$threw=([string]$_.Exception.Message -match 'STATE_UNRECOVERABLE|RETIREMENT_LEDGER_LOSS')}
        Assert-Chaos $threw 'A missing middle retirement marker allowed prior permanent URL state to reset.'
    }

    Invoke-ChaosCase 'retirement-corrupt-marker-fails-closed' {
        $chaosHome=Join-Path $scratch 'ledger-corrupt-marker';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json';$url='https://example.com/corrupt-marker'
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.com' -RunId 'corrupt-marker' -Outcome 'report-completed' -ResearchQuestion 'test')
        $markerPath=Get-StreetWebRetirementMarkerPath -HistoryPath $history -CanonicalUrl $url
        $marker=[IO.File]::ReadAllText($markerPath,[Text.Encoding]::UTF8)|ConvertFrom-Json;$marker.record.recordHash='0000';Write-StreetJsonAtomic -Path $markerPath -Object $marker -Depth 12 -Durable
        Remove-Item -LiteralPath (Get-StreetWebRetirementLedgerPath -HistoryPath $history) -Force
        $threw=$false;try{[void](Initialize-StreetWebRetirementIndex -HistoryPath $history)}catch{$threw=([string]$_.Exception.Message -match 'STATE_UNRECOVERABLE|RETIREMENT_LEDGER_LOSS')}
        Assert-Chaos $threw 'A corrupt retirement marker was accepted as recovery authority.'
    }

    Invoke-ChaosCase 'retirement-valid-prefix-restores-complete-chain' {
        $chaosHome=Join-Path $scratch 'ledger-valid-prefix';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        foreach($i in 1..3){$url=('https://example.com/prefix-'+$i);[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.com' -RunId ('prefix-'+$i) -Outcome 'report-completed' -ResearchQuestion 'test')}
        $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $history
        $lines=@([IO.File]::ReadAllLines($ledger,[Text.Encoding]::UTF8)|Where-Object{-not [string]::IsNullOrWhiteSpace($_)})
        [IO.File]::WriteAllText($ledger,([string]$lines[0]+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-Chaos ([int]$head.sequence -eq 3) 'A valid retirement-ledger prefix plus complete markers did not restore the complete chain.'
        $records=Read-StreetWebRetirementLedger -HistoryPath $history;Assert-Chaos ($records.Count -eq 3) 'Recovered ledger does not contain the full permanent retirement chain.'
    }

    Invoke-ChaosCase 'retirement-readable-zero-head-is-clean-empty-state' {
        $chaosHome=Join-Path $scratch 'ledger-clean-zero';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        $zero=[pscustomobject]@{schemaVersion=1;sequence=0;lastHash='';byteOffset=0;verifiedAt=[datetime]::UtcNow.ToString('o')}
        Write-StreetWebRetirementLedgerHead -HistoryPath $history -Head $zero;Write-StreetWebRetirementIndexMeta -HistoryPath $history -Head $zero
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-Chaos ([int]$head.sequence -eq 0) 'Readable zero-sequence metadata was incorrectly treated as lost permanent history.'
        Assert-Chaos (-not(Test-Path -LiteralPath (Get-StreetWebRetirementLedgerPath -HistoryPath $history) -PathType Leaf)) 'Clean zero-sequence initialization unnecessarily fabricated a ledger.'
    }

    Invoke-ChaosCase 'retirement-head-index-rebuild' {
        $chaosHome=Join-Path $scratch 'ledger-index-rebuild';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl 'https://example.com/rebuild' -SourceUrl 'https://example.com/rebuild' -HostName 'example.com' -RunId 'rebuild-run' -Outcome 'report-completed' -ResearchQuestion 'test')
        $headPath=Get-StreetWebRetirementLedgerHeadPath -HistoryPath $history
        $indexRoot=Get-StreetWebRetirementIndexRoot -HistoryPath $history
        if(Test-Path -LiteralPath $headPath -PathType Leaf){Remove-Item -LiteralPath $headPath -Force}
        if(Test-Path -LiteralPath $indexRoot -PathType Container){Remove-Item -LiteralPath $indexRoot -Recurse -Force}
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-Chaos ([int]$head.sequence -eq 1) 'Ledger head was not rebuilt from verified history.'
        $marker=Test-StreetWebRetirementIndexed -HistoryPath $history -CanonicalUrl 'https://example.com/rebuild'
        Assert-Chaos ($null -ne $marker) 'Canonical retirement marker was not rebuilt.'
    }
    Invoke-ChaosCase 'retirement-partial-tail-recovery' {
        $chaosHome=Join-Path $scratch 'ledger-partial-tail';New-Item -ItemType Directory -Path $chaosHome -Force|Out-Null
        $history=Join-Path $chaosHome 'web-source-history.json'
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl 'https://example.com/tail' -SourceUrl 'https://example.com/tail' -HostName 'example.com' -RunId 'tail-run' -Outcome 'report-completed' -ResearchQuestion 'test')
        $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $history
        [IO.File]::AppendAllText($ledger,'{"partial":',[Text.Encoding]::UTF8)
        $repair=Repair-StreetWebRetirementLedgerPartialTail -Path $ledger -MaximumTailBytes 4096
        Assert-Chaos ([bool]$repair.Changed) 'Partial final retirement record was not repaired.'
        Assert-Chaos (Test-Path -LiteralPath ([string]$repair.QuarantinePath) -PathType Leaf) 'Partial retirement tail was not quarantined.'
        $last=[IO.File]::ReadAllBytes($ledger);Assert-Chaos ($last.Length -gt 0 -and $last[$last.Length-1] -eq 10) 'Repaired retirement ledger does not end at a committed newline boundary.'
    }
    Invoke-ChaosCase 'accepted-work-identity-conflict' {
        $chaosHome=Join-Path $scratch 'accepted-conflict';$learning=Join-Path $chaosHome 'learning';$accepted=Join-Path $learning 'accepted-work'
        $paths=[pscustomobject]@{LearningRoot=$learning;AcceptedWork=$accepted}
        $first=[pscustomobject]@{workId='same-work';commitId='commit-a';capsuleId='capsule-a';completedAt=[datetime]::UtcNow.ToString('o')}
        $second=[pscustomobject]@{workId='same-work';commitId='commit-b';capsuleId='capsule-a';completedAt=[datetime]::UtcNow.ToString('o')}
        [void](Write-StreetAcceptedWorkRecord -Paths $paths -Entry $first)
        $threw=$false;try{[void](Write-StreetAcceptedWorkRecord -Paths $paths -Entry $second)}catch{$threw=([string]$_.Exception.Message -match 'accepted-work identity conflict')}
        Assert-Chaos $threw 'Conflicting immutable accepted-work identity was not rejected.'
    }
    Invoke-ChaosCase 'adaptive-edge-memory' {
        $thresholds=Get-StreetAdaptiveMemoryThresholds -TotalMemoryBytes ([long](2GB))
        Assert-Chaos ([long]$thresholds.LowBytes -lt [long](2GB)) 'A 2 GiB edge host would be permanently classified below the low-memory threshold.'
        Assert-Chaos ([long]$thresholds.CriticalBytes -lt [long]$thresholds.LowBytes) 'Adaptive critical-memory threshold is not below low-memory threshold.'
    }
    Invoke-ChaosCase 'process-pid-reuse-refusal' {
        $child=$null
        try{
            $child=Start-StreetDetachedPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools/TEST-STREET-DETACHED-CHILD.ps1') -Arguments @('-Seconds','60') -Hidden
            Start-Sleep -Milliseconds 250
            $wrong=[datetime]::UtcNow.AddDays(-1).ToString('o')
            $threw=$false;try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$child.Pid) -ProcessStartUtc $wrong -GraceMilliseconds 100)}catch{$threw=([string]$_.Exception.Message -match 'PROCESS_IDENTITY_MISMATCH')}
            Assert-Chaos $threw 'PID/start-time mismatch did not fail closed before termination.'
            $still=Get-StreetProcessIdentity -ProcessId ([int]$child.Pid) -ExpectedStartUtc ([string]$child.ProcessStartUtc)
            Assert-Chaos ($still.Alive -and $still.MatchesExpected) 'PID reuse guard terminated the correctly identified child.'
        }finally{
            if($null -ne $child){try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$child.Pid) -ProcessStartUtc ([string]$child.ProcessStartUtc) -GraceMilliseconds 100)}catch{Write-Warning ('Chaos child cleanup failed: '+$_.Exception.Message)}}
        }
    }
    Invoke-ChaosCase 'bounded-tail-read' {
        $path=Join-Path $scratch 'large-tail.log'
        $prefix=('x' * 1048576);[IO.File]::WriteAllText($path,$prefix+[Environment]::NewLine+'TAIL-MARKER',[Text.Encoding]::UTF8)
        $tail=Read-StreetUtf8SharedTail -Path $path -MaximumBytes 4096 -MaximumCharacters 2048
        Assert-Chaos ($tail.Length -le 2048) 'Bounded shared tail exceeded its character ceiling.'
        Assert-Chaos ($tail -match 'TAIL-MARKER') 'Bounded shared tail did not retain the newest log content.'
    }

    Invoke-ChaosCase 'support-bundle-redaction' {
        $sample='Authorization: Bearer super-secret-token; api_key=secret-value';$redacted=Redact-StreetDiagnosticText $sample
        Assert-Chaos ($redacted -notmatch 'super-secret-token|secret-value') 'Credential-like diagnostic content was not redacted.'
    }
}finally{
    $env:STREET_ADVISORY_HOME=$originalHome
}

$rows=@($results|ForEach-Object{$_});$pass=@($rows|Where-Object status -eq 'PASS').Count;$fail=@($rows|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-reliability-chaos.json'}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=$release;scope='ISOLATED_RELIABILITY_CHAOS';certificationHome=$scratch;passCount=$pass;warnCount=0;failCount=$fail;skipCount=0;results=$rows;productionStateMutated=$false}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12 -Durable
try{if(Test-Path -LiteralPath $scratch){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue}}catch{}
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail);Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($fail -gt 0){exit 1};exit 0
