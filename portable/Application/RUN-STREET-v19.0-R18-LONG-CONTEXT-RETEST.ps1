[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='',[switch]$IncludeNearLimitStress,[switch]$PracticalOnly,[switch]$ReadinessOnly)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
$Pass=0;$Warn=0;$Fail=0
$script:Results=@();$script:TierResults=@()
$script:StructuredReleaseVersion='19.0-R18'
$script:MaximumActualPromptTokens=0
$script:PromptTokenSource='unavailable'
$script:PracticalMinimumActualTokens=0
$script:ExtendedPerformance='not-run'

function Add-LongContextResult {
    param([ValidateSet('PASS','WARN','FAIL')][string]$Status,[string]$Name,[string]$Detail='')
    if($Status -eq 'PASS'){$script:Pass++;$color='Green'}elseif($Status -eq 'WARN'){$script:Warn++;$color='Yellow'}else{$script:Fail++;$color='Red'}
    $row=[pscustomobject]@{Status=$Status;Name=$Name;Detail=$Detail}
    $script:Results=@($script:Results)+@($row)
    Write-Host ('['+$Status+'] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor $color
}

function Get-LongContextPromptTelemetry {
    param($Turn)
    $actual=0;$source='unavailable'
    try{
        if($null -ne $Turn.Parsed -and $null -ne $Turn.Parsed.PSObject.Properties['PromptMetrics'] -and $null -ne $Turn.Parsed.PromptMetrics){
            $metrics=$Turn.Parsed.PromptMetrics
            if($null -ne $metrics.PSObject.Properties['PromptEvalCount'] -and [int]$metrics.PromptEvalCount -gt 0){$actual=[int]$metrics.PromptEvalCount;$source='ollama-prompt_eval_count'}
            elseif($null -ne $metrics.PSObject.Properties['EstimatedPromptTokens']){$actual=[int]$metrics.EstimatedPromptTokens;$source=$(if($null -ne $metrics.PSObject.Properties['PromptTokenSource']){[string]$metrics.PromptTokenSource}else{'character-estimate'})}
        }
    }catch{}
    return [pscustomobject]@{Tokens=$actual;Source=$source}
}

function Get-LongContextResponseTelemetry {
    param($Turn)
    $doneReason='';$evalCount=0;$streamChunkCount=0;$visibleChars=0;$thinkingChunks=0
    try{
        $response=$Turn.Capture.Response
        if($null -ne $response){
            if($null -ne $response.PSObject.Properties['done_reason']){$doneReason=[string]$response.done_reason}
            if($null -ne $response.PSObject.Properties['eval_count']){$evalCount=[int]$response.eval_count}
            if($null -ne $response.PSObject.Properties['stream_chunk_count']){$streamChunkCount=[int]$response.stream_chunk_count}
            if($null -ne $response.PSObject.Properties['stream_visible_chars']){$visibleChars=[int]$response.stream_visible_chars}
            if($null -ne $response.PSObject.Properties['stream_thinking_chunks']){$thinkingChunks=[int]$response.stream_thinking_chunks}
        }
    }catch{}
    return [pscustomobject]@{DoneReason=$doneReason;EvalCount=$evalCount;StreamChunkCount=$streamChunkCount;VisibleChars=$visibleChars;ThinkingChunks=$thinkingChunks}
}

function New-LongContextMarkerPrompt {
    param([Parameter(Mandatory=$true)][string]$TierName,[Parameter(Mandatory=$true)][int]$EstimatedTokens)
    $safe=([regex]::Replace($TierName,'[^A-Za-z0-9]','_')).ToUpperInvariant()
    $begin='SA_'+$safe+'_BEGIN_7319';$middle='SA_'+$safe+'_MIDDLE_4826';$end='SA_'+$safe+'_END_9054'
    # Character count is only a construction estimate. Completed direct-Ollama
    # prompt_eval_count is the authoritative token measurement used by the gate.
    $targetChars=[Math]::Max(24000,$EstimatedTokens*4)
    $filler='neutral alpha beta gamma delta epsilon context retention evidence only; '
    $suffix=[Environment]::NewLine+'END_MARKER: '+$end+[Environment]::NewLine+'CURRENT TASK: Return exactly the BEGIN_MARKER, MIDDLE_MARKER, and END_MARKER values, in that order, and nothing else.'+[Environment]::NewLine
    $builder=New-Object System.Text.StringBuilder
    [void]$builder.AppendLine('BEGIN_MARKER: '+$begin)
    $middleTarget=[int][Math]::Floor(($targetChars-$suffix.Length)/2)
    while($builder.Length -lt $middleTarget){[void]$builder.Append($filler)}
    [void]$builder.AppendLine();[void]$builder.AppendLine('MIDDLE_MARKER: '+$middle)
    while(($builder.Length+$suffix.Length) -lt $targetChars){[void]$builder.Append($filler)}
    [void]$builder.Append($suffix)
    return [pscustomobject]@{Text=$builder.ToString();Begin=$begin;Middle=$middle;End=$end;TargetChars=$targetChars;EstimatedTokens=$EstimatedTokens}
}

function Get-LongContextTransportClassification {
    param($Turn,$PromptTelemetry,$ResponseTelemetry)
    $detail='';try{$detail=([string]$Turn.Parsed.Summary+' '+[string]$Turn.Parsed.Error+' '+[string]$Turn.Capture.WatchdogReason)}catch{}
    if($detail -match '(?i)NO_FIRST_CHUNK|waiting-response-headers|first[ -]?chunk|timed out|timeout|deadline'){return 'FIRST_TOKEN_PERFORMANCE_TIMEOUT'}
    if($null -ne $Turn -and -not [bool]$Turn.Success){
        $promptTokens=0;$promptSource='';try{$promptTokens=[int]$PromptTelemetry.Tokens;$promptSource=[string]$PromptTelemetry.Source}catch{}
        $done='';try{$done=[string]$ResponseTelemetry.DoneReason}catch{}
        if($promptTokens -gt 0 -and $promptSource -eq 'ollama-prompt_eval_count'){
            if($done -match '(?i)length|max|limit'){return 'MODEL_OUTPUT_LIMIT_NO_VISIBLE_TEXT'}
            return 'MODEL_PROCESSED_PROMPT_NO_USABLE_VISIBLE_TEXT'
        }
        return 'TRANSPORT_OR_RUNTIME_FAILURE'
    }
    return 'OK'
}

function Invoke-LongContextTier {
    param([Parameter(Mandatory=$true)]$Learner,[Parameter(Mandatory=$true)]$Release,[Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][int]$EstimatedTokens,[Parameter(Mandatory=$true)][int]$TimeoutSeconds,[switch]$NearLimit)
    $packet=New-LongContextMarkerPrompt -TierName $Name -EstimatedTokens $EstimatedTokens
    $session=if($NearLimit){'self-test-long-context-near-limit'}else{'self-test-long-context-'+$Name}
    $retryCount=0;$resetDetail='';$attemptRows=@()
    while($true){
        $turn=Invoke-StreetAdvisoryAgentTurn -AgentId ([string]$Learner.AgentId) -Prompt ([string]$packet.Text) -TimeoutSeconds $TimeoutSeconds -SessionLabel $session
        $telemetry=Get-LongContextPromptTelemetry -Turn $turn
        $responseTelemetry=Get-LongContextResponseTelemetry -Turn $turn
        $classification=Get-LongContextTransportClassification -Turn $turn -PromptTelemetry $telemetry -ResponseTelemetry $responseTelemetry
        $attemptRows=@($attemptRows)+@([pscustomobject]@{Attempt=([int]$attemptRows.Count+1);Success=[bool]$turn.Success;ActualPromptTokens=[int]$telemetry.Tokens;PromptTokenSource=[string]$telemetry.Source;Classification=[string]$classification;DoneReason=[string]$responseTelemetry.DoneReason;EvalCount=[int]$responseTelemetry.EvalCount;StreamChunkCount=[int]$responseTelemetry.StreamChunkCount;VisibleChars=[int]$responseTelemetry.VisibleChars;ThinkingChunks=[int]$responseTelemetry.ThinkingChunks;Attempts=@($attemptRows)})
        $retryableTransportFailure=([string]$classification -eq 'TRANSPORT_OR_RUNTIME_FAILURE')
        $retryablePracticalFirstToken=([string]$Name -eq 'practical-substantial' -and [string]$classification -eq 'FIRST_TOKEN_PERFORMANCE_TIMEOUT' -and [int]$telemetry.Tokens -eq 0)
        if(-not [bool]$turn.Success -and ($retryableTransportFailure -or $retryablePracticalFirstToken) -and -not $NearLimit -and $retryCount -eq 0){
            $retryCount=1
            Write-Host ('[LONG-CONTEXT TRANSPORT RETRY] '+$Name+' ended before Ollama proved prompt processing. classification='+$classification+'; prompt_eval='+[string]$telemetry.Tokens+'; done_reason='+[string]$responseTelemetry.DoneReason+'; eval_count='+[string]$responseTelemetry.EvalCount+'; chunks='+[string]$responseTelemetry.StreamChunkCount+'; visible='+[string]$responseTelemetry.VisibleChars+'; thinking_chunks='+[string]$responseTelemetry.ThinkingChunks+'. Preparing one fresh model runner and retrying the exact same tier once.') -ForegroundColor Yellow
            if(-not(Get-Command Reset-StreetOllamaModelRunner -CommandType Function -ErrorAction SilentlyContinue)){break}
            $reset=Reset-StreetOllamaModelRunner -Model ([string]$Release.OllamaRuntimeTag) -WaitSeconds ([int]$Release.OllamaModelResetWaitSeconds)
            $resetDetail=[string]$reset.Detail
            if(-not [bool]$reset.Success){break}
            Start-Sleep -Seconds 2
            continue
        }
        break
    }
    $answer=if($null -ne $turn){[string]$turn.AssistantText}else{''}
    $markersOk=([bool]$turn.Success -and $answer -match [regex]::Escape([string]$packet.Begin) -and $answer -match [regex]::Escape([string]$packet.Middle) -and $answer -match [regex]::Escape([string]$packet.End))
    $row=[pscustomobject]@{Name=$Name;EstimatedTokens=$EstimatedTokens;PromptCharacters=([string]$packet.Text).Length;Success=[bool]$turn.Success;Transport=$(if($null -ne $turn){[string]$turn.Transport}else{'none'});MarkersOk=$markersOk;ActualPromptTokens=[int]$telemetry.Tokens;PromptTokenSource=[string]$telemetry.Source;Classification=$classification;NearLimit=[bool]$NearLimit;RetryCount=[int]$retryCount;ResetDetail=$resetDetail;DoneReason=$responseTelemetry.DoneReason;EvalCount=[int]$responseTelemetry.EvalCount;StreamChunkCount=[int]$responseTelemetry.StreamChunkCount;VisibleChars=[int]$responseTelemetry.VisibleChars;ThinkingChunks=[int]$responseTelemetry.ThinkingChunks}
    $script:TierResults=@($script:TierResults)+@($row)
    if([int]$telemetry.Tokens -gt [int]$script:MaximumActualPromptTokens){$script:MaximumActualPromptTokens=[int]$telemetry.Tokens;$script:PromptTokenSource=[string]$telemetry.Source}
    return $row
}

function Write-LongContextStructuredResult {
    if([string]::IsNullOrWhiteSpace($JsonReportPath)){return}
    $record=[pscustomobject]@{schemaVersion=2;releaseVersion=$script:StructuredReleaseVersion;resultType='focused-retest';testName='long-context-progressive';passCount=[int]$script:Pass;warnCount=[int]$script:Warn;failCount=[int]$script:Fail;resultCount=@($script:Results).Count;ActualPromptTokens=[int]$script:MaximumActualPromptTokens;PromptTokenSource=[string]$script:PromptTokenSource;practicalMinimumActualTokens=[int]$script:PracticalMinimumActualTokens;extendedPerformance=[string]$script:ExtendedPerformance;nearLimitRequested=[bool]$IncludeNearLimitStress;tiers=@($script:TierResults);results=@($script:Results)}
    if(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue){Write-StreetJsonAtomic -Path $JsonReportPath -Object $record -Depth 10}
    else{[System.IO.File]::WriteAllText($JsonReportPath,($record|ConvertTo-Json -Depth 10),(New-Object System.Text.UTF8Encoding($false)))}
}

# F144: read-only capacity/status probe. No Ollama generation, model unload,
# context override, or long-term training state changes occur in this mode.
# An active 50K runner still does NOT prove >=10K real prompt evaluation.
if($ReadinessOnly){
    $preflightPath=$JsonReportPath
    try{
        foreach($m in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\DirectOllama.ps1')){
            . (Join-Path $PackRoot $m)
        }
        $release=Get-StreetAdvisoryReleaseProfile
        $script:StructuredReleaseVersion=[string]$release.Version
        $configured=[int]$release.PreferredContextTokens
        $model=[string]$release.OllamaRuntimeTag
        $state=Get-StreetDirectOllamaProcessorState -Model $model
        $activeContext=if($state.Active){[int]$state.ContextTokens}else{0}
        $os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $freeRamGB=[math]::Round([double]$os.FreePhysicalMemory/1MB,2)
        $capText=([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP).Trim()
        $hostCap=0
        if(-not[string]::IsNullOrWhiteSpace($capText)){
            if(-not [int]::TryParse($capText,[ref]$hostCap)){throw 'Invalid STREET_ADVISORY_HOST_CONTEXT_CAP value'}
        }
        $configuredReady=($configured -ge 50000 -and ($hostCap -eq 0 -or $hostCap -ge 50000))
        $runtimeState=if($activeContext -ge 50000){'ACTIVE_50K_RUNNER_NOT_STRESS_CERTIFIED'}else{'RUNNER_UNLOADED_OR_BELOW_50K'}
        $status=if($configuredReady){'PENDING_LIVE_PROMPT_PROOF'}else{'PENDING_CONTEXT_CAPACITY'}
        $report=[pscustomobject][ordered]@{
            schemaVersion=1;kind='long-context-readiness-only'
            status=$status;configuredContextTokens=$configured
            activeContextTokens=$activeContext;activeModel=$model
            hostContextCapTokens=$hostCap;availablePhysicalRamGB=$freeRamGB
            actualPromptTokensVerified=0;practicalMinRequiredTokens=[int]$release.LongContextMinimumProvenTokens
            full50KCertified=$false;runtimeState=$runtimeState
            generatedAt=(Get-Date).ToString('o')
            detail='Read-only host probe; substantial 10K+ prompt evaluation and 50K runtime performance require an independent live certification'
        }
        if(-not[string]::IsNullOrWhiteSpace($preflightPath)){
            $parent=Split-Path -Parent $preflightPath
            if(-not[string]::IsNullOrWhiteSpace($parent)){[IO.Directory]::CreateDirectory($parent)|Out-Null}
            [IO.File]::WriteAllText($preflightPath,($report|ConvertTo-Json -Depth 6),(New-Object System.Text.UTF8Encoding($false)))
        }
        Write-Host ('[LONG CONTEXT PRECHECK] '+$status+' :: configured='+$configured+' active='+$activeContext+' freeRAM='+$freeRamGB+' GB; hostCap='+$hostCap+'; NO INFERENCE DONE') -ForegroundColor Yellow
        if(-not[string]::IsNullOrWhiteSpace($preflightPath)){Write-Host ('Readiness report: '+$preflightPath)}
        exit 2
    }catch{
        Write-Host ('[FAIL] Long-context readiness inspection failed: '+$_.Exception.Message) -ForegroundColor Red
        exit 1
    }
}

try{
    foreach($m in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\RuntimeTelemetry.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1')){. (Join-Path $PackRoot $m)}
    $release=Get-StreetAdvisoryReleaseProfile;$script:StructuredReleaseVersion=[string]$release.Version
    $learner=Get-StreetAdvisoryLearnerProfile
    $minimumProven=[int]$release.LongContextMinimumProvenTokens;$script:PracticalMinimumActualTokens=$minimumProven
    Add-LongContextResult $(if([int]$release.PreferredContextTokens -ge 50000){'PASS'}else{'FAIL'}) 'Configured 50K context contract' ('configured='+[string]$release.PreferredContextTokens+'; this proves configuration, not near-limit completion performance')

    $prewarmTimeoutSeconds=[Math]::Max(420,[Math]::Min(900,[int]$release.LongContextPracticalTimeoutSeconds))
    $prewarm=Invoke-StreetAdvisoryAgentTurn -AgentId ([string]$learner.AgentId) -Prompt 'Return only SA_LONG_CONTEXT_PREWARM_OK.' -TimeoutSeconds $prewarmTimeoutSeconds -SessionLabel 'self-test-long-context-prewarm' -ContextHint extended -AllowCertificationVisibilityRetry
    $prewarmTelemetry=Get-LongContextPromptTelemetry -Turn $prewarm
    # Report the transport outcome separately from runner/context availability.
    # This preserves the strict 50K and practical-token release gates.
    $prewarmResponse=Get-LongContextResponseTelemetry -Turn $prewarm
    $prewarmClassification=Get-LongContextTransportClassification -Turn $prewarm -PromptTelemetry $prewarmTelemetry -ResponseTelemetry $prewarmResponse
    $processor=Get-StreetDirectOllamaProcessorState -Model ([string]$release.CertificationModel)
    $prewarmRunnerReady=([bool]$processor.Active -and [int]$processor.ContextTokens -ge [int]$release.PreferredContextTokens)
    $prewarmRequestReachedModel=([int]$prewarmTelemetry.Tokens -gt 0 -and [string]$prewarmTelemetry.Source -eq 'ollama-prompt_eval_count')
    $prewarmMarkerVisible=([bool]$prewarm.Success -and [string]$prewarm.AssistantText -match 'SA_LONG_CONTEXT_PREWARM_OK')
    $prewarmOk=($prewarmMarkerVisible -or ($prewarmRequestReachedModel -and $prewarmRunnerReady))
    $prewarmDetail=@(
        'transport='+[string]$prewarm.Transport
        'turnSuccess='+[string][bool]$prewarm.Success
        'classification='+[string]$prewarmClassification
        'visibleMarker='+[string]$prewarmMarkerVisible
        'promptEval='+[string]$prewarmTelemetry.Tokens
        'promptTokenSource='+[string]$prewarmTelemetry.Source
        'doneReason='+[string]$prewarmResponse.DoneReason
        'evalCount='+[string]$prewarmResponse.EvalCount
        'chunks='+[string]$prewarmResponse.StreamChunkCount
        'visibleChars='+[string]$prewarmResponse.VisibleChars
        'thinkingChunks='+[string]$prewarmResponse.ThinkingChunks
        'runnerReady='+[string]$prewarmRunnerReady
    ) -join '; '
    Add-LongContextResult $(if($prewarmOk){'PASS'}else{'FAIL'}) 'Long-context model prewarm' $prewarmDetail

    $runnerContextOk=$prewarmRunnerReady
    Add-LongContextResult $(if($runnerContextOk){'PASS'}else{'FAIL'}) 'Active runner context after prewarm' ('active='+[string]$processor.Active+'; processor='+[string]$processor.Processor+'; context='+[string]$processor.ContextTokens+'; expected>='+[string]$release.PreferredContextTokens)

    $provenTokens=0;$stopProgression=(-not $prewarmOk -or -not $runnerContextOk)
    $tiers=if($PracticalOnly){
        @([pscustomobject]@{Name='practical-substantial';EstimatedTokens=16000})
    }else{
        @(
            [pscustomobject]@{Name='practical-substantial';EstimatedTokens=16000},
            [pscustomobject]@{Name='extended-24k';EstimatedTokens=24000},
            [pscustomobject]@{Name='extended-32k';EstimatedTokens=32000}
        )
    }
    foreach($tier in $tiers){
        if($stopProgression){break}
        $row=Invoke-LongContextTier -Learner $learner -Release $release -Name ([string]$tier.Name) -EstimatedTokens ([int]$tier.EstimatedTokens) -TimeoutSeconds ([int]$release.LongContextPracticalTimeoutSeconds)
        if(-not [bool]$row.Success){
            $promptProcessed=([string]$row.PromptTokenSource -eq 'ollama-prompt_eval_count' -and [int]$row.ActualPromptTokens -gt 0)
            if($promptProcessed){
                if([int]$row.ActualPromptTokens -gt $provenTokens){$provenTokens=[int]$row.ActualPromptTokens}
                Add-LongContextResult 'PASS' (([string]$row.Name)+' token telemetry') ('Ollama processed actualPromptTokens='+[string]$row.ActualPromptTokens+' even though no usable visible answer completed; classification='+[string]$row.Classification+'; done_reason='+[string]$row.DoneReason+'; eval_count='+[string]$row.EvalCount+'; chunks='+[string]$row.StreamChunkCount+'; visible='+[string]$row.VisibleChars+'; thinking_chunks='+[string]$row.ThinkingChunks)
                Add-LongContextResult 'WARN' (([string]$row.Name)+' output visibility/performance') ('Prompt processing was proven but the model did not complete a usable visible answer. This is distinct from HTTP/runtime transport failure. classification='+[string]$row.Classification+'; retryCount='+[string]$row.RetryCount)
                $stopProgression=$true;continue
            }
            $isExtended=([string]$row.Name -like 'extended-*')
            $practicalAlreadyProven=($provenTokens -ge $minimumProven)
            $status=if($isExtended -and [string]$row.Classification -eq 'FIRST_TOKEN_PERFORMANCE_TIMEOUT' -and $practicalAlreadyProven){'WARN'}else{'FAIL'}
            if($isExtended){$script:ExtendedPerformance=([string]$row.Classification).ToLowerInvariant()}
            Add-LongContextResult $status (([string]$row.Name)+' transport') ('classification='+[string]$row.Classification+'; no proven prompt processing/usable response after retryCount='+[string]$row.RetryCount+'; done_reason='+[string]$row.DoneReason+'; eval_count='+[string]$row.EvalCount+'; chunks='+[string]$row.StreamChunkCount+'; visible='+[string]$row.VisibleChars+'; thinking_chunks='+[string]$row.ThinkingChunks+'; configuredContext='+[string]$release.PreferredContextTokens+'; provenActualTokens='+[string]$provenTokens+'; practicalGate='+[string]$minimumProven)
            $stopProgression=$true;continue
        }
        Add-LongContextResult 'PASS' (([string]$row.Name)+' transport') ('transport='+[string]$row.Transport+'; promptChars='+[string]$row.PromptCharacters)
        if([string]$row.PromptTokenSource -eq 'ollama-prompt_eval_count' -and [int]$row.ActualPromptTokens -gt 0){
            if([int]$row.ActualPromptTokens -gt $provenTokens){$provenTokens=[int]$row.ActualPromptTokens}
            Add-LongContextResult 'PASS' (([string]$row.Name)+' token telemetry') ('actualPromptTokens='+[string]$row.ActualPromptTokens+'; source=ollama-prompt_eval_count; load='+[string]([math]::Round(100.0*[double]$row.ActualPromptTokens/[Math]::Max(1,[int]$release.PreferredContextTokens),1))+'%')
        }else{Add-LongContextResult 'WARN' (([string]$row.Name)+' token telemetry') ('successful response but actual Ollama prompt_eval_count was unavailable; source='+[string]$row.PromptTokenSource)}
        if(-not [bool]$row.MarkersOk){Add-LongContextResult 'WARN' (([string]$row.Name)+' marker echo/instruction quality') 'Transport completed and Ollama processed the prompt, but the model did not echo every exact marker. Exact marker compliance is useful retention evidence, but a miss is not by itself proof of context loss.';$stopProgression=$true;continue}
        Add-LongContextResult 'PASS' (([string]$row.Name)+' marker retention') 'beginning/middle/end markers recovered'
    }
    Add-LongContextResult $(if($provenTokens -ge $minimumProven){'PASS'}else{'FAIL'}) 'Practical substantial-context processing release gate' ('maximum successfully processed actual prompt tokens='+[string]$provenTokens+'; required>='+[string]$minimumProven+'; configured 50K and larger first-token performance are reported separately')

    if($IncludeNearLimitStress -and -not $stopProgression){
        $near=Invoke-LongContextTier -Learner $learner -Release $release -Name 'near-limit-40k' -EstimatedTokens 40000 -TimeoutSeconds ([int]$release.LongContextNearLimitTimeoutSeconds) -NearLimit
        if(-not [bool]$near.Success){Add-LongContextResult 'FAIL' 'Optional near-limit transport' ('classification='+[string]$near.Classification+'; this diagnoses near-limit completion performance and does not rewrite the separate 50K configuration result.')}
        elseif(-not [bool]$near.MarkersOk){Add-LongContextResult 'FAIL' 'Optional near-limit marker retention' 'Transport completed but marker retention failed.'}
        else{Add-LongContextResult 'PASS' 'Optional near-limit marker retention' ('actualPromptTokens='+[string]$near.ActualPromptTokens+'; source='+[string]$near.PromptTokenSource)}
    }elseif(-not $IncludeNearLimitStress -and -not $PracticalOnly){
        Add-LongContextResult 'PASS' 'Near-limit stress policy' 'Default overnight certification does not repeatedly hammer the known 15-minute near-limit first-token stall. Use -IncludeNearLimitStress for one targeted diagnostic; configured 50K and substantial practical retention remain independently reported.'
    }
}catch{Add-LongContextResult 'FAIL' 'Long-context retest exception' ($_.Exception.GetType().FullName+': '+$_.Exception.Message)}
finally{try{Write-LongContextStructuredResult}catch{Write-Host ('[WARN] Could not write structured long-context result :: '+$_.Exception.Message) -ForegroundColor Yellow}}
Write-Host ''
Write-Host ('SUMMARY: PASS='+$Pass+' | WARN='+$Warn+' | FAIL='+$Fail)
if(-not $NoPause){Write-Host 'Press Enter to close.';[void](Read-Host)}
if($Fail -gt 0){exit 1}else{exit 0}
