if(-not(Get-Command Get-StreetApprovedQuestionTexts -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'LearningEvolution.ps1')}

function Get-StreetResearchObjectivePack {
    if(Get-Command Get-StreetAdvisoryObjectivePack -CommandType Function -ErrorAction SilentlyContinue){return (Get-StreetAdvisoryObjectivePack)}
    return $null
}

function Test-StreetDirectPricingEconomicsText {
    param([AllowEmptyString()][string]$Text,$ObjectivePack=$null)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    # A vague claim that something helps "profitability" or "matter economics" is
    # not enough. Street Advisory research should name at least one concrete pricing
    # or financial lever that a law firm can actually analyze or act on.
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    $pattern=if($null -ne $objective){[string]$objective.LeverRegex}else{'(?i)\b(?:pric(?:e|ed|ing)|billing[ -]rate|rate[ -](?:strategy|setting|economics|increase|discount)|fee[ -](?:strategy|arrangement|model|structure)|alternative[ -]fee|realization|write[ -]?down|write[ -]?off|billed[ -]value|contribution|margin(?:[ -](?:erosion|management|improvement))?|matter[ -](?:budget|budgeting|scope|scoping|staffing)|staffing[ -]leverage|leverage[ -](?:economics|model)|direct[ -]labor[ -]cost|cost[ -]to[ -]serve|WIP|accounts?[ -]receivable|A/R|collections?|cash[ -]conversion|working[ -]capital|revenue[ -]realization)\b'}
    $leverRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $pattern -Name 'leverRegex'}else{New-Object System.Text.RegularExpressions.Regex($pattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
    foreach($fragmentRaw in [regex]::Split([string]$Text,'(?:\r?\n|(?<=[.!?;])\s+|\s+\b(?:but|however)\b\s+)')){
        $fragment=([string]$fragmentRaw).Trim()
        if([string]::IsNullOrWhiteSpace($fragment) -or -not $leverRegex.IsMatch($fragment)){continue}
        foreach($bridgeMatch in $leverRegex.Matches($fragment)){
            $beforeStart=[Math]::Max(0,$bridgeMatch.Index-70);$before=$fragment.Substring($beforeStart,$bridgeMatch.Index-$beforeStart)
            $afterStart=$bridgeMatch.Index+$bridgeMatch.Length;$afterLength=[Math]::Min(90,$fragment.Length-$afterStart);$after=$(if($afterLength -gt 0){$fragment.Substring($afterStart,$afterLength)}else{''})
            $negatedBefore=($before -match '(?i)(?:unrelated\s+to|not\s+(?:related|relevant)\s+to|does\s+not\s+(?:relate|apply|contribute)\s+to|doesn''t\s+(?:relate|apply|contribute)\s+to|irrelevant\s+to)\b.{0,55}$|(?:outside|off[ -]mission)\s*$')
            $negatedAfter=($after -match '(?i)^\s*(?:is|are|was|were|remains?|seems?)?\s*(?:not\s+(?:relevant|related|applicable)|unrelated|irrelevant|off[ -]mission|outside\s+the\s+mission)\b')
            if($negatedBefore -or $negatedAfter){continue}
            return $true
        }
    }
    return $false
}

function Test-StreetQuantifiedPricingMethod {
    param([AllowEmptyString()][string]$Text)
    # Sourced numeric inputs are welcome, but never required: when providers
    # offer no valid benchmark, a transparent variable-based method is safer
    # than inventing an estimate to meet a quality target.
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    $method='(?is)\b(?:fee|price|budget|cost|profit|contribution|margin|realization|variance|rate|hourly)\b.{0,155}(?:=|\b(?:divid(?:ed|ing)\s+by|multipl(?:ied|ying)\s+by|subtract(?:ed|ing)?|equals|calculated\s+as|computed\s+as|difference\s+between|ratio\s+of)\b)'
    $reverse='(?is)\b(?:divid(?:e|ed|ing)|multipl(?:y|ied|ying)|subtract(?:ed|ing)?|calculate|compute)\b.{0,90}\b(?:fee|price|budget|cost|profit|contribution|margin|realization|variance|rate|hours?)\b'
    $formula='(?im)^\s*(?:[-*]\s*)?(?:[A-Za-z ]{0,55}\b(?:fee|price|budget|cost|profit|margin|rate|contribution|variance)\b.{0,65})\s*[=:]\s*[^\r\n]{5,180}[+*/-][^\r\n]{2,180}'
    return ([regex]::IsMatch($Text,$method) -or [regex]::IsMatch($Text,$reverse) -or [regex]::IsMatch($Text,$formula))
}

function Test-NativeStreetResearchOutput {
    param([AllowEmptyString()][string]$Text,[AllowEmptyString()][string]$EvidenceText='', [int]$ControllerEvidenceSourceCount=0,[AllowEmptyString()][string]$ResearchQuestion='',[switch]$Provisional)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $warnings=New-Object 'System.Collections.Generic.List[string]'
    $mathAudit=$null
    if([string]::IsNullOrWhiteSpace($Text)){$errors.Add('Report is empty.')}
    elseif($Text.Length -lt 220){$errors.Add('Report is too short to contain a reviewable evidence-grounded analysis (minimum 220 characters).')}
    elseif($Text.Length -lt 650){$warnings.Add('Report is unusually concise; this is allowed if the evidence/source, finding, uncertainty, and mission-relevant reasoning are still reviewable.')}

    if($Provisional){$warnings.Add('PROVISIONAL_SINGLE_SOURCE: This analysis is tentative and NEEDS FURTHER REVIEW using another independent source. It cannot be published as accepted knowledge.')}
    $wordCount=@([regex]::Matches([string]$Text,'\b[\p{L}\p{N}][\p{L}\p{N}\-''/]*\b')).Count
    if(-not [string]::IsNullOrWhiteSpace($Text)){
        if($Text -match '(?im)^\s*(LLM request failed|LLM request timed out|Provider request failed)'){$errors.Add('Report contains a model/provider failure payload.')}
        $objective=Get-StreetResearchObjectivePack
        $domainPattern=if($null -ne $objective){[string]$objective.DomainRegex}else{'(?i)law[- ]firm|law\s+practice|legal\s+services|legal\s+practice|legal\s+matter|lawyer|attorney'}
        $domainRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $domainPattern -Name 'domainRegex'}else{New-Object System.Text.RegularExpressions.Regex($domainPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
        $domainContext=if([string]::IsNullOrWhiteSpace($ResearchQuestion)){[string]$Text}else{([string]$Text+[Environment]::NewLine+[string]$ResearchQuestion)}
        $hasDomain=$domainRegex.IsMatch($domainContext)
        $hasEconomics=Test-StreetDirectPricingEconomicsText -Text $Text
        if(-not($hasDomain -and $hasEconomics)){$objectiveName=if($null -ne $objective){[string]$objective.DisplayName}else{'the active learning objective'};$errors.Add('Report is not directly useful to '+$objectiveName+' through the objective pack''s required concrete mission signals; generic adjacent-topic language is insufficient.')}
        if($null -ne $objective -and [string]$objective.ObjectiveId -eq 'law-firm-pricing-profitability' -and -not(Test-StreetQuantifiedPricingMethod -Text $Text)){
            if($Provisional){$warnings.Add('PROVISIONAL_SINGLE_SOURCE: Financial method was not established; capture this as an open question, not an unsupported calculation.')}elseif($ResearchQuestion -match '(?i)\b(?:calculat(?:e|ion)|comput(?:e|ation)|quantif(?:y|ication)|forecast|estimate|formula|budget variance|margin percentage|rate comparison|financial model)\b'){$errors.Add('FINANCIAL_EVIDENCE_GAP: quantitative research question requires a transparent input-to-output method or an explicit statement that the calculation is unsupported by available inputs.')}else{$warnings.Add('FINANCIAL_METHOD_NOT_APPLICABLE: this qualitative question can be judged on supported analysis and explicit limitations without an invented formula.')}
        }
        if(-not[string]::IsNullOrWhiteSpace($ResearchQuestion) -and -not(Test-StreetResearchAnswerAlignment -Question $ResearchQuestion -Answer $Text)){if($Provisional){$warnings.Add('PROVISIONAL_SINGLE_SOURCE: The source addresses only part of the assigned question; preserve topic gaps for independent follow-up.')}else{$errors.Add('Report drifted from the controller-assigned research question even though it remained inside the broader active objective.')}}

        # A Street report must be the analyst memo itself. A bounded repair can otherwise
        # drift into a meta-review that lists what the memo still needs while mentioning
        # enough source/economics terms to satisfy the ordinary substance checks. Keep this
        # narrow so legitimate recommendations inside a completed memo remain allowed.
        $opening=if($Text.Length -gt 700){$Text.Substring(0,700)}else{[string]$Text}
        $ending=if($Text.Length -gt 700){$Text.Substring($Text.Length-700)}else{[string]$Text}
        $metaOpening=($opening -match '(?is)^\s*(?:#{1,6}\s*)?(?:to\s+improve|to\s+enhance|the\s+(?:memo|report|analysis)\s+(?:needs?|should|must)|(?:several|the)\s+gaps?\s+(?:need|needs|should)\s+to\s+be\s+addressed|here(?:''s| is)\s+(?:a\s+)?(?:structured\s+)?(?:approach|breakdown)\s+to\s+(?:improve|enhance|fix))')
        $metaEnding=($ending -match '(?is)(?:final\s+answer\s*:\s*)?the\s+(?:memo|report|analysis)\s+needs?\s+to\s+be\s+(?:enhanced|improved|revised)|(?:the\s+memo|the\s+report)\s+should\s+(?:include|add|verify|incorporate)')
        if($metaOpening -and $metaEnding){$errors.Add('Report is a meta-review/checklist about improving a memo rather than the requested final analyst memo.')}

        # Provenance belongs primarily to the controller, not Street's prose format. The
        # web controller already preserves the exact evidence set and later rejects any URL
        # Street invents. Source IDs/URLs are therefore optional display aids. When they are
        # absent, Louis checks multi-source synthesis against REVIEW-EVIDENCE.md instead of
        # spending another model turn manufacturing citation labels. Explicit impossible S#
        # anchors are still a hard provenance error when the controller knows the source count.
        $sourceIdMatches=@([regex]::Matches($Text,'(?i)\bS(?<n>[1-9][0-9]*)\b'))
        $sourceIds=@($sourceIdMatches|ForEach-Object{$_.Value.ToUpperInvariant()}|Select-Object -Unique)
        $urls=@([regex]::Matches($Text,'https://[^\s\)\]\>"'']+')|ForEach-Object{$_.Value.TrimEnd('.',';',',',':')}|Select-Object -Unique)
        if($ControllerEvidenceSourceCount -gt 0){
            $badAnchors=New-Object 'System.Collections.Generic.List[string]'
            foreach($anchorMatch in $sourceIdMatches){
                $anchorNumber=[int]$anchorMatch.Groups['n'].Value
                if($anchorNumber -gt $ControllerEvidenceSourceCount){$badAnchors.Add(('S'+[string]$anchorNumber))}
            }
            $badAnchors=@($badAnchors|Select-Object -Unique)
            if($badAnchors.Count -gt 0){$errors.Add('Report cites source ID(s) outside the controller-preserved evidence set: '+($badAnchors -join ', ')+'.')}
        }

        if($Text -notmatch '(?i)limit|uncertain|caution|cannot conclude|does not establish|not a benchmark|source quality|context|histor'){$warnings.Add('Report does not explicitly discuss uncertainty/source limits; this check is queued for Louis verification before promotion.')}
        if($Text -notmatch '(?i)evidence|source|S[1-9]|according to|reported|found'){$warnings.Add('Report does not explicitly distinguish evidence from inference; source-fidelity verification is queued for Louis before promotion.')}
        if($Text -notmatch '(?i)recommend|should|can|could|use|track|measure|monitor|compare|investigat|decid|action|implication|apply|protect|reduce|increase|adjust|set|budget|scope|staff'){$warnings.Add('Practical usefulness to the active objective is not obvious from the prose; usefulness verification is queued for Louis before promotion.')}

        if(Get-Command Get-StreetArithmeticAudit -CommandType Function -ErrorAction SilentlyContinue){
            $mathAudit=Get-StreetArithmeticAudit -Text $Text
            foreach($mathError in @($mathAudit.Errors)){$errors.Add([string]$mathError)}
        }else{$errors.Add('Deterministic arithmetic validator is unavailable in the current controller process.')}
        if(Get-Command Get-StreetFinanceAudit -CommandType Function -ErrorAction SilentlyContinue){
            $financeAudit=Get-StreetFinanceAudit -Text $Text
            foreach($financeError in @($financeAudit.Errors)){$errors.Add([string]$financeError)}
        }else{$errors.Add('Deterministic finance validator is unavailable in the current controller process.')}
        if(-not[string]::IsNullOrWhiteSpace($EvidenceText)){
            if(Get-Command Test-StreetEvidenceContradictions -CommandType Function -ErrorAction SilentlyContinue){
                $contradictionAudit=Test-StreetEvidenceContradictions -Report $Text -EvidenceText $EvidenceText
                foreach($contradictionError in @($contradictionAudit.Errors)){$errors.Add([string]$contradictionError)}
            }else{$errors.Add('Deterministic evidence-contradiction validator is unavailable in the current controller process.')}
        }
    }
    $hosts=@()
    foreach($u in $urls){try{$hosts+=([System.Uri]$u).DnsSafeHost.ToLowerInvariant()}catch{}}
    $hosts=@($hosts|Where-Object{$_}|Select-Object -Unique)
    return [pscustomobject]@{
        Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_});Warnings=@($warnings|ForEach-Object{$_})
        WordCount=$wordCount;UrlCount=@($urls).Count;DistinctHosts=$hosts.Count;AnchorCount=@($sourceIds).Count;ArithmeticClaims=$(if($null -ne $mathAudit){@($mathAudit.Claims).Count}else{0})
    }
}


