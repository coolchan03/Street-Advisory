function Get-StreetKnowledgeEvidenceHost {
    param([AllowEmptyString()][string]$Evidence)
    if([string]::IsNullOrWhiteSpace($Evidence)){return ''}
    $m=[regex]::Match($Evidence,'(?i)https?://([^/\s?#]+)')
    if(-not $m.Success){return ''}
    return ([string]$m.Groups[1].Value).Trim().ToLowerInvariant()
}

function Get-StreetKnowledgeEvidenceSourceKey {
    param([AllowEmptyString()][string]$Evidence)
    if([string]::IsNullOrWhiteSpace($Evidence)){return ''}
    $evidenceHost=Get-StreetKnowledgeEvidenceHost -Evidence $Evidence
    if(-not [string]::IsNullOrWhiteSpace($evidenceHost)){return ('web:'+ $evidenceHost)}
    $value=([string]$Evidence).Trim()
    # Reviewed PDF/document learning is durable evidence too. Count one source per
    # source-document folder rather than one per generated section, so a 20-section
    # textbook cannot masquerade as 20 independent sources.
    $docMatch=[regex]::Match($value,'(?i)[\/]learning[\/]documents[\/]([^\/]+)')
    if($docMatch.Success){return ('document:'+([string]$docMatch.Groups[1].Value).Trim().ToLowerInvariant())}
    try{
        $ext=[System.IO.Path]::GetExtension($value).ToLowerInvariant()
        if($ext -in @('.pdf','.docx','.epub','.xlsx','.csv')){
            $name=[System.IO.Path]::GetFileName($value).Trim().ToLowerInvariant()
            if(-not [string]::IsNullOrWhiteSpace($name)){return ('file:'+ $name)}
        }
    }catch{}
    return ''
}

function Get-StreetKnowledgeEvidenceStrength {
    param(
        [string[]]$Evidence=@(),
        [AllowEmptyString()][string]$Uncertainty='',
        [AllowEmptyString()][string]$RetrievalState='ACTIVE'
    )
    $sources=New-Object 'System.Collections.Generic.List[string]'
    foreach($item in @($Evidence)){
        $key=Get-StreetKnowledgeEvidenceSourceKey -Evidence ([string]$item)
        if(-not [string]::IsNullOrWhiteSpace($key) -and -not $sources.Contains($key)){$sources.Add($key)}
    }
    $conflict=(([string]$RetrievalState).ToUpperInvariant() -eq 'CAUTION' -or ([string]$Uncertainty) -match '(?i)\b(conflict|contradict|disagree|inconsistent)')
    if($conflict){return 'CONFLICTED'}
    if($sources.Count -ge 3){return 'STRONG'}
    if($sources.Count -ge 2){return 'MODERATE'}
    return 'LIMITED'
}

