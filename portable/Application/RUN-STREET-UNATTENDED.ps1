[CmdletBinding()]
param(
    [ValidateSet('ManagedAll','DocumentsOnly','WebOnly')][string]$Mode='ManagedAll',
    [string]$StreetAgentId='',
    [string]$LouisAgentId='louis',
    [string]$ManagerAgentId='caine',
    [int]$IdleSeconds=0,
    [int]$CaineEvery=0,
    [int]$MaxConsecutiveFailures=0,
    [switch]$Once,
    [switch]$Compact,
    [switch]$NoPause,
    [string]$CertificationHome=''
)

$ErrorActionPreference='Stop'
$script:OriginalStreetAdvisoryHome=[string]$env:STREET_ADVISORY_HOME
$CertificationMode=-not [string]::IsNullOrWhiteSpace($CertificationHome)
if($CertificationMode){
    if($Mode -ne 'WebOnly' -or -not $Once){throw 'CertificationHome requires -Mode WebOnly and -Once.'}
    $CertificationHome=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($CertificationHome))
    $env:STREET_ADVISORY_HOME=$CertificationHome
}
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\LogRetention.ps1','lib\ReliabilityGuard.ps1','lib\ArtifactRecord.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\HostAdapter.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\RunHealth.ps1','lib\ReviewCalibration.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing unattended-learning component: '+$relative)}
    . $path
}
$ReleaseProfile=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string](Get-StreetAdvisoryLearnerProfile).AgentId}
foreach($requiredControllerFunction in @('Invoke-StreetFinanceCalculation','Get-StreetFinanceEngineReference','Get-StreetFinanceComputedReference','Get-StreetFinanceAudit','New-StreetEvidenceCapsule','New-StreetPdfEvidenceLedger','Test-StreetEvidenceContradictions','Test-StreetValidationErrorsAdditiveOnly')){if(-not(Get-Command $requiredControllerFunction -CommandType Function -ErrorAction SilentlyContinue)){throw ('Required current-release controller function is unavailable: '+$requiredControllerFunction)}}
$WorkflowLock=$null
$runtimeInit=$null
if(Get-Command Assert-StreetLearningAllowedForModelTier -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetLearningAllowedForModelTier -Activity 'Unattended learning')}  # F137: no learning on the emergency model tier
$ExpectedModel=[string]$ReleaseProfile.CertificationModel
foreach($agentId in @($StreetAgentId,$LouisAgentId,$ManagerAgentId)){
    $configured=Get-StreetDirectOllamaModelForAgent -AgentId $agentId
    if([string]$configured -ine $ExpectedModel){
        throw ('Unattended learning refuses a silent model switch. Agent '+$agentId+' uses '+$configured+'; v'+[string]$ReleaseProfile.Version+' requires '+$ExpectedModel+'. Use dashboard option F to diagnose the OpenClaw/Ollama route before learning.')
    }
}
$ManagerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId $ManagerAgentId
if([string]::IsNullOrWhiteSpace([string]$ManagerWorkspace)){throw ('Could not resolve Manager workspace for agent '+$ManagerAgentId+'.')}
[void](Assert-StreetNoReparsePointAncestors -Path $ManagerWorkspace -Description 'Manager workspace')
$CaineDropbox=if($CertificationMode){Join-Path $CertificationHome 'document-dropbox'}else{Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $ManagerWorkspace -LearnerProfile (Get-StreetAdvisoryLearnerProfile)}
if($CertificationMode){
    $productionHome=if(-not [string]::IsNullOrWhiteSpace($script:OriginalStreetAdvisoryHome)){[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($script:OriginalStreetAdvisoryHome))}else{[System.IO.Path]::GetFullPath((Join-Path (Get-StreetAdvisoryLegacyStateBase) 'StreetAdvisoryAI'))}
    if($CertificationHome.TrimEnd('\','/') -ieq $productionHome.TrimEnd('\','/')){throw 'CertificationHome must not equal the normal Street Advisory home.'}
    [void](Assert-StreetNoReparsePointAncestors -Path $CertificationHome -AllowMissingLeaf -Description 'managed WebOnly certification home')
}
$Paths=Get-StreetLearningPaths -DocumentDropPath $CaineDropbox
$State=$null
$LockRecord=$null
$ReportRoot=Join-Path $Paths.LearningRoot 'runs';[void](Assert-StreetNoReparsePointPath -Root $Paths.LearningRoot -Path $ReportRoot -AllowMissingLeaf -Description 'learning run-log root');New-Item -ItemType Directory -Path $ReportRoot -Force|Out-Null;[void](Assert-StreetNoReparsePointPath -Root $Paths.LearningRoot -Path $ReportRoot -Description 'learning run-log root')
$LatestPath=Get-StreetOperatorLogPath;[void](Ensure-StreetOperatorLogSession -Workflow ('Unattended '+$Mode))
$RunPath=Join-Path $ReportRoot ('Unattended-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.txt')
$script:RunLogReady=$false
$script:ReliabilitySessionId=[Guid]::NewGuid().ToString('N')
$script:ReliabilityStateBase=Get-StreetAdvisoryHome
$script:LastRuntimeFingerprint=''
$script:PythonIoRecoveryAttempts=0

function Write-RunLine([string]$Status,[string]$Text){
    $line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text
    $logFailures=New-Object 'System.Collections.Generic.List[string]'
    if($script:RunLogReady){
        try{
            Invoke-StreetTextLogRollover -Path $RunPath -Prefix 'unattended' -MaximumBytes 10485760 -KeepArchives 20 -MaximumAgeDays 14
            Add-StreetUtf8NoBomLine -Path $RunPath -Text $line
        }catch{$logFailures.Add('run log: '+[string]$_.Exception.Message)}
        try{[void](Write-StreetOperatorLog -Component 'CONTROLLER' -Status $Status -Text $Text)}
        catch{$logFailures.Add('operator log: '+[string]$_.Exception.Message)}
    }
    if($Compact){
        if($Status -eq 'FAIL'){[void](Write-StreetConsoleBestEffort -Text $line -ForegroundColor 'Red')}elseif($Status -eq 'WARN'){[void](Write-StreetConsoleBestEffort -Text $line -ForegroundColor 'Yellow')}
    }else{
        $color=if($Status -eq 'PASS'){'Green'}elseif($Status -eq 'WARN'){'Yellow'}elseif($Status -eq 'FAIL'){'Red'}else{''}
        [void](Write-StreetConsoleBestEffort -Text $line -ForegroundColor $color)
    }
    if($logFailures.Count -gt 0){
        $degraded=(Get-Date).ToString('HH:mm:ss')+' [WARN] Controller logging degraded: '+($logFailures.ToArray() -join ' | ')
        [void](Write-StreetConsoleBestEffort -Text $degraded -ForegroundColor 'Yellow')
        try{
            $fallback=Join-Path (Get-StreetAdvisoryHome) 'runtime\controller-log-fallback.txt'
            $parent=Split-Path -Parent $fallback
            if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
            [IO.File]::AppendAllText($fallback,$degraded+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
        }catch{}
    }
}

function Test-StreetNonRetryableLearningFailure {
    param([AllowEmptyString()][string]$Message='')
    if([string]::IsNullOrWhiteSpace($Message)){return $false}
    foreach($pattern in @(
        '^PYTHON_PREREQUISITE:',
        '^GOVERNED_LEARNING_TRANSPORT:',
        'Unknown option: -3',
        'Governed-learning response missing',
        'Could not start governed-learning helper',
        'EXIT_CODE_UNAVAILABLE: governed-learning helper',
        'Python 3\.10 or newer was not found'
    )){if($Message -match $pattern){return $true}}
    return $false
}

function Get-StreetLearningFailureClassification {
    param([AllowEmptyString()][string]$Message='')
    if($Message -match '^PYTHON_RUNTIME_TRANSIENT_IO:'){return 'TRANSIENT_PYTHON_IO'}
    # A Windows removable-drive I/O failure during a Python stdlib import is not
    # proof that the governed helper is misconfigured. The transport wrapper
    # prepends "Governed-learning response missing" to the Python traceback,
    # which otherwise triggers the deterministic fail-closed rule below.
    # Match only the precise errno/path/traceback combination, not arbitrary
    # Python failures, and reuse the existing bounded (10/30/90s) recovery.
    if($Message -match '(?is)Governed-learning response missing;\s*exit=\d+;\s*Traceback' -and
       $Message -match '(?im)^\s*OSError:\s*\[Errno 22\]\s*Invalid argument:.*P:\\+[^\r\n]*\\+Runtime\\+Python\\+Lib\\+[^\r\n]+\.py'){
        return 'TRANSIENT_PYTHON_IO'
    }
    if(Test-StreetNonRetryableLearningFailure -Message $Message){return 'DETERMINISTIC_CONFIGURATION'}
    if($Message -match '^(?:RESOURCE_PRESSURE_|MEMORY_LOW_EXTENDED_DEFERRED:|MEMORY_CRITICAL:|DISK_CRITICAL:)'){return 'RESOURCE_PRESSURE'}
    if(Test-StreetTransientHostRuntimeMessage -Message $Message){return 'TRANSIENT_HOST_RUNTIME'}
    if($Message -match '^(?:STATE_UNRECOVERABLE:|STATE_CORRUPTION:|RETIREMENT_LEDGER_LOSS:)'){return 'STATE_CORRUPTION'}
    if($Message -match '^PERIODIC_CAINE_ROUTING_TRANSPORT:'){return 'REVIEW_ROUTING_TRANSPORT'}
    if($Message -match '^PERIODIC_CAINE_(?:ROUTING_EXHAUSTED|ROUTING_AMBIGUOUS|ROUTING_DEFERRED):'){return 'REVIEW_ROUTING'}
    if($Message -match '^PERIODIC_CAINE_PRECONDITION_DRIFT_EXHAUSTED:' -or $Message -match '^Periodic Caine coaching gate identified a systemic problem\.'){return 'TERMINAL_SEMANTIC'}
    if($Message -match '^WEB_SEARCH_INFRASTRUCTURE:'){return 'TRANSIENT_INFRASTRUCTURE'}
    foreach($pattern in @(
        '(?i)timed? ?out|timeout',
        '(?i)temporar(?:y|ily) unavailable|connection (?:reset|refused|closed)|network (?:error|failure)|transport failed',
        '(?i)HTTP\s*(?:408|425|429|5\d\d)',
        '(?i)OpenClaw.*(?:unavailable|failed)|provider.*(?:unavailable|failed)|Ollama.*(?:unavailable|unreachable|stalled)'
    )){if($Message -match $pattern){return 'TRANSIENT_INFRASTRUCTURE'}}
    return 'UNKNOWN_BOUNDED'
}

function Get-StreetUnattendedRuntimeFingerprint {
    param($Transport)
    $openclawPath=[string](Get-StreetBoundOpenClawExecutablePath)
    $openclawVersion=''
    if(-not [string]::IsNullOrWhiteSpace($openclawPath)){
        try{$openclawVersion=[string]([System.Diagnostics.FileVersionInfo]::GetVersionInfo($openclawPath).FileVersion)}catch{}
    }
    $modelProfile=Get-StreetAdvisoryActiveModelProfile
    $modelProfileHash=''
    if($null -ne $modelProfile -and -not [string]::IsNullOrWhiteSpace([string]$modelProfile.ConfigPath) -and (Test-Path -LiteralPath ([string]$modelProfile.ConfigPath) -PathType Leaf)){
        try{$modelProfileHash=(Get-FileHash -LiteralPath ([string]$modelProfile.ConfigPath) -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()}catch{}
    }
    $learner=Get-StreetAdvisoryLearnerProfile
    return Get-StreetRuntimeFingerprint -Release ([string]$ReleaseProfile.Version) -PythonExecutable ([string]$Transport.PythonPath) -PythonVersion ([string]$Transport.PythonVersion) -OpenClawExecutable $openclawPath -OpenClawVersion $openclawVersion -OllamaModel ([string]$modelProfile.RuntimeModel) -OllamaModelId ([string]$modelProfile.SourceModel) -ModelProfileHash $modelProfileHash -LearnerId ([string]$learner.AgentId) -ObjectiveId ([string]$learner.ObjectiveId)
}

function Get-StreetCurrentPendingWorkId {
    try{
        $pending=@(Get-StreetPendingWebWork -Paths $Paths)
        if($pending.Count -gt 0){return [string]$pending[0].id}
    }catch{}
    return ''
}


function Wait-StreetControllerResponsive {
    param(
        [Parameter(Mandatory=$true)][int]$Seconds,
        [Parameter(Mandatory=$true)][string]$StopFile,
        [ValidateRange(5,120)][int]$HeartbeatIntervalSeconds=30
    )
    $deadline=[datetime]::UtcNow.AddSeconds([Math]::Max(0,$Seconds))
    while([datetime]::UtcNow -lt $deadline){
        [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'waiting' -Health 'ACTIVE')
        if(Test-Path -LiteralPath $StopFile -PathType Leaf){return $false}
        $remaining=[int][Math]::Ceiling(($deadline-[datetime]::UtcNow).TotalSeconds)
        if($remaining -le 0){break}
        Start-Sleep -Seconds ([Math]::Min($HeartbeatIntervalSeconds,$remaining))
    }
    return (-not(Test-Path -LiteralPath $StopFile -PathType Leaf))
}

function Sync-StreetUnattendedContextWithRecovery {
    if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){
        Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue
        Write-RunLine WARN 'Cleared a stale managed-learning stop request before startup context recovery.'
    }
    $cleanupAttempt=0
    while($true){
        $cleanupAttempt++
        $sync=$null;$detail='';$recovery=$null
        try{
            $recovery=Invoke-StreetOpenClawCleanupRecovery -AttemptCount $cleanupAttempt
            if([string]$recovery.State -ne 'RECOVERED' -and [int]$recovery.PendingCount -gt 0){
                $detail=[string]$recovery.Detail
            }else{
                $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId
                if($null -ne $sync -and [bool]$sync.Success){return $sync}
                if($null -ne $sync -and $null -ne $sync.EfficiencyPolicy){$detail=[string]$sync.EfficiencyPolicy.Detail}else{$detail='Managed work-context synchronization returned no usable result.'}
            }
        }catch{$detail=[string]$_.Exception.Message}
        if(-not(Test-StreetTransientHostRuntimeMessage -Message $detail)){throw ('Learner/Judge/Manager managed work-context synchronization failed. '+$detail)}
        $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $cleanupAttempt
        $retrySeconds=if($null -ne $recovery -and [int]$recovery.NextRetrySeconds -gt 0){[int]$recovery.NextRetrySeconds}else{[int]$policy.NextRetrySeconds}
        $phase=if($null -ne $recovery){[string]$recovery.Phase}else{[string]$policy.Phase}
        $shouldLog=if($null -ne $recovery){[bool]$recovery.ShouldLog}else{[bool]$policy.ShouldLog}
        [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'openclaw-host-recovery' -Health $(if($phase -eq 'DEGRADED'){'DEGRADED'}else{'RECOVERING'}))
        if($shouldLog){Write-RunLine WARN ('TRANSIENT_HOST_RUNTIME startup cleanup attempt='+[string]$cleanupAttempt+' phase='+$phase+': '+$detail+' | pending work preserved; OpenClaw/Windows cleanup/runtime recovery did not increment the learning failure streak; retryInSeconds='+[string]$retrySeconds+'.')}
        if($Once){throw ('TRANSIENT_HOST_RUNTIME: startup context synchronization remained deferred in one-shot mode. '+$detail)}
        $ticks=[Math]::Max(1,$retrySeconds*4)
        for($i=0;$i -lt $ticks;$i++){
            $action=Read-StreetConsoleControlHotkey
            if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator left OpenClaw cleanup recovery before unattended learning began.'))}
            if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message 'Stop requested during OpenClaw cleanup/runtime recovery before unattended learning began.')}
            if(($i % 20) -eq 0){[void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'openclaw-host-recovery' -Health $(if($phase -eq 'DEGRADED'){'DEGRADED'}else{'RECOVERING'}))}
            Start-Sleep -Milliseconds 250
        }
    }
}

try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode ('Unattended-'+$Mode) -ControllerName 'Street Advisory unattended workflow'
    Initialize-StreetUtf8NoBomLog -Path $RunPath;$script:RunLogReady=$true;[void](Write-StreetOperatorLog -Component 'CONTROLLER' -Status 'INFO' -Text ('Unattended '+$Mode+' controller started. Detailed run artifact: '+$RunPath))
    Write-RunLine INFO ('Controller release identity :: v'+[string]$ReleaseProfile.Version+' | product='+[string]$ReleaseProfile.DisplayVersion+' | package='+$PackRoot)
    if($CertificationMode){Write-RunLine INFO ('CERTIFICATION ISOLATION :: Street state/source history/logs use '+$CertificationHome+'; normal production learning state is not used.')}
    $runtimeInit=Initialize-StreetWorkflowRuntime
    if($IdleSeconds -le 0){$IdleSeconds=[int]$ReleaseProfile.LearningIdleSeconds};if($IdleSeconds -lt 5){$IdleSeconds=5}
    if($CaineEvery -le 0){$CaineEvery=[int]$ReleaseProfile.LearningManagerReviewEvery};if($CaineEvery -lt 1){$CaineEvery=3}
    if($MaxConsecutiveFailures -le 0){$MaxConsecutiveFailures=[int]$ReleaseProfile.LearningMaxConsecutiveFailures};if($MaxConsecutiveFailures -lt 1){$MaxConsecutiveFailures=3}
    if($Compact){
        foreach($consoleLine in @(('='*72),(' STREET ADVISORY LEARNING - '+$Mode),('='*72),'Full diagnostics are saved automatically.','Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.','')){[void](Write-StreetConsoleBestEffort -Text $consoleLine)}
    }else{
        foreach($consoleLine in @(('='*96),('STREET ADVISORY v'+[string]$ReleaseProfile.Version+' - UNATTENDED LEARNING'),('='*96),('Mode      : '+$Mode),('Dropbox   : '+$Paths.Incoming),('Learning  : '+$Paths.LearningRoot),('Run log   : '+$RunPath))){[void](Write-StreetConsoleBestEffort -Text $consoleLine)}
        try{Write-StreetOperatorPath -Label 'Primary log' -Path $LatestPath}catch{}
        foreach($consoleLine in @('Priority: queued PDFs first; web research only when document work is exhausted (ManagedAll).','Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.','')){[void](Write-StreetConsoleBestEffort -Text $consoleLine)}
    }

    $sync=Sync-StreetUnattendedContextWithRecovery
    Write-RunLine PASS ('Managed work context verified; AGENTS changed='+[string]$sync.AgentsChanged+'; IDENTITY changed='+[string]$sync.IdentityChanged+'.')
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Write-RunLine WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}
    $contract=Test-StreetLearningOrchestrationContract -PackRoot $PackRoot
    if(-not $contract.Success){throw $contract.Detail};Write-RunLine PASS $contract.Detail
    $transport=Test-StreetEvolutionTransport -TimeoutSeconds 20
    Write-RunLine PASS ('Governed-learning transport preflight passed; Python '+[string]$transport.PythonVersion+' at '+[string]$transport.PythonPath+'.')
    $preflight=Invoke-StreetReliabilityPreflight -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode
    if([string]$preflight.Health -ne 'ACTIVE'){Write-RunLine WARN ('Reliability preflight health='+[string]$preflight.Health+'; disk='+[string]$preflight.Storage.Classification+'; memory='+[string]$preflight.Memory.Classification+'.')}
    $runtimeFingerprint=Get-StreetUnattendedRuntimeFingerprint -Transport $transport
    $script:LastRuntimeFingerprint=[string]$runtimeFingerprint.Fingerprint
    $reliabilityState=Get-StreetReliabilityState -StateBase $script:ReliabilityStateBase
    if(-not [string]::IsNullOrWhiteSpace([string]$reliabilityState.lastRuntimeFingerprint) -and [string]$reliabilityState.lastRuntimeFingerprint -ne $script:LastRuntimeFingerprint){
        Write-RunLine WARN 'Runtime dependency fingerprint changed since the prior run; current runtime was revalidated before learning.'
    }
    $reliabilityState.lastRuntimeFingerprint=$script:LastRuntimeFingerprint;$reliabilityState.lastRuntimeFingerprintAt=[datetime]::UtcNow.ToString('o')
    [void](Set-StreetReliabilityState -State $reliabilityState -StateBase $script:ReliabilityStateBase)
    $LockRecord=Enter-StreetLearningLock -Paths $Paths -Mode $Mode
    if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;Write-RunLine WARN 'Cleared a stale managed-learning stop request that existed before this controller started.'}
    $State=Read-StreetLearningState -Paths $Paths -ReleaseVersion ([string]$ReleaseProfile.Version)
    [void](Repair-StreetDerivedLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version))
    if($null -eq $State.PSObject.Properties['sourceLimitedStreak']){$State|Add-Member -NotePropertyName sourceLimitedStreak -NotePropertyValue 0 -Force}
    $priorStateRelease=if($null -ne $State.PSObject.Properties['release']){[string]$State.release}else{''}
    if(-not [string]::IsNullOrWhiteSpace($priorStateRelease) -and $priorStateRelease -ne [string]$ReleaseProfile.Version -and [int]$State.consecutiveFailureCount -gt 0){
        Write-RunLine INFO ('Resetting prior consecutive-failure streak '+[string]$State.consecutiveFailureCount+' because controller release changed from '+$priorStateRelease+' to '+[string]$ReleaseProfile.Version+'. Historical failure details remain in logs.')
        $State.consecutiveFailureCount=0;$State.lastFailureAt='';$State.lastFailureMessage=''
        Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
    }
    Write-RunLine PASS ('Controller lock acquired at PID '+$PID+'.')
    Write-RunLine INFO 'STARTUP_PHASE: state loaded and accepted work reconciled; entering supervised cycle preflight.'
    [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'first-cycle-start' -Health 'RECOVERING')
    $hostRecoveryAttempt=0
    # Long-run survival: after the strict failure streak, unclassified/transient failures back off (bounded, escalating) instead of ending a 24h+ run.
    $script:LastRunHealthAt=(Get-Date).AddDays(-1)
    # Cache cleanup is a low-priority, owner-aware P-only background task.
    # Never synchronously delete thousands of USB files in the learning loop.
    $script:LastCacheHousekeepingAt=(Get-Date).AddHours(-4)
    $runHealthInterval=if($null -ne $ReleaseProfile.PSObject.Properties['RunHealthIntervalSeconds']){[int]$ReleaseProfile.RunHealthIntervalSeconds}else{3600};if($runHealthInterval -lt 60){$runHealthInterval=60}
    $artifactRetentionDays=if($null -ne $ReleaseProfile.PSObject.Properties['ArtifactRetentionDays']){[int]$ReleaseProfile.ArtifactRetentionDays}else{30}
    $artifactRetentionKeep=if($null -ne $ReleaseProfile.PSObject.Properties['ArtifactRetentionKeepNewest']){[int]$ReleaseProfile.ArtifactRetentionKeepNewest}else{300}
    $failureCooldownRound=0
    $cooldownBaseSeconds=if($null -ne $ReleaseProfile.PSObject.Properties['LearningFailureCooldownBaseSeconds']){[int]$ReleaseProfile.LearningFailureCooldownBaseSeconds}else{300};if($cooldownBaseSeconds -lt 30){$cooldownBaseSeconds=30}
    $cooldownMaxSeconds=if($null -ne $ReleaseProfile.PSObject.Properties['LearningFailureCooldownMaxSeconds']){[int]$ReleaseProfile.LearningFailureCooldownMaxSeconds}else{3600};if($cooldownMaxSeconds -lt $cooldownBaseSeconds){$cooldownMaxSeconds=$cooldownBaseSeconds}
    $maxFailureCooldownRounds=if($null -ne $ReleaseProfile.PSObject.Properties['LearningMaxFailureCooldownRounds']){[int]$ReleaseProfile.LearningMaxFailureCooldownRounds}else{24};if($maxFailureCooldownRounds -lt 0){$maxFailureCooldownRounds=0}

    do{
        if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Write-RunLine INFO 'Stop file detected; ending after the last committed cycle.';Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;break}
        try{
            Write-RunLine INFO 'CYCLE_PHASE: preflight resource checks started.'
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'cycle-preflight' -Health 'RECOVERING')
            $cyclePreflight=Invoke-StreetReliabilityPreflight -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode
            Write-RunLine INFO ('CYCLE_PHASE: preflight finished; resourceHealth='+[string]$cyclePreflight.Health+'.')
            if([string]$cyclePreflight.Health -ne 'ACTIVE'){Write-RunLine WARN ('Reliability resource warning before model work: '+[string]$cyclePreflight.Health+'.')}
            $currentFingerprint=Get-StreetUnattendedRuntimeFingerprint -Transport $transport
            if([string]$currentFingerprint.Fingerprint -ne $script:LastRuntimeFingerprint){
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'runtime-revalidation' -Health 'RECOVERING')
                Write-RunLine WARN 'WAKE_REVALIDATION/runtime drift: dependency fingerprint changed at a safe cycle boundary; re-running governed transport and model-route validation.'
                $transport=Test-StreetEvolutionTransport -TimeoutSeconds 20
                foreach($agentId in @($StreetAgentId,$LouisAgentId,$ManagerAgentId)){if([string](Get-StreetDirectOllamaModelForAgent -AgentId $agentId) -ine $ExpectedModel){throw ('DETERMINISTIC_CONFIGURATION: model route drift for '+$agentId+'.')}}
                $currentFingerprint=Get-StreetUnattendedRuntimeFingerprint -Transport $transport
                $script:LastRuntimeFingerprint=[string]$currentFingerprint.Fingerprint
            }
            Write-RunLine INFO 'CYCLE_PHASE: selecting pending work (governed ledger).'
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'select-work' -Health 'RECOVERING')
            $currentWorkId=Get-StreetCurrentPendingWorkId
            Write-RunLine INFO ('CYCLE_PHASE: dispatching learning cycle; pendingWorkId='+[string]$currentWorkId+'.')
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'cycle-running' -WorkId $currentWorkId -Health 'BUSY')
            $result=Invoke-StreetLearningCycle -Paths $Paths -State $State -PackRoot $PackRoot -Mode $Mode -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$ReleaseProfile.AgentTimeoutSeconds) -CaineEvery $CaineEvery -MaxSectionPages ([int]$ReleaseProfile.MaxStudySectionPages) -MaxSectionTextChars ([int]$ReleaseProfile.MaxStudySourceChars) -Compact:$Compact
            $State.consecutiveFailureCount=0;$State.lastFailureAt='';$State.lastFailureMessage='';$hostRecoveryAttempt=0;$script:PythonIoRecoveryAttempts=0
            if([string]$result -eq 'source-limited-no-fresh-evidence'){$State.sourceLimitedStreak=[int]$State.sourceLimitedStreak+1}elseif([string]$result -in @('web','web-provisional')){$State.sourceLimitedStreak=0}
            Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'cycle-complete' -Health 'ACTIVE')
            # Hourly observability + housekeeping; both are best-effort and cannot affect the cycle result.
            if(((Get-Date)-$script:LastRunHealthAt).TotalSeconds -ge $runHealthInterval){
                $script:LastRunHealthAt=Get-Date
                $healthSnap=Write-StreetRunHealthReport -Paths $Paths -State $State -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version)
                if($null -ne $healthSnap){Write-RunLine $(if([string]$healthSnap.health -eq 'HEALTHY'){'INFO'}else{'WARN'}) ('RUN_HEALTH '+[string]$healthSnap.health+' | cycles total='+[string]$healthSnap.cycles.total+' last1h='+[string]$healthSnap.cycles.last1h+' last6h='+[string]$healthSnap.cycles.last6h+$(if($healthSnap.flags.Count -gt 0){' | '+(@($healthSnap.flags) -join '; ')}else{''}))}
                $retentionRemoved=Invoke-StreetArtifactRetention -Paths $Paths -RetentionDays $artifactRetentionDays -KeepNewest $artifactRetentionKeep
                if([int]$retentionRemoved -gt 0){Write-RunLine INFO ('Retention removed '+[string]$retentionRemoved+' raw web-research run folder(s) older than '+[string]$artifactRetentionDays+' days.')}
            }
            if(((Get-Date)-$script:LastCacheHousekeepingAt).TotalHours -ge 4){
                $script:LastCacheHousekeepingAt=Get-Date
                try{
                    $gcScript=Join-Path $PackRoot 'tools\STREET-CACHE-HOUSEKEEPING.ps1'
                    if(Test-Path -LiteralPath $gcScript -PathType Leaf){
                        $runningGc=@(Get-CimInstance Win32_Process -ErrorAction Stop|Where-Object{
                            $_.Name -eq 'powershell.exe' -and ([string]$_.CommandLine).Contains('STREET-CACHE-HOUSEKEEPING') -and ([string]$_.CommandLine).Contains($PackRoot)
                        })
                        if($runningGc.Count -eq 0){
                            $gcArgs=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$gcScript+'"'),'-Apply','-NoPause')
                            $gcProcess=Start-Process -FilePath (Get-StreetPowerShellExecutable) -ArgumentList $gcArgs -WorkingDirectory $PackRoot -WindowStyle Hidden -PassThru -ErrorAction Stop
                            Write-RunLine INFO ('Portable cache housekeeping launched asynchronously; PID='+[string]$gcProcess.Id+'; only aged owned session caches may be deleted.')
                        }else{Write-RunLine INFO 'Portable cache housekeeping already running; duplicate cleanup skipped.'}
                    }
                }catch{Write-RunLine WARN ('Portable cache housekeeping deferred: '+$_.Exception.Message)}
            }
            if([string]$result -in @('source-limited-no-fresh-evidence','review-rejected-no-acceptance','semantic-rejected-no-acceptance','transient-infrastructure-retry','transient-infrastructure-rotated','provider-cooldown-wait')){
                $noReportMessage=switch([string]$result){
                    'source-limited-no-fresh-evidence' {'No report produced; topic rotation saved.'}
                    'review-rejected-no-acceptance' {'Report preserved but not accepted after independent review; no knowledge promoted.'}
                    'semantic-rejected-no-acceptance' {'Report preserved but rejected after one bounded substantive repair; topic rotated and no knowledge was promoted.'}
                    'transient-infrastructure-retry' {'Transient web provider/runtime failure preserved the pending question; one bounded same-question retry remains.'}
                    'transient-infrastructure-rotated' {'Repeated transient web provider/runtime failure cancelled this attempt and rotated topics without blaming source history.'}
                    'provider-cooldown-wait' {'Search providers are cooling down; the pending question is preserved for the half-open retry.'}
                }
                Write-RunLine INFO ($noReportMessage+' webCycles='+[string]$State.webCycleCount+'; source history and evidence rules preserved.')
                if($Compact){[void](Write-StreetConsoleBestEffort -Text $noReportMessage -ForegroundColor 'Yellow')}
            }elseif(([string]$result).StartsWith('assessment-',[StringComparison]::OrdinalIgnoreCase)){
                $failureCooldownRound=0
                $examLevel=if([string]$result -eq 'assessment-deferred'){'WARN'}else{'PASS'}
                Write-RunLine $examLevel ('RETRIEVAL PRACTICE: '+$result+'. No new knowledge capsule promoted by this assessment step.')
                if($Compact){[void](Write-StreetConsoleBestEffort -Text ('Retention exam: '+$result) -ForegroundColor 'Cyan')}
            }elseif([string]$result -eq 'web-provisional'){
                $failureCooldownRound=0
                Write-RunLine PASS ('PROVISIONAL LEARNING PRESERVED: one-source observation needs further review; provisional='+[string]$State.provisionalWebCount+'; acceptedWeb='+[string]$State.webCycleCount+'; managerReviews='+[string]$State.managerReviewCount+'.')
            }else{
                $failureCooldownRound=0
                Write-RunLine PASS ('Committed cycle: '+$result+'. documentSections='+[string]$State.documentSectionCount+'; webCycles='+[string]$State.webCycleCount+'; managerReviews='+[string]$State.managerReviewCount+'.')
                if($Compact){[void](Write-StreetConsoleBestEffort -Text ((Get-Date).ToString('HH:mm:ss')+'  Completed: '+$result+' | PDF sections '+[string]$State.documentSectionCount+' | web '+[string]$State.webCycleCount+' | Manager '+[string]$State.managerReviewCount) -ForegroundColor 'Green')}
            }
            try{
                $audit=Invoke-StreetReviewCalibrationIfDue -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$ReleaseProfile.AgentTimeoutSeconds) -ReleaseProfile $ReleaseProfile -Compact:$Compact
                if([bool]$audit.LouisRan -or [bool]$audit.CaineRan){foreach($detail in @($audit.Details)){Write-RunLine INFO ('Calibration audit: '+[string]$detail)}}
            }catch{
                $auditControl=Get-StreetControlActionFromException -Exception $_.Exception
                if($auditControl -in @('DASHBOARD','QUIT','PAUSE')){throw}
                Write-RunLine WARN ('Scheduled calibration audit failed safely; routine learning state remains valid. '+$_.Exception.Message)
            }
            if($Once){break}
            if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){
                Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue
                Write-RunLine INFO 'Stop request detected after the committed cycle; optional governed-learning maintenance was skipped and pending work remains resumable.'
                break
            }
            Invoke-StreetLearningEvolutionIfDue -Paths $Paths -State $State -PackRoot $PackRoot
            if($result -eq 'idle-no-documents'){
                Write-RunLine INFO ('No queued documents. DocumentsOnly mode will check again in '+$IdleSeconds+' seconds.')
            }
        }catch{
            $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
            # Z/Q writes the managed-learning stop file before terminating an owned model
            # request. Treat that durable stop marker as authoritative even if an intervening
            # wrapper stripped Exception.Data from the control exception.
            $stopMarkerPresent=Test-Path -LiteralPath $Paths.StopFile -PathType Leaf
            if($controlAction -in @('DASHBOARD','QUIT','PAUSE') -or $stopMarkerPresent){
                if($stopMarkerPresent){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue}
                $resolvedAction=if($controlAction -in @('DASHBOARD','QUIT','PAUSE')){$controlAction}elseif(Test-StreetDashboardQuitRequested){'QUIT'}else{'DASHBOARD'}
                Write-RunLine INFO ('Control request '+$resolvedAction+' was received. Preserved state will resume on the next run; no failure retry was scheduled.')
                break
            }
            $failureMessage=$_.Exception.Message
            $failureClass=Get-StreetLearningFailureClassification -Message $failureMessage
            if($failureClass -eq 'TRANSIENT_PYTHON_IO'){
                $script:PythonIoRecoveryAttempts++
                if($script:PythonIoRecoveryAttempts -gt 3){throw 'PYTHON_RUNTIME_IO_PERSISTENT: P-drive Python file read failed repeatedly; inspect storage.'}
                $delay=[int](10*[Math]::Pow(3,$script:PythonIoRecoveryAttempts-1))
                Write-RunLine WARN ('PYTHON_RUNTIME_IO attempt '+$script:PythonIoRecoveryAttempts+'/3; preserved work; retry after '+$delay+' seconds.')
                if($Once){throw}
                if(-not(Wait-StreetControllerResponsive -Seconds $delay -StopFile $Paths.StopFile)){break}
                continue
            }
            if($failureClass -eq 'RESOURCE_PRESSURE'){
                $resourceRetrySeconds=[int]$ReleaseProfile.ReliabilityResourcePressureRetrySeconds
                if($resourceRetrySeconds -le 0){$resourceRetrySeconds=60}
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'resource-pressure' -Health 'RECOVERING')
                Write-RunLine WARN ('RESOURCE_PRESSURE: '+$failureMessage+' | pending work preserved; resource pressure did not increment the learning failure streak; nextAdmissionCheckSeconds='+[string]$resourceRetrySeconds+'.')
                if($Once){throw}
                $resourceWaitCompleted=Wait-StreetControllerResponsive -Seconds $resourceRetrySeconds -StopFile $Paths.StopFile -HeartbeatIntervalSeconds ([Math]::Min(30,[Math]::Max(5,$resourceRetrySeconds)))
                if(-not $resourceWaitCompleted){if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue};Write-RunLine INFO 'Stop request detected during resource-pressure wait; ending with pending work preserved.';break}
                continue
            }
            if($failureClass -eq 'TRANSIENT_HOST_RUNTIME'){
                $hostRecoveryAttempt++
                $recovery=Invoke-StreetOpenClawCleanupRecovery -AttemptCount $hostRecoveryAttempt
                $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $hostRecoveryAttempt
                $hostRetrySeconds=if([int]$recovery.NextRetrySeconds -gt 0){[int]$recovery.NextRetrySeconds}else{[int]$policy.NextRetrySeconds}
                $phase=[string]$recovery.Phase
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'openclaw-host-recovery' -Health $(if($phase -eq 'DEGRADED'){'DEGRADED'}else{'RECOVERING'}))
                if([bool]$recovery.ShouldLog){Write-RunLine WARN ('TRANSIENT_HOST_RUNTIME cleanup attempt='+[string]$hostRecoveryAttempt+' phase='+$phase+': '+$failureMessage+' | pending work preserved; OpenClaw/Windows cleanup/runtime recovery did not increment the learning failure streak; retryInSeconds='+[string]$hostRetrySeconds+'.')}
                if($Once){throw}
                $hostWaitCompleted=Wait-StreetControllerResponsive -Seconds $hostRetrySeconds -StopFile $Paths.StopFile -HeartbeatIntervalSeconds ([Math]::Min(30,[Math]::Max(5,$hostRetrySeconds)))
                if(-not $hostWaitCompleted){if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue};Write-RunLine INFO 'Stop request detected during OpenClaw/Windows host recovery; ending with pending work preserved.';break}
                continue
            }
            if($failureClass -in @('REVIEW_ROUTING','REVIEW_ROUTING_TRANSPORT')){
                $routingRetrySeconds=[Math]::Max(10,[int]$IdleSeconds)
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'manager-routing-deferred' -Health 'RECOVERING')
                $routingLabel=if($failureClass -eq 'REVIEW_ROUTING_TRANSPORT'){'REVIEW_ROUTING_TRANSPORT'}else{'REVIEW_ROUTING'}
                Write-RunLine WARN ($routingLabel+': '+$failureMessage+' | manager review/work preserved; no approval inferred; routing transport/ambiguity did not increment the learning failure streak; retrying only the preserved manager route after '+[string]$routingRetrySeconds+' seconds.')
                Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
                if($Once){throw}
                $routingWaitCompleted=Wait-StreetControllerResponsive -Seconds $routingRetrySeconds -StopFile $Paths.StopFile -HeartbeatIntervalSeconds ([Math]::Min(30,[Math]::Max(5,$routingRetrySeconds)))
                if(-not $routingWaitCompleted){if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue};Write-RunLine INFO 'Stop request detected during manager-routing wait; ending with pending review preserved.';break}
                continue
            }
            if($failureClass -eq 'STATE_CORRUPTION'){
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'state-corruption' -Health 'RECOVERING')
                Write-RunLine FAIL ('STATE_CORRUPTION: durable-state integrity failure is fail-closed and will not consume three identical learning retries. '+$failureMessage)
                throw ('STATE_CORRUPTION: '+$failureMessage)
            }
            $failedWorkId=Get-StreetCurrentPendingWorkId
            if(-not [string]::IsNullOrWhiteSpace($failedWorkId)){
                $fingerprintResult=Register-StreetFailureFingerprint -Release ([string]$ReleaseProfile.Version) -WorkId $failedWorkId -Stage 'learning-cycle' -FailureClass $failureClass -ErrorSignature $failureMessage -StateBase $script:ReliabilityStateBase
                if([bool]$fingerprintResult.Quarantined){
                    Write-RunLine WARN ('WORK_QUARANTINED: exact failure repeated for work='+$failedWorkId+'; this item will not consume another long identical retry. fingerprint='+[string]$fingerprintResult.Fingerprint)
                    try{
                        $pending=@(Get-StreetPendingWebWork -Paths $Paths|Where-Object{[string]$_.id -eq $failedWorkId}|Select-Object -First 1)
                        if($pending.Count -gt 0){
                            $quarantinedQuestion=if($null -ne $pending[0].PSObject.Properties['question']){([string]$pending[0].question).Trim()}else{''}
                            [void](Set-StreetWebWorkStage -Paths $Paths -Work $pending[0] -Status 'rejected' -Details @{reason='WORK_QUARANTINED';failureFingerprint=[string]$fingerprintResult.Fingerprint})
                            if(-not[string]::IsNullOrWhiteSpace($quarantinedQuestion)){
                                $nextAfterQuarantine=Advance-StreetLearningWebQuestion -State $State -CurrentQuestion $quarantinedQuestion -Paths $Paths -StreetAgentId $StreetAgentId -SkipCuriosity
                                Write-RunLine INFO ('WORK_QUARANTINED topic rotated without another model turn; nextQuestion='+[string]$nextAfterQuarantine)
                            }
                        }
                    }catch{Write-RunLine WARN ('WORK_QUARANTINED journal transition could not be recorded; preserving fail-closed state. '+[string]$_.Exception.Message)}
                    $State.consecutiveFailureCount=0;$State.lastFailureAt='';$State.lastFailureMessage=''
                    Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
                    if($Once){throw ('WORK_QUARANTINED: '+$failureMessage)}
                    continue
                }
            }
            $State.consecutiveFailureCount=[int]$State.consecutiveFailureCount+1
            $State.lastFailureAt=(Get-Date).ToString('o');$State.lastFailureMessage=$failureMessage
            $limitReached=([int]$State.consecutiveFailureCount -ge $MaxConsecutiveFailures)
            $streakDetail='failureStreak='+[string]$State.consecutiveFailureCount+' | stopLimit='+[string]$MaxConsecutiveFailures+' | limitReached='+$(if($limitReached){'YES'}else{'NO'})+' | failureClass='+$failureClass+' | preservedState=YES'
            Write-RunLine FAIL ($failureMessage+' | '+$streakDetail)
            Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
            if($Once){throw}
            if($failureClass -eq 'DETERMINISTIC_CONFIGURATION'){throw ('Deterministic runtime/configuration failure. Stopping immediately; retry sleep is not useful. '+$failureMessage+' Inspect '+$LatestPath)}
            if($failureClass -eq 'TERMINAL_SEMANTIC'){throw ('Periodic Manager semantic result is terminal for this cycle after its bounded internal safeguards. The controller stopped immediately instead of burning three identical cycle retries. Inspect '+$LatestPath)}
            if($limitReached -and -not $CertificationMode -and $failureClass -in @('UNKNOWN_BOUNDED','TRANSIENT_INFRASTRUCTURE') -and $failureCooldownRound -lt $maxFailureCooldownRounds){
                $failureCooldownRound++
                $cooldownSeconds=[int][Math]::Min([double]$cooldownMaxSeconds,[double]$cooldownBaseSeconds*[Math]::Pow(2,[Math]::Min(10,$failureCooldownRound-1)))
                [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'failure-cooldown' -Health 'DEGRADED')
                Write-RunLine WARN ('FAILURE_COOLDOWN round='+[string]$failureCooldownRound+'/'+[string]$maxFailureCooldownRounds+': '+[string]$MaxConsecutiveFailures+' consecutive '+$failureClass+' failures; pending work preserved; staying alive and retrying after '+[string]$cooldownSeconds+' seconds. A successful committed cycle resets this escalation.')
                $State.consecutiveFailureCount=0
                Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
                $cooldownCompleted=Wait-StreetControllerResponsive -Seconds $cooldownSeconds -StopFile $Paths.StopFile -HeartbeatIntervalSeconds 30
                if(-not $cooldownCompleted){if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue};Write-RunLine INFO 'Stop request detected during failure cooldown; ending with pending work preserved.';break}
                continue
            }
            if($limitReached){throw ('Maximum consecutive cycle failures reached ('+$MaxConsecutiveFailures+'). The controller stopped rather than retrying indefinitely. Inspect '+$LatestPath)}
            Write-RunLine WARN ('Cycle failed safely; state was preserved. failureClass='+$failureClass+' | nextAction=RETRY_BOUNDED | retryInSeconds='+[string]$IdleSeconds+'.')
        }
        if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;Write-RunLine INFO 'Stop request detected before retry wait; ending now with pending work preserved.';break}
        $sleepSeconds=$IdleSeconds
        if([string]$result -eq 'provider-cooldown-wait' -and $null -ne $State.PSObject.Properties['webProviderCooldownUntilUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$State.webProviderCooldownUntilUtc)){
            $sleepSeconds=Get-StreetProviderCooldownWaitSeconds -CooldownUntilUtc ([string]$State.webProviderCooldownUntilUtc) -MaxSeconds 1800
            Write-RunLine INFO ('PROVIDER_COOLDOWN wait: retryAtUtc='+[string]$State.webProviderCooldownUntilUtc+'; nextCycleInSeconds='+[string]$sleepSeconds+'. Pending question remains unchanged.')
        }elseif([int]$State.sourceLimitedStreak -gt 0){$sleepSeconds=Get-StreetSourceLimitedDelaySeconds -Streak ([int]$State.sourceLimitedStreak) -BaseSeconds $IdleSeconds;Write-RunLine INFO ('SOURCE_LIMITED cooldown: streak='+[string]$State.sourceLimitedStreak+'; nextCycleInSeconds='+[string]$sleepSeconds+'.')}
        $waitingHeartbeat=Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'waiting' -Health 'ACTIVE'
        $waitCompleted=Wait-StreetControllerResponsive -Seconds $sleepSeconds -StopFile $Paths.StopFile
        if(-not $waitCompleted){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;Write-RunLine INFO 'Stop request detected during wait; ending now with pending work preserved.';break}
        $discontinuity=Get-StreetTimeDiscontinuity -PreviousHeartbeat $waitingHeartbeat -ForwardGapSeconds ($sleepSeconds+180)
        if([bool]$discontinuity.Detected){
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'wake-revalidation' -Health 'RECOVERING')
            Write-RunLine WARN ('WAKE_REVALIDATION: detected '+[string]$discontinuity.Reason+' gapSeconds='+[string]$discontinuity.GapSeconds+'; revalidating disk, memory, transport, and model route before continuing.')
            # After sleep/wake Python, AV and the OpenClaw gateway are often cold; a failure here must not end the run. The next cycle re-validates the runtime fingerprint and model route at its own boundary.
            try{
                [void](Invoke-StreetReliabilityPreflight -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode)
                $transport=Test-StreetEvolutionTransport -TimeoutSeconds 20
                foreach($agentId in @($StreetAgentId,$LouisAgentId,$ManagerAgentId)){if([string](Get-StreetDirectOllamaModelForAgent -AgentId $agentId) -ine $ExpectedModel){throw ('DETERMINISTIC_CONFIGURATION: model route changed during wake recovery for '+$agentId+'.')}}
            }catch{Write-RunLine WARN ('WAKE_REVALIDATION deferred (will be re-checked at the next cycle boundary): '+[string]$_.Exception.Message)}
            [void](Write-StreetControllerHeartbeat -StateBase $script:ReliabilityStateBase -Release ([string]$ReleaseProfile.Version) -SessionId $script:ReliabilitySessionId -Mode $Mode -Phase 'recovered' -Health 'ACTIVE')
        }
    }while($true)
}catch{
    $fatalError=$_
    $fatalMessage=[string]$fatalError.Exception.Message
    $fatalStack=[string]$fatalError.ScriptStackTrace
    $fallbackText=((Get-Date).ToString('o')+' [FAIL] '+$fatalMessage+[Environment]::NewLine+'ScriptStackTrace: '+$fatalStack+[Environment]::NewLine)
    try{
        $fallbackDir=Join-Path $script:ReliabilityStateBase 'runtime'
        if(-not(Test-Path -LiteralPath $fallbackDir -PathType Container)){[IO.Directory]::CreateDirectory($fallbackDir)|Out-Null}
        [IO.File]::WriteAllText((Join-Path $fallbackDir 'UNATTENDED-FATAL-LATEST.txt'),$fallbackText,(New-Object Text.UTF8Encoding($false)))
    }catch{}
    try{Write-RunLine FAIL $fatalMessage}catch{
        $loggerFailure=[string]$_.Exception.Message
        try{[void](Write-StreetConsoleBestEffort -Text ('FATAL: '+$fatalMessage+' | primary logger also failed: '+$loggerFailure) -ForegroundColor 'Red')}catch{}
    }
    if(Get-Command Write-StreetOperatorPath -CommandType Function -ErrorAction SilentlyContinue){try{Write-StreetOperatorPath -Label 'Primary log' -Path $LatestPath}catch{}}
    if(-not $NoPause){try{[void](Read-Host 'Press Enter to close')}catch{}}
    exit 1
}finally{
    if($null -ne $LockRecord){Exit-StreetLearningLock -Paths $Paths -LockRecord $LockRecord}
    if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}
    if($CertificationMode){$env:STREET_ADVISORY_HOME=$script:OriginalStreetAdvisoryHome}
}
Write-RunLine PASS 'Unattended controller stopped cleanly.'
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
