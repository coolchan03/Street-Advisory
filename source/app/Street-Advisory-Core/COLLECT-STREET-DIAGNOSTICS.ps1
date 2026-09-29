[CmdletBinding()]
param([string]$OutputPath = '')

$ErrorActionPreference = 'Continue'
$PackRoot = $PSScriptRoot
$telemetryPath=Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'
$atomicPath=Join-Path $PackRoot 'lib\AtomicFiles.ps1'
$pathCompatPath=Join-Path $PackRoot 'lib\PathCompat.ps1'
$releasePath=Join-Path $PackRoot 'lib\ReleaseProfile.ps1'
$memoryPath=Join-Path $PackRoot 'lib\OpenClawMemory.ps1'
$contextPath=Join-Path $PackRoot 'lib\AgentContextProfile.ps1'
$configMutationPath=Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1'
$migrationPath=Join-Path $PackRoot 'lib\LearnerMigration.ps1'
$diagnosticReportsPath=Join-Path $PackRoot 'lib\DiagnosticReports.ps1'
$reliabilityPath=Join-Path $PackRoot 'lib\ReliabilityGuard.ps1'
$logRetentionPath=Join-Path $PackRoot 'lib\LogRetention.ps1'
if(Test-Path -LiteralPath $releasePath -PathType Leaf){. $releasePath}
if(Test-Path -LiteralPath $atomicPath -PathType Leaf){. $atomicPath}
if(Test-Path -LiteralPath $logRetentionPath -PathType Leaf){. $logRetentionPath}
if(Test-Path -LiteralPath $reliabilityPath -PathType Leaf){. $reliabilityPath}
if(Test-Path -LiteralPath $pathCompatPath -PathType Leaf){. $pathCompatPath}
if(Test-Path -LiteralPath $telemetryPath -PathType Leaf){. $telemetryPath}
if(Test-Path -LiteralPath $memoryPath -PathType Leaf){. $memoryPath}
if(Test-Path -LiteralPath $contextPath -PathType Leaf){. $contextPath}
if(Test-Path -LiteralPath $configMutationPath -PathType Leaf){. $configMutationPath}
if(Test-Path -LiteralPath $migrationPath -PathType Leaf){. $migrationPath}
if(Test-Path -LiteralPath $diagnosticReportsPath -PathType Leaf){. $diagnosticReportsPath}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $diagnosticRoot = Join-Path $homeRoot 'dashboard\diagnostics'
    New-Item -ItemType Directory -Path $diagnosticRoot -Force | Out-Null
    $OutputPath = Join-Path $diagnosticRoot ('Street-Advisory-Diagnostics-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
}

