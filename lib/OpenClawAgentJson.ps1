function Test-StreetSilentReplyToken {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    return [regex]::IsMatch($Text,'(?i)^\s*NO_REPLY\s*$')
}

function Test-StreetExplicitAssistantFailure {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $true }
    return ($Text.Trim() -match '(?i)^(LLM request failed\.?|LLM request timed out\.?|Request timed out before a response was generated\.?|Model request failed\.?|Provider request failed\.?)$')
}

function Get-StreetPropertyRecursive {
    param($Value,[string[]]$Names,[int]$Depth=0)
    if ($null -eq $Value -or $Depth -gt 16) { return $null }
    if ($Value -is [string]) { return $null }
    foreach ($name in $Names) {
        try {
            $p = $Value.PSObject.Properties[$name]
            if ($null -ne $p -and $null -ne $p.Value) { return $p.Value }
        } catch {}
    }
    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in $Value.Keys) {
            $r=Get-StreetPropertyRecursive -Value $Value[$key] -Names $Names -Depth ($Depth+1)
            if ($null -ne $r) { return $r }
        }
    } elseif ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string])) {
        foreach ($item in $Value) {
            $r=Get-StreetPropertyRecursive -Value $item -Names $Names -Depth ($Depth+1)
            if ($null -ne $r) { return $r }
        }
    } else {
        try {
            foreach ($p in $Value.PSObject.Properties) {
                $r=Get-StreetPropertyRecursive -Value $p.Value -Names $Names -Depth ($Depth+1)
                if ($null -ne $r) { return $r }
            }
        } catch {}
    }
    return $null
}

function Get-StreetTopLevelProperty {
    param($Value,[string]$Name)
    if ($null -eq $Value) { return $null }
    try {
        if ($Value -is [System.Collections.IDictionary]) {
            foreach ($key in $Value.Keys) {
                if ([string]$key -ieq $Name) { return $Value[$key] }
            }
            return $null
        }
        $property = $Value.PSObject.Properties[$Name]
        if ($null -ne $property) { return $property.Value }
    } catch {}
    return $null
}

function Get-StreetPayloadCollectionText {
    param($Payloads)
    if ($null -eq $Payloads) {
        return [pscustomobject]@{ Text=''; Count=0 }
    }

    $parts=@()
    $count=0
    foreach ($payload in @($Payloads)) {
        if ($null -eq $payload) { continue }
        $count++
        $textValue=Get-StreetTopLevelProperty -Value $payload -Name 'text'
        if ($textValue -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$textValue)) {
            $parts += ([string]$textValue).Trim()
            continue
        }
        $contentValue=Get-StreetTopLevelProperty -Value $payload -Name 'content'
        if ($contentValue -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$contentValue)) {
            $parts += ([string]$contentValue).Trim()
        }
    }

    return [pscustomobject]@{
        Text = (($parts -join [Environment]::NewLine).Trim())
        Count = $count
    }
}

function Get-StreetAssistantTextRecursive {
    param($Value,[int]$Depth=0)
    if ($null -eq $Value -or $Depth -gt 18) { return '' }
    foreach ($name in @('assistantText','assistant_text','responseText','response_text','finalText','final_text','final')) {
        try {
            $p=$Value.PSObject.Properties[$name]
            if ($null -ne $p -and $p.Value -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$p.Value)) {
                return [string]$p.Value
            }
        } catch {}
    }
    foreach ($name in @('payloads','message','content','text','output','response','result')) {
        try {
            $p=$Value.PSObject.Properties[$name]
            if ($null -ne $p) {
                if ($p.Value -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$p.Value)) { return [string]$p.Value }
                $nested=Get-StreetAssistantTextRecursive -Value $p.Value -Depth ($Depth+1)
                if (-not [string]::IsNullOrWhiteSpace($nested)) { return $nested }
            }
        } catch {}
    }
    if ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string])) {
        $parts=@()
        foreach ($item in $Value) {
            $nested=Get-StreetAssistantTextRecursive -Value $item -Depth ($Depth+1)
            if (-not [string]::IsNullOrWhiteSpace($nested)) { $parts += $nested.Trim() }
        }
        return (($parts -join [Environment]::NewLine).Trim())
    }
    return ''
}

