function Get-StreetOpenClawPrimaryModelValue {
    param($ModelValue)
    if ($null -eq $ModelValue) { return '' }
    if ($ModelValue -is [string]) { return ([string]$ModelValue).Trim() }
    if ($ModelValue -is [System.Collections.IDictionary]) {
        foreach ($key in @($ModelValue.Keys)) {
            if ([string]$key -ieq 'primary') { return ([string]$ModelValue[$key]).Trim() }
        }
    }
    if ($ModelValue.PSObject -and $null -ne $ModelValue.PSObject.Properties['primary']) {
        return ([string]$ModelValue.primary).Trim()
    }
    return ''
}

function Get-StreetDirectOllamaModelForAgent {
    param([Parameter(Mandatory=$true)][string]$AgentId)
    $resolvedAgentId = $AgentId
    if (Get-Command Get-StreetOpenClawAgents -ErrorAction SilentlyContinue) {
        $agents = @(Get-StreetOpenClawAgents)
        if (Get-Command Resolve-StreetOpenClawAgentId -ErrorAction SilentlyContinue) {
            $candidate = Resolve-StreetOpenClawAgentId -AgentId $AgentId -Agents $agents
            if (-not [string]::IsNullOrWhiteSpace([string]$candidate)) { $resolvedAgentId = $candidate }
        }
        foreach ($agent in $agents) {
            $id = if (Get-Command Get-StreetOpenClawAgentIdValue -ErrorAction SilentlyContinue) { Get-StreetOpenClawAgentIdValue -Agent $agent } elseif ($null -ne $agent.PSObject.Properties['id']) { [string]$agent.id } elseif ($null -ne $agent.PSObject.Properties['agentId']) { [string]$agent.agentId } else { '' }
            if ($id -ieq $resolvedAgentId) {
                $modelValue = if ($null -ne $agent.PSObject.Properties['model']) { $agent.model } else { $null }
                $model = Get-StreetOpenClawPrimaryModelValue -ModelValue $modelValue
                if (-not [string]::IsNullOrWhiteSpace($model)) { return ($model -replace '^ollama/','') }
            }
        }
    }
    if (Get-Command Invoke-StreetOpenClawCapture -ErrorAction SilentlyContinue) {
        $capture=Invoke-StreetOpenClawCapture -Arguments @('models','status','--agent',$resolvedAgentId)
        if ($capture.Output -match '(?im)\bollama/([^\s\r\n]+)') { return [string]$Matches[1] }
    }
    return ''
}

function Get-StreetDirectOllamaInstalledModels {
    # One bounded /api/tags request is both the health check and the model list.
    # Avoid a duplicate tags probe and avoid `ollama list`, which can block when
    # the local service is unhealthy.
    try {
        $apiTimeout=8
        if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){try{$apiTimeout=[int](Get-StreetAdvisoryReleaseProfile).OllamaApiTimeoutSeconds}catch{}}
        $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        $tags=Invoke-RestMethod -Uri ($baseUri+'/api/tags') -Method Get -TimeoutSec $apiTimeout -ErrorAction Stop
        $names=@()
        if($null -ne $tags -and $null -ne $tags.PSObject.Properties['models']){
            foreach($model in @($tags.models)){
                if($null -ne $model -and $null -ne $model.PSObject.Properties['name'] -and -not [string]::IsNullOrWhiteSpace([string]$model.name)){$names+=[string]$model.name}
                elseif($null -ne $model -and $null -ne $model.PSObject.Properties['model'] -and -not [string]::IsNullOrWhiteSpace([string]$model.model)){$names+=[string]$model.model}
            }
        }
        return @($names|Select-Object -Unique)
    } catch {
        return @()
    }
}


function Get-StreetDirectOllamaVisibleText {
    param($Response)
    if($null -eq $Response){return ''}
    try{
        if($null -ne $Response.PSObject -and $null -ne $Response.PSObject.Properties['message'] -and $null -ne $Response.message){
            $message=$Response.message
            if($null -ne $message.PSObject -and $null -ne $message.PSObject.Properties['content']){
                $content=[string]$message.content
                if(-not [string]::IsNullOrWhiteSpace($content)){return $content.Trim()}
            }
        }
        # /api/generate style responses use `response`. This is visible assistant text,
        # unlike DeepSeek reasoning/thinking fields, which must never be surfaced as the answer.
        if($null -ne $Response.PSObject -and $null -ne $Response.PSObject.Properties['response']){
            $content=[string]$Response.response
            if(-not [string]::IsNullOrWhiteSpace($content)){return $content.Trim()}
        }
    }catch{}
    return ''
}

