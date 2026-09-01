[CmdletBinding()]
param([switch]$NoPause)
$PackRoot=$PSScriptRoot
foreach($m in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\AgentContextProfile.ps1','lib\OpenClawConfigMutation.ps1','lib\LearnerMigration.ps1')){. (Join-Path $PackRoot $m)}
$ReleaseProfile=Get-StreetAdvisoryReleaseProfile
$LearnerProfile=Get-StreetAdvisoryLearnerProfile
$ManagedAgentIds=@(Get-StreetAdvisoryRequiredAgentIds)
$model=[string]$ReleaseProfile.CertificationModel
$runtimeTag=[string]$ReleaseProfile.OllamaRuntimeTag
$sourceModel=[string]$ReleaseProfile.DeepSeekSourceModel
$providerModel=[string]$ReleaseProfile.CertificationProviderModel
$ollamaApiTimeout=[int]$ReleaseProfile.OllamaApiTimeoutSeconds
$preferredContext=[int]$ReleaseProfile.PreferredContextTokens
Write-Host ('='*92);Write-Host ('STREET ADVISORY v'+[string]$ReleaseProfile.Version+' - RUNTIME / MODEL CHECK');Write-Host ('='*92)
$runtimeConfigPath=Get-StreetOpenClawConfigFilePath
$runtimeConfig=$null
$configReadable=$false
$configReadMode='unavailable'
try{
    if([string]::IsNullOrWhiteSpace([string]$runtimeConfigPath)){throw 'active OpenClaw config path could not be resolved'}
    $runtimeConfig=Read-StreetOpenClawConfigObject -Path $runtimeConfigPath
    $configReadable=$true;$configReadMode='direct-json'
    Write-Host ('OpenClaw config: READABLE (direct JSON) | '+$runtimeConfigPath) -ForegroundColor Green
}catch{Write-Host ('OpenClaw config: direct JSON parse unavailable | '+$_.Exception.Message+' | trying the bounded local OpenClaw config parser for agent/runtime checks') -ForegroundColor Yellow}
Write-Host ('OpenClaw CLI : '+$(if(Get-Command openclaw -ErrorAction SilentlyContinue){'PRESENT'}else{'MISSING'})) -ForegroundColor $(if(Get-Command openclaw -ErrorAction SilentlyContinue){'Green'}else{'Red'})
$openClawVersion='unavailable'
if(Get-Command openclaw -ErrorAction SilentlyContinue){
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
    $neutralCwdOk=(-not $neutralFull.StartsWith($packageFull,[System.StringComparison]::OrdinalIgnoreCase) -and $neutralOllamaCwd -match '(?i)StreetAdvisoryAI[\\/]runtime[\\/]ollama-cwd$')
}catch{}
Write-Host ('Learner    : '+[string]$LearnerProfile.DisplayName+' | agentId='+[string]$LearnerProfile.AgentId+' | objective='+[string]$LearnerProfile.ObjectiveId+' | pack='+[string]$LearnerProfile.ObjectiveDisplayName) -ForegroundColor Cyan
Write-Host ('Learner cfg: schema='+[string]$LearnerProfile.SchemaVersion+' | source='+[string]$LearnerProfile.Source+' | '+[string]$LearnerProfile.ConfigPath) -ForegroundColor DarkGray
try{$migrationStatus=Get-StreetAdvisoryLearnerMigrationStatus;Write-Host ('Learner txn: '+[string]$migrationStatus.Status+' | rollback='+[string]$migrationStatus.RollbackAvailable+' | '+[string]$migrationStatus.Detail) -ForegroundColor DarkGray}catch{Write-Host ('Learner txn: status unavailable | '+$_.Exception.Message) -ForegroundColor Yellow}
Write-Host ('Controller : '+$(if($controllerTransportOk){'PASS - automated learner/Louis/Caine work streams directly through Ollama'}else{'FAIL - expected direct-ollama automated work transport'})) -ForegroundColor $(if($controllerTransportOk){'Green'}else{'Red'})
Write-Host ('Direct wait : first chunk '+[string]$ReleaseProfile.ControllerDirectNoFirstChunkSeconds+'s | chunk stall '+[string]$ReleaseProfile.ControllerDirectChunkStallSeconds+'s | context '+[string]$ReleaseProfile.PreferredContextTokens+' | thinking off')
Write-Host ('Ollama CWD  : '+$(if($neutralCwdOk){'PASS - '+$neutralOllamaCwd}else{'FAIL - neutral runtime working directory was not proven outside the package'})) -ForegroundColor $(if($neutralCwdOk){'Green'}else{'Red'})
try{Write-Host ('Ollama URL : '+(Get-StreetOllamaBaseUri))}catch{Write-Host ('Ollama URL : INVALID OLLAMA_HOST - '+$_.Exception.Message) -ForegroundColor Red}
Write-Host ('Source     : '+$sourceModel) -ForegroundColor DarkGray
Write-Host 'Math guard : CONTROLLER - deterministic decimal validation of explicit arithmetic; no model calculator/tool calling is required.' -ForegroundColor Green
$runtimeProcessTable=Get-StreetProcessTable
$topology=(Get-StreetOllamaTopologySnapshot -ProcessTable $runtimeProcessTable).Topology
$namedFallback=@(Get-StreetOllamaNamedProcessFallback)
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
    $safeAttached=($topology.ServerCount -eq 1 -and $topology.AttachedRunnerCount -eq 1 -and (Test-StreetOllamaProcessTopologySafe -Topology $topology))
    if($safeAttached){Write-Host ('Ollama API : BUSY/API DELAYED | one safe attached runner remains | '+[string]$apiHealth.Error) -ForegroundColor Yellow}
    elseif($namedFallback.Count -gt 0){Write-Host ('Ollama API : DOWN/UNREACHABLE | process(es) still exist; automatic duplicate start is blocked | '+[string]$apiHealth.Error) -ForegroundColor Red}
    else{Write-Host ('Ollama API : DOWN/UNREACHABLE | no Ollama process detected | '+[string]$apiHealth.Error) -ForegroundColor Red}
}
$topologyOk=Test-StreetOllamaTopologySafeForNewTurn -Topology $topology -ApiHealthy $apiHealth.Success
$topologyColor=if($topologyOk){'Green'}else{'Red'}
Write-Host ('Ollama proc: servers='+[string]$topology.ServerCount+' | desktop app='+[string]$topology.DesktopSupervisorCount+' | model runners='+[string]$topology.RunnerCount+' | attached='+[string]$topology.AttachedRunnerCount+' | nonserial='+[string]$topology.NonSerialRunnerCount+' | definite orphans='+[string]$topology.DefiniteOrphanCount+' | foreign/ambiguous='+[string]($topology.ForeignRunnerCount+$topology.ForeignDesktopSupervisorCount)) -ForegroundColor $topologyColor
if($topology.ServerCount -gt 1 -and $topology.DesktopSupervisorCount -gt 0){Write-Host 'Likely cause : Ollama Windows desktop supervisor is present and can respawn ollama.exe serve. Dashboard [O] is designed to stop the recognized supervisor first, then restart one standalone server.' -ForegroundColor Yellow}
if(-not $topologyOk){Write-Host 'Unsafe Ollama topology. Use dashboard [O] Recover Ollama; F is read-only and will not broadly kill processes.' -ForegroundColor Red}
Write-Host ('Watchdog   : one DeepSeek inference at a time | direct first/chunk '+[string]$ReleaseProfile.ControllerDirectNoFirstChunkSeconds+'s/'+[string]$ReleaseProfile.ControllerDirectChunkStallSeconds+'s | task hard floor/max '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawHardTurnFloorSeconds))+'/'+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawHardTurnCeilingSeconds))+' | one owned-run recovery retry')
Write-Host ('OpenClaw guard: provider timeout '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawProviderTimeoutSeconds))+' | agent timeout '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds))+' | stuck warn/abort '+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawStuckSessionWarnMs/1000.0))+'/'+(Format-StreetRuntimeDuration -Seconds ([double]$ReleaseProfile.OpenClawStuckSessionAbortMs/1000.0))+' | Gateway session abort before forced retry cleanup')
$inference=Get-StreetInferenceSystemStatus -ProcessTable $runtimeProcessTable
$inferenceOk=(@($inference.Orphans).Count -eq 0 -and @($inference.Uncoordinated).Count -eq 0)
if(@($inference.Orphans).Count -gt 0){Write-Host ('Inference   : ORPHANED monitored runner PID(s): '+(@($inference.Orphans|ForEach-Object{[string]$_.ProcessId}) -join ', ')+' | next model call can clean only these definite orphans') -ForegroundColor Red}
elseif(@($inference.Uncoordinated).Count -gt 0){Write-Host ('Inference   : BLOCKED by older/uncoordinated runner PID(s): '+(@($inference.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ', ')+' | no second model request will start') -ForegroundColor Red}
elseif($inference.SlotActive){Write-Host ('Inference   : BUSY/coordinated | agent='+[string]$inference.Owner.agentId+' | session='+[string]$inference.Owner.sessionLabel+' | owner PID='+[string]$inference.Owner.pid) -ForegroundColor Yellow}
else{Write-Host 'Inference   : FREE | no Street Advisory DeepSeek turn owns the slot' -ForegroundColor Green}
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
$state=Get-StreetDirectOllamaProcessorState -Model $model
Write-Host ('Ollama state: active='+$state.Active+' | processor='+$state.Processor+' | context='+$state.ContextTokens+' | detail='+$state.Error)
if(-not $state.Active){Write-Host 'The DeepSeek model is not currently loaded. The next controller or dashboard-chat turn may load it.' -ForegroundColor Yellow}
elseif(-not $state.GpuOnly){Write-Host ('DeepSeek is active but is not 100% GPU. Preferred heavy-agent runtime is 100% GPU at '+$preferredContext+' context. Do not force-kill processes from this script.') -ForegroundColor Yellow}
elseif($state.ContextTokens -ge $preferredContext){Write-Host ('Preferred '+$preferredContext+' / 100% GPU DeepSeek runtime is healthy. Quick Caine intentionally shares this same context so routine chat does not force a smaller-context runner reload.') -ForegroundColor Green}
else{Write-Host ('DeepSeek is active at '+[string]$state.ContextTokens+' context, below the preferred '+[string]$preferredContext+' context. Run a controller turn/self-test to verify the production 50K context is restored.') -ForegroundColor Yellow}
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
        $timeoutPolicyTest=Test-StreetConfigRuntimeTimeoutPolicy -Config $runtimeConfig -ProviderTimeoutSeconds ([int]$ReleaseProfile.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$ReleaseProfile.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$ReleaseProfile.OpenClawStuckSessionAbortMs)
        $timeoutPolicyOk=[bool]$timeoutPolicyTest.Success
        Write-Host ('Timeout cfg : '+$(if($timeoutPolicyOk){'PASS - provider/agent/stuck-session ceilings are ordered above Street Advisory task watchdogs'}else{'FAIL - '+(@($timeoutPolicyTest.Errors)-join '; ')})) -ForegroundColor $(if($timeoutPolicyOk){'Green'}else{'Red'})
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
$promptLogBase=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
$promptLog=Join-Path ([System.IO.Path]::GetFullPath($promptLogBase)) 'StreetAdvisoryAI\dashboard\prompt-efficiency.jsonl'
if(Test-Path -LiteralPath $promptLog -PathType Leaf){
    try{
        $lastLine=@(Get-Content -LiteralPath $promptLog -Tail 1 -Encoding UTF8 -ErrorAction Stop|Where-Object{$_})|Select-Object -First 1
        if(-not [string]::IsNullOrWhiteSpace([string]$lastLine)){
            $pm=[string]$lastLine|ConvertFrom-Json -ErrorAction Stop
            Write-Host ('Prompt last : '+[string]$pm.agent+' / '+[string]$pm.sessionLabel+' | estTokens='+[string]$pm.estimatedPromptTokens+' | systemChars='+[string]$pm.systemPromptChars+' | skillsChars='+[string]$pm.skillsPromptChars+' | toolSchemaChars='+[string]$pm.toolSchemaChars+' | turnChars='+[string]$pm.currentTurnPromptChars) -ForegroundColor Cyan
        }
    }catch{Write-Host ('Prompt last : unreadable prompt-efficiency log - '+$_.Exception.Message) -ForegroundColor Yellow}
}else{Write-Host 'Prompt last : no completed Street Advisory role turn has exposed prompt metrics yet.' -ForegroundColor DarkGray}
if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
if($configReadable -and $agentTopologyOk -and $routeOk -and $apiHealth.Success -and $inferenceOk -and $topologyOk -and $timeoutPolicyOk -and $efficiencyOk -and $controllerTransportOk -and $neutralCwdOk){exit 0}else{exit 1}
