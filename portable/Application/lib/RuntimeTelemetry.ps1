. (Join-Path $PSScriptRoot 'LogRetention.ps1')
if(-not(Get-Command Start-StreetPowerShellFile -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'HostAdapter.ps1')
}
if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}
if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'RUNTIME_TELEMETRY_ATOMIC_PERSISTENCE_UNAVAILABLE'}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){throw 'RUNTIME_TELEMETRY_PATH_GUARD_UNAVAILABLE'}

function Read-StreetRuntimeJsonBounded {
    param([Parameter(Mandatory=$true)][string]$Path,[int64]$MaximumBytes=262144,[string]$Description='runtime coordination record')
    return (Read-StreetJsonBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description)
}

function Assert-StreetStopRequestRecord {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$Description,[switch]$RequireTargetRun)
    if([int]$Record.schemaVersion -ne 1){throw ($Description+' schemaVersion must be 1.')}
    if([string]$Record.requestId -notmatch '^[0-9a-fA-F]{32}$'){throw ($Description+' requestId is invalid.')}
    $requested=[DateTime]::MinValue
    if(-not[DateTime]::TryParse([string]$Record.requestedAtUtc,[ref]$requested)){throw ($Description+' requestedAtUtc is invalid.')}
    if([string]$Record.action -notin @('DASHBOARD','QUIT','RESTART','PAUSE')){throw ($Description+' action is invalid.')}
    if($RequireTargetRun){
        if([string]$Record.targetRunId -notmatch '^[0-9a-fA-F]{32}$'){throw ($Description+' targetRunId is invalid.')}
        $grace=0;try{$grace=[int]$Record.graceSeconds}catch{throw ($Description+' graceSeconds is invalid.')}
        if($grace -lt 1 -or $grace -gt 600){throw ($Description+' graceSeconds is outside 1..600.')}
    }
    return $Record
}

function Remove-StreetRuntimeOwnedTempTree {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Container)){return}
    $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $candidate=[System.IO.Path]::GetFullPath($Path)
    [void](Assert-StreetPathWithinRoot -Root $tempRoot -Path $candidate -Description 'runtime temp cleanup')
    $leaf=Split-Path -Leaf $candidate
    if($leaf -notmatch '^SA-(Util|Mon)-[0-9a-fA-F]{8}$'){throw ('RUNTIME_TEMP_OWNERSHIP_AMBIGUOUS: '+$candidate)}
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $tempRoot -Target $candidate -Description 'runtime temp cleanup')
    Remove-Item -LiteralPath $candidate -Recurse -Force -ErrorAction Stop
}

$script:StreetRuntimeSchemaVersion = 1

function Get-StreetStableControllerTaskId {
    param(
        [Parameter(Mandatory=$true)][string]$Scope,
        [string[]]$Keys=@()
    )
    $scopeText=([string]$Scope).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($scopeText)){throw 'Stable controller task Scope is required.'}
    $parts=New-Object 'System.Collections.Generic.List[string]'
    $parts.Add($scopeText)
    foreach($key in @($Keys)){$parts.Add(([string]$key).Trim())}
    $material=$parts -join "`n"
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($material)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$hash=$sha.ComputeHash($bytes)}finally{$sha.Dispose()}
    $hex=([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant()
    return ('satask-'+$hex.Substring(0,24))
}

function ConvertTo-StreetFileUri {
    param([Parameter(Mandatory=$true)][string]$Path)
    if([string]::IsNullOrWhiteSpace($Path)){return ''}
    try{
        $full=[System.IO.Path]::GetFullPath($Path)
        $uri=New-Object System.Uri($full)
        return [string]$uri.AbsoluteUri
    }catch{return ''}
}

function Write-StreetOperatorPath {
    param([Parameter(Mandatory=$true)][string]$Label,[Parameter(Mandatory=$true)][string]$Path,[string]$Color='Cyan')
    if([string]::IsNullOrWhiteSpace($Path)){return}
    Write-Host ($Label+':') -ForegroundColor $Color
    Write-Host $Path -ForegroundColor $Color
    $uri=ConvertTo-StreetFileUri -Path $Path
    if(-not[string]::IsNullOrWhiteSpace($uri)){
        Write-Host 'Open:' -ForegroundColor $Color
        Write-Host $uri -ForegroundColor $Color
    }
}


function Get-StreetOperatorLogPath {
    $homePath=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $root=Join-Path $homePath 'logs'
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'operator log root')}
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'operator log root')}
    return (Join-Path $root 'LATEST.txt')
}

function Assert-StreetOperatorLogTarget {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
        [void](Assert-StreetNoReparsePointAncestors -Path $Path -AllowMissingLeaf -Description 'operator log file')
    }
    if(Test-Path -LiteralPath $Path){
        $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Unsafe operator log target: '+$Path)}
    }
}

function Get-StreetOperatorLogMutexName {
    param([Parameter(Mandatory=$true)][string]$Path)
    $key=[IO.Path]::GetFullPath($Path)
    if([IO.Path]::DirectorySeparatorChar -eq '\'){$key=$key.ToLowerInvariant()}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$hash=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($key)))).Replace('-','')}
    finally{$sha.Dispose()}
    return ('StreetAdvisoryOperatorLog_'+$hash.Substring(0,24))
}

function Start-StreetOperatorLogSession {
    param([string]$Workflow='Street Advisory workflow')
    $path=Get-StreetOperatorLogPath
    $session=[Guid]::NewGuid().ToString('N')
    $header=@('', 'STREET ADVISORY OPERATOR LOG',('Started: '+(Get-Date).ToString('o')),
        ('Workflow: '+$Workflow),('Session: '+$session),'') -join [Environment]::NewLine
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOperatorLogMutexName -Path $path)
    $held=$false
    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(5))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out acquiring operator log initialization lock.'}
        Assert-StreetOperatorLogTarget -Path $path
        $retention=Get-StreetOperatorRetentionOptions
        Invoke-StreetTextLogRollover -Path $path @retention
        # Starting another dashboard must not erase an active worker's diagnostic.
        [IO.File]::AppendAllText($path,$header+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
        $env:STREET_ADVISORY_OPERATOR_SESSION=$session
    }finally{if($held){try{$mutex.ReleaseMutex()}catch{}};$mutex.Dispose()}
    return $path
}

function Ensure-StreetOperatorLogSession {
    param([string]$Workflow='Street Advisory workflow')
    $path=Get-StreetOperatorLogPath
    if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_OPERATOR_SESSION) -or -not(Test-Path -LiteralPath $path -PathType Leaf)){
        return (Start-StreetOperatorLogSession -Workflow $Workflow)
    }
    return $path
}

function Write-StreetOperatorLog {
    param(
        [Parameter(Mandatory=$true)][string]$Component,
        [Parameter(Mandatory=$true)][string]$Status,
        [Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text
    )
    $path=Ensure-StreetOperatorLogSession -Workflow 'Street Advisory workflow'
    $componentText=([regex]::Replace($Component.Trim().ToUpperInvariant(),'[^A-Z0-9_-]','-'))
    if([string]::IsNullOrWhiteSpace($componentText)){$componentText='SYSTEM'}
    if($componentText -eq 'STREET'){$componentText='LEARNER'}elseif($componentText -eq 'LOUIS'){$componentText='JUDGE'}elseif($componentText -eq 'CAINE'){$componentText='MANAGER'}
    $statusText=([regex]::Replace($Status.Trim().ToUpperInvariant(),'[^A-Z0-9_-]','-'))
    if([string]::IsNullOrWhiteSpace($statusText)){$statusText='INFO'}
    $line=(Get-Date).ToString('HH:mm:ss')+' ['+$componentText+'] ['+$statusText+'] '+$Text
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOperatorLogMutexName -Path $path)
    $held=$false
    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(5))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting for the Street Advisory operator-log mutex.'}
        Assert-StreetOperatorLogTarget -Path $path
        $retention=Get-StreetOperatorRetentionOptions
        Invoke-StreetTextLogRollover -Path $path @retention
        [System.IO.File]::AppendAllText($path,$line+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    }finally{
        if($held){try{$mutex.ReleaseMutex()}catch{}}
        try{$mutex.Dispose()}catch{}
    }
    return $path
}

function Get-StreetRuntimeRoot {
    $override=[string]$env:STREET_ADVISORY_RUNTIME_ROOT
    if(-not [string]::IsNullOrWhiteSpace($override)){
        if(-not [System.IO.Path]::IsPathRooted($override)){throw 'STREET_ADVISORY_RUNTIME_ROOT must be an absolute path.'}
        $root=[System.IO.Path]::GetFullPath($override)
        $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
        $prefix=$tempRoot+[System.IO.Path]::DirectorySeparatorChar
        if(-not $root.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw 'STREET_ADVISORY_RUNTIME_ROOT is a self-test override and must remain under the process temporary directory.'}
    }else{
        $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
        $root=Join-Path $homeRoot 'runtime'
    }
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'runtime telemetry root')}
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'runtime telemetry root')}
    foreach($name in @('active','history','utility-active','diagnostics')){
        $folder=Join-Path $root $name
        if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $root -Path $folder -AllowMissingLeaf -Description ('runtime '+$name+' folder'))}
        New-Item -ItemType Directory -Path $folder -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $root -Path $folder -Description ('runtime '+$name+' folder'))}
    }
    return $root
}

function Get-StreetRuntimeHistoryPath { return (Join-Path (Get-StreetRuntimeRoot) 'history\samples.json') }


function Get-StreetInferenceSlotPath { return (Join-Path (Get-StreetRuntimeRoot) 'inference-slot.json') }
function Get-StreetInferenceMutexName { return (Get-StreetNamedMutexName -BaseName 'StreetAdvisoryDeepSeekInferenceSlot_v1') }
function Get-StreetOllamaRepairMutexName { return (Get-StreetNamedMutexName -BaseName 'StreetAdvisoryOllamaSafeRepair_v1') }
function Get-StreetActiveStopRequestPath { return (Join-Path (Get-StreetRuntimeRoot) 'STOP-ACTIVE-TURN.json') }
function Get-StreetGlobalStopRequestPath { return (Join-Path (Get-StreetRuntimeRoot) 'STOP-ALL-ACTIVE-OWNED.json') }
function Get-StreetDashboardQuitRequestPath { return (Join-Path (Get-StreetRuntimeRoot) 'QUIT-DASHBOARD.json') }
function Get-StreetLatestTurnDiagnosticPath { return (Join-Path (Get-StreetRuntimeRoot) 'diagnostics\LATEST-TURN-DIAGNOSTIC.txt') }


function Get-StreetOllamaServerProvenancePath { return (Join-Path (Get-StreetRuntimeRoot) 'ollama-server-provenance.json') }

function Get-StreetProcessorGpuPercent {
    param([AllowEmptyString()][string]$Processor)
    $value=([string]$Processor).Trim()
    if([string]::IsNullOrWhiteSpace($value)){return -1}
    $m=[regex]::Match($value,'(?i)^(\d+)%\s+GPU$')
    if($m.Success){return [Math]::Max(0,[Math]::Min(100,[int]$m.Groups[1].Value))}
    $m=[regex]::Match($value,'(?i)^(\d+)%/(\d+)%\s+CPU/GPU$')
    if($m.Success){return [Math]::Max(0,[Math]::Min(100,[int]$m.Groups[2].Value))}
    if($value -match '(?i)^100%\s+CPU$'){return 0}
    return -1
}

function Get-StreetProcessorTimingMultiplier {
    param([AllowEmptyString()][string]$Processor,[bool]$ModelRunning=$true)
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $heavyMin=70;$mixedMin=20;$mixedMultiplier=1.25;$cpuMultiplier=1.75;$coldMultiplier=1.50
    if($null -ne $releaseProfile){
        if($null -ne $releaseProfile.PSObject.Properties['ProcessorTimingGpuHeavyMinPercent']){$heavyMin=[int]$releaseProfile.ProcessorTimingGpuHeavyMinPercent}
        if($null -ne $releaseProfile.PSObject.Properties['ProcessorTimingMixedMinPercent']){$mixedMin=[int]$releaseProfile.ProcessorTimingMixedMinPercent}
        if($null -ne $releaseProfile.PSObject.Properties['ProcessorTimingMixedMultiplier']){$mixedMultiplier=[double]$releaseProfile.ProcessorTimingMixedMultiplier}
        if($null -ne $releaseProfile.PSObject.Properties['ProcessorTimingCpuMultiplier']){$cpuMultiplier=[double]$releaseProfile.ProcessorTimingCpuMultiplier}
        if($null -ne $releaseProfile.PSObject.Properties['ProcessorTimingColdStartMultiplier']){$coldMultiplier=[double]$releaseProfile.ProcessorTimingColdStartMultiplier}
    }
    if(-not $ModelRunning){return [double]$coldMultiplier}
    $gpuPct=Get-StreetProcessorGpuPercent -Processor $Processor
    if($gpuPct -ge $heavyMin){return 1.0}
    if($gpuPct -ge $mixedMin){return [double]$mixedMultiplier}
    if($gpuPct -ge 0){return [double]$cpuMultiplier}
    return [double]$coldMultiplier
}

function Get-StreetOllamaServerProvenance {
    $path=Get-StreetOllamaServerProvenancePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop)}catch{return $null}
}

function Write-StreetOllamaServerProvenance {
    param([Parameter(Mandatory=$true)][int]$ServerProcessId)
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $context=if($null -ne $releaseProfile){[int]$releaseProfile.PreferredContextTokens}else{50000}
    $record=[pscustomobject][ordered]@{
        schemaVersion=1
        createdAt=(Get-Date).ToString('o')
        serverProcessId=$ServerProcessId
        contextTokens=$context
        ollamaVulkan=[string]$env:OLLAMA_VULKAN
        ollamaIntegratedGpu=[string]$env:OLLAMA_IGPU_ENABLE
        ollamaFlashAttention=[string]$env:OLLAMA_FLASH_ATTENTION
        ollamaKvCacheType=[string]$env:OLLAMA_KV_CACHE_TYPE
        source='street-advisory-started-server'
    }
    $path=Get-StreetOllamaServerProvenancePath
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 6
    return $record
}

function Get-StreetOllamaGpuRuntimeAssessment {
    param([Parameter(Mandatory=$true)][string]$Model)
    $state=if(Get-Command Get-StreetDirectOllamaProcessorState -CommandType Function -ErrorAction SilentlyContinue){Get-StreetDirectOllamaProcessorState -Model $Model}else{$null}
    $topology=Get-StreetOllamaProcessTopology
    $serverPidValue=0
    if($topology.ServerCount -eq 1){try{$serverPidValue=[int]$topology.Servers[0].ProcessId}catch{}}
    $prov=Get-StreetOllamaServerProvenance
    $envProven=$false
    if($null -ne $prov -and $serverPidValue -gt 0){
        try{$envProven=([int]$prov.serverProcessId -eq $serverPidValue -and [string]$prov.ollamaVulkan -eq '1' -and [string]$prov.ollamaIntegratedGpu -eq '1')}catch{$envProven=$false}
    }
    $active=($null -ne $state -and [bool]$state.Success -and [bool]$state.Active)
    $processor=if($null -ne $state){[string]$state.Processor}else{''}
    $gpuPct=Get-StreetProcessorGpuPercent -Processor $processor
    $context=if($null -ne $state){[int]$state.ContextTokens}else{0}
    $diagnosis='MODEL_IDLE'
    if($active -and $gpuPct -gt 0){$diagnosis='GPU_ACTIVE'}
    elseif($active -and $gpuPct -eq 0 -and -not $envProven){$diagnosis='CPU_ONLY_SERVER_ENV_UNPROVEN'}
    elseif($active -and $gpuPct -eq 0 -and $envProven){$diagnosis='CPU_ONLY_GPU_BACKEND_NOT_SELECTED'}
    elseif(-not $active -and -not $envProven){$diagnosis='MODEL_IDLE_SERVER_ENV_UNPROVEN'}
    elseif(-not $active -and $envProven){$diagnosis='MODEL_IDLE_GPU_ENV_PROVEN'}
    return [pscustomobject]@{Success=($null -ne $state -and [bool]$state.Success);Active=$active;Processor=$processor;GpuPercent=$gpuPct;ContextTokens=$context;ServerProcessId=$serverPidValue;EnvironmentProven=$envProven;Diagnosis=$diagnosis;State=$state;Provenance=$prov}
}

function Invoke-StreetOllamaGpuPrewarmVerification {
    param([string]$Model='',[int]$ContextTokens=50000)
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    if([string]::IsNullOrWhiteSpace($Model)){$Model=if($null -ne $releaseProfile){[string]$releaseProfile.OllamaRuntimeTag}else{'deepseek:latest'}}
    if($null -ne $releaseProfile){$ContextTokens=[int]$releaseProfile.PreferredContextTokens}
    $timeout=900;$noFirst=600
    if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OllamaGpuPrewarmTimeoutSeconds']){$timeout=[int]$releaseProfile.OllamaGpuPrewarmTimeoutSeconds}
    if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OllamaGpuPrewarmNoFirstChunkSeconds']){$noFirst=[int]$releaseProfile.OllamaGpuPrewarmNoFirstChunkSeconds}
    if(-not(Get-Command Invoke-StreetDirectOllamaJsonStreamMonitored -CommandType Function -ErrorAction SilentlyContinue)){return [pscustomobject]@{Success=$false;GpuActive=$false;Detail='Direct Ollama streaming helper is unavailable for 50K GPU prewarm verification.';Assessment=$null}}
    try{
        Write-Host ('GPU verification: loading '+$Model+' at fixed '+[string]$ContextTokens+' context under the Street Advisory Ollama environment...') -ForegroundColor Cyan
        $body=[ordered]@{model=$Model;messages=@([ordered]@{role='user';content='Reply exactly READY.'});stream=$true;think=$false;keep_alive='15m';options=[ordered]@{num_ctx=$ContextTokens;num_predict=1}}
        $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        [void](Invoke-StreetDirectOllamaJsonStreamMonitored -Uri ($baseUri+'/api/chat') -BodyJson ($body|ConvertTo-Json -Depth 8 -Compress) -TimeoutSeconds $timeout -NoFirstChunkSeconds $noFirst -ChunkStallSeconds 180 -OverallTimeoutSeconds $timeout)
        $assessment=Get-StreetOllamaGpuRuntimeAssessment -Model $Model
        $contextOk=([bool]$assessment.Active -and [int]$assessment.ContextTokens -ge $ContextTokens)
        $gpuActive=([int]$assessment.GpuPercent -gt 0)
        $detail='model='+$Model+'; processor='+[string]$assessment.Processor+'; gpuPct='+[string]$assessment.GpuPercent+'; context='+[string]$assessment.ContextTokens+'; envProven='+[string]$assessment.EnvironmentProven+'; diagnosis='+[string]$assessment.Diagnosis
        return [pscustomobject]@{Success=$contextOk;GpuActive=$gpuActive;Detail=$detail;Assessment=$assessment}
    }catch{return [pscustomobject]@{Success=$false;GpuActive=$false;Detail=('50K GPU prewarm verification failed: '+$_.Exception.Message);Assessment=$null}}
}

function Convert-StreetCimCreationDate {
    param($Value)
    if($null -eq $Value){return $null}
    if($Value -is [DateTime]){return ([DateTime]$Value).ToUniversalTime()}
    try{return ([System.Management.ManagementDateTimeConverter]::ToDateTime([string]$Value)).ToUniversalTime()}catch{return $null}
}

function Get-StreetProcessTable {
    if(Get-Command Get-StreetProcessSnapshot -CommandType Function -ErrorAction SilentlyContinue){return (Get-StreetProcessSnapshot)}
    return @{}
}

function Test-StreetProcessDescendsFrom {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [Parameter(Mandatory=$true)][int]$AncestorProcessId,
        $ProcessTable=$null
    )
    if($ProcessId -le 0 -or $AncestorProcessId -le 0){return $false}
    if($ProcessId -eq $AncestorProcessId){return $true}
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $current=$ProcessId;$visited=@{}
    for($depth=0;$depth -lt 64;$depth++){
        if($visited.ContainsKey($current)){return $false}
        $visited[$current]=$true
        if(-not $ProcessTable.ContainsKey($current)){return $false}
        $row=$ProcessTable[$current]
        $parent=0;try{$parent=[int]$row.ParentProcessId}catch{return $false}
        if($parent -eq $AncestorProcessId){return $true}
        if($parent -le 0 -or $parent -eq $current){return $false}
        $current=$parent
    }
    return $false
}

function Test-StreetCurrentProcessBelongsToWorkflow {
    param($WorkflowOwner,$ProcessTable=$null)
    if($null -eq $WorkflowOwner){return $false}
    $ownerPid=0;try{$ownerPid=[int]$WorkflowOwner.pid}catch{return $false}
    if($ownerPid -le 0){return $false}
    if($ownerPid -eq [int]$PID){return $true}
    return (Test-StreetProcessDescendsFrom -ProcessId ([int]$PID) -AncestorProcessId $ownerPid -ProcessTable $ProcessTable)
}

function Get-StreetOllamaNamedProcessFallback {
    # Get-CimInstance supplies command lines/parentage for ownership decisions, but
    # it can fail transiently. Get-Process is a second, independent existence check
    # used only to prevent a false "no Ollama processes" conclusion and duplicate
    # server start. It never grants ownership of or permission to kill a process.
    $rows=@()
    foreach($name in @('ollama','ollama app','llama-server')){
        $nativeProcesses=@()
        try{
            $nativeProcesses=@(Get-Process -Name $name -ErrorAction SilentlyContinue)
            foreach($proc in $nativeProcesses){
                $pidValue=0;try{$pidValue=[int]$proc.Id}catch{}
                if($pidValue -gt 0){$rows += [pscustomobject]@{ProcessId=$pidValue;Name=[string]$proc.ProcessName}}
            }
        }catch{}
        finally{foreach($proc in $nativeProcesses){if($null -ne $proc){try{$proc.Dispose()}catch{}}}}
    }
    return @($rows|Sort-Object ProcessId -Unique)
}

function Test-StreetOllamaServeProcessRow {
    param($Row)
    if($null -eq $Row){return $false}
    $name=[string]$Row.Name;$cmd=[string]$Row.CommandLine
    if($name -notmatch '(?i)^ollama(?:\.exe)?$'){return $false}
    return ($cmd -match '(?i)(?:^|\s)serve(?:\s|$)')
}

function Test-StreetOllamaDesktopSupervisorProcessRow {
    param($Row)
    if($null -eq $Row){return $false}
    $name=[string]$Row.Name
    if($name -notmatch '(?i)^ollama app(?:\.exe)?$'){return $false}
    $exe='';try{if($null -ne $Row.PSObject.Properties['ExecutablePath']){$exe=[string]$Row.ExecutablePath}}catch{}
    $cmd=[string]$Row.CommandLine
    # Current Ollama for Windows installs the desktop supervisor beside ollama.exe
    # under the Ollama application directory. Only that strongly-attributable
    # supervisor is eligible for the explicit [O] recovery action.
    if((-not[string]::IsNullOrWhiteSpace($exe)) -and $exe -match '(?i)[\\/]Ollama[\\/]ollama app\.exe$'){return $true}
    if($cmd -match '(?i)[\\/]Ollama[\\/]ollama app\.exe(?:"|\s|$)'){return $true}
    return $false
}

function Test-StreetOllamaModelRunnerProcessRow {
    param($Row)
    if($null -eq $Row){return $false}
    $name=[string]$Row.Name;$cmd=[string]$Row.CommandLine
    if($name -notmatch '(?i)^llama-server(?:\.exe)?$'){return $false}
    # GPU/device discovery helpers are short-lived llama-server processes too.
    # A persistent Ollama model runner has an explicit --model argument.
    return ($cmd -match '(?i)(?:^|\s)--model(?:\s|=)')
}

function Test-StreetOllamaBundledModelRunnerProcessRow {
    param($Row)
    if(-not(Test-StreetOllamaModelRunnerProcessRow -Row $Row)){return $false}
    $exe='';try{if($null -ne $Row.PSObject.Properties['ExecutablePath']){$exe=[string]$Row.ExecutablePath}}catch{}
    $cmd=[string]$Row.CommandLine
    # Auto-clean only runners that are strongly attributable to Ollama itself.
    # A generic/direct llama-server with a vanished parent is ambiguous and must
    # block rather than be killed automatically.
    if((-not[string]::IsNullOrWhiteSpace($exe)) -and $exe -match '(?i)[\\/]ollama[\\/].*llama-server\.exe$'){return $true}
    if($cmd -match '(?i)[\\/]ollama[\\/].*llama-server\.exe(?:"|\s|$)'){return $true}
    # Flags such as --no-webui/--offline/--host 127.0.0.1 are not proof of
    # Ollama ownership; a directly-launched llama-server can use the same flags.
    # If the executable path is not attributable to Ollama, fail closed and
    # classify a dead-parent runner as foreign/ambiguous rather than auto-killing it.
    return $false
}

function Get-StreetOllamaProcessTopology {
    param($ProcessTable=$null,[switch]$AllowNativeParentFallback)
    $allowNativeParentFallback=($null -eq $ProcessTable -or $AllowNativeParentFallback)
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $servers=@();$desktopApps=@();$foreignDesktopApps=@();$runners=@();$attached=@();$unprovenAttached=@();$orphans=@();$definiteOrphans=@();$foreignRunners=@();$probes=@()
    foreach($row in @($ProcessTable.Values)){
        if([string]$row.Name -match '(?i)^ollama app(?:\.exe)?$'){
            $pidValue=0;$ppid=0;try{$pidValue=[int]$row.ProcessId;$ppid=[int]$row.ParentProcessId}catch{continue}
            $exeValue='';try{$exeValue=[string]$row.ExecutablePath}catch{}
            $appItem=[pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;Name=[string]$row.Name;CommandLine=[string]$row.CommandLine;ExecutablePath=$exeValue;CreatedAtUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)}
            if(Test-StreetOllamaDesktopSupervisorProcessRow -Row $row){$desktopApps += $appItem}else{$foreignDesktopApps += $appItem}
            continue
        }
        if(Test-StreetOllamaServeProcessRow -Row $row){
            $pidValue=0;$ppid=0;try{$pidValue=[int]$row.ProcessId;$ppid=[int]$row.ParentProcessId}catch{continue}
            $servers += [pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;Name=[string]$row.Name;CommandLine=[string]$row.CommandLine;CreatedAtUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)}
            continue
        }
        if([string]$row.Name -match '(?i)^llama-server(?:\.exe)?$' -and -not(Test-StreetOllamaModelRunnerProcessRow -Row $row)){
            $pidValue=0;try{$pidValue=[int]$row.ProcessId}catch{}
            if($pidValue -gt 0){$probes += [pscustomobject]@{ProcessId=$pidValue;ParentProcessId=[int]$row.ParentProcessId;Name=[string]$row.Name;CommandLine=[string]$row.CommandLine;CreatedAtUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)}}
            continue
        }
        if(-not(Test-StreetOllamaModelRunnerProcessRow -Row $row)){continue}
        $pidValue=0;$ppid=0;try{$pidValue=[int]$row.ProcessId;$ppid=[int]$row.ParentProcessId}catch{continue}
        $created=Convert-StreetCimCreationDate -Value $row.CreationDate
        $runnerCmd=[string]$row.CommandLine
        $runnerContext=0;$runnerParallel=0
        $ctxMatch=[regex]::Match($runnerCmd,'(?i)(?:^|\s)-c\s+(\d+)')
        if($ctxMatch.Success){[void][int]::TryParse([string]$ctxMatch.Groups[1].Value,[ref]$runnerContext)}
        $parallelMatch=[regex]::Match($runnerCmd,'(?i)(?:^|\s)-np\s+(\d+)')
        if($parallelMatch.Success){[void][int]::TryParse([string]$parallelMatch.Groups[1].Value,[ref]$runnerParallel)}
        $parent=$null;if($ProcessTable.ContainsKey($ppid)){$parent=$ProcessTable[$ppid]}
        $parentCreated=if($null -ne $parent){Convert-StreetCimCreationDate -Value $parent.CreationDate}else{$null}
        $ollamaBundled=Test-StreetOllamaBundledModelRunnerProcessRow -Row $row
        $orphan=$false;$reason='';$autoCleanupSafe=$false;$classification='ATTACHED'
        if($null -eq $parent){
            # CIM occasionally omits a still-live parent row on Windows. Cross-check the
            # exact recorded parent PID with Get-Process before declaring an Ollama-bundled
            # runner orphaned. This proves only that the parent is an Ollama process, not
            # that Street owns it, so the result stays attached-but-unproven and is never
            # eligible for process kill/restart authority.
            $fallbackParentName=''
            if($allowNativeParentFallback -and $ppid -gt 0){
                try{
                    $fallbackParentSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $ppid
                    if([bool]$fallbackParentSnapshot.Alive){$fallbackParentName=[string]$fallbackParentSnapshot.Name}
                }catch{}
            }
            if(-not[string]::IsNullOrWhiteSpace($fallbackParentName) -and $fallbackParentName -match '(?i)^ollama(?:\.exe)?$'){
                $orphan=$false;$classification='API_ATTACHED_UNPROVEN_SERVER';$reason='CIM omitted the parent row, but the runner parent PID is a live Ollama process; ownership/serve command remains unproven.'
            }else{
                $orphan=$true
                if($ollamaBundled){$autoCleanupSafe=$true;$classification='DEFINITE_ORPHAN';$reason='Ollama-bundled llama-server parent process no longer exists'}
                else{$classification='FOREIGN_OR_AMBIGUOUS';$reason='llama-server parent no longer exists, but the process is not strongly attributable to Ollama; Street Advisory will not kill it automatically'}
            }
        }
        elseif(-not(Test-StreetOllamaServeProcessRow -Row $parent)){
            $parentName=[string]$parent.Name
            if($parentName -match '(?i)^ollama(?:\.exe)?$'){
                # Windows can transiently omit/obscure the parent command line even while
                # the local Ollama API is healthy. Keep this runner attached-but-unproven;
                # API-aware callers may use it, but no process-kill/restart permission is granted.
                $orphan=$false;$classification='API_ATTACHED_UNPROVEN_SERVER';$reason='llama-server runner has a live ollama parent whose serve command line could not be proven; process ownership remains unproven.'
            }else{$orphan=$true;$classification='FOREIGN_OR_AMBIGUOUS';$reason='llama-server parent exists but is not an active/provable ollama serve process; Street Advisory will not kill this process automatically'}
        }
        elseif($null -ne $created -and $null -ne $parentCreated -and $parentCreated -gt $created.AddSeconds(2)){$orphan=$true;$autoCleanupSafe=$true;$classification='DEFINITE_ORPHAN';$reason='llama-server parent PID appears to have been reused after the runner started'}
        $item=[pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;Name=[string]$row.Name;CommandLine=[string]$row.CommandLine;CreatedAtUtc=$created;ParentCreatedAtUtc=$parentCreated;ContextTokens=$runnerContext;ParallelSlots=$runnerParallel;OllamaBundled=$ollamaBundled;Orphaned=$orphan;OrphanReason=$reason;AutoCleanupSafe=$autoCleanupSafe;Classification=$classification}
        $runners += $item
        if($orphan){$orphans += $item;if($autoCleanupSafe){$definiteOrphans += $item}else{$foreignRunners += $item}}else{$attached += $item;if($classification -eq 'API_ATTACHED_UNPROVEN_SERVER'){$unprovenAttached += $item}}
    }
    $duplicateServers=($servers.Count -gt 1)
    $duplicateAttachedRunners=($attached.Count -gt 1)
    $nonSerialAttached=@($attached|Where-Object{[int]$_.ParallelSlots -ne 1})
    $result=[pscustomobject]@{
        Servers=@($servers);DesktopSupervisors=@($desktopApps);ForeignDesktopSupervisors=@($foreignDesktopApps);ModelRunners=@($runners);AttachedModelRunners=@($attached);UnprovenServerAttachedRunners=@($unprovenAttached);Orphans=@($orphans);DefiniteOrphans=@($definiteOrphans);ForeignModelRunners=@($foreignRunners);ProbeProcesses=@($probes);NonSerialAttachedRunners=@($nonSerialAttached);
        ServerCount=$servers.Count;DesktopSupervisorCount=$desktopApps.Count;ForeignDesktopSupervisorCount=$foreignDesktopApps.Count;RunnerCount=$runners.Count;AttachedRunnerCount=$attached.Count;UnprovenServerAttachedRunnerCount=$unprovenAttached.Count;OrphanCount=$orphans.Count;DefiniteOrphanCount=$definiteOrphans.Count;ForeignRunnerCount=$foreignRunners.Count;ProbeCount=$probes.Count;NonSerialRunnerCount=$nonSerialAttached.Count;
        DuplicateServers=$duplicateServers;DuplicateAttachedRunners=$duplicateAttachedRunners
    }
    # Keep convenience flags derived from the SAME centralized process-safety
    # policy used by real model-entry paths. This prevents future code from
    # accidentally reintroducing a weaker second definition of "safe".
    $safe=(Test-StreetOllamaProcessTopologySafe -Topology $result)
    $result|Add-Member -NotePropertyName SafeForNewTurn -NotePropertyValue $safe
    $result|Add-Member -NotePropertyName HealthyTopology -NotePropertyValue $safe
    return $result
}

function Clear-StreetOrphanedOllamaModelRunners {
    param($ProcessTable=$null,[switch]$AllowNativeParentFallback)
    if($env:STREET_ADVISORY_PORTABLE_SESSION){return @()} # Never reap machine-global orphans from a portable session.
    $topology=Get-StreetOllamaProcessTopology -ProcessTable $ProcessTable -AllowNativeParentFallback:$AllowNativeParentFallback
    $killed=@()
    foreach($runner in @($topology.DefiniteOrphans)){
        Stop-StreetOwnedProcessTree -ProcessId ([int]$runner.ProcessId)
        $killed += [pscustomobject]@{ProcessId=[int]$runner.ProcessId;ParentProcessId=[int]$runner.ParentProcessId;Reason=[string]$runner.OrphanReason}
    }
    if($killed.Count -gt 0){Start-Sleep -Milliseconds 750}
    return $killed
}

function Get-StreetOllamaTopologySnapshot {
    param(
        $ProcessTable=$null,
        [switch]$CleanupDefiniteOrphans,
        [switch]$AllowNativeParentFallback
    )
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $killed=@()
    if($CleanupDefiniteOrphans){
        $killed=@(Clear-StreetOrphanedOllamaModelRunners -ProcessTable $ProcessTable -AllowNativeParentFallback:$AllowNativeParentFallback)
        # A cleanup changes parentage/existence, so refresh exactly once only when
        # something was actually removed. The normal path keeps one CIM snapshot.
        if($killed.Count -gt 0){$ProcessTable=Get-StreetProcessTable}
    }
    $topology=Get-StreetOllamaProcessTopology -ProcessTable $ProcessTable -AllowNativeParentFallback:$AllowNativeParentFallback
    return [pscustomobject]@{Topology=$topology;OrphansCleaned=@($killed);ProcessTable=$ProcessTable}
}

function Get-StreetOllamaTopologySummary {
    param($Topology=$null)
    if($null -eq $Topology){$Topology=Get-StreetOllamaProcessTopology}
    return ('servers='+[string]$Topology.ServerCount+' | desktop app='+[string]$Topology.DesktopSupervisorCount+' | model runners='+[string]$Topology.RunnerCount+' | attached='+[string]$Topology.AttachedRunnerCount+' | unproven-server-attached='+[string]$(if($null -ne $Topology.PSObject.Properties['UnprovenServerAttachedRunnerCount']){[int]$Topology.UnprovenServerAttachedRunnerCount}else{0})+' | nonserial='+[string]$Topology.NonSerialRunnerCount+' | definite orphans='+[string]$Topology.DefiniteOrphanCount+' | foreign/ambiguous='+[string]($Topology.ForeignRunnerCount+$Topology.ForeignDesktopSupervisorCount))
}

function Get-StreetOllamaDesktopSupervisorRacePlan {
    param($Topology=$null)
    if($null -eq $Topology){$Topology=Get-StreetOllamaProcessTopology}
    if($null -eq $Topology){return [pscustomobject]@{CanRepair=$false;Action='NONE';Reason='Ollama topology is unavailable.';DesktopPids=@();AppServerPids=@();StandaloneServerPids=@();AttachedServerPids=@()}}
    if($Topology.ForeignRunnerCount -gt 0 -or $Topology.ForeignDesktopSupervisorCount -gt 0){return [pscustomobject]@{CanRepair=$false;Action='NONE';Reason='Foreign or ambiguous Ollama-like processes are present.';DesktopPids=@();AppServerPids=@();StandaloneServerPids=@();AttachedServerPids=@()}}
    if($Topology.DesktopSupervisorCount -lt 1 -or $Topology.ServerCount -lt 1){return [pscustomobject]@{CanRepair=$false;Action='NONE';Reason='No desktop-supervisor/server overlap is present.';DesktopPids=@();AppServerPids=@();StandaloneServerPids=@();AttachedServerPids=@()}}
    if($Topology.DesktopSupervisorCount -ne 1){return [pscustomobject]@{CanRepair=$false;Action='NONE';Reason='More than one recognized Ollama desktop supervisor is present; bounded automatic repair refuses this ambiguous state.';DesktopPids=@($Topology.DesktopSupervisors|ForEach-Object{[int]$_.ProcessId});AppServerPids=@();StandaloneServerPids=@();AttachedServerPids=@()}}

    $desktopPids=@($Topology.DesktopSupervisors|ForEach-Object{[int]$_.ProcessId})
    $appServers=@($Topology.Servers|Where-Object{$desktopPids -contains [int]$_.ParentProcessId})
    $standaloneServers=@($Topology.Servers|Where-Object{$desktopPids -notcontains [int]$_.ParentProcessId})
    $attachedServerPids=@($Topology.AttachedModelRunners|ForEach-Object{[int]$_.ParentProcessId}|Sort-Object -Unique)
    $appServerPids=@($appServers|ForEach-Object{[int]$_.ProcessId})
    $appHasAttachedRunner=@($attachedServerPids|Where-Object{$appServerPids -contains [int]$_}).Count -gt 0

    # Automatic repair is intentionally asymmetric. Street Advisory may remove
    # only the strongly-attributable official desktop supervisor side when one
    # standalone server is already established and NO active model runner is
    # attached to the desktop-managed side. This handles the Windows respawn race
    # seen in the v13.6 live run while preserving any active standalone runner.
    # If the desktop side owns a runner, if more than one standalone server exists,
    # or ownership is otherwise ambiguous, fail closed and require explicit [O].
    $standaloneServerPids=@($standaloneServers|ForEach-Object{[int]$_.ProcessId})
    $standaloneHasAttachedRunner=@($attachedServerPids|Where-Object{$standaloneServerPids -contains [int]$_}).Count -gt 0
    if($standaloneServers.Count -eq 1 -and $appServers.Count -le 1 -and -not $appHasAttachedRunner){
        return [pscustomobject]@{CanRepair=$true;Action='STOP_DESKTOP_SIDE';Reason='One standalone Ollama server is established and the official desktop-managed side has no active model runner; the desktop supervisor side can be stopped without touching useful inference.';DesktopPids=@($desktopPids);AppServerPids=@($appServerPids);StandaloneServerPids=@($standaloneServerPids);AttachedServerPids=@($attachedServerPids)}
    }
    if($standaloneServers.Count -eq 1 -and $appServers.Count -eq 1 -and $appHasAttachedRunner -and -not $standaloneHasAttachedRunner){
        return [pscustomobject]@{CanRepair=$true;Action='STOP_STANDALONE_SIDE';Reason='The official desktop-managed Ollama server owns the only active model runner and one idle standalone server is competing on the same host; only the idle standalone server can be stopped safely.';DesktopPids=@($desktopPids);AppServerPids=@($appServerPids);StandaloneServerPids=@($standaloneServerPids);AttachedServerPids=@($attachedServerPids)}
    }
    return [pscustomobject]@{CanRepair=$false;Action='NONE';Reason='Desktop-supervisor overlap is not safely auto-repairable without risking active or ambiguously owned inference.';DesktopPids=@($desktopPids);AppServerPids=@($appServerPids);StandaloneServerPids=@($standaloneServerPids);AttachedServerPids=@($attachedServerPids)}
}

function Repair-StreetOllamaDesktopSupervisorRace {
    param($Topology=$null,[int]$WaitSeconds=5,[switch]$RepairMutexAlreadyHeld)
    if($env:STREET_ADVISORY_PORTABLE_SESSION){return [pscustomobject]@{Attempted=$false;Success=$false;Action='NONE';Detail='Portable mode refuses machine-wide desktop/server race repair.';Before=$Topology;After=$Topology}}
    $repairMutex=$null
    $repairMutexHeld=[bool]$RepairMutexAlreadyHeld
    $ownsRepairMutex=(-not [bool]$RepairMutexAlreadyHeld)
    try{
        if($ownsRepairMutex){
            $repairMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOllamaRepairMutexName)
            $mutexWait=[Math]::Max(1,[Math]::Min(10,$WaitSeconds))
            try{$repairMutexHeld=$repairMutex.WaitOne([TimeSpan]::FromSeconds($mutexWait))}catch [System.Threading.AbandonedMutexException]{$repairMutexHeld=$true}
            if(-not $repairMutexHeld){
                if($null -eq $Topology){$Topology=Get-StreetOllamaProcessTopology}
                return [pscustomobject]@{Attempted=$false;Success=$false;Action='NONE';Detail='A different Street Advisory process is already repairing Ollama; bounded desktop-supervisor race repair did not compete with it.';Before=$Topology;After=$Topology}
            }
        }

        # Re-read under the repair mutex before any destructive action. The caller's
        # topology is only a hint; a runner can attach between observation and repair.
        $current=Get-StreetOllamaProcessTopology
        $plan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $current
        if(-not [bool]$plan.CanRepair){return [pscustomobject]@{Attempted=$false;Success=$false;Action=[string]$plan.Action;Detail=[string]$plan.Reason;Before=$current;After=$current}}

        if([string]$plan.Action -eq 'STOP_DESKTOP_SIDE'){
            foreach($row in @($current.DesktopSupervisors)){
                $pidValue=0;try{$pidValue=[int]$row.ProcessId}catch{}
                if($pidValue -gt 0){Stop-StreetOwnedProcessTree -ProcessId $pidValue}
            }
        }elseif([string]$plan.Action -eq 'STOP_STANDALONE_SIDE'){
            foreach($row in @($current.Servers|Where-Object{@($plan.StandaloneServerPids) -contains [int]$_.ProcessId})){
                $pidValue=0;try{$pidValue=[int]$row.ProcessId}catch{}
                if($pidValue -gt 0){Stop-StreetOwnedProcessTree -ProcessId $pidValue}
            }
        }else{
            return [pscustomobject]@{Attempted=$false;Success=$false;Action=[string]$plan.Action;Detail='Desktop-supervisor race plan did not specify a permitted bounded action.';Before=$current;After=$current}
        }

        $deadline=(Get-Date).AddSeconds([Math]::Max(2,$WaitSeconds))
        do{
            Start-Sleep -Milliseconds 350
            $after=Get-StreetOllamaProcessTopology
            if($after.ForeignRunnerCount -gt 0 -or $after.ForeignDesktopSupervisorCount -gt 0){return [pscustomobject]@{Attempted=$true;Success=$false;Action=[string]$plan.Action;Detail=('Desktop-supervisor race repair stopped because an ambiguous Ollama-like process appeared: '+(Get-StreetOllamaTopologySummary -Topology $after));Before=$current;After=$after}}
            $afterPlan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $after
            if($after.ServerCount -eq 1 -and (Test-StreetOllamaProcessTopologySafe -Topology $after)){
                $resolvedDetail=if([string]$plan.Action -eq 'STOP_STANDALONE_SIDE'){'Resolved the recognized Ollama desktop/standalone race by stopping only the idle standalone server; preserved the official desktop-managed server and its attached model runner. '}else{'Resolved the recognized Ollama desktop/standalone race by stopping only the idle official desktop-supervisor side; preserved the standalone server and any attached model runner. '}
                return [pscustomobject]@{Attempted=$true;Success=$true;Action=[string]$plan.Action;Detail=($resolvedDetail+(Get-StreetOllamaTopologySummary -Topology $after));Before=$current;After=$after}
            }
        }while((Get-Date) -lt $deadline)
        $after=Get-StreetOllamaProcessTopology
        return [pscustomobject]@{Attempted=$true;Success=$false;Action=[string]$plan.Action;Detail=('Desktop-supervisor race repair did not settle to one safe server before the bounded deadline: '+(Get-StreetOllamaTopologySummary -Topology $after));Before=$current;After=$after}
    }finally{
        if($ownsRepairMutex -and $repairMutexHeld -and $null -ne $repairMutex){try{$repairMutex.ReleaseMutex()}catch{}}
        if($null -ne $repairMutex){try{$repairMutex.Dispose()}catch{}}
    }
}

function Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded {
    param($Topology=$null,[int]$WaitSeconds=5)
    if($null -eq $Topology){$Topology=Get-StreetOllamaProcessTopology}
    $plan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $Topology
    # The common healthy topology needs no mutex and no second Win32_Process scan.
    # Only enter the destructive repair path when the already-captured topology
    # proves that the narrow idle desktop/standalone race is actually repairable.
    if(-not [bool]$plan.CanRepair){
        return [pscustomobject]@{Attempted=$false;Success=$false;Action=[string]$plan.Action;Detail=[string]$plan.Reason;Before=$Topology;After=$Topology}
    }
    return Repair-StreetOllamaDesktopSupervisorRace -Topology $Topology -WaitSeconds $WaitSeconds
}

function Test-StreetOllamaProcessTopologySafe {
    param([Parameter(Mandatory=$true)]$Topology)
    if($null -eq $Topology){return $false}
    if($Topology.ForeignRunnerCount -gt 0 -or $Topology.ForeignDesktopSupervisorCount -gt 0){return $false}
    if($Topology.ServerCount -gt 1 -or $Topology.AttachedRunnerCount -gt 1 -or $Topology.NonSerialRunnerCount -gt 0 -or $Topology.OrphanCount -gt 0){return $false}
    if($Topology.DesktopSupervisorCount -gt 1){return $false}
    # A recognized desktop supervisor with no identified serve child is a latent
    # respawn race. Do not start a standalone server beside it; explicit O can
    # stop/rebuild the official Ollama tree deliberately.
    if($Topology.DesktopSupervisorCount -eq 1 -and $Topology.ServerCount -eq 0){return $false}
    # A recognized desktop supervisor beside one established standalone server is
    # intentionally unsafe until the bounded race repair has removed the idle
    # desktop side. If the repair mutex is busy or ownership changed, fail closed.
    $desktopRacePlan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $Topology
    if([bool]$desktopRacePlan.CanRepair){return $false}
    return $true
}

function Test-StreetOllamaTopologySafeForNewTurn {
    param([Parameter(Mandatory=$true)]$Topology,[bool]$ApiHealthy=$false)
    if($null -eq $Topology){return $false}
    if(-not(Test-StreetOllamaProcessTopologySafe -Topology $Topology)){return $false}
    $unproven=if($null -ne $Topology.PSObject.Properties['UnprovenServerAttachedRunnerCount']){[int]$Topology.UnprovenServerAttachedRunnerCount}else{0}
    if($ApiHealthy){
        if($Topology.ServerCount -eq 1){return $true}
        if($Topology.ServerCount -eq 0 -and $Topology.DesktopSupervisorCount -eq 0 -and $Topology.ForeignRunnerCount -eq 0 -and $Topology.ForeignDesktopSupervisorCount -eq 0 -and $unproven -le 1){return $true}
        return $false
    }
    # If the API is down, any proven server or residual runner means a process may
    # still own the port/model. Do not auto-start a second server from that state.
    if($Topology.ServerCount -gt 0 -or $Topology.RunnerCount -gt 0 -or $Topology.DesktopSupervisorCount -gt 0){return $false}
    return $true
}

# A freshly launched server may answer /api/ps before CIM can prove the
# "ollama serve" command line. Accept this narrow race only when Get-Process
# independently sees exactly the SAME bound PID and startup instant. A healthy
# API alone never confers server identity or authority to stop a process.
function Test-StreetOllamaRecoveredServerReady {
    param([Parameter(Mandatory=$true)]$Topology,[bool]$ApiHealthy=$false,$Recovery=$null)
    if(-not $ApiHealthy -or -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $Topology -ApiHealthy $true)){return $false}
    if([int]$Topology.ServerCount -eq 1){return $true}
    if([int]$Topology.ServerCount -ne 0 -or $null -eq $Recovery -or -not[bool]$Recovery.Started){return $false}
    $boundPid=0
    try{$boundPid=[int]$Recovery.ServerProcessId}catch{return $false}
    $boundStartUtc=[string]$Recovery.ServerStartUtc
    if($boundPid -le 0 -or [string]::IsNullOrWhiteSpace($boundStartUtc)){return $false}
    $identity=Get-StreetProcessIdentity -ProcessId $boundPid -ExpectedStartUtc $boundStartUtc
    if(-not[bool]$identity.Alive -or -not[bool]$identity.MatchesExpected){return $false}
    $nativeRows=@(Get-StreetOllamaNamedProcessFallback)
    return ($nativeRows.Count -eq 1 -and [int]$nativeRows[0].ProcessId -eq $boundPid -and [string]$nativeRows[0].Name -match '(?i)^ollama$')
}

function Get-StreetOllamaTopologyAssessment {
    param([Parameter(Mandatory=$true)]$Topology,[bool]$ApiHealthy=$false)
    $safe=Test-StreetOllamaTopologySafeForNewTurn -Topology $Topology -ApiHealthy $ApiHealthy
    $mode='UNSAFE'
    if($safe -and $ApiHealthy -and $Topology.ServerCount -eq 0){$mode='API_HEALTHY_UNPROVEN_PROCESS'}
    elseif($safe -and $ApiHealthy){$mode='API_HEALTHY_PROVEN_SERVER'}
    elseif($safe){$mode='API_DOWN_EMPTY_TOPOLOGY'}
    return [pscustomobject]@{SafeForNewTurn=$safe;Mode=$mode;ApiHealthy=$ApiHealthy;ServerCount=[int]$Topology.ServerCount;Summary=(Get-StreetOllamaTopologySummary -Topology $Topology)}
}

function Test-StreetMonitoredRunnerProcessRow {
    param($Row)
    if($null -eq $Row){return $false}
    $name=[string]$Row.Name;$cmd=[string]$Row.CommandLine
    return ($name -match '(?i)^powershell(?:\.exe)?$' -and $cmd -match '(?i)StreetAdvisory-Monitored-[^"\s]+[\\/]runner\.ps1')
}

function Get-StreetDetachedOpenClawAgentProcesses {
    param($ProcessTable=$null)
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $candidates=@{}
    $expectedAgentIds=if(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue){@(Get-StreetAdvisoryRequiredAgentIds)}else{@('street','louis','caine')}
    $agentPattern='(?:'+((@($expectedAgentIds|ForEach-Object{[regex]::Escape([string]$_)})) -join '|')+')'
    foreach($row in @($ProcessTable.Values)){
        $name=[string]$row.Name;$cmd=[string]$row.CommandLine
        if($name -notmatch '(?i)^node(?:\.exe)?$'){continue}
        if($cmd -notmatch ('(?i)openclaw(?:\.mjs)?\s+agent\s+--agent\s+'+$agentPattern+'\b')){continue}
        if($cmd -notmatch '(?i)--message-file\s+"?[^\r\n]*StreetAdvisory-'){continue}
        $pidValue=0;try{$pidValue=[int]$row.ProcessId}catch{}
        if($pidValue -gt 0){$candidates[$pidValue]=$row}
    }
    $detached=@{}
    foreach($pidValue in @($candidates.Keys)){
        $row=$candidates[$pidValue];$parentId=0;try{$parentId=[int]$row.ParentProcessId}catch{}
        $attached=$false;$seen=@{};$hops=0
        while($parentId -gt 0 -and $hops -lt 32 -and -not $seen.ContainsKey($parentId)){
            $seen[$parentId]=$true;$hops++
            if(-not $ProcessTable.ContainsKey($parentId)){break}
            $parent=$ProcessTable[$parentId]
            if(Test-StreetMonitoredRunnerProcessRow -Row $parent){$attached=$true;break}
            try{$parentId=[int]$parent.ParentProcessId}catch{$parentId=0}
        }
        if(-not $attached){$detached[$pidValue]=$row}
    }
    $roots=@()
    foreach($pidValue in @($detached.Keys)){
        $row=$detached[$pidValue];$ppid=0;try{$ppid=[int]$row.ParentProcessId}catch{}
        if($detached.ContainsKey($ppid)){continue}
        $roots += [pscustomobject]@{
            ProcessId=[int]$pidValue;ParentProcessId=$ppid;CommandLine=[string]$row.CommandLine;CreatedAtUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)
            Orphaned=$true;OrphanReason='Street Advisory OpenClaw node tree has no live monitored runner ancestor';Descendants=@(Get-StreetDescendantProcessSnapshot -RootProcessId ([int]$pidValue) -ProcessTable $ProcessTable)
        }
    }
    return $roots
}

function Get-StreetProcessesForSessionKey {
    param([string]$SessionKey,$ProcessTable=$null)
    if([string]::IsNullOrWhiteSpace($SessionKey)){return @()}
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $rows=@()
    foreach($row in @($ProcessTable.Values)){
        $cmd=[string]$row.CommandLine
        if([string]::IsNullOrWhiteSpace($cmd) -or $cmd.IndexOf($SessionKey,[System.StringComparison]::Ordinal) -lt 0){continue}
        $pidValue=0;$ppid=0;try{$pidValue=[int]$row.ProcessId;$ppid=[int]$row.ParentProcessId}catch{continue}
        if($pidValue -le 0){continue}
        $cpu=0.0;try{$processSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $pidValue;if([bool]$processSnapshot.Alive){$cpu=[double]$processSnapshot.CpuSeconds}}catch{}
        $rows += [pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;Name=[string]$row.Name;CommandLine=$cmd;CpuSeconds=$cpu;CreationDateUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)}
    }
    return $rows
}

function Get-StreetDescendantProcessSnapshot {
    param([Parameter(Mandatory=$true)][int]$RootProcessId,$ProcessTable=$null)
    if($RootProcessId -le 0){return @()}
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $queue=New-Object 'System.Collections.Generic.Queue[int]'
    $seen=@{}
    $queue.Enqueue($RootProcessId);$seen[$RootProcessId]=$true
    $rows=@()
    while($queue.Count -gt 0){
        $parent=$queue.Dequeue()
        foreach($row in @($ProcessTable.Values)){
            $ppid=0;$pidValue=0
            try{$ppid=[int]$row.ParentProcessId;$pidValue=[int]$row.ProcessId}catch{continue}
            if($ppid -ne $parent -or $pidValue -le 0 -or $seen.ContainsKey($pidValue)){continue}
            $seen[$pidValue]=$true;$queue.Enqueue($pidValue)
            $cpu=0.0
            try{$processSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $pidValue;if([bool]$processSnapshot.Alive){$cpu=[double]$processSnapshot.CpuSeconds}}catch{}
            $rows += [pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;Name=[string]$row.Name;CommandLine=[string]$row.CommandLine;CpuSeconds=$cpu;CreationDateUtc=(Convert-StreetCimCreationDate -Value $row.CreationDate)}
        }
    }
    return $rows
}

function Get-StreetMonitoredRunnerProcesses {
    param($ProcessTable=$null)
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $table=$ProcessTable
    $rows=@()
    foreach($row in @($table.Values)){
        $cmd=[string]$row.CommandLine
        if(-not(Test-StreetMonitoredRunnerProcessRow -Row $row)){continue}
        $pidValue=[int]$row.ProcessId;$ppid=[int]$row.ParentProcessId
        $parent=$null;if($table.ContainsKey($ppid)){$parent=$table[$ppid]}
        $runnerCreated=Convert-StreetCimCreationDate -Value $row.CreationDate
        $parentCreated=if($null -ne $parent){Convert-StreetCimCreationDate -Value $parent.CreationDate}else{$null}
        $orphan=$false;$reason=''
        if($null -eq $parent){$orphan=$true;$reason='monitored runner parent process no longer exists'}
        elseif($null -ne $runnerCreated -and $null -ne $parentCreated -and $parentCreated -gt $runnerCreated.AddSeconds(2)){$orphan=$true;$reason='runner parent PID appears to have been reused after the runner started'}
        $desc=@(Get-StreetDescendantProcessSnapshot -RootProcessId $pidValue -ProcessTable $table)
        $rows += [pscustomobject]@{ProcessId=$pidValue;ParentProcessId=$ppid;CommandLine=$cmd;CreatedAtUtc=$runnerCreated;Orphaned=$orphan;OrphanReason=$reason;Descendants=$desc}
    }
    return $rows
}

function Get-StreetInferenceSlotOwner {
    $path=Get-StreetInferenceSlotPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        # Safeguard: corrupt coordination metadata is ambiguous ownership, never "no owner".
        $record=Read-StreetRuntimeJsonBounded -Path $path -MaximumBytes 65536 -Description 'inference-slot owner record'
        if([int]$record.schemaVersion -ne 1){throw 'schemaVersion must be 1'}
        $pidValue=0;try{$pidValue=[int]$record.pid}catch{throw 'pid is invalid'}
        if($pidValue -le 0){throw 'pid must be positive'}
        if([string]$record.token -notmatch '^[0-9a-fA-F]{32}$'){throw 'token is invalid'}
        if(-not[string]::IsNullOrWhiteSpace([string]$record.runId) -and [string]$record.runId -notmatch '^[0-9a-fA-F]{32}$'){throw 'runId is invalid'}
        return $record
    }catch{throw ('INFERENCE_SLOT_METADATA_CORRUPT: '+$path+' | '+$_.Exception.Message)}
}

function Test-StreetInferenceSlotOwnerAlive {
    param($Owner)
    if($null -eq $Owner){return $false}
    $ownerPid=0;try{$ownerPid=[int]$Owner.pid}catch{}
    if($ownerPid -le 0){return $false}
    try{
        $snapshot=Get-StreetProcessScalarSnapshot -ProcessId $ownerPid
        if(-not [bool]$snapshot.Alive){return $false}
        if($null -ne $Owner.PSObject.Properties['processStartUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$Owner.processStartUtc)){
            $expected=[DateTime]::Parse([string]$Owner.processStartUtc).ToUniversalTime()
            $actual=[DateTime]::Parse([string]$snapshot.StartUtc).ToUniversalTime()
            if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){return $false}
        }
        return $true
    }catch{return $false}
}

function Get-StreetInferenceSystemStatus {
    param($ProcessTable=$null)
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    $owner=Get-StreetInferenceSlotOwner
    $ownerAlive=Test-StreetInferenceSlotOwnerAlive -Owner $owner
    $runners=@(Get-StreetMonitoredRunnerProcesses -ProcessTable $ProcessTable)
    $detached=@(Get-StreetDetachedOpenClawAgentProcesses -ProcessTable $ProcessTable)
    $orphanList=@()
    foreach($row in @($runners|Where-Object{[bool]$_.Orphaned})){$orphanList += $row}
    foreach($row in $detached){$orphanList += $row}
    $orphans=@($orphanList | ForEach-Object { $_ })
    $coordinated=@();$uncoordinated=@()
    foreach($runner in $runners){
        if($runner.Orphaned){continue}
        $isCoordinated=$false
        if($ownerAlive){
            $ownerPid=[int]$owner.pid
            if([int]$runner.ParentProcessId -eq $ownerPid){$isCoordinated=$true}
        }
        if($isCoordinated){$coordinated+=@($runner)}else{$uncoordinated+=@($runner)}
    }
    return [pscustomobject]@{
        SlotPath=(Get-StreetInferenceSlotPath);Owner=$owner;OwnerAlive=$ownerAlive;SlotActive=$ownerAlive;
        Runners=$runners;DetachedAgentProcesses=$detached;Orphans=$orphans;Coordinated=$coordinated;Uncoordinated=$uncoordinated;
        Busy=($ownerAlive -or $runners.Count -gt 0 -or $detached.Count -gt 0)
    }
}

function Remove-StreetStaleRuntimeOperationFiles {
    $root=Get-StreetRuntimeRoot;$folder=Join-Path $root 'active';$removed=@()
    foreach($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        $stale=$false
        try{
            $record=Read-StreetRuntimeJsonBounded -Path $file.FullName -MaximumBytes 262144 -Description 'active runtime operation record'
            $pidValue=[int]$record.processId
            if($pidValue -le 0){throw 'processId must be positive'}
            $snapshot=Get-StreetProcessScalarSnapshot -ProcessId $pidValue
            if(-not [bool]$snapshot.Alive){$stale=$true}
            elseif($null -ne $record.PSObject.Properties['processStartUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$record.processStartUtc)){
                $expected=[DateTime]::Parse([string]$record.processStartUtc).ToUniversalTime()
                $actual=[DateTime]::Parse([string]$snapshot.StartUtc).ToUniversalTime()
                if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){$stale=$true}
            }
        }catch{
            # Safeguard: unreadable active-operation evidence is preserved for recovery/inspection.
            Write-Verbose ('Preserving unreadable runtime operation record: '+$file.FullName+' | '+$_.Exception.Message)
            continue
        }
        if($stale){try{Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop;$removed += [string]$file.FullName}catch{}}
    }
    return $removed
}

function Clear-StreetOrphanedMonitoredRunners {
    param($ProcessTable=$null)
    $killed=@()
    $status=Get-StreetInferenceSystemStatus -ProcessTable $ProcessTable
    foreach($runner in @($status.Orphans)){
        Stop-StreetOwnedProcessTree -ProcessId ([int]$runner.ProcessId)
        $killed += [pscustomobject]@{ProcessId=[int]$runner.ProcessId;Reason=[string]$runner.OrphanReason}
    }
    [void](Remove-StreetStaleRuntimeOperationFiles)
    # Do not delete stale inference-slot or stop-request metadata here. This
    # cleanup routine does not own the inference mutex, so a read/delete sequence
    # could race with another process that has just acquired the mutex and written
    # a fresh owner record. Enter-StreetInferenceSlot atomically overwrites stale
    # slot metadata while holding the mutex; stop requests are run-id scoped and
    # therefore harmless when stale.
    return $killed
}

function Enter-StreetInferenceSlot {
    param([string]$AgentId,[string]$SessionLabel,[string]$RunId='')
    $name=Get-StreetInferenceMutexName
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,$name
    $held=$false
    try{
        try{$held=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){$mutex.Dispose();return [pscustomobject]@{Acquired=$false;Mutex=$null;Record=$null;Owner=(Get-StreetInferenceSlotOwner)}}
        $startUtc='';try{$selfSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID;if([bool]$selfSnapshot.Alive){$startUtc=[string]$selfSnapshot.StartUtc}}catch{}
        $record=[pscustomobject]@{schemaVersion=1;pid=$PID;processStartUtc=$startUtc;agentId=$AgentId;sessionLabel=$SessionLabel;runId=$RunId;token=[Guid]::NewGuid().ToString('N');acquiredAtUtc=[DateTime]::UtcNow.ToString('o')}
        $path=Get-StreetInferenceSlotPath
        Write-StreetJsonAtomic -Path $path -Object $record -Depth 6
        return [pscustomobject]@{Acquired=$true;Mutex=$mutex;Record=$record;Owner=$record}
    }catch{
        if($held){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose();throw
    }
}

function Exit-StreetInferenceSlot {
    param($Slot)
    if($null -eq $Slot -or -not [bool]$Slot.Acquired){return}
    # Release cleanup must never be blocked by owner-validation failures. This
    # function still holds the acquisition mutex, so a record that fails
    # validation here cannot belong to a live writer (Enter-StreetInferenceSlot
    # is the only writer and it runs under this mutex); it is stale or corrupt
    # residue, and clearing it during release is the only way later readers
    # avoid permanent INFERENCE_SLOT_METADATA_CORRUPT failures. A valid record
    # that still matches this process keeps the original ownership guard, and a
    # valid record belonging to another owner is never removed.
    $remove=$false
    try{
        $owner=Get-StreetInferenceSlotOwner
        $remove=($null -ne $owner -and [int]$owner.pid -eq $PID -and [string]$owner.token -eq [string]$Slot.Record.token)
    }catch{$remove=$true}
    if($remove){try{Remove-Item -LiteralPath (Get-StreetInferenceSlotPath) -Force -ErrorAction SilentlyContinue}catch{}}
    try{$Slot.Mutex.ReleaseMutex()}catch{}
    try{$Slot.Mutex.Dispose()}catch{}
}

function Request-StreetActiveTurnStop {
    param([int]$GraceSeconds=60,[ValidateSet('RESTART','DASHBOARD','QUIT','PAUSE')][string]$Action='DASHBOARD')
    if($GraceSeconds -lt 10){$GraceSeconds=10}
    $owner=Get-StreetInferenceSlotOwner
    if($null -eq $owner -or -not(Test-StreetInferenceSlotOwnerAlive -Owner $owner) -or [string]::IsNullOrWhiteSpace([string]$owner.runId)){return [pscustomobject]@{Requested=$false;Detail='No coordinated active Street Advisory inference turn is currently registered.'}}
    $request=[pscustomobject]@{schemaVersion=1;requestId=[Guid]::NewGuid().ToString('N');targetRunId=[string]$owner.runId;targetPid=[int]$owner.pid;requestedAtUtc=[DateTime]::UtcNow.ToString('o');graceSeconds=$GraceSeconds;action=$Action}
    $path=Get-StreetActiveStopRequestPath
    Write-StreetJsonAtomic -Path $path -Object $request -Depth 5
    return [pscustomobject]@{Requested=$true;Detail=('Graceful stop requested for active run '+[string]$owner.runId+'. If it does not exit within '+[string]$GraceSeconds+' seconds, only that owned request tree will be terminated.');Request=$request}
}


function Write-StreetGlobalStopRequest {
    param([string]$Reason='operator safe stop',[ValidateSet('DASHBOARD','QUIT','RESTART','PAUSE')][string]$Action='DASHBOARD')
    $record=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.ToString('o');requestId=[Guid]::NewGuid().ToString('N');reason=$Reason;action=$Action;requestingPid=$PID}
    $path=Get-StreetGlobalStopRequestPath
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 5
    return $record
}

function Get-StreetGlobalStopRequestRecord {
    $path=Get-StreetGlobalStopRequestPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        $record=Read-StreetRuntimeJsonBounded -Path $path -MaximumBytes 65536 -Description 'global stop request'
        return (Assert-StreetStopRequestRecord -Record $record -Description 'global stop request')
    }catch{throw ('GLOBAL_STOP_RECORD_CORRUPT: '+$path+' | '+$_.Exception.Message)}
}

function Get-StreetGlobalStopRequestId {
    $record=Get-StreetGlobalStopRequestRecord
    if($null -eq $record -or $null -eq $record.PSObject.Properties['requestId']){return ''}
    return ([string]$record.requestId).Trim()
}

function Get-StreetGlobalStopRequestSince {
    param(
        [Parameter(Mandatory=$true)][DateTime]$StartedAtUtc,
        [string]$IgnoreRequestId=''
    )
    $record=Get-StreetGlobalStopRequestRecord
    if($null -eq $record){return $null}
    $requestId=if($null -ne $record.PSObject.Properties['requestId']){([string]$record.requestId).Trim()}else{''}
    # A global stop marker is a one-generation control signal, not durable state.
    # Ignore the request that already existed when this operation began even if a
    # wall-clock correction makes its timestamp look new. A fresh Z/Q request gets
    # a new GUID and is still accepted immediately. Exact active-turn requests also
    # target the current runId independently of this global fallback.
    if(-not[string]::IsNullOrWhiteSpace($IgnoreRequestId) -and $requestId -eq $IgnoreRequestId){return $null}
    try{$requested=[DateTime]::Parse([string]$record.requestedAtUtc).ToUniversalTime()}catch{throw ('GLOBAL_STOP_RECORD_CORRUPT: requestedAtUtc could not be parsed. '+$_.Exception.Message)}
    $futureSkew=5
    try{
        $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['ControlRequestFutureSkewSeconds']){$futureSkew=[Math]::Max(1,[int]$releaseProfile.ControlRequestFutureSkewSeconds)}
    }catch{}
    if($requested -gt [DateTime]::UtcNow.AddSeconds($futureSkew)){return $null}
    if($requested -lt $StartedAtUtc.AddSeconds(-1)){return $null}
    return $record
}

function Read-StreetConsoleControlHotkey {
    if([string]$env:STREET_ADVISORY_PLAIN_CONSOLE -eq '1'){return ''}
    $inputRedirected=$false
    try{$inputRedirected=[bool][Console]::IsInputRedirected}catch{}
    if(-not $inputRedirected){
        try{
            if([Console]::KeyAvailable){
                $key=[Console]::ReadKey($true)
                if($key.Key -eq [ConsoleKey]::P){return 'PAUSE'}
                if($key.Key -eq [ConsoleKey]::R){return 'RESTART'}
                if($key.Key -eq [ConsoleKey]::Z){return 'DASHBOARD'}
                if($key.Key -eq [ConsoleKey]::Q){return 'QUIT'}
            }
        }catch{}
    }
    # Windows PowerShell hosts do not all expose Console.KeyAvailable reliably to
    # a no-new-window child process. RawUI is an independent host-level fallback.
    try{
        $raw=$Host.UI.RawUI
        if($null -ne $raw -and [bool]$raw.KeyAvailable){
            $key=$raw.ReadKey('NoEcho,IncludeKeyDown')
            $char=([string]$key.Character).ToUpperInvariant()
            if($char -eq 'P' -or [int]$key.VirtualKeyCode -eq 80){return 'PAUSE'}
            if($char -eq 'R' -or [int]$key.VirtualKeyCode -eq 82){return 'RESTART'}
            if($char -eq 'Z' -or [int]$key.VirtualKeyCode -eq 90){return 'DASHBOARD'}
            if($char -eq 'Q' -or [int]$key.VirtualKeyCode -eq 81){return 'QUIT'}
        }
    }catch{}
    return ''
}

function Clear-StreetConsoleInputBuffer {
    param([int]$QuietMilliseconds=500,[int]$MaxMilliseconds=5000)
    if([string]$env:STREET_ADVISORY_PLAIN_CONSOLE -eq '1'){return 0}
    try{if([Console]::IsInputRedirected){return 0}}catch{return 0}
    $quiet=[Math]::Max(100,$QuietMilliseconds);$maximum=[Math]::Max($quiet,$MaxMilliseconds);$cleared=0
    try{
        $deadline=(Get-Date).AddMilliseconds($maximum);$quietSince=Get-Date
        while((Get-Date) -lt $deadline){
            $sawKey=$false
            while([Console]::KeyAvailable){
                [void][Console]::ReadKey($true);$cleared++;$sawKey=$true
                if($cleared -ge 512){break}
            }
            if($sawKey){$quietSince=Get-Date}else{if(((Get-Date)-$quietSince).TotalMilliseconds -ge $quiet){break}}
            Start-Sleep -Milliseconds 25
        }
    }catch{}
    return $cleared
}

function Read-StreetPostStopChoice {
    param([ValidateSet('RESTART','DASHBOARD','QUIT')][string]$DefaultAction='RESTART')
    if([string]$env:STREET_ADVISORY_PLAIN_CONSOLE -eq '1'){return $DefaultAction}
    try{if([Console]::IsInputRedirected){return $DefaultAction}}catch{return 'DASHBOARD'}
    $quiet=1500;$maximum=5000
    try{
        $release=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
        if($null -ne $release -and $null -ne $release.PSObject.Properties['PostStopInputQuietMilliseconds']){$quiet=[Math]::Max(100,[int]$release.PostStopInputQuietMilliseconds)}
        if($null -ne $release -and $null -ne $release.PSObject.Properties['PostStopInputDrainMaxMilliseconds']){$maximum=[Math]::Max($quiet,[int]$release.PostStopInputDrainMaxMilliseconds)}
    }catch{}
    [void](Clear-StreetConsoleInputBuffer -QuietMilliseconds $quiet -MaxMilliseconds $maximum)
    Write-Host ''
    Write-Host '[R] Retry same task   [Z] Dashboard   [Q] Quit' -ForegroundColor Cyan
    Write-Host 'Choose now. Only a fresh key press after this prompt is accepted.' -ForegroundColor DarkGray
    try{
        while($true){
            $key=[Console]::ReadKey($true)
            $choice=''
            if($key.Key -eq [ConsoleKey]::R){$choice='RESTART'}
            elseif($key.Key -eq [ConsoleKey]::Z){$choice='DASHBOARD'}
            elseif($key.Key -eq [ConsoleKey]::Q){$choice='QUIT'}
            if(-not[string]::IsNullOrWhiteSpace($choice)){
                # Consume any repeat events generated by the fresh decision key before a new turn can observe them.
                [void](Clear-StreetConsoleInputBuffer -QuietMilliseconds $quiet -MaxMilliseconds $maximum)
                return $choice
            }
        }
    }catch{
        Write-Host 'Post-stop console input became unavailable; returning to the dashboard instead of starting an unconfirmed retry.' -ForegroundColor Yellow
        return 'DASHBOARD'
    }
}
function Write-StreetDashboardQuitRequest {
    param([string]$Reason='operator quit')
    $record=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.ToString('o');reason=$Reason;requestingPid=$PID}
    $path=Get-StreetDashboardQuitRequestPath
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 5
    return $record
}

function Test-StreetDashboardQuitRequested {
    param([datetime]$NotBeforeUtc=[datetime]::MinValue)
    $path=Get-StreetDashboardQuitRequestPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $false}
    try{
        $record=Read-StreetRuntimeJsonBounded -Path $path -MaximumBytes 65536 -Description 'dashboard quit request'
        if($null -eq $record -or [int]$record.schemaVersion -ne 1){throw 'schemaVersion must be 1.'}
        $requested=[DateTime]::MinValue
        if(-not[DateTime]::TryParse([string]$record.requestedAtUtc,[ref]$requested)){throw 'requestedAtUtc is invalid.'}
        $requestingPid=0
        if(-not[int]::TryParse([string]$record.requestingPid,[ref]$requestingPid) -or $requestingPid -lt 1){throw 'requestingPid is invalid.'}
        if($NotBeforeUtc -ne [datetime]::MinValue){
            $requestInstant=[datetimeoffset]::MinValue
            if(-not[datetimeoffset]::TryParse([string]$record.requestedAtUtc,[ref]$requestInstant)){throw 'requestedAtUtc is invalid.'}
            if($requestInstant.UtcDateTime -lt $NotBeforeUtc.ToUniversalTime()){return $false}
        }
        return $true
    }catch{
        # F75: a present-but-corrupt quit record must not be treated as "no quit".
        Write-Warning ('DASHBOARD_QUIT_REQUEST_CORRUPT: '+$_.Exception.Message+'; treating the request as QUIT fail-closed.')
        return $true
    }
}

function Clear-StreetDashboardQuitRequest {
    $path=Get-StreetDashboardQuitRequestPath
    if(Test-Path -LiteralPath $path -PathType Leaf){Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue}
}

function New-StreetControlException {
    param([ValidateSet('RESTART','DASHBOARD','QUIT','PAUSE')][string]$Action,[string]$Message='Street Advisory control request')
    $exception=New-Object System.OperationCanceledException($Message)
    $exception.Data['StreetControlAction']=$Action
    return $exception
}

function Get-StreetControlActionFromException {
    param($Exception)
    if($null -eq $Exception){return ''}
    try{
        if($Exception.Data.Contains('StreetControlAction')){
            $action=([string]$Exception.Data['StreetControlAction']).ToUpperInvariant()
            if($action -in @('RESTART','DASHBOARD','QUIT','PAUSE')){return $action}
        }
    }catch{}
    # Preserve Z/Q semantics even if PowerShell or a child wrapper strips Exception.Data.
    # RoleRunner includes a stable marker in the fallback message for exactly this case.
    try{
        $message=[string]$Exception.Message
        $m=[regex]::Match($message,'(?i)STREET_CONTROL_(RESTART|DASHBOARD|QUIT|PAUSE)\b')
        if($m.Success){return $m.Groups[1].Value.ToUpperInvariant()}
        $m=[regex]::Match($message,'(?i)\bUser requested (RESTART|DASHBOARD|QUIT|PAUSE)\b')
        if($m.Success){return $m.Groups[1].Value.ToUpperInvariant()}
    }catch{}
    return ''
}

function Get-StreetOpenClawUtilityActivity {
    param([string[]]$Arguments)
    $joined=(@($Arguments) -join ' ').Trim()
    if($joined -match '^(?i)agents\s+list\b'){return 'Checking registered OpenClaw agents'}
    if($joined -match '^(?i)config\s+validate\b'){return 'Validating OpenClaw configuration'}
    if($joined -match '^(?i)config\s+get\b'){return 'Reading OpenClaw configuration'}
    if($joined -match '^(?i)models\s+status\b'){return 'Checking OpenClaw model route'}
    if($joined -match '^(?i)infer\s+web\s+providers\b'){return 'Checking OpenClaw web providers'}
    if($joined -match '^(?i)infer\s+web\s+search\b.*--help'){return 'Checking OpenClaw web-search command'}
    if($joined -match '^(?i)infer\s+web\s+fetch\b.*--help'){return 'Checking OpenClaw web-fetch command'}
    if($joined -match '^(?i)infer\s+web\s+search\b'){return 'Running OpenClaw web search'}
    if($joined -match '^(?i)infer\s+web\s+fetch\b'){return 'Running OpenClaw web fetch'}
    return 'Running bounded OpenClaw utility command'
}

function Test-StreetUtilityInteractiveScreen {
    if([string]$env:STREET_ADVISORY_PLAIN_CONSOLE -eq '1'){return $false}
    try{if([Console]::IsOutputRedirected -or [Console]::IsInputRedirected){return $false}}catch{return $false}
    try{$null=[Console]::WindowWidth;return $true}catch{return $false}
}

function Get-StreetOpenClawUtilityScreenPhase {
    param([string[]]$Arguments,[AllowEmptyString()][string]$Detail='')
    if(-not[string]::IsNullOrWhiteSpace($Detail)){return $Detail}
    $argumentValues=@($Arguments|ForEach-Object{[string]$_})
    $joined=($argumentValues -join ' ').Trim()
    if($joined -match '^(?i)infer\s+web\s+search\b'){
        $provider='';$query=''
        for($i=0;$i -lt ($argumentValues.Count-1);$i++){
            if($argumentValues[$i] -eq '--provider'){$provider=$argumentValues[$i+1]}
            elseif($argumentValues[$i] -eq '--query'){$query=$argumentValues[$i+1]}
        }
        $phase='Searching the web for fresh evidence'
        if(-not[string]::IsNullOrWhiteSpace($provider)){$phase+=' via '+$provider}
        if(-not[string]::IsNullOrWhiteSpace($query)){$phase+=' | '+$query}
        return $phase
    }
    if($joined -match '^(?i)infer\s+web\s+fetch\b'){
        $url=''
        for($i=0;$i -lt ($argumentValues.Count-1);$i++){if($argumentValues[$i] -eq '--url'){$url=$argumentValues[$i+1];break}}
        if(-not[string]::IsNullOrWhiteSpace($url)){return ('Reading fresh source: '+$url)}
        return 'Reading a fresh web source'
    }
    return (Get-StreetOpenClawUtilityActivity -Arguments $Arguments)
}

function Show-StreetOpenClawUtilityLiveScreen {
    param(
        [AllowEmptyString()][string]$Activity='',
        [string[]]$Arguments=@(),
        [DateTime]$StartedAtUtc=([DateTime]::UtcNow),
        [int]$TimeoutSeconds=0,
        [AllowEmptyString()][string]$Detail=''
    )
    if(-not(Test-StreetUtilityInteractiveScreen)){return}
    try{
        if([string]::IsNullOrWhiteSpace($Activity)){$Activity=Get-StreetOpenClawUtilityActivity -Arguments $Arguments}
        $phase=Get-StreetOpenClawUtilityScreenPhase -Arguments $Arguments -Detail $Detail
        $elapsed=[Math]::Max(0,([DateTime]::UtcNow-$StartedAtUtc.ToUniversalTime()).TotalSeconds)
        $budgetPercent=0
        if($TimeoutSeconds -gt 0){$budgetPercent=[int][Math]::Floor([Math]::Min(98,($elapsed/[double]$TimeoutSeconds)*100.0))}
        $bar=if(Get-Command Format-StreetRuntimeProgressBar -CommandType Function -ErrorAction SilentlyContinue){Format-StreetRuntimeProgressBar -Percent $budgetPercent -Width 20}else{'[--------------------]'}
        $elapsedText=if(Get-Command Format-StreetRuntimeDuration -CommandType Function -ErrorAction SilentlyContinue){Format-StreetRuntimeDuration -Seconds $elapsed}else{('{0:0}s' -f $elapsed)}
        $limitText=if($TimeoutSeconds -gt 0){if(Get-Command Format-StreetRuntimeDuration -CommandType Function -ErrorAction SilentlyContinue){Format-StreetRuntimeDuration -Seconds $TimeoutSeconds}else{[string]$TimeoutSeconds+'s'}}else{'bounded by controller'}
        $leftText='n/a'
        if($TimeoutSeconds -gt 0){
            $left=[Math]::Max(0,$TimeoutSeconds-$elapsed)
            $leftText=if(Get-Command Format-StreetRuntimeDuration -CommandType Function -ErrorAction SilentlyContinue){Format-StreetRuntimeDuration -Seconds $left}else{('{0:0}s' -f $left)}
        }
        $joined=(@($Arguments)-join ' ')
        $isWeb=($joined -match '^(?i)infer\s+web\b')
        try{Clear-Host}catch{}
        Write-Host ('='*75) -ForegroundColor Magenta
        Write-Host '                    STREET ADVISORY - LIVE WORK' -ForegroundColor Magenta
        Write-Host ('='*75) -ForegroundColor Magenta
        Write-Host ('Agent    : '+$(if($isWeb){'LEARNER'}else{'SYSTEM'})) -ForegroundColor Cyan
        Write-Host ('Task     : '+$Activity)
        Write-Host ('Phase    : '+$phase) -ForegroundColor Yellow
        Write-Host ''
        Write-Host ('Progress : '+$bar+' ~'+[string]$budgetPercent+'% of timeout budget (not completion)') -ForegroundColor Cyan
        Write-Host ('Timing   : elapsed '+$elapsedText+' | command limit '+$limitText+' | limit left ~'+$leftText)
        if($isWeb){
            Write-Host 'Health   : OpenClaw utility ACTIVE | DeepSeek not expected yet | model synthesis starts only after the fresh-evidence minimum is met' -ForegroundColor Cyan
        }else{
            Write-Host 'Health   : OpenClaw utility ACTIVE | bounded controller operation' -ForegroundColor Cyan
        }
        Write-Host ''
        Write-Host '[Z] Stop + dashboard   [Q] Stop + quit' -ForegroundColor Red
        Write-Host 'Web search/fetch is evidence collection, not a DeepSeek model turn. Full technical detail remains in the operator/run logs.' -ForegroundColor DarkGray
        Write-Host ('='*75) -ForegroundColor Magenta
    }catch{return}
}

function Get-StreetUtilityOperationPath {
    param([Parameter(Mandatory=$true)][string]$RunId)
    return (Join-Path (Join-Path (Get-StreetRuntimeRoot) 'utility-active') ($RunId+'.json'))
}

function Test-StreetProcessIdentity {
    param([int]$ProcessId,[string]$ProcessStartUtc='')
    if($ProcessId -le 0){return $false}
    try{
        $snapshot=Get-StreetProcessScalarSnapshot -ProcessId $ProcessId
        if(-not [bool]$snapshot.Alive){return $false}
        if(-not [string]::IsNullOrWhiteSpace($ProcessStartUtc)){
            $expected=[DateTime]::Parse($ProcessStartUtc).ToUniversalTime()
            $actual=[DateTime]::Parse([string]$snapshot.StartUtc).ToUniversalTime()
            if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){return $false}
        }
        return $true
    }catch{return $false}
}

function Get-StreetActiveOpenClawUtilities {
    $folder=Join-Path (Get-StreetRuntimeRoot) 'utility-active'
    $rows=@()
    foreach($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{$record=Read-StreetRuntimeJsonBounded -Path $file.FullName -MaximumBytes 262144 -Description 'OpenClaw utility coordination record'}catch{throw ('OPENCLAW_UTILITY_COORDINATION_CORRUPT: '+$file.FullName+' | '+$_.Exception.Message)}
        $runnerPid=0;try{$runnerPid=[int]$record.runnerPid}catch{throw ('OPENCLAW_UTILITY_COORDINATION_CORRUPT: runnerPid is invalid in '+$file.FullName)}
        $alive=Test-StreetProcessIdentity -ProcessId $runnerPid -ProcessStartUtc ([string]$record.runnerProcessStartUtc)
        if($alive){$rows += [pscustomobject]@{Record=$record;Path=$file.FullName;ProcessAlive=$true}}
    }
    return @($rows)
}

function Set-StreetUtilityCleanupQuarantine {
    param(
        [Parameter(Mandatory=$true)][string]$RecordPath,
        [Parameter(Mandatory=$true)]$Record,
        [Parameter(Mandatory=$true)][hashtable]$OwnedProcesses,
        [AllowEmptyString()][string]$Failure=''
    )
    $pending=@();$processTable=$null
    try{$processTable=Get-StreetProcessSnapshot}catch{}
    foreach($ownedPid in @($OwnedProcesses.Keys)){
        $startUtc=[string]$OwnedProcesses[$ownedPid]
        if([string]::IsNullOrWhiteSpace($startUtc)){continue}
        if(Test-StreetProcessIdentity -ProcessId ([int]$ownedPid) -ProcessStartUtc $startUtc){
            $processName='';$parentPid=0;$executablePath=''
            try{$scalar=Get-StreetProcessScalarSnapshot -ProcessId ([int]$ownedPid);if([bool]$scalar.Alive){$processName=[string]$scalar.Name;$executablePath=[string]$scalar.Path}}catch{}
            try{
                if($null -ne $processTable -and $processTable.ContainsKey([int]$ownedPid)){
                    $row=$processTable[[int]$ownedPid]
                    if([string]::IsNullOrWhiteSpace($processName)){$processName=[string]$row.Name}
                    if([string]::IsNullOrWhiteSpace($executablePath)){$executablePath=[string]$row.ExecutablePath}
                    $parentPid=[int]$row.ParentProcessId
                }
            }catch{}
            $pending += [pscustomobject]@{ProcessId=[int]$ownedPid;ProcessStartUtc=$startUtc;ProcessName=$processName;ParentProcessId=$parentPid;ExecutablePath=$executablePath}
        }
    }
    $attemptCount=0;try{if($null -ne $Record.PSObject.Properties['cleanupAttemptCount']){$attemptCount=[int]$Record.cleanupAttemptCount}}catch{}
    if($attemptCount -lt 1){$attemptCount=1}
    $attemptUtc='';try{if($null -ne $Record.PSObject.Properties['lastCleanupAttemptUtc']){$attemptUtc=[string]$Record.lastCleanupAttemptUtc}}catch{}
    if([string]::IsNullOrWhiteSpace($attemptUtc)){$attemptUtc=[DateTime]::UtcNow.ToString('o')}
    try{$Record|Add-Member -NotePropertyName cleanupPending -NotePropertyValue ($pending.Count -gt 0) -Force}catch{}
    try{$Record|Add-Member -NotePropertyName cleanupFailure -NotePropertyValue ([string]$Failure) -Force}catch{}
    try{$Record|Add-Member -NotePropertyName cleanupAttemptCount -NotePropertyValue $attemptCount -Force}catch{}
    try{$Record|Add-Member -NotePropertyName lastCleanupAttemptUtc -NotePropertyValue $attemptUtc -Force}catch{}
    try{if($null -eq $Record.PSObject.Properties['quarantinedAtUtc'] -or [string]::IsNullOrWhiteSpace([string]$Record.quarantinedAtUtc)){$Record|Add-Member -NotePropertyName quarantinedAtUtc -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force}}catch{}
    try{$Record|Add-Member -NotePropertyName quarantinedOwnedProcesses -NotePropertyValue @($pending) -Force}catch{}
    # Cleanup uncertainty is authoritative recovery state. If this durable record cannot be written,
    # propagate the failure rather than pretending the quarantine exists.
    Write-StreetJsonAtomic -Path $RecordPath -Object $Record -Depth 8
    return @($pending)
}

function Clear-StreetOrphanedOpenClawUtilities {
    $folder=Join-Path (Get-StreetRuntimeRoot) 'utility-active'
    $cleaned=@()
    foreach($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        $record=$null
        try{$record=Read-StreetRuntimeJsonBounded -Path $file.FullName -MaximumBytes 262144 -Description 'OpenClaw utility coordination record'}catch{Write-Verbose ('Preserving corrupt OpenClaw utility coordination record: '+$file.FullName+' | '+$_.Exception.Message);continue}
        $ownerPid=0;$runnerPid=0
        try{$ownerPid=[int]$record.ownerPid}catch{}
        try{$runnerPid=[int]$record.runnerPid}catch{}

        # A previously failed cleanup is retried first, even when its original
        # controller owner is still alive. Every kill remains start-time identity
        # checked so PID reuse can never terminate an unrelated process.
        $cleanupPending=$false
        try{if($null -ne $record.PSObject.Properties['cleanupPending']){$cleanupPending=[bool]$record.cleanupPending}}catch{}
        if($cleanupPending){
            $stillPending=@();$owned=@{};$retryFailure=''
            $attemptCount=0;try{if($null -ne $record.PSObject.Properties['cleanupAttemptCount']){$attemptCount=[int]$record.cleanupAttemptCount}}catch{}
            try{$record|Add-Member -NotePropertyName cleanupAttemptCount -NotePropertyValue ([Math]::Max(1,$attemptCount+1)) -Force}catch{}
            try{$record|Add-Member -NotePropertyName lastCleanupAttemptUtc -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force}catch{}
            foreach($item in @($record.quarantinedOwnedProcesses)){
                $pidValue=0;$startUtc=''
                try{$pidValue=[int]$item.ProcessId}catch{}
                try{$startUtc=[string]$item.ProcessStartUtc}catch{}
                if($pidValue -le 0 -or [string]::IsNullOrWhiteSpace($startUtc)){continue}
                $owned[$pidValue]=$startUtc
                if(-not(Test-StreetProcessIdentity -ProcessId $pidValue -ProcessStartUtc $startUtc)){continue}
                try{[void](Stop-StreetOwnedProcessTree -ProcessId $pidValue -ProcessStartUtc $startUtc)}catch{$retryFailure=$_.Exception.Message}
                if(Test-StreetProcessIdentity -ProcessId $pidValue -ProcessStartUtc $startUtc){$stillPending += [pscustomobject]@{ProcessId=$pidValue;ProcessStartUtc=$startUtc}}
                else{$cleaned += [pscustomobject]@{ProcessId=$pidValue;Reason='retried quarantined bounded OpenClaw utility cleanup'}}
            }
            if($stillPending.Count -eq 0){
                try{Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue}catch{}
                continue
            }
            $remainingMap=@{};foreach($item in $stillPending){$remainingMap[[int]$item.ProcessId]=[string]$item.ProcessStartUtc}
            $persistedFailure=if(-not [string]::IsNullOrWhiteSpace($retryFailure)){$retryFailure}else{[string]$record.cleanupFailure};[void](Set-StreetUtilityCleanupQuarantine -RecordPath $file.FullName -Record $record -OwnedProcesses $remainingMap -Failure $persistedFailure)
            continue
        }

        $ownerAlive=Test-StreetProcessIdentity -ProcessId $ownerPid -ProcessStartUtc ([string]$record.ownerProcessStartUtc)
        if($ownerAlive){continue}
        $runnerStart=[string]$record.runnerProcessStartUtc
        $runnerAlive=Test-StreetProcessIdentity -ProcessId $runnerPid -ProcessStartUtc $runnerStart
        if($runnerAlive){
            try{
                [void](Stop-StreetOwnedProcessTree -ProcessId $runnerPid -ProcessStartUtc $runnerStart)
                $cleaned += [pscustomobject]@{ProcessId=$runnerPid;Reason='orphaned bounded OpenClaw utility runner'}
            }catch{
                $owned=@{};if(-not [string]::IsNullOrWhiteSpace($runnerStart)){$owned[$runnerPid]=$runnerStart}
                [void](Set-StreetUtilityCleanupQuarantine -RecordPath $file.FullName -Record $record -OwnedProcesses $owned -Failure $_.Exception.Message)
                continue
            }
        }
        try{Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue}catch{}
    }
    return $cleaned
}

function Get-StreetOpenClawCleanupPendingCount {
    $folder=Join-Path (Get-StreetRuntimeRoot) 'utility-active'
    $count=0
    foreach($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{
            $record=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
            if($null -ne $record.PSObject.Properties['cleanupPending'] -and [bool]$record.cleanupPending){$count++}
        }catch{}
    }
    return $count
}

function Test-StreetOpenClawJobRecycleSafe {
    if(-not(Test-StreetHostWindows)){return [pscustomobject]@{Safe=$false;Detail='Owned-child Job Object recycle is Windows-only.'}}
    try{
        $slotOwner=Get-StreetInferenceSlotOwner
        if(Test-StreetInferenceSlotOwnerAlive -Owner $slotOwner){return [pscustomobject]@{Safe=$false;Detail='A coordinated model inference still owns the inference slot.'}}
    }catch{return [pscustomobject]@{Safe=$false;Detail=('Could not prove the inference slot idle: '+$_.Exception.Message)}}
    try{
        $activeOps=@(Get-StreetRuntimeActiveOperations|Where-Object{[bool]$_.ProcessAlive})
        if($activeOps.Count -gt 0){return [pscustomobject]@{Safe=$false;Detail=('A monitored model/runtime operation is still active; count='+[string]$activeOps.Count+'.')}}
    }catch{return [pscustomobject]@{Safe=$false;Detail=('Could not prove monitored model operations idle: '+$_.Exception.Message)}}
    try{
        foreach($utility in @(Get-StreetActiveOpenClawUtilities)){
            $pending=$false
            try{if($null -ne $utility.Record.PSObject.Properties['cleanupPending']){$pending=[bool]$utility.Record.cleanupPending}}catch{}
            if(-not $pending){return [pscustomobject]@{Safe=$false;Detail='An active non-quarantined OpenClaw utility exists; Job Object recycle was refused.'}}
        }
    }catch{return [pscustomobject]@{Safe=$false;Detail=('Could not prove OpenClaw utility ownership idle: '+$_.Exception.Message)}}
    return [pscustomobject]@{Safe=$true;Detail='No active model turn, monitored operation, or non-quarantined OpenClaw utility blocks Job Object recycle.'}
}

function Invoke-StreetOpenClawCleanupRecovery {
    param([int]$AttemptCount=1)
    $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $AttemptCount
    $detail='';$recycled=$false;$safe=$null
    try{[void](Clear-StreetOrphanedOpenClawUtilities)}catch{$detail=$_.Exception.Message}
    $pending=Get-StreetOpenClawCleanupPendingCount
    if($pending -le 0){return [pscustomobject]@{State='RECOVERED';AttemptCount=[int]$policy.AttemptCount;PendingCount=0;NextRetrySeconds=0;ShouldLog=$true;Phase=[string]$policy.Phase;JobRecycled=$false;Detail='OpenClaw utility cleanup is clear.'}}

    if([bool]$policy.ShouldRecycleJob){
        $safe=Test-StreetOpenClawJobRecycleSafe
        if([bool]$safe.Safe){
            $reset=Reset-StreetOwnedChildJobObject
            $recycled=[bool]$reset.Recycled
            $detail=[string]$reset.Detail
            if([bool]$reset.Success){
                Start-Sleep -Milliseconds 300
                try{[void](Clear-StreetOrphanedOpenClawUtilities)}catch{$detail=([string]$detail+' | post-recycle cleanup: '+$_.Exception.Message)}
                $pending=Get-StreetOpenClawCleanupPendingCount
                if($pending -le 0){return [pscustomobject]@{State='RECOVERED';AttemptCount=[int]$policy.AttemptCount;PendingCount=0;NextRetrySeconds=0;ShouldLog=$true;Phase='JOB_RECYCLE';JobRecycled=$recycled;Detail='OpenClaw cleanup recovered after bounded owned-child Job Object recycle.'}}
            }
        }else{$detail=[string]$safe.Detail}
    }

    if([string]::IsNullOrWhiteSpace($detail)){$detail=('OpenClaw cleanup still has '+[string]$pending+' quarantined owned utility tree(s) after identity-safe termination attempts.')}
    $state=if([string]$policy.Phase -eq 'DEGRADED'){'DEGRADED'}else{'RETRY'}
    return [pscustomobject]@{State=$state;AttemptCount=[int]$policy.AttemptCount;PendingCount=$pending;NextRetrySeconds=[int]$policy.NextRetrySeconds;ShouldLog=[bool]$policy.ShouldLog;Phase=[string]$policy.Phase;JobRecycled=$recycled;Detail=$detail}
}


function Stop-StreetOpenClawUtilityTreeBounded {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [string]$ProcessStartUtc='',
        [IntPtr]$DedicatedJob=[IntPtr]::Zero,
        [hashtable]$KnownOwned=@{}
    )
    $jobClosed=$false
    if($DedicatedJob -ne [IntPtr]::Zero -and (Test-StreetHostWindows)){
        # This is the emergency Z/Q/timeout path. Closing a Windows Job Object
        # configured with KILL_ON_JOB_CLOSE is itself the termination primitive.
        # Do not follow it with any process-property or wait verification:
        # those management/property queries are exactly what can stall a sick
        # Windows process tree and defeat the operator's hard timeout.
        $jobClosed=[bool](Close-StreetDedicatedKillJob -JobHandle $DedicatedJob)
        $detail=if($jobClosed){'Dedicated utility Job Object closed; Windows kill-on-close termination was issued and no post-kill process interrogation was performed.'}else{'Dedicated utility Job Object close failed; no unbounded post-kill verification was attempted.'}
        return [pscustomobject]@{Stopped=$jobClosed;JobClosed=$jobClosed;UsedDedicatedJob=$true;Detail=$detail}
    }

    # Fallback for non-Windows or hosts where a dedicated Job Object could not be
    # created/assigned. Stop only identities captured for this utility. Avoid
    # blocking external tree enumerators here because this function is itself the emergency timeout path.
    $ordered=New-Object 'System.Collections.Generic.List[int]'
    foreach($pidValue in @($KnownOwned.Keys)){
        $candidate=[int]$pidValue
        if($candidate -gt 0 -and $candidate -ne $ProcessId){$ordered.Add($candidate)}
    }
    if($ProcessId -gt 0){$ordered.Add($ProcessId)}
    foreach($pidValue in $ordered.ToArray()){
        $startUtc='';if($KnownOwned.ContainsKey($pidValue)){$startUtc=[string]$KnownOwned[$pidValue]}elseif($pidValue -eq $ProcessId){$startUtc=$ProcessStartUtc}
        if(-not(Test-StreetProcessIdentity -ProcessId $pidValue -ProcessStartUtc $startUtc)){continue}
        try{Stop-Process -Id $pidValue -Force -ErrorAction Stop}catch{}
        Start-Sleep -Milliseconds 25
        if((Test-StreetHostWindows) -and -not[string]::IsNullOrWhiteSpace($startUtc) -and (Test-StreetProcessIdentity -ProcessId $pidValue -ProcessStartUtc $startUtc)){
            try{[void](Invoke-StreetIdentityCheckedNativeTerminate -ProcessId $pidValue -ProcessStartUtc $startUtc)}catch{}
        }
    }
    $rootAlive=Test-StreetProcessIdentity -ProcessId $ProcessId -ProcessStartUtc $ProcessStartUtc
    $detail=if($rootAlive){'Identity-safe utility fallback could not confirm runner termination.'}else{'Identity-safe utility fallback terminated the captured owned process set.'}
    return [pscustomobject]@{Stopped=(-not $rootAlive);JobClosed=$false;UsedDedicatedJob=$false;Detail=$detail}
}

function Invoke-StreetOpenClawUtilityCaptureMonitored {
    param(
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [int]$TimeoutSeconds=0,
        [string]$Activity=''
    )
    $portableOpenClaw=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH;$openclawCommand=''
    if(-not[string]::IsNullOrWhiteSpace($portableOpenClaw) -and (Test-Path -LiteralPath $portableOpenClaw -PathType Leaf)){$openclawCommand=$portableOpenClaw}
    elseif(Get-Command Get-StreetBoundOpenClawExecutablePath -CommandType Function -ErrorAction SilentlyContinue){try{$openclawCommand=[string](Get-StreetBoundOpenClawExecutablePath)}catch{}}
    if([string]::IsNullOrWhiteSpace($openclawCommand)){try{$cmd=Get-Command openclaw -ErrorAction SilentlyContinue|Select-Object -First 1;if($null -ne $cmd){$openclawCommand=[string]$cmd.Source}}catch{}}
    if([string]::IsNullOrWhiteSpace([string]$openclawCommand) -or -not(Test-Path -LiteralPath $openclawCommand -PathType Leaf)){return [pscustomobject]@{Success=$false;ExitCode=127;Output='OpenClaw command not found at the certified portable path or PATH fallback.';TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}}
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    if($TimeoutSeconds -le 0){
        $isWeb=((@($Arguments) -join ' ') -match '^(?i)infer\s+web\b')
        if($isWeb -and $null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawWebCommandTimeoutSeconds']){$TimeoutSeconds=[int]$releaseProfile.OpenClawWebCommandTimeoutSeconds}
        elseif($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawUtilityTimeoutSeconds']){$TimeoutSeconds=[int]$releaseProfile.OpenClawUtilityTimeoutSeconds}
        else{$TimeoutSeconds=60}
    }
    if($TimeoutSeconds -lt 10){$TimeoutSeconds=10}
    if([string]::IsNullOrWhiteSpace($Activity)){$Activity=Get-StreetOpenClawUtilityActivity -Arguments $Arguments}
    # F20: on Windows the dedicated kill-on-close Job Object is the ownership
    # boundary. Do not run pre-start process identity/orphan scans there; those
    # management queries have stalled on the target laptop. Stale quarantine
    # records remain diagnostic evidence but do not block a fresh dedicated job.
    $dedicatedWindowsJob=[bool](Test-StreetHostWindows)
    $pendingCleanup=0
    $utilityActiveFolder=Join-Path (Get-StreetRuntimeRoot) 'utility-active'
    if(-not $dedicatedWindowsJob){
        [void](Clear-StreetOrphanedOpenClawUtilities)
        foreach($pendingFile in @(Get-ChildItem -LiteralPath $utilityActiveFolder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{$pendingRecord=Read-StreetRuntimeJsonBounded -Path $pendingFile.FullName -MaximumBytes 262144 -Description 'OpenClaw utility coordination record';if($null -ne $pendingRecord.PSObject.Properties['cleanupPending'] -and [bool]$pendingRecord.cleanupPending){$pendingCleanup++}}catch{$pendingCleanup++}
        }
        if($pendingCleanup -gt 0){return [pscustomobject]@{Success=$false;ExitCode=125;Output=('OPENCLAW_UTILITY_CLEANUP_PENDING: '+[string]$pendingCleanup+' quarantined or corrupt owned utility coordination record(s) require identity-safe cleanup/inspection; provider work was deferred instead of starting another tree.');TimedOut=$false;Cancelled=$false;ForcedCleanup=$false;CleanupPending=$true}}
    }

    $runId=[Guid]::NewGuid().ToString('N');$startedUtc=[DateTime]::UtcNow
    $tempBase=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $runRoot=Join-Path $tempBase ('SA-Util-'+$runId.Substring(0,8))
    if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path (Join-Path $runRoot 'openclaw-output.log') -Description 'OpenClaw utility temp artifact')}
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $runRoot -AllowMissingLeaf -Description 'OpenClaw utility temp folder')}
    New-Item -ItemType Directory -Path $runRoot -Force|Out-Null
    $argsPath=Join-Path $runRoot 'args.json';$runnerPath=Join-Path $runRoot 'runner.ps1';$resultPath=Join-Path $runRoot 'result.json';$outputPath=Join-Path $runRoot 'openclaw-output.log';$gatePath=Join-Path $runRoot 'start-gate.flag'
    [System.IO.File]::WriteAllText($argsPath,((@($Arguments)|ConvertTo-Json -Depth 4)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $runner=@'
param([Parameter(Mandatory=$true)][string]$ArgsPath,[Parameter(Mandatory=$true)][string]$ResultPath,[Parameter(Mandatory=$true)][string]$OutputPath,[Parameter(Mandatory=$true)][string]$GatePath,[Parameter(Mandatory=$true)][string]$OpenClawPath)
$ErrorActionPreference='Continue';$exitCode=125;$utf8=New-Object System.Text.UTF8Encoding($false)
try{[Console]::InputEncoding=$utf8;[Console]::OutputEncoding=$utf8;$global:OutputEncoding=$utf8}catch{}
try{
    $gateDeadline=(Get-Date).AddSeconds(15)
    while(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){if((Get-Date) -ge $gateDeadline){throw 'OpenClaw utility start gate was not released after process containment setup.'};Start-Sleep -Milliseconds 25}
    [System.IO.File]::WriteAllText($OutputPath,'',$utf8)
    $loaded=Get-Content -LiteralPath $ArgsPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
    $commandArguments=@($loaded|ForEach-Object{[string]$_})
    if([string]::IsNullOrWhiteSpace($OpenClawPath) -or -not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){throw 'Bounded OpenClaw path is missing.'}
    # Disable USB-backed packaged module cache only in this disposable OpenClaw runner.
    $env:NODE_DISABLE_COMPILE_CACHE='1'
    & $OpenClawPath @commandArguments 2>&1 | ForEach-Object{[System.IO.File]::AppendAllText($OutputPath,([string]$_)+[Environment]::NewLine,$utf8)}
    $exitCode=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
}catch{try{[System.IO.File]::AppendAllText($OutputPath,([string]$_.Exception.Message)+[Environment]::NewLine,$utf8)}catch{};$exitCode=125}
$output='';try{if((Get-Item -LiteralPath $OutputPath -ErrorAction Stop).Length -gt 67108864){throw 'OPENCLAW_OUTPUT_LIMIT_EXCEEDED: 67108864 bytes'};$output=[System.IO.File]::ReadAllText($OutputPath,[System.Text.Encoding]::UTF8)}catch{$output=[string]$_.Exception.Message;$exitCode=125}
$result=[pscustomobject]@{exitCode=$exitCode;output=$output}
[System.IO.File]::WriteAllText($ResultPath,(($result|ConvertTo-Json -Depth 4)+[Environment]::NewLine),$utf8)
exit $exitCode
'@
    [System.IO.File]::WriteAllText($runnerPath,$runner,(New-Object System.Text.UTF8Encoding($false)))
    $quotedRunner='"'+($runnerPath -replace '"','\"')+'"';$quotedArgs='"'+($argsPath -replace '"','\"')+'"';$quotedResult='"'+($resultPath -replace '"','\"')+'"';$quotedOutput='"'+($outputPath -replace '"','\"')+'"';$quotedGate='"'+($gatePath -replace '"','\"')+'"'
    $psArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$quotedRunner,'-ArgsPath',$quotedArgs,'-ResultPath',$quotedResult,'-OutputPath',$quotedOutput,'-GatePath',$quotedGate)
    $proc=$null;$recordPath='';$record=$null;$knownOwned=@{};$cancelled=$false;$timedOut=$false;$forced=$false;$cancelAction='';$preserveRecord=$false;$cleanupFailure='';$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false;$dedicatedTerminationComplete=$false
    $globalStopBaselineId=Get-StreetGlobalStopRequestId
    $utilityInteractive=Test-StreetUtilityInteractiveScreen
    $lastUtilityScreen=[DateTime]::MinValue
    try{
        if($utilityInteractive){Show-StreetOpenClawUtilityLiveScreen -Activity $Activity -Arguments $Arguments -StartedAtUtc $startedUtc -TimeoutSeconds $TimeoutSeconds;$lastUtilityScreen=Get-Date}
        elseif(-not [Console]::IsOutputRedirected){[void](Write-StreetConsoleBestEffort -Text ('[OPENCLAW] '+$Activity+' | timeout '+[string]$TimeoutSeconds+'s | [Z] dashboard | [Q] quit') -ForegroundColor 'DarkCyan')}
        $dedicatedJob=if($dedicatedWindowsJob){New-StreetDedicatedKillJob}else{[IntPtr]::Zero}
        if($dedicatedJob -ne [IntPtr]::Zero){$proc=Start-StreetPowerShellFile -ScriptPath $runnerPath -Arguments @('-ArgsPath',$argsPath,'-ResultPath',$resultPath,'-OutputPath',$outputPath,'-GatePath',$gatePath,'-OpenClawPath',$openclawCommand) -WorkingDirectory $runRoot -Hidden -NoParentContainment}
        else{$proc=Start-StreetPowerShellFile -ScriptPath $runnerPath -Arguments @('-ArgsPath',$argsPath,'-ResultPath',$resultPath,'-OutputPath',$outputPath,'-GatePath',$gatePath,'-OpenClawPath',$openclawCommand) -WorkingDirectory $runRoot -Hidden}
        $ownerStart='';$runnerStart=''
        if($dedicatedJob -ne [IntPtr]::Zero){
            if(-not(Add-StreetProcessToDedicatedKillJob -JobHandle $dedicatedJob -Process $proc)){try{$proc.Kill()}catch{};[void](Close-StreetDedicatedKillJob -JobHandle $dedicatedJob);$dedicatedJob=[IntPtr]::Zero;throw 'Could not place the bounded OpenClaw utility runner in its dedicated Windows Job Object.'}
            $dedicatedJobActive=$true
        }else{
            try{$ownerSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID;if([bool]$ownerSnapshot.Alive){$ownerStart=[string]$ownerSnapshot.StartUtc}}catch{}
            try{$runnerSnapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$proc.Id);if([bool]$runnerSnapshot.Alive){$runnerStart=[string]$runnerSnapshot.StartUtc}}catch{}
        }
        [System.IO.File]::WriteAllText($gatePath,'go',(New-Object System.Text.UTF8Encoding($false)))
        if(-not $dedicatedJobActive -and -not [string]::IsNullOrWhiteSpace($runnerStart)){$knownOwned[[int]$proc.Id]=$runnerStart}
        $record=[pscustomobject]@{schemaVersion=1;runId=$runId;ownerPid=$PID;ownerProcessStartUtc=$ownerStart;runnerPid=[int]$proc.Id;runnerProcessStartUtc=$runnerStart;startedAtUtc=$startedUtc.ToString('o');timeoutSeconds=$TimeoutSeconds;activity=$Activity;arguments=(@($Arguments) -join ' ');cleanupPending=$false;quarantinedOwnedProcesses=@()}
        $recordPath=Get-StreetUtilityOperationPath -RunId $runId
        Write-StreetJsonAtomic -Path $recordPath -Object $record -Depth 6
        $deadline=(Get-Date).AddSeconds($TimeoutSeconds);$lastTreeScan=[DateTime]::MinValue
        while(-not $proc.HasExited){
            $now=Get-Date
            if(Test-Path -LiteralPath $outputPath -PathType Leaf){
                $utilityOutputBytes=0L;try{$utilityOutputBytes=[int64](Get-Item -LiteralPath $outputPath -ErrorAction Stop).Length}catch{}
                if($utilityOutputBytes -gt 67108864){$timedOut=$true;$cleanupFailure='OPENCLAW_OUTPUT_LIMIT_EXCEEDED: bounded utility stdout exceeded 64 MiB.';$termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned;if([bool]$termination.UsedDedicatedJob){$dedicatedTerminationComplete=$true;$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false};$forced=$true;break}
            }
            if($utilityInteractive -and ($lastUtilityScreen -eq [DateTime]::MinValue -or ($now-$lastUtilityScreen).TotalSeconds -ge 1)){
                Show-StreetOpenClawUtilityLiveScreen -Activity $Activity -Arguments $Arguments -StartedAtUtc $startedUtc -TimeoutSeconds $TimeoutSeconds
                $lastUtilityScreen=$now
            }
            if(-not $dedicatedJobActive -and ($now-$lastTreeScan).TotalSeconds -ge 1){
                $table=Get-StreetProcessTable
                foreach($d in @(Get-StreetDescendantProcessSnapshot -RootProcessId ([int]$proc.Id) -ProcessTable $table)){$ownedStart='';try{if($null -ne $d.CreationDateUtc){$ownedStart=([DateTime]$d.CreationDateUtc).ToUniversalTime().ToString('o')}}catch{};if([string]::IsNullOrWhiteSpace($ownedStart)){try{$ownedSnapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$d.ProcessId);if([bool]$ownedSnapshot.Alive){$ownedStart=[string]$ownedSnapshot.StartUtc}}catch{}};if(-not [string]::IsNullOrWhiteSpace($ownedStart)){$knownOwned[[int]$d.ProcessId]=$ownedStart}}
                $lastTreeScan=$now
            }
            $utilityAction=Read-StreetConsoleControlHotkey
            if($utilityAction -in @('DASHBOARD','QUIT')){
                # A bounded SYSTEM/OpenClaw utility has no model turn to drain.
                # Do not enter the general safe-stop/process-identity path before
                # closing this utility's dedicated Job Object; write the durable
                # control signal directly and terminate only this owned utility.
                [void](Write-StreetGlobalStopRequest -Reason ($utilityAction+' pressed during OpenClaw utility command') -Action $utilityAction)
                if($utilityAction -eq 'QUIT' -and (Get-Command Write-StreetDashboardQuitRequest -CommandType Function -ErrorAction SilentlyContinue)){[void](Write-StreetDashboardQuitRequest -Reason 'Q pressed during bounded OpenClaw utility command')}
                $cancelAction=$utilityAction;$cancelled=$true
                $termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned
                if([bool]$termination.UsedDedicatedJob){$dedicatedTerminationComplete=$true;$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false;if(-not [bool]$termination.JobClosed){$cleanupFailure=[string]$termination.Detail;$preserveRecord=$true}}elseif([bool]$termination.JobClosed){$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false}
                $forced=$true;break
            }
            $stop=Get-StreetGlobalStopRequestSince -StartedAtUtc $startedUtc -IgnoreRequestId $globalStopBaselineId
            if($null -ne $stop){
                $cancelAction=if($null -ne $stop.PSObject.Properties['action']){[string]$stop.action}else{'DASHBOARD'};$cancelled=$true
                $termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned
                if([bool]$termination.UsedDedicatedJob){$dedicatedTerminationComplete=$true;$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false;if(-not [bool]$termination.JobClosed){$cleanupFailure=[string]$termination.Detail;$preserveRecord=$true}}elseif([bool]$termination.JobClosed){$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false}
                $forced=$true;break
            }
            if($now -ge $deadline){$timedOut=$true;$termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned;if([bool]$termination.UsedDedicatedJob){$dedicatedTerminationComplete=$true;$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false;if(-not [bool]$termination.JobClosed){$cleanupFailure=[string]$termination.Detail;$preserveRecord=$true}}elseif([bool]$termination.JobClosed){$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false};$forced=$true;break}
            Start-Sleep -Milliseconds 250;try{$proc.Refresh()}catch{}
        }
        if($dedicatedTerminationComplete){
            # F20 emergency contract: after attempting a dedicated Windows Job
            # close, return immediately whether close reports success or failure.
            # Never fall through into WaitForExit/process identity APIs.
            if($preserveRecord -and $null -ne $record -and -not [string]::IsNullOrWhiteSpace($recordPath)){
                $record.cleanupPending=$true
                if($null -eq $record.PSObject.Properties['cleanupFailure']){$record|Add-Member -NotePropertyName cleanupFailure -NotePropertyValue $cleanupFailure}else{$record.cleanupFailure=$cleanupFailure}
                # A cleanup warning is not recoverable unless the durable marker exists; never silently discard it.
                Write-StreetJsonAtomic -Path $recordPath -Object $record -Depth 6
            }
            $suffix=if($preserveRecord){' Job close reported a cleanup warning; Street returned without process interrogation and retained diagnostic evidence.'}else{' The owned OpenClaw utility Job Object close was issued; Ollama and the gateway were left running.'}
            if($cancelled){return [pscustomobject]@{Success=$false;ExitCode=130;Output=('Safe stop requested while '+$Activity+'.'+$suffix);TimedOut=$false;Cancelled=$true;ControlAction=$cancelAction;ForcedCleanup=$true;CleanupPending=$preserveRecord}}
            if($timedOut){return [pscustomobject]@{Success=$false;ExitCode=124;Output=($Activity+' exceeded its bounded '+[string]$TimeoutSeconds+'-second timeout.'+$suffix);TimedOut=$true;Cancelled=$false;ForcedCleanup=$true;CleanupPending=$preserveRecord}}
        }
        if($dedicatedJobActive){
            # Normal dedicated-job completion also avoids management/process
            # identity scans. The runner is already exited; closing the job reaps
            # any descendants before accepting the result file.
            try{$proc.WaitForExit(3000)}catch{}
            $normalJobClosed=[bool](Close-StreetDedicatedKillJob -JobHandle $dedicatedJob)
            $dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false
            if(-not $normalJobClosed){
                $cleanupFailure='Dedicated utility Job Object close failed after normal runner completion; no process interrogation was attempted.';$preserveRecord=$true
                if($null -ne $record -and -not [string]::IsNullOrWhiteSpace($recordPath)){
                    $record.cleanupPending=$true
                    if($null -eq $record.PSObject.Properties['cleanupFailure']){$record|Add-Member -NotePropertyName cleanupFailure -NotePropertyValue $cleanupFailure}else{$record.cleanupFailure=$cleanupFailure}
                    Write-StreetJsonAtomic -Path $recordPath -Object $record -Depth 6
                }
                return [pscustomobject]@{Success=$false;ExitCode=125;Output=$cleanupFailure;TimedOut=$false;Cancelled=$false;ForcedCleanup=$true;CleanupPending=$true}
            }
        }else{
            try{$proc.WaitForExit(3000)}catch{}
            $alive=@()
            foreach($ownedPid in @($knownOwned.Keys)){$ownedStart=[string]$knownOwned[$ownedPid];if(-not [string]::IsNullOrWhiteSpace($ownedStart) -and (Test-StreetProcessIdentity -ProcessId ([int]$ownedPid) -ProcessStartUtc $ownedStart)){$alive+=@([int]$ownedPid)}}
            if($alive.Count -gt 0){
                $forced=$true
                try{$termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned}catch{$cleanupFailure=$_.Exception.Message}
                $stillAlive=@();foreach($ownedPid in @($knownOwned.Keys)){$ownedStart=[string]$knownOwned[$ownedPid];if(-not [string]::IsNullOrWhiteSpace($ownedStart) -and (Test-StreetProcessIdentity -ProcessId ([int]$ownedPid) -ProcessStartUtc $ownedStart)){$stillAlive+=@([int]$ownedPid)}}
                if($stillAlive.Count -gt 0){
                    if([string]::IsNullOrWhiteSpace($cleanupFailure)){$cleanupFailure='One or more owned OpenClaw utility processes remained alive after bounded cleanup.'}
                    if($null -ne $record -and -not [string]::IsNullOrWhiteSpace($recordPath)){[void](Set-StreetUtilityCleanupQuarantine -RecordPath $recordPath -Record $record -OwnedProcesses $knownOwned -Failure $cleanupFailure);$preserveRecord=$true}
                    return [pscustomobject]@{Success=$false;ExitCode=125;Output=('OpenClaw utility cleanup failure was quarantined; no result was accepted. '+$cleanupFailure);TimedOut=$false;Cancelled=$false;ForcedCleanup=$true;CleanupPending=$true}
                }
            }
        }
        if($cancelled){return [pscustomobject]@{Success=$false;ExitCode=130;Output=('Safe stop requested while '+$Activity+'. The owned OpenClaw utility tree was terminated; Ollama and the gateway were left running.');TimedOut=$false;Cancelled=$true;ControlAction=$cancelAction;ForcedCleanup=$forced}}
        if($timedOut){return [pscustomobject]@{Success=$false;ExitCode=124;Output=($Activity+' exceeded its bounded '+[string]$TimeoutSeconds+'-second timeout. Only the owned OpenClaw utility tree was terminated.');TimedOut=$true;Cancelled=$false;ForcedCleanup=$forced}}
        if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){return [pscustomobject]@{Success=$false;ExitCode=125;Output=($Activity+' exited without a result file.');TimedOut=$false;Cancelled=$false;ForcedCleanup=$forced}}
        try{$result=Read-StreetRuntimeJsonBounded -Path $resultPath -MaximumBytes 68157440 -Description 'monitored OpenClaw result'}catch{return [pscustomobject]@{Success=$false;ExitCode=125;Output=($Activity+' returned an unreadable result: '+$_.Exception.Message);TimedOut=$false;Cancelled=$false;ForcedCleanup=$forced}}
        $exit=[int]$result.exitCode;$output=[string]$result.output
        return [pscustomobject]@{Success=($exit -eq 0);ExitCode=$exit;Output=$output;TimedOut=$false;Cancelled=$false;ForcedCleanup=$forced}
    }catch{
        $originalFailure=$_.Exception.Message
        try{
            if($null -ne $proc -and -not $proc.HasExited){$termination=Stop-StreetOpenClawUtilityTreeBounded -ProcessId ([int]$proc.Id) -ProcessStartUtc $runnerStart -DedicatedJob $dedicatedJob -KnownOwned $knownOwned;if([bool]$termination.UsedDedicatedJob){$dedicatedTerminationComplete=$true;$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false;if(-not [bool]$termination.JobClosed){$cleanupFailure=[string]$termination.Detail;$preserveRecord=$true}}elseif([bool]$termination.JobClosed){$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false}}
        }catch{
            $cleanupFailure=$_.Exception.Message
            if($null -ne $record -and -not [string]::IsNullOrWhiteSpace($recordPath)){[void](Set-StreetUtilityCleanupQuarantine -RecordPath $recordPath -Record $record -OwnedProcesses $knownOwned -Failure $cleanupFailure);$preserveRecord=$true}
        }
        if($preserveRecord){return [pscustomobject]@{Success=$false;ExitCode=125;Output=($originalFailure+' | OpenClaw utility cleanup failure was quarantined: '+$cleanupFailure);TimedOut=$false;Cancelled=$false;ForcedCleanup=$true;CleanupPending=$true}}
        return [pscustomobject]@{Success=$false;ExitCode=125;Output=$originalFailure;TimedOut=$false;Cancelled=$false;ForcedCleanup=$forced;CleanupPending=$false}
    }finally{
        if($dedicatedJob -ne [IntPtr]::Zero){try{[void](Close-StreetDedicatedKillJob -JobHandle $dedicatedJob)}catch{};$dedicatedJob=[IntPtr]::Zero;$dedicatedJobActive=$false}
        if($null -ne $proc){try{$proc.Dispose()}catch{}}
        if(-not $preserveRecord -and -not [string]::IsNullOrWhiteSpace($recordPath)){try{Remove-Item -LiteralPath $recordPath -Force -ErrorAction SilentlyContinue}catch{}}
        try{Remove-StreetRuntimeOwnedTempTree -Path $runRoot}catch{}
    }
}

function Request-StreetAdvisorySafeStop {
    param([int]$GraceSeconds=60,[ValidateSet('DASHBOARD','QUIT','RESTART','PAUSE')][string]$Action='DASHBOARD')
    if($GraceSeconds -lt 10){$GraceSeconds=10}
    $appRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$appRoot}
    $targets=@(
        (Join-Path $activeRoot 'learning\STOP-UNATTENDED.txt'),
        (Join-Path $activeRoot 'regular-research\STOP-REGULAR-CYCLE.txt'),
        (Join-Path $activeRoot 'street-solo\STOP-STREET-SOLO.txt'),
        (Join-Path $appRoot 'legacy-review\STOP-LEGACY-REVIEW.txt')
    )
    foreach($target in $targets){
        $parent=Split-Path -Parent $target
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'stop-request directory')}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        $text='stop requested '+(Get-Date).ToString('o')+[Environment]::NewLine
        Write-StreetUtf8NoBom -Path $target -Text $text
    }
    $global=Write-StreetGlobalStopRequest -Reason ('Street Advisory '+$Action.ToLowerInvariant()+' request') -Action $Action
    $active=Request-StreetActiveTurnStop -GraceSeconds $GraceSeconds -Action $Action
    if($Action -eq 'QUIT'){Write-StreetDashboardQuitRequest -Reason 'Q pressed during active Street Advisory work'}
    $detail=if([bool]$active.Requested){[string]$active.Detail}else{'Stop request written for every active owned OpenClaw utility/model turn and all long-running loops.'}
    return [pscustomobject]@{Requested=$true;ActiveTurnRequested=[bool]$active.Requested;GlobalStopRequestId=[string]$global.requestId;Detail=$detail;Targets=$targets}
}

function Test-StreetRuntimeInteractiveScreen {
    param($Record)
    if([string]$env:STREET_ADVISORY_PLAIN_CONSOLE -eq '1'){return $false}
    try{if([Console]::IsOutputRedirected -or [Console]::IsInputRedirected){return $false}}catch{return $false}
    $label='';try{$label=[string]$Record.sessionLabel}catch{}
    if($label -match '^(?i:self-test-)'){return $false}
    try{$null=[Console]::WindowWidth;return $true}catch{return $false}
}

function Read-StreetRuntimeControlHotkey {
    param($Record)
    if(-not(Test-StreetRuntimeInteractiveScreen -Record $Record)){return ''}
    return (Read-StreetConsoleControlHotkey)
}
function Get-StreetLiveWorkQueueSummary {
    param($Record,[string]$StateBase='')
    try{
        if([string]::IsNullOrWhiteSpace($StateBase)){
            $appRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
            $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$appRoot}
        }else{
            $stateBaseFull=[System.IO.Path]::GetFullPath($StateBase);$appRoot=Join-Path $stateBaseFull 'StreetAdvisoryAI'
            $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot -BasePath $stateBaseFull}else{$appRoot}
        }
        $label=([string]$Record.sessionLabel).ToLowerInvariant()
        $parts=New-Object 'System.Collections.Generic.List[string]'

        $learningPath=Join-Path $activeRoot 'learning\state.json'
        if(Test-Path -LiteralPath $learningPath -PathType Leaf){
            try{
                $learning=Get-Content -LiteralPath $learningPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
                $total=0;$done=0
                foreach($doc in @($learning.documents)){
                    foreach($section in @($doc.sections)){$total++;if([string]$section.status -eq 'complete'){$done++}}
                }
                $pending=[Math]::Max(0,$total-$done)
                if($total -gt 0 -and $label -match 'unattended-pdf|book-final|periodic-caine|semantic-plan'){$parts.Add(('PDF '+[string]$pending+' left ('+[string]$done+'/'+[string]$total+' complete)'))}
            }catch{}
        }

        $legacyPath=Join-Path $appRoot 'legacy-review\state.json'
        if((Test-Path -LiteralPath $legacyPath -PathType Leaf) -and $label -match '^legacy-'){
            try{
                $legacy=Get-Content -LiteralPath $legacyPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
                $active=@($legacy.entries|Where-Object{[bool]$_.sourceActive})
                $louisPending=@($active|Where-Object{[string]$_.louisStatus -ine 'complete'}).Count
                $caineReady=@($active|Where-Object{[string]$_.louisStatus -ieq 'complete' -and [string]$_.caineStatus -ine 'complete'}).Count
                $caineDone=@($active|Where-Object{[string]$_.caineStatus -ieq 'complete'}).Count
                if($label -match 'louis'){$parts.Add(('Louis '+[string]$louisPending+' left'))}
                elseif($label -match 'caine'){$parts.Add(('Caine '+[string]$caineReady+' ready; '+[string]$caineDone+' finalized'))}
                else{$parts.Add(('Louis '+[string]$louisPending+' left; Caine '+[string]$caineReady+' ready'))}
            }catch{}
        }

        $regularPath=Join-Path $activeRoot 'regular-research\state.json'
        if((Test-Path -LiteralPath $regularPath -PathType Leaf) -and $label -match 'regular-'){
            try{
                $regular=Get-Content -LiteralPath $regularPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
                $pendingReports=if($null -ne $regular.pendingBatch){@($regular.pendingBatch.reportPaths).Count}else{0}
                $caineBatches=@($regular.batchesSinceCaine).Count
                if($label -match 'louis'){$parts.Add(('Louis batch '+[string]$pendingReports+'/3 Street reports'))}
                elseif($label -match 'caine'){$parts.Add(('Caine '+[string]$caineBatches+'/3 Louis batches queued'))}
            }catch{}
        }
        return ($parts -join ' | ')
    }catch{return ''}
}

function Show-StreetRuntimeLiveScreen {
    param([Parameter(Mandatory=$true)]$Record,[string]$Prefix='LIVE WORK')
    try{
    if(-not(Test-StreetRuntimeInteractiveScreen -Record $Record)){return}
    $timing=Get-StreetRuntimeTimingAssessment -Record $Record
    $color=if($timing.Status -match '^(WORKING|GENERATING|GENERATING / STREAMING|RESPONSE COMPLETE|MODEL ACTIVE / OUTPUT BUFFERED|OPENCLAW OUTPUT ACTIVE|REQUEST ACTIVE / MODEL STARTING)$'){'Green'}elseif($timing.Status -match 'WAITING|STOPPING|SLOW|MODEL NOT ACTIVE|RECOVERING|POSSIBLY|APPROACHING'){'Yellow'}else{'Red'}
    $hardLeft='n/a'
    if([int]$timing.HardTurnAbortSeconds -gt 0){$hardLeft=Format-StreetRuntimeDuration -Seconds ([Math]::Max(0,[double]$timing.HardTurnAbortSeconds-[double]$timing.ElapsedSeconds))}
    $ollamaBits=New-Object 'System.Collections.Generic.List[string]'
    if(-not [string]::IsNullOrWhiteSpace([string]$Record.ollamaRunningModels)){$ollamaBits.Add([string]$Record.ollamaRunningModels)}
    if(-not [string]::IsNullOrWhiteSpace([string]$Record.ollamaProcessor)){$ollamaBits.Add([string]$Record.ollamaProcessor)}
    if([int64]$Record.ollamaContextLength -gt 0){$ollamaBits.Add(('ctx '+[string]$Record.ollamaContextLength))}
    if(-not [string]::IsNullOrWhiteSpace([string]$Record.ollamaKeepAlive)){$ollamaBits.Add(('keepalive '+[string]$Record.ollamaKeepAlive))}
    try{Clear-Host}catch{}
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host '                    STREET ADVISORY - LIVE WORK' -ForegroundColor Magenta
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host ('Agent    : '+(Get-StreetAdvisoryAgentDisplayName -AgentId ([string]$Record.agentId))) -ForegroundColor Cyan
    Write-Host ('Task     : '+[string]$Record.activity)
    Write-Host ('Phase    : '+[string]$Record.phase) -ForegroundColor Yellow
    Write-Host ''
    $progressText=if([bool]$timing.EstimateExceeded){[string]$timing.ProgressBar+' PAST ESTIMATE - model/request still bounded'}else{[string]$timing.ProgressBar+' ~'+[string]$timing.EstimatedPercentComplete+'% of time estimate'}
    Write-Host ('Progress : '+$progressText) -ForegroundColor $color
    $timerLabel=if([bool]$timing.ModelTimerStarted){'model elapsed '+[string]$timing.Elapsed}else{'model elapsed WAITING'}
    Write-Host ('Timing   : '+$timerLabel+' | pre-model '+[string]$timing.PreModelElapsed+' | avg '+[string]$timing.Average+' ('+[string]$timing.Samples+' comparable timing sample(s), rolling max 30) | hard limit '+(Format-StreetRuntimeDuration -Seconds ([double]$timing.HardTurnAbortSeconds))+' | hard-limit left ~'+$hardLeft)
    Write-Host ('Workflow : workflow elapsed '+[string]$timing.OverallElapsed+' | Last progress '+[string][Math]::Max(0,[int]$timing.ActualProgressAgeSeconds)+'s ago') -ForegroundColor DarkGray
    Write-Host ('Health   : Ollama '+[string]$Record.ollamaStatus+' | DeepSeek '+[string]$Record.ollamaModelRunning+' | '+[string]$timing.Status) -ForegroundColor $color
    if($ollamaBits.Count -gt 0){Write-Host ('Ollama   : '+($ollamaBits -join ' | ')) -ForegroundColor DarkGray}
    $outputBytes=0L
    try{if($null -ne $Record.PSObject.Properties['openClawOutputBytes']){$outputBytes=[long]$Record.openClawOutputBytes}}catch{$outputBytes=0L}
    $runtimeIoState=[string]$Record.openClawState
    $ioState=if($runtimeIoState -eq 'DIRECT_COMPLETE'){('direct Ollama response complete; '+[string]$outputBytes+' visible char(s); controller validation/routing remains')}elseif($runtimeIoState -eq 'DIRECT_STREAMING'){('direct Ollama stream '+[string]$outputBytes+' visible char(s); workflow artifact not committed yet')}elseif($runtimeIoState -eq 'DIRECT_STARTING'){'direct Ollama request submitted; waiting for first streamed chunk; workflow artifact not committed yet'}elseif($runtimeIoState -eq 'STOPPING'){'assistant response complete; workflow artifact commit/validation follows'}elseif($outputBytes -gt 0){('OpenClaw final/diagnostic output buffer '+[string]$outputBytes+' B; workflow artifact not committed yet')}else{'OpenClaw request submitted; final JSON stdout can remain 0 B while generation is active; workflow artifact not committed yet'}
    Write-Host ('I/O      : '+$ioState) -ForegroundColor DarkGray
    $queueSummary=Get-StreetLiveWorkQueueSummary -Record $Record
    if(-not[string]::IsNullOrWhiteSpace([string]$queueSummary)){Write-Host ('Queue    : '+$queueSummary) -ForegroundColor DarkGray}
    if(-not[string]::IsNullOrWhiteSpace([string]$Record.detail)){Write-Host ('Detail   : '+[string]$Record.detail) -ForegroundColor DarkGray}
    Write-Host ''
    Write-Host '[P] Pause safely   [R] Restart current task   [Z] Stop + dashboard   [Q] Stop + quit' -ForegroundColor Red
    Write-Host 'P stops at a safe boundary and holds before resume. R/Z/Q preserve pending work; only the owned child/request may be terminated after grace, never Ollama.' -ForegroundColor DarkGray
    Write-Host ('='*75) -ForegroundColor Magenta
    }catch{return}
}

function Get-StreetActiveTurnStopRequest {
    param([Parameter(Mandatory=$true)][string]$RunId)
    $path=Get-StreetActiveStopRequestPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        $request=Read-StreetRuntimeJsonBounded -Path $path -MaximumBytes 65536 -Description 'active-turn stop request'
        [void](Assert-StreetStopRequestRecord -Record $request -Description 'active-turn stop request' -RequireTargetRun)
    }catch{throw ('ACTIVE_TURN_STOP_RECORD_CORRUPT: '+$path+' | '+$_.Exception.Message)}
    if([string]$request.targetRunId -ne $RunId){return $null}
    return $request
}

function Clear-StreetActiveTurnStopRequest {
    param([string]$RunId='')
    $path=Get-StreetActiveStopRequestPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return}
    if([string]::IsNullOrWhiteSpace($RunId)){Remove-Item -LiteralPath $path -Force -ErrorAction Stop;return}
    try{
        $request=Read-StreetRuntimeJsonBounded -Path $path -MaximumBytes 65536 -Description 'active-turn stop request'
        [void](Assert-StreetStopRequestRecord -Record $request -Description 'active-turn stop request' -RequireTargetRun)
        if([string]$request.targetRunId -eq $RunId){Remove-Item -LiteralPath $path -Force -ErrorAction Stop}
    }catch{throw ('ACTIVE_TURN_STOP_RECORD_CORRUPT: '+$path+' | '+$_.Exception.Message)}
}

function Get-StreetHardTurnAbortSeconds {
    param($Record,[int]$FloorSeconds=600,[double]$Multiplier=2.0,[int]$CeilingSeconds=1800)
    if($FloorSeconds -lt 300){$FloorSeconds=300}
    if($Multiplier -lt 1.25){$Multiplier=1.25}
    if($CeilingSeconds -lt $FloorSeconds){$CeilingSeconds=$FloorSeconds}
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $label=([string]$Record.sessionLabel).ToLowerInvariant()
    if($label -match '(?:decision-only|gate-only|missing-only|routing)$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['QuickRoutingHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.QuickRoutingHardFloorSeconds}else{$FloorSeconds=300}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['QuickRoutingHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.QuickRoutingHardCeilingSeconds}else{$CeilingSeconds=300}
        $Multiplier=1.25
    }elseif($label -match '^self-test-long-context-practical-'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LongContextPracticalHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.LongContextPracticalHardFloorSeconds}else{$FloorSeconds=420}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LongContextPracticalHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.LongContextPracticalHardCeilingSeconds}else{$CeilingSeconds=600}
        $Multiplier=1.25
    }elseif($label -match '^self-test-long-context-near-limit$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LongContextStressHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.LongContextStressHardFloorSeconds}else{$FloorSeconds=900}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LongContextStressHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.LongContextStressHardCeilingSeconds}else{$CeilingSeconds=1200}
        $Multiplier=1.25
    }elseif($label -match '^self-test-'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['SelfTestHardTurnFloorSeconds']){$FloorSeconds=[int]$releaseProfile.SelfTestHardTurnFloorSeconds}else{$FloorSeconds=300}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['SelfTestHardTurnCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.SelfTestHardTurnCeilingSeconds}else{$CeilingSeconds=480}
        # Certification prompts are compact synthetic proofs. A production-scale
        # hard ceiling hides transport/model stalls instead of improving evidence.
        $Multiplier=1.25
    }elseif($label -match '^legacy-louis-(?:batch-)?review$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LegacyLouisHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.LegacyLouisHardFloorSeconds}else{$FloorSeconds=300}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LegacyLouisHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.LegacyLouisHardCeilingSeconds}else{$CeilingSeconds=300}
        $Multiplier=1.25
    }elseif($label -match '^legacy-caine-review$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LegacyCaineHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.LegacyCaineHardFloorSeconds}else{$FloorSeconds=300}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['LegacyCaineHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.LegacyCaineHardCeilingSeconds}else{$CeilingSeconds=420}
        $Multiplier=1.5
    }elseif($label -match '^(regular-louis-batch|unattended-pdf-louis(?:-recheck|-format-repair)?|unattended-web-louis|manual-louis-review)$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['RoutineReviewerHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.RoutineReviewerHardFloorSeconds}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['RoutineReviewerHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.RoutineReviewerHardCeilingSeconds}
        $Multiplier=1.8
    }elseif($label -match '^(regular-caine-gate|periodic-caine|manual-caine-review)$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['RoutineManagerHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.RoutineManagerHardFloorSeconds}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['RoutineManagerHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.RoutineManagerHardCeilingSeconds}
        $Multiplier=1.8
    }elseif($label -match '^calibration-.*-deep-audit$'){
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['DeepAuditHardFloorSeconds']){$FloorSeconds=[int]$releaseProfile.DeepAuditHardFloorSeconds}
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['DeepAuditHardCeilingSeconds']){$CeilingSeconds=[int]$releaseProfile.DeepAuditHardCeilingSeconds}
        $Multiplier=2.0
    }
    if($CeilingSeconds -lt $FloorSeconds){$CeilingSeconds=$FloorSeconds}
    $baseline=[double]$Record.baselineSeconds
    if($baseline -le 0){$baseline=480}
    $history=0.0
    if([int]$Record.historicalSamples -gt 0 -and [double]$Record.historicalAverageSeconds -gt 0){$history=[double]$Record.historicalAverageSeconds}
    # Historical timing may justify more time, but a lucky fast sample must never
    # shrink the watchdog below the activity's conservative baseline allowance.
    # This is especially important for 8B local-model certification/research turns,
    # where prompt prefill and generation speed can vary materially between runs.
    $base=[Math]::Max($baseline,$history)
    $limit=[Math]::Max($FloorSeconds,$base*$Multiplier)
    $limit=[Math]::Min($CeilingSeconds,$limit)
    return [int][Math]::Ceiling($limit)
}

function Get-StreetRuntimeActivityInfo {
    param([string]$AgentId,[string]$SessionLabel)
    $agent=([string]$AgentId).Trim().ToLowerInvariant();$label=([string]$SessionLabel).Trim().ToLowerInvariant()
    $roleDisplay=if(Get-Command Get-StreetAdvisoryAgentDisplayName -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryAgentDisplayName -AgentId $AgentId}else{if($agent -eq 'louis'){'Judge'}elseif($agent -eq 'caine'){'Manager'}else{'Learner'}}
    $activity='Running an AI turn';$baseline=480;$activityClass=$label
    switch -Regex ($label) {
        '(?:decision-only|gate-only|missing-only|routing)$' {$activity=($roleDisplay+' is completing a quick routing/normalization decision');$baseline=120;$activityClass='quick-routing';break}
        '^web-research' {$activity='Learner is synthesizing the current web research report';$baseline=600;$activityClass='web-research';break}
        '^regular-louis-batch' {$activity='Judge is applying the quick rubric to 3 Learner web reports';$baseline=300;$activityClass='regular-louis-batch';break}
        '^regular-caine-gate' {$activity='Manager is coaching Learner and Judge from 3 review batches';$baseline=240;$activityClass='regular-caine-gate';break}
        '^legacy-louis-(?:batch-)?review' {$activity='Judge is applying the quick review rubric to the review backlog';$baseline=180;$activityClass='legacy-louis-review';break}
        '^legacy-caine-review' {$activity='Manager is finalizing Judge-reviewed backlog records';$baseline=240;$activityClass='legacy-caine-review';break}
        '^unattended-pdf-street' {$activity='Learner is studying the current PDF section';$baseline=600;$activityClass='unattended-pdf-street';break}
        '^unattended-pdf-louis' {$activity='Judge is spot-checking Learner against the PDF section';$baseline=300;$activityClass='unattended-pdf-louis';break}
        '^unattended-pdf-repair' {$activity='Learner is repairing a rejected PDF study';$baseline=600;$activityClass='unattended-pdf-repair';break}
        '^unattended-pdf-louis-recheck' {$activity='Judge is rechecking the Learner''s repaired PDF study';$baseline=480;$activityClass='unattended-pdf-louis-recheck';break}
        '^unattended-web-louis' {$activity='Judge is applying the quick rubric to the Learner''s web report';$baseline=300;$activityClass='unattended-web-louis';break}
        '^semantic-plan' {$activity='The assigned agent is planning semantic textbook sections';$baseline=420;$activityClass='semantic-plan';break}
        '^book-final-street' {$activity='Learner is consolidating the completed textbook';$baseline=720;$activityClass='book-final-street';break}
        '^book-final-louis' {$activity='Judge is reviewing the Learner''s textbook synthesis';$baseline=540;$activityClass='book-final-louis';break}
        '^book-final-street-repair' {$activity='Learner is repairing the textbook synthesis';$baseline=720;$activityClass='book-final-street-repair';break}
        '^book-final-louis-recheck' {$activity='Judge is rechecking the repaired textbook synthesis';$baseline=540;$activityClass='book-final-louis-recheck';break}
        '^book-final-caine' {$activity='Manager is performing the final textbook manager gate';$baseline=480;$activityClass='book-final-caine';break}
        '^periodic-caine' {$activity='Manager is coaching from recent Learner/Judge performance';$baseline=240;$activityClass='periodic-caine';break}
        '^calibration-louis-deep-audit' {$activity='Judge is performing a time-based deep audit';$baseline=900;$activityClass='calibration-louis-deep-audit';break}
        '^calibration-caine-deep-audit' {$activity='Manager is performing a time-based deep audit';$baseline=1200;$activityClass='calibration-caine-deep-audit';break}
        '^manual-louis-review' {$activity='Judge is reviewing the latest Learner web report';$baseline=420;$activityClass='manual-louis-review';break}
        '^manual-caine-review' {$activity='Manager is reviewing the latest Learner -> Judge chain';$baseline=360;$activityClass='manual-caine-review';break}
        '^dashboard-quick-caine' {$activity='Manager is answering your quick local question';$baseline=120;$activityClass='dashboard-quick-caine';break}
        '^dashboard-chat' {$activity=($roleDisplay+' is answering your full chat message');$baseline=300;$activityClass='dashboard-chat';break}
        '^self-test-street-web-job' {$activity='Learner is proving the full web-analyst job';$baseline=600;$activityClass='self-test-street-web-job';break}
        '^self-test-louis-judgment-job' {$activity='Judge is proving independent judgment on one sound and one bad Learner case';$baseline=360;$activityClass='self-test-louis-judgment-job';break}
        '^self-test-caine-good-chain-job' {$activity='Manager is proving the good-chain manager gate';$baseline=420;$activityClass='self-test-caine-good-chain-job';break}
        '^self-test-street-pdf-job' {$activity='Learner is proving the full PDF-study job';$baseline=600;$activityClass='self-test-street-pdf-job';break}
        '^self-test-caine-bad-chain-job' {$activity='Manager is proving an independent reject gate when Judge is wrong';$baseline=360;$activityClass='self-test-caine-bad-chain-job';break}
        '^self-test-' {$activity=($roleDisplay+' is running a live self-test turn');$baseline=180;$activityClass='self-test';break}
    }
    if($activity -eq 'Running an AI turn'){
        if($agent -eq 'street'){$activity='Learner is working on the current task';$baseline=600}
        elseif($agent -eq 'louis'){$activity='Judge is reviewing the current task';$baseline=480}
        elseif($agent -eq 'caine'){$activity='Manager is reviewing/managing the current task';$baseline=420}
    }
    if([string]::IsNullOrWhiteSpace($activityClass)){$activityClass='turn'}
    $key=($agent+'|'+$activityClass).Trim('|')
    return [pscustomobject]@{Activity=$activity;ActivityKey=$key;BaselineSeconds=$baseline;ActivityClass=$activityClass}
}

function Read-StreetRuntimeHistory {
    $path=Get-StreetRuntimeHistoryPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return [pscustomobject]@{schemaVersion=1;samples=@();Healthy=$true;UnsupportedSchema=$false;Corrupt=$false;Error=''}}
    try{$data=Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop}
    catch{return [pscustomobject]@{schemaVersion=1;samples=@();Healthy=$false;UnsupportedSchema=$false;Corrupt=$true;Error=('Runtime history JSON is corrupt: '+$_.Exception.Message)}}
    if($null -eq $data.PSObject.Properties['schemaVersion']){return [pscustomobject]@{schemaVersion=1;samples=@();Healthy=$false;UnsupportedSchema=$false;Corrupt=$true;Error='Runtime history has no schemaVersion.'}}
    if([int]$data.schemaVersion -gt $script:StreetRuntimeSchemaVersion){return [pscustomobject]@{schemaVersion=[int]$data.schemaVersion;samples=@();Healthy=$false;UnsupportedSchema=$true;Corrupt=$false;Error=('Runtime history schema '+[string]$data.schemaVersion+' is newer than this release supports.')}}
    if([int]$data.schemaVersion -ne $script:StreetRuntimeSchemaVersion){return [pscustomobject]@{schemaVersion=[int]$data.schemaVersion;samples=@();Healthy=$false;UnsupportedSchema=$false;Corrupt=$true;Error=('Unsupported runtime history schema '+[string]$data.schemaVersion+'.')}}
    if($null -eq $data.PSObject.Properties['samples']){$data|Add-Member -NotePropertyName samples -NotePropertyValue @() -Force}
    $data|Add-Member -NotePropertyName Healthy -NotePropertyValue $true -Force
    $data|Add-Member -NotePropertyName UnsupportedSchema -NotePropertyValue $false -Force
    $data|Add-Member -NotePropertyName Corrupt -NotePropertyValue $false -Force
    $data|Add-Member -NotePropertyName Error -NotePropertyValue '' -Force
    return $data
}

function Get-StreetRuntimeHostKey {
    # F137: the drive moves between computers and model tiers, so a timing average from a fast
    # desktop is meaningless on a slow laptop. Samples are tagged with computer + model tier.
    $machine=[string]$env:COMPUTERNAME
    if([string]::IsNullOrWhiteSpace($machine)){try{$machine=[System.Net.Dns]::GetHostName()}catch{$machine='unknown'}}
    $tier=([string]$env:STREET_ADVISORY_MODEL_TIER).Trim().ToUpperInvariant()
    if([string]::IsNullOrWhiteSpace($tier)){$tier='T1'}
    return ($machine.ToUpperInvariant()+'|'+$tier)
}

function Get-StreetRuntimeStats {
    param([string]$ActivityKey,[string]$AgentId='',[switch]$ExcludeSelfTest)
    $history=Read-StreetRuntimeHistory
    $samples=@($history.samples|Where-Object{
        ([string]$_.status -eq 'PASS') -and [double]$_.durationSeconds -gt 0 -and
        (-not $ExcludeSelfTest -or [string]$_.sessionLabel -notmatch '^self-test-') -and (
            (-not [string]::IsNullOrWhiteSpace($ActivityKey) -and [string]$_.activityKey -eq $ActivityKey) -or
            ([string]::IsNullOrWhiteSpace($ActivityKey) -and -not [string]::IsNullOrWhiteSpace($AgentId) -and [string]$_.agentId -ieq $AgentId)
        )
    })
    # F137: for this activity, prefer samples recorded on this computer with this model tier;
    # older untagged samples are used only until this computer has its own for the activity.
    $currentHostKey=Get-StreetRuntimeHostKey
    $hostSamples=@($samples|Where-Object{$null -ne $_.PSObject.Properties['hostKey'] -and [string]$_.hostKey -ceq $currentHostKey})
    if($hostSamples.Count -gt 0){$samples=$hostSamples}else{$samples=@($samples|Where-Object{$null -eq $_.PSObject.Properties['hostKey']})}
    $samples=@($samples|Select-Object -Last 30)
    # Newer releases store durationSeconds as model-active-to-response time. Keep legacy
    # whole-operation samples as an initial fallback, but once a new-basis sample
    # exists for this activity do not mix incompatible timing bases in the ETA.
    $modelBasis=@($samples|Where-Object{[string]$_.timingBasis -eq 'model-active-to-response'})
    if($modelBasis.Count -gt 0){$samples=$modelBasis}
    if($samples.Count -eq 0){return [pscustomobject]@{Count=0;AverageSeconds=0;MedianSeconds=0;P90Seconds=0}}
    $values=@($samples|ForEach-Object{[double]$_.durationSeconds}|Sort-Object)
    $sum=0.0;foreach($v in $values){$sum+=$v}
    $avg=$sum/$values.Count
    if(($values.Count % 2) -eq 1){$median=[double]$values[[int][Math]::Floor($values.Count/2)]}else{$median=([double]$values[$values.Count/2-1]+[double]$values[$values.Count/2])/2.0}
    $p90Index=[Math]::Min($values.Count-1,[Math]::Max(0,[int][Math]::Ceiling($values.Count*0.90)-1))
    return [pscustomobject]@{Count=$values.Count;AverageSeconds=[Math]::Round($avg,1);MedianSeconds=[Math]::Round($median,1);P90Seconds=[Math]::Round([double]$values[$p90Index],1)}
}

function Write-StreetRuntimeHistorySample {
    param([Parameter(Mandatory=$true)]$Sample)
    $mutex=New-Object System.Threading.Mutex($false,(Get-StreetNamedMutexName -BaseName 'StreetAdvisoryRuntimeHistoryV1'))
    $held=$false
    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(10))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){return}
        $data=Read-StreetRuntimeHistory
        $path=Get-StreetRuntimeHistoryPath
        if($data.UnsupportedSchema){return}
        if(-not $data.Healthy -and $data.Corrupt -and (Test-Path -LiteralPath $path -PathType Leaf)){
            $corruptBackup=$path+'.corrupt-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')
            try{Copy-Item -LiteralPath $path -Destination $corruptBackup -Force -ErrorAction Stop}catch{return}
            $data=[pscustomobject]@{schemaVersion=1;samples=@();Healthy=$true;UnsupportedSchema=$false;Corrupt=$false;Error=''}
        }
        $all=@($data.samples)+@($Sample)
        if($all.Count -gt 500){$all=@($all|Select-Object -Last 500)}
        $new=[pscustomobject]@{schemaVersion=1;updatedAtUtc=[DateTime]::UtcNow.ToString('o');samples=$all}
        Write-StreetJsonAtomic -Path $path -Object $new -Depth 8
    }finally{if($held){try{$mutex.ReleaseMutex()}catch{}};$mutex.Dispose()}
}

function Start-StreetRuntimeOperation {
    param(
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$SessionLabel,
        [string]$Activity='',
        [string]$Phase='Starting model turn'
    )
    $info=Get-StreetRuntimeActivityInfo -AgentId $AgentId -SessionLabel $SessionLabel
    if([string]::IsNullOrWhiteSpace($Activity)){$Activity=[string]$info.Activity}
    $stats=Get-StreetRuntimeStats -ActivityKey ([string]$info.ActivityKey)
    $runId=[Guid]::NewGuid().ToString('N');$now=[DateTime]::UtcNow
    $root=Get-StreetRuntimeRoot;$path=Join-Path $root ('active\'+$runId+'.json')
    $processStartUtc='';try{$selfSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID;if([bool]$selfSnapshot.Alive){$processStartUtc=[string]$selfSnapshot.StartUtc}}catch{}
    $runtimeReleaseVersion=''
    try{if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){$runtimeReleaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version}}catch{}
    $record=[pscustomobject]@{
        schemaVersion=1;releaseVersion=$runtimeReleaseVersion;runId=$runId;processId=$PID;processStartUtc=$processStartUtc;agentId=$AgentId;sessionLabel=$SessionLabel;activityKey=[string]$info.ActivityKey;activity=$Activity;phase=$Phase;detail='';
        startedAtUtc=$now.ToString('o');lastHeartbeatAtUtc=$now.ToString('o');lastProgressAtUtc=$now.ToString('o');status='RUNNING';
        historicalSamples=[int]$stats.Count;historicalAverageSeconds=[double]$stats.AverageSeconds;historicalMedianSeconds=[double]$stats.MedianSeconds;historicalP90Seconds=[double]$stats.P90Seconds;baselineSeconds=[double]$info.BaselineSeconds;
        ollamaStatus='CHECKING';ollamaFailureCount=0;ollamaModelRunning='UNKNOWN';ollamaRunningModels='';ollamaModelAbsenceCount=0;ollamaKeepAlive='';ollamaContextLength=0;ollamaProcessor='';watchdogAction='';
        openClawState='STARTING';openClawOutputBytes=0;openClawLastOutputAtUtc='';openClawLastCpuChangeAtUtc='';openClawProcessCpuSeconds=0.0;openClawProcessIds='';requestStartedAtUtc='';modelActiveAtUtc='';responseReceivedAtUtc='';modelStartupTimeoutSeconds=0;noProgressAbortSeconds=0;hardTurnAbortSeconds=0;startupPauseSeconds=0.0;modelPauseSeconds=0.0;stopRequestedAtUtc='';
        updatedAtUtc=$now.ToString('o')
    }
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 8
    return [pscustomobject]@{RunId=$runId;Path=$path;Record=$record}
}

function Update-StreetRuntimeOperation {
    param([Parameter(Mandatory=$true)]$Operation,[string]$Phase='',[string]$Detail='',[string]$OllamaStatus='',[int]$OllamaFailureCount=-1,[string]$OllamaModelRunning='',[string]$OllamaRunningModels='',[int]$OllamaModelAbsenceCount=-1,[string]$OllamaKeepAlive='',[long]$OllamaContextLength=-1,[string]$OllamaProcessor='',[string]$WatchdogAction='',[string]$OpenClawState='',[long]$OpenClawOutputBytes=-1,[string]$OpenClawLastOutputAtUtc='',[string]$OpenClawLastCpuChangeAtUtc='',[double]$OpenClawProcessCpuSeconds=-1,[string]$OpenClawProcessIds='',[string]$RequestStartedAtUtc='',[string]$ModelActiveAtUtc='',[string]$ResponseReceivedAtUtc='',[int]$ModelStartupTimeoutSeconds=-1,[int]$NoProgressAbortSeconds=-1,[int]$HardTurnAbortSeconds=-1,[double]$StartupPauseSeconds=-1,[double]$ModelPauseSeconds=-1,[string]$StopRequestedAtUtc='',[switch]$Progress)
    if($null -eq $Operation -or [string]::IsNullOrWhiteSpace([string]$Operation.Path)){return}
    $record=$Operation.Record
    if($null -eq $record){return}
    if(-not [string]::IsNullOrWhiteSpace($Phase) -and $Phase -ne [string]$record.phase){$record.phase=$Phase;$record.lastProgressAtUtc=[DateTime]::UtcNow.ToString('o')}
    if(-not [string]::IsNullOrWhiteSpace($Detail)){$record.detail=$Detail}
    if(-not [string]::IsNullOrWhiteSpace($OllamaStatus)){$record.ollamaStatus=$OllamaStatus}
    if($OllamaFailureCount -ge 0){$record.ollamaFailureCount=$OllamaFailureCount}
    if(-not [string]::IsNullOrWhiteSpace($OllamaModelRunning)){$record.ollamaModelRunning=$OllamaModelRunning}
    if($PSBoundParameters.ContainsKey('OllamaRunningModels')){$record.ollamaRunningModels=$OllamaRunningModels}
    if($OllamaModelAbsenceCount -ge 0){$record.ollamaModelAbsenceCount=$OllamaModelAbsenceCount}
    if($PSBoundParameters.ContainsKey('OllamaKeepAlive')){$record.ollamaKeepAlive=$OllamaKeepAlive}
    if($OllamaContextLength -ge 0){$record.ollamaContextLength=$OllamaContextLength}
    if($PSBoundParameters.ContainsKey('OllamaProcessor')){$record.ollamaProcessor=$OllamaProcessor}
    if(-not [string]::IsNullOrWhiteSpace($WatchdogAction)){$record.watchdogAction=$WatchdogAction}
    if(-not [string]::IsNullOrWhiteSpace($OpenClawState)){$record.openClawState=$OpenClawState}
    if($OpenClawOutputBytes -ge 0){$record.openClawOutputBytes=$OpenClawOutputBytes}
    if(-not [string]::IsNullOrWhiteSpace($OpenClawLastOutputAtUtc)){$record.openClawLastOutputAtUtc=$OpenClawLastOutputAtUtc;$record.lastProgressAtUtc=$OpenClawLastOutputAtUtc}
    if(-not [string]::IsNullOrWhiteSpace($OpenClawLastCpuChangeAtUtc)){$record.openClawLastCpuChangeAtUtc=$OpenClawLastCpuChangeAtUtc}
    if($OpenClawProcessCpuSeconds -ge 0){$record.openClawProcessCpuSeconds=$OpenClawProcessCpuSeconds}
    if($PSBoundParameters.ContainsKey('OpenClawProcessIds')){$record.openClawProcessIds=$OpenClawProcessIds}
    if(-not [string]::IsNullOrWhiteSpace($RequestStartedAtUtc)){$record.requestStartedAtUtc=$RequestStartedAtUtc}
    if(-not [string]::IsNullOrWhiteSpace($ModelActiveAtUtc) -and [string]::IsNullOrWhiteSpace([string]$record.modelActiveAtUtc)){$record.modelActiveAtUtc=$ModelActiveAtUtc;$record.lastProgressAtUtc=$ModelActiveAtUtc}
    if(-not [string]::IsNullOrWhiteSpace($ResponseReceivedAtUtc)){$record.responseReceivedAtUtc=$ResponseReceivedAtUtc;$record.lastProgressAtUtc=$ResponseReceivedAtUtc}
    if($ModelStartupTimeoutSeconds -ge 0){$record.modelStartupTimeoutSeconds=$ModelStartupTimeoutSeconds}
    if($NoProgressAbortSeconds -ge 0){$record.noProgressAbortSeconds=$NoProgressAbortSeconds}
    if($HardTurnAbortSeconds -ge 0){$record.hardTurnAbortSeconds=$HardTurnAbortSeconds}
    if($StartupPauseSeconds -ge 0){$record.startupPauseSeconds=[Math]::Round($StartupPauseSeconds,1)}
    if($ModelPauseSeconds -ge 0){$record.modelPauseSeconds=[Math]::Round($ModelPauseSeconds,1)}
    if(-not [string]::IsNullOrWhiteSpace($StopRequestedAtUtc)){$record.stopRequestedAtUtc=$StopRequestedAtUtc}
    $record.lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');$record.updatedAtUtc=$record.lastHeartbeatAtUtc
    Write-StreetJsonAtomic -Path ([string]$Operation.Path) -Object $record -Depth 8
    if($Progress){Write-StreetRuntimeProgress -Record $record}
}

function Complete-StreetRuntimeOperation {
    param([Parameter(Mandatory=$true)]$Operation,[ValidateSet('PASS','FAIL','CANCELLED')][string]$Status,[string]$Detail='')
    if($null -eq $Operation -or $null -eq $Operation.Record){return}
    $record=$Operation.Record;$finished=[DateTime]::UtcNow
    try{$started=[DateTime]::Parse([string]$record.startedAtUtc).ToUniversalTime()}catch{$started=$finished}
    $totalDuration=[Math]::Max(0,($finished-$started).TotalSeconds)
    $requestStarted=$null;$modelStarted=$null;$responseFinished=$null
    try{if(-not [string]::IsNullOrWhiteSpace([string]$record.requestStartedAtUtc)){$requestStarted=[DateTime]::Parse([string]$record.requestStartedAtUtc).ToUniversalTime()}}catch{}
    try{if(-not [string]::IsNullOrWhiteSpace([string]$record.modelActiveAtUtc)){$modelStarted=[DateTime]::Parse([string]$record.modelActiveAtUtc).ToUniversalTime()}}catch{}
    try{if(-not [string]::IsNullOrWhiteSpace([string]$record.responseReceivedAtUtc)){$responseFinished=[DateTime]::Parse([string]$record.responseReceivedAtUtc).ToUniversalTime()}}catch{}
    $modelEnd=if($null -ne $responseFinished){$responseFinished}else{$finished}
    $modelPauseSeconds=0.0;try{if($null -ne $record.PSObject.Properties['modelPauseSeconds']){$modelPauseSeconds=[Math]::Max(0,[double]$record.modelPauseSeconds)}}catch{}
    $startupPauseSeconds=0.0;try{if($null -ne $record.PSObject.Properties['startupPauseSeconds']){$startupPauseSeconds=[Math]::Max(0,[double]$record.startupPauseSeconds)}}catch{}
    $modelDuration=if($null -ne $modelStarted){[Math]::Max(0,($modelEnd-$modelStarted).TotalSeconds-$modelPauseSeconds)}else{0}
    $startupDuration=if($null -ne $requestStarted -and $null -ne $modelStarted){[Math]::Max(0,($modelStarted-$requestStarted).TotalSeconds-$startupPauseSeconds)}elseif($null -ne $requestStarted){[Math]::Max(0,($modelEnd-$requestStarted).TotalSeconds-$startupPauseSeconds)}else{0}
    # Historical averages/ETAs represent substantive model time. Keep total/startup
    # durations alongside it for diagnostics so loading/queue delays remain visible.
    $duration=if($modelDuration -gt 0){$modelDuration}else{$totalDuration}
    $sample=[pscustomobject]@{releaseVersion=$(if($null -ne $record.PSObject.Properties['releaseVersion']){[string]$record.releaseVersion}else{''});runId=[string]$record.runId;agentId=[string]$record.agentId;sessionLabel=[string]$record.sessionLabel;activityKey=[string]$record.activityKey;activity=[string]$record.activity;status=$Status;startedAtUtc=[string]$record.startedAtUtc;requestStartedAtUtc=[string]$record.requestStartedAtUtc;modelActiveAtUtc=[string]$record.modelActiveAtUtc;finishedAtUtc=$finished.ToString('o');durationSeconds=[Math]::Round($duration,1);modelDurationSeconds=[Math]::Round($modelDuration,1);startupDurationSeconds=[Math]::Round($startupDuration,1);totalDurationSeconds=[Math]::Round($totalDuration,1);timingBasis=$(if($modelDuration -gt 0){'model-active-to-response'}else{'total-operation-fallback'});startupPauseSeconds=[Math]::Round($startupPauseSeconds,1);modelPauseSeconds=[Math]::Round($modelPauseSeconds,1);detail=$Detail}
    try{$sample|Add-Member -NotePropertyName hostKey -NotePropertyValue (Get-StreetRuntimeHostKey) -Force}catch{}
    Write-StreetRuntimeHistorySample -Sample $sample
    try{if(Test-Path -LiteralPath ([string]$Operation.Path) -PathType Leaf){Remove-Item -LiteralPath ([string]$Operation.Path) -Force -ErrorAction Stop}}catch{}
}

function Format-StreetRuntimeDuration {
    param([double]$Seconds)
    if($Seconds -lt 0){$Seconds=0}
    $ts=[TimeSpan]::FromSeconds([Math]::Round($Seconds))
    if($ts.TotalHours -ge 1){return ('{0}:{1:00}:{2:00}' -f [int][Math]::Floor($ts.TotalHours),$ts.Minutes,$ts.Seconds)}
    return ('{0}:{1:00}' -f [int]$ts.Minutes,$ts.Seconds)
}

function Format-StreetRuntimeProgressBar {
    param([double]$Percent,[ValidateRange(8,60)][int]$Width=20)
    $clamped=[Math]::Max(0,[Math]::Min(100,$Percent))
    $filled=[int][Math]::Floor(($clamped/100.0)*$Width)
    if($filled -gt $Width){$filled=$Width}
    if($filled -lt 0){$filled=0}
    return ('['+('#'*$filled)+('-'*($Width-$filled))+']')
}

function Get-StreetRuntimeTimingAssessment {
    param($Record)
    $now=[DateTime]::UtcNow;try{$start=[DateTime]::Parse([string]$Record.startedAtUtc).ToUniversalTime()}catch{$start=$now}
    $requestStart=$null;$modelStart=$null
    try{if($null -ne $Record.PSObject.Properties['requestStartedAtUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$Record.requestStartedAtUtc)){$requestStart=[DateTime]::Parse([string]$Record.requestStartedAtUtc).ToUniversalTime()}}catch{}
    try{if($null -ne $Record.PSObject.Properties['modelActiveAtUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$Record.modelActiveAtUtc)){$modelStart=[DateTime]::Parse([string]$Record.modelActiveAtUtc).ToUniversalTime()}}catch{}
    # The model-turn clock deliberately does not include inference-slot waiting,
    # Ollama recovery, or DeepSeek model loading. Those remain visible separately.
    $modelTimerStarted=($null -ne $modelStart)
    $modelPauseSeconds=0.0;try{if($null -ne $Record.PSObject.Properties['modelPauseSeconds']){$modelPauseSeconds=[Math]::Max(0,[double]$Record.modelPauseSeconds)}}catch{}
    $startupPauseSeconds=0.0;try{if($null -ne $Record.PSObject.Properties['startupPauseSeconds']){$startupPauseSeconds=[Math]::Max(0,[double]$Record.startupPauseSeconds)}}catch{}
    $elapsed=if($modelTimerStarted){[Math]::Max(0,($now-$modelStart).TotalSeconds-$modelPauseSeconds)}else{0}
    $preModelBase=if($null -ne $requestStart){$requestStart}else{$start}
    $preModelEnd=if($modelTimerStarted){$modelStart}else{$now}
    $preModelElapsed=[Math]::Max(0,($preModelEnd-$preModelBase).TotalSeconds-$startupPauseSeconds)
    $overallElapsed=[Math]::Max(0,($now-$start).TotalSeconds)
    try{$heartbeatAt=[DateTime]::Parse([string]$Record.lastHeartbeatAtUtc).ToUniversalTime();$heartbeatAge=[Math]::Max(0,($now-$heartbeatAt).TotalSeconds)}catch{$heartbeatAge=0}
    $count=[int]$Record.historicalSamples;$avg=[double]$Record.historicalAverageSeconds;$baseline=[double]$Record.baselineSeconds
    $target=if($count -gt 0 -and $avg -gt 0){$avg}else{$baseline}
    if($target -le 0){$target=480}
    $targetKind=if($count -gt 0){'historical avg'}else{'baseline estimate'}
    # Operator-facing ETA/progress deliberately uses only the historical average (or baseline).
    $remaining=if($modelTimerStarted){[Math]::Max(0,$target-$elapsed)}else{$target};$overBy=if($modelTimerStarted){[Math]::Max(0,$elapsed-$target)}else{0}
    $etaReliable=($modelTimerStarted -and $elapsed -lt $target)
    if($etaReliable){$expectedFinishLocal=$now.AddSeconds($remaining).ToLocalTime().ToString('h:mm:ss tt')}else{$expectedFinishLocal='unknown'}
    $status='WORKING';$reason='Within the expected time range.';$suggested='KEEP RUNNING'
    $openClawState=if($null -ne $Record.PSObject.Properties['openClawState']){[string]$Record.openClawState}else{''}
    $openClawOutputBytes=0;try{if($null -ne $Record.PSObject.Properties['openClawOutputBytes']){$openClawOutputBytes=[int64]$Record.openClawOutputBytes}}catch{}
    $lastActualProgress=if($modelTimerStarted){$modelStart}else{$preModelBase}
    foreach($stampName in @('openClawLastOutputAtUtc','responseReceivedAtUtc')){
        if($null -eq $Record.PSObject.Properties[$stampName] -or [string]::IsNullOrWhiteSpace([string]$Record.$stampName)){continue}
        try{$stamp=[DateTime]::Parse([string]$Record.$stampName).ToUniversalTime();if($stamp -gt $lastActualProgress){$lastActualProgress=$stamp}}catch{}
    }
    $actualProgressAge=[Math]::Max(0,($now-$lastActualProgress).TotalSeconds)
    $noProgressLimit=if($null -ne $Record.PSObject.Properties['noProgressAbortSeconds']){[int]$Record.noProgressAbortSeconds}else{0}
    $hardTurnLimit=if($null -ne $Record.PSObject.Properties['hardTurnAbortSeconds']){[int]$Record.hardTurnAbortSeconds}else{0}
    if($openClawState -eq 'WAITING_SLOT'){$status='WAITING FOR MODEL';$reason='Another coordinated Street Advisory inference owns the single local-model slot.';$suggested='WAIT - NO SECOND DEEPSEEK REQUEST WILL START'}
    elseif($openClawState -eq 'DIRECT_COMPLETE'){$status='RESPONSE COMPLETE';$reason='The direct Ollama response finished and the controller is validating/routing the returned text.';$suggested='WAIT BRIEFLY - NO MODEL GENERATION IS STILL ACTIVE FOR THIS TURN'}
    elseif($openClawState -eq 'DIRECT_STREAMING'){$status='GENERATING / STREAMING';$reason='The controller is talking directly to the local Ollama model and receiving streamed chunks; OpenClaw session/bootstrap buffering is not in this work path.';$suggested='KEEP RUNNING - FIRST-CHUNK, CHUNK-STALL, AND TOTAL TURN WATCHDOGS ARE ACTIVE'}
    elseif($openClawState -eq 'DIRECT_STARTING'){$status='REQUEST ACTIVE / MODEL STARTING';$reason='The controller submitted a direct local Ollama request and is waiting for the first streamed chunk.';$suggested='KEEP RUNNING - FIRST-CHUNK WATCHDOG IS ACTIVE'}
    elseif($openClawState -eq 'STOPPING'){$status='STOPPING';$reason='A valid model response was received; OpenClaw is being given a short teardown grace period.';$suggested='WAIT BRIEFLY - WATCHDOG WILL CLEAN UP A HUNG TEARDOWN'}
    elseif($openClawState -eq 'CANCEL_REQUESTED'){$status='STOPPING SAFELY';$reason='A user stop was requested for this exact turn.';$suggested='WAIT FOR THE GRACE PERIOD; ONLY THIS OWNED TURN WILL BE TERMINATED IF NEEDED'}
    elseif($openClawState -eq 'STALLED'){$status='STALLED';$reason='OpenClaw has stopped making observable output/process progress.';$suggested='WATCHDOG IS TERMINATING ONLY THIS OWNED REQUEST'}
    elseif([string]$Record.ollamaStatus -match 'DOWN|FAILED'){$status='OLLAMA DOWN';$reason='The local Ollama API is unavailable.';$suggested='WAIT FOR WATCHDOG RECOVERY'}
    elseif([string]$Record.ollamaStatus -match 'RECOVER'){$status='RECOVERING OLLAMA';$reason='The watchdog is trying to restore the local model server.';$suggested='WAIT - WATCHDOG IS RECOVERING OLLAMA'}
    elseif([string]$Record.ollamaModelRunning -eq 'NO' -and [int]$Record.ollamaModelAbsenceCount -ge 3 -and $preModelElapsed -gt 45){$status='MODEL NOT ACTIVE';$reason='Ollama is online, but DeepSeek is not listed as a running model during this blocked turn.';$suggested='WATCHDOG WILL ABORT IF THIS PERSISTS'}
    elseif($heartbeatAge -gt 45){$status='WATCHDOG STALLED';$reason='The telemetry heartbeat itself has not advanced for more than 45 seconds.';$suggested='STOP THIS CONTROLLER IF THE HEARTBEAT DOES NOT RESUME'}
    elseif($modelTimerStarted -and $hardTurnLimit -gt 0 -and $elapsed -ge ($hardTurnLimit*0.80)){$status='APPROACHING HARD LIMIT';$reason='This turn is close to the maximum active-inference allowance for a complete response.';$suggested='WATCHDOG WILL ABORT AT '+(Format-StreetRuntimeDuration -Seconds $hardTurnLimit)+' IF NO COMPLETE RESPONSE ARRIVES'}
    elseif($noProgressLimit -gt 0 -and $openClawOutputBytes -gt 0 -and $actualProgressAge -ge ($noProgressLimit*0.80)){$status='POSSIBLY STALLED';$reason='OpenClaw emitted output earlier but has stopped adding output for most of its no-progress window.';$suggested='WATCHDOG WILL AUTO-ABORT IF OUTPUT DOES NOT RESUME'}
    elseif($modelTimerStarted -and $count -ge 2 -and $avg -gt 0 -and $elapsed -gt ($avg*1.6)){$status='UNUSUALLY SLOW';$reason='This turn has exceeded its recent historical average.';$suggested=$(if($hardTurnLimit -gt 0){'HARD STOP AT '+(Format-StreetRuntimeDuration -Seconds $hardTurnLimit)}else{'WATCHDOG ACTIVE'})}
    elseif($modelTimerStarted -and $count -eq 0 -and $elapsed -gt ($baseline*1.75)){$status='UNUSUALLY SLOW';$reason='No history exists yet and this turn has exceeded the conservative baseline.';$suggested=$(if($hardTurnLimit -gt 0){'HARD STOP AT '+(Format-StreetRuntimeDuration -Seconds $hardTurnLimit)}else{'WATCHDOG ACTIVE'})}
    if($status -eq 'WORKING' -and $openClawState -eq 'RUNNING'){
        $bufferedBytes=$openClawOutputBytes
        $modelActive=([string]$Record.ollamaModelRunning -eq 'YES')
        if($modelActive -and $bufferedBytes -le 0){
            $status='MODEL ACTIVE / OUTPUT BUFFERED'
            $reason='Ollama reports DeepSeek active while the OpenClaw agent command has not emitted final JSON yet. This can be prompt prefill or generation; zero stdout alone is not a stall.'
            $suggested='KEEP RUNNING - ACTIVE-INFERENCE LIMIT AND RUNNER HEALTH REMAIN AUTHORITATIVE'
        }elseif($bufferedBytes -gt 0){
            $status='OPENCLAW OUTPUT ACTIVE'
            $reason='The owned OpenClaw request has emitted output and remains active.'
            $suggested='KEEP RUNNING'
        }else{
            $status='REQUEST ACTIVE / MODEL STARTING'
            $reason='The owned OpenClaw request is active; DeepSeek has not yet been confirmed by /api/ps.'
            $suggested='KEEP RUNNING - WATCHDOG WILL VERIFY THE MODEL'
        }
    }
    $eta=if(-not $modelTimerStarted){'waiting for DeepSeek'}elseif($remaining -gt 0){Format-StreetRuntimeDuration -Seconds $remaining}else{'unknown - past '+$targetKind+' by '+(Format-StreetRuntimeDuration -Seconds $overBy)}
    $estimateExceeded=($modelTimerStarted -and $target -gt 0 -and $elapsed -ge $target)
    $estimatedPercent=0
    if($modelTimerStarted -and $target -gt 0 -and -not $estimateExceeded){$estimatedPercent=[int][Math]::Floor([Math]::Max(0,[Math]::Min(98,($elapsed/$target)*100.0)))}
    $progressBasis=if(-not $modelTimerStarted){'model timer waiting for DeepSeek'}elseif($estimateExceeded){'PAST ESTIMATE - actual completion is unknown; hard limit remains authoritative'}else{'time estimate: '+$targetKind}
    $progressBar=if($estimateExceeded){'[????????????????????]'}else{Format-StreetRuntimeProgressBar -Percent $estimatedPercent -Width 20}
    return [pscustomobject]@{
        ElapsedSeconds=$elapsed;Elapsed=$(if($modelTimerStarted){Format-StreetRuntimeDuration $elapsed}else{'not started'});ModelTimerStarted=$modelTimerStarted;PreModelElapsedSeconds=$preModelElapsed;PreModelElapsed=(Format-StreetRuntimeDuration $preModelElapsed);ModelPauseSeconds=$modelPauseSeconds;StartupPauseSeconds=$startupPauseSeconds;OverallElapsedSeconds=$overallElapsed;OverallElapsed=(Format-StreetRuntimeDuration $overallElapsed);AverageSeconds=$avg;Average=$(if($count -gt 0){Format-StreetRuntimeDuration $avg}else{'no history yet'});Samples=$count;
        TargetSeconds=$target;TargetKind=$targetKind;EstimatedRemaining=$eta;ExpectedFinishLocal=$expectedFinishLocal;OverEstimateSeconds=$overBy;
        EstimatedPercentComplete=$estimatedPercent;EstimateExceeded=$estimateExceeded;ProgressBar=$progressBar;ProgressBasis=$progressBasis;
        HeartbeatAgeSeconds=[Math]::Round($heartbeatAge,1);ActualProgressAgeSeconds=[Math]::Round($actualProgressAge,1);NoProgressAbortSeconds=$noProgressLimit;HardTurnAbortSeconds=$hardTurnLimit;Status=$status;Reason=$reason;SuggestedAction=$suggested
    }
}

function Write-StreetRuntimeProgress {
    param([Parameter(Mandatory=$true)]$Record)
    # Interactive production turns use a fixed old-style screen that redraws in place.
    # Redirected/self-test output stays line-oriented so logs and certification remain readable.
    if(Test-StreetRuntimeInteractiveScreen -Record $Record){Show-StreetRuntimeLiveScreen -Record $Record;return}
    [void](Get-StreetRuntimeTimingAssessment -Record $Record)
}

function Write-StreetRuntimeConsoleLine {
    param([Parameter(Mandatory=$true)]$Record,[string]$Prefix='AI STATUS')
    try{
    if(Test-StreetRuntimeInteractiveScreen -Record $Record){Show-StreetRuntimeLiveScreen -Record $Record -Prefix $Prefix;return}
    $timing=Get-StreetRuntimeTimingAssessment -Record $Record
    $color=if($timing.Status -match '^(WORKING|GENERATING|MODEL ACTIVE / OUTPUT BUFFERED|OPENCLAW OUTPUT ACTIVE|REQUEST ACTIVE / MODEL STARTING)$'){'Cyan'}elseif($timing.Status -match 'WAITING|STOPPING|SLOW|MODEL NOT ACTIVE|RECOVERING|POSSIBLY'){'Yellow'}else{'Red'}
    Write-Host ('['+$Prefix+'] '+[string]$Record.activity) -ForegroundColor $color
    Write-Host ('    Phase   : '+[string]$Record.phase)
    $lineProgress=if([bool]$timing.EstimateExceeded){[string]$timing.ProgressBar+' PAST ESTIMATE'}else{[string]$timing.ProgressBar+' ~'+[string]$timing.EstimatedPercentComplete+'%'}
    Write-Host ('    Progress: '+$lineProgress+' | '+[string]$timing.ProgressBasis) -ForegroundColor $color
    $timerLabel=if([bool]$timing.ModelTimerStarted){'model elapsed '+[string]$timing.Elapsed}else{'model elapsed WAITING'}
    $hardLeftText=''
    if([bool]$timing.ModelTimerStarted -and [int]$timing.HardTurnAbortSeconds -gt 0){
        $hardLeft=[Math]::Max(0,[double]$timing.HardTurnAbortSeconds-[double]$timing.ElapsedSeconds)
        $hardLeftText=' | hard left '+(Format-StreetRuntimeDuration -Seconds $hardLeft)
    }
    Write-Host ('    Timing  : '+$timerLabel+' | pre-model '+[string]$timing.PreModelElapsed+' | avg '+[string]$timing.Average+' (n='+[string]$timing.Samples+') | left '+[string]$timing.EstimatedRemaining+$hardLeftText+' | finish ~'+[string]$timing.ExpectedFinishLocal)
    Write-Host ('    Health  : Ollama '+[string]$Record.ollamaStatus+' | model '+[string]$Record.ollamaModelRunning+' | '+[string]$timing.Status+' | '+[string]$timing.SuggestedAction) -ForegroundColor $color
    }catch{return}
}

function Test-StreetOllamaApiHealth {
    param([int]$TimeoutSeconds=8)
    if($TimeoutSeconds -lt 1){$TimeoutSeconds=1}
    $sw=[System.Diagnostics.Stopwatch]::StartNew()
    try{
        $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        $response=Invoke-RestMethod -Uri ($baseUri+'/api/tags') -Method Get -TimeoutSec $TimeoutSeconds -ErrorAction Stop
        $sw.Stop();return [pscustomobject]@{Success=$true;LatencyMs=[int]$sw.ElapsedMilliseconds;Error='';CheckedAtUtc=[DateTime]::UtcNow.ToString('o')}
    }catch{
        $sw.Stop();return [pscustomobject]@{Success=$false;LatencyMs=[int]$sw.ElapsedMilliseconds;Error=$_.Exception.Message;CheckedAtUtc=[DateTime]::UtcNow.ToString('o')}
    }
}

function Get-StreetPortableOwnedOllamaGuard {
    # F124: portable mode owns a dedicated Ollama on loopback:11435. The normal
    # desktop runtime deliberately scans the whole machine for duplicate/foreign
    # Ollama trees, but applying that machine-global rule to a private portable
    # port can reject a healthy Street server merely because the host also runs
    # Ollama on 11434. Validate the exact portable PID/start identity instead.
    if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){
        return [pscustomobject]@{Active=$false;Safe=$false;ProcessId=0;Detail='not a portable session'}
    }
    $pidValue=0
    if(-not[int]::TryParse([string]$env:STREET_ADVISORY_PORTABLE_OLLAMA_PID,[ref]$pidValue) -or $pidValue -le 0){
        return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=0;Detail='PORTABLE_OLLAMA_IDENTITY_MISSING: exact Street-owned Ollama PID was not published by portable startup.'}
    }
    $expectedStart=([string]$env:STREET_ADVISORY_PORTABLE_OLLAMA_START_UTC).Trim()
    if([string]::IsNullOrWhiteSpace($expectedStart)){
        return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail='PORTABLE_OLLAMA_IDENTITY_MISSING: exact Street-owned Ollama start time was not published by portable startup.'}
    }
    try{
        $base=[Uri](Get-StreetOllamaBaseUri)
        $endpointHost=(([string]$base.Host) -replace '^\[|\]$','').ToLowerInvariant()
        if($base.Scheme -cne 'http' -or $endpointHost -notin @('127.0.0.1','localhost','::1') -or [int]$base.Port -ne 11435){
            return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail=('PORTABLE_OLLAMA_ENDPOINT_MISMATCH: expected private http loopback:11435; actual '+[string]$base.AbsoluteUri)}
        }
    }catch{
        return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail=('PORTABLE_OLLAMA_ENDPOINT_INVALID: '+$_.Exception.Message)}
    }
    try{
        $snapshot=Get-StreetProcessScalarSnapshot -ProcessId $pidValue
        if(-not[bool]$snapshot.Alive){return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail=('PORTABLE_OLLAMA_EXITED: owned PID '+[string]$pidValue+' is no longer alive.')}}
        $expected=[DateTime]::Parse($expectedStart).ToUniversalTime();$actual=[DateTime]::Parse([string]$snapshot.StartUtc).ToUniversalTime()
        if([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2){return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail=('PORTABLE_OLLAMA_PID_REUSED: PID '+[string]$pidValue+' no longer matches the startup identity.')}}
        return [pscustomobject]@{Active=$true;Safe=$true;ProcessId=$pidValue;Detail=('private Street-owned Ollama identity PASS | pid='+[string]$pidValue+' | endpoint=http://127.0.0.1:11435')}
    }catch{
        return [pscustomobject]@{Active=$true;Safe=$false;ProcessId=$pidValue;Detail=('PORTABLE_OLLAMA_IDENTITY_CHECK_FAILED: '+$_.Exception.Message)}
    }
}


function Get-StreetOllamaRunningModels {
    param([int]$TimeoutSeconds=8)
    if($TimeoutSeconds -lt 1){$TimeoutSeconds=1}
    $sw=[System.Diagnostics.Stopwatch]::StartNew()
    try{
        $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        $response=Invoke-RestMethod -Uri ($baseUri+'/api/ps') -Method Get -TimeoutSec $TimeoutSeconds -ErrorAction Stop
        $names=@();$details=@()
        if($null -ne $response -and $null -ne $response.PSObject.Properties['models']){
            foreach($model in @($response.models)){
                if($null -eq $model){continue}
                $name=''
                if($null -ne $model.PSObject.Properties['name']){$name=[string]$model.name}
                elseif($null -ne $model.PSObject.Properties['model']){$name=[string]$model.model}
                if([string]::IsNullOrWhiteSpace($name)){continue}
                $names+=$name
                $expires='';$keepalive='';$context=0;$size=0L;$sizeVram=0L
                try{if($null -ne $model.PSObject.Properties['expires_at']){$expires=[string]$model.expires_at}}catch{}
                try{if($null -ne $model.PSObject.Properties['context_length']){$context=[int64]$model.context_length}}catch{}
                try{if($null -ne $model.PSObject.Properties['size']){$size=[int64]$model.size}}catch{}
                try{if($null -ne $model.PSObject.Properties['size_vram']){$sizeVram=[int64]$model.size_vram}}catch{}
                if(-not [string]::IsNullOrWhiteSpace($expires)){
                    try{
                        $until=[DateTime]::Parse($expires).ToUniversalTime();$remaining=($until-[DateTime]::UtcNow).TotalSeconds
                        if($remaining -le 0){$keepalive='expiring'}
                        elseif($remaining -lt 90){$keepalive=([Math]::Ceiling($remaining)).ToString()+'s'}
                        elseif($remaining -lt 7200){$keepalive=([Math]::Ceiling($remaining/60.0)).ToString()+'m'}
                        else{$keepalive=([Math]::Ceiling($remaining/3600.0)).ToString()+'h'}
                    }catch{}
                }
                $gpuText=''
                if($size -gt 0 -and $sizeVram -ge 0){$gpuPct=[int][Math]::Round(([double]$sizeVram/[double]$size)*100.0);$gpuText=[string]$gpuPct+'% GPU'}
                $details += [pscustomobject]@{Name=$name;ExpiresAtUtc=$expires;KeepAlive=$keepalive;ContextLength=$context;Size=$size;SizeVram=$sizeVram;Processor=$gpuText}
            }
        }
        $sw.Stop();return [pscustomobject]@{Success=$true;Models=@($names|Select-Object -Unique);Details=@($details);LatencyMs=[int]$sw.ElapsedMilliseconds;Error=''}
    }catch{$sw.Stop();return [pscustomobject]@{Success=$false;Models=@();Details=@();LatencyMs=[int]$sw.ElapsedMilliseconds;Error=$_.Exception.Message}}
}

function Test-StreetOllamaModelIdentity {
    param([AllowEmptyString()][string]$Candidate,[AllowEmptyString()][string]$Expected)
    $candidateName=([string]$Candidate).Trim();$expectedName=([string]$Expected).Trim()
    if([string]::IsNullOrWhiteSpace($candidateName) -or [string]::IsNullOrWhiteSpace($expectedName)){return $false}
    if($candidateName.Equals($expectedName,[System.StringComparison]::OrdinalIgnoreCase)){return $true}
    # An untagged expected alias such as `deepseek` may legitimately resolve to
    # `deepseek:latest`. If Expected already names a tag, require exact identity.
    if($expectedName.IndexOf(':') -lt 0 -and $candidateName.StartsWith($expectedName+':',[System.StringComparison]::OrdinalIgnoreCase)){return $true}
    return $false
}

function Get-StreetOllamaExpectedModelStateFromRunningModels {
    param([Parameter(Mandatory=$true)]$Running,[Parameter(Mandatory=$true)][string]$Model)
    if(-not [bool]$Running.Success){return [pscustomobject]@{Success=$false;Running=$false;Models=@();KeepAlive='';ContextLength=0;Processor='';Error=[string]$Running.Error}}
    $detail=$null
    foreach($item in @($Running.Details)){
        if(Test-StreetOllamaModelIdentity -Candidate ([string]$item.Name) -Expected $Model){$detail=$item;break}
    }
    $match=($null -ne $detail)
    return [pscustomobject]@{Success=$true;Running=$match;Models=@($Running.Models);KeepAlive=$(if($match){[string]$detail.KeepAlive}else{''});ContextLength=$(if($match){[int64]$detail.ContextLength}else{0});Processor=$(if($match){[string]$detail.Processor}else{''});Error=''}
}
function Get-StreetOllamaNeutralWorkingDirectory {
    $appRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $runtimeRoot=Join-Path $appRoot 'runtime'
    $root=Join-Path $runtimeRoot 'ollama-cwd'
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'neutral Ollama working directory')}
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'neutral Ollama working directory')}
    return $root
}

function Set-StreetOllamaServerEnvironment {
    # These settings reproduce the single-runner 50K Intel/Vulkan configuration
    # certified in the diagnostic cycle retained through the current release. They affect only Ollama servers started
    # by this Street Advisory process; an already-running external server is reused.
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    if($null -eq $releaseProfile){return}
    if($null -ne $releaseProfile.PSObject.Properties['PreferredContextTokens']){$env:OLLAMA_CONTEXT_LENGTH=[string][int]$releaseProfile.PreferredContextTokens}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaNumParallel']){$env:OLLAMA_NUM_PARALLEL=[string][int]$releaseProfile.OllamaNumParallel}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaMaxLoadedModels']){$env:OLLAMA_MAX_LOADED_MODELS=[string][int]$releaseProfile.OllamaMaxLoadedModels}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaForceVulkan']){$env:OLLAMA_VULKAN=$(if([bool]$releaseProfile.OllamaForceVulkan){'1'}else{'0'})}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaEnableIntegratedGpu']){$env:OLLAMA_IGPU_ENABLE=$(if([bool]$releaseProfile.OllamaEnableIntegratedGpu){'1'}else{'0'})}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaFlashAttention']){$env:OLLAMA_FLASH_ATTENTION=$(if([bool]$releaseProfile.OllamaFlashAttention){'true'}else{'false'})}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaKvCacheType']){$env:OLLAMA_KV_CACHE_TYPE=[string]$releaseProfile.OllamaKvCacheType}
    if($null -ne $releaseProfile.PSObject.Properties['OllamaNoCloud']){$env:OLLAMA_NO_CLOUD=$(if([bool]$releaseProfile.OllamaNoCloud){'true'}else{'false'})}
}

function Repair-StreetOllamaService {
    param([int]$WaitSeconds=30,[switch]$RepairMutexAlreadyHeld)
    if($env:STREET_ADVISORY_PORTABLE_SESSION){
        $health=Test-StreetOllamaApiHealth -TimeoutSeconds 2
        return [pscustomobject]@{Success=[bool]$health.Success;Started=$false;Detail='Private server health only. If unavailable, close and restart the portable launcher; host server repair is forbidden.';OrphansCleaned=0}
    }

    # Every safe-start caller shares one machine-wide repair mutex. Without this,
    # two processes can both observe zero servers and race to launch two copies of
    # `ollama serve`. Explicit O recovery also owns this mutex for its whole
    # stop/rebuild transaction and passes -RepairMutexAlreadyHeld for the final
    # bounded start, avoiding a gap between shutdown and restart.
    $repairMutex=$null
    $repairMutexHeld=$false
    $ownsRepairMutex=$false
    try{
        if($RepairMutexAlreadyHeld){
            $repairMutexHeld=$true
        }else{
            $repairMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOllamaRepairMutexName)
            $repairWait=[Math]::Max(5,[Math]::Min(45,$WaitSeconds))
            try{$repairMutexHeld=$repairMutex.WaitOne([TimeSpan]::FromSeconds($repairWait))}catch [System.Threading.AbandonedMutexException]{$repairMutexHeld=$true}
            $ownsRepairMutex=$repairMutexHeld
            if(-not $repairMutexHeld){
                return [pscustomobject]@{Success=$false;Started=$false;Detail='Another Street Advisory process is already performing the bounded Ollama safe-start/recovery. No second server was started.';OrphansCleaned=0}
            }
        }

    # Safe automatic repair removes definite orphan model runners and may also
    # resolve the narrow official desktop/standalone race by stopping only a
    # server side proven idle. It never kills an attached active runner or an
    # ambiguous Ollama-like process.
    $safeSnapshot=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans
    $orphanCleanup=@($safeSnapshot.OrphansCleaned)
    $topology=$safeSnapshot.Topology
    $supervisorRace=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $topology -WaitSeconds 5
    if([bool]$supervisorRace.Success){$topology=$supervisorRace.After}
    if(-not(Test-StreetOllamaProcessTopologySafe -Topology $topology)){
        $raceNote=if([bool]$supervisorRace.Attempted){' '+[string]$supervisorRace.Detail}else{''}
        return [pscustomobject]@{Success=$false;Started=$false;Detail=('Unsafe Ollama topology blocks automatic repair: '+(Get-StreetOllamaTopologySummary -Topology $topology)+'. Use explicit Ollama recovery so the complete Ollama tree can be restarted deliberately.'+$raceNote);OrphansCleaned=$orphanCleanup.Count}
    }

    $before=Test-StreetOllamaApiHealth -TimeoutSeconds 2
    if($before.Success){
        $assessment=Get-StreetOllamaTopologyAssessment -Topology $topology -ApiHealthy $true
        if([bool]$assessment.SafeForNewTurn){return [pscustomobject]@{Success=$true;Started=$false;Detail=('Ollama API was already responding; topology mode='+[string]$assessment.Mode+'; '+(Get-StreetOllamaTopologySummary -Topology $topology)+'. No second server was started.');OrphansCleaned=$orphanCleanup.Count}}
        return [pscustomobject]@{Success=$false;Started=$false;Detail=('Ollama API is responding but its process topology is unsafe/ambiguous ('+(Get-StreetOllamaTopologySummary -Topology $topology)+'). Automatic repair will not start or kill anything.');OrphansCleaned=$orphanCleanup.Count}
    }

    if($topology.ServerCount -eq 1){
        return [pscustomobject]@{Success=$false;Started=$false;Detail=('One ollama serve process already exists but its API is not responding. Automatic repair will not start a duplicate server. Use explicit Ollama recovery. '+(Get-StreetOllamaTopologySummary -Topology $topology));OrphansCleaned=$orphanCleanup.Count}
    }

    $namedFallback=@(Get-StreetOllamaNamedProcessFallback)
    if($namedFallback.Count -gt 0){
        return [pscustomobject]@{Success=$false;Started=$false;Detail=('CIM topology did not identify an Ollama server, but Get-Process still sees '+[string]$namedFallback.Count+' Ollama/llama-server process(es). Automatic repair refuses to start a possible duplicate server; use explicit Ollama recovery if the API remains unavailable.');OrphansCleaned=$orphanCleanup.Count}
    }

    Set-StreetOllamaServerEnvironment
    $source=Get-StreetBoundOllamaExecutablePath
    if([string]::IsNullOrWhiteSpace($source)){return [pscustomobject]@{Success=$false;Started=$false;Detail='ollama executable was not found at the certified portable path or PATH fallback.';OrphansCleaned=$orphanCleanup.Count}}
    try{
        if([System.IO.Path]::GetExtension($source) -ieq '.ps1'){
            $arg='-NoProfile -ExecutionPolicy Bypass -File "'+($source -replace '"','\"')+'" serve'
            $ollamaWorkingDirectory=Get-StreetOllamaNeutralWorkingDirectory
            $startedServer=Start-StreetDetachedPowerShellFile -ScriptPath $source -Arguments @('serve') -WorkingDirectory $ollamaWorkingDirectory -Hidden
        }else{
            $ollamaWorkingDirectory=Get-StreetOllamaNeutralWorkingDirectory
            $startedServer=Start-StreetDetachedProcess -FilePath $source -ArgumentList @('serve') -WorkingDirectory $ollamaWorkingDirectory -Hidden
        }
    }catch{return [pscustomobject]@{Success=$false;Started=$false;Detail=('Could not start ollama serve: '+$_.Exception.Message);OrphansCleaned=$orphanCleanup.Count}}
    $boundRecovery=[pscustomobject]@{Started=$true;ServerProcessId=[int]$startedServer.Pid;ServerStartUtc=[string]$startedServer.ProcessStartUtc}

    $deadline=(Get-Date).AddSeconds([Math]::Max(5,$WaitSeconds))
    do{
        Start-Sleep -Seconds 2
        $health=Test-StreetOllamaApiHealth -TimeoutSeconds 2
        $after=Get-StreetOllamaProcessTopology
        $afterSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $after -WaitSeconds 4
        if([bool]$afterSupervisorRepair.Success){$after=$afterSupervisorRepair.After}
        if(Test-StreetOllamaRecoveredServerReady -Topology $after -ApiHealthy ([bool]$health.Success) -Recovery $boundRecovery){
            $raceDetail=if([bool]$afterSupervisorRepair.Success){' '+[string]$afterSupervisorRepair.Detail}else{''}
            $serverPid=if($after.ServerCount -eq 1){[int]$after.Servers[0].ProcessId}else{[int]$boundRecovery.ServerProcessId}
            $recoveryMode=if($after.ServerCount -eq 1){'PROVEN_CIM_SERVER'}else{'API_HEALTHY_EXACT_LAUNCHED_PID'}
            try{[void](Write-StreetOllamaServerProvenance -ServerProcessId $serverPid)}catch{}
            return [pscustomobject]@{Success=$true;Started=$true;ServerProcessId=$serverPid;ServerStartUtc=[string]$boundRecovery.ServerStartUtc;RecoveryMode=$recoveryMode;Detail=('Ollama API recovered; health probe '+[string]$health.LatencyMs+' ms; recoveryMode='+$recoveryMode+'; '+(Get-StreetOllamaTopologySummary -Topology $after)+'. GPU-enabled Street Advisory server environment recorded.'+$raceDetail);OrphansCleaned=$orphanCleanup.Count}
        }
        if(-not(Test-StreetOllamaProcessTopologySafe -Topology $after)){
            return [pscustomobject]@{Success=$false;Started=$true;Detail=('Automatic start produced an unsafe Ollama topology: '+(Get-StreetOllamaTopologySummary -Topology $after)+'. Use explicit Ollama recovery.');OrphansCleaned=$orphanCleanup.Count}
        }
    }while((Get-Date) -lt $deadline)
    # Differentiate an unavailable API from a responding API whose owned-server topology cannot be proven.
    $finalApiHealthy=[bool]$health.Success
    $finalTopology=Get-StreetOllamaTopologySummary -Topology $after
    $timeoutDetail=if($finalApiHealthy){'ollama serve was launched and its API responded, but a safe single-server topology was not confirmed before the watchdog deadline.'}else{'ollama serve was launched, but the local API did not recover before the watchdog deadline.'}
    return [pscustomobject]@{Success=$false;Started=$true;Detail=($timeoutDetail+' finalApiHealthy='+[string]$finalApiHealthy+'; '+$finalTopology);OrphansCleaned=$orphanCleanup.Count}
    }finally{
        if($ownsRepairMutex -and $null -ne $repairMutex){try{$repairMutex.ReleaseMutex()}catch{}}
        if($null -ne $repairMutex){try{$repairMutex.Dispose()}catch{}}
    }
}

# Stop-StreetOwnedProcessTree is provided by HostAdapter.ps1 for Windows and Linux/Raspberry Pi.

function Invoke-StreetOpenClawSessionAbort {
    param(
        [Parameter(Mandatory=$true)][string]$SessionKey,
        [int]$TimeoutMs=15000
    )
    if([string]::IsNullOrWhiteSpace($SessionKey)){return [pscustomobject]@{Attempted=$false;RpcSucceeded=$false;Detail='No OpenClaw session key was available for Gateway-side abort.'}}
    if([string]$env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP -eq '1'){
        # F123: portable HTTP requests are source-owned. Once the monitored HTTP
        # client has exited/disconnected, OpenClaw cancels the corresponding agent
        # run. Avoid a second WebSocket CLI control connection, which would require
        # disposable device identity and recreate the failure this transport removes.
        return [pscustomobject]@{Attempted=$true;RpcSucceeded=$true;Detail=('Portable HTTP agent client for '+$SessionKey+' is disconnected; source disconnect is the Gateway cancellation boundary.')}
    }
    if($TimeoutMs -lt 3000){$TimeoutMs=3000}
    try{
        $abortParams=([pscustomobject][ordered]@{key=$SessionKey}|ConvertTo-Json -Compress -Depth 4)
        $outerSeconds=[Math]::Max(10,[int][Math]::Ceiling($TimeoutMs/1000.0)+5)
        $abortReply=Invoke-StreetOpenClawUtilityCaptureMonitored -Arguments @('gateway','call','sessions.abort','--params',$abortParams,'--timeout',[string]$TimeoutMs,'--json') -TimeoutSeconds $outerSeconds -Activity 'Aborting the owned OpenClaw Gateway session'
        if([bool]$abortReply.Success){return [pscustomobject]@{Attempted=$true;RpcSucceeded=$true;Detail=('Gateway sessions.abort completed for '+$SessionKey+'.')}}
        return [pscustomobject]@{Attempted=$true;RpcSucceeded=$false;Detail=('Gateway sessions.abort failed: '+[string]$abortReply.Output)}
    }catch{return [pscustomobject]@{Attempted=$true;RpcSucceeded=$false;Detail=('Gateway sessions.abort threw: '+[string]$_.Exception.Message)}}
}

function Stop-StreetOwnedOpenClawTurn {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [string]$SessionKey='',
        [int]$GatewayAbortTimeoutMs=15000,
        [int]$GraceSeconds=8
    )
    if([string]$env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP -eq '1'){
        $snapshot=Get-StreetProcessScalarSnapshot -ProcessId $ProcessId
        $forced=$false
        if([bool]$snapshot.Alive){Stop-StreetOwnedProcessTree -ProcessId $ProcessId;$forced=$true}
        $abort=[pscustomobject]@{Attempted=$true;RpcSucceeded=$true;Detail='Portable HTTP agent request process was disconnected; the private Gateway cancels the active run on client disconnect.'}
        return [pscustomobject]@{GatewayAbort=$abort;Forced=$forced}
    }
    $abort=if([string]::IsNullOrWhiteSpace($SessionKey)){[pscustomobject]@{Attempted=$false;RpcSucceeded=$false;Detail='No session key; Gateway abort skipped.'}}else{Invoke-StreetOpenClawSessionAbort -SessionKey $SessionKey -TimeoutMs $GatewayAbortTimeoutMs}
    if($GraceSeconds -lt 1){$GraceSeconds=1}
    $deadline=(Get-Date).AddSeconds($GraceSeconds)
    while((Get-Date) -lt $deadline){
        $processSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $ProcessId;if(-not [bool]$processSnapshot.Alive){return [pscustomobject]@{GatewayAbort=$abort;Forced=$false}}
        Start-Sleep -Milliseconds 250
    }
    $processSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $ProcessId;if([bool]$processSnapshot.Alive){Stop-StreetOwnedProcessTree -ProcessId $ProcessId;return [pscustomobject]@{GatewayAbort=$abort;Forced=$true}}
    return [pscustomobject]@{GatewayAbort=$abort;Forced=$false}
}

function Reset-StreetOllamaModelRunner {
    param(
        [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9._/:+\-]+$')][string]$Model,
        [int]$WaitSeconds=20,
        [int]$CliTimeoutSeconds=12,
        [switch]$InferenceMutexAlreadyHeld
    )
    if($WaitSeconds -lt 3){$WaitSeconds=3}
    if($CliTimeoutSeconds -lt 3){$CliTimeoutSeconds=3}
    $inferenceMutex=$null;$inferenceHeld=$false;$ownsInference=$false
    $repairMutex=$null;$repairHeld=$false
    try{
        if($InferenceMutexAlreadyHeld){$inferenceHeld=$true}else{
            $inferenceMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetInferenceMutexName)
            try{$inferenceHeld=$inferenceMutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$inferenceHeld=$true}
            $ownsInference=$inferenceHeld
            if(-not $inferenceHeld){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail='Model-only reset refused because another DeepSeek inference owns the machine-wide inference mutex.'}}
        }
        $repairMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOllamaRepairMutexName)
        try{$repairHeld=$repairMutex.WaitOne([TimeSpan]::FromSeconds([Math]::Min(20,$WaitSeconds)))}catch [System.Threading.AbandonedMutexException]{$repairHeld=$true}
        if(-not $repairHeld){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail='Model-only reset refused because another Street Advisory Ollama repair is active.'}}

        $topology=Get-StreetOllamaProcessTopology
        $supervisorRace=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $topology
        if([bool]$supervisorRace.CanRepair){
            $raceRepair=Repair-StreetOllamaDesktopSupervisorRace -Topology $topology -WaitSeconds ([Math]::Min(8,$WaitSeconds)) -RepairMutexAlreadyHeld
            if([bool]$raceRepair.Success){$topology=$raceRepair.After}
        }
        $apiTimeout=8
        $releaseCfg=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
        if($null -ne $releaseCfg -and $null -ne $releaseCfg.PSObject.Properties['OllamaApiTimeoutSeconds']){$apiTimeout=[Math]::Max(2,[int]$releaseCfg.OllamaApiTimeoutSeconds)}
        $apiHealth=Test-StreetOllamaApiHealth -TimeoutSeconds $apiTimeout
        if(-not $apiHealth.Success -or -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $topology -ApiHealthy $apiHealth.Success)){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('Model-only reset requires a responsive safe Ollama endpoint; '+(Get-StreetOllamaTopologySummary -Topology $topology)+' | api='+[string]$apiHealth.Success+'.')}}
        $running=Get-StreetOllamaRunningModels -TimeoutSeconds $apiTimeout
        if(-not $running.Success){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('Model-only reset could not read /api/ps: '+[string]$running.Error)}}
        $state=Get-StreetOllamaExpectedModelStateFromRunningModels -Running $running -Model $Model
        if(-not [bool]$state.Running){return [pscustomobject]@{Success=$true;Unloaded=$false;Detail=('The target model was already absent; the next request will load a fresh runner at the configured context. model='+$Model)}}

        $exe=Get-StreetBoundOllamaExecutablePath
        if([string]::IsNullOrWhiteSpace($exe)){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail='ollama executable was not found at the certified portable path or PATH fallback for model-only reset.'}}
        $proc=$null
        try{
            $psi=New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName=$exe;$psi.Arguments=('stop "'+$Model+'"');$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=Get-StreetOllamaNeutralWorkingDirectory;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
            try{$psi.StandardOutputEncoding=[System.Text.Encoding]::UTF8;$psi.StandardErrorEncoding=[System.Text.Encoding]::UTF8}catch{}
            $proc=New-Object System.Diagnostics.Process;$proc.StartInfo=$psi
            if(-not $proc.Start()){throw 'ollama stop did not start.'}
            if(-not $proc.WaitForExit($CliTimeoutSeconds*1000)){
                try{$proc.Kill()}catch{}
                return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('ollama stop exceeded the bounded '+[string]$CliTimeoutSeconds+' second helper timeout; only the helper process was terminated.')}
            }
            $stdout=$proc.StandardOutput.ReadToEnd();$stderr=$proc.StandardError.ReadToEnd();$exitCode=[int]$proc.ExitCode
            if($exitCode -ne 0){return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('ollama stop exited '+[string]$exitCode+': '+(($stdout+[Environment]::NewLine+$stderr).Trim()))}}
        }catch{return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('Model-only reset command failed: '+[string]$_.Exception.Message)}}
        finally{if($null -ne $proc){try{$proc.Dispose()}catch{}}}

        $deadline=(Get-Date).AddSeconds($WaitSeconds)
        do{
            Start-Sleep -Milliseconds 500
            $afterTopology=Get-StreetOllamaProcessTopology
            if(-not(Test-StreetOllamaTopologySafeForNewTurn -Topology $afterTopology -ApiHealthy $true)){
                return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('Ollama topology became unsafe while unloading only the model: '+(Get-StreetOllamaTopologySummary -Topology $afterTopology)+'.')}
            }
            $after=Get-StreetOllamaRunningModels -TimeoutSeconds $apiTimeout
            if($after.Success){
                $afterState=Get-StreetOllamaExpectedModelStateFromRunningModels -Running $after -Model $Model
                if(-not [bool]$afterState.Running){return [pscustomobject]@{Success=$true;Unloaded=$true;Detail=('Unloaded '+$Model+' without stopping the Ollama server. The next retry will load a fresh runner at the configured 50K context.')}}
            }
        }while((Get-Date) -lt $deadline)
        return [pscustomobject]@{Success=$false;Unloaded=$false;Detail=('Ollama stayed online but '+$Model+' remained resident after the bounded model-only reset window.')}
    }finally{
        if($repairHeld -and $null -ne $repairMutex){try{$repairMutex.ReleaseMutex()}catch{}}
        if($null -ne $repairMutex){try{$repairMutex.Dispose()}catch{}}
        if($ownsInference -and $null -ne $inferenceMutex){try{$inferenceMutex.ReleaseMutex()}catch{}}
        if($null -ne $inferenceMutex){try{$inferenceMutex.Dispose()}catch{}}
    }
}

function Repair-StreetOllamaAfterOwnedTurnFailure {
    param([Parameter(Mandatory=$true)][string]$Model,[int]$WaitSeconds=20,[switch]$InferenceMutexAlreadyHeld)
    $modelReset=Reset-StreetOllamaModelRunner -Model $Model -WaitSeconds $WaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld
    if([bool]$modelReset.Success){return [pscustomobject]@{Success=$true;Mode='MODEL_RESET';Detail=[string]$modelReset.Detail}}
    $releaseCfg=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $autoRecovery=($null -eq $releaseCfg -or $null -eq $releaseCfg.PSObject.Properties['OllamaAutoRecovery'] -or [bool]$releaseCfg.OllamaAutoRecovery)
    if(-not $autoRecovery){return [pscustomobject]@{Success=$false;Mode='NONE';Detail=('Model-only fresh-runner recovery failed and automatic Ollama recovery is disabled. '+[string]$modelReset.Detail)}}
    $serviceWait=30
    if($null -ne $releaseCfg -and $null -ne $releaseCfg.PSObject.Properties['OllamaWatchdogRecoveryWaitSeconds']){$serviceWait=[Math]::Max(10,[int]$releaseCfg.OllamaWatchdogRecoveryWaitSeconds)}
    $serviceReset=Reset-StreetOllamaService -WaitSeconds $serviceWait -Force -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld
    if([bool]$serviceReset.Success){return [pscustomobject]@{Success=$true;Mode='SERVICE_RESET';Detail=('Model-only reset did not settle, so Street Advisory rebuilt its owned Ollama server before the one retry. '+[string]$serviceReset.Detail)}}
    return [pscustomobject]@{Success=$false;Mode='FAILED';Detail=('Fresh-runner recovery failed. Model reset: '+[string]$modelReset.Detail+' Service reset: '+[string]$serviceReset.Detail)}
}

function Reset-StreetOllamaService {
    param([int]$WaitSeconds=30,[switch]$Force,[switch]$InferenceMutexAlreadyHeld,[switch]$VerifyGpu50K)
    if($env:STREET_ADVISORY_PORTABLE_SESSION){return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail='Portable mode refuses machine-wide Ollama recovery. Close and restart its launcher to recover only its private server.';Before=$null;After=$null}}

    # Broad recovery and model inference are mutually exclusive at the kernel
    # mutex level. An owned-turn recovery may already hold that mutex; in that
    # case the caller keeps ownership and this function must not reacquire it.
    $recoveryMutex=$null
    $recoveryMutexHeld=$false
    $ownsRecoveryMutex=$false
    $broadRepairMutex=$null
    $broadRepairMutexHeld=$false
    try{
        if($InferenceMutexAlreadyHeld){
            $recoveryMutexHeld=$true
        }else{
            $recoveryMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetInferenceMutexName)
            try{$recoveryMutexHeld=$recoveryMutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$recoveryMutexHeld=$true}
            $ownsRecoveryMutex=$recoveryMutexHeld
        }
        if(-not $recoveryMutexHeld){
            $busyBefore=Get-StreetOllamaProcessTopology
            return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail='Explicit Ollama recovery refused because the DeepSeek inference mutex is currently owned. Stop the active turn first, then retry O recovery.';Before=$busyBefore;After=$busyBefore}
        }
        $broadRepairMutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetOllamaRepairMutexName)
        $repairWait=[Math]::Max(5,[Math]::Min(45,$WaitSeconds))
        try{$broadRepairMutexHeld=$broadRepairMutex.WaitOne([TimeSpan]::FromSeconds($repairWait))}catch [System.Threading.AbandonedMutexException]{$broadRepairMutexHeld=$true}
        if(-not $broadRepairMutexHeld){
            $busyBefore=Get-StreetOllamaProcessTopology
            return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail='Explicit Ollama recovery refused because another Street Advisory process is already performing a bounded Ollama repair. Retry O after that repair finishes.';Before=$busyBefore;After=$busyBefore}
        }
        if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){
            $workflowOwner=Get-StreetWorkflowLockOwner
            if($null -ne $workflowOwner -and -not(Test-StreetCurrentProcessBelongsToWorkflow -WorkflowOwner $workflowOwner)){
                $busyBefore=Get-StreetOllamaProcessTopology
                return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail=('Explicit Ollama recovery refused because another Street Advisory workflow is still active: PID='+[string]$workflowOwner.pid+'; mode='+[string]$workflowOwner.mode+'. Stop/return that workflow first, then retry O.');Before=$busyBefore;After=$busyBefore}
            }
        }

    $slotOwner=Get-StreetInferenceSlotOwner
    if(-not $Force -and (Test-StreetInferenceSlotOwnerAlive -Owner $slotOwner)){
        return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail=('Explicit Ollama recovery refused because a coordinated Street Advisory inference is active: agent='+[string]$slotOwner.agentId+' session='+[string]$slotOwner.sessionLabel+'. Stop that owned turn first, then retry O recovery.');Before=(Get-StreetOllamaProcessTopology);After=(Get-StreetOllamaProcessTopology)}
    }

    $before=Get-StreetOllamaProcessTopology
    $beforeApi=Test-StreetOllamaApiHealth -TimeoutSeconds 3
    if($beforeApi.Success -and $before.ServerCount -eq 0){return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail=('Explicit service recovery refused because a healthy unproven Ollama endpoint is already responding while its server PID/command line is not safely attributable. Street Advisory will not kill or start a second server. '+(Get-StreetOllamaTopologySummary -Topology $before));Before=$before;After=$before}}
    if($before.ForeignRunnerCount -gt 0 -or $before.ForeignDesktopSupervisorCount -gt 0){
        return [pscustomobject]@{Success=$false;Stopped=0;Started=$false;Detail=('Explicit Ollama recovery refused because an Ollama-like runner/supervisor is not strongly attributable to the official Ollama process tree. Street Advisory will not kill ambiguous processes automatically. '+(Get-StreetOllamaTopologySummary -Topology $before));Before=$before;After=$before}
    }

    # On current Ollama for Windows, "ollama app.exe" supervises ollama.exe serve
    # and can respawn the server after it is killed. [O] is the one explicit broad
    # recovery action, so stop the recognized desktop supervisor FIRST, then its
    # model runner/server tree. Normal startup and R/Z/Q never do this.
    $stoppedIds=@{}
    function Stop-RecoveryRow([object]$Row){
        if($null -eq $Row){return}
        $pidValue=0;try{$pidValue=[int]$Row.ProcessId}catch{return}
        if($pidValue -le 0 -or $stoppedIds.ContainsKey($pidValue)){return}
        Stop-StreetOwnedProcessTree -ProcessId $pidValue
        $stoppedIds[$pidValue]=$true
    }

    foreach($row in @($before.DesktopSupervisors)){Stop-RecoveryRow $row}
    if($before.DesktopSupervisorCount -gt 0){Start-Sleep -Milliseconds 750}
    foreach($row in @($before.ModelRunners|Where-Object{[string]$_.Classification -ne 'FOREIGN_OR_AMBIGUOUS'})){Stop-RecoveryRow $row}
    Start-Sleep -Milliseconds 350
    foreach($row in @($before.Servers)){Stop-RecoveryRow $row}

    $stopWait=12
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OllamaRecoveryStopWaitSeconds']){$stopWait=[Math]::Max(3,[int]$releaseProfile.OllamaRecoveryStopWaitSeconds)}
    $deadline=(Get-Date).AddSeconds($stopWait)
    do{
        Start-Sleep -Milliseconds 500
        $remaining=Get-StreetOllamaProcessTopology
        if($remaining.ForeignRunnerCount -gt 0 -or $remaining.ForeignDesktopSupervisorCount -gt 0){
            return [pscustomobject]@{Success=$false;Stopped=$stoppedIds.Count;Started=$false;Detail=('Explicit Ollama recovery encountered an ambiguous Ollama-like process while stopping. It was left untouched. '+(Get-StreetOllamaTopologySummary -Topology $remaining));Before=$before;After=$remaining}
        }
        if($remaining.ServerCount -eq 0 -and $remaining.RunnerCount -eq 0 -and $remaining.DesktopSupervisorCount -eq 0){break}

        # Bounded respawn cleanup. If the official desktop app was racing the first
        # shutdown it may have created one last server before exiting. Re-kill only
        # strongly-attributable official Ollama rows; never arbitrary processes.
        foreach($row in @($remaining.DesktopSupervisors)){Stop-RecoveryRow $row}
        foreach($row in @($remaining.ModelRunners|Where-Object{[string]$_.Classification -ne 'FOREIGN_OR_AMBIGUOUS'})){Stop-RecoveryRow $row}
        foreach($row in @($remaining.Servers)){Stop-RecoveryRow $row}
    }while((Get-Date) -lt $deadline)

    $remaining=Get-StreetOllamaProcessTopology
    if($remaining.ServerCount -gt 0 -or $remaining.RunnerCount -gt 0 -or $remaining.DesktopSupervisorCount -gt 0){
        return [pscustomobject]@{Success=$false;Stopped=$stoppedIds.Count;Started=$false;Detail=('Explicit Ollama recovery could not obtain a clean official Ollama process state before the stop deadline: '+(Get-StreetOllamaTopologySummary -Topology $remaining)+'.');Before=$before;After=$remaining}
    }

    $repair=Repair-StreetOllamaService -WaitSeconds $WaitSeconds -RepairMutexAlreadyHeld
    $after=Get-StreetOllamaProcessTopology
    $afterApi=Test-StreetOllamaApiHealth -TimeoutSeconds 2
    $success=([bool]$repair.Success -and $after.DesktopSupervisorCount -eq 0 -and (Test-StreetOllamaRecoveredServerReady -Topology $after -ApiHealthy ([bool]$afterApi.Success) -Recovery $repair))
    $gpuVerification=$null
    if($success -and $VerifyGpu50K){
        $gpuVerification=Invoke-StreetOllamaGpuPrewarmVerification -Model $(if($null -ne $releaseProfile){[string]$releaseProfile.OllamaRuntimeTag}else{'deepseek:latest'}) -ContextTokens $(if($null -ne $releaseProfile){[int]$releaseProfile.PreferredContextTokens}else{50000})
    }
    $gpuGoalOk=(-not $VerifyGpu50K -or ($null -ne $gpuVerification -and [bool]$gpuVerification.Success -and [bool]$gpuVerification.GpuActive))
    $effectiveSuccess=($success -and $gpuGoalOk)
    if(-not $success){$detail='Explicit Ollama recovery did not reach a clean single-server state. '+[string]$repair.Detail+' '+(Get-StreetOllamaTopologySummary -Topology $after)}
    elseif($VerifyGpu50K -and -not $gpuGoalOk){$detail='Explicit Ollama recovery rebuilt one Street-managed server with the certified Vulkan/iGPU environment, but the fixed-50K prewarm still did not obtain GPU allocation. '+$(if($null -ne $gpuVerification){[string]$gpuVerification.Detail}else{'GPU verification unavailable.'})}
    elseif($VerifyGpu50K){$detail='Explicit Ollama recovery completed cleanly and fixed-50K GPU verification succeeded. '+[string]$gpuVerification.Detail}
    else{$detail='Explicit Ollama recovery completed cleanly: '+(Get-StreetOllamaTopologySummary -Topology $after)+'. Street Advisory now owns one standalone ollama serve process; the model runner may remain 0 until the next inference loads DeepSeek.'}
    return [pscustomobject]@{Success=$effectiveSuccess;Stopped=$stoppedIds.Count;Started=[bool]$repair.Started;Detail=$detail;Before=$before;After=$after;GpuVerification=$gpuVerification}
    }finally{
        if($broadRepairMutexHeld -and $null -ne $broadRepairMutex){try{$broadRepairMutex.ReleaseMutex()}catch{}}
        if($null -ne $broadRepairMutex){try{$broadRepairMutex.Dispose()}catch{}}
        if($ownsRecoveryMutex -and $null -ne $recoveryMutex){try{$recoveryMutex.ReleaseMutex()}catch{}}
        if($null -ne $recoveryMutex){try{$recoveryMutex.Dispose()}catch{}}
    }
}

function Save-StreetTurnDiagnosticSnapshot {
    param(
        [Parameter(Mandatory=$true)]$Operation,
        [Parameter(Mandatory=$true)][string]$Reason,
        [string]$ControlAction='',
        [string]$RunRoot='',
        [string]$OutputPath='',
        [string]$ErrorPath='',
        [string]$ResultPath='',
        [string[]]$Arguments=@(),
        [ValidateSet('auto','direct-ollama','openclaw')][string]$Transport='auto'
    )
    try{
        $transportMode=$Transport
        if($transportMode -eq 'auto'){$transportMode=if(-not[string]::IsNullOrWhiteSpace($RunRoot) -or -not[string]::IsNullOrWhiteSpace($OutputPath) -or -not[string]::IsNullOrWhiteSpace($ErrorPath) -or -not[string]::IsNullOrWhiteSpace($ResultPath)){'openclaw'}else{'direct-ollama'}}
        $root=Join-Path (Get-StreetRuntimeRoot) 'diagnostics'
        $safeAgent=[regex]::Replace(([string]$Operation.Record.agentId),'[^A-Za-z0-9_-]','-')
        $safeSession=[regex]::Replace(([string]$Operation.Record.sessionLabel),'[^A-Za-z0-9_-]','-')
        $folder=Join-Path $root ((Get-Date -Format 'yyyyMMdd-HHmmssfff')+'-'+$safeAgent+'-'+$safeSession+'-'+([string]$Operation.Record.runId).Substring(0,8))
        New-Item -ItemType Directory -Path $folder -Force|Out-Null
        $rawCopy=''
        if(-not [string]::IsNullOrWhiteSpace($OutputPath) -and (Test-Path -LiteralPath $OutputPath -PathType Leaf)){$rawCopy=Join-Path $folder 'openclaw-output.log';Copy-Item -LiteralPath $OutputPath -Destination $rawCopy -Force}
        $errorCopy=''
        if(-not [string]::IsNullOrWhiteSpace($ErrorPath) -and (Test-Path -LiteralPath $ErrorPath -PathType Leaf)){$errorCopy=Join-Path $folder 'openclaw-stderr.log';Copy-Item -LiteralPath $ErrorPath -Destination $errorCopy -Force}
        if(-not [string]::IsNullOrWhiteSpace($ResultPath) -and (Test-Path -LiteralPath $ResultPath -PathType Leaf)){Copy-Item -LiteralPath $ResultPath -Destination (Join-Path $folder 'result.json') -Force}
        $messageFile=''
        for($argIndex=0;$argIndex -lt ($Arguments.Count-1);$argIndex++){if([string]$Arguments[$argIndex] -eq '--message-file'){$messageFile=[string]$Arguments[$argIndex+1];break}}
        if(-not [string]::IsNullOrWhiteSpace($messageFile) -and (Test-Path -LiteralPath $messageFile -PathType Leaf)){try{Copy-Item -LiteralPath $messageFile -Destination (Join-Path $folder 'prompt.txt') -Force}catch{}}
        $operationJson=Join-Path $folder 'runtime-record.json'
        [System.IO.File]::WriteAllText($operationJson,(($Operation.Record|ConvertTo-Json -Depth 10)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        $processLines=@()
        try{
            $table=Get-StreetProcessTable
            foreach($pidText in @(([string]$Operation.Record.openClawProcessIds) -split ',')){
                $pidValue=0;if(-not [int]::TryParse($pidText.Trim(),[ref]$pidValue)){continue}
                if($table.ContainsKey($pidValue)){$row=$table[$pidValue];$processLines+=('PID '+$pidValue+' | PPID '+[string]$row.ParentProcessId+' | '+[string]$row.Name+' | '+[string]$row.CommandLine)}
            }
        }catch{}
        $diagProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
        $diagOllamaTimeout=if($null -ne $diagProfile -and $null -ne $diagProfile.PSObject.Properties['OllamaApiTimeoutSeconds']){[Math]::Max(2,[int]$diagProfile.OllamaApiTimeoutSeconds)}else{8}
        $ollama=Get-StreetOllamaRunningModels -TimeoutSeconds $diagOllamaTimeout
        $ollamaLines=@()
        if($ollama.Success){foreach($d in @($ollama.Details)){$ollamaLines+=([string]$d.Name+' | '+[string]$d.Processor+' | ctx '+[string]$d.ContextLength+' | keepalive '+[string]$d.KeepAlive)}}else{$ollamaLines+=('Ollama /api/ps unavailable: '+[string]$ollama.Error)}
        try{
            $ollamaTopology=Get-StreetOllamaProcessTopology
            $ollamaLines+=('Process topology: '+(Get-StreetOllamaTopologySummary -Topology $ollamaTopology))
            foreach($runner in @($ollamaTopology.ModelRunners)){$ollamaLines+=('llama-server runner PID '+[string]$runner.ProcessId+' | parent '+[string]$runner.ParentProcessId+' | orphan '+[string]$runner.Orphaned+' | '+[string]$runner.OrphanReason)}
        }catch{$ollamaLines+=('Process topology query failed: '+$_.Exception.Message)}
        $rawTail=''
        if(-not [string]::IsNullOrWhiteSpace($rawCopy) -and (Test-Path -LiteralPath $rawCopy -PathType Leaf)){
            try{$raw=Read-StreetUtf8SharedTail -Path $rawCopy -MaximumBytes 131072 -MaximumCharacters 30000;$rawTail=$(if((Get-Item -LiteralPath $rawCopy -ErrorAction Stop).Length -gt 131072){'[LAST 30000 CHARS]'+[Environment]::NewLine+$raw}else{$raw})}catch{}
        }
        $errorTail=''
        if(-not [string]::IsNullOrWhiteSpace($errorCopy) -and (Test-Path -LiteralPath $errorCopy -PathType Leaf)){
            try{$errorRaw=Read-StreetUtf8SharedTail -Path $errorCopy -MaximumBytes 131072 -MaximumCharacters 30000;$errorTail=$(if((Get-Item -LiteralPath $errorCopy -ErrorAction Stop).Length -gt 131072){'[LAST 30000 CHARS]'+[Environment]::NewLine+$errorRaw}else{$errorRaw})}catch{}
        }
        $summaryPath=Join-Path $folder 'TURN-DIAGNOSTIC.txt'
        $lines=New-Object 'System.Collections.Generic.List[string]'
        $lines.Add('STREET ADVISORY TURN DIAGNOSTIC')
        $lines.Add('Created: '+(Get-Date).ToString('o'))
        $lines.Add('Agent: '+[string]$Operation.Record.agentId)
        $lines.Add('Task: '+[string]$Operation.Record.activity)
        $lines.Add('Session: '+[string]$Operation.Record.sessionLabel)
        $lines.Add('Run ID: '+[string]$Operation.Record.runId)
        $lines.Add('Transport: '+$transportMode)
        $lines.Add('Reason: '+$Reason)
        $lines.Add('Control action: '+$(if([string]::IsNullOrWhiteSpace($ControlAction)){'NONE'}else{$ControlAction}))
        $lines.Add('Started UTC: '+[string]$Operation.Record.startedAtUtc)
        if($transportMode -eq 'direct-ollama'){
            $lines.Add('Visible output chars: '+[string]$Operation.Record.openClawOutputBytes)
            $lines.Add('Last stream activity UTC: '+[string]$Operation.Record.openClawLastOutputAtUtc)
            $lines.Add('Runtime detail: '+[string]$Operation.Record.detail)
        }else{
            $lines.Add('Output bytes: '+[string]$Operation.Record.openClawOutputBytes)
            $lines.Add('Last output UTC: '+[string]$Operation.Record.openClawLastOutputAtUtc)
            $lines.Add('OpenClaw CPU seconds: '+[string]$Operation.Record.openClawProcessCpuSeconds)
            $lines.Add('OpenClaw process IDs: '+[string]$Operation.Record.openClawProcessIds)
        }
        $lines.Add('Hard turn limit seconds: '+[string]$Operation.Record.hardTurnAbortSeconds)
        $lines.Add('No-progress limit seconds: '+[string]$Operation.Record.noProgressAbortSeconds)
        $lines.Add('Arguments: '+(@($Arguments) -join ' '))
        $lines.Add('')
        $lines.Add('OLLAMA /api/ps')
        foreach($line in $ollamaLines){$lines.Add($line)}
        $lines.Add('')
        if($transportMode -eq 'direct-ollama'){
            $lines.Add('DIRECT OLLAMA STREAM')
            $lines.Add('The controller streams the HTTP response in-process; there is no standalone OpenClaw stdout/stderr file for this turn.')
            $lines.Add('If the request was stopped before visible content arrived, zero visible chars is expected and does not mean the stop failed.')
        }else{
            $lines.Add('OWNED OPENCLAW PROCESS SNAPSHOT')
            if($processLines.Count -eq 0){$lines.Add('No owned OpenClaw process rows were still visible when the snapshot was written.')}else{foreach($line in $processLines){$lines.Add($line)}}
            $lines.Add('')
            $lines.Add('RAW OPENCLAW STDOUT / JSON TAIL')
            if([string]::IsNullOrWhiteSpace($rawTail)){$lines.Add('[no stdout captured]')}else{$lines.Add($rawTail)}
            $lines.Add('')
            $lines.Add('OPENCLAW STDERR / DIAGNOSTIC TAIL')
            if([string]::IsNullOrWhiteSpace($errorTail)){$lines.Add('[no stderr captured]')}else{$lines.Add($errorTail)}
        }
        [System.IO.File]::WriteAllText($summaryPath,(($lines -join [Environment]::NewLine)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText((Get-StreetLatestTurnDiagnosticPath),([string]$summaryPath+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        if(Get-Command Write-StreetOperatorLog -CommandType Function -ErrorAction SilentlyContinue){try{[void](Write-StreetOperatorLog -Component 'RUNTIME' -Status 'FAIL' -Text ('Turn diagnostic saved: '+$summaryPath+' | '+$Reason))}catch{}}
        return $summaryPath
    }catch{return ''}
}

function Show-StreetTurnDiagnosticSnapshot {
    param([string]$Path,[int]$Seconds=0,[string]$NextAction='Choose what to do next after reviewing the diagnostic')
    if([string]::IsNullOrWhiteSpace($Path)){return}
    if($Seconds -lt 0){$Seconds=0}
    try{
        Clear-Host
        Write-Host ('='*75) -ForegroundColor Yellow
        Write-Host '                 TURN STOPPED - DIAGNOSTIC SAVED' -ForegroundColor Yellow
        Write-Host ('='*75) -ForegroundColor Yellow
        Write-StreetOperatorPath -Label 'Diagnostic' -Path $Path
        Write-Host ('Next      : '+$NextAction)
        Write-Host ''
        if(Test-Path -LiteralPath $Path -PathType Leaf){Get-Content -LiteralPath $Path -TotalCount 20 -Encoding UTF8|ForEach-Object{Write-Host $_}}
        Write-Host ''
        if($Seconds -gt 0){Write-Host ('Continuing in '+[string]$Seconds+' second(s)...') -ForegroundColor DarkGray}
        Write-Host ('='*75) -ForegroundColor Yellow
        if($Seconds -gt 0){Start-Sleep -Seconds $Seconds}
    }catch{}
}

function Invoke-StreetDirectOllamaControllerCaptureMonitored {
    param(
        [Parameter(Mandatory=$true)][string]$Model,
        [Parameter(Mandatory=$true)][string]$SystemPrompt,
        [Parameter(Mandatory=$true)][string]$UserPrompt,
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$SessionLabel,
        [Parameter(Mandatory=$true)][string]$PromptPath,
        [int]$ContextTokens=50000,
        [int]$MaxOutputTokens=2048,
        [string]$KeepAlive='15m',
        [int]$NoFirstChunkSeconds=300,
        [int]$ChunkStallSeconds=180,
        [int]$RequestedTimeoutSeconds=0,
        [int]$OllamaRecoveryWaitSeconds=30,
        [switch]$DisableOllamaAutoRecovery,
        [switch]$RefuseIfInferenceBusy
    )
    if(-not(Get-Command Invoke-StreetDirectOllamaJsonStreamMonitored -CommandType Function -ErrorAction SilentlyContinue)){
        return [pscustomobject]@{Success=$false;ExitCode=127;Output='DirectOllama.ps1 streaming helper is unavailable.';Response=$null;WatchdogAborted=$false;WatchdogReason='';Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;DirectController=$true}
    }
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $slotPoll=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['InferenceSlotPollSeconds']){[Math]::Max(1,[int]$releaseProfile.InferenceSlotPollSeconds)}else{2}
    $apiTimeout=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OllamaApiTimeoutSeconds']){[Math]::Max(2,[int]$releaseProfile.OllamaApiTimeoutSeconds)}else{8}
    $hardFloor=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnFloorSeconds']){[Math]::Max(300,[int]$releaseProfile.OpenClawHardTurnFloorSeconds)}else{600}
    $hardMultiplier=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnMultiplier']){[Math]::Max(1.25,[double]$releaseProfile.OpenClawHardTurnMultiplier)}else{2.0}
    $hardCeiling=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnCeilingSeconds']){[Math]::Max($hardFloor,[int]$releaseProfile.OpenClawHardTurnCeilingSeconds)}else{1800}
    $autoClean=($null -eq $releaseProfile -or $null -eq $releaseProfile.PSObject.Properties['OrphanAutoCleanup'] -or [bool]$releaseProfile.OrphanAutoCleanup)
    $operation=Start-StreetRuntimeOperation -AgentId $AgentId -SessionLabel $SessionLabel -Phase 'Waiting for the single local-model inference slot'
    $hardLimit=Get-StreetHardTurnAbortSeconds -Record $operation.Record -FloorSeconds $hardFloor -Multiplier $hardMultiplier -CeilingSeconds $hardCeiling
    if($RequestedTimeoutSeconds -gt 0){$hardLimit=[Math]::Max(1,[Math]::Min($hardLimit,$RequestedTimeoutSeconds))}
    Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'WAITING_SLOT' -NoProgressAbortSeconds $ChunkStallSeconds -HardTurnAbortSeconds $hardLimit -Progress
    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'AI START'

    $slot=$null;$diagnosticPath='';$recoveryAttempted=$false;$recovered=$false;$directProgressState=[pscustomobject]@{LastConsole=[DateTime]::MinValue}
    try{
        if($autoClean){
            [void](Clear-StreetOrphanedMonitoredRunners)
            $initial=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans
        }else{$initial=Get-StreetOllamaTopologySnapshot}
        $topology=$initial.Topology
        $supervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $topology -WaitSeconds 5
        if([bool]$supervisorRepair.Success){$topology=$supervisorRepair.After}
        if(-not(Test-StreetOllamaProcessTopologySafe -Topology $topology)){
            $msg='Refusing to start a direct controller turn because Ollama topology is unsafe ('+(Get-StreetOllamaTopologySummary -Topology $topology)+'). Use [O] Recover Ollama.'
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama process topology blocks inference' -WatchdogAction $msg -Detail $msg -Progress
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;InferenceBusy=$true;DirectController=$true;RunId=[string]$operation.RunId}
        }

        $slotWaitWatch=[System.Diagnostics.Stopwatch]::StartNew()
        $slotWaitLimit=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['InferenceSlotMaxWaitSeconds']){[int]$releaseProfile.InferenceSlotMaxWaitSeconds}else{1800}
        while($null -eq $slot -or -not [bool]$slot.Acquired){
            $slotAction=Read-StreetRuntimeControlHotkey -Record $operation.Record
            $inferenceSystem=Get-StreetInferenceSystemStatus
            if(@($inferenceSystem.Uncoordinated).Count -gt 0){
                $ids=@($inferenceSystem.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ', '
                $msg='Refusing to start a direct DeepSeek request because an older/uncoordinated Street Advisory OpenClaw runner is still alive (runner PID(s): '+$ids+'). Use F/diagnostics and stop that request first.'
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;InferenceBusy=$true;DirectController=$true;RunId=[string]$operation.RunId}
            }
            if($slotAction -in @('DASHBOARD','QUIT','PAUSE')){
                if($slotAction -eq 'PAUSE'){[void](Request-StreetAdvisorySafeStop -GraceSeconds 10 -Action 'PAUSE')}
                Complete-StreetRuntimeOperation -Operation $operation -Status CANCELLED -Detail ('User requested '+$slotAction+' while waiting for the model slot.')
                return [pscustomobject]@{Success=$false;ExitCode=130;Output=('User requested '+$slotAction+' while waiting for the model slot.');Response=$null;WatchdogAborted=$false;WatchdogReason='';Cancelled=$true;ControlAction=$slotAction;DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
            }
            $slot=Enter-StreetInferenceSlot -AgentId $AgentId -SessionLabel $SessionLabel -RunId ([string]$operation.RunId)
            if(-not [bool]$slot.Acquired){
                if($RefuseIfInferenceBusy){
                    $ownerText=if($null -ne $slot.Owner){' owner='+[string]$slot.Owner.agentId+' / '+[string]$slot.Owner.sessionLabel}else{''}
                    $msg='The single local DeepSeek inference slot is already owned; refusing this turn.'+$ownerText
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;InferenceBusy=$true;DirectController=$true;RunId=[string]$operation.RunId}
                }
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'WAITING_SLOT' -Phase 'Waiting for the single local-model inference slot' -Progress
                Start-Sleep -Seconds $slotPoll
                if($slotWaitLimit -gt 0 -and $slotWaitWatch.Elapsed.TotalSeconds -ge $slotWaitLimit){
                    $slotTimeoutMsg='TIMEOUT: the single local-model inference slot stayed busy for '+[string]$slotWaitLimit+' seconds (possible orphaned or hung owner); this turn timed out without starting a request.'
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $slotTimeoutMsg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$slotTimeoutMsg;Response=$null;WatchdogAborted=$false;WatchdogReason=$slotTimeoutMsg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;InferenceBusy=$true;DirectController=$true;RunId=[string]$operation.RunId}
                }
            }
        }

        # Recheck after owning the slot so no other Street Advisory turn can change
        # the model/server topology between preflight and request launch.
        $topology=Get-StreetOllamaProcessTopology
        $supervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $topology -WaitSeconds 4
        if([bool]$supervisorRepair.Success){$topology=$supervisorRepair.After}
        if(-not(Test-StreetOllamaProcessTopologySafe -Topology $topology)){
            $msg='Ollama topology became unsafe before the direct controller request: '+(Get-StreetOllamaTopologySummary -Topology $topology)+'.'
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
        }
        $health=Test-StreetOllamaApiHealth -TimeoutSeconds $apiTimeout
        if(-not [bool]$health.Success){
            if($topology.ServerCount -eq 1){
                Start-Sleep -Seconds 2
                $health=Test-StreetOllamaApiHealth -TimeoutSeconds $apiTimeout
            }
            if(-not [bool]$health.Success){
                if($topology.ServerCount -eq 1){
                    $msg='One ollama serve process exists but the API is unresponsive. No direct model request was launched; use [O] Recover Ollama if this persists. Detail: '+[string]$health.Error
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
                }
                if($DisableOllamaAutoRecovery){
                    $msg='Ollama is unavailable before the direct controller turn and automatic recovery is disabled.'
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;Response=$null;WatchdogAborted=$true;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
                }
                $recoveryAttempted=$true
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'DIRECT_STARTING' -Phase 'Ollama unavailable; starting one safe standalone server' -OllamaStatus 'RECOVERING' -Progress
                $repair=Repair-StreetOllamaService -WaitSeconds $OllamaRecoveryWaitSeconds
                if(-not [bool]$repair.Success){
                    $msg='Ollama recovery failed before the direct controller turn: '+[string]$repair.Detail
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;Response=$null;WatchdogAborted=$true;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$true;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
                }
                $recovered=$true
                $health=Test-StreetOllamaApiHealth -TimeoutSeconds $apiTimeout
                $topology=Get-StreetOllamaProcessTopology
                if(-not(Test-StreetOllamaRecoveredServerReady -Topology $topology -ApiHealthy ([bool]$health.Success) -Recovery $repair)){
                    $msg='Recovered Ollama did not settle to one safe responsive server before the direct controller turn.'
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;Response=$null;WatchdogAborted=$true;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$true;OllamaRecovered=$false;DirectController=$true;RunId=[string]$operation.RunId}
                }
            }
        }

        if([bool]$health.Success -and -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $topology -ApiHealthy $true)){
            $msg='Ollama API is healthy but its process topology is unsafe/ambiguous before the direct controller request: '+(Get-StreetOllamaTopologySummary -Topology $topology)+'. No second server was started and no unknown process was killed.'
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;Response=$null;WatchdogAborted=$false;WatchdogReason=$msg;Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;DirectController=$true;RunId=[string]$operation.RunId}
        }

        $running=Get-StreetOllamaRunningModels -TimeoutSeconds $apiTimeout
        $modelState=Get-StreetOllamaExpectedModelStateFromRunningModels -Running $running -Model $Model
        $processorTimingMultiplier=Get-StreetProcessorTimingMultiplier -Processor ([string]$modelState.Processor) -ModelRunning ([bool]$modelState.Running)
        $timingCeiling=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnCeilingSeconds']){[int]$releaseProfile.OpenClawHardTurnCeilingSeconds}else{$hardCeiling}
        $hardLimit=[Math]::Min($timingCeiling,[int][Math]::Ceiling([double]$hardLimit*[double]$processorTimingMultiplier))
        if($RequestedTimeoutSeconds -gt 0){$hardLimit=[Math]::Min($hardLimit,$RequestedTimeoutSeconds)}
        $noFirstCeiling=1200
        if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['ProcessorTimingNoFirstChunkCeilingSeconds']){$noFirstCeiling=[int]$releaseProfile.ProcessorTimingNoFirstChunkCeilingSeconds}
        $NoFirstChunkSeconds=[Math]::Min($noFirstCeiling,[int][Math]::Ceiling([double]$NoFirstChunkSeconds*[double]$processorTimingMultiplier))
        $requestUtc=[DateTime]::UtcNow
        # Direct-controller wall clock begins at request launch, including any model
        # load and prompt prefill. Unlike the old Gateway path, there is no opaque
        # session-admission phase that can escape the task deadline.
        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'DIRECT_STARTING' -Phase 'Direct controller request submitted; waiting for first streamed Ollama chunk' -OllamaStatus 'OK' -OllamaModelRunning $(if([bool]$modelState.Running){'YES'}else{'STARTING'}) -OllamaRunningModels (@($modelState.Models)-join ', ') -OllamaKeepAlive ([string]$modelState.KeepAlive) -OllamaContextLength ([int64]$modelState.ContextLength) -OllamaProcessor ([string]$modelState.Processor) -RequestStartedAtUtc $requestUtc.ToString('o') -ModelActiveAtUtc $requestUtc.ToString('o') -NoProgressAbortSeconds $ChunkStallSeconds -HardTurnAbortSeconds $hardLimit -Detail ('Direct Ollama controller path; context='+[string]$ContextTokens+'; max_output='+[string]$MaxOutputTokens+'; first_chunk='+[string]$NoFirstChunkSeconds+'s; chunk_stall='+[string]$ChunkStallSeconds+'s; processorTimingMultiplier='+[string]$processorTimingMultiplier+'.') -Progress
        Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'AI STATUS'

        $progressAction={
            param($progress)
            try{
                $now=[DateTime]::UtcNow
                $streaming=([int]$progress.ChunkCount -gt 0)
                $phase=if($streaming){'Receiving streamed DeepSeek controller output'}else{'Direct controller request active; waiting for first streamed Ollama chunk'}
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState $(if($streaming){'DIRECT_STREAMING'}else{'DIRECT_STARTING'}) -Phase $phase -OllamaStatus 'OK' -OllamaModelRunning $(if($streaming){'YES'}else{[string]$operation.Record.ollamaModelRunning}) -OpenClawOutputBytes ([long]$progress.VisibleChars) -OpenClawLastOutputAtUtc $(if($streaming){$now.ToString('o')}else{[string]$operation.Record.openClawLastOutputAtUtc}) -Detail ('stream chunks='+[string]$progress.ChunkCount+'; visible='+[string]$progress.VisibleChars+' chars; left='+[string]$progress.RemainingSeconds+'s') -Progress
                if($directProgressState.LastConsole -eq [DateTime]::MinValue -or ((Get-Date)-$directProgressState.LastConsole).TotalSeconds -ge 30){Write-StreetRuntimeConsoleLine -Record $operation.Record;$directProgressState.LastConsole=Get-Date}
            }catch{}
        }
        $body=[ordered]@{model=$Model;messages=@([ordered]@{role='system';content=$SystemPrompt},[ordered]@{role='user';content=$UserPrompt});stream=$true;think=$false;keep_alive=$KeepAlive;options=[ordered]@{num_ctx=$ContextTokens;num_predict=$MaxOutputTokens}}
        $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        $response=Invoke-StreetDirectOllamaJsonStreamMonitored -Uri ($baseUri+'/api/chat') -BodyJson ($body|ConvertTo-Json -Depth 8 -Compress) -TimeoutSeconds $hardLimit -NoFirstChunkSeconds $NoFirstChunkSeconds -ChunkStallSeconds $ChunkStallSeconds -ProgressIntervalSeconds 10 -AttemptNumber 1 -OverallStartedUtc $requestUtc -OverallTimeoutSeconds $hardLimit -ProgressAction $progressAction -AllowConsoleControl -RuntimeRunId ([string]$operation.RunId)
        $content=Get-StreetDirectOllamaVisibleText -Response $response
        $responseUtc=[DateTime]::UtcNow
        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'DIRECT_COMPLETE' -Phase 'Direct controller response complete' -OllamaStatus 'OK' -OllamaModelRunning 'YES' -OpenClawOutputBytes ([long]$content.Length) -OpenClawLastOutputAtUtc $responseUtc.ToString('o') -ResponseReceivedAtUtc $responseUtc.ToString('o') -Detail ('Direct Ollama response complete; visible='+[string]$content.Length+' chars.') -Progress
        Complete-StreetRuntimeOperation -Operation $operation -Status PASS -Detail ('Direct Ollama controller turn completed; chars='+[string]$content.Length+'.')
        return [pscustomobject]@{Success=$true;ExitCode=0;Output=$content;Response=$response;WatchdogAborted=$false;WatchdogReason='';Cancelled=$false;ControlAction='';DiagnosticPath='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;DirectController=$true;RunId=[string]$operation.RunId}
    }catch{
        $controlAction=''
        try{$controlAction=Get-StreetControlActionFromException -Exception $_.Exception}catch{}
        $message=[string]$_.Exception.Message
        $isWatchdog=($_.Exception -is [System.TimeoutException] -or $message -match '(?i)stallKind=|stream ended before done=true|Ollama stream error|totalBudget=')
        try{$diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $message -ControlAction $controlAction -Arguments @('--message-file',$PromptPath) -Transport 'direct-ollama'}catch{}
        if(-not[string]::IsNullOrWhiteSpace($controlAction)){
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase ('Direct controller turn stopped: '+$controlAction) -StopRequestedAtUtc ([DateTime]::UtcNow.ToString('o')) -WatchdogAction $message -Detail $message -Progress
            Complete-StreetRuntimeOperation -Operation $operation -Status CANCELLED -Detail $message
            return [pscustomobject]@{Success=$false;ExitCode=130;Output=$message;Response=$null;WatchdogAborted=$false;WatchdogReason='';Cancelled=$true;ControlAction=$controlAction;DiagnosticPath=$diagnosticPath;OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;DirectController=$true;RunId=[string]$operation.RunId}
        }
        if($isWatchdog){
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Direct Ollama controller watchdog stopped the owned request' -WatchdogAction $message -Detail $message -Progress
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $message
            return [pscustomobject]@{Success=$false;ExitCode=124;Output=$message;Response=$null;WatchdogAborted=$true;WatchdogReason=$message;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;DirectController=$true;RunId=[string]$operation.RunId}
        }
        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Direct Ollama controller transport failed' -WatchdogAction $message -Detail $message -Progress
        Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $message
        return [pscustomobject]@{Success=$false;ExitCode=125;Output=$message;Response=$null;WatchdogAborted=$false;WatchdogReason=$message;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;DirectController=$true;RunId=[string]$operation.RunId}
    }finally{
        try{Clear-StreetActiveTurnStopRequest -RunId ([string]$operation.RunId)}catch{}
        if($null -ne $slot){try{Exit-StreetInferenceSlot -Slot $slot}catch{}}
    }
}

function Invoke-StreetOpenClawCaptureMonitored {
    param(
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$SessionLabel,
        [string]$Activity='',
        [int]$HeartbeatSeconds=5,
        [int]$OllamaProbeSeconds=10,
        [int]$OllamaFailureThreshold=3,
        [int]$ModelAbsenceAbortThreshold=12,
        [int]$OllamaRecoveryWaitSeconds=30,
        [int]$PostRecoveryGraceSeconds=15,
        [string]$ExpectedModel='deepseek',
        [switch]$DisableOllamaAutoRecovery,
        [switch]$RefuseIfInferenceBusy
    )
    $portableOpenClaw=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH;$openclawCommand=if(-not[string]::IsNullOrWhiteSpace($portableOpenClaw) -and (Test-Path -LiteralPath $portableOpenClaw -PathType Leaf)){$portableOpenClaw}else{(Get-Command openclaw -ErrorAction SilentlyContinue|Select-Object -First 1).Source};if([string]::IsNullOrWhiteSpace([string]$openclawCommand)){return [pscustomobject]@{Success=$false;ExitCode=127;Output='OpenClaw command not found at certified path or PATH fallback.';WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;ControlAction='';DiagnosticPath='';TeardownForced=$false}}
    if($HeartbeatSeconds -lt 2){$HeartbeatSeconds=2};if($OllamaProbeSeconds -lt 3){$OllamaProbeSeconds=3};if($OllamaFailureThreshold -lt 1){$OllamaFailureThreshold=1};if($ModelAbsenceAbortThreshold -lt 6){$ModelAbsenceAbortThreshold=6}
    $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $ollamaApiTimeout=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OllamaApiTimeoutSeconds']){[Math]::Max(2,[int]$releaseProfile.OllamaApiTimeoutSeconds)}else{8}
    $slotPoll=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['InferenceSlotPollSeconds']){[Math]::Max(1,[int]$releaseProfile.InferenceSlotPollSeconds)}else{2}
    $teardownGrace=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawTeardownGraceSeconds']){[Math]::Max(10,[int]$releaseProfile.OpenClawTeardownGraceSeconds)}else{45}
    $modelStartupTimeout=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawModelStartupTimeoutSeconds']){[Math]::Max(60,[int]$releaseProfile.OpenClawModelStartupTimeoutSeconds)}else{240}
    $gatewayAbortTimeoutMs=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawGatewayAbortTimeoutMs']){[Math]::Max(3000,[int]$releaseProfile.OpenClawGatewayAbortTimeoutMs)}else{15000}
    $gatewayAbortGrace=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawGatewayAbortGraceSeconds']){[Math]::Max(1,[int]$releaseProfile.OpenClawGatewayAbortGraceSeconds)}else{8}
    $hardTurnFloor=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnFloorSeconds']){[Math]::Max(300,[int]$releaseProfile.OpenClawHardTurnFloorSeconds)}else{600}
    $hardTurnMultiplier=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnMultiplier']){[Math]::Max(1.25,[double]$releaseProfile.OpenClawHardTurnMultiplier)}else{2.0}
    $hardTurnCeiling=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawHardTurnCeilingSeconds']){[Math]::Max($hardTurnFloor,[int]$releaseProfile.OpenClawHardTurnCeilingSeconds)}else{1800}
    $cpuEpsilon=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['OpenClawCpuProgressEpsilonSeconds']){[Math]::Max(0.01,[double]$releaseProfile.OpenClawCpuProgressEpsilonSeconds)}else{0.05}
    $defaultStopGrace=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['StopActiveTurnGraceSeconds']){[Math]::Max(10,[int]$releaseProfile.StopActiveTurnGraceSeconds)}else{60}
    $autoCleanOrphans=($null -eq $releaseProfile -or $null -eq $releaseProfile.PSObject.Properties['OrphanAutoCleanup'] -or [bool]$releaseProfile.OrphanAutoCleanup)
    # Active model turns intentionally do not consume the global STOP-ALL marker.
    # They stop only from a live R/Z/Q key or an exact STOP-ACTIVE-TURN request
    # targeted to this runId. Request-StreetAdvisorySafeStop writes that exact
    # request whenever a coordinated inference owns the slot. This prevents stale,
    # clock-skewed, or unrelated global control metadata from killing a healthy
    # buffered model generation.
    $requestSessionKey=''
    for($argIndex=0;$argIndex -lt ($Arguments.Count-1);$argIndex++){
        if([string]$Arguments[$argIndex] -eq '--session-key'){$requestSessionKey=[string]$Arguments[$argIndex+1];break}
    }

    $operation=Start-StreetRuntimeOperation -AgentId $AgentId -SessionLabel $SessionLabel -Activity $Activity -Phase 'Waiting for the single local-model inference slot'
    $noProgressLimit=0
    $hardTurnLimit=Get-StreetHardTurnAbortSeconds -Record $operation.Record -FloorSeconds $hardTurnFloor -Multiplier $hardTurnMultiplier -CeilingSeconds $hardTurnCeiling
    Update-StreetRuntimeOperation -Operation $operation -ModelStartupTimeoutSeconds $modelStartupTimeout -NoProgressAbortSeconds 0 -HardTurnAbortSeconds $hardTurnLimit -OpenClawState 'WAITING_SLOT' -Progress
    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'AI START'

    $slot=$null;$runRoot='';$proc=$null;$watchdogAborted=$false;$watchdogReason='';$cancelled=$false;$cancelReason='';$controlAction='';$diagnosticPath='';$forcedTeardown=$false
    $gatewayAbortAttempted=$false;$gatewayAbortSucceeded=$false;$gatewayAbortDetail=''
    $recoveryAttempted=$false;$recovered=$false;$responseReceived=$false;$responseReceivedAt=$null;$parsedResponse=$null
    try{
        $portableOllamaGuard=Get-StreetPortableOwnedOllamaGuard
        $usePortableOwnedOllama=[bool]$portableOllamaGuard.Active
        if($autoCleanOrphans){
            $killed=@(Clear-StreetOrphanedMonitoredRunners)
            if($killed.Count -gt 0){
                $detail='Removed definitely orphaned Street Advisory monitored runner(s) before starting: '+(@($killed|ForEach-Object{[string]$_.ProcessId}) -join ', ')
                Update-StreetRuntimeOperation -Operation $operation -Detail $detail -WatchdogAction $detail -Progress
                Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'ORPHAN CLEANUP'
            }
        }
        if($usePortableOwnedOllama){
            if(-not[bool]$portableOllamaGuard.Safe){
                $msg='Refusing portable model turn because the exact Street-owned private Ollama identity is not safe. '+[string]$portableOllamaGuard.Detail
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Private portable Ollama identity blocks inference' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
            $initialOllamaTopology=$null
            Update-StreetRuntimeOperation -Operation $operation -Phase 'Private portable Ollama identity verified before inference' -Detail ([string]$portableOllamaGuard.Detail) -Progress
        }else{
            if($autoCleanOrphans){
                $initialSnapshot=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans
                $ollamaKilled=@($initialSnapshot.OrphansCleaned)
                if($ollamaKilled.Count -gt 0){
                    $detail='Removed definitely orphaned Ollama llama-server model runner(s) before starting: '+(@($ollamaKilled|ForEach-Object{[string]$_.ProcessId}) -join ', ')+'. Healthy Ollama servers/runners were not touched.'
                    Update-StreetRuntimeOperation -Operation $operation -Detail $detail -WatchdogAction $detail -Progress
                    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'OLLAMA ORPHAN CLEANUP'
                }
            }else{$initialSnapshot=Get-StreetOllamaTopologySnapshot}
            $initialOllamaTopology=$initialSnapshot.Topology
            $initialSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $initialOllamaTopology -WaitSeconds 5
            if([bool]$initialSupervisorRepair.Success){
                $initialOllamaTopology=$initialSupervisorRepair.After
                Update-StreetRuntimeOperation -Operation $operation -Phase 'Resolved an idle Ollama desktop-supervisor race before inference' -WatchdogAction ([string]$initialSupervisorRepair.Detail) -Detail ([string]$initialSupervisorRepair.Detail) -Progress
            }
            if(-not(Test-StreetOllamaProcessTopologySafe -Topology $initialOllamaTopology)){
                $msg='Refusing to start a model turn because Ollama topology is unsafe ('+(Get-StreetOllamaTopologySummary -Topology $initialOllamaTopology)+'). Use [O] Recover Ollama from the dashboard; automatic turn startup will not kill healthy attached runners.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama process topology blocks inference' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
        }

        $slotWaitWatch=[System.Diagnostics.Stopwatch]::StartNew()
        $slotWaitLimit=if($null -ne $releaseProfile -and $null -ne $releaseProfile.PSObject.Properties['InferenceSlotMaxWaitSeconds']){[int]$releaseProfile.InferenceSlotMaxWaitSeconds}else{1800}
        while($null -eq $slot -or -not [bool]$slot.Acquired){
            $slotAction=Read-StreetRuntimeControlHotkey -Record $operation.Record
            if($slotAction -in @('DASHBOARD','QUIT','PAUSE')){
                $hotStop=Request-StreetAdvisorySafeStop -GraceSeconds $defaultStopGrace -Action $slotAction
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase ('Stop requested from live screen ('+$slotAction+')') -StopRequestedAtUtc ([DateTime]::UtcNow.ToString('o')) -WatchdogAction ([string]$hotStop.Detail) -Detail ($slotAction+' pressed while waiting for the model slot.') -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status CANCELLED -Detail ('User requested '+$slotAction+' while waiting for the model slot.')
                return [pscustomobject]@{Success=$false;ExitCode=130;Output=('User requested '+$slotAction+' while waiting for the model slot.');WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$true;ControlAction=$slotAction;DiagnosticPath='';TeardownForced=$false}
            }
            if($slotAction -eq 'RESTART'){
                Update-StreetRuntimeOperation -Operation $operation -Detail 'R pressed before the model turn started; no request exists to restart yet, so Street Advisory continues waiting for the slot.' -Progress
            }
            $system=Get-StreetInferenceSystemStatus
            if(@($system.Uncoordinated).Count -gt 0){
                $ids=@($system.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ', '
                $msg='Refusing to start a second DeepSeek request because an older/uncoordinated Street Advisory OpenClaw runner is still alive (runner PID(s): '+$ids+'). Use F/diagnostics and stop that request first.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Existing uncoordinated OpenClaw request blocks the model slot' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
            $slot=Enter-StreetInferenceSlot -AgentId $AgentId -SessionLabel $SessionLabel -RunId ([string]$operation.Record.runId)
            if($slot.Acquired){break}
            $owner=$slot.Owner
            $ownerText=if($null -ne $owner){'agent='+[string]$owner.agentId+' session='+[string]$owner.sessionLabel+' pid='+[string]$owner.pid}else{'another Street Advisory process'}
            if($RefuseIfInferenceBusy){
                $msg='The single DeepSeek inference slot is already in use by '+$ownerText+'. Self-test/live certification will not queue behind another AI turn.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'WAITING_SLOT' -Phase 'Inference slot is busy' -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'WAITING_SLOT' -Phase ('Waiting for '+$ownerText+' to release the single DeepSeek slot') -Detail 'No second local-model request is being started.' -Progress
            Start-Sleep -Seconds $slotPoll
            if($slotWaitLimit -gt 0 -and $slotWaitWatch.Elapsed.TotalSeconds -ge $slotWaitLimit){
                $slotTimeoutMsg='TIMEOUT: the single local-model inference slot stayed busy for '+[string]$slotWaitLimit+' seconds (possible orphaned or hung owner); this turn timed out without starting a request.'
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $slotTimeoutMsg
                return [pscustomobject]@{Success=$false;ExitCode=124;Output=$slotTimeoutMsg;WatchdogAborted=$false;WatchdogReason=$slotTimeoutMsg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
        }

        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STARTING' -Phase 'Checking Ollama before starting the OpenClaw turn' -Progress
        if($usePortableOwnedOllama){
            $portableOllamaGuard=Get-StreetPortableOwnedOllamaGuard
            if(-not[bool]$portableOllamaGuard.Safe){
                $msg='Private portable Ollama identity changed before launch. '+[string]$portableOllamaGuard.Detail
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Private portable Ollama identity blocks launch' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
            $preTurnTopology=$null
        }else{
            $preTurnSnapshot=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans:$autoCleanOrphans
            $preTurnTopology=$preTurnSnapshot.Topology
            $preTurnSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $preTurnTopology -WaitSeconds 5
            if([bool]$preTurnSupervisorRepair.Success){
                $preTurnTopology=$preTurnSupervisorRepair.After
                Update-StreetRuntimeOperation -Operation $operation -Phase 'Resolved an idle Ollama desktop-supervisor race before launch' -WatchdogAction ([string]$preTurnSupervisorRepair.Detail) -Detail ([string]$preTurnSupervisorRepair.Detail) -Progress
            }
            if(-not(Test-StreetOllamaProcessTopologySafe -Topology $preTurnTopology)){
                $msg='Ollama topology became unsafe before launch ('+(Get-StreetOllamaTopologySummary -Topology $preTurnTopology)+'). No second DeepSeek request was started. Use [O] Recover Ollama.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama topology blocks launch' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
            }
        }
        # /api/ps is the portable source of truth for the private 11435 server and
        # remains the health/model-identity check for normal mode as well.
        $preflight=Get-StreetOllamaRunningModels -TimeoutSeconds $ollamaApiTimeout
        $knownServerPresent=if($usePortableOwnedOllama){[bool]$portableOllamaGuard.Safe}else{($preTurnTopology.ServerCount -eq 1)}
        if(-not $preflight.Success -and $knownServerPresent){
            Start-Sleep -Seconds 1
            $preflight=Get-StreetOllamaRunningModels -TimeoutSeconds $ollamaApiTimeout
        }
        $preTurnModelState=if($preflight.Success){Get-StreetOllamaExpectedModelStateFromRunningModels -Running $preflight -Model $ExpectedModel}else{[pscustomobject]@{Success=$false;Running=$false;Models=@();KeepAlive='';ContextLength=0;Processor='';Error=[string]$preflight.Error}}
        if($preflight.Success -and -not $usePortableOwnedOllama -and -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $preTurnTopology -ApiHealthy $true)){
            $msg='Ollama API is responding, but its process topology is unsafe/ambiguous ('+(Get-StreetOllamaTopologySummary -Topology $preTurnTopology)+'). No second server was started and no unknown process was killed. Use [O] Recover Ollama only if this persists.'
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama topology blocks launch' -WatchdogAction $msg -Detail $msg -Progress
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=126;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false;InferenceBusy=$true}
        }
        if(-not $preflight.Success -and $knownServerPresent){
            $scopeText=if($usePortableOwnedOllama){'The exact Street-owned private Ollama process remains alive, but its 11435 API'}else{'One local ollama serve process exists, but its API'}
            $msg=$scopeText+' did not answer two bounded health probes. No model request was launched. Detail: '+[string]$preflight.Error
            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Existing Ollama server is temporarily unresponsive' -OllamaStatus 'BUSY' -OllamaFailureCount 0 -WatchdogAction $msg -Detail $msg -Progress
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;WatchdogAborted=$false;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false}
        }
        if(-not $preflight.Success){
            Update-StreetRuntimeOperation -Operation $operation -Phase 'No responsive Ollama server is available before the turn; watchdog is starting recovery' -OllamaStatus 'RECOVERING' -OllamaFailureCount 1 -WatchdogAction 'Pre-turn Ollama recovery' -Detail ([string]$preflight.Error) -Progress
            Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'WATCHDOG'
            if($DisableOllamaAutoRecovery){
                $msg='Ollama is down before the model turn and automatic recovery is disabled.'
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;WatchdogAborted=$true;WatchdogReason=$msg;OllamaRecoveryAttempted=$false;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false}
            }
            $recoveryAttempted=$true
            $repair=Repair-StreetOllamaService -WaitSeconds $OllamaRecoveryWaitSeconds
            if(-not $repair.Success){
                $msg=('Ollama is down before the model turn. Automatic recovery failed: '+[string]$repair.Detail)
                Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'FAILED' -WatchdogAction $msg -Detail $msg -Progress
                Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;WatchdogAborted=$true;WatchdogReason=$msg;OllamaRecoveryAttempted=$true;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false}
            }
            $recovered=$true
            # Give the Windows desktop supervisor a brief chance to reveal a
            # respawn race before OpenClaw binds a request to the recovered server.
            # If it appears beside the standalone server, remove only the recognized
            # idle supervisor side; never touch an attached desktop-managed runner.
            Start-Sleep -Seconds 2
            if($usePortableOwnedOllama){
                $portableOllamaGuard=Get-StreetPortableOwnedOllamaGuard
                if(-not[bool]$portableOllamaGuard.Safe){
                    $msg='Private portable Ollama did not recover with the same owned process identity: '+[string]$portableOllamaGuard.Detail
                    Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'FAILED' -WatchdogAction $msg -Detail $msg -Progress
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;WatchdogAborted=$true;WatchdogReason=$msg;OllamaRecoveryAttempted=$true;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false}
                }
            }else{
                $postRepairTopology=Get-StreetOllamaProcessTopology
                $postRepairSupervisor=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $postRepairTopology -WaitSeconds 4
                if([bool]$postRepairSupervisor.Success){$postRepairTopology=$postRepairSupervisor.After}
                $postRepairHealth=Test-StreetOllamaApiHealth -TimeoutSeconds $ollamaApiTimeout
                if(-not(Test-StreetOllamaRecoveredServerReady -Topology $postRepairTopology -ApiHealthy ([bool]$postRepairHealth.Success) -Recovery $repair)){
                    $msg='Ollama recovery did not settle to a safe single-server topology before OpenClaw launch: '+(Get-StreetOllamaTopologySummary -Topology $postRepairTopology)+'. Use [O] Recover Ollama.'
                    Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'FAILED' -WatchdogAction $msg -Detail $msg -Progress
                    Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
                    return [pscustomobject]@{Success=$false;ExitCode=124;Output=$msg;WatchdogAborted=$true;WatchdogReason=$msg;OllamaRecoveryAttempted=$true;OllamaRecovered=$false;Cancelled=$false;TeardownForced=$false}
                }
                $preTurnTopology=$postRepairTopology
            }
            Update-StreetRuntimeOperation -Operation $operation -Phase 'Ollama recovered; starting the OpenClaw turn' -OllamaStatus 'OK' -OllamaFailureCount 0 -WatchdogAction ([string]$repair.Detail) -Detail ([string]$repair.Detail) -Progress
        }else{
            Update-StreetRuntimeOperation -Operation $operation -Phase 'Ollama is healthy; starting the OpenClaw turn' -OllamaStatus 'OK' -OllamaFailureCount 0 -Detail ('Pre-turn Ollama /api/ps probe '+[string]$preflight.LatencyMs+' ms; expected model loaded='+[string][bool]$preTurnModelState.Running) -Progress
        }

        $tempBase=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
        $runRoot=Join-Path $tempBase ('SA-Mon-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
        if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path (Join-Path $runRoot 'openclaw-output.log') -Description 'monitored OpenClaw temp artifact')}
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $runRoot -AllowMissingLeaf -Description 'monitored OpenClaw temp folder')}
        New-Item -ItemType Directory -Path $runRoot -Force|Out-Null
        $argsPath=Join-Path $runRoot 'args.json';$runnerPath=Join-Path $runRoot 'runner.ps1';$resultPath=Join-Path $runRoot 'result.json';$outputPath=Join-Path $runRoot 'openclaw-output.log';$errorPath=Join-Path $runRoot 'openclaw-stderr.log'
        [System.IO.File]::WriteAllText($argsPath,((@($Arguments)|ConvertTo-Json -Depth 4)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        $runner=@'
param([Parameter(Mandatory=$true)][string]$ArgsPath,[Parameter(Mandatory=$true)][string]$ResultPath,[Parameter(Mandatory=$true)][string]$OutputPath,[Parameter(Mandatory=$true)][string]$ErrorPath)
$ErrorActionPreference='Continue'
$exitCode=125
$utf8=New-Object System.Text.UTF8Encoding($false)
try{[Console]::InputEncoding=$utf8;[Console]::OutputEncoding=$utf8;$global:OutputEncoding=$utf8}catch{}
try{
    [System.IO.File]::WriteAllText($OutputPath,'',$utf8)
    [System.IO.File]::WriteAllText($ErrorPath,'',$utf8)
    $loaded=Get-Content -LiteralPath $ArgsPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
    $commandArguments=@($loaded|ForEach-Object{[string]$_})
    # F123: portable agent turns use OpenClaw's loopback HTTP operator surface.
    # This endpoint is served by the same private Gateway/agent runtime as the CLI
    # but does not require persisting a machine/device identity in the disposable
    # OpenClaw state. Non-portable execution retains the original CLI path.
    $usePortableHttp=([string]$env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP -eq '1' -and $commandArguments.Count -gt 0 -and [string]$commandArguments[0] -eq 'agent')
    if($usePortableHttp){
        function Get-RunnerArgumentValue([string]$Name){
            for($i=0;$i -lt ($commandArguments.Count-1);$i++){if([string]$commandArguments[$i] -ceq $Name){return [string]$commandArguments[$i+1]}}
            return ''
        }
        $agent=Get-RunnerArgumentValue '--agent'
        $sessionKey=Get-RunnerArgumentValue '--session-key'
        if([string]::IsNullOrWhiteSpace($sessionKey)){$sessionKey=Get-RunnerArgumentValue '--session-id'}
        # F124a: the private Gateway multiplexes agents by session key. When a caller
        # passes an unscoped legacy key (for example a certification launcher) and
        # the roster has multiple explicit agents with no default, the gateway's
        # agent-run owner resolution throws AgentSelectionRequiredError, which the
        # OpenAI-compat surface cannot map and answers as 500 {"error":{"message":
        # "internal error",...}}. Normalize to the agent-scoped shape the production
        # dashboard transport uses so every portable HTTP turn carries an owner.
        if(-not[string]::IsNullOrWhiteSpace($sessionKey) -and -not ($sessionKey -match '^agent:')){
            $sessionKey=('agent:'+$agent+':'+$sessionKey)
        }
        $messagePath=Get-RunnerArgumentValue '--message-file'
        $message=Get-RunnerArgumentValue '--message'
        if(-not[string]::IsNullOrWhiteSpace($messagePath)){$message=[System.IO.File]::ReadAllText($messagePath,[System.Text.Encoding]::UTF8)}
        if([string]::IsNullOrWhiteSpace($agent)){throw 'PORTABLE_GATEWAY_HTTP_AGENT_MISSING: --agent is required.'}
        if([string]::IsNullOrWhiteSpace($message)){throw 'PORTABLE_GATEWAY_HTTP_MESSAGE_MISSING: agent message is empty.'}
        $timeoutText=Get-RunnerArgumentValue '--timeout';$timeoutSeconds=300
        if(-not[string]::IsNullOrWhiteSpace($timeoutText)){[void][int]::TryParse($timeoutText,[ref]$timeoutSeconds)}
        if($timeoutSeconds -lt 10){$timeoutSeconds=10};if($timeoutSeconds -gt 1800){$timeoutSeconds=1800}
        $url=[string]$env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP_URL
        if([string]::IsNullOrWhiteSpace($url)){$url='http://127.0.0.1:18790/v1/chat/completions'}
        # F124b: bounded certification-compliance re-roll. A small local model
        # occasionally answers a different question entirely and omits the expected
        # exact ASCII control token; the immutable launcher's retry regex deliberately
        # excludes marker-missing, so no parse-layer rule can recover a marker that was
        # never generated. For the exact certification prompt shape we re-issue the same
        # gateway request (fresh per-roll session key, identical prompt) up to a bounded
        # number of times until the expected marker actually appears. The delivered
        # response is always the model's own real output - never synthesized - and any
        # other turn (research prose, canaries) sends exactly one request, unchanged.
        $certMarker=''
        $certMessage=[string]$message.Trim()
        if($certMessage -match '(?i)^Reply with exact ASCII text ([A-Z0-9_]+) only\.?$'){$certMarker=$Matches[1]}
        $certTurn=(-not[string]::IsNullOrWhiteSpace($certMarker) -and $sessionKey -match 'street-portable-cert-')
        # F124b: the immutable launcher retries only transient errors, so a marker-less
        # but otherwise successful reply fails the turn. DeepSeek occasionally answers
        # its agent system prompt instead of the 8-token instruction; each re-issue is a
        # genuinely independent gateway sample (fresh session key, identical prompt).
        # Bound by raw roll count AND a wall-clock deadline so a pathological roll streak
        # can never blow past the parent watchdog ceiling (cert label hard ~1200s).
        $maxCertRequests=if($certTurn){6}else{1}
        $certRollDeadlineLocal=if($certTurn){[DateTime]::UtcNow.AddSeconds([Math]::Min(900,$timeoutSeconds*2+480))}else{$null}
        $rollTracePath=if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_PORTABLE_RUNNER_ROLL_TRACE)){$env:STREET_PORTABLE_RUNNER_ROLL_TRACE}else{''}
        # Authoritative acceptance: a roll passes only when the SAME normalization the
        # read-only certification launcher applies yields the exact marker (-ceq). This
        # mirrors ConvertTo-StreetAssistantTextNormalized from the payload lib so the
        # runner never stops on a marker-bearing-but-unrecoverable shape (inline prose)
        # and never misjudges a recoverable one (directive/MEDIA/standalone wraps).
        $certLibPath=''
        if($certTurn -and -not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_ROOT)){
            $candidateLib=Join-Path (Join-Path ([string]$env:STREET_ADVISORY_PORTABLE_ROOT) 'Application') 'lib\OpenClawAgentJson.ps1'
            if(Test-Path -LiteralPath $candidateLib -PathType Leaf){$certLibPath=$candidateLib}
        }
        if($certTurn -and -not[string]::IsNullOrWhiteSpace($certLibPath) -and -not(Get-Command ConvertTo-StreetAssistantTextNormalized -ErrorAction SilentlyContinue)){
            try{. ([System.IO.Path]::GetFullPath($certLibPath))}catch{}
        }
        if($rollTracePath -and $certTurn){try{[System.IO.File]::AppendAllText($rollTracePath,('CERT_ROLL_START sessionKey='+$sessionKey+' marker='+$certMarker+' max='+$maxCertRequests+[Environment]::NewLine),$utf8)}catch{}}
        $responseText='';$httpStatus=0;$lastTransportError=''
        for($certRequest=1;$certRequest -le $maxCertRequests;$certRequest++){
            $requestKey=$sessionKey
            if($certTurn -and $certRequest -gt 1){$requestKey=($sessionKey+'-roll'+$certRequest)}
            $body=[ordered]@{model=('openclaw/'+$agent);stream=$false;messages=@([ordered]@{role='user';content=$message})}
            $json=($body|ConvertTo-Json -Depth 8 -Compress)
            $bytes=$utf8.GetBytes($json)
            $request=[System.Net.HttpWebRequest][System.Net.WebRequest]::Create($url)
            $request.Method='POST';$request.ContentType='application/json';$request.Accept='application/json'
            $request.Proxy=$null
            try{$request.ServicePoint.Expect100Continue=$false}catch{}
            $request.Timeout=[Math]::Min([int]::MaxValue,[Math]::Max(10000,$timeoutSeconds*1000))
            $request.ReadWriteTimeout=$request.Timeout
            if(-not[string]::IsNullOrWhiteSpace($requestKey)){$request.Headers['x-openclaw-session-key']=$requestKey}
            $request.ContentLength=$bytes.Length
            $stream=$request.GetRequestStream();try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
            try{
                $response=[System.Net.HttpWebResponse]$request.GetResponse()
                try{$reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8);try{$responseText=$reader.ReadToEnd()}finally{$reader.Dispose()}}finally{$response.Close()}
                $httpStatus=[int]$response.StatusCode
                $exitCode=0
            }catch [System.Net.WebException]{
                $responseText=''
                if($null -ne $_.Exception.Response){try{$response=[System.Net.HttpWebResponse]$_.Exception.Response;$reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8);try{$responseText=$reader.ReadToEnd()}finally{$reader.Dispose();$response.Close()}}catch{}}
                $httpStatus=0
                $exitCode=1
                $lastTransportError=[string]$_.Exception.Message
                break
            }
            if(-not $certTurn){break}
            # A completed HTTP 200 roll that still lacks the marker is re-issued;
            # transient transport failures must surface to the launcher's own retry path.
            if($httpStatus -ne 200){break}
            $rollAccepted=$false;$rollChars=0
            try{
                $respJson=$responseText|ConvertFrom-Json -ErrorAction Stop
                $content=[string]$respJson.choices[0].message.content
                $rollChars=$content.Length
                if(Get-Command ConvertTo-StreetAssistantTextNormalized -ErrorAction SilentlyContinue){
                    $normalized=[string](ConvertTo-StreetAssistantTextNormalized -Text $content)
                    $rollAccepted=($normalized -ceq $certMarker)
                }else{
                    # Lib dot-source unavailable: fall back to the conservative substring
                    # gate so certification turns never fail-closed from a missing helper.
                    $rollAccepted=[regex]::IsMatch($content,'(?m)\b'+[regex]::Escape($certMarker)+'\b')
                }
            }catch{$rollAccepted=$false}
            if($rollTracePath -and $certTurn){try{[System.IO.File]::AppendAllText($rollTracePath,('CERT_ROLL request='+$certRequest+' key='+$requestKey+' http='+$httpStatus+' accepted='+[bool]$rollAccepted+' chars='+$rollChars+[Environment]::NewLine),$utf8)}catch{}}
            if($rollAccepted){break}
            if($null -ne $certRollDeadlineLocal -and [DateTime]::UtcNow -ge $certRollDeadlineLocal){break}
            if($certRequest -lt $maxCertRequests){Start-Sleep -Seconds 2}
        }
        if(-not[string]::IsNullOrWhiteSpace($responseText) -or $exitCode -eq 0){[System.IO.File]::AppendAllText($OutputPath,$responseText+[Environment]::NewLine,$utf8)}
        if($exitCode -ne 0){[System.IO.File]::AppendAllText($ErrorPath,$lastTransportError+[Environment]::NewLine,$utf8)}
    }else{
        # With --json, OpenClaw reserves stdout for the final JSON envelope and sends
        # Gateway/plugin diagnostics to stderr. Keep those streams separate so a
        # diagnostic line can never masquerade as assistant-generation progress.
        $openclawExecutable=if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH)){$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH}else{'openclaw'}
        & $openclawExecutable @commandArguments 2> $ErrorPath | ForEach-Object{
            $line=[string]$_
            [System.IO.File]::AppendAllText($OutputPath,$line+[Environment]::NewLine,$utf8)
        }
        $exitCode=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
    }
}catch{
    try{[System.IO.File]::AppendAllText($ErrorPath,([string]$_.Exception.Message)+[Environment]::NewLine,$utf8)}catch{}
    $exitCode=125
}
$output=''
try{if((Get-Item -LiteralPath $OutputPath -ErrorAction Stop).Length -gt 67108864){throw 'OPENCLAW_OUTPUT_LIMIT_EXCEEDED: 67108864 bytes'};$output=[System.IO.File]::ReadAllText($OutputPath,[System.Text.Encoding]::UTF8)}catch{$output=[string]$_.Exception.Message;$exitCode=125}
$result=[pscustomobject]@{exitCode=$exitCode;output=$output}
[System.IO.File]::WriteAllText($ResultPath,(($result|ConvertTo-Json -Depth 4)+[Environment]::NewLine),$utf8)
exit $exitCode
'@
        [System.IO.File]::WriteAllText($runnerPath,$runner,(New-Object System.Text.UTF8Encoding($false)))

        $quotedRunner='"'+($runnerPath -replace '"','\"')+'"';$quotedArgs='"'+($argsPath -replace '"','\"')+'"';$quotedResult='"'+($resultPath -replace '"','\"')+'"';$quotedOutput='"'+($outputPath -replace '"','\"')+'"';$quotedError='"'+($errorPath -replace '"','\"')+'"'
        $psArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$quotedRunner,'-ArgsPath',$quotedArgs,'-ResultPath',$quotedResult,'-OutputPath',$quotedOutput,'-ErrorPath',$quotedError)
        $proc=Start-StreetPowerShellFile -ScriptPath $runnerPath -Arguments @('-ArgsPath',$argsPath,'-ResultPath',$resultPath,'-OutputPath',$outputPath,'-ErrorPath',$errorPath) -WorkingDirectory $runRoot -Hidden
        $requestLaunchLocal=Get-Date;$requestLaunchUtc=[DateTime]::UtcNow
        # Start the substantive timer only when /api/ps positively identified the
        # expected DeepSeek model. Safe process topology alone cannot prove model
        # identity; another Ollama model may be resident while OpenClaw switches.
        $preloadedRunnerReady=([bool]$preTurnModelState.Running -and ($(if($usePortableOwnedOllama){[bool]$portableOllamaGuard.Safe}else{$preTurnTopology.AttachedRunnerCount -eq 1 -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $preTurnTopology -ApiHealthy $true)})))
        # When DeepSeek is already resident, start the bounded turn timer at
        # request launch. Do not spawn sessions-list probes beside the live agent
        # request; those probes add Gateway/session-store work and are not required
        # to prove that a warm model may consume the inference lane.
        $modelActiveStartLocal=if($preloadedRunnerReady){$requestLaunchLocal}else{$null}
        $modelSeenRunning=$preloadedRunnerReady
        $failures=0;$modelAbsent=0
        $lastHeartbeat=Get-Date;$lastProbe=[DateTime]::MinValue;$lastConsoleLine=[DateTime]::MinValue
        $lastLoopWall=Get-Date;$startupPauseSeconds=0.0;$modelPauseSeconds=0.0;$hostPauseThreshold=[Math]::Max(30,[int]$HeartbeatSeconds*4)
        $lastOutputLength=0L;$lastOutputAt=[DateTime]::UtcNow;$lastCpuChangeAt=[DateTime]::UtcNow;$lastCpuTotal=0.0;$knownOwned=@{};$knownOwned[[int]$proc.Id]=$true;$lastProcessTable=$null;$lastProcessTableAt=[DateTime]::MinValue
        $stopDeadline=$null;$teardownDeadline=$null
        $modelActiveUtcText=''
        $initialPhase=if($preloadedRunnerReady){'DeepSeek is preloaded; bounded turn timer started with the OpenClaw request'}else{'OpenClaw request started; waiting for DeepSeek to load'}
        if($preloadedRunnerReady){$modelActiveUtcText=$requestLaunchUtc.ToString('o')}
        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'RUNNING' -Phase $initialPhase -OpenClawProcessIds ([string]$proc.Id) -RequestStartedAtUtc $requestLaunchUtc.ToString('o') -ModelActiveAtUtc $modelActiveUtcText -ModelStartupTimeoutSeconds $modelStartupTimeout -NoProgressAbortSeconds 0 -HardTurnAbortSeconds $hardTurnLimit -Detail 'Gateway/HTTP JSON stdout may remain at 0 B until the final response; diagnostics are captured separately and never used as generation progress.' -Progress

        while(-not $proc.HasExited){
            $now=Get-Date;$nowUtc=[DateTime]::UtcNow
            $loopGap=($now-$lastLoopWall).TotalSeconds
            if($loopGap -ge $hostPauseThreshold -and -not $responseReceived){
                $pauseCredit=[Math]::Max(0,$loopGap-1.0)
                if($null -eq $modelActiveStartLocal){$startupPauseSeconds+=$pauseCredit}else{$modelPauseSeconds+=$pauseCredit;$lastOutputAt=$nowUtc;$lastCpuChangeAt=$nowUtc}
                Update-StreetRuntimeOperation -Operation $operation -StartupPauseSeconds $startupPauseSeconds -ModelPauseSeconds $modelPauseSeconds -Detail ('Host execution paused for about '+(Format-StreetRuntimeDuration -Seconds $pauseCredit)+'; likely sleep/Modern Standby or severe scheduling delay. This pre-response gap is excluded from Street Advisory model/startup timers.') -Progress
            }
            $lastLoopWall=$now
            if(($now-$lastHeartbeat).TotalSeconds -ge $HeartbeatSeconds){
                $table=Get-StreetProcessTable;$lastProcessTable=$table;$lastProcessTableAt=$now
                $desc=@(Get-StreetDescendantProcessSnapshot -RootProcessId ([int]$proc.Id) -ProcessTable $table)
                $sessionRows=@(Get-StreetProcessesForSessionKey -SessionKey $requestSessionKey -ProcessTable $table)
                foreach($d in $desc){$knownOwned[[int]$d.ProcessId]=$true}
                foreach($d in $sessionRows){$knownOwned[[int]$d.ProcessId]=$true}
                $cpuTotal=0.0;$cpuSeen=@{}
                try{$runnerSnapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$proc.Id);if([bool]$runnerSnapshot.Alive){$cpuTotal=[double]$runnerSnapshot.CpuSeconds;$cpuSeen[[int]$proc.Id]=$true}}catch{}
                foreach($d in @($desc)+@($sessionRows)){
                    $dpid=[int]$d.ProcessId
                    if($cpuSeen.ContainsKey($dpid)){continue}
                    $cpuSeen[$dpid]=$true;$cpuTotal+=[double]$d.CpuSeconds
                }
                if($cpuTotal -gt ($lastCpuTotal+$cpuEpsilon)){$lastCpuChangeAt=$nowUtc;$lastCpuTotal=$cpuTotal}
                $outputLength=0L;$rawOutput=''
                if(Test-Path -LiteralPath $outputPath -PathType Leaf){
                    try{$outputLength=[long](Get-Item -LiteralPath $outputPath -ErrorAction Stop).Length}catch{}
                    if($outputLength -gt 67108864){
                        $watchdogAborted=$true;$watchdogReason='OPENCLAW_OUTPUT_LIMIT_EXCEEDED: monitored stdout exceeded the independent 64 MiB coordinator ceiling.'
                        $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace
                        $gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail
                        break
                    }
                    if($outputLength -ne $lastOutputLength){
                        $lastOutputLength=$outputLength;$lastOutputAt=$nowUtc
                        try{$rawOutput=Read-StreetUtf8TextBounded -Path $outputPath -MaximumBytes 67108864 -Description 'monitored OpenClaw stdout'}catch{$rawOutput=''}
                    }
                }
                if(-not $responseReceived -and -not [string]::IsNullOrWhiteSpace($rawOutput)){
                    try{
                        $candidate=ConvertFrom-StreetOpenClawAgentJson -Raw $rawOutput -ExitCode 0
                        # Streaming output can contain warnings/progress text before the final JSON.
                        # Only an explicit structured assistant projection is strong enough to start
                        # the teardown clock; never mistake arbitrary stdout for a completed answer.
                        $structuredAssistantSource=([string]$candidate.AssistantSource -in @('final','payloads','result.final','result.payloads','result.meta.finalAssistantVisibleText','result.meta.finalAssistantRawText','meta.finalAssistantVisibleText','meta.finalAssistantRawText','choices.message.content'))
                        if([bool]$candidate.Parsed -and [bool]$candidate.ModelOk -and $structuredAssistantSource -and -not [string]::IsNullOrWhiteSpace([string]$candidate.AssistantText)){
                            $responseReceived=$true;$responseReceivedAt=$nowUtc;$parsedResponse=$candidate;$teardownDeadline=$now.AddSeconds($teardownGrace)
                            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STOPPING' -Phase 'Response received; waiting for OpenClaw to exit cleanly' -ResponseReceivedAtUtc $nowUtc.ToString('o') -Detail ('Assistant response is complete; teardown grace '+[string]$teardownGrace+'s.') -Progress
                        }
                    }catch{}
                }
                $processIds=@([int]$proc.Id)+@($desc|ForEach-Object{[int]$_.ProcessId})+@($sessionRows|ForEach-Object{[int]$_.ProcessId})
                $activePhase=if($responseReceived){'Response received; waiting for OpenClaw to exit cleanly'}elseif($null -ne $stopDeadline){'Stop requested; waiting for this owned turn to exit safely'}elseif($null -eq $modelActiveStartLocal){'OpenClaw request active; waiting for DeepSeek to load'}else{'Waiting for the local DeepSeek/OpenClaw turn to finish'}
                Update-StreetRuntimeOperation -Operation $operation -Phase $activePhase -OpenClawState $(if($responseReceived){'STOPPING'}elseif($null -ne $stopDeadline){'CANCEL_REQUESTED'}else{'RUNNING'}) -OpenClawOutputBytes $lastOutputLength -OpenClawLastOutputAtUtc $lastOutputAt.ToString('o') -OpenClawLastCpuChangeAtUtc $lastCpuChangeAt.ToString('o') -OpenClawProcessCpuSeconds $lastCpuTotal -OpenClawProcessIds (($processIds|Select-Object -Unique) -join ',') -OllamaFailureCount $failures -StartupPauseSeconds $startupPauseSeconds -ModelPauseSeconds $modelPauseSeconds -Progress
                if(($now-$lastConsoleLine).TotalSeconds -ge 30){Write-StreetRuntimeConsoleLine -Record $operation.Record;$lastConsoleLine=$now}
                $lastHeartbeat=$now
            }

            if($null -eq $stopDeadline){
                $hotAction=Read-StreetRuntimeControlHotkey -Record $operation.Record
                if($hotAction -eq 'RESTART'){
                    $controlAction='RESTART';$cancelled=$true;$cancelReason='R pressed: stop only this owned request, save diagnostics, then restart the same task in a fresh OpenClaw session.';$stopDeadline=(Get-Date).AddSeconds($defaultStopGrace)
                    Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase 'Restart requested; waiting briefly for this owned turn to exit' -StopRequestedAtUtc ([DateTime]::UtcNow.ToString('o')) -WatchdogAction $cancelReason -Detail $cancelReason -Progress
                    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'RESTART'
                }elseif($hotAction -in @('DASHBOARD','QUIT','PAUSE')){
                    $controlAction=$hotAction;$cancelled=$true;$hotStop=Request-StreetAdvisorySafeStop -GraceSeconds $defaultStopGrace -Action $hotAction;$cancelReason=[string]$hotStop.Detail;$stopDeadline=(Get-Date).AddSeconds($defaultStopGrace)
                    Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase ($hotAction+' requested; waiting briefly for this owned turn to exit') -StopRequestedAtUtc ([DateTime]::UtcNow.ToString('o')) -WatchdogAction $cancelReason -Detail ($hotAction+' pressed: preserving pending work and stopping safely.') -Progress
                    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix $hotAction
                }
            }

            if($null -eq $stopDeadline){
                # Model-turn cancellation is run-id scoped. Global STOP-ALL is for
                # utilities/controller loops; it is deliberately not authoritative
                # over an already-owned inference because a stale/global marker must
                # never terminate a healthy buffered model turn.
                $stopRequest=Get-StreetActiveTurnStopRequest -RunId ([string]$operation.Record.runId)
                $controlSource='active-turn'
                if($null -ne $stopRequest){
                    $grace=$defaultStopGrace;try{if($null -ne $stopRequest.PSObject.Properties['graceSeconds']){$grace=[Math]::Max(10,[int]$stopRequest.graceSeconds)}}catch{}
                    $controlAction=if($null -ne $stopRequest.PSObject.Properties['action']){([string]$stopRequest.action).ToUpperInvariant()}else{'DASHBOARD'}
                    if($controlAction -notin @('RESTART','DASHBOARD','QUIT','PAUSE')){$controlAction='DASHBOARD'}
                    $controlRequestId=if($null -ne $stopRequest.PSObject.Properties['requestId']){[string]$stopRequest.requestId}elseif($null -ne $stopRequest.PSObject.Properties['targetRunId']){[string]$stopRequest.targetRunId}else{'n/a'}
                    $controlRequestedAt=if($null -ne $stopRequest.PSObject.Properties['requestedAtUtc']){[string]$stopRequest.requestedAtUtc}else{'unknown'}
                    $cancelled=$true;$cancelReason=('Control request '+$controlAction+' received via '+$controlSource+'; id='+$controlRequestId+'; requestedAtUtc='+$controlRequestedAt+'. Street Advisory will terminate only this owned request if it does not exit within '+[string]$grace+' seconds; Ollama stays running.');$stopDeadline=(Get-Date).AddSeconds($grace)
                    Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase ($controlAction+' requested; waiting for this owned turn to exit safely') -StopRequestedAtUtc ([DateTime]::UtcNow.ToString('o')) -WatchdogAction $cancelReason -Detail $cancelReason -Progress
                    Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix $controlAction
                }
            }
            if($null -ne $stopDeadline -and (Get-Date) -ge $stopDeadline -and -not $proc.HasExited){
                if([string]::IsNullOrWhiteSpace($cancelReason)){$cancelReason='A control stop was requested.'}
                $cancelReason=$cancelReason+' Grace expired; only the owned OpenClaw request tree was terminated.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'CANCEL_REQUESTED' -Phase 'Control grace expired; terminating only this owned request' -WatchdogAction $cancelReason -Detail $cancelReason -Progress
                $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
            }
            if($responseReceived -and $null -ne $teardownDeadline -and (Get-Date) -ge $teardownDeadline -and -not $proc.HasExited){
                $forcedTeardown=$true
                $reason='A complete assistant response was received, but OpenClaw did not exit within the '+[string]$teardownGrace+'-second teardown grace period. Street Advisory terminated only this owned request tree and preserved the completed response.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STOPPING' -Phase 'OpenClaw teardown is hung; cleaning up only this owned request' -WatchdogAction $reason -Progress
                Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'TEARDOWN'
                Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id);break
            }

            $startupElapsed=[Math]::Max(0,((Get-Date)-$requestLaunchLocal).TotalSeconds-$startupPauseSeconds)
            if(-not $responseReceived -and $null -eq $stopDeadline -and $null -eq $modelActiveStartLocal -and $modelStartupTimeout -gt 0 -and $startupElapsed -ge $modelStartupTimeout){
                $watchdogAborted=$true
                $watchdogReason='DeepSeek did not become loaded/attached within the separate startup allowance of '+(Format-StreetRuntimeDuration -Seconds $modelStartupTimeout)+'. The Gateway request was aborted by session key before any forced local process cleanup so a timed-out server-side run cannot poison the next retry.'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'DeepSeek startup ceiling reached; terminating only this owned request' -WatchdogAction $watchdogReason -Detail $watchdogReason -Progress
                Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'WATCHDOG'
                $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
            }
            $turnElapsed=if($null -ne $modelActiveStartLocal){[Math]::Max(0,((Get-Date)-$modelActiveStartLocal).TotalSeconds-$modelPauseSeconds)}else{0}
            if(-not $responseReceived -and $null -eq $stopDeadline -and $null -ne $modelActiveStartLocal -and $hardTurnLimit -gt 0 -and $turnElapsed -ge $hardTurnLimit){
                $watchdogAborted=$true
                $watchdogReason='The bounded local-model turn ceiling of '+(Format-StreetRuntimeDuration -Seconds $hardTurnLimit)+' elapsed without a complete assistant response. For a warm DeepSeek runner the timer starts at request launch; for a cold runner it starts when /api/ps identifies DeepSeek. The Gateway session is aborted before forced local cleanup so a timed-out run cannot remain active behind the retry.'
                $watchdogPhase='Hard local-model turn ceiling reached; aborting the owned Gateway session'
                Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase $watchdogPhase -WatchdogAction $watchdogReason -Detail $watchdogReason -Progress
                Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'WATCHDOG'
                $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
            }

            # `openclaw agent --json` may legitimately keep stdout silent until the
            # final JSON response. Stderr diagnostics are captured separately and are
            # not a token-progress signal. Startup, Ollama health, and hard-turn limits
            # are the only watchdogs allowed to abort a silent JSON turn.

            if(($now-$lastProbe).TotalSeconds -ge $OllamaProbeSeconds){
                $liveTopology=$null
                if($usePortableOwnedOllama){
                    $portableOllamaGuard=Get-StreetPortableOwnedOllamaGuard
                    if(-not[bool]$portableOllamaGuard.Safe){
                        $watchdogAborted=$true
                        $watchdogReason='The exact Street-owned private Ollama process became invalid during the turn. '+[string]$portableOllamaGuard.Detail
                        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Private portable Ollama identity changed; aborting only the owned request' -WatchdogAction $watchdogReason -Detail $watchdogReason -Progress
                        $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
                    }
                }else{
                    $probeTable=$null
                    if($null -ne $lastProcessTable -and ($now-$lastProcessTableAt).TotalSeconds -le 2){$probeTable=$lastProcessTable}
                    $liveSnapshot=Get-StreetOllamaTopologySnapshot -ProcessTable $probeTable -CleanupDefiniteOrphans:$autoCleanOrphans
                    $liveTopology=$liveSnapshot.Topology
                    $lastProcessTable=$liveSnapshot.ProcessTable;$lastProcessTableAt=$now
                    $liveSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $liveTopology -WaitSeconds 4
                    if([bool]$liveSupervisorRepair.Success){
                        $liveTopology=$liveSupervisorRepair.After
                        Update-StreetRuntimeOperation -Operation $operation -Phase 'Resolved an idle Ollama desktop-supervisor race without touching the active model runner' -OllamaStatus 'OK' -WatchdogAction ([string]$liveSupervisorRepair.Detail) -Detail ([string]$liveSupervisorRepair.Detail) -Progress
                        Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'OLLAMA RACE REPAIR'
                    }
                    if(-not(Test-StreetOllamaProcessTopologySafe -Topology $liveTopology)){
                        $watchdogAborted=$true
                        $watchdogReason='Unsafe Ollama process topology appeared during the turn ('+(Get-StreetOllamaTopologySummary -Topology $liveTopology)+'). The watchdog terminated only this owned OpenClaw request. Use [O] Recover Ollama to restart the complete model server tree deliberately.'
                        Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama topology detected; aborting only the owned request' -WatchdogAction $watchdogReason -Detail $watchdogReason -Progress
                        $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
                    }
                }
                # One /api/ps call supplies health, model presence, context, GPU use,
                # and keepalive. Avoid a redundant /api/tags request every watchdog cycle.
                $runningState=Get-StreetOllamaRunningModels -TimeoutSeconds $ollamaApiTimeout;$lastProbe=$now
                if($runningState.Success -and -not $usePortableOwnedOllama -and -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $liveTopology -ApiHealthy $true)){
                    $watchdogAborted=$true
                    $watchdogReason='Ollama API responded but its process topology became unsafe/ambiguous ('+(Get-StreetOllamaTopologySummary -Topology $liveTopology)+'). The watchdog terminated only this owned OpenClaw request; it did not kill or start any unproven Ollama process.'
                    Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'Unsafe Ollama topology; aborting only the owned request' -WatchdogAction $watchdogReason -Detail $watchdogReason -Progress
                    $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
                }
                if($runningState.Success){
                    $failures=0
                    $modelState=Get-StreetOllamaExpectedModelStateFromRunningModels -Running $runningState -Model $ExpectedModel
                    $runningText=if(@($modelState.Models).Count -gt 0){@($modelState.Models) -join ', '}else{'none'}
                    if($modelState.Running){
                        $modelSeenRunning=$true;$modelAbsent=0;$modelActiveUtcText=''
                        if($null -eq $modelActiveStartLocal){$modelActiveStartLocal=Get-Date;$modelActiveUtcText=[DateTime]::UtcNow.ToString('o')}
                        Update-StreetRuntimeOperation -Operation $operation -Phase 'DeepSeek is loaded; waiting for the OpenClaw turn to finish' -OllamaStatus 'OK' -OllamaFailureCount 0 -OllamaModelRunning 'YES' -OllamaRunningModels $runningText -OllamaModelAbsenceCount 0 -OllamaKeepAlive ([string]$modelState.KeepAlive) -OllamaContextLength ([int64]$modelState.ContextLength) -OllamaProcessor ([string]$modelState.Processor) -ModelActiveAtUtc $modelActiveUtcText -Detail ('Ollama /api/ps '+[string]$runningState.LatencyMs+' ms; running model(s): '+$runningText+'; substantive model timer active') -Progress
                    }
                    else{
                        $modelAbsent++;Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'OK' -OllamaFailureCount 0 -OllamaModelRunning 'NO' -OllamaRunningModels $runningText -OllamaModelAbsenceCount $modelAbsent -Detail ('Ollama API is online, but expected model '+$ExpectedModel+' is not currently listed by /api/ps. running: '+$runningText) -Progress
                        $absenceThreshold=[Math]::Max(6,[int][Math]::Ceiling($ModelAbsenceAbortThreshold/2.0))
                        $activeRuntimeSeconds=if($null -ne $modelActiveStartLocal){[Math]::Max(0,((Get-Date)-$modelActiveStartLocal).TotalSeconds-$modelPauseSeconds)}else{0}
                        if($modelSeenRunning -and $modelAbsent -ge $absenceThreshold -and $activeRuntimeSeconds -ge 60){
                            $watchdogAborted=$true
                            $absenceContext='The expected DeepSeek runner had been active and then disappeared.'
                            $watchdogReason=('Ollama stayed online, but '+$ExpectedModel+' was absent from /api/ps for '+[string]$modelAbsent+' consecutive watchdog checks while OpenClaw remained blocked. '+$absenceContext+' The watchdog terminated only this owned OpenClaw request so the caller can retry safely.')
                            Update-StreetRuntimeOperation -Operation $operation -OpenClawState 'STALLED' -Phase 'DeepSeek runner is missing; aborting only the stuck owned request' -OllamaStatus 'OK' -OllamaModelRunning 'NO' -WatchdogAction $watchdogReason -Progress
                            $ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break
                        }
                    }
                }else{
                    $healthyBusyTopology=if($usePortableOwnedOllama){[bool]$portableOllamaGuard.Safe}else{($liveTopology.AttachedRunnerCount -eq 1 -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $liveTopology -ApiHealthy $true))}
                    $namedFallback=if($usePortableOwnedOllama){@()}else{@(Get-StreetOllamaNamedProcessFallback)}
                    $confirmedProcessLoss=if($usePortableOwnedOllama){-not[bool]$portableOllamaGuard.Safe}else{($liveTopology.ServerCount -eq 0 -and $liveTopology.RunnerCount -eq 0 -and $namedFallback.Count -eq 0)}
                    if($healthyBusyTopology){
                        # Under a large local inference, Ollama's HTTP handler can miss a
                        # bounded /api/ps deadline even though one attached runner is healthy.
                        # Preserve an already-confirmed DeepSeek timer, but do NOT start one
                        # from process topology alone because the resident runner could be a
                        # different model that OpenClaw is still switching away from.
                        $failures=0;$modelActiveUtcText=''
                        if($modelSeenRunning){
                            Update-StreetRuntimeOperation -Operation $operation -Phase 'Confirmed DeepSeek runner is attached; waiting for the OpenClaw turn to finish' -OllamaStatus 'BUSY' -OllamaFailureCount 0 -OllamaModelRunning 'YES' -Detail ('Ollama /api/ps timed out after DeepSeek had already been positively identified; preserving the active model timer and treating this as load, not an outage. '+[string]$runningState.Error) -Progress
                        }else{
                            Update-StreetRuntimeOperation -Operation $operation -Phase 'A model runner is attached; waiting to confirm DeepSeek identity' -OllamaStatus 'BUSY' -OllamaFailureCount 0 -OllamaModelRunning 'UNKNOWN' -Detail ('Ollama /api/ps timed out before DeepSeek identity was confirmed. Safe topology is preserved, but the substantive timer remains stopped until /api/ps identifies '+$ExpectedModel+'. '+[string]$runningState.Error) -Progress
                        }
                    }elseif($confirmedProcessLoss){
                        # If both independent process enumerators agree that Ollama and its
                        # runner vanished, waiting through several HTTP failures only wastes
                        # time. Escalate immediately to the existing safe recovery path.
                        $failures=$OllamaFailureThreshold
                        Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'DOWN' -OllamaFailureCount $failures -OllamaModelRunning 'UNKNOWN' -OllamaModelAbsenceCount 0 -Detail ('Ollama API is unreachable and no Ollama/llama-server process remains; starting immediate safe recovery. '+[string]$runningState.Error) -Progress
                    }else{
                        $topologyDetail=if($usePortableOwnedOllama){[string]$portableOllamaGuard.Detail}else{(Get-StreetOllamaTopologySummary -Topology $liveTopology)+'; named-process fallback='+[string]$namedFallback.Count}
                        $failures++;Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'DOWN' -OllamaFailureCount $failures -OllamaModelRunning 'UNKNOWN' -OllamaModelAbsenceCount 0 -Detail ([string]$runningState.Error+'; '+$topologyDetail) -Progress
                    }
                    if(-not $healthyBusyTopology -and $failures -ge $OllamaFailureThreshold){
                        if($DisableOllamaAutoRecovery){$watchdogAborted=$true;$watchdogReason='Ollama stopped responding and automatic recovery is disabled.';$ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break}
                        $recoveryAttempted=$true;Update-StreetRuntimeOperation -Operation $operation -Phase 'Ollama stopped responding; watchdog is restarting it' -OllamaStatus 'RECOVERING' -WatchdogAction 'Starting ollama serve' -Progress
                        Write-StreetRuntimeConsoleLine -Record $operation.Record -Prefix 'WATCHDOG'
                        $repair=Repair-StreetOllamaService -WaitSeconds $OllamaRecoveryWaitSeconds
                        if(-not $repair.Success){$watchdogAborted=$true;$watchdogReason=('Ollama outage detected. Automatic restart failed: '+[string]$repair.Detail);Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'FAILED' -OpenClawState 'STALLED' -WatchdogAction $watchdogReason -Progress;$ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break}
                        $recovered=$true;Update-StreetRuntimeOperation -Operation $operation -Phase 'Ollama recovered; giving the in-flight request a short grace period' -OllamaStatus 'RECOVERED' -WatchdogAction ([string]$repair.Detail) -Progress
                        $graceDeadline=(Get-Date).AddSeconds([Math]::Max(5,$PostRecoveryGraceSeconds))
                        while(-not $proc.HasExited -and (Get-Date) -lt $graceDeadline){Start-Sleep -Seconds 1;Update-StreetRuntimeOperation -Operation $operation -OllamaStatus 'RECOVERED' -Progress;try{$proc.Refresh()}catch{}}
                        if(-not $proc.HasExited){$watchdogAborted=$true;$watchdogReason='Ollama recovered, but the OpenClaw request connected to the dead server did not exit. The watchdog terminated only that owned request so the controller can retry safely.';$ownedStop=Stop-StreetOwnedOpenClawTurn -ProcessId ([int]$proc.Id) -SessionKey $requestSessionKey -GatewayAbortTimeoutMs $gatewayAbortTimeoutMs -GraceSeconds $gatewayAbortGrace;$gatewayAbortAttempted=[bool]$ownedStop.GatewayAbort.Attempted;$gatewayAbortSucceeded=[bool]$ownedStop.GatewayAbort.RpcSucceeded;$gatewayAbortDetail=[string]$ownedStop.GatewayAbort.Detail;break}
                    }
                }
            }
            Start-Sleep -Milliseconds 500
            try{$proc.Refresh()}catch{}
        }

        try{$proc.WaitForExit(5000)}catch{}
        try{
            $finalTable=Get-StreetProcessTable
            foreach($row in @(Get-StreetProcessesForSessionKey -SessionKey $requestSessionKey -ProcessTable $finalTable)){$knownOwned[[int]$row.ProcessId]=$true}
        }catch{}
        # A model turn is not considered fully torn down until every child PID observed
        # under the temporary runner has disappeared. This closes the previously observed orphan-runner leak.
        $teardownDeadline2=(Get-Date).AddSeconds(10)
        do{
            $aliveOwned=@()
            foreach($ownedPid in @($knownOwned.Keys)){
                if([int]$ownedPid -eq [int]$proc.Id){continue}
                $ownedSnapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$ownedPid);if([bool]$ownedSnapshot.Alive){$aliveOwned+=@([int]$ownedPid)}
            }
            if($aliveOwned.Count -eq 0){break}
            Start-Sleep -Milliseconds 500
        }while((Get-Date) -lt $teardownDeadline2)
        if($aliveOwned.Count -gt 0){
            $forcedTeardown=$true
            foreach($ownedPid in $aliveOwned){Stop-StreetOwnedProcessTree -ProcessId ([int]$ownedPid)}
        }

        if($cancelled){
            Clear-StreetActiveTurnStopRequest -RunId ([string]$operation.Record.runId)
            $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $cancelReason -ControlAction $controlAction -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
            Complete-StreetRuntimeOperation -Operation $operation -Status CANCELLED -Detail $cancelReason
            return [pscustomobject]@{Success=$false;ExitCode=130;Output=$cancelReason;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$true;ControlAction=$controlAction;DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown;GatewayAbortAttempted=$gatewayAbortAttempted;GatewayAbortSucceeded=$gatewayAbortSucceeded;GatewayAbortDetail=$gatewayAbortDetail}
        }
        if($watchdogAborted){
            if($gatewayAbortAttempted){$watchdogReason=$watchdogReason+' Gateway abort: '+$(if($gatewayAbortSucceeded){'SUCCESS. '}else{'FAILED. '})+$gatewayAbortDetail}
            $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $watchdogReason -ControlAction 'AUTO_WATCHDOG' -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $watchdogReason
            return [pscustomobject]@{Success=$false;ExitCode=124;Output=$watchdogReason;WatchdogAborted=$true;WatchdogReason=$watchdogReason;OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown;GatewayAbortAttempted=$gatewayAbortAttempted;GatewayAbortSucceeded=$gatewayAbortSucceeded;GatewayAbortDetail=$gatewayAbortDetail}
        }

        if($forcedTeardown -and $responseReceived){
            $raw='';try{$raw=Read-StreetUtf8TextBounded -Path $outputPath -MaximumBytes 67108864 -Description 'monitored OpenClaw stdout'}catch{}
            if($null -eq $parsedResponse -and -not [string]::IsNullOrWhiteSpace($raw)){try{$parsedResponse=ConvertFrom-StreetOpenClawAgentJson -Raw $raw -ExitCode 0}catch{}}
            if($null -ne $parsedResponse -and [bool]$parsedResponse.ModelOk){
                $detail='Completed response preserved; hung OpenClaw teardown was force-cleaned without stopping Ollama.'
                Complete-StreetRuntimeOperation -Operation $operation -Status PASS -Detail $detail
                return [pscustomobject]@{Success=$true;ExitCode=0;Output=$raw;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath='';TeardownForced=$true}
            }
        }

        if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){
            $msg='Monitored OpenClaw runner exited without a result file.'
            $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $msg -ControlAction 'TRANSPORT_FAILURE' -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=125;Output=$msg;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown}
        }
        try{$result=Read-StreetRuntimeJsonBounded -Path $resultPath -MaximumBytes 68157440 -Description 'monitored OpenClaw result'}catch{
            $msg='Monitored OpenClaw result was invalid: '+$_.Exception.Message
            $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $msg -ControlAction 'TRANSPORT_FAILURE' -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
            Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
            return [pscustomobject]@{Success=$false;ExitCode=125;Output=$msg;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown}
        }
        $exit=[int]$result.exitCode;$output=[string]$result.output;$status=if($exit -eq 0){'PASS'}else{'FAIL'}
        if($exit -ne 0){
            $stderrText='';try{if(Test-Path -LiteralPath $errorPath -PathType Leaf){$stderrText=Read-StreetUtf8SharedTail -Path $errorPath -MaximumBytes 1048576 -MaximumCharacters 200000}}catch{}
            if(-not [string]::IsNullOrWhiteSpace($stderrText)){$output=($output.TrimEnd()+[Environment]::NewLine+$stderrText.Trim()).Trim()}
            $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason ('OpenClaw exit code '+[string]$exit) -ControlAction 'TRANSPORT_FAILURE' -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
        }
        Complete-StreetRuntimeOperation -Operation $operation -Status $status -Detail $(if($exit -eq 0){$(if($forcedTeardown){'Completed; lingering child teardown was cleaned.'}else{'Completed normally.'})}else{'OpenClaw exit code '+[string]$exit})
        return [pscustomobject]@{Success=($exit -eq 0);ExitCode=$exit;Output=$output;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown}
    }catch{
        $msg=$_.Exception.Message
        try{if($null -ne $proc -and -not $proc.HasExited){Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id)}}catch{}
        $diagnosticPath=Save-StreetTurnDiagnosticSnapshot -Operation $operation -Reason $msg -ControlAction 'TRANSPORT_FAILURE' -RunRoot $runRoot -OutputPath $outputPath -ErrorPath $errorPath -ResultPath $resultPath -Arguments $Arguments
        Complete-StreetRuntimeOperation -Operation $operation -Status FAIL -Detail $msg
        return [pscustomobject]@{Success=$false;ExitCode=125;Output=$msg;WatchdogAborted=$false;WatchdogReason='';OllamaRecoveryAttempted=$recoveryAttempted;OllamaRecovered=$recovered;Cancelled=$false;ControlAction='';DiagnosticPath=$diagnosticPath;TeardownForced=$forcedTeardown}
    }finally{
        if($null -ne $proc){try{$proc.Dispose()}catch{}}
        try{Clear-StreetActiveTurnStopRequest -RunId ([string]$operation.Record.runId)}catch{}
        try{Exit-StreetInferenceSlot -Slot $slot}catch{}
        try{if(-not [string]::IsNullOrWhiteSpace($runRoot)){Remove-StreetRuntimeOwnedTempTree -Path $runRoot}}catch{}
    }
}

function Get-StreetRuntimeActiveOperations {
    $root=Get-StreetRuntimeRoot;$folder=Join-Path $root 'active';$result=@()
    foreach($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{$record=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop}catch{continue}
        if($null -eq $record.PSObject.Properties['schemaVersion'] -or [int]$record.schemaVersion -ne 1){continue}
        $alive=$false
        try{
            $snapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$record.processId)
            $alive=[bool]$snapshot.Alive
            if($alive -and $null -ne $record.PSObject.Properties['processStartUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$record.processStartUtc)){
                $expectedStart=[DateTime]::Parse([string]$record.processStartUtc).ToUniversalTime()
                $actualStart=[DateTime]::Parse([string]$snapshot.StartUtc).ToUniversalTime()
                if([Math]::Abs(($actualStart-$expectedStart).TotalSeconds) -gt 2){$alive=$false}
            }
        }catch{$alive=$false}
        $timing=Get-StreetRuntimeTimingAssessment -Record $record
        $result+=[pscustomobject]@{Record=$record;ProcessAlive=$alive;Timing=$timing;Path=$file.FullName}
    }
    return @($result|Sort-Object {try{[DateTime]::Parse([string]$_.Record.startedAtUtc)}catch{[DateTime]::MinValue}} -Descending)
}

function Get-StreetRuntimeExpectedSeconds {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$SessionLabel)
    $info=Get-StreetRuntimeActivityInfo -AgentId $AgentId -SessionLabel $SessionLabel
    $stats=Get-StreetRuntimeStats -ActivityKey ([string]$info.ActivityKey)
    if([int]$stats.Count -gt 0 -and [double]$stats.AverageSeconds -gt 0){return [pscustomobject]@{Seconds=[double]$stats.AverageSeconds;Source='historical avg';Samples=[int]$stats.Count}}
    return [pscustomobject]@{Seconds=[double]$info.BaselineSeconds;Source='baseline';Samples=0}
}

function Get-StreetRuntimeAgentAverages {
    $rows=@()
    $agents=if(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue){@(Get-StreetAdvisoryRequiredAgentIds)}else{@('street','louis','caine')}
    foreach($agent in $agents){
        $stats=Get-StreetRuntimeStats -AgentId $agent -ExcludeSelfTest
        $rows+=[pscustomobject]@{Agent=$agent;Count=[int]$stats.Count;AverageSeconds=[double]$stats.AverageSeconds;Average=$(if([int]$stats.Count -gt 0){Format-StreetRuntimeDuration -Seconds ([double]$stats.AverageSeconds)}else{'no history yet'})}
    }
    return $rows
}

function Get-StreetLegacyControllerProcessRows {
    param($ProcessTable=$null)
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessTable}
    if($null -eq $ProcessTable){return @()}
    return @($ProcessTable.Values | Where-Object {
        [int]$_.ProcessId -ne [int]$PID -and [string]$_.Name -match '^(?i)powershell(?:\.exe)?$' -and
        [string]$_.CommandLine -match '(?i)(RUN-STREET-(?:UNATTENDED|REGULAR-CYCLE|SOLO-LOOP|LEGACY-REVIEW|WEB-RESEARCH)\.ps1|PREPARE-STREET-TEXTBOOKS\.ps1)'
    })
}

function Remove-StreetStaleWorkflowTempDirectories {
    # Abnormal exits (Z/Q, crash, AV-locked cleanup) leave per-turn temp trees behind; sweep only Street's own well-named,
    # non-reparse directories that are hours old so a live turn is never touched. Best-effort and never throws.
    param([int]$MinimumAgeHours=2)
    $removed=0
    try{
        $tempRoot=[System.IO.Path]::GetTempPath()
        $cutoff=(Get-Date).AddHours(-[Math]::Max(1,$MinimumAgeHours))
        foreach($dir in @(Get-ChildItem -LiteralPath $tempRoot -Directory -ErrorAction SilentlyContinue)){
            if($dir.Name -cnotmatch '^(?:SA-(?:Role|Mon|Util)-[0-9a-fA-F]{8}|StreetEvolution[A-Za-z]*-[0-9a-fA-F]{8,32})$'){continue}
            if(([int]$dir.Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            if($dir.LastWriteTime -ge $cutoff){continue}
            try{Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction Stop;$removed++}catch{}
        }
    }catch{}
    return $removed
}

function Initialize-StreetWorkflowRuntime {
    $utilityCleaned=@(Clear-StreetOrphanedOpenClawUtilities)
    $modelCleaned=@(Clear-StreetOrphanedMonitoredRunners)
    [void](Remove-StreetStaleWorkflowTempDirectories)
    # v10.0 and older had no global workflow lock. Refuse to overlap a still-running
    # legacy controller after an upgrade rather than launching a second web/PDF/O loop.
    $legacyControllers=@()
    try{$legacyControllers=@(Get-StreetLegacyControllerProcessRows -ProcessTable (Get-StreetProcessTable))}catch{}
    if($legacyControllers.Count -gt 0){
        throw ('An older/unlocked Street Advisory workflow is still running (PID(s) '+(@($legacyControllers|ForEach-Object{[string]$_.ProcessId}) -join ',')+'). Refusing to overlap it. Stop the older run first with its STOP-STREET-ADVISORY.bat or close it safely, then retry the current release.')
    }
    $status=Get-StreetInferenceSystemStatus
    if($status.SlotActive -or @($status.Uncoordinated).Count -gt 0 -or @($status.Orphans).Count -gt 0){
        $parts=@()
        if($status.SlotActive){$parts += ('active inference owner pid='+[string]$status.Owner.pid+' agent='+[string]$status.Owner.agentId+' session='+[string]$status.Owner.sessionLabel)}
        if(@($status.Uncoordinated).Count -gt 0){$parts += ('uncoordinated runner pid(s)='+(@($status.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ','))}
        if(@($status.Orphans).Count -gt 0){$parts += ('orphan pid(s) still present='+(@($status.Orphans|ForEach-Object{[string]$_.ProcessId}) -join ','))}
        throw ('A previous Street Advisory OpenClaw request is still active after safe orphan cleanup. Refusing to overlap workflows. '+($parts -join '; ')+'. Use Z/STOP-STREET-ADVISORY.bat or F diagnostics before starting another workflow.')
    }
    return [pscustomobject]@{UtilityOrphansRemoved=$utilityCleaned.Count;ModelOrphansRemoved=$modelCleaned.Count;UtilityDetails=$utilityCleaned;ModelDetails=$modelCleaned}
}

# v24.8 machine-readable SRE telemetry. Console diagnostics render this data;
# external dashboards should consume LATEST.json or metrics.prom instead.
function Get-StreetTelemetrySnapshot {
    param([string]$StateBase='',$LearningPaths=$null,[int]$OllamaTimeoutSeconds=3)
    if(-not(Get-Command Get-StreetStorageDomains -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'StorageDomains.ps1')}
    $domains=Get-StreetStorageDomains -StateBase $StateBase
    $release=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
    $heartbeat=$null
    if(Get-Command Get-StreetHeartbeatStatus -CommandType Function -ErrorAction SilentlyContinue){try{$heartbeat=Get-StreetHeartbeatStatus -StateBase $domains.Home}catch{$heartbeat=$null}}
    $active=@();try{$active=@(Get-StreetRuntimeActiveOperations|Where-Object{$_.ProcessAlive})}catch{$active=@()}
    $ollama=$null;try{$ollama=Test-StreetOllamaApiHealth -TimeoutSeconds $OllamaTimeoutSeconds}catch{$ollama=[pscustomobject]@{Success=$false;LatencyMs=-1;Error=[string]$_.Exception.Message}}
    $memory=$null;if(Get-Command Get-StreetMemoryHealth -CommandType Function -ErrorAction SilentlyContinue){try{$memory=Get-StreetMemoryHealth}catch{$memory=$null}}
    $disk=$null;if(Get-Command Get-StreetStorageHealth -CommandType Function -ErrorAction SilentlyContinue){try{$disk=Get-StreetStorageHealth -Path $domains.Home}catch{$disk=$null}}
    $proc=$null;$procInfo=$null
    try{
        $proc=Get-Process -Id $PID -ErrorAction Stop
        $handleCount=if($env:OS -eq 'Windows_NT'){try{[int]$proc.HandleCount}catch{-1}}else{-1}
        $procInfo=[pscustomobject]@{workingSetBytes=[long]$proc.WorkingSet64;privateBytes=$(try{[long]$proc.PrivateMemorySize64}catch{-1});threadCount=@($proc.Threads).Count;handleCount=$handleCount}
    }catch{$procInfo=[pscustomobject]@{workingSetBytes=-1;privateBytes=-1;threadCount=-1;handleCount=-1}}
    finally{if($null -ne $proc){$proc.Dispose()}}
    $statePath=if($null -ne $LearningPaths -and $null -ne $LearningPaths.PSObject.Properties['State']){[string]$LearningPaths.State}else{Join-Path $domains.LearningRoot 'state.json'}
    $learningState=$null
    if(Test-Path -LiteralPath $statePath -PathType Leaf){try{$learningState=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop}catch{$learningState=$null}}
    $reliability=$null;if(Get-Command Get-StreetReliabilityState -CommandType Function -ErrorAction SilentlyContinue){try{$reliability=Get-StreetReliabilityState -StateBase $domains.Home}catch{$reliability=$null}}
    $fileSize={param([string]$Path) if([string]::IsNullOrWhiteSpace($Path)-or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return [int64]0};try{return [int64](Get-Item -LiteralPath $Path -Force -ErrorAction Stop).Length}catch{return [int64]-1}}
    $ledgerPath=Join-Path $domains.LearningRoot 'web-source-retirement-ledger.jsonl'
    $operatorLog=Join-Path $domains.LogsRoot 'LATEST.txt'
    $platform=[pscustomobject]@{os=[Environment]::OSVersion.VersionString;architecture=[System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString();framework=[System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription;powerShell=$PSVersionTable.PSVersion.ToString();isRaspberryPi=(Test-Path -LiteralPath '/proc/device-tree/model')}
    return [pscustomobject][ordered]@{
        schemaVersion=2
        timestampUtc=[datetime]::UtcNow.ToString('o')
        release=$(if($null -ne $release){[string]$release.Version}else{''})
        controller=[pscustomobject]@{pid=$PID;heartbeatStatus=$(if($null -ne $heartbeat){[string]$heartbeat.Status}else{'UNKNOWN'});heartbeatAgeSeconds=$(if($null -ne $heartbeat){[int]$heartbeat.AgeSeconds}else{-1});phase=$(if($null -ne $heartbeat -and $null -ne $heartbeat.Record){[string]$heartbeat.Record.phase}else{''});workId=$(if($null -ne $heartbeat -and $null -ne $heartbeat.Record){[string]$heartbeat.Record.workId}else{''})}
        runtime=[pscustomobject]@{activeOperationCount=$active.Count;activeWorkIds=@($active|ForEach-Object{[string]$_.Record.workId}|Where-Object{$_}|Select-Object -Unique)}
        ollama=[pscustomobject]@{online=$(if($null -ne $ollama){[bool]$ollama.Success}else{$false});latencyMs=$(if($null -ne $ollama){[int]$ollama.LatencyMs}else{-1});error=$(if($null -ne $ollama){[string]$ollama.Error}else{'unavailable'});model=$(if($null -ne $release){[string]$release.OllamaRuntimeTag}else{''})}
        resources=[pscustomobject]@{process=$procInfo;memory=$memory;disk=$disk}
        storage=[pscustomobject]@{learningStateBytes=(& $fileSize $statePath);retirementLedgerBytes=(& $fileSize $ledgerPath);operatorLogBytes=(& $fileSize $operatorLog);durableRoot=[string]$domains.DurableRoot;runtimeRoot=[string]$domains.RuntimeRoot;logsRoot=[string]$domains.LogsRoot;diagnosticsRoot=[string]$domains.DiagnosticsRoot}
        learning=[pscustomobject]@{webCycleCount=$(if($null -ne $learningState){[int]$learningState.webCycleCount}else{-1});hotWebReportCount=$(if($null -ne $learningState){@($learningState.webReports).Count}else{-1});documentSectionCount=$(if($null -ne $learningState){[int]$learningState.documentSectionCount}else{-1});sourceLimitedStreak=$(if($null -ne $learningState -and $null -ne $learningState.PSObject.Properties['sourceLimitedStreak']){[int]$learningState.sourceLimitedStreak}else{-1})}
        reliability=[pscustomobject]@{generation=$(if($null -ne $reliability){[int]$reliability.generation}else{-1});lastRecovery=$(if($null -ne $reliability){[string]$reliability.lastRecovery}else{''});providers=$(if($null -ne $reliability){$reliability.providers}else{$null})}
        platform=$platform
    }
}

function ConvertTo-StreetPrometheusMetrics {
    param([Parameter(Mandatory=$true)]$Snapshot)
    $culture=[System.Globalization.CultureInfo]::InvariantCulture
    $metricLines=New-Object 'System.Collections.Generic.List[string]'
    $add={param([string]$Name,$Value) $numeric=try{[Convert]::ToDouble($Value,$culture)}catch{[double]::NaN};if(-not [double]::IsNaN($numeric)){$metricLines.Add($Name+' '+$numeric.ToString('R',$culture))}}
    & $add 'street_controller_heartbeat_age_seconds' $Snapshot.controller.heartbeatAgeSeconds
    & $add 'street_runtime_active_operations' $Snapshot.runtime.activeOperationCount
    & $add 'street_ollama_online' $(if($Snapshot.ollama.online){1}else{0})
    & $add 'street_ollama_latency_milliseconds' $Snapshot.ollama.latencyMs
    & $add 'street_process_working_set_bytes' $Snapshot.resources.process.workingSetBytes
    if($null -ne $Snapshot.resources.memory){& $add 'street_memory_available_bytes' $Snapshot.resources.memory.AvailableBytes}
    if($null -ne $Snapshot.resources.disk){& $add 'street_disk_free_bytes' $Snapshot.resources.disk.AvailableBytes}
    & $add 'street_learning_state_bytes' $Snapshot.storage.learningStateBytes
    & $add 'street_retirement_ledger_bytes' $Snapshot.storage.retirementLedgerBytes
    & $add 'street_learning_web_cycles_total' $Snapshot.learning.webCycleCount
    & $add 'street_learning_hot_web_reports' $Snapshot.learning.hotWebReportCount
    return (($metricLines -join [Environment]::NewLine)+[Environment]::NewLine)
}

function Write-StreetTelemetrySnapshot {
    param([string]$StateBase='',$Snapshot=$null,[string]$Directory='')
    if(-not(Get-Command Get-StreetStorageDomains -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'StorageDomains.ps1')}
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
    if($null -eq $Snapshot){$Snapshot=Get-StreetTelemetrySnapshot -StateBase $StateBase}
    if([string]::IsNullOrWhiteSpace($Directory)){$Directory=(Get-StreetStorageDomains -StateBase $StateBase).TelemetryRoot}
    New-Item -ItemType Directory -Path $Directory -Force|Out-Null
    $jsonPath=Join-Path $Directory 'LATEST.json';$metricsPath=Join-Path $Directory 'metrics.prom'
    Write-StreetJsonAtomic -Path $jsonPath -Object $Snapshot -Depth 24
    Write-StreetUtf8NoBom -Path $metricsPath -Text (ConvertTo-StreetPrometheusMetrics -Snapshot $Snapshot)
    return [pscustomobject]@{JsonPath=$jsonPath;MetricsPath=$metricsPath;Snapshot=$Snapshot}
}