function Test-StreetMissionResearchQuestion {
    param([AllowEmptyString()][string]$Question,$ObjectivePack=$null)
    if([string]::IsNullOrWhiteSpace($Question)){return $false}
    $candidate=$Question.Trim()
    if($candidate.Length -lt 12 -or $candidate.Length -gt 600){return $false}
    if($candidate -match '[\x00-\x08\x0B\x0C\x0E-\x1F]'){return $false}
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    $domainPattern=if($null -ne $objective){[string]$objective.DomainRegex}else{'(?i)law[- ]firm|law\s+practice|legal\s+services|legal\s+practice|legal\s+matter|lawyer|attorney'}
    $domainRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $domainPattern -Name 'domainRegex'}else{New-Object System.Text.RegularExpressions.Regex($domainPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
    $hasDomain=$domainRegex.IsMatch($candidate)
    if(-not $hasDomain){return $false}

    # Keep topic selection materially narrower than report validation. A research
    # question must name a concrete objective lever, not merely say that a generic
    # adjacent topic affects the objective.
    $economicsTerms=if($null -ne $objective){[string]$objective.MissionTermsRegex}else{'(?:pricing|profitability|matter[ -](?:economics|profitability)|profit[ -]margin|financial[ -](?:impact|outcome)|economic[ -](?:impact|value|outcome))'}
    # Treat objective mission terms as a regex fragment but always group the fragment
    # before composing larger controller patterns so an alternation in a future pack
    # cannot change operator precedence outside its intended slot.
    $economicsGroup='(?:'+$economicsTerms+')'
    $offMissionPattern=('(?i)\b(?:unrelated\s+to|not\s+(?:related|relevant)\s+to|irrelevant\s+to)\s+'+$economicsGroup+'\b')
    $noEconomicsPattern=('(?i)\b(?:without\s+any|with\s+no|having\s+no|no)\s+'+$economicsGroup+'(?:\s+(?:or|and)\s+'+$economicsGroup+')*\s+(?:impact|effect|relevance|connection|implication)\b')
    $offMissionRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $offMissionPattern -Name 'missionTermsRegex/offMission'}else{New-Object System.Text.RegularExpressions.Regex($offMissionPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
    $noEconomicsRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $noEconomicsPattern -Name 'missionTermsRegex/noEconomics'}else{New-Object System.Text.RegularExpressions.Regex($noEconomicsPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
    $explicitlyOffMission=$offMissionRegex.IsMatch($candidate)
    $explicitlyNoEconomics=$noEconomicsRegex.IsMatch($candidate)
    if($explicitlyOffMission -or $explicitlyNoEconomics){return $false}

    return [bool](Test-StreetDirectPricingEconomicsText -Text $candidate -ObjectivePack $objective)
}

function Get-StreetMissionResearchQuestionBank {
    param($ObjectivePack=$null)
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    if($null -ne $objective){return @((@($objective.ResearchQuestionBank)+@(Get-StreetApprovedQuestionTexts -ObjectivePack $objective))|Select-Object -Unique)}
    throw 'Active objective pack is unavailable; the controller cannot safely choose a research curriculum.'
}

function Get-StreetLearningQuestionSelectionMode {
    param([int]$Roll=0)
    if($Roll -lt 1 -or $Roll -gt 100){$Roll=Get-Random -Minimum 1 -Maximum 101}
    if($Roll -le 60){return 'seed'}
    if($Roll -le 90){return 'followup'}
    return 'underexplored'
}

function Get-StreetResearchQuestionTopicAreaNames {
    param([Parameter(Mandatory=$true)][string]$Question,$ObjectivePack=$null)
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    $areas=@($objective.TopicAreas)
    $topicMatches=New-Object 'System.Collections.Generic.List[string]'
    foreach($area in $areas){
        if($null -eq $area){continue}
        $name=([string]$area.Name).Trim();$pattern=[string]$area.Pattern
        if([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($pattern)){continue}
        $rx=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $pattern -Name ('topicAreas.'+$name)}else{New-Object System.Text.RegularExpressions.Regex($pattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
        if($rx.IsMatch($Question)){$topicMatches.Add($name)}
    }
    return @($topicMatches|Select-Object -Unique)
}

function New-StreetQuestionNoveltyReference {
    param([string[]]$Questions=@(),$ObjectivePack=$null)
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    foreach($question in $Questions){
        if([string]::IsNullOrWhiteSpace($question)){continue}
        [pscustomobject]@{
            Normalized=[regex]::Replace($question.Trim().ToLowerInvariant(),'\s+',' ')
            Terms=@(Get-StreetResearchQuestionTerms -Question $question -ObjectivePack $objective)
        }
    }
}

function Test-StreetQuestionNoveltyReference {
    param([Parameter(Mandatory=$true)]$Candidate,[object[]]$Reference=@())
    foreach($recent in $Reference){
        if([string]$Candidate.Normalized -eq [string]$recent.Normalized){return $false}
        $candidateTerms=@($Candidate.Terms);$recentTerms=@($recent.Terms)
        if($candidateTerms.Count -lt 3 -or $recentTerms.Count -lt 3){continue}
        $intersection=0
        foreach($term in $candidateTerms){if($term -in $recentTerms){$intersection++}}
        $denominator=[Math]::Min($candidateTerms.Count,$recentTerms.Count)
        if($denominator -gt 0 -and $intersection -ge 3 -and ([double]$intersection/[double]$denominator) -ge 0.82){return $false}
    }
    return $true
}

function Select-StreetCuriositySeedQuestion {
    param(
        [string[]]$RecentQuestions=@(),
        [string[]]$SourceLimitedQuestions=@(),
        [ValidateSet('Random','Underexplored')][string]$SelectionMode='Random'
    )
    # One validated snapshot for this operation. Never cache across learner changes.
    # The previous per-comparison file reads made expanding the bank expensive.
    $objective=Get-StreetResearchObjectivePack
    $bank=@(Get-StreetMissionResearchQuestionBank -ObjectivePack $objective)
    if($bank.Count -lt 1){throw 'Street mission research-question seed bank is empty.'}
    $recentReference=@(New-StreetQuestionNoveltyReference -Questions $RecentQuestions -ObjectivePack $objective)
    $limitedReference=@(New-StreetQuestionNoveltyReference -Questions $SourceLimitedQuestions -ObjectivePack $objective)
    $comparison=@($recentReference)+@($limitedReference)
    $areaUse=@{}
    if($SelectionMode -eq 'Underexplored'){
        foreach($area in @($objective.TopicAreas)){$areaUse[[string]$area.Name]=0}
        foreach($recent in $RecentQuestions){
            if([string]::IsNullOrWhiteSpace($recent)){continue}
            foreach($name in @(Get-StreetResearchQuestionTopicAreaNames -Question $recent -ObjectivePack $objective)){
                if($areaUse.ContainsKey($name)){$areaUse[$name]=[int]$areaUse[$name]+1}
            }
        }
    }
    $eligible=New-Object 'System.Collections.Generic.List[object]'
    $cooldownSafe=New-Object 'System.Collections.Generic.List[object]'
    for($i=0;$i -lt $bank.Count;$i++){
        $candidate=[string]$bank[$i]
        if(-not(Test-StreetMissionResearchQuestion -Question $candidate -ObjectivePack $objective)){continue}
        $signature=@(New-StreetQuestionNoveltyReference -Questions @($candidate) -ObjectivePack $objective)[0]
        if(-not(Test-StreetQuestionNoveltyReference -Candidate $signature -Reference $limitedReference)){continue}
        $score=0
        if($SelectionMode -eq 'Underexplored'){
            $names=@(Get-StreetResearchQuestionTopicAreaNames -Question $candidate -ObjectivePack $objective)
            if($names.Count -lt 1){continue}
            $scores=@($names|ForEach-Object{if($areaUse.ContainsKey($_)){[int]$areaUse[$_]}else{0}})
            $score=[int](($scores|Measure-Object -Minimum).Minimum)
        }
        $row=[pscustomobject]@{Question=$candidate;SelectedIndex=$i;Score=$score}
        $cooldownSafe.Add($row)
        if(Test-StreetQuestionNoveltyReference -Candidate $signature -Reference $comparison){$eligible.Add($row)}
    }
    # Relax only recent-history diversity if exhausted; never active cooldowns.
    $pool=if($eligible.Count -gt 0){@($eligible|ForEach-Object{$_})}else{@($cooldownSafe|ForEach-Object{$_})}
    $pool=@($pool)
    if($pool.Count -lt 1){throw 'Street curiosity seed bank has no mission-safe seed outside active source-limited cooldowns.'}
    if($SelectionMode -eq 'Underexplored'){
        $minimum=[int](($pool|Measure-Object -Property Score -Minimum).Minimum)
        $pool=@($pool|Where-Object{[int]$_.Score -eq $minimum})
    }
    $row=$pool[(Get-Random -Minimum 0 -Maximum $pool.Count)]
    return [pscustomobject]@{
        Question=[string]$row.Question
        SelectedIndex=[int]$row.SelectedIndex
        NextCursor=(([int]$row.SelectedIndex+1)%$bank.Count)
        BankCount=$bank.Count
        SelectionMode=$SelectionMode.ToLowerInvariant()
    }
}

function Get-StreetMissionTopicAreas {
    $objective=Get-StreetResearchObjectivePack
    if($null -eq $objective){return @()}
    if($null -ne $objective.PSObject.Properties['TopicAreas']){return @($objective.TopicAreas)}
    return @()
}

function Test-StreetResearchQuestionTopicArea {
    param([Parameter(Mandatory=$true)][string]$Question)
    $areas=@(Get-StreetMissionTopicAreas)
    if($areas.Count -lt 1){return (Test-StreetMissionResearchQuestion -Question $Question)}
    foreach($area in $areas){
        $pattern=[string]$area.Pattern
        if([string]::IsNullOrWhiteSpace($pattern)){continue}
        $rx=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $pattern -Name ('topicAreas.'+[string]$area.Name)}else{New-Object System.Text.RegularExpressions.Regex($pattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
        if($rx.IsMatch($Question)){return $true}
    }
    return $false
}

function Test-StreetResearchQuestionUnsupportedPremise {
    param([Parameter(Mandatory=$true)][string]$Question)
    if([string]::IsNullOrWhiteSpace($Question)){return $false}
    $q=[regex]::Replace($Question.Trim(),'\x1b\[[0-9;]*m','')
    # Curiosity should investigate causation rather than smuggle it in as settled fact.
    # "whether X causes Y" is allowed; "why/how does X cause Y" is not.
    if($q -match '(?i)\b(?:why\s+(?:does|do|is|are)|how\s+(?:does|do|is|are))\b.{0,180}\b(?:cause|causes|caused|drive|drives|driven|lead|leads|led|result|results|resulted)\b'){return $true}
    if($q -match '(?i)\b(?:always|necessarily|inevitably|every)\b.{0,120}\b(?:cause|causes|drive|drives|lead|leads|lose money|unprofitable)\b'){return $true}
    return $false
}

function Get-StreetAcceptedKnowledgePlanningSummary {
    param(
        [Parameter(Mandatory=$true)][string]$KnowledgeRecordsRoot,
        [int]$MaximumItems=8,
        [int]$MaximumCharacters=9000
    )
    if($MaximumItems -lt 1){$MaximumItems=1};if($MaximumItems -gt 20){$MaximumItems=20}
    if($MaximumCharacters -lt 500){$MaximumCharacters=500};if($MaximumCharacters -gt 20000){$MaximumCharacters=20000}
    if(-not(Test-Path -LiteralPath $KnowledgeRecordsRoot -PathType Container)){return ''}
    $learner=$null
    if(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){try{$learner=Get-StreetAdvisoryLearnerProfile}catch{$learner=$null}}
    if($null -eq $learner){throw 'Active learner identity is required before planning from accepted knowledge.'}
    if(-not(Get-Command Read-StreetKnowledgeCapsule -CommandType Function -ErrorAction SilentlyContinue)){throw 'Validated capsule reader is required before knowledge planning.'}
    $expectedScope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    $excluded=@{}
    $lifecyclePath=Join-Path (Split-Path -Parent $KnowledgeRecordsRoot) 'lifecycle-index.json'
    if(Test-Path -LiteralPath $lifecyclePath -PathType Leaf){
        if(-not(Get-Command Read-StreetKnowledgeLifecycleIndexFile -CommandType Function -ErrorAction SilentlyContinue)){throw 'Lifecycle validation is required before planning from accepted knowledge.'}
        $life=Read-StreetKnowledgeLifecycleIndexFile -Path $lifecyclePath -StateRoot (Get-StreetAdvisoryLearnerScopedStateRoot) -LearnerProfile $learner
        if(-not [bool]$life.Success){throw ('Cannot plan from an invalid lifecycle index: '+[string]$life.Error)}
        foreach($entry in @($life.Index.entries)){if([string]$entry.retrievalState -in @('RETIRED','SUPERSEDED')){$excluded[[string]$entry.capsuleId]=$true}}
    }
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($file in @(Get-ChildItem -LiteralPath $KnowledgeRecordsRoot -File -Filter '*.json' -ErrorAction SilentlyContinue)){
        try{
            $capsule=Read-StreetKnowledgeCapsule -Path $file.FullName
            if(([string]$capsule.status).Trim().ToLowerInvariant() -ne 'accepted' -or $excluded.ContainsKey([string]$capsule.capsuleId)){continue}
            if($null -ne $learner){if([string]$capsule.learnerId -ne [string]$learner.AgentId -or [string]$capsule.objectiveId -ne [string]$learner.ObjectiveId){continue}}
            if([string]$capsule.review.louisDecision -notin @('ACCEPT','ACCEPT_WITH_CAUTION') -or [string]$capsule.review.caineGate -eq 'FAIL'){continue}
            if($null -ne $capsule.PSObject.Properties['learnerScope'] -and -not[string]::IsNullOrWhiteSpace([string]$capsule.learnerScope) -and [string]$capsule.learnerScope -cne $expectedScope){continue}
            $rows.Add([pscustomobject]@{CreatedAt=[string]$capsule.createdAt;Question=[string]$capsule.core.question;Finding=[string]$capsule.core.finding;Uncertainty=[string]$capsule.core.uncertainty;NextAction=[string]$capsule.core.nextAction})
        }catch{continue}
    }
    if($rows.Count -lt 1){return ''}
    $selected=@($rows|Sort-Object CreatedAt -Descending|Select-Object -First $MaximumItems)
    $parts=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in $selected){
        $piece=('QUESTION: '+[string]$row.Question+"`r`n"+'ACCEPTED FINDING: '+[string]$row.Finding+"`r`n"+'UNCERTAINTY: '+[string]$row.Uncertainty+"`r`n"+'NEXT ACTION: '+[string]$row.NextAction).Trim()
        if(-not[string]::IsNullOrWhiteSpace($piece)){$parts.Add($piece)}
    }
    $text=($parts -join ("`r`n`r`n"))
    if($text.Length -gt $MaximumCharacters){$text=$text.Substring(0,$MaximumCharacters).Trim()+"`r`n[ACCEPTED KNOWLEDGE SUMMARY BOUNDED]"}
    return $text
}

function ConvertFrom-StreetCuriosityCandidateText {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    $clean=[regex]::Replace($Text,'(?is)<think>.*?</think>',' ').Trim()
    $clean=[regex]::Replace($clean,'(?im)^\s*(?:[-*]\s*)?(?:question|next question|research question)\s*:\s*','')
    $match=[regex]::Match($clean,'(?s)(?<q>[^\r\n]{8,600}\?)')
    if($match.Success){return ([regex]::Replace([string]$match.Groups['q'].Value.Trim(),'\s+',' '))}
    $first=@($clean -split '\r?\n'|ForEach-Object{([string]$_).Trim()}|Where-Object{$_}|Select-Object -First 1)
    if($first.Count -lt 1){return ''}
    $candidate=[regex]::Replace([string]$first[0],'\s+',' ')
    if(-not $candidate.EndsWith('?')){$candidate+='?'}
    return $candidate
}

function Get-StreetCuriosityNextResearchQuestion {
    param(
        [Parameter(Mandatory=$true)][string]$StreetAgentId,
        [Parameter(Mandatory=$true)][string]$KnowledgeRecordsRoot,
        [string[]]$RecentQuestions=@(),
        [string[]]$SourceLimitedQuestions=@(),
        [int]$TimeoutSeconds=0
    )
    try{
        if(-not(Get-Command Invoke-StreetAdvisoryAgentTurn -CommandType Function -ErrorAction SilentlyContinue)){return [pscustomobject]@{Success=$false;Question='';Reason='RoleRunner curiosity turn is unavailable.'}}
        $objective=Get-StreetResearchObjectivePack
        if($null -eq $objective){return [pscustomobject]@{Success=$false;Question='';Reason='Active objective pack is unavailable.'}}
        $areas=@(Get-StreetMissionTopicAreas)
        $areaText=if($areas.Count -gt 0){(@($areas|ForEach-Object{[string]$_.Name}) -join ', ')}else{'the configured mission'}
        $accepted=Get-StreetAcceptedKnowledgePlanningSummary -KnowledgeRecordsRoot $KnowledgeRecordsRoot -MaximumItems 8 -MaximumCharacters 9000
        $healthSummary=if(Get-Command Get-StreetKnowledgeHealthPlanningSummary -CommandType Function -ErrorAction SilentlyContinue){Get-StreetKnowledgeHealthPlanningSummary -KnowledgeRecordsRoot $KnowledgeRecordsRoot -MaximumTopics 10}else{''}
        if([string]::IsNullOrWhiteSpace($healthSummary)){$healthSummary='Knowledge-health map unavailable; use accepted knowledge and mission gaps normally.'}
        if([string]::IsNullOrWhiteSpace($accepted)){$accepted='No accepted knowledge capsules are available yet. Choose a useful foundational or measurement question inside the mission.'}
        $recentText=if(@($RecentQuestions).Count -gt 0){@($RecentQuestions|Select-Object -Last 12) -join "`r`n- "}else{'none'}
        $limitedText=if(@($SourceLimitedQuestions).Count -gt 0){@($SourceLimitedQuestions|Select-Object -Last 8) -join "`r`n- "}else{'none'}
        $prompt=@"
Propose ONE useful next research question for the Street Advisory learner.
MISSION BOUNDARY: $([string]$objective.MissionSummary)
APPROVED BROAD TOPIC AREAS: $areaText

Use ONLY the accepted knowledge summary below to decide what is missing, uncertain, contradictory, stale, or under-supported. Do not treat recent unreviewed learner reports as knowledge. Prefer a question that would materially improve a real decision. Be curious, but stay inside the mission and approved topic areas. Do not assume a causal claim is already true; ask whether/how evidence distinguishes possibilities instead. Avoid duplicates of recent questions and avoid source-limited questions.

RECENT QUESTIONS:
- $recentText

CURRENTLY SOURCE-LIMITED QUESTIONS:
- $limitedText

KNOWLEDGE HEALTH PRIORITIES (deterministic controller metadata):
$healthSummary

ACCEPTED KNOWLEDGE SUMMARY:
$accepted

Return ONE natural-language research question and nothing else. No JSON, no report, no explanation.
"@
        $turn=Invoke-StreetAdvisoryAgentTurn -AgentId $StreetAgentId -Prompt $prompt -TimeoutSeconds $TimeoutSeconds -SessionLabel 'curiosity-question-quick'
        if(-not [bool]$turn.Success){return [pscustomobject]@{Success=$false;Question='';Reason=('Curiosity model turn failed: '+[string]$turn.Parsed.Summary)}}
        $candidate=ConvertFrom-StreetCuriosityCandidateText -Text ([string]$turn.AssistantText)
        if([string]::IsNullOrWhiteSpace($candidate)){return [pscustomobject]@{Success=$false;Question='';Reason='Curiosity model returned no usable question.'}}
        if(-not(Test-StreetMissionResearchQuestion -Question $candidate)){return [pscustomobject]@{Success=$false;Question='';Reason='Curiosity question failed the mission boundary.'}}
        if(-not(Test-StreetResearchQuestionTopicArea -Question $candidate)){return [pscustomobject]@{Success=$false;Question='';Reason='Curiosity question did not map to an approved broad topic area.'}}
        if(Test-StreetResearchQuestionUnsupportedPremise -Question $candidate){return [pscustomobject]@{Success=$false;Question='';Reason='Curiosity question embedded an unsupported causal premise.'}}
        if(-not(Test-StreetResearchQuestionNovelty -Candidate $candidate -RecentQuestions (@($RecentQuestions)+@($SourceLimitedQuestions)))){return [pscustomobject]@{Success=$false;Question='';Reason='Curiosity question duplicated recent or source-limited work.'}}
        return [pscustomobject]@{Success=$true;Question=$candidate;Reason='Accepted mission-safe Street curiosity question.'}
    }catch{
        $controlAction='';if(Get-Command Get-StreetControlActionFromException -CommandType Function -ErrorAction SilentlyContinue){try{$controlAction=Get-StreetControlActionFromException -Exception $_.Exception}catch{}}
        if(-not[string]::IsNullOrWhiteSpace($controlAction)){throw}
        return [pscustomobject]@{Success=$false;Question='';Reason=('Curiosity planning failed safely: '+$_.Exception.Message)}
    }
}

function Get-StreetResearchQuestionTerms {
    param([AllowEmptyString()][string]$Question,$ObjectivePack=$null)
    if([string]::IsNullOrWhiteSpace($Question)){return @()}
    $stop=@{}
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    $stopWords=if($null -ne $objective){@($objective.AlignmentStopWords)}else{@('and','are','for','from','how','should','that','the','their','to','use','using','when','with')}
    foreach($word in @($stopWords)){$key=([string]$word).Trim().ToLowerInvariant();if(-not[string]::IsNullOrWhiteSpace($key)){$stop[$key]=1}}
    $terms=New-Object 'System.Collections.Generic.List[string]'
    $normalized=($Question.ToLowerInvariant() -replace '[-_/]',' ')
    foreach($m in [regex]::Matches($normalized,'[a-z][a-z0-9]{2,}')){
        $t=[string]$m.Value
        if($t.Length -gt 4 -and $t -match 's$' -and $t -notmatch '(?:ss|is|us)$'){$t=$t.Substring(0,$t.Length-1)}
        if(-not $stop.ContainsKey($t)){$terms.Add($t)}
    }
    return @($terms|Select-Object -Unique)
}



function Get-StreetResearchSemanticConcepts {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return @()}
    # Semantic routing vocabulary belongs to the active objective pack so replacing
    # the learner/topic does not require hard-coded controller changes. These rules
    # identify on-task language only; truth/evidence validation remains separate.
    $objective=Get-StreetResearchObjectivePack
    if($null -eq $objective -or $null -eq $objective.PSObject.Properties['SemanticAlignmentConcepts']){return @()}
    $found=@()
    foreach($rule in @($objective.SemanticAlignmentConcepts)){
        if($null -eq $rule){continue}
        $name=([string]$rule.Name).Trim();$pattern=[string]$rule.Pattern
        if([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($pattern)){continue}
        $rx=New-StreetAdvisoryBoundedObjectiveRegex -Pattern $pattern -Name ('semanticAlignmentConcepts.'+$name)
        if($rx.IsMatch([string]$Text)){$found+=$name}
    }
    return @($found|Select-Object -Unique)
}

function Test-StreetResearchSemanticAlignment {
    param([Parameter(Mandatory=$true)][string]$Question,[AllowEmptyString()][string]$Answer)
    if([string]::IsNullOrWhiteSpace($Answer)){return $false}
    $questionConcepts=@(Get-StreetResearchSemanticConcepts -Text $Question)
    $answerConcepts=@(Get-StreetResearchSemanticConcepts -Text $Answer)
    if($questionConcepts.Count -lt 1 -or $answerConcepts.Count -lt 1){return $false}
    $overlap=@($questionConcepts|Where-Object{$_ -in $answerConcepts}|Select-Object -Unique)
    # Rich questions often name several plausible investigative levers. Requiring
    # two semantic concepts keeps the answer on-task without forcing it to assert
    # every premise (for example scope/staffing causation) as established fact.
    $required=if($questionConcepts.Count -ge 4){2}else{1}
    return ($overlap.Count -ge $required)
}

function Test-StreetResearchAnswerAlignment {
    param(
        [Parameter(Mandatory=$true)][string]$Question,
        [AllowEmptyString()][string]$Answer
    )
    if([string]::IsNullOrWhiteSpace($Answer)){return $false}
    if(-not(Test-StreetMissionResearchQuestion -Question $Question)){return $false}
    $questionTerms=@(Get-StreetResearchQuestionTerms -Question $Question)
    if($questionTerms.Count -lt 1){return $false}
    $answerTerms=@(Get-StreetResearchQuestionTerms -Question $Answer)
    $overlapTerms=@($questionTerms|Where-Object{$_ -in $answerTerms}|Select-Object -Unique)
    $required=if($questionTerms.Count -ge 6){2}else{1}
    if($overlapTerms.Count -ge $required){return $true}
    return [bool](Test-StreetResearchSemanticAlignment -Question $Question -Answer $Answer)
}

function Test-StreetResearchQuestionNovelty {
    param(
        [Parameter(Mandatory=$true)][string]$Candidate,
        [string[]]$RecentQuestions=@()
    )
    $candidateNormalized=([regex]::Replace($Candidate.Trim().ToLowerInvariant(),'\s+',' '))
    $candidateTerms=@(Get-StreetResearchQuestionTerms -Question $Candidate)
    foreach($recent in @($RecentQuestions)){
        if([string]::IsNullOrWhiteSpace([string]$recent)){continue}
        $recentNormalized=([regex]::Replace(([string]$recent).Trim().ToLowerInvariant(),'\s+',' '))
        if($candidateNormalized -eq $recentNormalized){return $false}
        $recentTerms=@(Get-StreetResearchQuestionTerms -Question ([string]$recent))
        if($candidateTerms.Count -lt 3 -or $recentTerms.Count -lt 3){continue}
        $intersection=@($candidateTerms|Where-Object{$_ -in $recentTerms}).Count
        $denominator=[Math]::Min($candidateTerms.Count,$recentTerms.Count)
        if($denominator -gt 0 -and $intersection -ge 3 -and ([double]$intersection/[double]$denominator) -ge 0.82){return $false}
    }
    return $true
}

function Get-StreetDeterministicNextResearchQuestion {
    param(
        [Parameter(Mandatory=$true)][string]$CurrentQuestion,
        [string[]]$RecentQuestions=@(),
        [int]$Cursor=0
    )
    $objective=Get-StreetResearchObjectivePack
    $bank=@(Get-StreetMissionResearchQuestionBank -ObjectivePack $objective)
    if($bank.Count -lt 1){throw 'Street mission research-question bank is empty.'}
    if($Cursor -lt 0){$Cursor=0}
    $start=$Cursor % $bank.Count
    $comparison=@(New-StreetQuestionNoveltyReference -Questions (@($RecentQuestions)+@($CurrentQuestion)) -ObjectivePack $objective)
    for($offset=0;$offset -lt $bank.Count;$offset++){
        $index=($start+$offset)%$bank.Count
        $candidate=[string]$bank[$index]
        if(-not(Test-StreetMissionResearchQuestion -Question $candidate -ObjectivePack $objective)){continue}
        $signature=@(New-StreetQuestionNoveltyReference -Questions @($candidate) -ObjectivePack $objective)[0]
        if(-not(Test-StreetQuestionNoveltyReference -Candidate $signature -Reference $comparison)){continue}
        return [pscustomobject]@{Question=$candidate;SelectedIndex=$index;NextCursor=(($index+1)%$bank.Count);BankCount=$bank.Count}
    }
    # Recent history is deliberately bounded by the caller, but remain recoverable
    # if an imported state somehow contains every bank entry.
    for($offset=0;$offset -lt $bank.Count;$offset++){
        $index=($start+$offset)%$bank.Count
        $candidate=[string]$bank[$index]
        if(([regex]::Replace($candidate.Trim().ToLowerInvariant(),'\s+',' ')) -eq ([regex]::Replace($CurrentQuestion.Trim().ToLowerInvariant(),'\s+',' '))){continue}
        return [pscustomobject]@{Question=$candidate;SelectedIndex=$index;NextCursor=(($index+1)%$bank.Count);BankCount=$bank.Count}
    }
    throw 'Street mission research-question bank could not produce a different next question.'
}

function Add-StreetSearchPortfolioQuery {
    param(
        [Parameter(Mandatory=$true)]$List,
        [AllowEmptyString()][string]$Query
    )
    if([string]::IsNullOrWhiteSpace($Query)){return}
    $clean=[regex]::Replace($Query.Trim(),'\s+',' ')
    if($clean.Length -lt 8 -or $clean.Length -gt 220){return}
    foreach($existing in $List){if(([string]$existing).Equals($clean,[System.StringComparison]::OrdinalIgnoreCase)){return}}
    $List.Add($clean)
}

function Get-StreetQuestionDerivedSearchQuery {
    param([Parameter(Mandatory=$true)][string]$Question)
    $terms=@(Get-StreetResearchQuestionTerms -Question $Question)
    $use=New-Object 'System.Collections.Generic.List[string]'
    foreach($term in $terms){
        $t=([string]$term).Trim()
        if([string]::IsNullOrWhiteSpace($t) -or $t -in @('should','could','would','using','improve','evaluate','identify','distinguish','investigate','what','which','whether','why','often','set','examine','separately','law','firm','firms','for','pricing','around','remain','visible','reviewable','assumption','assumptions','during','assess','assessing','review','reviewing','control','ownership','make','making','better')){continue}
        # Search engines performed poorly when 11 conversational/process terms
        # drowned out the actual law-firm economics topic. Preserve the topic,
        # not a word-for-word paraphrase of the controller's long question.
        if(-not $use.Contains($t)){$use.Add($t)}
        if($use.Count -ge 7){break}
    }
    $objective=Get-StreetResearchObjectivePack
    $prefix=if($Question -match '(?i)\blaw\s+firms?\b'){'law firm'}elseif($null -ne $objective){[string]$objective.DefaultSearchAnchor}else{''}
    $queryTerms=@($use|ForEach-Object{[string]$_})
    $query=([regex]::Replace(($prefix+' '+($queryTerms-join ' ')).Trim(),'\s+',' '))
    if($query.Length -gt 200){$query=$query.Substring(0,200).Trim()}
    return $query
}

function Get-StreetQuestionSourceClassSearchQuery {
    param(
        [Parameter(Mandatory=$true)][string]$Question,
        [Parameter(Mandatory=$true)][string]$Suffix
    )
    $base=Get-StreetQuestionDerivedSearchQuery -Question $Question
    $suffixClean=[regex]::Replace(([string]$Suffix).Trim(),'\s+',' ')
    if([string]::IsNullOrWhiteSpace($base) -or [string]::IsNullOrWhiteSpace($suffixClean)){return ''}
    $maxBase=[Math]::Max(24,220-$suffixClean.Length-1)
    if($base.Length -gt $maxBase){
        $base=$base.Substring(0,$maxBase).Trim()
        $lastSpace=$base.LastIndexOf(' ')
        if($lastSpace -ge 24){$base=$base.Substring(0,$lastSpace).Trim()}
    }
    return ([regex]::Replace(($base+' '+$suffixClean).Trim(),'\s+',' '))
}

function Get-StreetWebSearchPortfolio {
    param([Parameter(Mandatory=$true)][string]$Question,[AllowEmptyString()][string]$CustomQuery='')
    $objective=Get-StreetResearchObjectivePack
    if($null -eq $objective){throw 'Active objective pack is unavailable; research search rules cannot be selected safely.'}
    $primary=New-Object 'System.Collections.Generic.List[string]'
    $secondary=New-Object 'System.Collections.Generic.List[string]'
    $final=New-Object 'System.Collections.Generic.List[string]'
    $matched=New-Object 'System.Collections.Generic.List[object]'
    $questionTerms=@(Get-StreetResearchQuestionTerms -Question $Question -ObjectivePack $objective)
    $ordinal=0
    foreach($rule in @($objective.SearchRules)){
        $rx=New-StreetAdvisoryBoundedObjectiveRegex -Pattern ([string]$rule.TriggerRegex) -Name 'searchRules.triggerRegex'
        if($rx.IsMatch($Question)){
            $anchorTerms=@(Get-StreetResearchQuestionTerms -Question ([string]$rule.Anchor) -ObjectivePack $objective)
            $score=@($anchorTerms|Where-Object{$_ -in $questionTerms}).Count
            $matched.Add([pscustomobject]@{Rule=$rule;Score=$score;Ordinal=$ordinal})
        }
        $ordinal++
    }
    $ranked=@($matched|Sort-Object @{Expression={-[int]$_.Score}},Ordinal)
    $topicAnchor=[string]$objective.DefaultSearchAnchor
    if($ranked.Count -gt 0){$topicAnchor=[string]$ranked[0].Rule.Anchor}
    foreach($item in $ranked){
        foreach($query in @($item.Rule.Primary)){Add-StreetSearchPortfolioQuery -List $primary -Query ([string]$query)}
        foreach($query in @($item.Rule.Secondary)){Add-StreetSearchPortfolioQuery -List $secondary -Query ([string]$query)}
    }
    $questionDerived=Get-StreetQuestionDerivedSearchQuery -Question $Question
    Add-StreetSearchPortfolioQuery -List $final -Query $questionDerived
    if(-not[string]::IsNullOrWhiteSpace($CustomQuery) -and
       -not([regex]::Replace($CustomQuery.Trim().ToLowerInvariant(),'\s+',' ') -eq [regex]::Replace($Question.Trim().ToLowerInvariant(),'\s+',' '))){
        Add-StreetSearchPortfolioQuery -List $final -Query $CustomQuery
    }
    foreach($query in $primary){
        if($final.Count -ge 3){break}
        Add-StreetSearchPortfolioQuery -List $final -Query $query
    }
    # When permanent URL-once retirement has saturated common evergreen results,
    # generic rescue queries tend to rediscover the same blocked URLs. Keep source-
    # class rescue tied to THIS question before falling back to broader secondary
    # terminology. Evidence breadth and retirement rules remain unchanged.
    foreach($suffix in @($objective.SourceClassSuffixes)){
        Add-StreetSearchPortfolioQuery -List $final -Query (Get-StreetQuestionSourceClassSearchQuery -Question $Question -Suffix ([string]$suffix))
    }
    foreach($query in @($secondary|Select-Object -First 2)){Add-StreetSearchPortfolioQuery -List $final -Query $query}
    foreach($query in $primary){Add-StreetSearchPortfolioQuery -List $final -Query $query}
    foreach($query in $secondary){Add-StreetSearchPortfolioQuery -List $final -Query $query}
    return @($final|Select-Object -First 6)
}

function Get-StreetFreshDiscoveryHostCount {
    param([object[]]$Sources=@())
    $hosts=@{}
    foreach($source in $Sources){
        if($null -eq $source){continue}
        $name=([string]$source.Host).Trim().ToLowerInvariant()
        if(-not[string]::IsNullOrWhiteSpace($name)){$hosts[$name]=$true}
    }
    return [int]$hosts.Count
}

function Test-StreetWebSearchRescueNeeded {
    param([int]$CompletedQueries,[int]$DistinctHostCount,[ValidateRange(2,20)][int]$MinimumSources=3)
    # At most six queries, two existing providers each. Never use URL count as breadth.
    return ($CompletedQueries -ge 3 -and $CompletedQueries -lt 6 -and $DistinctHostCount -lt $MinimumSources)
}

function Get-StreetWebSearchRescueQueryBudget {
    param([int]$DistinctHostCount,[ValidateRange(2,20)][int]$MinimumSources=3)
    if($DistinctHostCount -ge $MinimumSources){return 0}
    # A completely empty initial discovery is usually an infrastructure/provider
    # problem, not a signal to fan out through every query shape. Give that case one
    # bounded rescue query. Partial discovery gets up to three diversified rescues.
    if($DistinctHostCount -le 0){return 1}
    if($DistinctHostCount -lt $MinimumSources){return 3}
    return 0
}

function Test-StreetWebSearchInfrastructureImpaired {
    param([int]$HealthyResponses,[int]$InfrastructureFailures)
    if($InfrastructureFailures -le 0){return $false}
    if($HealthyResponses -le 0){return $true}
    # A single provider blip among many healthy responses is evidence of degraded
    # diversity, not a global search outage. Treat infrastructure as impaired only
    # when failed attempts are at least as numerous as healthy normalized responses.
    return ($InfrastructureFailures -ge $HealthyResponses)
}

function Get-StreetSearchRelevanceTerms {
    param([AllowEmptyString()][string]$Text)
    # Search-candidate normalization only, not answer validation or accepted evidence.
    $normalized=([string]$Text).ToLowerInvariant() -replace '[-_/]',' '
    $normalized=$normalized -replace '\bwrite\s+downs?\b','writedown' -replace '\bwrite\s+offs?\b','writeoff'
    $normalized=$normalized -replace '\bbudget(?:s|ing)?\s+(?:versus|vs|to)\s+actual(?:s)?\b','budget variance actual'
    $aliases=@{
        budgets='budget';budgeting='budget';budgeted='budget';rates='rate';fees='fee';priced='price';pricing='price'
        collections='collection';collecting='collection';collected='collection';receivables='receivable'
        discounts='discount';discounted='discount';discounting='discount';margins='margin';profits='profit'
        writeoffs='writeoff';writedowns='writedown';proposals='proposal';costs='cost';phases='phase'
        forecasts='forecast';forecasting='forecast';estimates='estimate';estimating='estimate';estimated='estimate'
        variances='variance';segments='segment';segmentation='segment';payments='payment';invoices='invoice'
        billing='bill';billed='bill';invoicing='invoice';realized='realization';realised='realization';realisation='realization'
        attorneys='attorney';lawyers='lawyer';firms='firm';matters='matter';clients='client';hours='hour'
        collars='collar';collaring='collar';savings='saving';sharing='share';shares='share';overruns='overrun'
        disclosures='disclose';disclosure='disclose';disclosing='disclose';litigations='litigation';fixed='fixed'
    }
    $stop=@('about','after','against','because','before','being','between','could','from','have','into','law','legal',
        'firm','matter','client','more','should','their','these','those','through','using','what','when','where','which',
        'while','with','without','would','whether','how','why','for','and','the','that','this','are','can')
    $seen=@{}
    foreach($match in [regex]::Matches($normalized,'[a-z][a-z0-9]{2,}')){
        $term=[string]$match.Value
        if($aliases.ContainsKey($term)){$term=[string]$aliases[$term]}
        if($term -notin $stop -and -not $seen.ContainsKey($term)){$seen[$term]=$true;Write-Output $term}
    }
}

function Test-StreetSearchCandidateRelevance {
    param([Parameter(Mandatory=$true)]$Source,[Parameter(Mandatory=$true)][string]$Question,$ObjectivePack=$null)
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetResearchObjectivePack}
    if($null -eq $objective){return $false}
    $hay=([string]$Source.Url)+' '+([string]$Source.Host)+' '+([string]$Source.Evidence)
    $domain=New-StreetAdvisoryBoundedObjectiveRegex -Pattern ([string]$objective.DomainRegex) -Name 'domainRegex'
    if(-not $domain.IsMatch($hay)){return $false}
    $questionTerms=@(Get-StreetSearchRelevanceTerms -Text $Question)
    $sourceTerms=@(Get-StreetSearchRelevanceTerms -Text $hay)
    $shared=@($questionTerms|Where-Object{$_ -in $sourceTerms})
    if($shared.Count -lt 2){return $false}
    if([string]$objective.ObjectiveId -ne 'law-firm-pricing-profitability'){
        # Custom learner missions keep their own economic/mission boundary.
        return (Test-StreetDirectPricingEconomicsText -Text $hay -ObjectivePack $objective)
    }
    $economic=@('price','bill','rate','realization','discount','profit','profitability','margin','contribution','fee',
        'budget','scope','staffing','leverage','timekeeper','wip','receivable','collection','cash','writeoff','writedown',
        'rfp','proposal','cost','forecast','estimate','invoice','payment')
    if(@($shared|Where-Object{$_ -in $economic}).Count -lt 1){return $false}
    # Generic pricing/profitability overlap is insufficient for a specific
    # question such as litigation forecasts, fee collars or document expiry.
    # Require specific topical overlap before a source can enter the evidence
    # packet. This prevents high-ranked but off-question .gov/.edu hits from
    # displacing useful lower-ranked articles.
    $specific=@($questionTerms|Where-Object{$_ -notin $economic -and $_ -notin @('business','service','services','model','strategy','decision','approach','practice','financial')})
    if($specific.Count -gt 0){
        $sharedSpecific=@($shared|Where-Object{$_ -in $specific}).Count
        $minimumSpecific=if($specific.Count -ge 4){2}else{1}
        if($sharedSpecific -lt $minimumSpecific){return $false}
    }
    return $true
}

function Read-StreetWebResultPointer {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$ExpectedWebRoot,
        [switch]$RequireSuccess
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Web child result pointer was not created: '+$Path)}
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'WEB_RESULT_POINTER_BOUNDED_READER_UNAVAILABLE: AtomicFiles.ps1 must be loaded before web child results are trusted.'}
    try{$value=Read-StreetJsonBounded -Path $Path -MaximumBytes 1048576 -Description 'web child result pointer'}
    catch{throw ('Web child result pointer is unreadable or oversized: '+$Path+' | '+$_.Exception.Message)}
    if($null -eq $value.PSObject.Properties['schemaVersion'] -or [int]$value.schemaVersion -ne 1){throw ('Unsupported web child result-pointer schema: '+[string]$value.schemaVersion)}
    $overall=[string]$value.overall
    if($RequireSuccess -and $overall -notmatch '^PASS(?: WITH WARNINGS)?$'){throw ('Street web child did not report success. overall='+$overall+'; stopReason='+[string]$value.stopReason)}
    $runRoot=[string]$value.runRoot
    if([string]::IsNullOrWhiteSpace($runRoot)){throw 'Web child result pointer omitted runRoot.'}
    $expectedRoot=[System.IO.Path]::GetFullPath($ExpectedWebRoot).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $expected=$expectedRoot+[System.IO.Path]::DirectorySeparatorChar
    $candidateRoot=[System.IO.Path]::GetFullPath($runRoot).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $candidate=$candidateRoot+[System.IO.Path]::DirectorySeparatorChar
    if(-not $candidate.StartsWith($expected,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Web child artifact path escaped expected root: '+$runRoot)}
    if(-not(Test-Path -LiteralPath $runRoot -PathType Container)){throw ('Web child artifact folder is missing: '+$runRoot)}
    if(Get-Command Assert-StreetNoReparsePointPath -ErrorAction SilentlyContinue){
        [void](Assert-StreetNoReparsePointPath -Root $expectedRoot -Path $candidateRoot -Description 'web child artifact folder')
    }else{
        $rootItem=Get-Item -LiteralPath $runRoot -Force -ErrorAction Stop
        if(($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Web child artifact folder is a reparse point: '+$runRoot)}
    }
    $report=[string]$value.finalReportPath
    $evidence=[string]$value.evidencePath
    $sourceManifest=[string]$value.sourceManifestPath
    $sourceUrls=[string]$value.sourceUrlsPath
    if($RequireSuccess){
        foreach($pair in @(@('final report',$report),@('review evidence',$evidence),@('source manifest',$sourceManifest),@('source URL list',$sourceUrls))){
            if([string]::IsNullOrWhiteSpace([string]$pair[1]) -or -not(Test-Path -LiteralPath ([string]$pair[1]) -PathType Leaf)){throw ('Web child '+[string]$pair[0]+' is missing: '+[string]$pair[1])}
            $item=Get-Item -LiteralPath ([string]$pair[1]) -Force -ErrorAction Stop
            $itemFull=[System.IO.Path]::GetFullPath($item.FullName)
            if(-not(($itemFull+[System.IO.Path]::DirectorySeparatorChar).StartsWith($candidate,[System.StringComparison]::OrdinalIgnoreCase)) -and -not $itemFull.Equals($candidateRoot,[System.StringComparison]::OrdinalIgnoreCase)){
                throw ('Web child '+[string]$pair[0]+' escaped its run folder: '+$itemFull)
            }
            if(Get-Command Assert-StreetNoReparsePointPath -ErrorAction SilentlyContinue){
                [void](Assert-StreetNoReparsePointPath -Root $candidateRoot -Path $itemFull -Description ('web child '+[string]$pair[0]))
            }elseif(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){
                throw ('Web child '+[string]$pair[0]+' is a reparse point: '+[string]$pair[1])
            }
        }
    }
    return $value
}
