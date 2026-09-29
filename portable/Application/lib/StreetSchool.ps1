# Street School: compact controller-managed learning aids for Street Advisory.
# One package data file contains formulas, dated U.S. market benchmarks, and
# explicitly synthetic practice cases. Retrieval is lexical and bounded: no
# embeddings, database, web request, shell permission, or extra model call.

$script:StreetSchoolDataCache=$null
$script:StreetSchoolDataCachePath=''

function Get-StreetSchoolDataPath {
    param([Parameter(Mandatory=$true)][string]$PackRoot)
    if(Get-Command Get-StreetAdvisoryObjectivePack -CommandType Function -ErrorAction SilentlyContinue){
        $objective=Get-StreetAdvisoryObjectivePack
        if(([string]$objective.SchoolDataRelativePath).Trim().ToUpperInvariant() -eq 'NONE'){return ''}
        $candidate=if(Get-Command Resolve-StreetAdvisoryObjectivePackFile -CommandType Function -ErrorAction SilentlyContinue){Resolve-StreetAdvisoryObjectivePackFile -RelativePath ([string]$objective.SchoolDataRelativePath)}else{Join-Path $PackRoot ([string]$objective.SchoolDataRelativePath)}
        $root=[System.IO.Path]::GetFullPath($PackRoot);$full=[System.IO.Path]::GetFullPath($candidate);$prefix=$root.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
        if(-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Objective School data escaped package root: '+$full)}
        return $full
    }
    return (Join-Path $PackRoot 'data\street-school.json')
}

function Get-StreetSchoolData {
    param([Parameter(Mandatory=$true)][string]$PackRoot)
    $path=Get-StreetSchoolDataPath -PackRoot $PackRoot
    if($null -ne $script:StreetSchoolDataCache -and [string]$script:StreetSchoolDataCachePath -eq [string]$path){return $script:StreetSchoolDataCache}
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Street School data file is missing: '+$path)}
    # Safeguard: package data cannot allocate unbounded memory before JSON validation.
    $text=Read-StreetUtf8TextBounded -Path $path -MaximumBytes 8388608 -Description 'Street School data'
    try{$data=$text|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Street School data is invalid JSON: '+$_.Exception.Message)}
    if([int]$data.schemaVersion -ne 1){throw ('Unsupported Street School schema version: '+[string]$data.schemaVersion)}
    $formulas=@($data.formulaLibrary)
    $markets=@($data.marketData)
    $practice=@($data.practiceProblems)
    $errorTags=@($data.errorTagVocabulary|ForEach-Object{([string]$_).Trim().ToLowerInvariant()})
    if($formulas.Count -lt 15){throw 'Street School formula library is unexpectedly small.'}
    if($markets.Count -lt 8){throw 'Street School market-data library is unexpectedly small.'}
    if($practice.Count -ne 160){throw ('Street School practice bank must contain exactly 160 cases; found '+[string]$practice.Count+'.')}

    $formulaIds=@($formulas|ForEach-Object{([string]$_.id).Trim()})
    if(@($formulaIds|Where-Object{[string]::IsNullOrWhiteSpace($_)}).Count -gt 0 -or @($formulaIds|Group-Object|Where-Object{$_.Count -ne 1}).Count -gt 0){throw 'Street School formula IDs must be nonblank and unique.'}
    foreach($formula in $formulas){
        if([string]::IsNullOrWhiteSpace([string]$formula.name) -or [string]::IsNullOrWhiteSpace([string]$formula.formula) -or [string]::IsNullOrWhiteSpace([string]$formula.definition) -or @($formula.keywords).Count -lt 1 -or @($formula.cautions).Count -lt 1){throw ('Street School formula row is incomplete: '+[string]$formula.id)}
    }

    $marketIds=@($markets|ForEach-Object{([string]$_.id).Trim()})
    if(@($marketIds|Where-Object{[string]::IsNullOrWhiteSpace($_)}).Count -gt 0 -or @($marketIds|Group-Object|Where-Object{$_.Count -ne 1}).Count -gt 0){throw 'Street School market IDs must be nonblank and unique.'}
    foreach($row in $markets){
        if([string]$row.geography -ne 'United States'){throw ('Street School market row is not U.S.-scoped: '+[string]$row.id)}
        if($null -eq $row.PSObject.Properties['value'] -or $null -eq $row.value -or [string]::IsNullOrWhiteSpace([string]$row.metric) -or [string]::IsNullOrWhiteSpace([string]$row.unit) -or [string]::IsNullOrWhiteSpace([string]$row.period) -or [string]::IsNullOrWhiteSpace([string]$row.sourceName) -or [string]::IsNullOrWhiteSpace([string]$row.published) -or [string]::IsNullOrWhiteSpace([string]$row.retrieved) -or [string]::IsNullOrWhiteSpace([string]$row.quality) -or [string]::IsNullOrWhiteSpace([string]$row.caveat) -or @($row.keywords).Count -lt 1){throw ('Street School market row is incomplete: '+[string]$row.id)}
        if([string]::IsNullOrWhiteSpace([string]$row.sourceUrl) -or [string]$row.sourceUrl -notmatch '^https://'){throw ('Street School market row lacks an HTTPS source URL: '+[string]$row.id)}
    }

    $practiceIds=@($practice|ForEach-Object{([string]$_.id).Trim()})
    if(@($practiceIds|Where-Object{[string]::IsNullOrWhiteSpace($_)}).Count -gt 0 -or @($practiceIds|Group-Object|Where-Object{$_.Count -ne 1}).Count -gt 0){throw 'Street School practice IDs must be nonblank and unique.'}
    for($i=0;$i -lt $practice.Count;$i++){
        $problem=$practice[$i]
        $expectedId=('SA-P{0:D3}' -f ($i+1))
        if([string]$problem.id -ne $expectedId){throw ('Street School practice IDs must be sequential; expected '+$expectedId+' but found '+[string]$problem.id+'.')}
        if([int]$problem.level -lt 1 -or [int]$problem.level -gt 7){throw ('Street School practice level is outside 1..7: '+[string]$problem.id)}
        if(-not [bool]$problem.synthetic){throw ('Practice case is not marked synthetic: '+[string]$problem.id)}
        if([string]::IsNullOrWhiteSpace([string]$problem.category) -or [string]::IsNullOrWhiteSpace([string]$problem.prompt) -or [string]::IsNullOrWhiteSpace([string]$problem.workedAnswer) -or @($problem.skills).Count -lt 1 -or @($problem.commonErrors).Count -lt 1 -or @($problem.expectedPoints).Count -lt 1){throw ('Street School practice case is incomplete: '+[string]$problem.id)}
    }
    if($errorTags.Count -lt 8 -or @($errorTags|Where-Object{[string]::IsNullOrWhiteSpace($_)}).Count -gt 0 -or @($errorTags|Group-Object|Where-Object{$_.Count -ne 1}).Count -gt 0){throw 'Street School error-tag vocabulary must be nonblank, unique, and bounded.'}
    $script:StreetSchoolDataCache=$data
    $script:StreetSchoolDataCachePath=$path
    return $data
}

function Get-StreetSchoolStatePath {
    param([string]$StateRoot='')
    $root=$StateRoot
    if([string]::IsNullOrWhiteSpace($root)){
        if((Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue) -and (Get-Command Test-StreetAdvisoryLearnerUsesLegacyState -CommandType Function -ErrorAction SilentlyContinue)){
            $learner=Get-StreetAdvisoryLearnerProfile
            if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){
                $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
                $root=Join-Path $homeRoot 'street-school'
            }else{
                $root=Join-Path (Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $learner) 'street-school'
            }
        }else{
            $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
            $root=Join-Path $homeRoot 'street-school'
        }
    }
    return (Join-Path ([System.IO.Path]::GetFullPath($root)) 'state.json')
}

function New-StreetSchoolState {
    return [pscustomobject]@{
        schemaVersion=1
        cycleNumber=0
        updatedAt=''
        completedProblemIds=@()
        errorCounts=[pscustomobject]@{}
        recentCoaching=@()
        recentRuns=@()
    }
}

function ConvertFrom-StreetSchoolStateText {
    param([Parameter(Mandatory=$true)][string]$Text,[Parameter(Mandatory=$true)][string]$Source)
    try{$state=$Text|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Street School state is unreadable at '+$Source+': '+$_.Exception.Message)}
    if($null -eq $state.PSObject.Properties['schemaVersion']){$state|Add-Member -NotePropertyName schemaVersion -NotePropertyValue 1 -Force}
    if([int]$state.schemaVersion -ne 1){throw ('Street School state schema '+[string]$state.schemaVersion+' is unsupported; expected schema 1.')}
    foreach($name in @('cycleNumber','updatedAt','completedProblemIds','errorCounts','recentCoaching','recentRuns')){
        if($null -eq $state.PSObject.Properties[$name]){
            $default=New-StreetSchoolState
            $state|Add-Member -NotePropertyName $name -NotePropertyValue $default.$name -Force
        }
    }
    $cycleValue=0
    if(-not [int]::TryParse([string]$state.cycleNumber,[ref]$cycleValue) -or $cycleValue -lt 0){throw ('Street School state has an invalid cycleNumber at '+$Source+'.')}
    $state.cycleNumber=$cycleValue
    if($state.errorCounts -isnot [System.Management.Automation.PSCustomObject]){throw ('Street School state has invalid errorCounts at '+$Source+'.')}
    foreach($prop in @($state.errorCounts.PSObject.Properties)){
        $countValue=0
        if(-not [int]::TryParse([string]$prop.Value,[ref]$countValue) -or $countValue -lt 0){throw ('Street School state has an invalid error count at '+$Source+': '+[string]$prop.Name)}
        $prop.Value=$countValue
    }
    $state.completedProblemIds=@($state.completedProblemIds|ForEach-Object{([string]$_).Trim()}|Where-Object{$_ -match '^SA-P\d{3}$'}|Select-Object -Unique)
    $state.recentCoaching=@($state.recentCoaching|ForEach-Object{[string]$_}|Where-Object{$_ -and (Test-StreetSchoolCoachingSafe -Text ([string]$_))}|Select-Object -First 10)
    $state.recentRuns=@($state.recentRuns|Select-Object -First 20)
    return $state
}

function Read-StreetSchoolState {
    param([string]$StateRoot='')
    $path=Get-StreetSchoolStatePath -StateRoot $StateRoot
    $backup=$path+'.bak'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){
        if(Test-Path -LiteralPath $backup -PathType Leaf){
            try{
                $backupText=Read-StreetUtf8TextBounded -Path $backup -MaximumBytes 1048576 -Description 'Street School state backup'
                return (ConvertFrom-StreetSchoolStateText -Text $backupText -Source $backup)
            }catch{
                # Safeguard: existing-but-corrupt recovery evidence is never replaced by a silently fresh state.
                throw ('STREET_SCHOOL_STATE_UNRECOVERABLE: primary state is missing and the backup is unreadable. '+$_.Exception.Message)
            }
        }
        return (New-StreetSchoolState)
    }
    try{
        $primaryText=Read-StreetUtf8TextBounded -Path $path -MaximumBytes 1048576 -Description 'Street School state'
        return (ConvertFrom-StreetSchoolStateText -Text $primaryText -Source $path)
    }
    catch{
        $primaryError=$_.Exception.Message
        if(Test-Path -LiteralPath $backup -PathType Leaf){
            try{
                $backupText=Read-StreetUtf8TextBounded -Path $backup -MaximumBytes 1048576 -Description 'Street School state backup'
                return (ConvertFrom-StreetSchoolStateText -Text $backupText -Source $backup)
            }catch{
                throw ('STREET_SCHOOL_STATE_UNRECOVERABLE: primary and backup state are unreadable. primary='+$primaryError+' | backup='+$_.Exception.Message)
            }
        }
        throw ('STREET_SCHOOL_STATE_UNRECOVERABLE: primary state is unreadable and no backup exists. '+$primaryError)
    }
}

function Save-StreetSchoolState {
    param([Parameter(Mandatory=$true)]$State,[string]$StateRoot='')
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles is required to save Street School state.'}
    $path=Get-StreetSchoolStatePath -StateRoot $StateRoot
    $State.updatedAt=(Get-Date).ToString('o')
    Write-StreetJsonAtomic -Path $path -Object $State -Depth 12 -BackupPath ($path+'.bak')
    return $path
}

function Get-StreetSchoolKeywordScore {
    param([AllowEmptyString()][string]$Query,$Entry)
    $q=([string]$Query).ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($q)){return 0}
    $score=0
    foreach($keyword in @($Entry.keywords)+@($Entry.skills)){
        $k=([string]$keyword).Trim().ToLowerInvariant()
        if($k -and $q.Contains($k)){$score+=4;continue}
        foreach($piece in @($k -split '[^a-z0-9]+')|Where-Object{$_.Length -ge 4}){if($q -match ('(?<![a-z0-9])'+[regex]::Escape($piece)+'(?![a-z0-9])')){$score++}}
    }
    foreach($piece in @($q -split '[^a-z0-9]+')|Where-Object{$_.Length -ge 5}){
        $hay=(([string]$Entry.name)+' '+([string]$Entry.metric)+' '+([string]$Entry.category)+' '+([string]$Entry.definition)+' '+([string]$Entry.prompt)).ToLowerInvariant()
        if($hay.Contains($piece)){$score++}
    }
    return $score
}