# Preserve a bounded Ollama HTTP error body. A bare 500 hides whether the runner
# rejected a context allocation or failed to load a GPU backend. Do not log
# prompts or dump unbounded server responses into the operator ledger.
function Get-StreetDirectOllamaHttpFailureDetail {
    param([Parameter(Mandatory=$true)][System.Exception]$Exception)
    $cursor=$Exception
    for($depth=0;$depth -lt 4 -and $null -ne $cursor;$depth++){
        if($cursor -is [System.Net.WebException] -and $null -ne $cursor.Response){
            $serverResponse=$cursor.Response
            $status=if($serverResponse -is [System.Net.HttpWebResponse]){[int]$serverResponse.StatusCode}else{0}
            $text=''
            $stream=$null;$reader=$null
            try{
                $stream=$serverResponse.GetResponseStream()
                if($null -ne $stream){
                    $reader=New-Object IO.StreamReader($stream,[Text.Encoding]::UTF8)
                    $buffer=New-Object char[] 2048
                    $count=$reader.Read($buffer,0,$buffer.Length)
                    if($count -gt 0){$text=(-join $buffer[0..($count-1)])}
                }
            }catch{}finally{
                if($null -ne $reader){try{$reader.Dispose()}catch{}}
                elseif($null -ne $stream){try{$stream.Dispose()}catch{}}
            }
            $text=($text -replace '[\x00-\x1F]+',' ').Trim()
            if($text.Length -gt 700){$text=$text.Substring(0,700)}
            return ('Ollama HTTP '+$status+$(if($text){'; server detail: '+$text}else{'; no response body'}))
        }
        $cursor=$cursor.InnerException
    }
    return ''
}