function Get-StreetAssistantProjection {
    param($Json)
    if ($null -eq $Json) {
        return [pscustomobject]@{ Text=''; Source='none'; PayloadCount=0 }
    }

    # OpenClaw's stable headless JSON envelope exposes top-level `final` and
    # `payloads[].text`. Gateway-backed `openclaw agent --json` may preserve
    # the same visible payloads under `result.payloads`. Read those explicit
    # locations before any legacy recursive fallback so metadata text cannot
    # be mistaken for the assistant answer.
    $finalValue=Get-StreetTopLevelProperty -Value $Json -Name 'final'
    if ($finalValue -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$finalValue)) {
        return [pscustomobject]@{ Text=([string]$finalValue).Trim(); Source='final'; PayloadCount=0 }
    }

    $topPayloads=Get-StreetTopLevelProperty -Value $Json -Name 'payloads'
    $topProjection=Get-StreetPayloadCollectionText -Payloads $topPayloads
    if (-not [string]::IsNullOrWhiteSpace([string]$topProjection.Text)) {
        return [pscustomobject]@{ Text=[string]$topProjection.Text; Source='payloads'; PayloadCount=[int]$topProjection.Count }
    }

    $resultValue=Get-StreetTopLevelProperty -Value $Json -Name 'result'
    if ($null -ne $resultValue) {
        $resultFinal=Get-StreetTopLevelProperty -Value $resultValue -Name 'final'
        if ($resultFinal -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$resultFinal)) {
            return [pscustomobject]@{ Text=([string]$resultFinal).Trim(); Source='result.final'; PayloadCount=0 }
        }

        $resultPayloads=Get-StreetTopLevelProperty -Value $resultValue -Name 'payloads'
        $resultProjection=Get-StreetPayloadCollectionText -Payloads $resultPayloads
        if (-not [string]::IsNullOrWhiteSpace([string]$resultProjection.Text)) {
            return [pscustomobject]@{ Text=[string]$resultProjection.Text; Source='result.payloads'; PayloadCount=[int]$resultProjection.Count }
        }

        $resultMeta=Get-StreetTopLevelProperty -Value $resultValue -Name 'meta'
        if ($null -ne $resultMeta) {
            foreach ($name in @('finalAssistantVisibleText','finalAssistantRawText')) {
                $metaText=Get-StreetTopLevelProperty -Value $resultMeta -Name $name
                if ($metaText -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$metaText)) {
                    return [pscustomobject]@{ Text=([string]$metaText).Trim(); Source=('result.meta.' + $name); PayloadCount=0 }
                }
            }
        }
    }

    $topMeta=Get-StreetTopLevelProperty -Value $Json -Name 'meta'
    if ($null -ne $topMeta) {
        foreach ($name in @('finalAssistantVisibleText','finalAssistantRawText')) {
            $metaText=Get-StreetTopLevelProperty -Value $topMeta -Name $name
            if ($metaText -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$metaText)) {
                return [pscustomobject]@{ Text=([string]$metaText).Trim(); Source=('meta.' + $name); PayloadCount=0 }
            }
        }
    }

    $legacy=Get-StreetAssistantTextRecursive -Value $Json
    if (-not [string]::IsNullOrWhiteSpace($legacy)) {
        return [pscustomobject]@{ Text=$legacy.Trim(); Source='legacy-recursive'; PayloadCount=0 }
    }
    return [pscustomobject]@{ Text=''; Source='none'; PayloadCount=0 }
}