function Select-StreetSchoolEntries {
    param([AllowEmptyString()][string]$Query,[object[]]$Entries,[int]$Maximum=3,[switch]$RequirePositiveScore)
    $ranked=@($Entries|ForEach-Object{[pscustomobject]@{Entry=$_;Score=(Get-StreetSchoolKeywordScore -Query $Query -Entry $_)}}|Sort-Object -Property @{Expression='Score';Descending=$true},@{Expression={ [string]$_.Entry.id };Descending=$false})
    if($RequirePositiveScore){$ranked=@($ranked|Where-Object{[int]$_.Score -gt 0})}
    return @($ranked|Select-Object -First $Maximum|ForEach-Object{$_.Entry})
}


function Test-StreetSchoolFreshnessSensitiveQuery {
    param([AllowEmptyString()][string]$Query)
    if([string]::IsNullOrWhiteSpace($Query)){return $false}
    return ([string]$Query -match '(?i)\b(current|currently|latest|today|now|recent|newest|up[- ]to[- ]date|ytd|year[- ]to[- ]date)\b|\bmost\s+recent\b|\bthis\s+(week|month|quarter|year)\b|\bas\s+of\b')
}

function Get-StreetSchoolTextOverlapScore {
    param([AllowEmptyString()][string]$Query,[AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Query) -or [string]::IsNullOrWhiteSpace($Text)){return 0}
    $queryTokens=@(([string]$Query).ToLowerInvariant() -split '[^a-z0-9]+'|Where-Object{$_.Length -ge 4}|Select-Object -Unique)
    $textTokens=@(([string]$Text).ToLowerInvariant() -split '[^a-z0-9]+'|Where-Object{$_.Length -ge 4}|Select-Object -Unique)
    $lookup=@{};foreach($token in $textTokens){$lookup[[string]$token]=$true}
    $score=0;foreach($token in $queryTokens){if($lookup.ContainsKey([string]$token)){$score++}}
    return $score
}

