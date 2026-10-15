if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){throw 'KNOWLEDGE_LIFECYCLE_ATOMIC_PERSISTENCE_UNAVAILABLE'}

function Get-StreetKnowledgeLifecycleIdentity {
    param($LearnerProfile=$null)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}elseif(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerProfile}else{throw 'Learner profile is required for knowledge lifecycle.'}
    $learnerId=([string]$learner.AgentId).Trim().ToLowerInvariant()
    $objectiveId=([string]$learner.ObjectiveId).Trim().ToLowerInvariant()
    $scope=if(Get-Command Get-StreetAdvisoryLearnerStateScopeKey -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner}else{$learnerId+'--'+$objectiveId}
    return [pscustomobject]@{Learner=$learner;LearnerId=$learnerId;ObjectiveId=$objectiveId;LearnerScope=[string]$scope}
}

function Get-StreetKnowledgeLifecyclePathContext {
    param($Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $identity=Get-StreetKnowledgeLifecycleIdentity -LearnerProfile $LearnerProfile
    if($null -ne $Paths){
        $records=if($null -ne $Paths.PSObject.Properties['KnowledgeRecords']){[string]$Paths.KnowledgeRecords}else{''}
        $indexPath=if($null -ne $Paths.PSObject.Properties['KnowledgeLifecycleIndex']){[string]$Paths.KnowledgeLifecycleIndex}else{''}
        $root=if($null -ne $Paths.PSObject.Properties['AppRoot']){[string]$Paths.AppRoot}else{''}
    }else{$records='';$indexPath='';$root=([string]$StateRoot).Trim()}
    if([string]::IsNullOrWhiteSpace($root)){
        if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){$root=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $identity.Learner}
        elseif(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){$root=Get-StreetAdvisoryHome}else{throw 'StateRoot is required for knowledge lifecycle.'}
    }
    $root=[System.IO.Path]::GetFullPath($root)
    if([string]::IsNullOrWhiteSpace($records)){$records=Join-Path $root 'learning\knowledge\records'}
    if([string]::IsNullOrWhiteSpace($indexPath)){$indexPath=Join-Path $root 'learning\knowledge\lifecycle-index.json'}
    $records=[System.IO.Path]::GetFullPath($records);$indexPath=[System.IO.Path]::GetFullPath($indexPath)
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
        [void](Assert-StreetNoReparsePointAncestors -Path $records -AllowMissingLeaf -Description 'knowledge lifecycle records')
        [void](Assert-StreetNoReparsePointAncestors -Path $indexPath -AllowMissingLeaf -Description 'knowledge lifecycle index')
    }
    return [pscustomobject]@{StateRoot=$root;RecordsRoot=$records;IndexPath=$indexPath;Identity=$identity}
}

function New-StreetKnowledgeLifecycleIndex {
    param($Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    return [pscustomobject][ordered]@{schemaVersion=1;learnerId=[string]$context.Identity.LearnerId;objectiveId=[string]$context.Identity.ObjectiveId;learnerScope=[string]$context.Identity.LearnerScope;updatedAt=(Get-Date).ToString('o');backfillCompletedAt='';entries=@()}
}

function Test-StreetKnowledgeLifecycleIndex {
    param([Parameter(Mandatory=$true)]$Index,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $errors=@();$context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if($null -eq $Index -or [int]$Index.schemaVersion -ne 1){$errors+=@('Unsupported lifecycle index schema.')}
    if([string]$Index.learnerId -ne [string]$context.Identity.LearnerId -or [string]$Index.objectiveId -ne [string]$context.Identity.ObjectiveId -or [string]$Index.learnerScope -ne [string]$context.Identity.LearnerScope){$errors+=@('Lifecycle index learner/objective identity does not match the active learner.')}
    $seen=@{}
    foreach($entry in @($Index.entries)){
        $id=([string]$entry.capsuleId).Trim().ToLowerInvariant();if($id -notmatch '^[0-9a-f]{64}$'){$errors+=@('Lifecycle entry has invalid capsuleId.');continue}
        if($seen.ContainsKey($id)){$errors+=@('Lifecycle index contains duplicate capsuleId '+$id+'.')}else{$seen[$id]=$true}
        if([string]$entry.classification -notin @('FOUNDATIONAL','CURRENT','TIME_SENSITIVE','HYPOTHESIS')){$errors+=@('Lifecycle entry '+$id+' has invalid classification.')}
        if([string]$entry.retrievalState -notin @('ACTIVE','CAUTION','SUPERSEDED','RETIRED')){$errors+=@('Lifecycle entry '+$id+' has invalid retrievalState.')}
        $sup=([string]$entry.supersededBy).Trim().ToLowerInvariant();if([string]$entry.retrievalState -eq 'SUPERSEDED' -and ($sup -notmatch '^[0-9a-f]{64}$' -or $sup -eq $id)){$errors+=@('Lifecycle SUPERSEDED entry '+$id+' lacks a valid replacement capsuleId.')}
    }
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors)}
}

