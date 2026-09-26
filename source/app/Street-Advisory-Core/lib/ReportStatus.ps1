# Read-only operator view. No model calls, configuration writes, or knowledge promotion.
function Get-StreetReportTokenObservation {
    param([Parameter(Mandatory=$true)]$Record)
    $promptCount=0L;$outputCount=0L;$capacity=0L
    if(-not [long]::TryParse([string]$Record.promptEvalCount,[ref]$promptCount) -or $promptCount -le 0){return $null}
    if(-not [long]::TryParse([string]$Record.outputTokens,[ref]$outputCount) -or $outputCount -lt 0){return $null}
    if(-not [long]::TryParse([string]$Record.selectedContextTokens,[ref]$capacity) -or $capacity -lt 1){$capacity=0L}
    $total=[decimal]$promptCount+[decimal]$outputCount
    return [pscustomobject]@{
        Time=[string]$Record.at;Agent=[string]$Record.agent;Turn=[string]$Record.sessionLabel
        Prompt=$promptCount;Generated=$outputCount;TokenTotal=$total
        Capacity=$(if($capacity -gt 0){$capacity}else{$null})
        Percent=$(if($capacity -gt 0){[Math]::Round(100.0*$total/$capacity,1)}else{$null})
        StopReason=[string]$Record.stopReason
    }
}

function Resolve-StreetReportViewPath {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][string]$Path)
    # Only saved text/JSON artifacts inside the current learner's scope may be opened.
    $full=Assert-StreetPathWithinRoot -Root $Root -Path $Path -Description 'report viewer file'
    if([IO.Path]::GetExtension($full).ToLowerInvariant() -notin @('.md','.txt','.json')){throw 'Only saved text report artifacts may be opened.'}
    [void](Assert-StreetNoReparsePointAncestors -Path $full -Description 'report viewer path')
    $item=Get-Item -LiteralPath $full -Force -ErrorAction Stop
    if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Report must be a regular file.'}
    return $full
}

