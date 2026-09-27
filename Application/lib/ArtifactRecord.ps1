function Get-StreetArtifactPropertyValue {
    param([Parameter(Mandatory=$true)]$Object,[Parameter(Mandatory=$true)][string]$Name,$Default=$null)
    if($null -eq $Object){return $Default}
    if($Object -is [System.Collections.IDictionary]){
        foreach($key in @($Object.Keys)){if(([string]$key) -ieq $Name){return $Object[$key]}}
        return $Default
    }
    $prop=$Object.PSObject.Properties[$Name]
    if($null -eq $prop){return $Default}
    return $prop.Value
}

function Limit-StreetArtifactText {
    param([AllowEmptyString()][string]$Text,[int]$MaximumCharacters=900)
    if($null -eq $Text){return ''}
    $clean=([string]$Text).Trim()
    if($MaximumCharacters -lt 80){$MaximumCharacters=80}
    if($clean.Length -le $MaximumCharacters){return $clean}
    return ($clean.Substring(0,$MaximumCharacters).TrimEnd()+' [bounded; full raw artifact preserved]')
}

function Get-StreetArtifactFirstSubstantiveParagraph {
    param([AllowEmptyString()][string]$Text,[int]$MaximumCharacters=900)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    $normalized=([string]$Text).Replace("`r`n","`n")
    foreach($block in @($normalized -split "\n\s*\n")){
        $candidate=([string]$block).Trim()
        if([string]::IsNullOrWhiteSpace($candidate)){continue}
        if($candidate -match '^(?s)```.*```$'){continue}
        if($candidate -match '(?im)^\s*(?:DECISION|VERDICT|FINAL[_ ]GATE|FLAGS|ERROR[_ ]FLAGS|NEXT[_ ]QUESTION|NEXT[_ ]ACTION)\s*:'){continue}
        $candidate=[regex]::Replace($candidate,'(?m)^#{1,6}\s*','')
        $candidate=[regex]::Replace($candidate,'(?m)^\s*[-*+]\s+','')
        if($candidate.Length -ge 30){return (Limit-StreetArtifactText -Text $candidate -MaximumCharacters $MaximumCharacters)}
    }
    return (Limit-StreetArtifactText -Text $Text -MaximumCharacters $MaximumCharacters)
}

function Get-StreetArtifactSubstantiveSentences {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return @()}
    $normalized=([string]$Text).Replace("`r`n","`n")
    $normalized=[regex]::Replace($normalized,'(?m)^\s*#{1,6}\s*','')
    $normalized=[regex]::Replace($normalized,'(?m)^\s*[-*+]\s+','')
    $normalized=[regex]::Replace($normalized,'(?im)^\s*(?:DECISION|VERDICT|FINAL[_ ]GATE|FLAGS|ERROR[_ ]FLAGS|NEXT[_ ]QUESTION|NEXT[_ ]ACTION)\s*:.*$','')
    $normalized=[regex]::Replace($normalized,'\s+',' ').Trim()
    if([string]::IsNullOrWhiteSpace($normalized)){return @()}
    $sentences=@([regex]::Split($normalized,'(?<=[.!?])\s+(?=[A-Z0-9])')|ForEach-Object{([string]$_).Trim()}|Where-Object{(-not [string]::IsNullOrWhiteSpace([string]$_)) -and (([string]$_) -notmatch '(?i)^(?:DECISION|VERDICT|FINAL[_ ]GATE|FLAGS|ERROR[_ ]FLAGS|NEXT[_ ]QUESTION|NEXT[_ ]ACTION)\s*:')})
    if($sentences.Count -eq 0){return @($normalized)}
    return @($sentences)
}