function Test-StreetSchoolCoachingSafe {
    param([AllowEmptyString()][string]$Text)
    $value=([string]$Text).Trim()
    if([string]::IsNullOrWhiteSpace($value) -or $value -eq 'NONE'){return $true}
    if($value.Length -gt 500){return $false}
    # Coaching is durable process guidance only. Reject case IDs, URLs, and numeric
    # facts/quantities so synthetic exercises cannot leak into factual retrieval.
    if($value -match '(?i)https?://|www\.|\bSA-P\d+\b|[$%]|\d'){return $false}
    return $true
}

function Get-StreetSchoolContextPacket {
    param(
        [Parameter(Mandatory=$true)][string]$PackRoot,
        [AllowEmptyString()][string]$Query,
        [ValidateRange(1200,8000)][int]$MaximumCharacters=4600,
        [switch]$NoMarket,
        [switch]$NoExamples,
        [switch]$NoCoaching
    )
    $schoolPath=Get-StreetSchoolDataPath -PackRoot $PackRoot
    if([string]::IsNullOrWhiteSpace($schoolPath)){return ''}
    $data=Get-StreetSchoolData -PackRoot $PackRoot
    $formulas=@(Select-StreetSchoolEntries -Query $Query -Entries @($data.formulaLibrary) -Maximum 4 -RequirePositiveScore)
    if($formulas.Count -eq 0 -and [string]$Query -match '(?i)law[- ]?firm|pricing|profit|matter|rate|fee|budget|cost|margin|realization|collection|utilization|lockup|leverage'){
        $formulas=@($data.formulaLibrary|Where-Object{[string]$_.id -in @('matter-contribution','billing-realization','collection-rate')}|Select-Object -First 3)
    }
    $markets=@();if(-not $NoMarket){$markets=@(Select-StreetSchoolEntries -Query $Query -Entries @($data.marketData) -Maximum 3 -RequirePositiveScore)}
    $examples=@();if(-not $NoExamples){$examples=@(Select-StreetSchoolEntries -Query $Query -Entries @($data.practiceProblems) -Maximum 2 -RequirePositiveScore)}
    $state=if($NoCoaching){New-StreetSchoolState}else{Read-StreetSchoolState}
    $coaching=@()
    if(-not $NoCoaching){
        $coaching=@($state.recentCoaching|Where-Object{Test-StreetSchoolCoachingSafe -Text ([string]$_)}|ForEach-Object{[pscustomobject]@{Text=[string]$_;Score=(Get-StreetSchoolTextOverlapScore -Query $Query -Text ([string]$_))}}|Where-Object{[int]$_.Score -gt 0}|Sort-Object -Property @{Expression='Score';Descending=$true}|Select-Object -First 1|ForEach-Object{[string]$_.Text})
    }

    $sections=@()
    if($formulas.Count -gt 0){
        $formulaLines=@('FORMULA / ECONOMICS REFERENCE (controller learning aid; definitions are not market evidence):')
        foreach($f in $formulas){$formulaLines+=('- '+[string]$f.name+': '+[string]$f.formula+'. '+[string]$f.definition+' Caution: '+(@($f.cautions)-join ' '))}
        $sections+=($formulaLines -join "`r`n")
    }

    if($coaching.Count -gt 0){
        $coachLines=@('RECENT CAINE PRACTICE COACHING (process guidance only; not evidence):')
        foreach($note in $coaching){$coachLines+=('- '+[string]$note)}
        $sections+=($coachLines -join "`r`n")
    }

    if($markets.Count -gt 0){
        $marketLines=@('DATED U.S. MARKET BENCHMARKS (factual reference with provenance; descriptive, not universal targets):')
        foreach($m in $markets){
            $value=if($m.value -is [string]){[string]$m.value}else{[string]$m.value+' '+[string]$m.unit}
            $marketLines+=('- '+[string]$m.metric+': '+$value+' | period '+[string]$m.period+' | source '+[string]$m.sourceName+' | '+[string]$m.sourceUrl+' | caveat: '+[string]$m.caveat)
        }
        $sections+=($marketLines -join "`r`n")
    }

    if($examples.Count -gt 0){
        $exampleLines=@('WORKED SYNTHETIC EXAMPLES (training only; NEVER treat numbers/scenarios as facts about real firms or the market):')
        foreach($p in $examples){$exampleLines+=('- SYNTHETIC '+[string]$p.id+' ['+[string]$p.category+']: '+[string]$p.prompt+' Worked answer: '+[string]$p.workedAnswer)}
        $sections+=($exampleLines -join "`r`n")
    }

    if($sections.Count -eq 0){return ''}
    $marketHeader=if($NoMarket){"Bundled market rows are not included in this packet."}else{"Market rows are dated U.S. benchmarks and must retain their source/period/caveat."};$exampleHeader=if($NoExamples){"Synthetic worked examples are not included in this packet."}else{"Synthetic examples are never factual evidence."};$header="STREET SCHOOL CONTEXT - bounded retrieval only`r`nUse formulas as reasoning aids. "+$marketHeader+" "+$exampleHeader+" Coaching is process guidance. If the user asks for current/latest market facts, verify with fresh web evidence rather than assuming any snapshot is current."
    $result=$header
    foreach($section in $sections){
        $candidate=$result+"`r`n`r`n"+$section
        if($candidate.Length -gt $MaximumCharacters){break}
        $result=$candidate
    }
    return $result
}

