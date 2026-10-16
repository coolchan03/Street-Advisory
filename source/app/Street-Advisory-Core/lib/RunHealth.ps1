# Long-run observability and housekeeping. Everything here is best-effort: it must never be able to stop a learning controller.

function Get-StreetStateNumber {
    param($Object,[string]$Name)
    try{if($null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name]){return [int]$Object.$Name}}catch{}
    return 0
}

function Get-StreetRunHealthSnapshot {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)]$State,[string]$StateBase='',[string]$Release='')
    $now=[datetime]::UtcNow
    $stateHome=if(-not [string]::IsNullOrWhiteSpace($StateBase)){$StateBase}elseif(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{[System.IO.Path]::GetTempPath()}
    $runtimeDir=Join-Path $stateHome 'runtime'
    $web=Get-StreetStateNumber $State 'webCycleCount';$docs=Get-StreetStateNumber $State 'documentSectionCount';$mgr=Get-StreetStateNumber $State 'managerReviewCount'
    $totalCycles=$web+$docs+$mgr

    # Hourly history (bounded) so progress rates survive controller restarts.
    $historyPath=Join-Path $runtimeDir 'run-health-history.json'
    $history=@()
    try{if(Test-Path -LiteralPath $historyPath -PathType Leaf){$history=@((Get-Content -LiteralPath $historyPath -Raw -Encoding UTF8|ConvertFrom-Json).items)}}catch{$history=@()}
    $history=@($history|Where-Object{$null -ne $_ -and $null -ne $_.utc}|Select-Object -Last 199)
    $history+=[pscustomobject]@{utc=$now.ToString('o');cycles=$totalCycles}
    $rate=@{}
    foreach($hours in @(1,6,24)){
        $cut=$now.AddHours(-$hours);$base=$null
        foreach($h in $history){try{if(([datetime]$h.utc).ToUniversalTime() -le $cut){$base=$h}}catch{}}
        $rate[[string]$hours]=if($null -ne $base){[Math]::Max(0,$totalCycles-[int]$base.cycles)}else{$null}
    }

    $questions=@();try{if($null -ne $State.PSObject.Properties['recentWebQuestions']){$questions=@($State.recentWebQuestions|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Where-Object{$_})}}catch{}
    $diversity=if($questions.Count -gt 0){[Math]::Round(@($questions|Select-Object -Unique).Count/$questions.Count,2)}else{1.0}

    $disk=$null;$memory=$null
    try{if(Get-Command Get-StreetStorageHealth -CommandType Function -ErrorAction SilentlyContinue){$disk=Get-StreetStorageHealth -Path $stateHome}}catch{}
    try{if(Get-Command Get-StreetMemoryHealth -CommandType Function -ErrorAction SilentlyContinue){$memory=Get-StreetMemoryHealth}}catch{}

    $restarts24h=0
    try{
        $sup=Join-Path $runtimeDir 'supervisor.log'
        if(Test-Path -LiteralPath $sup -PathType Leaf){
            $cut=$now.AddHours(-24)
            foreach($line in @(Get-Content -LiteralPath $sup -Tail 400 -Encoding UTF8 -ErrorAction SilentlyContinue)){
                if($line -match 'Restarting in' -and $line -match '^(\S+)'){try{if(([datetime]$Matches[1]).ToUniversalTime() -ge $cut){$restarts24h++}}catch{}}
            }
        }
    }catch{}

    $flags=New-Object 'System.Collections.Generic.List[string]'
    $failStreak=Get-StreetStateNumber $State 'consecutiveFailureCount'
    $sourceStreak=Get-StreetStateNumber $State 'sourceLimitedStreak'
    if($failStreak -gt 0){$flags.Add('FAILURE_STREAK='+$failStreak)}
    if($sourceStreak -ge 5){$flags.Add('SOURCE_LIMITED_STREAK='+$sourceStreak+' (topics keep yielding no fresh evidence)')}
    if($questions.Count -ge 6 -and $diversity -lt 0.5){$flags.Add('LOW_TOPIC_DIVERSITY='+$diversity+' (the same questions keep repeating)')}
    if($null -ne $rate['6'] -and $history.Count -ge 7 -and [int]$rate['6'] -eq 0){$flags.Add('NO_PROGRESS_6H (no committed cycle in 6 hours)')}
    if($restarts24h -ge 3){$flags.Add('SUPERVISOR_RESTARTS_24H='+$restarts24h)}
    if($null -ne $disk -and [string]$disk.Classification -in @('LOW','CRITICAL')){$flags.Add('DISK_'+[string]$disk.Classification)}
    if($null -ne $memory -and [string]$memory.Classification -in @('LOW','CRITICAL')){$flags.Add('MEMORY_'+[string]$memory.Classification)}
    $health=if($flags.Count -eq 0){'HEALTHY'}elseif(@($flags|Where-Object{$_ -match '^(?:NO_PROGRESS|DISK_CRITICAL|MEMORY_CRITICAL)'}).Count -gt 0){'UNHEALTHY'}else{'DEGRADED'}

    return [pscustomobject][ordered]@{
        schemaVersion=1;generatedUtc=$now.ToString('o');release=$Release;health=$health;flags=@($flags.ToArray())
        cycles=[pscustomobject]@{total=$totalCycles;web=$web;documentSections=$docs;managerReviews=$mgr;last1h=$rate['1'];last6h=$rate['6'];last24h=$rate['24']}
        failureStreak=$failStreak;sourceLimitedStreak=$sourceStreak;topicDiversity=$diversity;supervisorRestarts24h=$restarts24h
        disk=$(if($null -ne $disk){[pscustomobject]@{classification=[string]$disk.Classification;availableBytes=[long]$disk.AvailableBytes}}else{$null})
        memory=$(if($null -ne $memory){[pscustomobject]@{classification=[string]$memory.Classification;availableBytes=[long]$memory.AvailableBytes}}else{$null})
        history=$history
    }
}

