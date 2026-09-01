function Write-StreetPromptEfficiencyRecord {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$SessionLabel,[Parameter(Mandatory=$true)]$Parsed)
    try{
        if($null -eq $Parsed.PSObject.Properties['PromptMetrics']){return}
        $metrics=$Parsed.PromptMetrics
        if($null -eq $metrics -or -not [bool]$metrics.Available){return}
        $base=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
        $folder=Join-Path ([System.IO.Path]::GetFullPath($base)) 'StreetAdvisoryAI\dashboard'
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $folder -AllowMissingLeaf -Description 'prompt-efficiency log folder')}
        New-Item -ItemType Directory -Path $folder -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $folder -Description 'prompt-efficiency log folder')}
        $path=Join-Path $folder 'prompt-efficiency.jsonl'
        if(Test-Path -LiteralPath $path){$item=Get-Item -LiteralPath $path -Force -ErrorAction Stop;if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){return}}
        $record=[pscustomobject]@{
            at=(Get-Date).ToString('o');agent=$AgentId;sessionLabel=$SessionLabel;success=[bool]$Parsed.ModelOk
            estimatedPromptTokens=[int]$metrics.EstimatedPromptTokens;systemPromptChars=[int]$metrics.SystemPromptChars
            projectContextChars=[int]$metrics.ProjectContextChars;nonProjectContextChars=[int]$metrics.NonProjectContextChars
            skillsPromptChars=[int]$metrics.SkillsPromptChars;toolSchemaChars=[int]$metrics.ToolSchemaChars
            currentTurnPromptChars=[int]$metrics.CurrentTurnPromptChars;assistantChars=([string]$Parsed.AssistantText).Length
            outputTokens=$(if($null -ne $Parsed.PSObject.Properties['OutputTokens']){[int]$Parsed.OutputTokens}else{0});stopReason=$(if($null -ne $Parsed.PSObject.Properties['StopReason']){[string]$Parsed.StopReason}else{''});outputTruncated=$(if($null -ne $Parsed.PSObject.Properties['OutputTruncated']){[bool]$Parsed.OutputTruncated}else{$false})
        }
        $line=($record|ConvertTo-Json -Compress -Depth 4)+[Environment]::NewLine
        [System.IO.File]::AppendAllText($path,$line,(New-Object System.Text.UTF8Encoding($false)))
        $file=Get-Item -LiteralPath $path -ErrorAction Stop
        if($file.Length -gt 524288){
            $lines=@(Get-Content -LiteralPath $path -Tail 200 -Encoding UTF8 -ErrorAction Stop)
            [System.IO.File]::WriteAllText($path,(($lines -join [Environment]::NewLine)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        }
    }catch{}
}

function Get-StreetAdvisoryTurnPolicy {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$SessionLabel)
    $role=if(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId}else{([string]$AgentId).ToLowerInvariant()}
    $label=([string]$SessionLabel).ToLowerInvariant()

    $toolMode='role-default'
    # Controller-supplied workflows have all evidence they need. Keep the role-level
    # tool schema small, but fail closed if a model actually reaches outside the packet.
    if($label -match 'web-research-|unattended-web-|unattended-pdf-|book-final-|regular-louis|regular-caine|periodic-caine|legacy-|calibration-|manual-louis|manual-caine|semantic-plan|street-school-'){$toolMode='controller-supplied'}

    $outputClass='working-brief'
    $guidance='WORKING BRIEF: reason naturally in prose or short bullets. Preserve material evidence, finding, uncertainty, and next action. Be complete but do not pad or manufacture sections.'
    if($label -match 'diagnostic|probe|ping|decision-only|gate-only|missing-only|routing|quick'){
        $outputClass='quick-answer'
        $guidance='QUICK ANSWER: give only the reasoning needed for a reliable decision plus any explicitly requested machine-routing footer. Do not restate the full packet.'
    } elseif(($role -eq 'louis' -and $label -match 'regular-louis|unattended-web-louis|unattended-pdf-louis|legacy-louis') -or ($role -eq 'caine' -and $label -match 'regular-caine|periodic-caine|legacy-caine')){
        $outputClass='quick-answer'
        $guidance='QUICK ANSWER: make the independent review/manager judgment first and explain material evidence or uncertainty briefly. Give one clear legal routing decision when routing is needed, but do not spend tokens satisfying exact headers, Markdown, label spelling, or footer placement unless the caller explicitly says a multi-field machine contract is required. A routing-only review is incomplete when critique was requested. Do not rewrite the underlying report.'
    } elseif($label -match 'book-final-|calibration-caine-deep|improvement'){
        $outputClass='decision-packet'
        $guidance='CONSEQUENTIAL DECISION PACKET: preserve enough reasoning, evidence/provenance, uncertainty, and consequences to support a durable decision. Organization is free; completeness and traceability matter more than brevity.'
    } elseif($label -match 'self-test'){
        # Certification is intentionally compact even when it exercises a working-brief
        # behavior. The prompt itself states the substantive facts that must be proven.
        $outputClass='quick-answer'
        $guidance='CERTIFICATION: prove every requested substantive fact, source/page anchor, numeric limit, and independent judgment. Routing meaning is strict, but presentation is flexible: an unambiguous legal decision may use a simple Decision/Verdict/Recommendation/Action/Outcome label, an indexed case label, or a bare enum unless the prompt explicitly defines a multi-field durable-state contract. Be concise, but never omit a required proof element or substitute generic advice.'
    }

    return [pscustomobject]@{ToolMode=$toolMode;OutputClass=$outputClass;OutputGuidance=$guidance}
}