function Invoke-StreetDirectOllamaJsonStreamMonitored {
    param(
        [Parameter(Mandatory=$true)][string]$Uri,
        [Parameter(Mandatory=$true)][string]$BodyJson,
        [ValidateRange(1,3600)][int]$TimeoutSeconds,
        [ValidateRange(1,3600)][int]$NoFirstChunkSeconds=180,
        [ValidateRange(1,3600)][int]$ChunkStallSeconds=120,
        [ValidateRange(1,120)][int]$ProgressIntervalSeconds=10,
        [ValidateRange(1,10)][int]$AttemptNumber=1,
        [DateTime]$OverallStartedUtc=[DateTime]::MinValue,
        [ValidateRange(0,3600)][int]$OverallTimeoutSeconds=0,
        [scriptblock]$ProgressAction=$null,
        [switch]$AllowConsoleControl,
        [string]$RuntimeRunId=''
    )
    if($OverallStartedUtc -eq [DateTime]::MinValue){$OverallStartedUtc=[DateTime]::UtcNow}
    if($OverallTimeoutSeconds -le 0){$OverallTimeoutSeconds=$TimeoutSeconds}
    $requestStartedUtc=[DateTime]::UtcNow
    $progressState=[pscustomobject]@{LastProgressUtc=[DateTime]::MinValue}
    $lastChunkUtc=[DateTime]::MinValue
    $chunkCount=0;$visibleChars=0;$thinkingChunks=0;$firstChunkSeconds=-1;$lastChunkSeconds=-1
    $visible=New-Object System.Text.StringBuilder
    $request=[System.Net.HttpWebRequest]::Create($Uri)
    $request.Method='POST';$request.ContentType='application/json';$request.Accept='application/x-ndjson, application/json';$request.KeepAlive=$true
    $request.ReadWriteTimeout=[Math]::Max(1000,[int]$TimeoutSeconds*1000);$request.Timeout=[Math]::Max(1000,[int]$TimeoutSeconds*1000)
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($BodyJson);$request.ContentLength=[long]$bytes.Length

    function Send-StreetDirectOllamaProgress {
        param([string]$Stage)
        $now=[DateTime]::UtcNow;$elapsed=[Math]::Max(0,($now-$OverallStartedUtc).TotalSeconds);$remaining=[Math]::Max(0,[double]$OverallTimeoutSeconds-$elapsed)
        if($null -ne $ProgressAction -and ($progressState.LastProgressUtc -eq [DateTime]::MinValue -or ($now-$progressState.LastProgressUtc).TotalSeconds -ge $ProgressIntervalSeconds)){
            $progressState.LastProgressUtc=$now
            $p=[pscustomobject]@{Attempt=$AttemptNumber;Stage=$Stage;ElapsedSeconds=[int][Math]::Floor($elapsed);RemainingSeconds=[int][Math]::Ceiling($remaining);TimeoutSeconds=[int]$OverallTimeoutSeconds;ChunkCount=[int]$chunkCount;VisibleChars=[int]$visibleChars;ThinkingChunks=[int]$thinkingChunks;FirstChunkSeconds=[int]$firstChunkSeconds;LastChunkSeconds=[int]$lastChunkSeconds;NoFirstChunkSeconds=[int]$NoFirstChunkSeconds;ChunkStallSeconds=[int]$ChunkStallSeconds}
            try{& $ProgressAction $p}catch{}
        }
    }
    function Test-StreetDirectOllamaStop {
        param([string]$Stage)
        $now=[DateTime]::UtcNow;$requestElapsed=[Math]::Max(0,($now-$requestStartedUtc).TotalSeconds);$overallElapsed=[Math]::Max(0,($now-$OverallStartedUtc).TotalSeconds);$overallRemaining=[Math]::Max(0,[double]$OverallTimeoutSeconds-$overallElapsed)
        $stallKind=''
        if($requestElapsed -ge $TimeoutSeconds -or $overallRemaining -le 0){$stallKind='TOTAL_BUDGET'}
        elseif($chunkCount -eq 0 -and $requestElapsed -ge $NoFirstChunkSeconds){$stallKind='NO_FIRST_CHUNK'}
        elseif($chunkCount -gt 0 -and $lastChunkUtc -ne [DateTime]::MinValue -and ($now-$lastChunkUtc).TotalSeconds -ge $ChunkStallSeconds){$stallKind='CHUNK_STALL'}
        if(-not[string]::IsNullOrWhiteSpace($stallKind)){
            try{$request.Abort()}catch{}
            $first=if($firstChunkSeconds -ge 0){[string]$firstChunkSeconds+'s'}else{'none'}
            throw (New-Object System.TimeoutException -ArgumentList @('Direct Ollama streaming stall. stallKind='+$stallKind+'; stage='+$Stage+'; firstChunk='+$first+'; chunks='+[string]$chunkCount+'; visibleChars='+[string]$visibleChars+'; thinkingChunks='+[string]$thinkingChunks+'; totalBudget='+[string]$OverallTimeoutSeconds+'s.'))
        }
        $control=''
        if(-not [string]::IsNullOrWhiteSpace($RuntimeRunId) -and (Get-Command Get-StreetActiveTurnStopRequest -CommandType Function -ErrorAction SilentlyContinue)){
            try{
                $stopRequest=Get-StreetActiveTurnStopRequest -RunId $RuntimeRunId
                if($null -ne $stopRequest -and $null -ne $stopRequest.PSObject.Properties['action']){$control=([string]$stopRequest.action).ToUpperInvariant()}
            }catch{}
        }
        if([string]::IsNullOrWhiteSpace($control) -and $AllowConsoleControl -and (Get-Command Read-StreetConsoleControlHotkey -CommandType Function -ErrorAction SilentlyContinue)){$control=Read-StreetConsoleControlHotkey}
        if($control -in @('RESTART','DASHBOARD','QUIT','PAUSE')){
            try{$request.Abort()}catch{}
            if(Get-Command New-StreetControlException -CommandType Function -ErrorAction SilentlyContinue){throw (New-StreetControlException -Action $control -Message ('STREET_CONTROL_'+$control+' requested during direct Ollama generation.'))}
            throw ('STREET_CONTROL_'+$control+' requested during direct Ollama generation.')
        }
        Send-StreetDirectOllamaProgress -Stage $Stage
    }

    $requestStream=$null;$response=$null;$reader=$null
    try{
        $requestStreamAsync=$request.BeginGetRequestStream($null,$null)
        while(-not [bool]$requestStreamAsync.IsCompleted){Test-StreetDirectOllamaStop -Stage 'opening-request-stream';Start-Sleep -Milliseconds 100}
        $requestStream=$request.EndGetRequestStream($requestStreamAsync)
        $requestStream.Write($bytes,0,$bytes.Length);$requestStream.Flush();$requestStream.Dispose();$requestStream=$null

        $responseAsync=$request.BeginGetResponse($null,$null)
        while(-not [bool]$responseAsync.IsCompleted){Test-StreetDirectOllamaStop -Stage 'waiting-response-headers';Start-Sleep -Milliseconds 100}
        $response=$request.EndGetResponse($responseAsync)
        $reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8)
        $finalChunk=$null
        while($true){
            $lineTask=$reader.ReadLineAsync()
            while(-not [bool]$lineTask.IsCompleted){Test-StreetDirectOllamaStop -Stage 'waiting-stream-chunk';Start-Sleep -Milliseconds 100}
            if($lineTask.IsCanceled){throw 'Direct Ollama streaming read was cancelled.'}
            if($lineTask.IsFaulted){throw ('Direct Ollama streaming read failed: '+[string]$lineTask.Exception.GetBaseException().Message)}
            $lineValue=$lineTask.Result;if($null -eq $lineValue){break};$line=[string]$lineValue;if([string]::IsNullOrWhiteSpace($line)){continue}
            try{$chunk=$line|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Direct Ollama stream returned invalid JSON: '+[string]$_.Exception.Message)}
            if($null -ne $chunk.PSObject.Properties['error'] -and -not[string]::IsNullOrWhiteSpace([string]$chunk.error)){throw ('Ollama stream error: '+[string]$chunk.error)}
            $chunkCount++;$lastChunkUtc=[DateTime]::UtcNow;$elapsedNow=[int][Math]::Floor(($lastChunkUtc-$requestStartedUtc).TotalSeconds);if($firstChunkSeconds -lt 0){$firstChunkSeconds=$elapsedNow};$lastChunkSeconds=$elapsedNow
            $piece='';try{if($null -ne $chunk.PSObject.Properties['message'] -and $null -ne $chunk.message -and $null -ne $chunk.message.PSObject.Properties['content']){$piece=[string]$chunk.message.content}elseif($null -ne $chunk.PSObject.Properties['response']){$piece=[string]$chunk.response}}catch{};if($piece.Length -gt 0){[void]$visible.Append($piece);$visibleChars=$visible.Length}
            try{if($null -ne $chunk.PSObject.Properties['message'] -and $null -ne $chunk.message -and $null -ne $chunk.message.PSObject.Properties['thinking'] -and -not[string]::IsNullOrWhiteSpace([string]$chunk.message.thinking)){$thinkingChunks++}}catch{}
            Send-StreetDirectOllamaProgress -Stage 'streaming'
            $done=$false;try{if($null -ne $chunk.PSObject.Properties['done']){$done=[bool]$chunk.done}}catch{}
            if($done){$finalChunk=$chunk;break}
        }
        if($null -eq $finalChunk){$first=if($firstChunkSeconds -ge 0){[string]$firstChunkSeconds+'s'}else{'none'};throw ('Direct Ollama stream ended before done=true. firstChunk='+$first+'; chunks='+[string]$chunkCount+'; visibleChars='+[string]$visibleChars+'; thinkingChunks='+[string]$thinkingChunks+'.')}
        $result=[ordered]@{message=[pscustomobject]@{role='assistant';content=$visible.ToString()};done=$true;stream_chunk_count=[int]$chunkCount;stream_visible_chars=[int]$visibleChars;stream_thinking_chunks=[int]$thinkingChunks;stream_first_chunk_seconds=[int]$firstChunkSeconds;stream_last_chunk_seconds=[int]$lastChunkSeconds}
        foreach($name in @('model','done_reason','total_duration','load_duration','prompt_eval_count','prompt_eval_duration','eval_count','eval_duration')){try{if($null -ne $finalChunk.PSObject.Properties[$name]){$result[$name]=$finalChunk.$name}}catch{}}
        return [pscustomobject]$result
    }catch{
        $controlAction='';if(Get-Command Get-StreetControlActionFromException -CommandType Function -ErrorAction SilentlyContinue){try{$controlAction=Get-StreetControlActionFromException -Exception $_.Exception}catch{}}
        if(-not[string]::IsNullOrWhiteSpace($controlAction)){throw}
        if($_.Exception -is [System.TimeoutException]){throw}
        $httpDetail=Get-StreetDirectOllamaHttpFailureDetail -Exception $_.Exception
        $detail=if([string]::IsNullOrWhiteSpace($httpDetail)){[string]$_.Exception.Message}else{$httpDetail+' | '+[string]$_.Exception.Message}
        throw ('Direct Ollama streaming HTTP request failed: '+$detail)
    }finally{
        if($null -ne $requestStream){try{$requestStream.Dispose()}catch{}}
        if($null -ne $reader){try{$reader.Dispose()}catch{}}
        if($null -ne $response){try{$response.Dispose()}catch{}}
    }
}