function Get-StreetOpenClawErrorProjection {
    param($Json)
    $errorValue=$null
    if ($null -ne $Json) {
        $errorValue=Get-StreetTopLevelProperty -Value $Json -Name 'error'
        if ($null -eq $errorValue) {
            $resultValue=Get-StreetTopLevelProperty -Value $Json -Name 'result'
            if ($null -ne $resultValue) { $errorValue=Get-StreetTopLevelProperty -Value $resultValue -Name 'error' }
        }
        if ($null -eq $errorValue) {
            $metaValue=Get-StreetTopLevelProperty -Value $Json -Name 'meta'
            if ($null -ne $metaValue) { $errorValue=Get-StreetTopLevelProperty -Value $metaValue -Name 'error' }
        }
    }

    $message=''
    $kind=''
    if ($null -ne $errorValue) {
        if ($errorValue -is [string]) {
            $message=([string]$errorValue).Trim()
        } else {
            $messageValue=Get-StreetTopLevelProperty -Value $errorValue -Name 'message'
            $kindValue=Get-StreetTopLevelProperty -Value $errorValue -Name 'kind'
            if ($null -ne $messageValue) { $message=([string]$messageValue).Trim() }
            if ($null -ne $kindValue) { $kind=([string]$kindValue).Trim() }
        }
    }
    return [pscustomobject]@{ Message=$message; Kind=$kind }
}


function Get-StreetIntegerValue {
    param($Value)
    $number=0
    if($null -ne $Value){[void][int]::TryParse(([string]$Value).Trim(),[ref]$number)}
    return $number
}

function Get-StreetOpenClawCompletionState {
    param($Json)
    if($null -eq $Json){return [pscustomobject]@{StopReason='';OutputTokens=0;Truncated=$false}}

    # OpenClaw/provider versions have used several names/locations for the terminal
    # reason. Search the structured envelope without relying on one exact version.
    $reasonValue=Get-StreetPropertyRecursive -Value $Json -Names @('stopReason','stop_reason','finishReason','finish_reason','done_reason','doneReason')
    $reason=if($null -eq $reasonValue){''}else{([string]$reasonValue).Trim()}

    $outputTokens=0
    $usage=Get-StreetPropertyRecursive -Value $Json -Names @('usage')
    if($null -ne $usage){
        foreach($name in @('output','outputTokens','output_tokens','completionTokens','completion_tokens')){
            $candidate=Get-StreetTopLevelProperty -Value $usage -Name $name
            $value=Get-StreetIntegerValue $candidate
            if($value -gt 0){$outputTokens=$value;break}
        }
    }
    if($outputTokens -le 0){
        $candidate=Get-StreetPropertyRecursive -Value $Json -Names @('outputTokens','output_tokens','completionTokens','completion_tokens','eval_count')
        $outputTokens=Get-StreetIntegerValue $candidate
    }

    $truncated=($reason -match '(?i)^(length|max[_ -]?tokens?|token[_ -]?limit|output[_ -]?limit|context[_ -]?length)$')
    return [pscustomobject]@{StopReason=$reason;OutputTokens=$outputTokens;Truncated=$truncated}
}