function Get-StreetArtifactFinding {
    param([AllowEmptyString()][string]$Text,[int]$MaximumCharacters=1000)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    if(Get-Command Get-StreetStructuredLabelValue -CommandType Function -ErrorAction SilentlyContinue){
        foreach($label in @('FINDING','FINDINGS','CONCLUSION','MANAGER_FINDING','RECORD_JUDGMENT','STREET_JUDGMENT')){
            $value=Get-StreetStructuredLabelValue -Text $Text -Label $label -Aliases @($label.Replace('_',' '))
            if(-not [string]::IsNullOrWhiteSpace($value)){return (Limit-StreetArtifactText -Text $value -MaximumCharacters $MaximumCharacters)}
        }
    }
    if(Get-Command Get-StreetMarkdownSection -CommandType Function -ErrorAction SilentlyContinue){
        foreach($heading in @('Finding','Findings','Section thesis','Whole-document thesis','Street inference','Pricing / profitability implications','Law-firm pricing/profitability application')){
            $part=Get-StreetMarkdownSection -Text $Text -Heading $heading
            if(-not [string]::IsNullOrWhiteSpace($part)){return (Limit-StreetArtifactText -Text $part -MaximumCharacters $MaximumCharacters)}
        }
    }
    foreach($sentence in @(Get-StreetArtifactSubstantiveSentences -Text $Text)){
        if(([string]$sentence).Length -ge 20){return (Limit-StreetArtifactText -Text ([string]$sentence) -MaximumCharacters $MaximumCharacters)}
    }
    return (Get-StreetArtifactFirstSubstantiveParagraph -Text $Text -MaximumCharacters $MaximumCharacters)
}

function Get-StreetArtifactUncertainty {
    param([AllowEmptyString()][string]$Text,[int]$MaximumCharacters=800)
    if([string]::IsNullOrWhiteSpace($Text)){return 'Raw artifact is empty; uncertainty cannot be assessed.'}
    if(Get-Command Get-StreetStructuredLabelValue -CommandType Function -ErrorAction SilentlyContinue){
        foreach($label in @('UNCERTAINTY','CONFIDENCE','CONFIDENCE_AND_LIMITS','CONFIDENCE_AND_LIMITATIONS')){
            $value=Get-StreetStructuredLabelValue -Text $Text -Label $label -Aliases @($label.Replace('_',' '))
            if(-not [string]::IsNullOrWhiteSpace($value)){return (Limit-StreetArtifactText -Text $value -MaximumCharacters $MaximumCharacters)}
        }
    }
    if(Get-Command Get-StreetMarkdownSection -CommandType Function -ErrorAction SilentlyContinue){
        foreach($heading in @('Confidence and limits','Confidence and limitations','Tensions and limitations')){
            $part=Get-StreetMarkdownSection -Text $Text -Heading $heading
            if(-not [string]::IsNullOrWhiteSpace($part)){return (Limit-StreetArtifactText -Text $part -MaximumCharacters $MaximumCharacters)}
        }
    }
    foreach($sentence in @(Get-StreetArtifactSubstantiveSentences -Text $Text)){
        $candidate=([string]$sentence).Trim()
        if($candidate -match '(?i)\b(uncertain|uncertainty|limit(?:ation)?s?|caution|unknown|insufficient|cannot conclude|does not establish|not a benchmark|generaliz|historical|context-dependent|weak source)\b'){
            return (Limit-StreetArtifactText -Text $candidate -MaximumCharacters $MaximumCharacters)
        }
    }
    return 'No explicit uncertainty statement was detected in the raw artifact; preserve the raw reasoning and require the downstream reviewer to assess uncertainty rather than treating silence as certainty.'
}