function Get-StreetSchoolStatus {
    param([Parameter(Mandatory=$true)][string]$PackRoot)
    $schoolPath=Get-StreetSchoolDataPath -PackRoot $PackRoot
    if([string]::IsNullOrWhiteSpace($schoolPath)){return [pscustomobject]@{Enabled=$false;PracticeCount=0;CompletedCount=0;FormulaCount=0;MarketCount=0;TopErrors='not configured for custom mission';CycleNumber=0}}
    $data=Get-StreetSchoolData -PackRoot $PackRoot
    $state=Read-StreetSchoolState
    $completed=@($state.completedProblemIds).Count
    $top=@()
    if($null -ne $state.errorCounts){
        foreach($prop in @($state.errorCounts.PSObject.Properties)){$top+=[pscustomobject]@{Name=[string]$prop.Name;Count=[int]$prop.Value}}
    }
    $topText=(@($top|Where-Object{$_.Count -gt 0}|Sort-Object -Property Count -Descending|Select-Object -First 2|ForEach-Object{[string]$_.Name+' '+[string]$_.Count}) -join ', ')
    if([string]::IsNullOrWhiteSpace($topText)){$topText='none'}
    return [pscustomobject]@{Enabled=$true;PracticeCount=@($data.practiceProblems).Count;CompletedCount=$completed;FormulaCount=@($data.formulaLibrary).Count;MarketCount=@($data.marketData).Count;TopErrors=$topText;CycleNumber=[int]$state.cycleNumber}
}