function Add-StreetAdvisoryTurnPolicyToPrompt {
    param([Parameter(Mandatory=$true)][string]$Prompt,[Parameter(Mandatory=$true)]$Policy)
    $parts=New-Object 'System.Collections.Generic.List[string]'
    $parts.Add('CONTROLLER OUTPUT CLASS: '+[string]$Policy.OutputClass)
    $parts.Add('CONTROLLER OUTPUT POLICY: '+[string]$Policy.OutputGuidance)
    if([string]$Policy.ToolMode -eq 'controller-supplied'){
        $parts.Add('CONTROLLER CAPABILITY CONTRACT: All evidence/data needed for this turn is already supplied. Do not call tools or outside services; answer only from the supplied task/evidence.')
    }
    # Put stable controller policy before the actual assignment. Keeping the current
    # task last materially reduces recency-driven drift in small local models and makes
    # an exact-marker instruction the final machine-facing requirement.
    return ($parts -join [Environment]::NewLine)+[Environment]::NewLine+[Environment]::NewLine+'CURRENT TASK:'+[Environment]::NewLine+$Prompt
}

function Get-StreetAdvisoryControllerOutputBudget {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$SessionLabel,[Parameter(Mandatory=$true)]$ReleaseProfile)
    $role=if(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId}else{([string]$AgentId).ToLowerInvariant()};$label=([string]$SessionLabel).ToLowerInvariant()
    $maxTokens=2048
    if($role -eq 'street'){if($null -ne $ReleaseProfile.PSObject.Properties['LearnerMaxOutputTokens']){$maxTokens=[int]$ReleaseProfile.LearnerMaxOutputTokens}elseif($null -ne $ReleaseProfile.PSObject.Properties['StreetMaxOutputTokens']){$maxTokens=[int]$ReleaseProfile.StreetMaxOutputTokens}}
    elseif($role -eq 'louis' -and $null -ne $ReleaseProfile.PSObject.Properties['LouisMaxOutputTokens']){$maxTokens=[int]$ReleaseProfile.LouisMaxOutputTokens}
    elseif($role -eq 'caine' -and $null -ne $ReleaseProfile.PSObject.Properties['CaineMaxOutputTokens']){$maxTokens=[int]$ReleaseProfile.CaineMaxOutputTokens}
    if($label -match '^self-test-.*compact'){return [Math]::Min($maxTokens,512)}
    if($label -match '(?:decision-only|gate-only|missing-only|routing)$'){return [Math]::Min($maxTokens,256)}
    if($label -match '^legacy-(?:louis-(?:batch-)?review|caine-review)$'){return [Math]::Min($maxTokens,1536)}
    if($label -match '^(?:regular-louis-batch|regular-caine-gate|periodic-caine|manual-louis-review|manual-caine-review|unattended-(?:pdf|web)-louis|street-school-)'){return [Math]::Min($maxTokens,1536)}
    if($label -match '^semantic-plan'){return [Math]::Min($maxTokens,2048)}
    return $maxTokens
}