function Get-StreetOpenClawPromptMetrics {
    param($Json)
    if($null -eq $Json){return [pscustomobject]@{Available=$false;EstimatedPromptTokens=0;SystemPromptChars=0;ProjectContextChars=0;NonProjectContextChars=0;SkillsPromptChars=0;ToolSchemaChars=0;CurrentTurnPromptChars=0}}
    $report=Get-StreetTopLevelProperty -Value $Json -Name 'systemPromptReport'
    if($null -eq $report){$report=Get-StreetPropertyRecursive -Value $Json -Names @('systemPromptReport')}
    $system=$null;$skills=$null;$tools=$null;$current=$null
    if($null -ne $report){
        $system=Get-StreetTopLevelProperty -Value $report -Name 'systemPrompt'
        $skills=Get-StreetTopLevelProperty -Value $report -Name 'skills'
        $tools=Get-StreetTopLevelProperty -Value $report -Name 'tools'
        $current=Get-StreetTopLevelProperty -Value $report -Name 'currentTurn'
    }
    $budget=Get-StreetPropertyRecursive -Value $Json -Names @('contextBudgetStatus')
    $estimated=0;if($null -ne $budget){$estimated=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $budget -Name 'estimatedPromptTokens')}
    $systemChars=0;$projectChars=0;$nonProjectChars=0
    if($null -ne $system){
        $systemChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $system -Name 'chars')
        $projectChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $system -Name 'projectContextChars')
        $nonProjectChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $system -Name 'nonProjectContextChars')
    }
    $skillsChars=0;if($null -ne $skills){$skillsChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $skills -Name 'promptChars')}
    $toolChars=0;if($null -ne $tools){$toolChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $tools -Name 'schemaChars')}
    $turnChars=0;if($null -ne $current){$turnChars=Get-StreetIntegerValue (Get-StreetTopLevelProperty -Value $current -Name 'promptChars')}
    return [pscustomobject]@{
        Available=($estimated -gt 0 -or $systemChars -gt 0 -or $skillsChars -gt 0 -or $toolChars -gt 0)
        EstimatedPromptTokens=$estimated
        SystemPromptChars=$systemChars
        ProjectContextChars=$projectChars
        NonProjectContextChars=$nonProjectChars
        SkillsPromptChars=$skillsChars
        ToolSchemaChars=$toolChars
        CurrentTurnPromptChars=$turnChars
    }
}