function Invoke-StreetDirectOllamaQuickChat {
    param(
        [Parameter(Mandatory=$true)][string]$Model,
        [Parameter(Mandatory=$true)][string]$SystemPrompt,
        [Parameter(Mandatory=$true)][string]$UserPrompt,
        [int]$ContextTokens=50000,[int]$MaxOutputTokens=512,[string]$KeepAlive='15m',[int]$TimeoutSeconds=600,
        [int]$NoFirstChunkSeconds=180,[int]$ChunkStallSeconds=120,[int]$ModelResetWaitSeconds=20,
        [scriptblock]$ProgressAction=$null,[switch]$AllowConsoleControl,[switch]$ResetModelOnStall,[switch]$InferenceMutexAlreadyHeld
    )
    if($ContextTokens -lt 2048){throw 'Quick-chat context must be at least 2048 tokens.'};if($MaxOutputTokens -lt 64){throw 'Quick-chat output budget must be at least 64 tokens.'};if($TimeoutSeconds -lt 1){throw 'Quick-chat timeout must be positive.'}
    $attempts=@([pscustomobject]@{System=$SystemPrompt;MaxOutput=$MaxOutputTokens},[pscustomobject]@{System=($SystemPrompt+' IMPORTANT: Return the visible final answer immediately, keep internal reasoning brief, and never return the token NO_REPLY.');MaxOutput=$MaxOutputTokens})
    $overallStartedUtc=[DateTime]::UtcNow;$lastResponse=$null;$runnerRecovered=$false
    for($attempt=0;$attempt -lt $attempts.Count;$attempt++){
        $elapsed=[Math]::Max(0,([DateTime]::UtcNow-$overallStartedUtc).TotalSeconds);$remaining=[int][Math]::Floor([double]$TimeoutSeconds-$elapsed);if($remaining -le 0){throw ('Quick chat did not finish within the total '+[string]$TimeoutSeconds+'-second wall-clock budget across all attempts.')}
        $spec=$attempts[$attempt]
        $body=[ordered]@{model=$Model;messages=@([ordered]@{role='system';content=[string]$spec.System},[ordered]@{role='user';content=$UserPrompt});stream=$true;think=$false;keep_alive=$KeepAlive;options=[ordered]@{num_ctx=$ContextTokens;num_predict=[int]$spec.MaxOutput}}
        try{
            $baseUri=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
            $lastResponse=Invoke-StreetDirectOllamaJsonStreamMonitored -Uri ($baseUri+'/api/chat') -BodyJson ($body|ConvertTo-Json -Depth 8 -Compress) -TimeoutSeconds $remaining -NoFirstChunkSeconds $NoFirstChunkSeconds -ChunkStallSeconds $ChunkStallSeconds -AttemptNumber ($attempt+1) -OverallStartedUtc $overallStartedUtc -OverallTimeoutSeconds $TimeoutSeconds -ProgressAction $ProgressAction -AllowConsoleControl:$AllowConsoleControl
        }catch{
            $controlAction='';if(Get-Command Get-StreetControlActionFromException -CommandType Function -ErrorAction SilentlyContinue){try{$controlAction=Get-StreetControlActionFromException -Exception $_.Exception}catch{}}
            $msg=[string]$_.Exception.Message
            if(-not[string]::IsNullOrWhiteSpace($controlAction)){
                if($ResetModelOnStall -and (Get-Command Reset-StreetOllamaModelRunner -CommandType Function -ErrorAction SilentlyContinue)){try{[void](Reset-StreetOllamaModelRunner -Model $Model -WaitSeconds $ModelResetWaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld)}catch{}}
                throw
            }
            $isStall=($msg -match '(?i)stallKind=|timed out|timeout|wall-clock budget|exceeded the bounded|stream ended before done=true|Ollama stream error')
            if($isStall -and $ResetModelOnStall -and $attempt -eq 0){
                $reset=$null
                if(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue){
                    $reset=Repair-StreetOllamaAfterOwnedTurnFailure -Model $Model -WaitSeconds $ModelResetWaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld
                }elseif(Get-Command Reset-StreetOllamaModelRunner -CommandType Function -ErrorAction SilentlyContinue){
                    $reset=Reset-StreetOllamaModelRunner -Model $Model -WaitSeconds $ModelResetWaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld
                }
                if($null -ne $reset -and [bool]$reset.Success){$runnerRecovered=$true;continue}
                $resetDetail=if($null -eq $reset){'No owned-runner recovery helper is available.'}else{[string]$reset.Detail}
                throw ('Quick chat stalled and fresh-runner recovery failed before the one retry. '+$resetDetail+' Original: '+$msg)
            }
            if($isStall){
                if($ResetModelOnStall){
                    $cleanup=$null
                    if(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue){
                        try{$cleanup=Repair-StreetOllamaAfterOwnedTurnFailure -Model $Model -WaitSeconds $ModelResetWaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld}catch{}
                    }elseif(Get-Command Reset-StreetOllamaModelRunner -CommandType Function -ErrorAction SilentlyContinue){
                        try{$cleanup=Reset-StreetOllamaModelRunner -Model $Model -WaitSeconds $ModelResetWaitSeconds -InferenceMutexAlreadyHeld:$InferenceMutexAlreadyHeld}catch{}
                    }
                    if($null -eq $cleanup -or -not [bool]$cleanup.Success){
                        $cleanupDetail=if($null -eq $cleanup){'No cleanup helper returned a result.'}else{[string]$cleanup.Detail}
                        throw ('Quick chat final stall cleanup could not prove a clean Ollama state. '+$cleanupDetail+' Original: '+$msg)
                    }
                }
                throw ('Quick chat generation did not finish within the total '+[string]$TimeoutSeconds+'-second ceiling. stream=true; context='+[string]$ContextTokens+'. Detail: '+$msg)
            }
            throw ('Quick chat could not complete the local Ollama API request: '+$msg)
        }
        $content=Get-StreetDirectOllamaVisibleText -Response $lastResponse;$silentReply=(-not[string]::IsNullOrWhiteSpace($content) -and [regex]::IsMatch($content,'(?i)^\s*NO_REPLY\s*$'))
        if(-not[string]::IsNullOrWhiteSpace($content) -and -not $silentReply){$totalElapsed=[Math]::Max(0,([DateTime]::UtcNow-$overallStartedUtc).TotalSeconds);return [pscustomobject]@{Success=$true;Content=$content;Response=$lastResponse;Retried=($attempt -gt 0);Attempts=($attempt+1);ElapsedSeconds=[int][Math]::Ceiling($totalElapsed);RunnerRecovered=$runnerRecovered}}
    }
    $eval=if($null -ne $lastResponse -and $null -ne $lastResponse.PSObject.Properties['eval_count']){[string]$lastResponse.eval_count}else{'unknown'};$reason=if($null -ne $lastResponse -and $null -ne $lastResponse.PSObject.Properties['done_reason']){[string]$lastResponse.done_reason}else{'unknown'}
    $failureClass=if($reason -ieq 'length'){'CONTENT_OUTPUT_BUDGET'}else{'VISIBLE_ANSWER_MISSING'}
    throw ('Quick chat returned no usable visible assistant message within one total bounded wall-clock budget (blank or reserved NO_REPLY). failure_class='+$failureClass+'; eval_count='+$eval+'; done_reason='+$reason+'; max_output='+[string]$MaxOutputTokens+'.')
}

