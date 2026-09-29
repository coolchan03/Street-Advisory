[CmdletBinding()]
param([switch]$NoPause)
$PackRoot=$PSScriptRoot
$sourceValidationPath=Join-Path $PackRoot 'lib\SourceValidation.ps1'
if(-not(Test-Path -LiteralPath $sourceValidationPath -PathType Leaf)){throw 'RUNTIME_DEPENDENCY_MISSING: lib\SourceValidation.ps1'}
. $sourceValidationPath
[void](Assert-StreetPowerShellSourceTree -Root $PackRoot)
foreach($m in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\HostAdapter.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\AgentContextProfile.ps1','lib\OpenClawConfigMutation.ps1','lib\LearnerMigration.ps1')){
    $modulePath=Join-Path $PackRoot $m
    if(-not(Test-Path -LiteralPath $modulePath -PathType Leaf)){throw ('RUNTIME_DEPENDENCY_MISSING: '+$m)}
    try{. $modulePath}catch{throw ('RUNTIME_DEPENDENCY_LOAD_FAILED: '+$m+' | '+$_.Exception.Message)}
}
$ReleaseProfile=Get-StreetAdvisoryReleaseProfile
$LearnerProfile=Get-StreetAdvisoryLearnerProfile
$ManagedAgentIds=@(Get-StreetAdvisoryRequiredAgentIds)
$model=[string]$ReleaseProfile.CertificationModel
$runtimeTag=[string]$ReleaseProfile.OllamaRuntimeTag
$sourceModel=[string]$ReleaseProfile.DeepSeekSourceModel
$providerModel=[string]$ReleaseProfile.CertificationProviderModel
$ollamaApiTimeout=[int]$ReleaseProfile.OllamaApiTimeoutSeconds
$preferredContext=[int]$ReleaseProfile.PreferredContextTokens
$standardContext=[int]$ReleaseProfile.AdaptiveStandardContextTokens
$extendedContext=[int]$ReleaseProfile.AdaptiveExtendedContextTokens
Write-Host ('='*92);Write-Host ('STREET ADVISORY v'+[string]$ReleaseProfile.Version+' - RUNTIME / MODEL CHECK');Write-Host ('='*92)
$runtimeConfigPath=Get-StreetOpenClawConfigFilePath
$runtimeConfig=$null
$configReadable=$false
$configReadMode='unavailable'
try{
    if([string]::IsNullOrWhiteSpace([string]$runtimeConfigPath)){throw 'active OpenClaw config path could not be resolved'}
    $runtimeConfig=Read-StreetOpenClawConfigObject -Path $runtimeConfigPath
    $configReadable=$true;$configReadMode='direct-json'
    Write-Host "OpenClaw config: READABLE (direct JSON) | $runtimeConfigPath" -ForegroundColor Green
}catch{Write-Host "OpenClaw config: direct JSON parse unavailable | $($_.Exception.Message) | trying the bounded local OpenClaw config parser for agent/runtime checks" -ForegroundColor Yellow}
$openClawPath=[string](Get-StreetBoundOpenClawExecutablePath)
$openClawAvailable = (-not [string]::IsNullOrWhiteSpace($openClawPath)) -and (Test-Path -LiteralPath $openClawPath -PathType Leaf)
Write-Host ('OpenClaw CLI : '+$(if($openClawAvailable){'PRESENT'}else{'MISSING'})) -ForegroundColor $(if($openClawAvailable){'Green'}else{'Red'})
$openClawVersion='unavailable'
if($openClawAvailable){
    try{
        $versionProbe=Invoke-StreetOpenClawCapture -Arguments @('--version') -TimeoutSeconds 15 -Activity 'Checking OpenClaw version'
        if($versionProbe.Success -and -not [string]::IsNullOrWhiteSpace([string]$versionProbe.Output)){$openClawVersion=([string]$versionProbe.Output -split '\r?\n'|Select-Object -First 1).Trim()}else{$openClawVersion='unknown (bounded version probe failed)'}
    }catch{$openClawVersion='unknown (bounded version probe failed)'}
}
Write-Host ('OpenClaw ver : '+$openClawVersion) -ForegroundColor DarkGray
$agentTopology=$null;$agentTopologyOk=$false
try{
    $agentTopology=Get-StreetOpenClawAgentTopology;$agentTopologyOk=[bool]$agentTopology.Exact
    Write-Host ('Agents     : '+$(if($agentTopologyOk){'PASS'}else{'FAIL'})+' | '+[string]$agentTopology.Detail) -ForegroundColor $(if($agentTopologyOk){'Green'}else{'Red'})
    if(-not $configReadable -and $agentTopologyOk){
        $configReadable=$true;$configReadMode='local-config-parser'
        Write-Host 'OpenClaw config: USABLE via bounded local config parser (JSON5/include compatible for registry/runtime checks); direct full-config policy inspection is skipped.' -ForegroundColor Green
    }
}catch{Write-Host ('Agents     : FAIL | '+$_.Exception.Message) -ForegroundColor Red}
$routeOk=$true
foreach($id in $ManagedAgentIds){
    $configured=Get-StreetDirectOllamaModelForAgent -AgentId $id
    Write-Host ($id.PadRight(8)+' model: '+$configured)
    if([string]$configured -ine $model){$routeOk=$false}
}
if(-not $routeOk){Write-Host ('Expected DeepSeek route: '+$model+'. Use dashboard F/diagnostics to inspect the OpenClaw/Ollama route before learning.') -ForegroundColor Yellow}
Write-Host ('Model ID   : OpenClaw alias='+$model+' | provider='+$providerModel+' | Ollama tag='+$runtimeTag)
$controllerTransport=[string]$ReleaseProfile.ControllerWorkTransport
$controllerTransportOk=($controllerTransport -eq 'direct-ollama' -and (Get-Command Invoke-StreetDirectOllamaControllerCaptureMonitored -CommandType Function -ErrorAction SilentlyContinue) -and (Get-Command Invoke-StreetDirectOllamaJsonStreamMonitored -CommandType Function -ErrorAction SilentlyContinue))
$neutralOllamaCwd=''
$neutralCwdOk=$false
try{
    $neutralOllamaCwd=[System.IO.Path]::GetFullPath((Get-StreetOllamaNeutralWorkingDirectory))
    $packageFull=[System.IO.Path]::GetFullPath($PackRoot).TrimEnd('\')+[System.IO.Path]::DirectorySeparatorChar
    $neutralFull=$neutralOllamaCwd.TrimEnd('\')+[System.IO.Path]::DirectorySeparatorChar
    $expectedNeutralCwd=[System.IO.Path]::GetFullPath((Join-Path (Get-StreetAdvisoryHome) 'runtime\ollama-cwd'))
    $neutralCwdOk=(-not $neutralFull.StartsWith($packageFull,[System.StringComparison]::OrdinalIgnoreCase) -and $neutralOllamaCwd -eq $expectedNeutralCwd)
}catch{Write-Host ('Runtime note : neutral Ollama working-directory validation unavailable | '+$_.Exception.Message) -ForegroundColor Yellow}
Write-Host ('Learner    : '+[string]$LearnerProfile.DisplayName+' | agentId='+[string]$LearnerProfile.AgentId+' | objective='+[string]$LearnerProfile.ObjectiveId+' | pack='+[string]$LearnerProfile.ObjectiveDisplayName) -ForegroundColor Cyan
Write-Host ('Learner cfg: schema='+[string]$LearnerProfile.SchemaVersion+' | source='+[string]$LearnerProfile.Source+' | '+[string]$LearnerProfile.ConfigPath) -ForegroundColor DarkGray
try{$migrationStatus=Get-StreetAdvisoryLearnerMigrationStatus;Write-Host ('Learner txn: '+[string]$migrationStatus.Status+' | rollback='+[string]$migrationStatus.RollbackAvailable+' | '+[string]$migrationStatus.Detail) -ForegroundColor DarkGray}catch{Write-Host ('Learner txn: status unavailable | '+$_.Exception.Message) -ForegroundColor Yellow}
Write-Host ('Controller : '+$(if($controllerTransportOk){'PASS - automated learner/Louis/Caine work streams directly through Ollama'}else{'FAIL - expected direct-ollama automated work transport'})) -ForegroundColor $(if($controllerTransportOk){'Green'}else{'Red'})
Write-Host ('Direct wait : first chunk '+[string]$ReleaseProfile.ControllerDirectNoFirstChunkSeconds+'s | chunk stall '+[string]$ReleaseProfile.ControllerDirectChunkStallSeconds+'s | adaptive context '+[string]$standardContext+'/'+[string]$extendedContext+' | certified max '+[string]$preferredContext+' | thinking off')
Write-Host ('Ollama CWD  : '+$(if($neutralCwdOk){'PASS - '+$neutralOllamaCwd}else{'FAIL - neutral runtime working directory was not proven outside the package'})) -ForegroundColor $(if($neutralCwdOk){'Green'}else{'Red'})
try{Write-Host ('Ollama URL : '+(Get-StreetOllamaBaseUri))}catch{Write-Host ('Ollama URL : INVALID OLLAMA_HOST - '+$_.Exception.Message) -ForegroundColor Red}
Write-Host ('Source     : '+$sourceModel) -ForegroundColor DarkGray
Write-Host 'Math guard : CONTROLLER - deterministic decimal validation of explicit arithmetic; no model calculator/tool calling is required.' -ForegroundColor Green
$runtimeProcessTable=@()
$runtimeProcessTableAvailable=$false
$runtimeProcessTableError=''
$topology=$null
$namedFallback=@()
try{
    $runtimeProcessTable=@(Get-StreetProcessTable)
    $runtimeProcessTableAvailable=$true
    $topology=(Get-StreetOllamaTopologySnapshot -ProcessTable $runtimeProcessTable -AllowNativeParentFallback).Topology
    $namedFallback=@(Get-StreetOllamaNamedProcessFallback)
}catch{
    $runtimeProcessTableError=[string]$_.Exception.Message
    Write-Host ('Process view : UNAVAILABLE - '+$runtimeProcessTableError+' | process-dependent status is UNKNOWN; no second process-table scan will be attempted.') -ForegroundColor Red
}
$apiHealth=Test-StreetOllamaApiHealth -TimeoutSeconds $ollamaApiTimeout
$ollamaVersion='unavailable'
if($apiHealth.Success){
    try{
        $ollamaVersionReply=Invoke-RestMethod -Uri ((Get-StreetOllamaBaseUri)+'/api/version') -Method Get -TimeoutSec $ollamaApiTimeout -ErrorAction Stop
        if($null -ne $ollamaVersionReply -and -not [string]::IsNullOrWhiteSpace([string]$ollamaVersionReply.version)){$ollamaVersion=[string]$ollamaVersionReply.version}else{$ollamaVersion='unknown'}
    }catch{$ollamaVersion='unknown (version endpoint unavailable)'}
}
Write-Host ('Ollama ver  : '+$ollamaVersion) -ForegroundColor DarkGray
if($apiHealth.Success){
    $running=Get-StreetOllamaRunningModels -TimeoutSeconds $ollamaApiTimeout
    $runningText=if($running.Success -and @($running.Models).Count -gt 0){@($running.Models) -join ', '}elseif($running.Success){'none loaded'}else{'unknown'}
    Write-Host ('Ollama API : ONLINE | health probe='+[string]$apiHealth.LatencyMs+' ms | running='+$runningText) -ForegroundColor Green
}else{
    if($runtimeProcessTableAvailable){
        $safeAttached=($topology.ServerCount -eq 1 -and $topology.AttachedRunnerCount -eq 1 -and (Test-StreetOllamaProcessTopologySafe -Topology $topology))
        if($safeAttached){Write-Host ('Ollama API : BUSY/API DELAYED | one safe attached runner remains | '+[string]$apiHealth.Error) -ForegroundColor Yellow}
        elseif($namedFallback.Count -gt 0){Write-Host ('Ollama API : DOWN/UNREACHABLE | process(es) still exist; automatic duplicate start is blocked | '+[string]$apiHealth.Error) -ForegroundColor Red}
        else{Write-Host ('Ollama API : DOWN/UNREACHABLE | no Ollama process detected | '+[string]$apiHealth.Error) -ForegroundColor Red}
    }else{Write-Host ('Ollama API : DOWN/UNREACHABLE | process topology unavailable | '+[string]$apiHealth.Error) -ForegroundColor Red}
}
$topologyOk=$false
if($runtimeProcessTableAvailable){
    $topologyAssessment=Get-StreetOllamaTopologyAssessment -Topology $topology -ApiHealthy $apiHealth.Success
    $topologyOk=[bool]$topologyAssessment.SafeForNewTurn
    $topologyColor=if($topologyOk){'Green'}else{'Red'}
    Write-Host ('Ollama mode: '+[string]$topologyAssessment.Mode) -ForegroundColor $topologyColor
    Write-Host ('Ollama proc: servers='+[string]$topology.ServerCount+' | desktop app='+[string]$topology.DesktopSupervisorCount+' | model runners='+[string]$topology.RunnerCount+' | attached='+[string]$topology.AttachedRunnerCount+' | nonserial='+[string]$topology.NonSerialRunnerCount+' | definite orphans='+[string]$topology.DefiniteOrphanCount+' | foreign/ambiguous='+[string]($topology.ForeignRunnerCount+$topology.ForeignDesktopSupervisorCount)) -ForegroundColor $topologyColor
    if($topology.ServerCount -gt 1 -and $topology.DesktopSupervisorCount -gt 0){Write-Host 'Likely cause : Ollama Windows desktop supervisor is present and can respawn ollama.exe serve. Dashboard [O] is designed to stop the recognized supervisor first, then restart one standalone server.' -ForegroundColor Yellow}
    if(-not $topologyOk){Write-Host 'Unsafe Ollama topology. Use dashboard [O] Recover Ollama; F is read-only and will not broadly kill processes.' -ForegroundColor Red}
}else{
    Write-Host 'Ollama mode: UNKNOWN - process snapshot unavailable.' -ForegroundColor Red
    Write-Host 'Ollama proc: UNKNOWN - process snapshot unavailable.' -ForegroundColor Red
}
Write-Host ('Watchdog   : one DeepSeek inference at a time | direct first/chunk '+[string]$ReleaseProfile.ControllerDirectNoFirstChunkSeconds+'s/'+[string]$ReleaseProfile.ControllerDirectChunkStallSeconds+'s | task hard floor/max '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawHardTurnFloorSeconds))+'/'+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawHardTurnCeilingSeconds))+' | one owned-run recovery retry')
Write-Host ('OpenClaw guard: provider timeout '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawProviderTimeoutSeconds))+' | agent timeout '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds))+' | stuck warn/abort '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawStuckSessionWarnMs/1000.0))+'/'+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawStuckSessionAbortMs/1000.0))+' | Gateway session abort before forced retry cleanup')
$inference=$null
$inferenceOk=$false
if($runtimeProcessTableAvailable){
    try{
        $inference=Get-StreetInferenceSystemStatus -ProcessTable $runtimeProcessTable
        $inferenceOk=(@($inference.Orphans).Count -eq 0 -and @($inference.Uncoordinated).Count -eq 0)
        if(@($inference.Orphans).Count -gt 0){Write-Host ('Inference   : ORPHANED monitored runner PID(s): '+(@($inference.Orphans|ForEach-Object{[string]$_.ProcessId}) -join ', ')+' | next model call can clean only these definite orphans') -ForegroundColor Red}
        elseif(@($inference.Uncoordinated).Count -gt 0){Write-Host ('Inference   : BLOCKED by older/uncoordinated runner PID(s): '+(@($inference.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ', ')+' | no second model request will start') -ForegroundColor Red}
        elseif($inference.SlotActive){Write-Host ('Inference   : BUSY/coordinated | agent='+[string]$inference.Owner.agentId+' | session='+[string]$inference.Owner.sessionLabel+' | owner PID='+[string]$inference.Owner.pid) -ForegroundColor Yellow}
        else{Write-Host 'Inference   : FREE | no Street Advisory DeepSeek turn owns the slot' -ForegroundColor Green}
    }catch{Write-Host ('Inference   : STATUS ERROR - '+$_.Exception.Message) -ForegroundColor Red}
}else{Write-Host 'Inference   : UNKNOWN - process snapshot unavailable; no second process-table scan was attempted.' -ForegroundColor Red}
$active=@(Get-StreetRuntimeActiveOperations|Where-Object{$_.ProcessAlive})
if($active.Count -gt 0){
    $current=$active[0];Write-Host ('Current AI  : '+[string]$current.Record.activity+' | '+[string]$current.Record.phase)
    $currentProgress=if([bool]$current.Timing.EstimateExceeded){[string]$current.Timing.ProgressBar+' PAST ESTIMATE'}else{[string]$current.Timing.ProgressBar+' ~'+[string]$current.Timing.EstimatedPercentComplete+'%'}
    Write-Host ('Progress    : '+$currentProgress+' | '+[string]$current.Timing.ProgressBasis)
    Write-Host ('Timing      : elapsed '+[string]$current.Timing.Elapsed+' | avg '+[string]$current.Timing.Average+' | remaining '+[string]$current.Timing.EstimatedRemaining+' | finish ~'+[string]$current.Timing.ExpectedFinishLocal+' | '+[string]$current.Timing.Status)
    Write-Host ('Action      : '+[string]$current.Timing.SuggestedAction)
    Write-Host ('Progress sig: automated controller work uses real Ollama stream chunks; dashboard chat still treats OpenClaw --json stdout as final-response only. Active hard limits remain authoritative.')
}else{Write-Host 'Current AI  : idle'}
$averages=@(Get-StreetRuntimeAgentAverages)
Write-Host ('History     : '+(@($averages|ForEach-Object{[string]$_.Agent+'='+[string]$_.Average+' (n='+[string]$_.Count+')'}) -join ' | '))
$gpuAssessment=Get-StreetOllamaGpuRuntimeAssessment -Model $runtimeTag
$state=$gpuAssessment.State
$requestedContext=0
if($active.Count -gt 0 -and $null -ne $active[0].Record.PSObject.Properties['selectedContextTokens']){try{$requestedContext=[int]$active[0].Record.selectedContextTokens}catch{$requestedContext=0}}
$loadedContext=[int]$gpuAssessment.ContextTokens
$requestedText=if($requestedContext -gt 0){[string]$requestedContext}else{'adaptive/idle'}
$loadedText=if($loadedContext -gt 0){[string]$loadedContext}else{'none'}
Write-Host ('Context cfg : standard='+[string]$standardContext+' | extended='+[string]$extendedContext+' | requested='+$requestedText+' | loaded='+$loadedText)
if($requestedContext -gt 0 -and $loadedContext -gt 0 -and $requestedContext -ne $loadedContext){Write-Host ('CONTEXT MISMATCH: controller requested '+[string]$requestedContext+' but Ollama reports loaded '+[string]$loadedContext+'. Preserve diagnostics before recovery.') -ForegroundColor Red}
Write-Host ('Ollama state: active='+[string]$gpuAssessment.Active+' | processor='+[string]$gpuAssessment.Processor+' | gpu='+[string]$gpuAssessment.GpuPercent+'% | context='+[string]$gpuAssessment.ContextTokens+' | gpu-env-proven='+[string]$gpuAssessment.EnvironmentProven+' | diagnosis='+[string]$gpuAssessment.Diagnosis)
if(-not [bool]$gpuAssessment.Active){
    if([string]$gpuAssessment.Diagnosis -eq 'MODEL_IDLE_SERVER_ENV_UNPROVEN'){
        Write-Host ('DeepSeek is idle and the running Ollama server was not proven to have been started with the GPU-enabled Street Advisory server environment. Normal automated turns select '+[string]$standardContext+' or '+[string]$extendedContext+' context from packet need. If an extended 50K turn loads CPU-only, dashboard [O] can rebuild one safe server and use a certified-50K GPU prewarm as the worst-case diagnostic.') -ForegroundColor Yellow
    }else{
        Write-Host ('DeepSeek is not currently loaded. The next automated controller turn may load STANDARD32K or EXTENDED50K from packet need; dashboard chat retains the configured '+[string]$preferredContext+' ceiling.') -ForegroundColor Yellow
    }
}elseif([int]$gpuAssessment.GpuPercent -gt 0){
    if([int]$gpuAssessment.ContextTokens -ge $extendedContext){
        Write-Host ('GPU acceleration is active at EXTENDED50K ('+[string]$gpuAssessment.ContextTokens+'): '+[string]$gpuAssessment.Processor+'. Mixed CPU/GPU is valid for this Q5 runtime; 100% GPU is not required.') -ForegroundColor Green
    }elseif([int]$gpuAssessment.ContextTokens -ge $standardContext){
        Write-Host ('GPU acceleration is active at STANDARD32K ('+[string]$gpuAssessment.ContextTokens+'): '+[string]$gpuAssessment.Processor+'. This is a valid normal automated-turn allocation; qualifying packets escalate to EXTENDED50K.') -ForegroundColor Green
    }else{
        Write-Host ('GPU acceleration is active ('+[string]$gpuAssessment.Processor+') but the loaded context '+[string]$gpuAssessment.ContextTokens+' is below the supported STANDARD32K floor '+[string]$standardContext+'. Preserve diagnostics; the next managed turn should reload at an adaptive supported tier.') -ForegroundColor Yellow
    }
}elseif([string]$gpuAssessment.Diagnosis -eq 'CPU_ONLY_SERVER_ENV_UNPROVEN'){
    Write-Host ('DeepSeek is CPU-only at '+[string]$gpuAssessment.ContextTokens+' context, and this Ollama server was not proven to have been started with the GPU-enabled Street Advisory server environment. This commonly means Ollama was already running outside Street Advisory before the turn. Dashboard [O] performs one explicit safe GPU-environment rebuild plus certified-50K prewarm; F itself is read-only.') -ForegroundColor Red
}elseif([string]$gpuAssessment.Diagnosis -eq 'CPU_ONLY_GPU_BACKEND_NOT_SELECTED'){
    Write-Host ('DeepSeek is CPU-only even though Street Advisory proves this server was started with OLLAMA_VULKAN=1 and OLLAMA_IGPU_ENABLE=1. The active context may legitimately be STANDARD32K or EXTENDED50K; this points to Ollama/GPU backend or driver selection rather than adaptive context. Preserve diagnostics and inspect Ollama/driver state before further recovery.') -ForegroundColor Red
}else{
    Write-Host ('DeepSeek processor allocation could not be classified cleanly: '+[string]$gpuAssessment.Processor+'. Supported managed context tiers are STANDARD32K='+[string]$standardContext+' and EXTENDED50K='+[string]$extendedContext+'; preserve diagnostics.') -ForegroundColor Yellow
}
$leanEnabled=$false
if($null -ne $runtimeConfig){
    try{
        if($null -ne $runtimeConfig.agents -and $null -ne $runtimeConfig.agents.defaults -and $null -ne $runtimeConfig.agents.defaults.experimental -and $null -ne $runtimeConfig.agents.defaults.experimental.PSObject.Properties['localModelLean']){$leanEnabled=[bool]$runtimeConfig.agents.defaults.experimental.localModelLean}
    }catch{}
}
Write-Host ('Lean prompt : '+$(if($leanEnabled){'ENABLED - heavyweight optional OpenClaw tool surface is reduced'}else{'NOT CONFIRMED - the current release will keep compact managed role blocks, but smaller local models may see extra tool/system overhead'})) -ForegroundColor $(if($leanEnabled){'Green'}else{'Yellow'})
if(Get-Command Get-StreetOpenClawAgentDiscoveryStatus -CommandType Function -ErrorAction SilentlyContinue){
    $agentDiscovery=Get-StreetOpenClawAgentDiscoveryStatus
    Write-Host ('Agent registry: '+[string]$agentDiscovery.Source+' | count '+[string]$agentDiscovery.Count+' | CLI fallback '+$(if([bool]$agentDiscovery.UsedCli){'YES'}else{'NO'})) -ForegroundColor $(if([bool]$agentDiscovery.UsedCli){'Yellow'}else{'Green'})
}
$timeoutPolicyOk=$false
if($null -ne $runtimeConfig){
    try{
        $timeoutPolicyTest=Test-StreetConfigRuntimeTimeoutPolicy -Config $runtimeConfig -ProviderTimeoutSeconds ([int]$ReleaseProfile.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$ReleaseProfile.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$ReleaseProfile.OpenClawStuckSessionAbortMs) -SupportsStuckSessionThresholds ([bool](Get-StreetOpenClawRuntimeCapabilities).SupportsStuckSessionThresholds)
        $timeoutPolicyOk=[bool]$timeoutPolicyTest.Success
        Write-Host ('Timeout cfg : '+$(if($timeoutPolicyOk){'PASS - compatible provider/agent policy verified; optional diagnostics follow installed schema'}else{'FAIL - '+(@($timeoutPolicyTest.Errors)-join '; ')})) -ForegroundColor $(if($timeoutPolicyOk){'Green'}else{'Red'})
    }catch{Write-Host ('Timeout cfg : FAIL - '+$_.Exception.Message) -ForegroundColor Red}
}else{Write-Host 'Timeout cfg : NOT PROVABLE - direct OpenClaw JSON config read is required.' -ForegroundColor Red}
$efficiencyOk=$false
try{
    $configPath=$runtimeConfigPath
    if(-not [string]::IsNullOrWhiteSpace([string]$configPath) -and $null -ne $runtimeConfig){
        $configObject=$runtimeConfig
        $efficiencyTest=Test-StreetConfigAgentEfficiencyPolicy -Config $configObject -AgentIds $ManagedAgentIds
        $efficiencyOk=[bool]$efficiencyTest.Success
        Write-Host ('Role policy : '+$(if($efficiencyOk){'PASS - curated skills, minimal role tools, and role-specific substantive-output caps are active'}else{'NOT CONFIRMED - '+(@($efficiencyTest.Errors)-join '; ')})) -ForegroundColor $(if($efficiencyOk){'Green'}else{'Yellow'})
        foreach($agentId in $ManagedAgentIds){$role=Get-StreetAdvisoryRoleForAgentId -AgentId $agentId;$ep=Get-StreetAdvisoryAgentEfficiencyProfile -Role $role;Write-Host ('  '+$agentId.PadRight(12)+' role='+$role+' | skills='+@($ep.Skills).Count+' | tools='+@($ep.AlsoAllow).Count+' + minimal | substantive max output='+[string]$ep.MaxOutputTokens)}
    }
}catch{Write-Host ('Role policy : unavailable - '+$_.Exception.Message) -ForegroundColor Yellow}
foreach($agentId in $ManagedAgentIds){
    try{
        $workspace=Get-StreetOpenClawAgentWorkspace -AgentId $agentId
        if(-not [string]::IsNullOrWhiteSpace([string]$workspace)){
            $bp=Get-StreetAdvisoryBootstrapProfile -Workspace $workspace
            $color=if([int64]$bp.UnmanagedCharacters -le [int64]$ReleaseProfile.ManagedBootstrapWarnChars){'Green'}else{'Yellow'}
            Write-Host ($agentId.PadRight(8)+' bootstrap: '+[string]$bp.TotalCharacters+' total characters | unmanaged '+[string]$bp.UnmanagedCharacters+' | managed '+[string]$bp.ManagedCharacters) -ForegroundColor $color
            if([int64]$bp.UnmanagedCharacters -gt [int64]$ReleaseProfile.ManagedBootstrapWarnChars){
                foreach($fileRow in @($bp.Files|Where-Object{[int64]$_.UnmanagedCharacters -gt 0}|Sort-Object -Property UnmanagedCharacters -Descending)){
                    Write-Host ('           '+[string]$fileRow.Name+': '+[string]$fileRow.UnmanagedCharacters+' unmanaged | '+[string]$fileRow.ManagedCharacters+' managed') -ForegroundColor Yellow
                }
            }
        }
    }catch{Write-Host ($agentId.PadRight(8)+' bootstrap: unavailable - '+$_.Exception.Message) -ForegroundColor Yellow}
}
try{
    $coachingState=Read-StreetAdvisoryActiveCoachingState
    $streetTrials=@($coachingState.street).Count;$louisTrials=@($coachingState.louis).Count;$caineTrials=@($coachingState.caine).Count
    $trialTotal=$streetTrials+$louisTrials+$caineTrials
    $trialDetail=('Learner='+[string]$streetTrials+' | Louis='+[string]$louisTrials+' | Caine='+[string]$caineTrials)
    if($trialTotal -gt 0){Write-Host ('Active trials: '+$trialDetail+' | bounded coaching from the latest staged Caine improvement review') -ForegroundColor Cyan}
    else{Write-Host ('Active trials: none | '+$trialDetail) -ForegroundColor DarkGray}
}catch{Write-Host ('Active trials: unavailable - '+$_.Exception.Message) -ForegroundColor Yellow}
$promptHome=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
$promptLog=Join-Path $promptHome 'dashboard\prompt-efficiency.jsonl'
if(Test-Path -LiteralPath $promptLog -PathType Leaf){
    try{
        $lastLine=@(Get-Content -LiteralPath $promptLog -Tail 1 -Encoding UTF8 -ErrorAction Stop|Where-Object{$_})|Select-Object -First 1
        if(-not [string]::IsNullOrWhiteSpace([string]$lastLine)){
            $pm=[string]$lastLine|ConvertFrom-Json -ErrorAction Stop
            Write-Host ('Prompt last : '+[string]$pm.agent+' / '+[string]$pm.sessionLabel+' | tier='+[string]$pm.contextTier+' | selected='+[string]$pm.selectedContextTokens+' | actualUse='+[string]$pm.actualContextUtilizationPct+'% | promptTokens='+[string]$pm.promptEvalCount+' | outputTokens='+[string]$pm.outputTokens+' | estRequired='+[string]$pm.estimatedRequiredTokens) -ForegroundColor Cyan
        }
    }catch{Write-Host ('Prompt last : unreadable prompt-efficiency log - '+$_.Exception.Message) -ForegroundColor Yellow}
}else{Write-Host 'Prompt last : no completed Street Advisory role turn has exposed prompt metrics yet.' -ForegroundColor DarkGray}
if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
if($configReadable -and $agentTopologyOk -and $routeOk -and $runtimeProcessTableAvailable -and $apiHealth.Success -and $inferenceOk -and $topologyOk -and $timeoutPolicyOk -and $efficiencyOk -and $controllerTransportOk -and $neutralCwdOk){exit 0}else{exit 1}