function Get-StreetKnowledgeHealthMap {
    param(
        [Parameter(Mandatory=$true)][string]$KnowledgeRecordsRoot,
        $ObjectivePack=$null,
        $LifecycleIndex=$null,
        [int]$TimeSensitiveStaleDays=180,
        [DateTime]$NowUtc=[DateTime]::UtcNow
    )
    if($null -eq $ObjectivePack){$ObjectivePack=Get-StreetAdvisoryObjectivePack}
    $topics=@($ObjectivePack.TopicAreas)
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($topic in $topics){
        $rows.Add([pscustomobject][ordered]@{Topic=[string]$topic.Name;Pattern=[string]$topic.Pattern;Accepted=0;DistinctHosts=0;DistinctSources=0;Strong=0;Moderate=0;Limited=0;Conflicted=0;Caution=0;TimeSensitive=0;StaleTimeSensitive=0;Hypothesis=0;LatestAcceptedAt='';Health='EMPTY'})
    }
    $life=@{}
    if($null -ne $LifecycleIndex -and $null -ne $LifecycleIndex.PSObject.Properties['entries']){
        foreach($entry in @($LifecycleIndex.entries)){$life[[string]$entry.capsuleId]=$entry}
    }
    $topicHosts=@{};$topicSources=@{}
    foreach($row in $rows){$topicHosts[[string]$row.Topic]=New-Object 'System.Collections.Generic.List[string]';$topicSources[[string]$row.Topic]=New-Object 'System.Collections.Generic.List[string]'}
    if($TimeSensitiveStaleDays -lt 1){$TimeSensitiveStaleDays=180}
    $NowUtc=$NowUtc.ToUniversalTime()
    if(Test-Path -LiteralPath $KnowledgeRecordsRoot -PathType Container){
        foreach($file in @(Get-ChildItem -LiteralPath $KnowledgeRecordsRoot -File -Filter '*.json' -ErrorAction SilentlyContinue)){
            if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){continue}
            try{$record=Read-StreetJsonBounded -Path $file.FullName -MaximumBytes 4194304 -Description 'knowledge health record'}catch{continue}
            if(([string]$record.status).ToLowerInvariant() -ne 'accepted'){continue}
            $question='';$finding='';$uncertainty='';$evidence=@()
            if($null -ne $record.core){$question=[string]$record.core.question;$finding=[string]$record.core.finding;$uncertainty=[string]$record.core.uncertainty;$evidence=@($record.core.evidence)}
            $text=($question+' '+$finding)
            $capsuleId='';if($null -ne $record.PSObject.Properties['capsuleId']){$capsuleId=[string]$record.capsuleId}elseif($null -ne $record.PSObject.Properties['id']){$capsuleId=[string]$record.id}
            $lifeEntry=if($life.ContainsKey($capsuleId)){$life[$capsuleId]}else{$null}
            $retrieval=if($null -ne $lifeEntry){[string]$lifeEntry.retrievalState}else{'ACTIVE'}
            $class=if($null -ne $lifeEntry){[string]$lifeEntry.classification}else{''}
            if($retrieval.ToUpperInvariant() -in @('SUPERSEDED','RETIRED')){continue}
            $stamp='';if($null -ne $record.PSObject.Properties['createdAt']){$stamp=[string]$record.createdAt}elseif($null -ne $record.PSObject.Properties['normalizedAt']){$stamp=[string]$record.normalizedAt}
            $acceptedUtc=$null;try{if(-not [string]::IsNullOrWhiteSpace($stamp)){$acceptedUtc=([DateTime]::Parse($stamp)).ToUniversalTime()}}catch{$acceptedUtc=$null}
            foreach($row in $rows){
                $matched=$false;try{$matched=($text -match [string]$row.Pattern)}catch{$matched=$false}
                if(-not $matched){continue}
                $row.Accepted=[int]$row.Accepted+1
                foreach($item in $evidence){
                    $h=Get-StreetKnowledgeEvidenceHost -Evidence ([string]$item);if($h -and -not $topicHosts[[string]$row.Topic].Contains($h)){$topicHosts[[string]$row.Topic].Add($h)}
                    $key=Get-StreetKnowledgeEvidenceSourceKey -Evidence ([string]$item);if($key -and -not $topicSources[[string]$row.Topic].Contains($key)){$topicSources[[string]$row.Topic].Add($key)}
                }
                $strength=Get-StreetKnowledgeEvidenceStrength -Evidence $evidence -Uncertainty $uncertainty -RetrievalState $retrieval
                if($strength -eq 'STRONG'){$row.Strong++}elseif($strength -eq 'MODERATE'){$row.Moderate++}elseif($strength -eq 'CONFLICTED'){$row.Conflicted++}else{$row.Limited++}
                if($retrieval.ToUpperInvariant() -eq 'CAUTION'){$row.Caution++}
                if($class.ToUpperInvariant() -eq 'TIME_SENSITIVE'){
                    $row.TimeSensitive++
                    if($null -ne $acceptedUtc -and $acceptedUtc -lt $NowUtc.AddDays(-1*$TimeSensitiveStaleDays)){$row.StaleTimeSensitive++}
                }
                if($class.ToUpperInvariant() -eq 'HYPOTHESIS'){$row.Hypothesis++}
                if($null -ne $acceptedUtc){
                    $currentLatest=$null;try{if(-not [string]::IsNullOrWhiteSpace([string]$row.LatestAcceptedAt)){$currentLatest=([DateTime]::Parse([string]$row.LatestAcceptedAt)).ToUniversalTime()}}catch{$currentLatest=$null}
                    if($null -eq $currentLatest -or $acceptedUtc -gt $currentLatest){$row.LatestAcceptedAt=$acceptedUtc.ToString('o')}
                }
            }
        }
    }
    foreach($row in $rows){
        $row.DistinctHosts=$topicHosts[[string]$row.Topic].Count
        $row.DistinctSources=$topicSources[[string]$row.Topic].Count
        if([int]$row.Conflicted -gt 0 -or [int]$row.Caution -gt 0){$row.Health='CONFLICTED'}
        elseif([int]$row.StaleTimeSensitive -gt 0){$row.Health='STALE'}
        elseif([int]$row.Accepted -eq 0){$row.Health='EMPTY'}
        elseif([int]$row.Accepted -lt 2 -or [int]$row.DistinctSources -lt 2){$row.Health='THIN'}
        elseif([int]$row.Accepted -ge 4 -and [int]$row.DistinctSources -ge 3){$row.Health='STRONG'}
        else{$row.Health='DEVELOPING'}
    }
    $covered=@($rows|Where-Object{[int]$_.Accepted -gt 0}).Count
    $weak=@($rows|Where-Object{$_.Health -in @('EMPTY','THIN','CONFLICTED','STALE')}|Sort-Object @{Expression={switch($_.Health){'CONFLICTED'{0};'STALE'{1};'EMPTY'{2};'THIN'{3};default{4}}}},Topic)
    return [pscustomobject][ordered]@{SchemaVersion=1;GeneratedAt=(Get-Date).ToString('o');TopicCount=$rows.Count;CoveredTopics=$covered;StrongTopics=@($rows|Where-Object{$_.Health -eq 'STRONG'}).Count;WeakTopics=$weak.Count;WeakestTopic=$(if($weak.Count -gt 0){[string]$weak[0].Topic}else{''});Topics=@($rows|ForEach-Object{$_})}
}