$lines = New-Object 'System.Collections.Generic.List[string]'
$lines.Add('STREET ADVISORY READ-ONLY DIAGNOSTICS')
$lines.Add('Created: ' + (Get-Date).ToString('o'))
$lines.Add('Package: ' + $PackRoot)
$lines.Add('PowerShell: ' + $PSVersionTable.PSVersion.ToString())
$lines.Add('OS: ' + [Environment]::OSVersion.VersionString)
$lines.Add('')
$lines.Add('=== RELIABILITY KERNEL (BOUNDED / REDACTED) ===')
try{
    $reliabilityPaths=Get-StreetReliabilityPaths
    $lines.Add('reliability-state.json: '+[string]$reliabilityPaths.State)
    $lines.Add('controller-heartbeat.json: '+[string]$reliabilityPaths.Heartbeat)
    $state=Get-StreetReliabilityState
    $providerRows=@()
    foreach($prop in @($state.providers.PSObject.Properties)){
        $r=$prop.Value
        $providerRows+=@([pscustomobject]@{provider=[string]$prop.Name;failures=[int]$r.consecutiveTransportFailures;lastFailureClass=[string]$r.lastFailureClass;cooldownUntilUtc=[string]$r.cooldownUntilUtc})
    }
    $bounded=[pscustomobject]@{generation=[int]$state.generation;sourceLimitedStreak=[int]$state.sourceLimitedStreak;lastRecovery=[string]$state.lastRecovery;lastRuntimeFingerprintAt=[string]$state.lastRuntimeFingerprintAt;providerHealth=@($providerRows);failureFingerprintCount=@($state.failureFingerprints).Count;recentCommittedIdCount=@($state.recentCommittedIds).Count}
    $lines.Add((Redact-StreetDiagnosticText ($bounded|ConvertTo-Json -Depth 8)))
    $hb=Get-StreetHeartbeatStatus
    $lines.Add('heartbeatStatus: '+[string]$hb.Status+' | ageSeconds='+[string]$hb.AgeSeconds+' | '+[string]$hb.Detail)
    $learnerRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{Get-StreetAdvisoryHome}
    $retirementLedger=Join-Path $learnerRoot 'learning\web-source-retirement-ledger.jsonl'
    $lines.Add('retirement-ledger: '+$retirementLedger+' | exists='+[string](Test-Path -LiteralPath $retirementLedger -PathType Leaf))
}catch{$lines.Add('Reliability status unavailable: '+(Redact-StreetDiagnosticText ([string]$_.Exception.Message)))}
try{
    $diagProfile=Get-StreetAdvisoryReleaseProfile
    $lines.Add('Release: v'+[string]$diagProfile.Version)
    if(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){$diagLearner=Get-StreetAdvisoryLearnerProfile;$lines.Add('Learner: '+[string]$diagLearner.DisplayName+' | agentId='+[string]$diagLearner.AgentId+' | objective='+[string]$diagLearner.ObjectiveId+' | objectivePack='+[string]$diagLearner.ObjectiveDisplayName+' | packPath='+[string]$diagLearner.ObjectivePackPath+' | schema='+[string]$diagLearner.SchemaVersion+' | source='+[string]$diagLearner.Source+' | config='+[string]$diagLearner.ConfigPath)}
    if(Get-Command Get-StreetAdvisoryLearnerMigrationStatus -CommandType Function -ErrorAction SilentlyContinue){$diagMigration=Get-StreetAdvisoryLearnerMigrationStatus;$lines.Add('Learner migration: status='+[string]$diagMigration.Status+' | rollback='+[string]$diagMigration.RollbackAvailable+' | '+[string]$diagMigration.Detail+' | record='+[string]$diagMigration.RecordPath)}
    $lines.Add('Controller work transport: '+[string]$diagProfile.ControllerWorkTransport+' | context='+[string]$diagProfile.PreferredContextTokens+' | firstChunk='+[string]$diagProfile.ControllerDirectNoFirstChunkSeconds+'s | chunkStall='+[string]$diagProfile.ControllerDirectChunkStallSeconds+'s')
    $lines.Add('Neutral Ollama working directory: '+[string](Get-StreetOllamaNeutralWorkingDirectory))
}catch{$lines.Add('Controller runtime profile: unavailable - '+$_.Exception.Message)}