function ConvertFrom-StreetOpenClawAgentJson {
    param([AllowEmptyString()][string]$Raw,[int]$ExitCode=0)
    $json=$null
    if (Get-Command ConvertFrom-StreetLooseJson -ErrorAction SilentlyContinue) {
        $json=ConvertFrom-StreetLooseJson -Text $Raw
    } else {
        try { $json=$Raw | ConvertFrom-Json -ErrorAction Stop } catch {}
    }

    $projection=Get-StreetAssistantProjection -Json $json
    $assistant=[string]$projection.Text
    $assistantSource=[string]$projection.Source
    $payloadCount=[int]$projection.PayloadCount
    if ([string]::IsNullOrWhiteSpace($assistant) -and $ExitCode -eq 0 -and $Raw -notmatch '^\s*[\{\[]') {
        $assistant=$Raw.Trim()
        if (-not [string]::IsNullOrWhiteSpace($assistant)) { $assistantSource='plain-stdout' }
    }

    $envelopeStatus=''
    $topLevelOk=$null
    if ($null -ne $json) {
        $statusValue=Get-StreetTopLevelProperty -Value $json -Name 'status'
        if ($null -eq $statusValue) {
            $resultValue=Get-StreetTopLevelProperty -Value $json -Name 'result'
            if ($null -ne $resultValue) { $statusValue=Get-StreetTopLevelProperty -Value $resultValue -Name 'status' }
        }
        if ($null -ne $statusValue) { $envelopeStatus=([string]$statusValue).Trim() }
        $topLevelOk=Get-StreetTopLevelProperty -Value $json -Name 'ok'
    }

    $errorProjection=Get-StreetOpenClawErrorProjection -Json $json
    $errorMessage=[string]$errorProjection.Message
    $errorKind=[string]$errorProjection.Kind

    $toolSummary = if ($null -ne $json) { Get-StreetPropertyRecursive -Value $json -Names @('toolSummary','tool_summary') } else { $null }
    $toolCallsValue = if ($null -ne $toolSummary) { Get-StreetPropertyRecursive -Value $toolSummary -Names @('toolCalls','tool_calls','calls','count') } else { $null }
    if ($null -eq $toolCallsValue -and $null -ne $json) { $toolCallsValue=Get-StreetPropertyRecursive -Value $json -Names @('toolCalls','tool_calls') }
    $toolCalls=0
    if ($toolCallsValue -is [System.Array]) {
        $toolCalls=@($toolCallsValue).Count
    } else {
        [void][int]::TryParse([string]$toolCallsValue,[ref]$toolCalls)
    }
    $tools=@()
    $toolsValue = if ($null -ne $toolSummary) { Get-StreetPropertyRecursive -Value $toolSummary -Names @('toolsUsed','tools_used','tools') } else { $null }
    if ($null -eq $toolsValue -and $null -ne $json) { $toolsValue=Get-StreetPropertyRecursive -Value $json -Names @('toolsUsed','tools_used') }
    foreach ($t in @($toolsValue)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$t)) { $tools += [string]$t }
    }

    $completionState=Get-StreetOpenClawCompletionState -Json $json
    $outputTruncated=[bool]$completionState.Truncated

    $explicitFailure = Test-StreetExplicitAssistantFailure -Text $assistant
    $silentReply = Test-StreetSilentReplyToken -Text $assistant
    $statusFailure = (-not [string]::IsNullOrWhiteSpace($envelopeStatus) -and $envelopeStatus -match '(?i)^(error|failed|failure|timeout|aborted|cancelled)$')
    $okFlagFailure = ($topLevelOk -is [bool] -and -not [bool]$topLevelOk)
    # Every Street Advisory controller invocation expects a visible textual result.
    # OpenClaw's reserved NO_REPLY token is therefore a completed-but-unusable turn,
    # not a successful agent answer.  The role runner may retry it once in a fresh session.
    $ok = ($ExitCode -eq 0 -and -not $outputTruncated -and -not $explicitFailure -and -not $silentReply -and -not $statusFailure -and -not $okFlagFailure -and [string]::IsNullOrWhiteSpace($errorMessage) -and -not [string]::IsNullOrWhiteSpace($assistant))

    $summary=''
    if ($outputTruncated) {
        $summary='Model output reached its token limit before a complete answer. stopReason=' + [string]$completionState.StopReason + '; outputTokens=' + [string]$completionState.OutputTokens
    } elseif ($silentReply) {
        $summary='OpenClaw returned reserved silent token NO_REPLY instead of the required visible response.'
    } elseif ($explicitFailure -and -not [string]::IsNullOrWhiteSpace($assistant)) {
        $summary=$assistant.Trim()
    } elseif (-not [string]::IsNullOrWhiteSpace($errorMessage)) {
        $summary=$(if ([string]::IsNullOrWhiteSpace($errorKind)) { $errorMessage } else { $errorKind + ': ' + $errorMessage })
    } elseif ($statusFailure) {
        $summary='OpenClaw status ' + $envelopeStatus
    } elseif ($okFlagFailure) {
        $summary='OpenClaw ok=false'
    } elseif ($ExitCode -ne 0) {
        $summary='OpenClaw exited ' + [string]$ExitCode
    } elseif ([string]::IsNullOrWhiteSpace($assistant)) {
        $summary='assistant text unavailable'
    }

    $promptMetrics=Get-StreetOpenClawPromptMetrics -Json $json

    return [pscustomobject]@{
        ModelOk=$ok
        SilentReply=$silentReply
        AssistantText=$assistant
        AssistantSource=$assistantSource
        PayloadCount=$payloadCount
        Parsed=($null -ne $json)
        ExitCode=$ExitCode
        ToolSummaryAvailable=($null -ne $toolSummary -or $null -ne $toolCallsValue -or $null -ne $toolsValue)
        ToolCalls=$toolCalls
        ToolsUsed=@($tools | Select-Object -Unique)
        Status=$(if(-not [string]::IsNullOrWhiteSpace($envelopeStatus)){$envelopeStatus}elseif($ok){'ok'}else{'failed'})
        Summary=$summary
        ErrorKind=$errorKind
        ErrorMessage=$errorMessage
        StopReason=[string]$completionState.StopReason
        OutputTokens=[int]$completionState.OutputTokens
        OutputTruncated=$outputTruncated
        PromptMetrics=$promptMetrics
        RawJson=$Raw
    }
}
