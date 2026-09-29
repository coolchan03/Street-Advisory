[CmdletBinding()]
param(
    [ValidateRange(200,20000)][int]$Iterations=1200,
    [ValidateRange(50,5000)][int]$LedgerIterations=600,
    [ValidateRange(100,5000)][int]$HealthProbeIterations=400,
    [string]$JsonReportPath='',
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','AtomicFiles','HostAdapter','PathCompat','ReliabilityGuard','AcceptedWorkStore','WebSourceHistory')){
    $path=Join-Path $PackRoot ('lib/'+$name+'.ps1')
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('ENDURANCE_DEPENDENCY_MISSING: '+$path)}
    . $path
}
$python=Get-StreetPythonCommand
$pythonPrefix=@($python.Prefix)
$probe=Join-Path $PSScriptRoot 'street_endurance_probe.py'
if(-not(Test-Path -LiteralPath $probe -PathType Leaf)){throw 'street_endurance_probe.py is missing.'}
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetEndurance-'+[Guid]::NewGuid().ToString('N'))
$learning=Join-Path $scratch 'learning';New-Item -ItemType Directory -Path $learning -Force|Out-Null
$paths=[pscustomobject]@{LearningRoot=$learning;AcceptedWork=(Join-Path $learning 'accepted-work')}
$historyPath=Join-Path $learning 'web-source-history.json'
$runtimeRoot=Join-Path $scratch 'runtime';New-Item -ItemType Directory -Path $runtimeRoot -Force|Out-Null
$state=[pscustomobject]@{webReports=@();webCycleCount=0;recentCommittedIds=@()}
$limit=[int](Get-StreetAdvisoryReleaseProfile).HotWebReportLimit
$samples=New-Object 'System.Collections.Generic.List[object]'
$sampleEvery=[Math]::Max(20,[int]($Iterations/20))
$ledgerBatch=[Math]::Max(5,[int]($LedgerIterations/20))
$lastLedgerMs=0.0
# ENDURANCE-PRIME: establish bounded runtime artifacts before the baseline samples.
# Otherwise the later health phase legitimately creates controller-heartbeat.json
# and a phase transition (0 -> 1 file) is misclassified as unbounded file growth.
[void](Write-StreetControllerHeartbeat -StateBase $scratch -Release ([string](Get-StreetAdvisoryReleaseProfile).Version) -SessionId 'endurance-prime' -Mode 'ENDURANCE' -Phase 'ENDURANCE-PRIME' -Health 'ACTIVE')
$primeHeartbeatStatus=Get-StreetHeartbeatStatus -StateBase $scratch
if([string]$primeHeartbeatStatus.Status -notin @('ACTIVE','SLOW/BUSY')){throw ('ENDURANCE_PRIME_HEARTBEAT_INVALID: '+[string]$primeHeartbeatStatus.Status)}
$startSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID
$startHandles=[int]$startSnapshot.HandleCount
try{
    for($i=1;$i -le $Iterations;$i++){
        $entry=[pscustomobject]@{workId=('endurance-work-'+$i);commitId=('commit-'+$i);capsuleId=('capsule-'+$i);completedAt=[datetime]::UtcNow.ToString('o');question=('Synthetic certification question '+$i)}
        [void](Write-StreetAcceptedWorkRecord -Paths $paths -Entry $entry)
        $state.webReports=@($state.webReports)+@($entry);$state.webCycleCount++
        [void](Limit-StreetHotWebReports -State $state -Limit $limit)
        if(($i % $sampleEvery) -eq 0 -or $i -eq $Iterations){
            $stateJson=$state|ConvertTo-Json -Depth 8 -Compress
            $sampleSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID
            $handle=[int]$sampleSnapshot.HandleCount
            $samples.Add([pscustomobject]@{iteration=$i;hot_state_bytes=[Text.Encoding]::UTF8.GetByteCount($stateJson);ledger_append_ms=$lastLedgerMs;file_count=@(Get-ChildItem -LiteralPath $scratch -File -Recurse -ErrorAction SilentlyContinue).Count;runtime_file_count=@(Get-ChildItem -LiteralPath $runtimeRoot -File -Recurse -ErrorAction SilentlyContinue).Count;handle_or_fd_count=$handle})
        }
    }
    if(@($state.webReports).Count -gt $limit){throw ('HOT_STATE_UNBOUNDED: '+@($state.webReports).Count+' > '+$limit)}
    $ledgerSamples=New-Object 'System.Collections.Generic.List[double]'
    for($i=1;$i -le $LedgerIterations;$i++){
        $canonical='https://endurance.invalid/research/'+$i
        $sw=[Diagnostics.Stopwatch]::StartNew()
        [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $historyPath -CanonicalUrl $canonical -SourceUrl $canonical -HostName 'endurance.invalid' -RunId ('run-'+$i) -Outcome 'report-completed' -ResearchQuestion ('q'+$i))
        $sw.Stop();$ledgerSamples.Add([double]$sw.Elapsed.TotalMilliseconds)
        if(($i % $ledgerBatch) -eq 0 -or $i -eq $LedgerIterations){
            $lastLedgerMs=[double](@($ledgerSamples|Select-Object -Last $ledgerBatch)|Measure-Object -Average).Average
            $last=$samples[$samples.Count-1]
            $ledgerSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID
            $samples.Add([pscustomobject]@{iteration=($Iterations+$i);hot_state_bytes=$last.hot_state_bytes;ledger_append_ms=$lastLedgerMs;file_count=@(Get-ChildItem -LiteralPath $scratch -File -Recurse -ErrorAction SilentlyContinue).Count;runtime_file_count=@(Get-ChildItem -LiteralPath $runtimeRoot -File -Recurse -ErrorAction SilentlyContinue).Count;handle_or_fd_count=[int]$ledgerSnapshot.HandleCount})
        }
    }

    $healthSampleEvery=[Math]::Max(10,[int]($HealthProbeIterations/20))
    $historyProbeEvery=[Math]::Max(5,[int]($HealthProbeIterations/20))
    $lastHistoryStatus=$null
    for($i=1;$i -le $HealthProbeIterations;$i++){
        [void](Write-StreetControllerHeartbeat -StateBase $scratch -Release ([string](Get-StreetAdvisoryReleaseProfile).Version) -SessionId 'endurance-health' -Mode 'ENDURANCE' -Phase 'health-probe' -Health 'ACTIVE')
        $heartbeatStatus=Get-StreetHeartbeatStatus -StateBase $scratch
        if([string]$heartbeatStatus.Status -notin @('ACTIVE','SLOW/BUSY')){throw ('HEALTH_PROBE_HEARTBEAT_INVALID: '+[string]$heartbeatStatus.Status)}
        if(($i % $historyProbeEvery) -eq 0 -or $i -eq 1 -or $i -eq $HealthProbeIterations){
            $lastHistoryStatus=Get-StreetWebSourceHistoryStatus -Path $historyPath
            if([string]$lastHistoryStatus.RetirementState -match 'CORRUPT|LOSS'){throw ('HEALTH_PROBE_RETIREMENT_STATUS_INVALID: '+[string]$lastHistoryStatus.RetirementState)}
        }
        $healthSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID
        if(-not [bool]$healthSnapshot.Alive){throw 'HEALTH_PROBE_SELF_PROCESS_MISSING'}
        if(($i % $healthSampleEvery) -eq 0 -or $i -eq $HealthProbeIterations){
            $last=$samples[$samples.Count-1]
            $samples.Add([pscustomobject]@{iteration=($Iterations+$LedgerIterations+$i);hot_state_bytes=$last.hot_state_bytes;ledger_append_ms=$lastLedgerMs;file_count=@(Get-ChildItem -LiteralPath $scratch -File -Recurse -ErrorAction SilentlyContinue).Count;runtime_file_count=@(Get-ChildItem -LiteralPath $runtimeRoot -File -Recurse -ErrorAction SilentlyContinue).Count;handle_or_fd_count=[int]$healthSnapshot.HandleCount})
        }
    }
    $head=Read-StreetWebRetirementLedgerHead -HistoryPath $historyPath
    if([int]$head.sequence -ne $LedgerIterations){throw ('LEDGER_SEQUENCE_MISMATCH: '+[string]$head.sequence+' expected '+[string]$LedgerIterations)}
    $inputPath=Join-Path $scratch 'endurance-samples.json';$analysisPath=Join-Path $scratch 'endurance-analysis.json'
    Write-StreetJsonAtomic -Path $inputPath -Object ([pscustomobject]@{schemaVersion=1;samples=$samples.ToArray()}) -Depth 12
    $output=@(& ([string]$python.Path) @pythonPrefix $probe --input $inputPath --output $analysisPath 2>&1|ForEach-Object{[string]$_});$exit=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
    if(-not(Test-Path -LiteralPath $analysisPath -PathType Leaf)){throw ('ENDURANCE_ANALYZER_NO_REPORT: '+($output -join ' | '))}
    $analysis=Get-Content -LiteralPath $analysisPath -Raw -Encoding UTF8|ConvertFrom-Json
    if($exit -ne 0 -or -not [bool]$analysis.success){throw ('ENDURANCE_PLATEAU_FAILED: '+($analysis.checks|ConvertTo-Json -Compress))}
    if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-v25.1-endurance.json'}
    $report=[pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='ACCELERATED_ENDURANCE';iterations=$Iterations;ledgerIterations=$LedgerIterations;healthProbeIterations=$HealthProbeIterations;hotLimit=$limit;analysis=$analysis;sampleCount=$samples.Count;passCount=4;warnCount=0;failCount=0;skipCount=0;results=@($analysis.checks.PSObject.Properties|ForEach-Object{[pscustomobject]@{Name=[string]$_.Name;Status=$(if([bool]$_.Value){'PASS'}else{'FAIL'});Detail='plateau/trend requirement'}});productionStateMutated=$false}
    Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 16 -Durable
    Write-Host ('[PASS] Accelerated endurance plateau certification | samples='+$samples.Count+' | report='+$JsonReportPath) -ForegroundColor Green
}catch{
    if(-not [string]::IsNullOrWhiteSpace($JsonReportPath)){try{Write-StreetJsonAtomic -Path $JsonReportPath -Object ([pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='ACCELERATED_ENDURANCE';success=$false;error=[string]$_.Exception.Message;productionStateMutated=$false}) -Depth 12 -Durable}catch{Write-Warning ('Could not write failed endurance report: '+$_.Exception.Message)}}
    Write-Host ('[FAIL] Accelerated endurance :: '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 1
}finally{
    try{if(Test-Path -LiteralPath $scratch -PathType Container){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}}catch{Write-Warning ('Endurance scratch cleanup failed: '+$_.Exception.Message)}
}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