function ConvertFrom-StreetDirectOllamaControllerCapture {
    param([Parameter(Mandatory=$true)]$Capture,[Parameter(Mandatory=$true)][string]$SystemPrompt,[Parameter(Mandatory=$true)][string]$UserPrompt)
    $response=$null;try{$response=$Capture.Response}catch{}
    $content=if([bool]$Capture.Success){[string]$Capture.Output}else{''}
    $stopReason='';$outputTokens=0;$promptTokens=0
    if($null -ne $response){
        try{if($null -ne $response.PSObject.Properties['done_reason']){$stopReason=[string]$response.done_reason}}catch{}
        try{if($null -ne $response.PSObject.Properties['eval_count']){$outputTokens=[int]$response.eval_count}}catch{}
        try{if($null -ne $response.PSObject.Properties['prompt_eval_count']){$promptTokens=[int]$response.prompt_eval_count}}catch{}
    }
    $truncated=($stopReason -ieq 'length')
    $silent=(-not[string]::IsNullOrWhiteSpace($content) -and [regex]::IsMatch($content,'(?i)^\s*NO_REPLY\s*$'))
    $modelOk=([bool]$Capture.Success -and -not[string]::IsNullOrWhiteSpace($content) -and -not $silent -and -not $truncated)
    $estimatedPromptTokens=if($promptTokens -gt 0){$promptTokens}else{[int][Math]::Ceiling(([double]($SystemPrompt.Length+$UserPrompt.Length))/4.0)}
    $metrics=[pscustomobject]@{Available=$true;EstimatedPromptTokens=$estimatedPromptTokens;SystemPromptChars=$SystemPrompt.Length;ProjectContextChars=0;NonProjectContextChars=$SystemPrompt.Length;SkillsPromptChars=0;ToolSchemaChars=0;CurrentTurnPromptChars=$UserPrompt.Length}
    $timedOut=([bool]$Capture.WatchdogAborted -and [int]$Capture.ExitCode -eq 124)
    $status=if($modelOk){'ok'}elseif($truncated){'output_truncated'}elseif($silent){'silent_reply'}elseif($timedOut){'timeout'}elseif(-not [bool]$Capture.Success){'transport_error'}else{'empty_response'}
    $payloadCount=if([string]::IsNullOrWhiteSpace($content)){0}else{1}
    $summary=if($modelOk){'Direct Ollama controller response parsed successfully.'}elseif($truncated){'Direct Ollama controller response hit the output-token budget.'}elseif($silent){'Direct Ollama controller returned the reserved NO_REPLY token.'}elseif([bool]$Capture.WatchdogAborted){[string]$Capture.WatchdogReason}elseif(-not [bool]$Capture.Success){[string]$Capture.Output}else{'Direct Ollama controller returned no usable visible assistant text.'}
    # Match the small interface surface consumed by workflows that previously saw
    # ConvertFrom-StreetOpenClawAgentJson. This lets transport change without making
    # synthesis/review callers branch on parser implementation details.
    return [pscustomobject]@{Parsed=[bool]$Capture.Success;Status=$status;TimedOut=$timedOut;ModelOk=$modelOk;AssistantText=$content;AssistantSource='direct-ollama';PayloadCount=$payloadCount;OutputTruncated=$truncated;StopReason=$stopReason;OutputTokens=$outputTokens;SilentReply=$silent;ToolSummaryAvailable=$true;ToolCalls=0;ToolsUsed=@();PromptMetrics=$metrics;Summary=$summary;Error=$(if([bool]$Capture.Success){''}else{[string]$Capture.Output});ParserError=''}
}