function Show-StreetReportContextStatus {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)]$LearnerProfile)
    $state=$null
    if(Test-Path -LiteralPath $Paths.State -PathType Leaf){
        $statePath=Resolve-StreetReportViewPath -Root $Paths.AppRoot -Path $Paths.State
        $item=Get-Item -LiteralPath $statePath -ErrorAction Stop
        if($item.Length -gt 33554432){throw 'Learning state exceeds the 32 MiB viewer limit; use the preserved state file for inspection.'}
        $state=[IO.File]::ReadAllText($statePath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    }
    Write-Host ''
    if(Get-Command Get-StreetPendingWebWork -CommandType Function -ErrorAction SilentlyContinue){
        try{
            $pending=@(Get-StreetPendingWebWork -Paths $Paths)
            Write-Host ('Pending resumable web work: '+$pending.Count)
            foreach($item in @($pending|Select-Object -First 5)){Write-Host ('  '+$item.status+' | '+$item.question)}
        }catch{Write-Warning ('Pending-work validation failed: '+$_.Exception.Message)}
    }
    try{
        $extension=Get-StreetEvolutionSnapshot
        Write-Host ('Approved learner questions: '+@($extension.approvedQuestions).Count+' | proposal records: '+@($extension.questions).Count+' | peer leads: '+@($extension.peerNotes).Count+' (QB manages these)')
    }catch{Write-Warning ('Curriculum status unavailable: '+$_.Exception.Message)}
    Write-Host 'RECENT MANAGED WEB REPORTS (newest first)' -ForegroundColor Cyan
    Write-Host 'Listed entries are saved managed cycles. Manager review is periodic, not guaranteed for each entry.'
    $reports=@()
    if($null -ne $state){$reports=@($state.webReports|Where-Object{$null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.streetPath)}|Select-Object -Last 5)}
    [array]::Reverse($reports)
    for($i=0;$i -lt $reports.Count;$i++){
        $row=$reports[$i]
        Write-Host ('['+[string]($i+1)+'] '+[string]$row.completedAt+' | '+[string]$row.question)
        Write-Host ('    Learner: '+[string]$row.streetPath)
        Write-Host ('    Judge:   '+[string]$row.louisPath)
        $origin=if($null -ne $row.PSObject.Properties['questionOrigin']){[string]$row.questionOrigin.mode}else{'not recorded in historical entry'}
        $assurance=if($null -ne $row.PSObject.Properties['reviewAssurance']){[string]$row.reviewAssurance}else{'historical review: inspect saved artifacts'}
        Write-Host ('    Question origin: '+$origin+' | Review: '+$assurance)
        $coveragePath=Join-Path (Split-Path -Parent ([string]$row.streetPath)) 'judge-coverage.json'
        if(Test-Path -LiteralPath $coveragePath -PathType Leaf){Write-Host ('    Evidence coverage: '+$coveragePath)}
    }
    if($reports.Count -eq 0){Write-Host 'No saved managed web reports in this learner scope.'}
    if($null -ne $state){
        Write-Host ('Next question: '+[string]$state.nextWebQuestion)
        Write-Host ('Last selection mode: '+[string]$state.lastWebQuestionSelectionMode+' (not historical per-report origin).')
    }
    Write-Host ''
    Write-Host 'RECENT MEASURED MODEL TURNS' -ForegroundColor Cyan
    Write-Host 'Input + generated tokens is an observation, not exact peak cache use or proof that no source text was omitted.'
    Write-Host 'Telemetry is recent host-level history for these IDs; old entries do not identify the learning objective.'
    Write-Host 'Capacity is unknown for older telemetry without selectedContextTokens; this view never assumes 50K.'
    $telemetry=Join-Path (Get-StreetAdvisoryHome) 'dashboard/prompt-efficiency.jsonl'
    if(Test-Path -LiteralPath $telemetry -PathType Leaf){
        [void](Assert-StreetNoReparsePointAncestors -Path $telemetry -Description 'token telemetry')
        $file=Get-Item -LiteralPath $telemetry -ErrorAction Stop
        if($file.Length -gt 16777216){Write-Host 'Telemetry exceeds viewer limit; open its file separately.' -ForegroundColor Yellow}
        else{
            $observations=New-Object 'System.Collections.Generic.List[object]'
            $ignored=0
            $allowedAgents=@([string]$LearnerProfile.AgentId,'louis','caine')
            foreach($line in @(Get-Content -LiteralPath $telemetry -Encoding UTF8 -Tail 200 -ErrorAction Stop)){
                try{
                    $row=$line|ConvertFrom-Json -ErrorAction Stop
                    if([string]$row.agent -notin $allowedAgents){continue}
                    if($null -ne $row.PSObject.Properties['learnerScope'] -and [string]$row.learnerScope -cne (Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $LearnerProfile)){continue}
                    $observation=Get-StreetReportTokenObservation -Record $row
                    if($null -ne $observation){
                        $observation.Agent=Get-StreetAdvisoryAgentDisplayName -AgentId ([string]$row.agent) -LearnerProfile $LearnerProfile
                        $observations.Add($observation)
                    }
                }catch{$ignored++}
            }
            $observations|Select-Object -Last 15|Format-Table Time,Agent,Prompt,Generated,TokenTotal,Capacity,Percent,StopReason -AutoSize|Out-Host
            if($observations.Count -eq 0){Write-Host 'No usable measured token records yet.'}
            if($ignored -gt 0){Write-Host ('Unreadable/incomplete telemetry rows ignored: '+$ignored)}
        }
    }else{Write-Host 'No prompt-efficiency telemetry file yet.'}
    Write-Host ''
    $selection=Read-Host 'Report number 1-5 opens learner; J1-J5 opens judge; Enter returns'
    if([string]::IsNullOrWhiteSpace($selection)){return}
    $match=[regex]::Match($selection.Trim(),'^(?<judge>[jJ]?)(?<index>[1-5])$')
    if(-not $match.Success){Write-Host 'No report opened: invalid selection.';return}
    $index=[int]$match.Groups['index'].Value-1
    if($index -ge $reports.Count){Write-Host 'No report at that position.';return}
    $target=if($match.Groups['judge'].Value.Length -gt 0){[string]$reports[$index].louisPath}else{[string]$reports[$index].streetPath}
    if([string]::IsNullOrWhiteSpace($target)){Write-Host 'That artifact is not recorded yet.';return}
    $target=Resolve-StreetReportViewPath -Root $Paths.Web -Path $target
    $isJudge=($match.Groups['judge'].Value.Length -gt 0)
    $row=$reports[$index]
    $title=if($isJudge){'JUDGE REVIEW'}else{'LEARNER REPORT'}
    $role=if($isJudge){'Judge'}else{'Learner'}
    $status=if($null -ne $row.PSObject.Properties['reviewAssurance']){[string]$row.reviewAssurance}else{'Saved'}
    $date=[string]$row.completedAt
    if(Get-Command Show-StreetTerminalReport -CommandType Function -ErrorAction SilentlyContinue){
        Show-StreetTerminalReport -Path $target -Title $title -Role $role -Status $status -Date $date
    }else{
        Write-Host ('Report: '+$target)
        Write-Host ([uri]$target).AbsoluteUri
    }
}