function New-StreetArtifactCoreRecord {
    param(
        [Parameter(Mandatory=$true)][string]$Role,
        [Parameter(Mandatory=$true)][string]$ArtifactType,
        [Parameter(Mandatory=$true)][ValidateSet('quick-answer','working-brief','decision-packet')][string]$OutputClass,
        [Parameter(Mandatory=$true)][string]$RawPath,
        [Parameter(Mandatory=$true)][string]$Question,
        [Parameter(Mandatory=$true)][string[]]$EvidenceSources,
        [Parameter(Mandatory=$true)][string]$RawText,
        [Parameter(Mandatory=$true)][string]$NextAction,
        [string]$Decision='',
        [string]$FinalGate='',
        [string[]]$Flags=@(),
        [string[]]$Warnings=@(),
        $Specialized=$null,
        [string]$Status='reviewed'
    )
    $evidence=@($EvidenceSources|ForEach-Object{([string]$_).Trim()}|Where-Object{$_}|Select-Object -Unique)
    $finding=Get-StreetArtifactFinding -Text $RawText -MaximumCharacters $(if($OutputClass -eq 'quick-answer'){650}elseif($OutputClass -eq 'working-brief'){1100}else{1500})
    $uncertainty=Get-StreetArtifactUncertainty -Text $RawText -MaximumCharacters $(if($OutputClass -eq 'quick-answer'){500}elseif($OutputClass -eq 'working-brief'){850}else{1200})
    $record=[ordered]@{
        schemaVersion=1
        normalizedAt=(Get-Date).ToString('o')
        role=$Role
        artifactType=$ArtifactType
        outputClass=$OutputClass
        rawPath=$RawPath
        status=$Status
        core=[ordered]@{
            question=([string]$Question).Trim()
            evidence=@($evidence)
            finding=$finding
            uncertainty=$uncertainty
            nextAction=([string]$NextAction).Trim()
        }
    }
    if(-not [string]::IsNullOrWhiteSpace($Decision)){$record['decision']=$Decision}
    if(-not [string]::IsNullOrWhiteSpace($FinalGate)){$record['finalGate']=$FinalGate}
    if(@($Flags).Count -gt 0){$record['flags']=@($Flags|Where-Object{$_}|Select-Object -Unique)}
    if(@($Warnings).Count -gt 0){$record['warnings']=@($Warnings|Where-Object{$_})}
    if($null -ne $Specialized){$record['specialized']=$Specialized}
    return [pscustomobject]$record
}

function Test-StreetArtifactCoreRecord {
    param([Parameter(Mandatory=$true)]$Record,[switch]$RequireRawFile)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $schema=Get-StreetArtifactPropertyValue -Object $Record -Name 'schemaVersion' -Default 0
    $role=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'role' -Default '')
    $artifactType=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'artifactType' -Default '')
    $outputClass=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'outputClass' -Default '')
    $rawPath=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'rawPath' -Default '')
    $core=Get-StreetArtifactPropertyValue -Object $Record -Name 'core' -Default $null
    if([int]$schema -ne 1){$errors.Add('schemaVersion must be 1.')}
    if([string]::IsNullOrWhiteSpace($role)){$errors.Add('role is blank.')}
    if([string]::IsNullOrWhiteSpace($artifactType)){$errors.Add('artifactType is blank.')}
    if($outputClass -notin @('quick-answer','working-brief','decision-packet')){$errors.Add('outputClass is invalid.')}
    if([string]::IsNullOrWhiteSpace($rawPath)){$errors.Add('rawPath is blank.')}
    elseif($RequireRawFile -and -not(Test-Path -LiteralPath $rawPath -PathType Leaf)){$errors.Add('rawPath does not exist.')}
    if($null -eq $core){$errors.Add('core is missing.')}
    else{
        foreach($field in @('question','finding','uncertainty','nextAction')){
            $value=[string](Get-StreetArtifactPropertyValue -Object $core -Name $field -Default '')
            if([string]::IsNullOrWhiteSpace($value)){$errors.Add('core.'+$field+' is blank.')}
        }
        $evidence=@(Get-StreetArtifactPropertyValue -Object $core -Name 'evidence' -Default @())
        if(@($evidence|Where-Object{-not [string]::IsNullOrWhiteSpace([string]$_)}).Count -eq 0){$errors.Add('core.evidence is empty.')}
    }
    $decision=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'decision' -Default '')
    if(-not [string]::IsNullOrWhiteSpace($decision) -and $decision -notin @('ACCEPT','ACCEPT_WITH_CAUTION','REVISE','KEEP','CAUTION','RETIRE')){$errors.Add('decision is not a recognized routing value.')}
    $finalGate=[string](Get-StreetArtifactPropertyValue -Object $Record -Name 'finalGate' -Default '')
    if(-not [string]::IsNullOrWhiteSpace($finalGate) -and $finalGate -notin @('PASS','PASS WITH CAUTION','FAIL')){$errors.Add('finalGate is not a recognized routing value.')}
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_})}
}