$ollamaHealth=$null
$diagnosticProcessTable=@()
$diagnosticProcessTableAvailable=$false
$diagnosticProcessTableError=''
try{$diagnosticProcessTable=@(Get-StreetProcessTable);$diagnosticProcessTableAvailable=$true}catch{$diagnosticProcessTableError=[string]$_.Exception.Message}
$ollamaApiTimeout=8
if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){try{$ollamaApiTimeout=[int](Get-StreetAdvisoryReleaseProfile).OllamaApiTimeoutSeconds}catch{}}
if(Get-Command Test-StreetOllamaApiHealth -CommandType Function -ErrorAction SilentlyContinue){
    $ollamaHealth=Test-StreetOllamaApiHealth -TimeoutSeconds $ollamaApiTimeout
    $lines.Add('')
    $lines.Add('=== OLLAMA WATCHDOG HEALTH ===')
try{$lines.Add('Endpoint: '+(Get-StreetOllamaBaseUri))}catch{$lines.Add('Endpoint: INVALID OLLAMA_HOST - '+$_.Exception.Message)}
    $lines.Add('API: '+$(if($ollamaHealth.Success){'ONLINE ('+[string]$ollamaHealth.LatencyMs+' ms)'}else{'DOWN/UNREACHABLE - '+[string]$ollamaHealth.Error}))
    if($ollamaHealth.Success){
        $ollamaBaseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        try{$tags=Invoke-RestMethod -Uri ($ollamaBaseUri+'/api/tags') -Method Get -TimeoutSec $ollamaApiTimeout -ErrorAction Stop;$installed=@($tags.models|ForEach-Object{if($null -ne $_.PSObject.Properties['name']){[string]$_.name}elseif($null -ne $_.PSObject.Properties['model']){[string]$_.model}}|Where-Object{$_});$lines.Add('Installed models: '+$(if($installed.Count -gt 0){$installed -join ', '}else{'none returned'}))}catch{$lines.Add('Installed-model API query error: '+$_.Exception.Message)}
        try{$running=Get-StreetOllamaRunningModels -TimeoutSeconds $ollamaApiTimeout;$lines.Add('Running models: '+$(if($running.Success -and @($running.Models).Count -gt 0){@($running.Models) -join ', '}elseif($running.Success){'none loaded'}else{'query failed - '+[string]$running.Error}))}catch{$lines.Add('Running-model API query error: '+$_.Exception.Message)}
    }
    if($diagnosticProcessTableAvailable){
        try{
            $topology=(Get-StreetOllamaTopologySnapshot -ProcessTable $diagnosticProcessTable).Topology
            $lines.Add('Process topology: '+(Get-StreetOllamaTopologySummary -Topology $topology))
            foreach($server in @($topology.Servers)){$lines.Add('Ollama server PID '+[string]$server.ProcessId+' | parent='+[string]$server.ParentProcessId+' | started='+[string]$server.CreatedAtUtc+' | command='+[string]$server.CommandLine)}
            foreach($runner in @($topology.ModelRunners)){$lines.Add('llama-server runner PID '+[string]$runner.ProcessId+' | parent='+[string]$runner.ParentProcessId+' | started='+[string]$runner.CreatedAtUtc+' | ctx='+[string]$runner.ContextTokens+' | np='+[string]$runner.ParallelSlots+' | class='+[string]$runner.Classification+' | autoCleanupSafe='+[string]$runner.AutoCleanupSafe+' | orphan='+[string]$runner.Orphaned+' | reason='+[string]$runner.OrphanReason+' | command='+[string]$runner.CommandLine)}
            if($topology.ProbeCount -gt 0){$lines.Add('Transient/non-model llama-server probe count observed: '+[string]$topology.ProbeCount+' (not treated as persistent model runners).')}
        }catch{$lines.Add('Ollama process-topology query error: '+$_.Exception.Message)}
        try{
            $lines.Add('')
            $lines.Add('=== SINGLE-INFERENCE / MODEL PROCESS STATUS ===')
            $inference=Get-StreetInferenceSystemStatus -ProcessTable $diagnosticProcessTable
            if($inference.SlotActive){
                $lines.Add('Inference slot: BUSY | ownerPid='+[string]$inference.Owner.pid+' | agent='+[string]$inference.Owner.agentId+' | session='+[string]$inference.Owner.sessionLabel+' | runId='+[string]$inference.Owner.runId)
            }elseif(@($inference.Orphans).Count -gt 0){
                $lines.Add('Inference slot: ORPHANED runner(s) exist; new model turns must not start until cleaned.')
            }elseif(@($inference.Uncoordinated).Count -gt 0){
                $lines.Add('Inference slot: BLOCKED by older/uncoordinated Street Advisory runner(s).')
            }else{$lines.Add('Inference slot: FREE')}
            foreach($runner in @($inference.Runners)){
                $descIds=@($runner.Descendants|ForEach-Object{[string]$_.ProcessId})
                $lines.Add('Runner PID '+[string]$runner.ProcessId+' | parent='+[string]$runner.ParentProcessId+' | orphan='+[string]$runner.Orphaned+' | reason='+[string]$runner.OrphanReason+' | descendants='+$(if($descIds.Count -gt 0){$descIds -join ','}else{'none'}))
                foreach($child in @($runner.Descendants)){
                    $lines.Add('  child PID '+[string]$child.ProcessId+' | parent='+[string]$child.ParentProcessId+' | name='+[string]$child.Name+' | cpuSeconds='+[string]$child.CpuSeconds)
                }
            }
            foreach($detached in @($inference.DetachedAgentProcesses)){
                $descIds=@($detached.Descendants|ForEach-Object{[string]$_.ProcessId})
                $lines.Add('Detached OpenClaw agent PID '+[string]$detached.ProcessId+' | parent='+[string]$detached.ParentProcessId+' | reason='+[string]$detached.OrphanReason+' | descendants='+$(if($descIds.Count -gt 0){$descIds -join ','}else{'none'}))
            }
            $active=@(Get-StreetRuntimeActiveOperations)
            foreach($item in $active){
                $progressAge='unknown'
                if($null -ne $item.Timing.PSObject.Properties['ActualProgressAgeSeconds']){$progressAge=[string]$item.Timing.ActualProgressAgeSeconds+'s'}
                $hardWindow=if($null -ne $item.Record.PSObject.Properties['hardTurnAbortSeconds']){[string]$item.Record.hardTurnAbortSeconds+'s'}else{'unknown'}
                $lines.Add('Activity: '+[string]$item.Record.activity+' | phase='+[string]$item.Record.phase+' | transportState='+[string]$item.Record.openClawState+' | alive='+[string]$item.ProcessAlive+' | elapsed='+[string]$item.Timing.Elapsed+' | avg='+[string]$item.Timing.Average+' | remaining='+[string]$item.Timing.EstimatedRemaining+' | estimateExceeded='+[string]$item.Timing.EstimateExceeded+' | JSON-growth-watchdog=disabled | activeHardLimit='+$hardWindow+' | status='+[string]$item.Timing.Status)
            }
            $avg=@(Get-StreetRuntimeAgentAverages|ForEach-Object{[string]$_.Agent+'='+[string]$_.Average+' (n='+[string]$_.Count+')'}) -join ' | '
            $lines.Add('Historical averages: '+$avg)
        }catch{$lines.Add('Telemetry read error: '+$_.Exception.Message)}
    }
    else{
        $lines.Add('Process snapshot: UNAVAILABLE - '+$diagnosticProcessTableError)
        $lines.Add('Inference slot: UNKNOWN - process snapshot unavailable; no second process-table scan was attempted.')
    }
}