function Save-StreetKnowledgeLifecycleIndex {
    param([Parameter(Mandatory=$true)]$Index,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $validation=Test-StreetKnowledgeLifecycleIndex -Index $Index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if(-not [bool]$validation.Success){throw ('Refusing invalid knowledge lifecycle index: '+(@($validation.Errors)-join '; '))}
    $Index.updatedAt=(Get-Date).ToString('o')
    $parent=Split-Path -Parent $context.IndexPath;New-Item -ItemType Directory -Path $parent -Force|Out-Null
    Write-StreetJsonAtomic -Path $context.IndexPath -Object $Index -Depth 16 -BackupPath ($context.IndexPath+'.bak')
    return $context.IndexPath
}

function Read-StreetKnowledgeLifecycleIndexFile {
    param([Parameter(Mandatory=$true)][string]$Path,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    try{$index=Read-StreetJsonBounded -Path $Path -MaximumBytes 16777216 -Description 'knowledge lifecycle index'}catch{return [pscustomobject]@{Success=$false;Index=$null;Error=$_.Exception.Message}}
    $validation=Test-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if(-not [bool]$validation.Success){return [pscustomobject]@{Success=$false;Index=$null;Error=(@($validation.Errors)-join '; ')}}
    return [pscustomobject]@{Success=$true;Index=$index;Error=''}
}

function Get-StreetKnowledgeLifecycleIndex {
    param($Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null,[switch]$CreateIfMissing)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $backupPath=$context.IndexPath+'.bak'
    $primaryExists=Test-Path -LiteralPath $context.IndexPath -PathType Leaf
    $backupExists=Test-Path -LiteralPath $backupPath -PathType Leaf
    if(-not $primaryExists -and -not $backupExists){
        $new=New-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
        if($CreateIfMissing){[void](Save-StreetKnowledgeLifecycleIndex -Index $new -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)}
        return $new
    }
    if($primaryExists){
        $primary=Read-StreetKnowledgeLifecycleIndexFile -Path $context.IndexPath -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
        if([bool]$primary.Success){return $primary.Index}
    }else{$primary=[pscustomobject]@{Success=$false;Index=$null;Error='primary lifecycle index is missing'}}
    if($backupExists){
        $backup=Read-StreetKnowledgeLifecycleIndexFile -Path $backupPath -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
        if([bool]$backup.Success){
            $json=(Read-StreetUtf8TextBounded -Path $backupPath -MaximumBytes 16777216 -Description 'knowledge lifecycle backup').TrimEnd()+[Environment]::NewLine
            Write-StreetUtf8NoBom -Path $context.IndexPath -Text $json
            return $backup.Index
        }
    }else{$backup=[pscustomobject]@{Success=$false;Index=$null;Error='backup lifecycle index is missing'}}
    throw ('Knowledge lifecycle index recovery failed closed. Primary: '+[string]$primary.Error+' | Backup: '+[string]$backup.Error)
}

function Get-StreetKnowledgeLifecycleDefaultClass {
    param([Parameter(Mandatory=$true)]$Capsule)
    $question=[string]$Capsule.core.question;$finding=[string]$Capsule.core.finding;$uncertainty=[string]$Capsule.core.uncertainty
    # Lifecycle classification is semantic. Evidence/provenance paths are deliberately
    # excluded because filenames such as current.raw.md or 2026-report.pdf are metadata,
    # not claims that the accepted finding itself is time-sensitive.
    $combined=$question+' '+$finding+' '+$uncertainty
    $timePattern='(?i)\b(?:current|currently|today|latest|recent|as[ \t]+of|market[ \t]+rate|pricing[ \t]+survey|rate[ \t]+survey|benchmark[ \t]+data|regulation|regulatory|statute|rule|version|release|quarter|fiscal[ \t]+year|annual[ \t]+survey|20\d{2})\b'
    if($combined -match $timePattern){return 'TIME_SENSITIVE'}
    $hypothesisPattern='(?i)\b(?:hypothesis|hypotheses|tentative|unproven|unestablished|possible|potential|may|might|could|investigat(?:e|ion|ing)|requires?[ \t]+verification)\b'
    if($finding -match $hypothesisPattern){return 'HYPOTHESIS'}
    return 'CURRENT'
}

function Get-StreetKnowledgeLifecycleDefaultRetrievalState {
    param([Parameter(Mandatory=$true)]$Capsule)
    $louis=([string]$Capsule.review.louisDecision).ToUpperInvariant();$caine=([string]$Capsule.review.caineGate).ToUpperInvariant()
    if($louis -match 'CAUTION' -or $caine -match 'CAUTION'){return 'CAUTION'}
    return 'ACTIVE'
}

function Get-StreetKnowledgeLifecycleClass {
    param($Entry=$null,$Capsule=$null)
    if($null -ne $Entry -and [string]$Entry.classification -in @('FOUNDATIONAL','CURRENT','TIME_SENSITIVE','HYPOTHESIS')){return [string]$Entry.classification}
    if($null -ne $Capsule){return (Get-StreetKnowledgeLifecycleDefaultClass -Capsule $Capsule)}
    return 'CURRENT'
}

function Get-StreetKnowledgeLifecycleRetrievalState {
    param($Entry=$null,$Capsule=$null)
    if($null -ne $Entry -and [string]$Entry.retrievalState -in @('ACTIVE','CAUTION','SUPERSEDED','RETIRED')){return [string]$Entry.retrievalState}
    if($null -ne $Capsule){return (Get-StreetKnowledgeLifecycleDefaultRetrievalState -Capsule $Capsule)}
    return 'ACTIVE'
}

function Register-StreetKnowledgeLifecycleCapsule {
    param([Parameter(Mandatory=$true)]$Capsule,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if(([string]$Capsule.status).ToLowerInvariant() -ne 'accepted'){throw 'Only accepted knowledge capsules may enter the lifecycle index.'}
    if([string]$Capsule.learnerId -ne [string]$context.Identity.LearnerId -or [string]$Capsule.objectiveId -ne [string]$context.Identity.ObjectiveId -or [string]$Capsule.learnerScope -ne [string]$context.Identity.LearnerScope){throw 'Knowledge capsule identity does not match lifecycle index learner/objective.'}
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $id=([string]$Capsule.capsuleId).ToLowerInvariant();$existing=@($index.entries|Where-Object{[string]$_.capsuleId -eq $id}|Select-Object -First 1)
    if($existing.Count -gt 0){return [pscustomobject]@{Created=$false;Entry=$existing[0];IndexPath=$context.IndexPath}}
    $now=(Get-Date).ToString('o')
    $entry=[pscustomobject][ordered]@{capsuleId=$id;classification=(Get-StreetKnowledgeLifecycleDefaultClass -Capsule $Capsule);retrievalState=(Get-StreetKnowledgeLifecycleDefaultRetrievalState -Capsule $Capsule);supersededBy='';createdAt=$now;updatedAt=$now;lastReviewedAt='';lastReviewer='controller';reason='Initial conservative controller classification; FOUNDATIONAL is never assigned automatically.';pendingProposal=$null}
    $index.entries=@($index.entries)+@($entry)
    [void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    return [pscustomobject]@{Created=$true;Entry=$entry;IndexPath=$context.IndexPath}
}

function Sync-StreetKnowledgeLifecycleIndex {
    param($Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null,[switch]$Force)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile -CreateIfMissing
    $completed=if($null -ne $index.PSObject.Properties['backfillCompletedAt']){[string]$index.backfillCompletedAt}else{''}
    if(-not $Force -and -not [string]::IsNullOrWhiteSpace($completed)){return [pscustomobject]@{Added=0;Scanned=0;Skipped=$true;IndexPath=$context.IndexPath}}
    if(-not(Get-Command Read-StreetKnowledgeCapsule -CommandType Function -ErrorAction SilentlyContinue)){return [pscustomobject]@{Added=0;Scanned=0;Skipped=$true;IndexPath=$context.IndexPath}}
    $known=@{};foreach($entry in @($index.entries)){if([string]$entry.capsuleId -match '^[0-9a-f]{64}$'){$known[[string]$entry.capsuleId]=$true}}
    $added=0;$scanned=0
    if(Test-Path -LiteralPath $context.RecordsRoot -PathType Container){
        foreach($file in @(Get-ChildItem -LiteralPath $context.RecordsRoot -File -Filter '*.json' -ErrorAction SilentlyContinue|Sort-Object Name)){
            $scanned++
            try{$capsule=Read-StreetKnowledgeCapsule -Path $file.FullName}catch{continue}
            $id=([string]$capsule.capsuleId).Trim().ToLowerInvariant()
            if($id -notmatch '^[0-9a-f]{64}$' -or $known.ContainsKey($id)){continue}
            if(([string]$capsule.status).ToLowerInvariant() -ne 'accepted'){continue}
            if([string]$capsule.learnerId -ne [string]$context.Identity.LearnerId -or [string]$capsule.objectiveId -ne [string]$context.Identity.ObjectiveId){continue}
            $now=(Get-Date).ToString('o')
            $entry=[pscustomobject][ordered]@{capsuleId=$id;classification=(Get-StreetKnowledgeLifecycleDefaultClass -Capsule $capsule);retrievalState=(Get-StreetKnowledgeLifecycleDefaultRetrievalState -Capsule $capsule);supersededBy='';createdAt=$now;updatedAt=$now;lastReviewedAt='';lastReviewer='controller';reason='Backfilled existing accepted capsule conservatively; FOUNDATIONAL is never assigned automatically.';pendingProposal=$null}
            $index.entries=@($index.entries)+@($entry);$known[$id]=$true;$added++
        }
    }
    $stamp=(Get-Date).ToString('o')
    if($null -eq $index.PSObject.Properties['backfillCompletedAt']){$index|Add-Member -NotePropertyName backfillCompletedAt -NotePropertyValue $stamp}else{$index.backfillCompletedAt=$stamp}
    [void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    return [pscustomobject]@{Added=$added;Scanned=$scanned;Skipped=$false;IndexPath=$context.IndexPath}
}

function Get-StreetKnowledgeLifecycleEntry {
    param([Parameter(Mandatory=$true)][string]$CapsuleId,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $id=$CapsuleId.Trim().ToLowerInvariant();if($id -notmatch '^[0-9a-f]{64}$'){return $null}
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $row=@($index.entries|Where-Object{[string]$_.capsuleId -eq $id}|Select-Object -First 1)
    if($row.Count -eq 0){return $null};return $row[0]
}

$script:StreetKnowledgeProvenanceCache=@{}
function Find-StreetKnowledgeCapsuleByProvenance {
    # Incremental provenance index: each capsule file is parsed once per process (capsule files are content-addressed),
    # so repeated lookups cost a directory listing instead of N JSON parses.
    param([Parameter(Mandatory=$true)][string]$RecordsRoot,[Parameter(Mandatory=$true)][ValidateSet('normalizedRecordPath','rawArtifactPath')][string]$Field,[AllowEmptyString()][string]$PortableReference)
    $cacheKey=$RecordsRoot.ToLowerInvariant()
    if(-not $script:StreetKnowledgeProvenanceCache.ContainsKey($cacheKey)){$script:StreetKnowledgeProvenanceCache[$cacheKey]=@{}}
    $known=$script:StreetKnowledgeProvenanceCache[$cacheKey]
    $present=New-Object 'System.Collections.Generic.HashSet[string]'
    foreach($file in @(Get-ChildItem -LiteralPath $RecordsRoot -File -Filter '*.json' -ErrorAction SilentlyContinue)){
        [void]$present.Add($file.FullName)
        if($known.ContainsKey($file.FullName)){continue}
        try{$capsule=Read-StreetKnowledgeCapsule -Path $file.FullName}catch{continue}
        $known[$file.FullName]=@{normalizedRecordPath=[string]$capsule.provenance.normalizedRecordPath;rawArtifactPath=[string]$capsule.provenance.rawArtifactPath}
    }
    foreach($cachedPath in @($known.Keys)){if(-not $present.Contains([string]$cachedPath)){$known.Remove($cachedPath)}}
    foreach($cachedPath in @($known.Keys)){if([string]$known[$cachedPath][$Field] -eq $PortableReference){return [string]$cachedPath}}
    return ''
}

function Get-StreetKnowledgeLifecycleForRecordPath {
    param([Parameter(Mandatory=$true)][string]$RecordPath,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if(-not(Test-Path -LiteralPath $context.RecordsRoot -PathType Container)){return $null}
    $homeRootValue=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{$context.StateRoot}
    $portable=if(Get-Command ConvertTo-StreetKnowledgePortableReference -CommandType Function -ErrorAction SilentlyContinue){ConvertTo-StreetKnowledgePortableReference -Reference $RecordPath -HomeRoot $homeRootValue}else{''}
    $matchedPath=Find-StreetKnowledgeCapsuleByProvenance -RecordsRoot ([string]$context.RecordsRoot) -Field normalizedRecordPath -PortableReference ([string]$portable)
    foreach($file in @($(if(-not [string]::IsNullOrWhiteSpace($matchedPath)){Get-Item -LiteralPath $matchedPath -ErrorAction SilentlyContinue}))){
        try{$capsule=Read-StreetKnowledgeCapsule -Path $file.FullName}catch{continue}
        if([string]$capsule.provenance.normalizedRecordPath -ne [string]$portable){continue}
        $entry=Get-StreetKnowledgeLifecycleEntry -CapsuleId ([string]$capsule.capsuleId) -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
        return [pscustomobject]@{Capsule=$capsule;Entry=$entry;Classification=(Get-StreetKnowledgeLifecycleClass -Entry $entry -Capsule $capsule);RetrievalState=(Get-StreetKnowledgeLifecycleRetrievalState -Entry $entry -Capsule $capsule)}
    }
    return $null
}

function Get-StreetKnowledgeLifecycleAuditContext {
    param([Parameter(Mandatory=$true)][string]$RawArtifactPath,[AllowEmptyString()][string]$AuditTargetId='',$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    if(-not(Test-Path -LiteralPath $context.RecordsRoot -PathType Container)){return $null}
    $homeRootValue=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{$context.StateRoot}
    $portable=if(Get-Command ConvertTo-StreetKnowledgePortableReference -CommandType Function -ErrorAction SilentlyContinue){ConvertTo-StreetKnowledgePortableReference -Reference $RawArtifactPath -HomeRoot $homeRootValue}else{''}
    $matchedPath=Find-StreetKnowledgeCapsuleByProvenance -RecordsRoot ([string]$context.RecordsRoot) -Field rawArtifactPath -PortableReference ([string]$portable)
    foreach($file in @($(if(-not [string]::IsNullOrWhiteSpace($matchedPath)){Get-Item -LiteralPath $matchedPath -ErrorAction SilentlyContinue}))){
        try{$capsule=Read-StreetKnowledgeCapsule -Path $file.FullName}catch{continue}
        if([string]$capsule.provenance.rawArtifactPath -ne [string]$portable){continue}
        $registered=Register-StreetKnowledgeLifecycleCapsule -Capsule $capsule -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
        $entry=$registered.Entry
        return [pscustomobject]@{AuditTargetId=$AuditTargetId;Capsule=$capsule;Entry=$entry;Classification=(Get-StreetKnowledgeLifecycleClass -Entry $entry -Capsule $capsule);RetrievalState=(Get-StreetKnowledgeLifecycleRetrievalState -Entry $entry -Capsule $capsule)}
    }
    return $null
}

function Get-StreetKnowledgeLifecycleProposal {
    param([AllowEmptyString()][string]$Text,$CurrentEntry=$null,[string[]]$ReplacementCandidates=@())
    if([string]::IsNullOrWhiteSpace($Text)){return [pscustomobject]@{Valid=$false;Classification='';RetrievalState='';SupersededBy='';Reason='No lifecycle recommendation was present.'}}
    $clean=[string]$Text;$classes=@()
    if($clean -match '(?i)\bfoundational\b|\b(?:durable|stable|timeless)[ \t]+(?:principle|concept|definition|formula|method)\b'){$classes+=@('FOUNDATIONAL')}
    if($clean -match '(?i)\btime[- ]sensitive\b|\bdated\b|\bmarket[ \t]+snapshot\b|\bneeds?[ \t]+(?:refresh|rechecking|updating)\b|\bcan[ \t]+become[ \t]+stale\b'){$classes+=@('TIME_SENSITIVE')}
    if($clean -match '(?i)\bhypothesis\b|\btentative\b|\bunproven\b|\binvestigation[ \t]+lead\b'){$classes+=@('HYPOTHESIS')}
    if($clean -match '(?i)\bcurrent[ \t]+knowledge\b|\bordinary[ \t]+current\b|\bcurrent[ \t]+fact\b|\bnot[ \t]+foundational\b'){$classes+=@('CURRENT')}
    $classes=@($classes|Select-Object -Unique)
    if($classes.Count -gt 1){return [pscustomobject]@{Valid=$false;Classification='';RetrievalState='';SupersededBy='';Reason='Conflicting lifecycle classifications were stated.'}}
    $states=@();$replacement=''
    if($clean -match '(?i)\bretire(?:d|ment)?\b|\bobsolete\b|\bno[ \t]+longer[ \t]+(?:use|usable|retrieve|reliable)\b|\bdo[ \t]+not[ \t]+retrieve\b'){$states+=@('RETIRED')}
    if($clean -match '(?i)\bsupersed(?:e|ed|es|ing)\b|\breplaced?[ \t]+by\b'){$states+=@('SUPERSEDED');$hashMatches=@([regex]::Matches($clean,'(?i)\b[0-9a-f]{64}\b')|ForEach-Object{$_.Value.ToLowerInvariant()});foreach($hash in $hashMatches){if(@($ReplacementCandidates) -contains $hash){$replacement=$hash;break}}}
    if($clean -match '(?i)\b(?:use|used|using)[ \t]+with[ \t]+caution\b|\bremain(?:s)?[ \t]+(?:under[ \t]+)?caution\b|\bretriev(?:e|able)[ \t]+with[ \t]+caution\b'){$states+=@('CAUTION')}
    if($clean -match '(?i)\bremain(?:s)?[ \t]+active\b|\bkeep[ \t]+active\b|\bstill[ \t]+valid\b|\bretain(?:ed)?[ \t]+for[ \t]+retrieval\b|\bcontinue[ \t]+to[ \t]+use\b'){$states+=@('ACTIVE')}
    $states=@($states|Select-Object -Unique)
    if($states.Count -gt 1){return [pscustomobject]@{Valid=$false;Classification='';RetrievalState='';SupersededBy='';Reason='Conflicting lifecycle retrieval actions were stated.'}}
    $classification=if($classes.Count -eq 1){[string]$classes[0]}elseif($null -ne $CurrentEntry){[string]$CurrentEntry.classification}else{''}
    $state=if($states.Count -eq 1){[string]$states[0]}elseif($null -ne $CurrentEntry){[string]$CurrentEntry.retrievalState}else{''}
    if($state -eq 'SUPERSEDED' -and $replacement -notmatch '^[0-9a-f]{64}$'){return [pscustomobject]@{Valid=$false;Classification=$classification;RetrievalState=$state;SupersededBy='';Reason='Supersession was proposed without an exact allowed replacement capsuleId.'}}
    $changed=($null -eq $CurrentEntry -or $classification -ne [string]$CurrentEntry.classification -or $state -ne [string]$CurrentEntry.retrievalState -or ($state -eq 'SUPERSEDED' -and $replacement -ne [string]$CurrentEntry.supersededBy))
    $reason=$clean.Trim();if($reason.Length -gt 700){$reason=$reason.Substring(0,700).Trim()+' [bounded]'}
    return [pscustomobject]@{Valid=($changed -and -not [string]::IsNullOrWhiteSpace($classification) -and -not [string]::IsNullOrWhiteSpace($state));Classification=$classification;RetrievalState=$state;SupersededBy=$replacement;Reason=$reason}
}

function Set-StreetKnowledgeLifecycleProposal {
    param([Parameter(Mandatory=$true)][string]$CapsuleId,[Parameter(Mandatory=$true)]$Proposal,[AllowEmptyString()][string]$AuditTargetId='',[AllowEmptyString()][string]$AuditPath='',$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    if(-not [bool]$Proposal.Valid){return [pscustomobject]@{Saved=$false;Reason='Proposal is not valid.'}}
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile;$id=$CapsuleId.ToLowerInvariant();$row=@($index.entries|Where-Object{[string]$_.capsuleId -eq $id}|Select-Object -First 1);if($row.Count -eq 0){throw ('Lifecycle proposal capsule is not indexed: '+$id)}
    $entry=$row[0];$entry.pendingProposal=[pscustomobject][ordered]@{classification=[string]$Proposal.Classification;retrievalState=[string]$Proposal.RetrievalState;supersededBy=[string]$Proposal.SupersededBy;reason=[string]$Proposal.Reason;proposedBy='louis';proposedAt=(Get-Date).ToString('o');auditTargetId=$AuditTargetId;auditPath=$AuditPath}
    $entry.updatedAt=(Get-Date).ToString('o');$entry.lastReviewer='louis'
    [void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    return [pscustomobject]@{Saved=$true;Entry=$entry}
}

function Get-StreetPendingKnowledgeLifecycleProposal {
    param($Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $rows=@($index.entries|Where-Object{$null -ne $_.pendingProposal}|Sort-Object @{Expression={try{[DateTime]::Parse([string]$_.pendingProposal.proposedAt)}catch{[DateTime]::MinValue}}})
    if($rows.Count -eq 0){return $null};return $rows[0]
}

function Confirm-StreetKnowledgeLifecycleProposal {
    param([Parameter(Mandatory=$true)][string]$CapsuleId,[Parameter(Mandatory=$true)][string]$CaineText,$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile;$index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile;$id=$CapsuleId.ToLowerInvariant();$row=@($index.entries|Where-Object{[string]$_.capsuleId -eq $id}|Select-Object -First 1);if($row.Count -eq 0){return [pscustomobject]@{Applied=$false;Reason='Capsule is not indexed.'}}
    $entry=$row[0];if($null -eq $entry.pendingProposal){return [pscustomobject]@{Applied=$false;Reason='No pending Louis lifecycle proposal exists.'}}
    $gate=if(Get-Command Get-StreetCaineFinalGate -CommandType Function -ErrorAction SilentlyContinue){Get-StreetCaineFinalGate -Text $CaineText}else{'UNKNOWN'}
    if($gate -eq 'FAIL'){$entry.pendingProposal=$null;$entry.updatedAt=(Get-Date).ToString('o');$entry.lastReviewedAt=(Get-Date).ToString('o');$entry.lastReviewer='caine';$entry.reason='Caine rejected the pending Louis lifecycle proposal. Existing retrieval state was preserved.';[void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile);return [pscustomobject]@{Applied=$false;Rejected=$true;Reason=$entry.reason}}
    if($gate -ne 'PASS'){return [pscustomobject]@{Applied=$false;Rejected=$false;Reason='Caine did not give an unqualified PASS, so the pending lifecycle proposal remains unapplied.'}}
    $proposal=$entry.pendingProposal;$class=[string]$proposal.classification;$state=[string]$proposal.retrievalState;$replacement=[string]$proposal.supersededBy
    if($class -notin @('FOUNDATIONAL','CURRENT','TIME_SENSITIVE','HYPOTHESIS') -or $state -notin @('ACTIVE','CAUTION','SUPERSEDED','RETIRED')){return [pscustomobject]@{Applied=$false;Reason='Pending lifecycle proposal is invalid.'}}
    if($state -eq 'SUPERSEDED'){
        if($replacement -notmatch '^[0-9a-f]{64}$' -or $replacement -eq $id){return [pscustomobject]@{Applied=$false;Reason='SUPERSEDED requires an exact different replacement capsuleId.'}}
        $replacementPath=Join-Path $context.RecordsRoot ($replacement+'.json');if(-not(Test-Path -LiteralPath $replacementPath -PathType Leaf)){return [pscustomobject]@{Applied=$false;Reason='Replacement capsule is not present in the active learner store.'}}
    }
    $resolvedSupersededBy=if($state -eq 'SUPERSEDED'){$replacement}else{''};$entry.classification=$class;$entry.retrievalState=$state;$entry.supersededBy=$resolvedSupersededBy;$entry.updatedAt=(Get-Date).ToString('o');$entry.lastReviewedAt=(Get-Date).ToString('o');$entry.lastReviewer='caine';$entry.reason='Louis proposed this lifecycle change and Caine confirmed it with PASS. Immutable capsule content remains preserved.';$entry.pendingProposal=$null
    [void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    return [pscustomobject]@{Applied=$true;Rejected=$false;Entry=$entry}
}

function Get-StreetKnowledgeLifecycleTransferEntries {
    param([string[]]$CapsuleIds=@(),$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null)
    [void](Sync-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    $wanted=@{};foreach($id in @($CapsuleIds)){if([string]$id -match '^[0-9a-fA-F]{64}$'){$wanted[([string]$id).ToLowerInvariant()]=$true}}
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $rows=@()
    foreach($entry in @($index.entries|Sort-Object capsuleId)){
        $id=([string]$entry.capsuleId).ToLowerInvariant();if($wanted.Count -gt 0 -and -not $wanted.ContainsKey($id)){continue}
        $rows+=@([pscustomobject][ordered]@{capsuleId=$id;classification=[string]$entry.classification;retrievalState=[string]$entry.retrievalState;supersededBy=[string]$entry.supersededBy;updatedAt=[string]$entry.updatedAt;lastReviewedAt=[string]$entry.lastReviewedAt;lastReviewer=[string]$entry.lastReviewer;reason=[string]$entry.reason})
    }
    return @($rows)
}

function Merge-StreetKnowledgeLifecycleTransferEntries {
    param([object[]]$Entries=@(),[AllowEmptyString()][string]$BundleId='',$Paths=$null,[AllowEmptyString()][string]$StateRoot='',$LearnerProfile=$null,[AllowEmptyString()][string]$ConflictRoot='')
    if(@($Entries).Count -eq 0){return [pscustomobject]@{Added=0;Duplicates=0;Conflicts=0}}
    $context=Get-StreetKnowledgeLifecyclePathContext -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $index=Get-StreetKnowledgeLifecycleIndex -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile
    $added=0;$duplicates=0;$conflicts=0
    foreach($incoming in @($Entries)){
        $id=([string]$incoming.capsuleId).Trim().ToLowerInvariant()
        if($id -notmatch '^[0-9a-f]{64}$'){throw 'Imported lifecycle metadata contains an invalid capsuleId.'}
        if([string]$incoming.classification -notin @('FOUNDATIONAL','CURRENT','TIME_SENSITIVE','HYPOTHESIS')){throw ('Imported lifecycle classification is invalid for '+$id+'.')}
        if([string]$incoming.retrievalState -notin @('ACTIVE','CAUTION','SUPERSEDED','RETIRED')){throw ('Imported lifecycle retrieval state is invalid for '+$id+'.')}
        $replacement=([string]$incoming.supersededBy).Trim().ToLowerInvariant()
        if([string]$incoming.retrievalState -eq 'SUPERSEDED' -and ($replacement -notmatch '^[0-9a-f]{64}$' -or -not(Test-Path -LiteralPath (Join-Path $context.RecordsRoot ($replacement+'.json')) -PathType Leaf))){throw ('Imported SUPERSEDED lifecycle entry '+$id+' lacks its exact replacement capsule in the target store.')}
        if(-not(Test-Path -LiteralPath (Join-Path $context.RecordsRoot ($id+'.json')) -PathType Leaf)){throw ('Imported lifecycle metadata references a capsule not present in the target store: '+$id)}
        $matchingEntries=@($index.entries|Where-Object{[string]$_.capsuleId -eq $id}|Select-Object -First 1)
        if($matchingEntries.Count -eq 0){
            $now=(Get-Date).ToString('o')
            $incomingUpdatedAt=if([string]::IsNullOrWhiteSpace([string]$incoming.updatedAt)){$now}else{[string]$incoming.updatedAt}
            $incomingReviewer=if([string]::IsNullOrWhiteSpace([string]$incoming.lastReviewer)){'imported'}else{[string]$incoming.lastReviewer}
            $index.entries=@($index.entries)+@([pscustomobject][ordered]@{capsuleId=$id;classification=[string]$incoming.classification;retrievalState=[string]$incoming.retrievalState;supersededBy=$replacement;createdAt=$now;updatedAt=$incomingUpdatedAt;lastReviewedAt=[string]$incoming.lastReviewedAt;lastReviewer=$incomingReviewer;reason=('Imported validated lifecycle metadata from knowledge bundle '+$BundleId+'. '+[string]$incoming.reason).Trim();pendingProposal=$null})
            $added++;continue
        }
        $local=$matchingEntries[0]
        $same=([string]$local.classification -eq [string]$incoming.classification -and [string]$local.retrievalState -eq [string]$incoming.retrievalState -and [string]$local.supersededBy -eq $replacement)
        if($same){$duplicates++;continue}
        $conflicts++
        if(-not [string]::IsNullOrWhiteSpace($ConflictRoot)){
            New-Item -ItemType Directory -Path $ConflictRoot -Force|Out-Null
            $conflictPath=Join-Path $ConflictRoot ('lifecycle-'+$id+'.json')
            $conflict=[pscustomobject][ordered]@{schemaVersion=1;status='pending-review';conflictType='knowledge-lifecycle';capsuleId=$id;sourceBundleId=$BundleId;local=[pscustomobject]@{classification=[string]$local.classification;retrievalState=[string]$local.retrievalState;supersededBy=[string]$local.supersededBy};incoming=[pscustomobject]@{classification=[string]$incoming.classification;retrievalState=[string]$incoming.retrievalState;supersededBy=$replacement};updatedAt=(Get-Date).ToString('o');note='Lifecycle disagreement was preserved without overwriting the local retrieval decision. Louis/Caine review is required.'}
            Write-StreetJsonAtomic -Path $conflictPath -Object $conflict -Depth 10
        }
    }
    [void](Save-StreetKnowledgeLifecycleIndex -Index $index -Paths $Paths -StateRoot $StateRoot -LearnerProfile $LearnerProfile)
    return [pscustomobject]@{Added=$added;Duplicates=$duplicates;Conflicts=$conflicts}
}