function Get-StreetDirectOllamaProcessorState {
    param([Parameter(Mandatory=$true)][string]$Model,[int]$CliTimeoutSeconds=10)
    $apiTimeout=8
    if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){try{$apiTimeout=[int](Get-StreetAdvisoryReleaseProfile).OllamaApiTimeoutSeconds}catch{}}

    # Normal path: reuse the structured /api/ps helper. It already exposes model
    # name, context length, VRAM/total size, and keepalive, so spawning `ollama ps`
    # solely for the same facts is unnecessary overhead.
    if(Get-Command Get-StreetOllamaRunningModels -CommandType Function -ErrorAction SilentlyContinue){
        $running=Get-StreetOllamaRunningModels -TimeoutSeconds $apiTimeout
        if(-not $running.Success){return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error=('Ollama /api/ps is unavailable: '+[string]$running.Error)}}
        $detail=$null
        foreach($item in @($running.Details)){
            $name=[string]$item.Name
            $matchesModel=if(Get-Command Test-StreetOllamaModelIdentity -CommandType Function -ErrorAction SilentlyContinue){Test-StreetOllamaModelIdentity -Candidate $name -Expected $Model}else{$name -ieq $Model -or ($Model.IndexOf(':') -lt 0 -and $name.StartsWith($Model+':',[System.StringComparison]::OrdinalIgnoreCase))}
            if($matchesModel){$detail=$item;break}
        }
        if($null -eq $detail){return [pscustomobject]@{Success=$true;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error='Model is not active in Ollama /api/ps.'}}
        $processor=[string]$detail.Processor
        $gpuOnly=($processor -match '(?i)^100%\s+GPU$')
        return [pscustomobject]@{Success=$true;Active=$true;GpuOnly=$gpuOnly;Processor=$processor;ContextTokens=[int64]$detail.ContextLength;Error=''}
    }

    # Compatibility fallback for a rare standalone caller that loaded this file
    # without RuntimeTelemetry.ps1. Keep it bounded and read-only.
    $portableOllama=[string]$env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH;$cmd=$null;if(-not[string]::IsNullOrWhiteSpace($portableOllama) -and (Test-Path -LiteralPath $portableOllama -PathType Leaf)){$cmd=[pscustomobject]@{Source=$portableOllama;Path=$portableOllama}}else{$cmd=Get-Command ollama.exe -ErrorAction SilentlyContinue;if($null -eq $cmd){$cmd=Get-Command ollama -ErrorAction SilentlyContinue}}
    if($null -eq $cmd){return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error='Ollama command not found.'}}
    if($CliTimeoutSeconds -lt 3){$CliTimeoutSeconds=3}
    $exe=[string]$cmd.Source;if([string]::IsNullOrWhiteSpace($exe)){$exe=[string]$cmd.Path}
    if([string]::IsNullOrWhiteSpace($exe)){return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error='Could not resolve Ollama executable path.'}}
    $proc=$null
    try{
        $psi=New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName=$exe;$psi.Arguments='ps';$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.WorkingDirectory=$(if(Get-Command Get-StreetOllamaNeutralWorkingDirectory -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaNeutralWorkingDirectory}else{[System.IO.Path]::GetTempPath()});$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
        # Windows PowerShell/.NET variants differ on these optional encoding setters; redirected byte/text capture still works if unavailable.
        try{$psi.StandardOutputEncoding=[System.Text.Encoding]::UTF8;$psi.StandardErrorEncoding=[System.Text.Encoding]::UTF8}catch{}
        $proc=New-Object System.Diagnostics.Process;$proc.StartInfo=$psi
        if(-not $proc.Start()){throw 'ollama ps did not start.'}
        if(-not $proc.WaitForExit($CliTimeoutSeconds*1000)){
            try{$proc.Kill()}catch{}
            return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error=('ollama ps exceeded the bounded '+[string]$CliTimeoutSeconds+' second diagnostic timeout.')}
        }
        $stdout=$proc.StandardOutput.ReadToEnd();$stderr=$proc.StandardError.ReadToEnd();$ec=[int]$proc.ExitCode
    }catch{return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error=('ollama ps failed: '+$_.Exception.Message)}}
    finally{if($null -ne $proc){try{$proc.Dispose()}catch{}}}
    $lines=@(($stdout+[Environment]::NewLine+$stderr) -split '\r?\n'|Where-Object{-not [string]::IsNullOrWhiteSpace($_)})
    if($ec -ne 0){return [pscustomobject]@{Success=$false;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error=($lines -join ' ')}}
    $target=$null
    foreach($line in $lines){
        $parts=@($line.Trim() -split '\s+'|Where-Object{$_})
        if($parts.Count -lt 2 -or $parts[0] -ieq 'NAME'){continue}
        $matchesCliModel=if(Get-Command Test-StreetOllamaModelIdentity -CommandType Function -ErrorAction SilentlyContinue){Test-StreetOllamaModelIdentity -Candidate ([string]$parts[0]) -Expected $Model}else{[string]$parts[0] -ieq $Model -or ($Model.IndexOf(':') -lt 0 -and ([string]$parts[0]).StartsWith($Model+':',[System.StringComparison]::OrdinalIgnoreCase))}
        if($matchesCliModel){$target=$parts;break}
    }
    if($null -eq $target){return [pscustomobject]@{Success=$true;Active=$false;GpuOnly=$false;Processor='';ContextTokens=0;Error='Model is not active in ollama ps.'}}
    $processor='';$context=0;$gpuOnly=$false
    for($i=0;$i -lt $target.Count;$i++){
        if($target[$i] -match '^\d+%(?:/\d+%)?$' -and $i+1 -lt $target.Count -and $target[$i+1] -match '^(GPU|CPU|CPU/GPU)$'){
            $processor=$target[$i]+' '+$target[$i+1];$gpuOnly=($target[$i] -eq '100%' -and $target[$i+1] -eq 'GPU')
            if($i+2 -lt $target.Count){[void][int]::TryParse([string]$target[$i+2],[ref]$context)}
            break
        }
    }
    return [pscustomobject]@{Success=$true;Active=$true;GpuOnly=$gpuOnly;Processor=$processor;ContextTokens=$context;Error=''}
}