function Get-StreetKnowledgeHealthPlanningSummary {
    param([Parameter(Mandatory=$true)][string]$KnowledgeRecordsRoot,[int]$MaximumTopics=10)
    try{
        $objective=Get-StreetAdvisoryObjectivePack
        $lifecycle=$null
        if(Get-Command Get-StreetKnowledgeLifecycleIndex -CommandType Function -ErrorAction SilentlyContinue){try{$lifecycle=Get-StreetKnowledgeLifecycleIndex}catch{}}
        $map=Get-StreetKnowledgeHealthMap -KnowledgeRecordsRoot $KnowledgeRecordsRoot -ObjectivePack $objective -LifecycleIndex $lifecycle
        $priority=@($map.Topics|Sort-Object @{Expression={switch($_.Health){'CONFLICTED'{0};'STALE'{1};'EMPTY'{2};'THIN'{3};'DEVELOPING'{4};default{5}}}},Topic|Select-Object -First $MaximumTopics)
        return (@($priority|ForEach-Object{([string]$_.Topic)+': '+[string]$_.Health+'; accepted='+[string]$_.Accepted+'; distinctSources='+[string]$_.DistinctSources+'; webHosts='+[string]$_.DistinctHosts+'; staleTimeSensitive='+[string]$_.StaleTimeSensitive+'; evidence='+(if([int]$_.Conflicted -gt 0){'CONFLICTED'}elseif([int]$_.Strong -gt 0){'STRONG'}elseif([int]$_.Moderate -gt 0){'MODERATE'}else{'LIMITED'})}) -join "`r`n")
    }catch{return ''}
}