$lines.Add('')
$lines.Add('=== OPENCLAW LOCAL-MODEL PROMPT PROFILE ===')
$diagnosticAgents=@()
try{
    $diagnosticAgents=@(Get-StreetOpenClawAgents)
    $discovery=Get-StreetOpenClawAgentDiscoveryStatus
    $lines.Add('agent registry: source='+[string]$discovery.Source+' | count='+[string]$discovery.Count+' | CLI fallback='+[string]$discovery.UsedCli+' | config='+[string]$discovery.ConfigPath)
}catch{$lines.Add('agent registry read error: '+$_.Exception.Message)}
try{
    $cfgPath=Get-StreetOpenClawConfigFilePath
    if([string]::IsNullOrWhiteSpace([string]$cfgPath)){throw 'OpenClaw config path unavailable'}
    if(-not(Get-Command Read-StreetOpenClawConfigObject -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1')}
    $diagConfig=Read-StreetOpenClawConfigObject -Path $cfgPath
    $leanValue=$false
    try{if($null -ne $diagConfig.agents.defaults.experimental.PSObject.Properties['localModelLean']){$leanValue=[bool]$diagConfig.agents.defaults.experimental.localModelLean}}catch{}
    $lines.Add('localModelLean: '+[string]$leanValue+' (direct config read)')
    $rp=Get-StreetAdvisoryReleaseProfile
    $timeoutPolicy=Test-StreetConfigRuntimeTimeoutPolicy -Config $diagConfig -ProviderTimeoutSeconds ([int]$rp.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$rp.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$rp.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$rp.OpenClawStuckSessionAbortMs) -SupportsStuckSessionThresholds ([bool](Get-StreetOpenClawRuntimeCapabilities).SupportsStuckSessionThresholds)
    $lines.Add('OpenClaw timeout policy: '+$(if($timeoutPolicy.Success){'PASS'}else{'FAIL - '+(@($timeoutPolicy.Errors)-join '; ')}))
    $lines.Add('  required provider timeout: '+[string]$rp.OpenClawProviderTimeoutSeconds+'s')
    $lines.Add('  required agent timeout: '+[string]$rp.OpenClawDefaultAgentTimeoutSeconds+'s')
    $lines.Add('  optional supported-schema stuck warn/abort: '+[string]$rp.OpenClawStuckSessionWarnMs+'/'+[string]$rp.OpenClawStuckSessionAbortMs+' ms')
}catch{$lines.Add('localModelLean query error: '+$_.Exception.Message)}
if((Get-Command Get-StreetOpenClawAgentWorkspace -CommandType Function -ErrorAction SilentlyContinue) -and (Get-Command Get-StreetAdvisoryBootstrapProfile -CommandType Function -ErrorAction SilentlyContinue)){
    $diagAgentIds=if(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue){@(Get-StreetAdvisoryRequiredAgentIds)}else{@('street','louis','caine')}
    foreach($agentId in $diagAgentIds){
        try{
            $workspace=Get-StreetOpenClawAgentWorkspace -AgentId $agentId -Agents $diagnosticAgents
            $bootstrapProfile=Get-StreetAdvisoryBootstrapProfile -Workspace $workspace
            $lines.Add($agentId+' bootstrap total characters: '+[string]$bootstrapProfile.TotalCharacters+' | workspace='+[string]$workspace)
            foreach($file in @($bootstrapProfile.Files)){$lines.Add('  '+[string]$file.Name+' = '+[string]$file.Characters+' chars | '+[string]$file.Path)}
        }catch{$lines.Add($agentId+' bootstrap profile error: '+$_.Exception.Message)}
    }
}else{$lines.Add('Bootstrap-profile helpers unavailable.')}

$lines.Add('')
$lines.Add('=== PRIMARY OPERATOR LOG ===')
try{
    $primaryLog=Get-StreetOperatorLogPath
    $lines.Add('Path: '+$primaryLog)
    if(Test-Path -LiteralPath $primaryLog -PathType Leaf){
        $primaryText=Read-StreetUtf8SharedTail -Path $primaryLog -MaximumBytes 131072 -MaximumCharacters 30000
        $primaryText='[BOUNDED LOG TAIL]'+[Environment]::NewLine+$primaryText
        $lines.Add($primaryText)
    }else{$lines.Add('[primary operator log does not exist yet]')}
}catch{$lines.Add('Primary operator log unavailable: '+$_.Exception.Message)}
$lines.Add('')
$lines.Add('=== LATEST TURN DIAGNOSTIC ===')
try{
    $latestPointer=Get-StreetLatestTurnDiagnosticPath
    if(Test-Path -LiteralPath $latestPointer -PathType Leaf){
        $latestDiag=([System.IO.File]::ReadAllText($latestPointer,[System.Text.Encoding]::UTF8)).Trim()
        $lines.Add('Path: '+$latestDiag)
        if(-not [string]::IsNullOrWhiteSpace($latestDiag) -and (Test-Path -LiteralPath $latestDiag -PathType Leaf)){
            $diagText=Read-StreetUtf8SharedTail -Path $latestDiag -MaximumBytes 131072 -MaximumCharacters 30000
            $diagText='[BOUNDED DIAGNOSTIC TAIL]'+[Environment]::NewLine+$diagText
            $lines.Add((Redact-StreetDiagnosticText $diagText))
        }
    }else{$lines.Add('No saved turn diagnostic yet.')}
}catch{$lines.Add('Turn-diagnostic read error: '+$_.Exception.Message)}

$lines.Add('')
$lines.Add('=== REVIEW CALIBRATION STATE ===')
try{
    $diagnosticHome=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $promptEfficiencyPath=Join-Path $diagnosticHome 'dashboard\prompt-efficiency.jsonl'
    $lines.Add('');$lines.Add('=== Prompt efficiency samples (latest 10; counts only) ===')
    if(Test-Path -LiteralPath $promptEfficiencyPath -PathType Leaf){
        try{foreach($sample in @(Get-Content -LiteralPath $promptEfficiencyPath -Tail 10 -Encoding UTF8 -ErrorAction Stop)){$lines.Add([string]$sample)}}catch{$lines.Add('ERROR: '+$_.Exception.Message)}
        if(Get-Command Get-StreetPromptEfficiencySummary -CommandType Function -ErrorAction SilentlyContinue){
            $lines.Add('Prompt efficiency aggregate (bounded latest 5000 samples):')
            foreach($row in @(Get-StreetPromptEfficiencySummary -Path $promptEfficiencyPath)){$lines.Add(('  {0}: n={1} | avgContext={2} | avgUse={3}% | avgPrompt={4} | avgOutput={5} | maxOutput={6}' -f $row.agent,$row.count,$row.averageSelectedContextTokens,$row.averageContextUtilizationPct,$row.averagePromptTokens,$row.averageOutputTokens,$row.maxOutputTokens))}
        }
    }else{$lines.Add('No prompt-efficiency samples recorded yet.')}

    $diagnosticLearnerRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$diagnosticHome}
    $calibrationPath=Join-Path $diagnosticLearnerRoot 'review-calibration\state.json'
    if(Test-Path -LiteralPath $calibrationPath -PathType Leaf){$lines.Add((Redact-StreetDiagnosticText ([System.IO.File]::ReadAllText($calibrationPath,[System.Text.Encoding]::UTF8))))}else{$lines.Add('Review-calibration state has not been created yet.')}
}catch{$lines.Add('Review-calibration read error: '+$_.Exception.Message)}

foreach ($command in @(
    @('openclaw','--version'),
    @('openclaw','config','validate'),
    @('openclaw','config','get','agents','--json'),
    @('ollama','--version')
)) {
    $exe = [string]$command[0]
    $commandArgs = @($command | Select-Object -Skip 1)
    $lines.Add('')
    $lines.Add('=== ' + $exe + ' ' + ($commandArgs -join ' ') + ' ===')
    if($exe -ieq 'ollama' -and $commandArgs.Count -gt 0 -and @('list','ps') -contains [string]$commandArgs[0] -and $null -ne $ollamaHealth -and -not $ollamaHealth.Success){
        $lines.Add('SKIPPED: Ollama API is down. Running this CLI query could itself block; watchdog health above is the authoritative diagnostic.')
        continue
    }
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) {
        $lines.Add($exe + ' not found.')
        continue
    }

    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if($exe -ieq 'openclaw' -and (Get-Command Invoke-StreetOpenClawUtilityCaptureMonitored -CommandType Function -ErrorAction SilentlyContinue)){
            $busy=$false
            try{$busy=[bool](Get-StreetInferenceSystemStatus).Busy}catch{}
            if($busy){$lines.Add('SKIPPED: a Street Advisory model/OpenClaw request is active; diagnostics will not launch a competing OpenClaw utility command.');continue}
            $capture=Invoke-StreetOpenClawUtilityCaptureMonitored -Arguments $commandArgs -TimeoutSeconds 45 -Activity ('Diagnostics: openclaw '+($commandArgs -join ' '))
            $lines.Add((Redact-StreetDiagnosticText ([string]$capture.Output)))
            $lines.Add('ExitCode: '+[string]$capture.ExitCode+' | timedOut='+[string]$capture.TimedOut+' | cancelled='+[string]$capture.Cancelled)
        }else{
            $out = @(& $exe @commandArgs 2>&1 | ForEach-Object { [string]$_ })
            $exitCode = if ($null -eq $LASTEXITCODE) { 0 } else { [int]$LASTEXITCODE }
            $lines.Add((Redact-StreetDiagnosticText ($out -join [Environment]::NewLine)))
            $lines.Add('ExitCode: ' + $exitCode)
        }
    } catch {
        $lines.Add('ERROR: ' + $_.Exception.Message)
    } finally {
        $ErrorActionPreference = $oldPreference
    }
}