function Invoke-StreetAdvisoryAgentTurn {
    param(
        [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$Prompt,
        [int]$TimeoutSeconds=0,
        [string]$SessionLabel='turn',
        [switch]$RefuseIfInferenceBusy,
        [switch]$AllowCertificationVisibilityRetry
    )
    if($TimeoutSeconds -lt 0){$TimeoutSeconds=0}
    $controllerDirect=($SessionLabel -notmatch '(?i)^dashboard-chat$')
    $resolvedAgentId=$AgentId
    # Automated/controller work intentionally does not depend on the OpenClaw agent
    # registry. Only human dashboard chat needs an OpenClaw agent id/workspace.
    if(-not $controllerDirect -and (Get-Command Resolve-StreetOpenClawAgentId -ErrorAction SilentlyContinue)){
        $resolvedAgentId=Resolve-StreetOpenClawAgentId -AgentId $AgentId
        if([string]::IsNullOrWhiteSpace([string]$resolvedAgentId)){throw ('Required OpenClaw agent is not registered for dashboard chat: '+$AgentId)}
    }
    $safeLabel=[regex]::Replace([string]$SessionLabel,'[^A-Za-z0-9_-]','-').Trim('-');if([string]::IsNullOrWhiteSpace($safeLabel)){$safeLabel='turn'}
    $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $root=Join-Path $tempRoot ('SA-Role-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path (Join-Path $root 'prompt.txt') -Description 'temporary role-runner artifact')}
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'temporary role-runner directory')}
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $tempRoot -Path $root -Description 'temporary role-runner directory')}
    $promptPath=Join-Path $root 'prompt.txt'

    try{
        if($controllerDirect){
            if(-not(Get-Command Invoke-StreetDirectOllamaControllerCaptureMonitored -CommandType Function -ErrorAction SilentlyContinue)){throw 'Direct controller monitoring is unavailable; refusing to fall back to the OpenClaw bootstrap path for automated work.'}
        }elseif(-not(Get-Command Invoke-StreetOpenClawCaptureMonitored -CommandType Function -ErrorAction SilentlyContinue)){
            throw 'RuntimeTelemetry.ps1 OpenClaw monitoring is required for dashboard chat.'
        }
        $releaseProfile=if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryReleaseProfile}else{$null}
        if($null -eq $releaseProfile){throw 'ReleaseProfile.ps1 is required for Street Advisory model turns.'}
        $heartbeat=[int]$releaseProfile.RuntimeHeartbeatSeconds;$probe=[int]$releaseProfile.OllamaWatchdogProbeSeconds;$threshold=[int]$releaseProfile.OllamaWatchdogFailureThreshold;$modelAbsenceThreshold=[int]$releaseProfile.OllamaWatchdogModelAbsenceThreshold;$recoveryWait=[int]$releaseProfile.OllamaWatchdogRecoveryWaitSeconds;$grace=[int]$releaseProfile.OllamaWatchdogPostRecoveryGraceSeconds
        $watchdogRetriesRemaining=[Math]::Max(0,[int]$releaseProfile.OllamaWatchdogTurnRetryCount);$transportRetriesRemaining=[Math]::Max(0,[int]$releaseProfile.TransportTurnRetryCount);$silentRetriesRemaining=[Math]::Max(0,[int]$releaseProfile.SilentReplyRetryCount);$truncationRetriesRemaining=[Math]::Max(0,[int]$releaseProfile.TruncationRetryCount)
        $infrastructureRetriesRemaining=[Math]::Max($watchdogRetriesRemaining,$transportRetriesRemaining)
        if($SessionLabel -match '(?i)^self-test-'){$watchdogRetriesRemaining=0;$transportRetriesRemaining=0;$silentRetriesRemaining=if($AllowCertificationVisibilityRetry){1}else{0};$truncationRetriesRemaining=0;$infrastructureRetriesRemaining=0}
        if($SessionLabel -match '(?i)^legacy-(?:louis-(?:batch-)?review|caine-review)$' -or $SessionLabel -match '(?i)(?:decision-only|gate-only|missing-only|routing)$'){$watchdogRetriesRemaining=0}
        $disableRecovery=($null -ne $releaseProfile.PSObject.Properties['OllamaAutoRecovery'] -and -not [bool]$releaseProfile.OllamaAutoRecovery)
        $expectedModel=[string]$releaseProfile.CertificationModel;$runtimeModel=[string]$releaseProfile.OllamaRuntimeTag;$modelResetWait=[Math]::Max(3,[int]$releaseProfile.OllamaModelResetWaitSeconds)
        $directNoFirst=if($null -ne $releaseProfile.PSObject.Properties['ControllerDirectNoFirstChunkSeconds']){[int]$releaseProfile.ControllerDirectNoFirstChunkSeconds}else{300}
        $directChunkStall=if($null -ne $releaseProfile.PSObject.Properties['ControllerDirectChunkStallSeconds']){[int]$releaseProfile.ControllerDirectChunkStallSeconds}else{180}
        $turnPolicy=Get-StreetAdvisoryTurnPolicy -AgentId $AgentId -SessionLabel $SessionLabel
        $basePrompt=Add-StreetAdvisoryTurnPolicyToPrompt -Prompt $Prompt -Policy $turnPolicy
        $coachingEligible=($SessionLabel -notmatch '(?i)calibration|self-test|diagnostic|probe|ping|semantic-plan|^legacy-|^dashboard-chat$')
        if($coachingEligible -and (Get-Command Get-StreetAdvisoryActiveCoachingBlock -CommandType Function -ErrorAction SilentlyContinue)){
            $role=if(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId}else{([string]$AgentId).ToLowerInvariant()}
            if($role -in @('street','louis','caine')){$coaching=Get-StreetAdvisoryActiveCoachingBlock -Role $role;if(-not[string]::IsNullOrWhiteSpace([string]$coaching)){$basePrompt='ACTIVE CONTROLLER COACHING (bounded; never override the CURRENT TASK below):'+[Environment]::NewLine+$coaching+[Environment]::NewLine+[Environment]::NewLine+$basePrompt}}
        }
        $directSystem=''
        if($controllerDirect){
            $role=if(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId}else{([string]$AgentId).ToLowerInvariant()}
            if($role -notin @('street','louis','caine')){throw ('Direct controller route supports only the configured learner, Louis, and Caine; got '+$AgentId+'.')}
            if(Get-Command Get-StreetAdvisoryControllerRoleSystemPrompt -CommandType Function -ErrorAction SilentlyContinue){$directSystem=Get-StreetAdvisoryControllerRoleSystemPrompt -Role $role}else{$directSystem='STREET ADVISORY CONTROLLER TURN. Treat the current user/task message as the only assignment. Answer it directly from supplied evidence. Do not use tools or older conversational context.'}
        }
        $maxOutputTokens=Get-StreetAdvisoryControllerOutputBudget -AgentId $AgentId -SessionLabel $SessionLabel -ReleaseProfile $releaseProfile
        $activePrompt=$basePrompt;$last=$null

        while($true){
            $session=''
            if($controllerDirect){
                $session='direct:'+([string]$AgentId).ToLowerInvariant()+':'+$safeLabel+'-'+[Guid]::NewGuid().ToString('N')
                $diagnosticPrompt='SYSTEM PROMPT:'+[Environment]::NewLine+$directSystem+[Environment]::NewLine+[Environment]::NewLine+'CURRENT TASK:'+[Environment]::NewLine+$activePrompt
                [System.IO.File]::WriteAllText($promptPath,$diagnosticPrompt,(New-Object System.Text.UTF8Encoding($false)))
                $capture=Invoke-StreetDirectOllamaControllerCaptureMonitored -Model $runtimeModel -SystemPrompt $directSystem -UserPrompt $activePrompt -AgentId $AgentId -SessionLabel $SessionLabel -PromptPath $promptPath -ContextTokens ([int]$releaseProfile.PreferredContextTokens) -MaxOutputTokens $maxOutputTokens -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -NoFirstChunkSeconds $directNoFirst -ChunkStallSeconds $directChunkStall -RequestedTimeoutSeconds $TimeoutSeconds -OllamaRecoveryWaitSeconds $recoveryWait -DisableOllamaAutoRecovery:$disableRecovery -RefuseIfInferenceBusy:$RefuseIfInferenceBusy
                $parsed=ConvertFrom-StreetDirectOllamaControllerCapture -Capture $capture -SystemPrompt $directSystem -UserPrompt $activePrompt
            }else{
                [System.IO.File]::WriteAllText($promptPath,$activePrompt,(New-Object System.Text.UTF8Encoding($false)))
                $session='agent:'+$resolvedAgentId+':'+$safeLabel+'-'+[Guid]::NewGuid().ToString('N')
                $agentArguments=@('agent','--agent',$resolvedAgentId,'--session-key',$session,'--message-file',$promptPath,'--thinking','off','--timeout',[string]$TimeoutSeconds,'--json')
                $capture=Invoke-StreetOpenClawCaptureMonitored -Arguments $agentArguments -AgentId $AgentId -SessionLabel $SessionLabel -HeartbeatSeconds $heartbeat -OllamaProbeSeconds $probe -OllamaFailureThreshold $threshold -ModelAbsenceAbortThreshold $modelAbsenceThreshold -OllamaRecoveryWaitSeconds $recoveryWait -PostRecoveryGraceSeconds $grace -ExpectedModel $expectedModel -DisableOllamaAutoRecovery:$disableRecovery -RefuseIfInferenceBusy:$RefuseIfInferenceBusy
                $parsed=ConvertFrom-StreetOpenClawAgentJson -Raw ([string]$capture.Output) -ExitCode ([int]$capture.ExitCode)
            }

            if($null -ne $capture.PSObject.Properties['Cancelled'] -and [bool]$capture.Cancelled){
                $action=if($null -ne $capture.PSObject.Properties['ControlAction']){([string]$capture.ControlAction).ToUpperInvariant()}else{'DASHBOARD'}
                $diagnostic=if($null -ne $capture.PSObject.Properties['DiagnosticPath']){[string]$capture.DiagnosticPath}else{''}
                if($action -eq 'RESTART'){
                    if(-not $controllerDirect -and $null -ne $capture.PSObject.Properties['GatewayAbortAttempted'] -and [bool]$capture.GatewayAbortAttempted -and -not [bool]$capture.GatewayAbortSucceeded){throw ('RESTART_GATEWAY_ABORT_FAILED: The local request was stopped, but OpenClaw did not confirm Gateway sessions.abort for the owned session. Refusing to start a duplicate turn. '+[string]$capture.GatewayAbortDetail+' Diagnostic: '+$diagnostic)}
                    $nextAction='Read the saved diagnostic, then choose a fresh [R] retry, [Z] dashboard, or [Q] quit below'
                    if(Get-Command Show-StreetTurnDiagnosticSnapshot -CommandType Function -ErrorAction SilentlyContinue){Show-StreetTurnDiagnosticSnapshot -Path $diagnostic -Seconds 0 -NextAction $nextAction}elseif(-not[string]::IsNullOrWhiteSpace($diagnostic)){Write-Host ('[RESTART] Diagnostic saved: '+$diagnostic) -ForegroundColor Yellow}
                    if(-not(Get-Command Read-StreetPostStopChoice -CommandType Function -ErrorAction SilentlyContinue)){throw ('POST_STOP_CHOICE_UNAVAILABLE: The owned request is stopped and the diagnostic is saved, but the post-stop choice helper is unavailable. Refusing an automatic retry. Diagnostic: '+$diagnostic)}
                    $postStopAction=Read-StreetPostStopChoice -DefaultAction 'RESTART'
                    if($postStopAction -in @('DASHBOARD','QUIT')){
                        if(Get-Command Request-StreetAdvisorySafeStop -CommandType Function -ErrorAction SilentlyContinue){[void](Request-StreetAdvisorySafeStop -GraceSeconds ([int]$releaseProfile.StopActiveTurnGraceSeconds) -Action $postStopAction)}
                        if(Get-Command New-StreetControlException -CommandType Function -ErrorAction SilentlyContinue){throw (New-StreetControlException -Action $postStopAction -Message ('STREET_CONTROL_'+$postStopAction+': Operator chose '+$postStopAction+' after reviewing the stopped-turn diagnostic. Diagnostic: '+$diagnostic))}
                        throw ('STREET_CONTROL_'+$postStopAction+': Operator chose '+$postStopAction+' after reviewing the stopped-turn diagnostic. Diagnostic: '+$diagnostic)
                    }
                    if($postStopAction -ne 'RESTART'){throw ('POST_STOP_CHOICE_INVALID: Refusing to retry after unrecognized post-stop action '+[string]$postStopAction+'. Diagnostic: '+$diagnostic)}
                    if(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue){$restartRecovery=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait;if(-not [bool]$restartRecovery.Success){throw ('R restart stopped the owned request, but fresh-runner recovery failed before retry: '+[string]$restartRecovery.Detail)};Write-Host ('[FRESH RUNNER] '+[string]$restartRecovery.Detail) -ForegroundColor DarkYellow}
                    $activePrompt=$basePrompt;Start-Sleep -Milliseconds 500;continue
                }
                if($action -in @('DASHBOARD','QUIT')){if(Get-Command New-StreetControlException -CommandType Function -ErrorAction SilentlyContinue){throw (New-StreetControlException -Action $action -Message ('Control request '+$action+' was received during '+$AgentId+' turn. Diagnostic: '+$diagnostic))};throw ('STREET_CONTROL_'+$action+': Control request '+$action+' was received during '+$AgentId+' turn.')}
            }

            Write-StreetPromptEfficiencyRecord -AgentId $AgentId -SessionLabel $SessionLabel -Parsed $parsed
            $transportFailure=(-not [bool]$parsed.ModelOk -and [string]::IsNullOrWhiteSpace([string]$parsed.AssistantText) -and [int]$capture.ExitCode -in @(124,125))
            $toolContractViolation=(-not $controllerDirect -and [string]$turnPolicy.ToolMode -eq 'controller-supplied' -and [bool]$parsed.ToolSummaryAvailable -and [int]$parsed.ToolCalls -gt 0)
            $last=[pscustomobject]@{Success=([bool]$parsed.ModelOk -and -not $toolContractViolation);Capture=$capture;Parsed=$parsed;AssistantText=[string]$parsed.AssistantText;SessionKey=$session;Transport=$(if($controllerDirect){'direct-ollama'}else{'openclaw'});TransportFailure=$transportFailure;OutputTruncated=([bool]$parsed.OutputTruncated);ToolContractViolation=$toolContractViolation;ToolMode=[string]$turnPolicy.ToolMode;MaxOutputTokens=$maxOutputTokens}

            if($toolContractViolation){Write-Host ('[TOOL CONTRACT] '+$AgentId+' called a tool during a controller-supplied evidence turn. Refusing to treat the answer as valid. tools='+(@($parsed.ToolsUsed)-join ',')) -ForegroundColor Yellow;return $last}
            if($null -ne $parsed.PSObject.Properties['OutputTruncated'] -and [bool]$parsed.OutputTruncated -and $truncationRetriesRemaining -gt 0){$truncationRetriesRemaining--;Write-Host ('[OUTPUT RETRY] '+$AgentId+' reached the model output limit. Retrying the ORIGINAL preserved task once as a tighter complete rewrite.') -ForegroundColor Yellow;$activePrompt=$basePrompt+[Environment]::NewLine+[Environment]::NewLine+'CONTROLLER TRUNCATION RECOVERY: The previous attempt hit the output-token limit. Rewrite the complete answer from the original task/evidence in one coherent response. Preserve every material fact, source/provenance requirement, machine-critical decision/field, calculation, caveat, and conclusion; compress wording and repetition, not substance. Do not continue mid-sentence from the partial answer.';Start-Sleep -Milliseconds 500;continue}
            if($null -ne $parsed.PSObject.Properties['SilentReply'] -and [bool]$parsed.SilentReply -and $silentRetriesRemaining -gt 0){$silentRetriesRemaining--;Write-Host ('[ROLE RETRY] '+$AgentId+' returned NO_REPLY. Retrying once with an explicit visible-response requirement.') -ForegroundColor Yellow;$activePrompt=$basePrompt+[Environment]::NewLine+[Environment]::NewLine+'CONTROLLER VISIBILITY REQUIREMENT: Return a visible textual answer. Never return NO_REPLY. Put the complete answer directly in this response.';Start-Sleep -Milliseconds 500;continue}
            if($last.Success){return $last}

            if($controllerDirect -and ([bool]$capture.WatchdogAborted -or $transportFailure) -and $infrastructureRetriesRemaining -gt 0 -and (([bool]$capture.WatchdogAborted -and $watchdogRetriesRemaining -gt 0) -or ($transportFailure -and -not [bool]$capture.WatchdogAborted -and $transportRetriesRemaining -gt 0))){
                if(-not(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue)){throw 'DIRECT_RECOVERY_UNAVAILABLE: The owned direct request ended, but fresh-runner recovery is unavailable.'}
                $fresh=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait
                if(-not [bool]$fresh.Success){throw ('DIRECT_RECOVERY_FAILED: Fresh-runner recovery could not prove a clean/safe Ollama state. '+[string]$fresh.Detail)}
                if([bool]$capture.WatchdogAborted){$watchdogRetriesRemaining--}else{$transportRetriesRemaining--};$infrastructureRetriesRemaining--
                $diagnostic=if($null -ne $capture.PSObject.Properties['DiagnosticPath']){[string]$capture.DiagnosticPath}else{''}
                Write-Host ('[DIRECT RETRY] '+$AgentId+' owned HTTP turn ended without a usable result. The request was aborted locally and the same 50K model was reset before retrying the ORIGINAL task once. '+[string]$fresh.Detail+$(if([string]::IsNullOrWhiteSpace($diagnostic)){''}else{' Diagnostic: '+$diagnostic})) -ForegroundColor Yellow
                $activePrompt=$basePrompt;Start-Sleep -Seconds 2;continue
            }

            if(-not $controllerDirect -and [bool]$capture.WatchdogAborted -and $watchdogRetriesRemaining -gt 0 -and $infrastructureRetriesRemaining -gt 0){
                $abortVerified=($null -ne $capture.PSObject.Properties['GatewayAbortAttempted'] -and [bool]$capture.GatewayAbortAttempted -and $null -ne $capture.PSObject.Properties['GatewayAbortSucceeded'] -and [bool]$capture.GatewayAbortSucceeded)
                if(-not $abortVerified){$abortDetail=if($null -ne $capture.PSObject.Properties['GatewayAbortDetail']){[string]$capture.GatewayAbortDetail}else{'Gateway abort result was unavailable.'};if(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue){$failedAbortCleanup=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait;if(-not [bool]$failedAbortCleanup.Success){$abortDetail=$abortDetail+' Ollama cleanup also failed: '+[string]$failedAbortCleanup.Detail}};throw ('WATCHDOG_GATEWAY_ABORT_FAILED: OpenClaw did not confirm sessions.abort for the owned Gateway session. A retry could overlap an accepted turn, so Street Advisory fails closed. '+$abortDetail)}
                $fresh=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait;if(-not [bool]$fresh.Success){throw ('WATCHDOG_RECOVERY_FAILED: '+[string]$fresh.Detail)}
                $watchdogRetriesRemaining--;$infrastructureRetriesRemaining--;$activePrompt=$basePrompt;Write-Host ('[WATCHDOG] '+$AgentId+' OpenClaw turn stalled. Gateway abort was confirmed and a fresh 50K runner was prepared before one retry.') -ForegroundColor Yellow;Start-Sleep -Seconds 2;continue
            }
            if(-not $controllerDirect -and $transportFailure -and -not [bool]$capture.WatchdogAborted -and $transportRetriesRemaining -gt 0 -and $infrastructureRetriesRemaining -gt 0){
                if(-not(Get-Command Invoke-StreetOpenClawSessionAbort -CommandType Function -ErrorAction SilentlyContinue)){throw 'TRANSPORT_GATEWAY_ABORT_UNAVAILABLE: Cannot prove the accepted Gateway turn is gone, so automatic retry is unsafe.'}
                $transportAbort=Invoke-StreetOpenClawSessionAbort -SessionKey $session;if(-not [bool]$transportAbort.RpcSucceeded){throw ('TRANSPORT_GATEWAY_ABORT_FAILED: '+[string]$transportAbort.Detail)}
                $fresh=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait;if(-not [bool]$fresh.Success){throw ('TRANSPORT_RECOVERY_FAILED: '+[string]$fresh.Detail)}
                $transportRetriesRemaining--;$infrastructureRetriesRemaining--;$activePrompt=$basePrompt;Write-Host ('[TRANSPORT RETRY] '+$AgentId+' OpenClaw transport failed. Gateway abort was confirmed and a fresh 50K runner was prepared before one retry.') -ForegroundColor Yellow;Start-Sleep -Seconds 2;continue
            }
            if([bool]$capture.WatchdogAborted -or $transportFailure){
                if(-not(Get-Command Repair-StreetOllamaAfterOwnedTurnFailure -CommandType Function -ErrorAction SilentlyContinue)){throw 'TERMINAL_INFRA_CLEANUP_FAILED: Cleanup helper is unavailable.'}
                $terminalCleanup=Repair-StreetOllamaAfterOwnedTurnFailure -Model $runtimeModel -WaitSeconds $modelResetWait
                if(-not [bool]$terminalCleanup.Success){throw ('TERMINAL_INFRA_CLEANUP_FAILED: '+[string]$terminalCleanup.Detail)}
                Write-Host ('[TERMINAL CLEANUP] '+$AgentId+' will not be retried again; the failed owned runner was cleaned before control returns. '+[string]$terminalCleanup.Detail) -ForegroundColor DarkYellow
            }
            return $last
        }
    }finally{
        try{if(Test-Path -LiteralPath $root -PathType Container){if(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $tempRoot -Target $root -Description 'temporary role-runner cleanup')};Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue}}catch{}
    }
}
