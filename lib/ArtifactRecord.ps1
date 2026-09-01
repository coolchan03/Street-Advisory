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
    $normalized=([string]$Text) -replace "\r\n","\n"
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
    $normalized=([string]$Text) -replace "\r\n","\n"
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
    try{$record=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}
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