$parent = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
$diagnosticText=(($lines -join [Environment]::NewLine) + [Environment]::NewLine)
[System.IO.File]::WriteAllText($OutputPath,$diagnosticText,(New-Object System.Text.UTF8Encoding($false)))
$diagRelease=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){[string](Get-StreetAdvisoryReleaseProfile).Version}else{''}
$loadedContext=0;try{$loadedContext=[int](Get-StreetOllamaGpuRuntimeAssessment -Model ([string](Get-StreetAdvisoryReleaseProfile).OllamaRuntimeTag)).ContextTokens}catch{}
$promptSummary=@();if(-not[string]::IsNullOrWhiteSpace([string]$promptEfficiencyPath) -and (Get-Command Get-StreetPromptEfficiencySummary -CommandType Function -ErrorAction SilentlyContinue)){$promptSummary=@(Get-StreetPromptEfficiencySummary -Path $promptEfficiencyPath)}
$promptCount=0;foreach($row in $promptSummary){$promptCount+=[int]$row.count}
$telemetrySnapshot=Get-StreetTelemetrySnapshot
$snapshot=[pscustomobject][ordered]@{schemaVersion=2;telemetry=$telemetrySnapshot;loadedContextTokens=$loadedContext;promptSampleCount=$promptCount;promptEfficiency=$promptSummary}
[void](Write-StreetTelemetrySnapshot -Snapshot $telemetrySnapshot)
$diagnosticDirectory=Split-Path -Parent $OutputPath
if(-not[string]::IsNullOrWhiteSpace($diagnosticDirectory)){
    $latestJson=Join-Path $diagnosticDirectory 'LATEST.json'
    Write-StreetJsonAtomic -Path $latestJson -Object $snapshot -Depth 12
    if(Get-Command Invoke-StreetDiagnosticRetention -CommandType Function -ErrorAction SilentlyContinue){[void](Invoke-StreetDiagnosticRetention -Directory $diagnosticDirectory)}
}
$companions=$null
if(Get-Command Write-StreetDiagnosticCompanionReports -CommandType Function -ErrorAction SilentlyContinue){$companions=Write-StreetDiagnosticCompanionReports -TextPath $OutputPath -Text $diagnosticText -Snapshot $snapshot -Release $diagRelease}
Write-Host ('Diagnostics written to: ' + $OutputPath)
if($null -ne $companions){Write-Host ('Structured JSON: '+[string]$companions.JsonPath);Write-Host ('Markdown: '+[string]$companions.MarkdownPath);Write-Host ('Shareable JSON: '+[string]$companions.ShareableJsonPath);Write-Host ('Shareable Markdown: '+[string]$companions.ShareableMarkdownPath)}