function Read-StreetArtifactCoreRecord {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$RequireRawFile)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Normalized artifact record does not exist: '+$Path)}
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'ARTIFACT_RECORD_BOUNDED_READER_UNAVAILABLE: AtomicFiles.ps1 must be loaded before normalized artifacts are read.'}
    try{$record=Read-StreetJsonBounded -Path $Path -MaximumBytes 4194304 -Description 'normalized artifact record'}
    catch{throw ('Normalized artifact record is unreadable: '+$Path+' | '+$_.Exception.Message)}
    $validation=Test-StreetArtifactCoreRecord -Record $record -RequireRawFile:$RequireRawFile
    if(-not [bool]$validation.Success){throw ('Normalized artifact record is invalid: '+$Path+' | '+(@($validation.Errors)-join '; '))}
    return $record
}

function Get-StreetArtifactLearningText {
    param([Parameter(Mandatory=$true)]$Record,[int]$MaximumCharacters=3200)
    $validation=Test-StreetArtifactCoreRecord -Record $Record
    if(-not [bool]$validation.Success){throw ('Cannot build learning text from invalid normalized record: '+(@($validation.Errors)-join '; '))}
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('Question: '+[string]$Record.core.question)
    $lines.Add('Finding: '+[string]$Record.core.finding)
    $lines.Add('Uncertainty: '+[string]$Record.core.uncertainty)
    $evidence=@($Record.core.evidence|Where-Object{-not [string]::IsNullOrWhiteSpace([string]$_)}|Select-Object -First 6)
    if($evidence.Count -gt 0){$lines.Add('Evidence/provenance: '+($evidence -join ' | '))}
    if($null -ne $Record.PSObject.Properties['decision']){$lines.Add('Reviewer decision: '+[string]$Record.decision)}
    if($null -ne $Record.PSObject.Properties['finalGate']){$lines.Add('Final gate: '+[string]$Record.finalGate)}
    if($null -ne $Record.PSObject.Properties['flags'] -and @($Record.flags).Count -gt 0){$lines.Add('Flags: '+(@($Record.flags)-join ', '))}
    $lines.Add('Next action: '+[string]$Record.core.nextAction)
    $lines.Add('Raw artifact: '+[string]$Record.rawPath)
    return (Limit-StreetArtifactText -Text ($lines -join [Environment]::NewLine) -MaximumCharacters $MaximumCharacters)
}

function Write-StreetArtifactCoreRecord {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Record)
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles.ps1 must be loaded before ArtifactRecord.ps1 writes a record.'}
    $validation=Test-StreetArtifactCoreRecord -Record $Record -RequireRawFile
    if(-not [bool]$validation.Success){throw ('Refusing to save invalid normalized artifact record: '+(@($validation.Errors)-join '; '))}
    Write-StreetJsonAtomic -Path $Path -Object $Record -Depth 20
    return $Path
}