function Remove-StreetSchoolOldRunArtifacts {
    param([Parameter(Mandatory=$true)][string]$RunsRoot,[ValidateRange(5,100)][int]$Keep=20)
    try{
        if(-not(Test-Path -LiteralPath $RunsRoot -PathType Container)){return 0}
        $rootItem=Get-Item -LiteralPath $RunsRoot -Force -ErrorAction Stop
        if(([System.IO.FileAttributes]$rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){return 0}
        $folders=@(Get-ChildItem -LiteralPath $RunsRoot -Directory -ErrorAction Stop|Sort-Object -Property Name -Descending)
    }catch{return 0}
    $removed=0
    foreach($folder in @($folders|Select-Object -Skip $Keep)){
        # Retention may delete only directories created by the Street School timestamp format.
        if([string]$folder.Name -notmatch '^\d{8}-\d{9}$'){continue}
        if(([System.IO.FileAttributes]$folder.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){continue}
        try{Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop;$removed++}catch{continue}
    }
    return $removed
}

function Get-StreetSchoolNextProblems {
    param([Parameter(Mandatory=$true)][string]$PackRoot,[ValidateRange(1,6)][int]$Count=3)
    $data=Get-StreetSchoolData -PackRoot $PackRoot
    $state=Read-StreetSchoolState
    $all=@($data.practiceProblems|Sort-Object -Property level,id)
    $done=@{};foreach($id in @($state.completedProblemIds)){$done[[string]$id]=$true}
    $remaining=@($all|Where-Object{-not $done.ContainsKey([string]$_.id)})
    if($remaining.Count -ge $Count){return @($remaining|Select-Object -First $Count)}

    # The bank has 160 cases while the normal practice batch has three. Preserve
    # the final one/two cases at the curriculum boundary, then wrap cleanly and
    # fill the rest from the start of the next pass instead of dead-ending.
    $tail=@($remaining)
    $state.completedProblemIds=@()
    $state.cycleNumber=[int]$state.cycleNumber+1
    Save-StreetSchoolState -State $state|Out-Null
    $needed=$Count-$tail.Count
    $fill=@($all|Where-Object{[string]$_.id -notin @($tail|ForEach-Object{[string]$_.id})}|Select-Object -First $needed)
    return @($tail+$fill)
}

function ConvertTo-StreetSchoolAnswerKeyText {
    param([Parameter(Mandatory=$true)]$Problem)
    $lines=@('Problem '+[string]$Problem.id+' | level '+[string]$Problem.level+' | category '+[string]$Problem.category,'WORKED KEY: '+[string]$Problem.workedAnswer)
    if(@($Problem.numericAnswers).Count -gt 0){$lines+=('EXPECTED NUMERIC SIGNALS: '+(@($Problem.numericAnswers)-join '; '))}
    if(@($Problem.expectedPoints).Count -gt 0){$lines+=('EXPECTED REASONING POINTS: '+(@($Problem.expectedPoints)-join '; '))}
    $lines+=('COMMON ERRORS: '+(@($Problem.commonErrors)-join '; '))
    return ($lines -join "`r`n")
}

function Get-StreetSchoolCollapsedGradeSequence {
    param([string[]]$Values,[int]$ExpectedCount)
    $clean=@($Values | ForEach-Object{([string]$_).Trim().ToUpperInvariant()} | Where-Object{$_ -in @('PASS','CAUTION','FAIL')})
    if($ExpectedCount -lt 1 -or $clean.Count -lt $ExpectedCount){return $null}
    if($clean.Count -eq $ExpectedCount){return @($clean)}
    if(($clean.Count % $ExpectedCount) -ne 0){return $null}
    $factor=[int]($clean.Count/$ExpectedCount)
    $candidates=@()
    $batch=@($clean[0..($ExpectedCount-1)]);$batchOk=$true
    for($g=0;$g -lt $factor -and $batchOk;$g++){for($i=0;$i -lt $ExpectedCount;$i++){if([string]$clean[($g*$ExpectedCount)+$i] -ne [string]$batch[$i]){$batchOk=$false;break}}}
    if($batchOk){$candidates+=,@($batch)}
    $per=@();$perOk=$true
    for($i=0;$i -lt $ExpectedCount;$i++){$value=[string]$clean[$i*$factor];for($j=1;$j -lt $factor;$j++){if([string]$clean[($i*$factor)+$j] -ne $value){$perOk=$false;break}};if(-not $perOk){break};$per+=$value}
    if($perOk){$candidates+=,@($per)}
    $keys=@($candidates|ForEach-Object{(@($_)-join '|')}|Select-Object -Unique)
    if($keys.Count -ne 1){return $null}
    return @(([string]$keys[0]).Split('|'))
}


function ConvertTo-StreetSchoolRoutingText {
    param([AllowEmptyString()][string]$Text)
    if($null -eq $Text){return ''}
    $value=[string]$Text
    try{$value=$value.Normalize([System.Text.NormalizationForm]::FormKC)}catch{}
    $value=[regex]::Replace($value,'\x1B\[[0-?]*[ -/]*[@-~]','')
    $value=[regex]::Replace($value,'\x1B\][^\x07]*(?:\x07|\x1B\\)','')
    $value=$value.Replace("`r`n","`n").Replace("`r","`n")
    foreach($code in @(0x0085,0x2028,0x2029)){$value=$value.Replace([char]$code,[char]10)}
    foreach($code in @(0x00A0,0x1680,0x2000,0x2001,0x2002,0x2003,0x2004,0x2005,0x2006,0x2007,0x2008,0x2009,0x200A,0x202F,0x205F,0x3000)){$value=$value.Replace([char]$code,[char]0x20)}
    foreach($code in @(0x200B,0x200C,0x200D,0x200E,0x200F,0x202A,0x202B,0x202C,0x202D,0x202E,0x2060,0x2066,0x2067,0x2068,0x2069,0xFEFF)){$value=$value.Replace(([string][char]$code),'')}
    foreach($code in @(0xFE55,0xFF1A,0xA789)){$value=$value.Replace([char]$code,[char]0x3A)}
    foreach($code in @(0x2010,0x2011,0x2012,0x2013,0x2014,0x2212,0xFE63,0xFF0D)){$value=$value.Replace([char]$code,[char]0x2D)}
    $value=[regex]::Replace($value,'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]','')
    return $value
}

function Get-StreetSchoolLouisGrades {
    param([AllowEmptyString()][string]$Text,[int]$ExpectedCount=3)
    $unknown=@();for($i=0;$i -lt $ExpectedCount;$i++){$unknown+='UNKNOWN'}
    if($ExpectedCount -lt 1 -or [string]::IsNullOrWhiteSpace($Text)){return $unknown}
    $normalized=ConvertTo-StreetSchoolRoutingText -Text $Text
    $lines=$normalized.Split([char]10)
    $candidates=@()

    # Indexed forms: Problem/Case/Item 1: PASS, Problem 1 Grade: PASS, or 1. PASS.
    $indexed=@{}
    foreach($line in $lines){
        $m=[regex]::Match([string]$line,'(?i)^[ \t]*(?:[-+*>][ \t]*)?(?:#{1,6}[ \t]*)?(?:\*\*|__|\*)?[ \t]*(?:(?:Problem|Case|Item|Record|Entry)[ \t]*(?:#|No\.?|Number)?[ \t]*(?<n>\d+)|(?<n2>\d+)[ \t]*[.)\-:])[ \t]*(?:[-:=][ \t]*)?(?:(?:GRADE|DECISION|VERDICT|RECOMMENDATION|ACTION|RESULT|OUTCOME|CONCLUSION)(?:\*\*|__|\*)?[ \t]*(?:is|=|:|-)[ \t]*)?(?:\*\*|__|\*)?[ \t]*(?<g>PASS|CAUTION|FAIL)\b')
        if(-not $m.Success){continue}
        $n=[int]$(if($m.Groups['n'].Success){$m.Groups['n'].Value}else{$m.Groups['n2'].Value});if($n -lt 1 -or $n -gt $ExpectedCount){continue}
        $g=([string]$m.Groups['g'].Value).ToUpperInvariant();if(-not $indexed.ContainsKey($n)){$indexed[$n]=@()};$indexed[$n]=@($indexed[$n])+$g
    }
    $indexedSeq=@();$indexedOk=$true
    for($i=1;$i -le $ExpectedCount;$i++){if(-not $indexed.ContainsKey($i)){$indexedOk=$false;break};$u=@($indexed[$i]|Select-Object -Unique);if($u.Count -ne 1){$indexedOk=$false;break};$indexedSeq+=[string]$u[0]}
    if($indexedOk){$candidates+=,@($indexedSeq)}

    # Explicit labels can omit problem headers when the three lines are in controller order.
    $labeled=@()
    foreach($line in $lines){
        $m=[regex]::Match([string]$line,'(?i)^[ \t]*(?:[-+*>][ \t]*)?(?:#{1,6}[ \t]*)?(?:\*\*|__|\*)?[ \t]*(?:GRADE|DECISION|VERDICT|RECOMMENDATION|ACTION|RESULT|OUTCOME|CONCLUSION)(?:\*\*|__|\*)?[ \t]*(?:is|=|:|-)[ \t]*(?:\*\*|__|\*)?[ \t]*(?<g>PASS|CAUTION|FAIL)\b')
        if($m.Success){$labeled+=([string]$m.Groups['g'].Value).ToUpperInvariant()}
    }
    if($labeled.Count -ge $ExpectedCount){$seq=Get-StreetSchoolCollapsedGradeSequence -Values $labeled -ExpectedCount $ExpectedCount;if($null -ne $seq){$candidates+=,@($seq)}}

    # Smallest form: one bare enum per line.
    $bare=@()
    foreach($line in $lines){$m=[regex]::Match([string]$line,'(?i)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|\*|`)?[ \t]*(PASS|CAUTION|FAIL)[ \t]*(?:\*\*|__|\*|`)?[.!]?[ \t]*$');if($m.Success){$bare+=([string]$m.Groups[1].Value).ToUpperInvariant()}}
    if($bare.Count -ge $ExpectedCount){$seq=Get-StreetSchoolCollapsedGradeSequence -Values $bare -ExpectedCount $ExpectedCount;if($null -ne $seq){$candidates+=,@($seq)}}

    # Compact ordered list such as Grades: PASS / CAUTION / FAIL.
    foreach($line in $lines){
        $scan=[regex]::Replace(([string]$line).Trim(),'(?i)^[ \t]*(?:[-+*>][ \t]*)?(?:#{1,6}[ \t]*)?(?:\*\*|__|`)?[ \t]*(?:(?:Final[ \t]+)?(?:Grades?|Decisions?|Verdicts?|Recommendations?|Actions?|Results?|Outcomes?|Conclusions?))[ \t]*(?:\*\*|__|`)?[ \t]*:[ \t]*','')
        $vals=@([regex]::Matches($scan,'(?i)\b(PASS|CAUTION|FAIL)\b')|ForEach-Object{([string]$_.Groups[1].Value).ToUpperInvariant()})
        if($vals.Count -ne $ExpectedCount){continue}
        $res=[regex]::Replace($scan,'(?i)\b(?:PASS|CAUTION|FAIL)\b','');$res=[regex]::Replace($res,'[\s\|/,;>\-=:.*_`]+','')
        if([string]::IsNullOrWhiteSpace($res)){$candidates+=,@($vals)}
    }

    $keys=@($candidates|ForEach-Object{(@($_)-join '|')}|Select-Object -Unique)
    if($keys.Count -ne 1){return $unknown}
    return @(([string]$keys[0]).Split('|'))
}

function Get-StreetSchoolCaineErrorTags {
    param([AllowEmptyString()][string]$Text,[Parameter(Mandatory=$true)]$Data)
    $match=[regex]::Match([string]$Text,'(?im)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*ERROR_TAGS(?:\*\*|__|`)?[ \t]*:[ \t]*(?<v>[^\r\n]+)')
    if(-not $match.Success){return @()}
    $allowed=@{};foreach($tag in @($Data.errorTagVocabulary)){$allowed[([string]$tag).ToLowerInvariant()]=$true}
    $tags=@();foreach($raw in @(([string]$match.Groups['v'].Value) -split '[,;|]')){$tag=(([string]$raw).Trim().ToLowerInvariant() -replace '[ -]+','_');if($allowed.ContainsKey($tag) -and $tag -notin $tags){$tags+=$tag}}
    return $tags
}

function Get-StreetSchoolCaineCoaching {
    param([AllowEmptyString()][string]$Text)
    $match=[regex]::Match([string]$Text,'(?im)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*COACHING(?:\*\*|__|`)?[ \t]*:[ \t]*(?<v>[^\r\n]+)')
    if(-not $match.Success){return ''}
    $value=([string]$match.Groups['v'].Value).Trim()
    return $value
}

function Update-StreetSchoolStateFromCycle {
    param([Parameter(Mandatory=$true)][string]$PackRoot,[Parameter(Mandatory=$true)][object[]]$Problems,[Parameter(Mandatory=$true)][string[]]$Grades,[string[]]$ErrorTags=@(),[string]$Coaching='',[string]$RunPath='')
    $data=Get-StreetSchoolData -PackRoot $PackRoot
    $state=Read-StreetSchoolState
    $done=@($state.completedProblemIds)
    for($i=0;$i -lt $Problems.Count;$i++){if($i -lt $Grades.Count -and [string]$Grades[$i] -ne 'UNKNOWN'){$id=[string]$Problems[$i].id;if($id -notin $done){$done+=$id}}}
    $state.completedProblemIds=@($done|Select-Object -Unique)
    if($null -eq $state.errorCounts){$state.errorCounts=[pscustomobject]@{}}
    foreach($tag in @($ErrorTags)){
        $name=([string]$tag).ToLowerInvariant()
        if($name -notin @($data.errorTagVocabulary)){continue}
        $prop=$state.errorCounts.PSObject.Properties[$name]
        if($null -eq $prop){$state.errorCounts|Add-Member -NotePropertyName $name -NotePropertyValue 1 -Force}else{$state.errorCounts.$name=[int]$state.errorCounts.$name+1}
    }
    if(-not[string]::IsNullOrWhiteSpace($Coaching)){
        if(-not(Test-StreetSchoolCoachingSafe -Text $Coaching)){throw 'Street School refused to persist coaching containing a URL, case ID, or numeric fact.'}
        $state.recentCoaching=@($Coaching)+@($state.recentCoaching|Where-Object{[string]$_ -ne $Coaching -and (Test-StreetSchoolCoachingSafe -Text ([string]$_))}|Select-Object -First 9)
    }
    $run=[pscustomobject]@{at=(Get-Date).ToString('o');problemIds=@($Problems|ForEach-Object{[string]$_.id});grades=@($Grades);errorTags=@($ErrorTags);runPath=$RunPath}
    $state.recentRuns=@($run)+@($state.recentRuns|Select-Object -First 19)
    Save-StreetSchoolState -State $state|Out-Null
    return $state
}

function Invoke-StreetSchoolPracticeCycle {
    param(
        [Parameter(Mandatory=$true)][string]$PackRoot,
        [string]$StreetAgentId='',[string]$LouisAgentId='louis',[string]$ManagerAgentId='caine',[int]$TimeoutSeconds=0
    )
    if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=if(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){[string](Get-StreetAdvisoryLearnerProfile).AgentId}else{'street'}}
    $learnerName=if(Get-Command Get-StreetAdvisoryRoleDisplayName -CommandType Function -ErrorAction SilentlyContinue){[string](Get-StreetAdvisoryRoleDisplayName -Role street)}else{'Street'}
    $schoolPath=Get-StreetSchoolDataPath -PackRoot $PackRoot
    if([string]::IsNullOrWhiteSpace($schoolPath)){throw ($learnerName+' uses a custom mission with no packaged Street School curriculum. Normal PDF/web learning remains available.')}
    if(-not(Get-Command Invoke-StreetAdvisoryAgentTurn -CommandType Function -ErrorAction SilentlyContinue)){throw 'RoleRunner is required for Street School practice.'}
    if(-not(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles is required for Street School practice.'}
    if(-not(Get-Command Enter-StreetWorkflowLock -CommandType Function -ErrorAction SilentlyContinue)){throw 'ControllerLock is required for Street School practice.'}
    $workflowLock=$null
    $runsRoot=''
    try{
        $workflowLock=Enter-StreetWorkflowLock -Mode 'StreetSchoolPractice' -ControllerName 'Street Advisory Street School practice'
        $data=Get-StreetSchoolData -PackRoot $PackRoot
    $objectivePack=if(Get-Command Get-StreetAdvisoryObjectivePack -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryObjectivePack}else{$null}
    $objectiveLearnerMission=if($null -ne $objectivePack){Get-StreetAdvisoryObjectiveMissionInstruction -Audience learner -ObjectivePack $objectivePack}else{'MISSION: remain useful to the configured learner objective.'}
    $objectiveReviewerMission=if($null -ne $objectivePack){Get-StreetAdvisoryObjectiveMissionInstruction -Audience reviewer -ObjectivePack $objectivePack}else{'MISSION: judge usefulness to the configured learner objective.'}
    $problems=@(Get-StreetSchoolNextProblems -PackRoot $PackRoot -Count 3)
    if($problems.Count -ne 3){throw 'Street School could not select three practice cases.'}
    $schoolStatePath=Get-StreetSchoolStatePath
    $runsRoot=Join-Path (Split-Path -Parent $schoolStatePath) 'runs'
    $runRoot=Join-Path $runsRoot (Get-Date -Format 'yyyyMMdd-HHmmssfff')
    New-Item -ItemType Directory -Path $runRoot -Force|Out-Null
    $streetAnswers=@()
    for($i=0;$i -lt $problems.Count;$i++){
        $p=$problems[$i]
        $formulaPacket=Get-StreetSchoolContextPacket -PackRoot $PackRoot -Query ((@($p.skills)-join ' ')) -MaximumCharacters 2600 -NoMarket -NoExamples -NoCoaching
        $prompt=@"
You are $learnerName, the current Street Advisory learner, doing a bounded Street School PRACTICE case. This scenario is synthetic training data, not a fact about a real firm or the market. Do not use tools or outside facts. Solve the economics carefully, show the material operands/results needed to audit the math, distinguish billing from cash and contribution from profit, and state important unknowns/assumptions. Apply the active objective when supported: $objectiveLearnerMission Do not invent missing values or force an objective connection the synthetic case does not support.

$formulaPacket

SYNTHETIC PRACTICE PROBLEM $($i+1) OF 3 - $([string]$p.id):
$([string]$p.prompt)
"@
        Write-Host ('Street School: '+$learnerName+' solving '+[string]$p.id+' (level '+[string]$p.level+')...') -ForegroundColor Cyan
        $turn=Invoke-StreetAdvisoryAgentTurn -AgentId $StreetAgentId -Prompt $prompt -TimeoutSeconds $TimeoutSeconds -SessionLabel 'street-school-street'
        if(-not $turn.Success){throw ('Street School learner turn failed for '+[string]$p.id+': '+[string]$turn.Parsed.Summary)}
        $answer=([string]$turn.AssistantText).Trim();$streetAnswers+=$answer
        Write-StreetUtf8NoBom -Path (Join-Path $runRoot ('street-'+[string]($i+1)+'.md')) -Text ($answer+[Environment]::NewLine)
    }

    $reviewBlocks=@();for($i=0;$i -lt 3;$i++){$reviewBlocks+=@"
===== PRACTICE CASE $($i+1) =====
SYNTHETIC PROBLEM:
$([string]$problems[$i].prompt)
CONTROLLER ANSWER KEY:
$(ConvertTo-StreetSchoolAnswerKeyText -Problem $problems[$i])
LEARNER ANSWER ($learnerName):
$([string]$streetAnswers[$i])
===== END CASE $($i+1) =====
"@
    }
    $louisPrompt=@"
You are Judge grading three Street School practice cases. These are synthetic exercises, not factual market evidence. Do not use tools or outside facts. Independently compare the current learner ($learnerName) with the controller answer key. Focus on substantive correctness: arithmetic/evidence fidelity, active-objective usefulness, and honest limitations. ACTIVE OBJECTIVE: $objectiveReviewerMission Do not rewrite the learner. A disclosed limitation is not an error. Give one compact critique per problem and one unambiguous PASS, CAUTION, or FAIL grade per problem. Formatting is not graded: Problem/Case/Item headers are optional, and `Problem 1: PASS`, `Grade: CAUTION` in controller order, three bare ordered grades, or a compact ordered list are all acceptable. Exact Markdown, label spelling, and footer placement are optional.

$($reviewBlocks -join "`r`n")
"@
    Write-Host 'Street School: Louis grading the three cases...' -ForegroundColor Cyan
    $louis=Invoke-StreetAdvisoryAgentTurn -AgentId $LouisAgentId -Prompt $louisPrompt -TimeoutSeconds $TimeoutSeconds -SessionLabel 'street-school-louis'
    if(-not $louis.Success){throw ('Street School Louis turn failed: '+[string]$louis.Parsed.Summary)}
    $louisText=([string]$louis.AssistantText).Trim();$grades=@(Get-StreetSchoolLouisGrades -Text $louisText -ExpectedCount 3)
    if('UNKNOWN' -in $grades){
        $completionPrompt="Return only the three PASS, CAUTION, or FAIL grades implied by the review you just completed, in problem order; do not change the substantive judgments. Any simple indexed, labeled, bare-line, or compact-list format is acceptable; exact Problem headers and Grade labels are optional.`r`n`r`nPRIOR REVIEW:`r`n"+$louisText
        $completion=Invoke-StreetAdvisoryAgentTurn -AgentId $LouisAgentId -Prompt $completionPrompt -TimeoutSeconds $TimeoutSeconds -SessionLabel 'street-school-louis-routing'
        if($completion.Success){$completedText=([string]$completion.AssistantText).Trim();$newGrades=@(Get-StreetSchoolLouisGrades -Text $completedText -ExpectedCount 3);if('UNKNOWN' -notin $newGrades){$grades=$newGrades;$louisText=$louisText+"`r`n`r`nROUTING COMPLETION:`r`n"+$completedText}}
    }
    if('UNKNOWN' -in $grades){throw 'Street School Louis review did not yield three parseable grades after one routing-only completion.'}
    Write-StreetUtf8NoBom -Path (Join-Path $runRoot 'louis-review.md') -Text ($louisText+[Environment]::NewLine)

    $cainePrompt=@"
You are Manager managing one Street School practice cycle. These are synthetic training cases. Do not use tools or outside facts. Review the current learner's three answers, the controller keys, and Louis's grading. Identify recurring error/drift patterns rather than re-writing every answer. If Louis missed a material error, say so. Natural prose is preferred and presentation is not graded.
If you identify durable process coaching that is safe to inject into future learner turns, you MAY add a COACHING: line. If clear recurring error tags are useful, you MAY add an ERROR_TAGS: line using only: $(@($data.errorTagVocabulary)-join ', '). These metadata lines are optional; missing or partial metadata will not invalidate an otherwise useful manager review. Any COACHING line must contain process guidance only: no URLs, case IDs, percentages, dollar amounts, digits, benchmark values, or case-specific quantities.

$($reviewBlocks -join "`r`n")
LOUIS REVIEW:
$louisText
"@
    Write-Host 'Street School: Caine tracking patterns and coaching...' -ForegroundColor Cyan
    $caine=Invoke-StreetAdvisoryAgentTurn -AgentId $ManagerAgentId -Prompt $cainePrompt -TimeoutSeconds $TimeoutSeconds -SessionLabel 'street-school-caine'
    if(-not $caine.Success){throw ('Street School Caine turn failed: '+[string]$caine.Parsed.Summary)}
    $caineText=([string]$caine.AssistantText).Trim();$tags=@(Get-StreetSchoolCaineErrorTags -Text $caineText -Data $data);$coaching=Get-StreetSchoolCaineCoaching -Text $caineText
    $tagLine=[regex]::Match($caineText,'(?im)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*ERROR_TAGS(?:\*\*|__|`)?[ \t]*:[ \t]*(?<v>[^\r\n]+)')
    $tagValue=if($tagLine.Success){([string]$tagLine.Groups['v'].Value).Trim()}else{''}
    if($tagLine.Success -and $tagValue -notmatch '(?i)^NONE[.!]?$' -and $tags.Count -eq 0){Write-Warning 'Street School ignored an optional ERROR_TAGS line because it contained no recognized tags; the natural manager review remains valid.'}
    if($coaching -eq 'NONE'){$coaching=''}
    if(-not[string]::IsNullOrWhiteSpace($coaching) -and -not(Test-StreetSchoolCoachingSafe -Text $coaching)){
        Write-Warning 'Street School discarded optional Caine coaching because it contained case-specific/numeric/source material. The manager review remains valid and no unsafe coaching was persisted.'
        $coaching=''
    }
    Write-StreetUtf8NoBom -Path (Join-Path $runRoot 'caine-review.md') -Text ($caineText+[Environment]::NewLine)
        $state=Update-StreetSchoolStateFromCycle -PackRoot $PackRoot -Problems $problems -Grades $grades -ErrorTags $tags -Coaching $coaching -RunPath $runRoot
        return [pscustomobject]@{Success=$true;Problems=$problems;Grades=$grades;ErrorTags=$tags;Coaching=$coaching;RunPath=$runRoot;State=$state}
    }finally{
        if(-not[string]::IsNullOrWhiteSpace($runsRoot)){try{[void](Remove-StreetSchoolOldRunArtifacts -RunsRoot $runsRoot -Keep 20)}catch{}}
        if($null -ne $workflowLock){Exit-StreetWorkflowLock -WorkflowLock $workflowLock}
    }
}