# F151: durable completed-inference witness. /api/ps is a *current residency*
# snapshot, not the historical identity of a finished inference.
# A missing or inconsistent response witness can NEVER certify synthesis.
function Test-StreetCompletedOllamaSynthesisProof {
    param(
        [Parameter(Mandatory=$true)][string]$Model,
        $Capture,$Parsed,
        [string]$Transport='',
        [int]$RequestedContextTokens=0
    )
    $evidence=[ordered]@{Success=$false;Reason='';ServerModel='';PromptEvalCount=0;EvalCount=0;RequestedContextTokens=$RequestedContextTokens}
    if($Transport -cne 'direct-ollama'){$evidence.Reason='NOT_DIRECT_OLLAMA';return [pscustomobject]$evidence}
    if($null -eq $Capture -or $null -eq $Parsed -or -not [bool]$Parsed.ModelOk){$evidence.Reason='MODEL_NOT_OK';return [pscustomobject]$evidence}
    if($RequestedContextTokens -lt 2048){$evidence.Reason='REQUESTED_CONTEXT_MISSING';return [pscustomobject]$evidence}
    $result=$null
    try{$result=$Capture.Response}catch{}
    if($null -eq $result){$evidence.Reason='MISSING_STREAM_RESPONSE';return [pscustomobject]$evidence}
    if(-not [bool]$result.done){$evidence.Reason='STREAM_NOT_DONE';return [pscustomobject]$evidence}
    $serverModel=[string]$result.model
    $evidence.ServerModel=$serverModel
    if([string]::IsNullOrWhiteSpace($serverModel)){$evidence.Reason='SERVER_MODEL_NOT_RECORDED';return [pscustomobject]$evidence}
    $matchesModel=if(Get-Command Test-StreetOllamaModelIdentity -CommandType Function -ErrorAction SilentlyContinue){
        Test-StreetOllamaModelIdentity -Candidate $serverModel -Expected $Model
    }else{
        ($serverModel -ieq $Model -or ($Model.IndexOf(':') -lt 0 -and $serverModel.StartsWith(($Model+':'),[StringComparison]::OrdinalIgnoreCase)))
    }
    if(-not $matchesModel){$evidence.Reason='SERVER_MODEL_MISMATCH';return [pscustomobject]$evidence}
    $promptEval=0;$evalCount=0;$visible=0;$chunks=0
    try{$promptEval=[int]$result.prompt_eval_count;$evalCount=[int]$result.eval_count;$visible=[int]$result.stream_visible_chars;$chunks=[int]$result.stream_chunk_count}catch{}
    $evidence.PromptEvalCount=$promptEval;$evidence.EvalCount=$evalCount
    if($promptEval -le 0 -or $evalCount -le 0 -or $visible -le 0 -or $chunks -le 0){
        $evidence.Reason='NO_AUTHORITATIVE_STREAM_USAGE';return [pscustomobject]$evidence
    }
    $evidence.Success=$true;$evidence.Reason='OLLAMA_COMPLETED_MATCHED_MODEL_STREAM'
    return [pscustomobject]$evidence
}