function Write-StreetPolishedArtifact {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$Record,
        [string]$Title='Street Advisory artifact'
    )
    if(-not(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles.ps1 must be loaded before ArtifactRecord.ps1 writes a polished artifact.'}
    $validation=Test-StreetArtifactCoreRecord -Record $Record
    if(-not [bool]$validation.Success){throw ('Cannot render polished artifact from invalid record: '+(@($validation.Errors)-join '; '))}
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('# '+$Title)
    $lines.Add('')
    $lines.Add('Output class: '+[string]$Record.outputClass)
    $lines.Add('Role: '+[string]$Record.role)
    $lines.Add('Normalized: '+[string]$Record.normalizedAt)
    $lines.Add('')
    $lines.Add('## Core record')
    $lines.Add('')
    $lines.Add('**Question:** '+[string]$Record.core.question)
    $lines.Add('')
    $lines.Add('**Evidence/source:**')
    foreach($source in @($Record.core.evidence)){$lines.Add('- '+[string]$source)}
    $lines.Add('')
    $lines.Add('**Finding:** '+[string]$Record.core.finding)
    $lines.Add('')
    $lines.Add('**Uncertainty:** '+[string]$Record.core.uncertainty)
    $lines.Add('')
    $lines.Add('**Next action:** '+[string]$Record.core.nextAction)
    if($null -ne $Record.PSObject.Properties['decision']){$lines.Add('');$lines.Add('**Decision:** '+[string]$Record.decision)}
    if($null -ne $Record.PSObject.Properties['finalGate']){$lines.Add('');$lines.Add('**Final gate:** '+[string]$Record.finalGate)}
    if($null -ne $Record.PSObject.Properties['flags'] -and @($Record.flags).Count -gt 0){$lines.Add('');$lines.Add('**Flags:** '+(@($Record.flags)-join ', '))}
    if($null -ne $Record.PSObject.Properties['specialized'] -and $null -ne $Record.specialized){
        $lines.Add('');$lines.Add('## Specialized metadata');$lines.Add('')
        $specializedRows=New-Object 'System.Collections.Generic.List[object]'
        if($Record.specialized -is [System.Collections.IDictionary]){
            foreach($key in @($Record.specialized.Keys)){$specializedRows.Add([pscustomobject]@{Name=[string]$key;Value=$Record.specialized[$key]})}
        }else{
            foreach($property in @($Record.specialized.PSObject.Properties)){$specializedRows.Add([pscustomobject]@{Name=[string]$property.Name;Value=$property.Value})}
        }
        foreach($property in @($specializedRows|ForEach-Object{$_})){
            $value=$property.Value
            if($value -is [System.Array]){$display=@($value|ForEach-Object{[string]$_}) -join ', '}
            elseif($null -ne $value -and -not($value -is [string]) -and $value.PSObject.Properties.Count -gt 0){$display=$value|ConvertTo-Json -Compress -Depth 8}
            else{$display=[string]$value}
            $lines.Add('- **'+[string]$property.Name+':** '+$display)
        }
    }
    $lines.Add('')
    $lines.Add('## Traceability')
    $lines.Add('')
    $lines.Add('Raw agent artifact: '+[string]$Record.rawPath)
    $lines.Add('')
    $lines.Add('---')
    $lines.Add('This polished view is deterministic and generated only from the validated normalized record. It does not rewrite or duplicate the preserved raw agent reasoning.')
    Write-StreetUtf8NoBom -Path $Path -Text (($lines -join [Environment]::NewLine)+[Environment]::NewLine)
    return $Path
}


function Get-StreetKnowledgeSha256Text {
    param([AllowEmptyString()][string]$Text='')
    $bytes=[System.Text.Encoding]::UTF8.GetBytes([string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash($bytes)}finally{$sha.Dispose()}
    return ([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
}

function ConvertTo-StreetKnowledgePortableReference {
    param(
        [AllowEmptyString()][string]$Reference='',
        [AllowEmptyString()][string]$HomeRoot=''
    )
    $value=([string]$Reference).Trim()
    if([string]::IsNullOrWhiteSpace($value)){return ''}
    if($value -match '^(?i)https?://'){return $value}

    $portableHomeRoot=([string]$HomeRoot).Trim()
    if([string]::IsNullOrWhiteSpace($portableHomeRoot) -and (Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue)){
        $portableHomeRoot=Get-StreetAdvisoryHome
    }

    $fullPath=''
    try{if([System.IO.Path]::IsPathRooted($value)){$fullPath=[System.IO.Path]::GetFullPath($value)}}catch{$fullPath=''}
    if(-not [string]::IsNullOrWhiteSpace($fullPath) -and -not [string]::IsNullOrWhiteSpace($portableHomeRoot)){
        $homeFull=[System.IO.Path]::GetFullPath($portableHomeRoot).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
        $prefix=$homeFull+[System.IO.Path]::DirectorySeparatorChar
        if($fullPath.Equals($homeFull,[System.StringComparison]::OrdinalIgnoreCase)){return 'home:/' }
        if($fullPath.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){
            $relative=$fullPath.Substring($prefix.Length).Replace('\','/')
            return ('home:/'+$relative)
        }
    }

    if(-not [string]::IsNullOrWhiteSpace($fullPath) -and (Test-Path -LiteralPath $fullPath -PathType Leaf)){
        $hash=(Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
        return ('external-file:'+([System.IO.Path]::GetFileName($fullPath))+'|sha256:'+$hash)
    }
    if(-not [string]::IsNullOrWhiteSpace($fullPath)){return ('external-path:'+([System.IO.Path]::GetFileName($fullPath)))}
    return ('ref:'+$value)
}

function Get-StreetKnowledgeCapsuleSemanticPayload {
    param([Parameter(Mandatory=$true)]$Capsule)
    return [ordered]@{
        learnerId=[string]$Capsule.learnerId
        objectiveId=[string]$Capsule.objectiveId
        artifactType=[string]$Capsule.artifactType
        core=[ordered]@{
            question=[string]$Capsule.core.question
            evidence=@($Capsule.core.evidence|ForEach-Object{[string]$_})
            finding=[string]$Capsule.core.finding
            uncertainty=[string]$Capsule.core.uncertainty
        }
        review=[ordered]@{
            louisDecision=[string]$Capsule.review.louisDecision
            caineGate=[string]$Capsule.review.caineGate
        }
    }
}

function Get-StreetKnowledgeCapsuleContentHash {
    param([Parameter(Mandatory=$true)]$Capsule)
    $payload=Get-StreetKnowledgeCapsuleSemanticPayload -Capsule $Capsule
    return Get-StreetKnowledgeSha256Text -Text ($payload|ConvertTo-Json -Compress -Depth 12)
}

function Get-StreetKnowledgeCapsuleIntegrityHash {
    param([Parameter(Mandatory=$true)]$Capsule)
    $payload=[ordered]@{
        schemaVersion=[int]$Capsule.schemaVersion
        capsuleId=[string]$Capsule.capsuleId
        contentHash=[string]$Capsule.contentHash
        createdAt=[string]$Capsule.createdAt
        learnerId=[string]$Capsule.learnerId
        objectiveId=[string]$Capsule.objectiveId
        learnerScope=[string]$Capsule.learnerScope
        artifactType=[string]$Capsule.artifactType
        status=[string]$Capsule.status
        core=[ordered]@{
            question=[string]$Capsule.core.question
            evidence=@($Capsule.core.evidence|ForEach-Object{[string]$_})
            finding=[string]$Capsule.core.finding
            uncertainty=[string]$Capsule.core.uncertainty
            nextAction=[string]$Capsule.core.nextAction
        }
        review=[ordered]@{
            louisDecision=[string]$Capsule.review.louisDecision
            caineGate=[string]$Capsule.review.caineGate
        }
        provenance=[ordered]@{
            normalizedRecordPath=[string]$Capsule.provenance.normalizedRecordPath
            rawArtifactPath=[string]$Capsule.provenance.rawArtifactPath
        }
    }
    return Get-StreetKnowledgeSha256Text -Text ($payload|ConvertTo-Json -Compress -Depth 12)
}

function New-StreetKnowledgeCapsule {
    param(
        [Parameter(Mandatory=$true)]$Record,
        [Parameter(Mandatory=$true)]$LearnerProfile,
        [Parameter(Mandatory=$true)][string]$SourceRecordPath,
        $LouisRecord=$null,
        $CaineRecord=$null,
        [AllowEmptyString()][string]$HomeRoot=''
    )
    $validation=Test-StreetArtifactCoreRecord -Record $Record
    if(-not [bool]$validation.Success){throw ('Cannot promote invalid normalized artifact record into knowledge: '+(@($validation.Errors)-join '; '))}
    if(([string]$Record.status).Trim().ToLowerInvariant() -ne 'accepted'){throw 'Only normalized records with status=accepted may become durable knowledge capsules.'}

    $learnerId=([string]$LearnerProfile.AgentId).Trim().ToLowerInvariant()
    $objectiveId=([string]$LearnerProfile.ObjectiveId).Trim().ToLowerInvariant()
    if($learnerId -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw 'Knowledge capsule learnerId is invalid.'}
    if($objectiveId -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Knowledge capsule objectiveId is invalid.'}
    $scope=if(Get-Command Get-StreetAdvisoryLearnerStateScopeKey -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $LearnerProfile}else{$learnerId+'--'+$objectiveId}

    $portableEvidence=New-Object 'System.Collections.Generic.List[string]'
    foreach($item in @($Record.core.evidence)){
        $portable=ConvertTo-StreetKnowledgePortableReference -Reference ([string]$item) -HomeRoot $HomeRoot
        if(-not [string]::IsNullOrWhiteSpace($portable) -and -not $portableEvidence.Contains($portable)){$portableEvidence.Add($portable)}
    }

    $louisDecision=''
    if($null -ne $LouisRecord -and $null -ne $LouisRecord.PSObject.Properties['decision']){$louisDecision=[string]$LouisRecord.decision}
    $caineGate=''
    if($null -ne $CaineRecord -and $null -ne $CaineRecord.PSObject.Properties['finalGate']){$caineGate=[string]$CaineRecord.finalGate}

    $capsule=[pscustomobject][ordered]@{
        schemaVersion=1
        capsuleId=''
        contentHash=''
        integrityHash=''
        createdAt=if(-not [string]::IsNullOrWhiteSpace([string]$Record.normalizedAt)){[string]$Record.normalizedAt}else{(Get-Date).ToString('o')}
        learnerId=$learnerId
        objectiveId=$objectiveId
        learnerScope=[string]$scope
        artifactType=[string]$Record.artifactType
        status='accepted'
        core=[pscustomobject][ordered]@{
            question=[string]$Record.core.question
            evidence=@($portableEvidence|ForEach-Object{$_})
            finding=[string]$Record.core.finding
            uncertainty=[string]$Record.core.uncertainty
            nextAction=[string]$Record.core.nextAction
        }
        review=[pscustomobject][ordered]@{
            louisDecision=$louisDecision
            caineGate=$caineGate
        }
        provenance=[pscustomobject][ordered]@{
            normalizedRecordPath=(ConvertTo-StreetKnowledgePortableReference -Reference $SourceRecordPath -HomeRoot $HomeRoot)
            rawArtifactPath=(ConvertTo-StreetKnowledgePortableReference -Reference ([string]$Record.rawPath) -HomeRoot $HomeRoot)
        }
    }
    $contentHash=Get-StreetKnowledgeCapsuleContentHash -Capsule $capsule
    $capsule.capsuleId=$contentHash
    $capsule.contentHash=$contentHash
    $capsule.integrityHash=Get-StreetKnowledgeCapsuleIntegrityHash -Capsule $capsule
    return $capsule
}

function Test-StreetKnowledgeCapsule {
    param([Parameter(Mandatory=$true)]$Capsule)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    try{if([int]$Capsule.schemaVersion -ne 1){$errors.Add('schemaVersion must be 1.')}}catch{$errors.Add('schemaVersion is invalid.')}
    foreach($name in @('capsuleId','contentHash','integrityHash','learnerId','objectiveId','learnerScope','artifactType','status')){
        if([string]::IsNullOrWhiteSpace([string]$Capsule.$name)){$errors.Add($name+' is blank.')}
    }
    if([string]$Capsule.status -ne 'accepted'){$errors.Add('status must be accepted.')}
    if([string]$Capsule.capsuleId -notmatch '^[0-9a-f]{64}$' -or [string]$Capsule.contentHash -notmatch '^[0-9a-f]{64}$' -or [string]$Capsule.integrityHash -notmatch '^[0-9a-f]{64}$'){
        $errors.Add('hash fields must be lowercase SHA-256 values.')
    }
    if($null -eq $Capsule.core){$errors.Add('core is missing.')}else{
        foreach($field in @('question','finding','uncertainty','nextAction')){
            if([string]::IsNullOrWhiteSpace([string]$Capsule.core.$field)){$errors.Add('core.'+$field+' is blank.')}
        }
    }
    if($null -eq $Capsule.review){$errors.Add('review is missing.')}
    if($null -eq $Capsule.provenance){$errors.Add('provenance is missing.')}
    if($errors.Count -eq 0){
        $expectedContent=Get-StreetKnowledgeCapsuleContentHash -Capsule $Capsule
        if([string]$Capsule.contentHash -ne $expectedContent){$errors.Add('contentHash does not match capsule semantic content.')}
        if([string]$Capsule.capsuleId -ne [string]$Capsule.contentHash){$errors.Add('capsuleId must equal contentHash.')}
        $expectedIntegrity=Get-StreetKnowledgeCapsuleIntegrityHash -Capsule $Capsule
        if([string]$Capsule.integrityHash -ne $expectedIntegrity){$errors.Add('integrityHash does not match capsule content.')}
    }
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_})}
}

function Write-StreetKnowledgeCapsule {
    param([Parameter(Mandatory=$true)][string]$RecordsRoot,[Parameter(Mandatory=$true)]$Capsule)
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles.ps1 must be loaded before knowledge capsules are written.'}
    $validation=Test-StreetKnowledgeCapsule -Capsule $Capsule
    if(-not [bool]$validation.Success){throw ('Refusing invalid knowledge capsule: '+(@($validation.Errors)-join '; '))}

    $recordsRootFull=[System.IO.Path]::GetFullPath($RecordsRoot)
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
        [void](Assert-StreetNoReparsePointAncestors -Path $recordsRootFull -AllowMissingLeaf -Description 'knowledge capsule store')
    }
    New-Item -ItemType Directory -Path $recordsRootFull -Force|Out-Null
    $path=Join-Path $recordsRootFull ([string]$Capsule.capsuleId+'.json')
    if(Test-Path -LiteralPath $path -PathType Leaf){
        $existing=Read-StreetKnowledgeCapsule -Path $path
        if([string]$existing.contentHash -ne [string]$Capsule.contentHash){throw ('Knowledge capsule ID collision: '+[string]$Capsule.capsuleId)}
        return [pscustomobject]@{Created=$false;Path=$path;CapsuleId=[string]$Capsule.capsuleId}
    }
    Write-StreetJsonAtomic -Path $path -Object $Capsule -Depth 20
    return [pscustomobject]@{Created=$true;Path=$path;CapsuleId=[string]$Capsule.capsuleId}
}

function Read-StreetKnowledgeCapsule {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Knowledge capsule does not exist: '+$Path)}
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'KNOWLEDGE_CAPSULE_BOUNDED_READER_UNAVAILABLE: AtomicFiles.ps1 must be loaded before knowledge capsules are read.'}
    try{$capsule=Read-StreetJsonBounded -Path $Path -MaximumBytes 4194304 -Description 'knowledge capsule'}catch{throw ('Knowledge capsule is unreadable: '+$Path+' | '+$_.Exception.Message)}
    $validation=Test-StreetKnowledgeCapsule -Capsule $capsule
    if(-not [bool]$validation.Success){throw ('Knowledge capsule is invalid: '+$Path+' | '+(@($validation.Errors)-join '; '))}
    return $capsule
}