function Write-StreetRunHealthReport {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)]$State,[string]$StateBase='',[string]$Release='')
    try{
        $snap=Get-StreetRunHealthSnapshot -Paths $Paths -State $State -StateBase $StateBase -Release $Release
        $stateHome=if(-not [string]::IsNullOrWhiteSpace($StateBase)){$StateBase}else{Get-StreetAdvisoryHome}
        $runtimeDir=Join-Path $stateHome 'runtime'
        New-Item -ItemType Directory -Path $runtimeDir -Force|Out-Null
        Write-StreetJsonAtomic -Path (Join-Path $runtimeDir 'run-health-history.json') -Object ([pscustomobject]@{items=@($snap.history)}) -Depth 5
        $out=$snap|Select-Object schemaVersion,generatedUtc,release,health,flags,cycles,failureStreak,sourceLimitedStreak,topicDiversity,supervisorRestarts24h,disk,memory
        Write-StreetJsonAtomic -Path (Join-Path $runtimeDir 'RUN-HEALTH.json') -Object $out -Depth 6
        $nl=[Environment]::NewLine
        $md='# Street run health: '+$snap.health+$nl+$nl+'Generated '+$snap.generatedUtc+' (release '+$snap.release+')'+$nl+$nl
        $md+='- Cycles: total '+$snap.cycles.total+' (web '+$snap.cycles.web+', PDF sections '+$snap.cycles.documentSections+', manager reviews '+$snap.cycles.managerReviews+')'+$nl
        $md+='- Progress: last 1h='+$snap.cycles.last1h+' | last 6h='+$snap.cycles.last6h+' | last 24h='+$snap.cycles.last24h+$nl
        $md+='- Failure streak: '+$snap.failureStreak+' | source-limited streak: '+$snap.sourceLimitedStreak+' | topic diversity: '+$snap.topicDiversity+' | supervisor restarts (24h): '+$snap.supervisorRestarts24h+$nl
        if($snap.flags.Count -gt 0){$md+=$nl+'## Flags'+$nl+((@($snap.flags)|ForEach-Object{'- '+$_}) -join $nl)+$nl}
        [System.IO.File]::WriteAllText((Join-Path $runtimeDir 'RUN-HEALTH.md'),$md,(New-Object System.Text.UTF8Encoding($false)))
        return $snap
    }catch{return $null}
}

function Invoke-StreetArtifactRetention {
    # Removes only raw per-run web-research folders (dashboard\web-research\Web-Research-*) that are older than the retention window AND
    # outside the newest $KeepNewest. Committed reports, evidence copies, knowledge capsules and state live elsewhere and are never touched.
    param([Parameter(Mandatory=$true)]$Paths,[int]$RetentionDays=30,[int]$KeepNewest=300)
    $removed=0
    try{
        if($RetentionDays -le 0){return 0}
        $root=Join-Path (Split-Path -Parent ([string]$Paths.LearningRoot)) 'dashboard\web-research'
        if(-not(Test-Path -LiteralPath $root -PathType Container)){return 0}
        $cutoff=(Get-Date).AddDays(-$RetentionDays)
        $dirs=@(Get-ChildItem -LiteralPath $root -Directory -Filter 'Web-Research-*' -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending)
        for($i=[Math]::Max(0,$KeepNewest);$i -lt $dirs.Count;$i++){
            $d=$dirs[$i]
            if($d.LastWriteTime -ge $cutoff){continue}
            if(([int]$d.Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            try{Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction Stop;$removed++}catch{}
        }
    }catch{}
    return $removed
}
