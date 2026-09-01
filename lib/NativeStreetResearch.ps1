function Get-StreetResearchObjectivePack {
    if(Get-Command Get-StreetAdvisoryObjectivePack -CommandType Function -ErrorAction SilentlyContinue){return (Get-StreetAdvisoryObjectivePack)}
    return $null
}

function Test-StreetDirectPricingEconomicsText {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    # A vague claim that something helps "profitability" or "matter economics" is
    # not enough. Street Advisory research should name at least one concrete pricing
    # or financial lever that a law firm can actually analyze or act on.
    $objective=Get-StreetResearchObjectivePack
    $pattern=if($null -ne $objective){[string]$objective.LeverRegex}else{'(?i)\b(?:pricing|priced|billing[ -]rate|rate[ -](?:strategy|setting|economics|increase|discount)|fee[ -](?:strategy|arrangement|model|structure)|alternative[ -]fee|realization|write[ -]?down|write[ -]?off|billed[ -]value|contribution|margin(?:[ -](?:erosion|management|improvement))?|matter[ -](?:budget|budgeting|scope|scoping|staffing)|staffing[ -]leverage|leverage[ -](?:economics|model)|direct[ -]labor[ -]cost|cost[ -]to[ -]serve|WIP|accounts?[ -]receivable|A/R|collections?|cash[ -]conversion|working[ -]capital|revenue[ -]realization)\b'}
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

function Test-NativeStreetResearchOutput {
    param([AllowEmptyString()][string]$Text,[AllowEmptyString()][string]$EvidenceText='', [int]$ControllerEvidenceSourceCount=0,[AllowEmptyString()][string]$ResearchQuestion='')
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $warnings=New-Object 'System.Collections.Generic.List[string]'
    $mathAudit=$null
    if([string]::IsNullOrWhiteSpace($Text)){$errors.Add('Report is empty.')}
    elseif($Text.Length -lt 220){$errors.Add('Report is too short to contain a reviewable multi-source analysis (minimum 220 characters).')}
    elseif($Text.Length -lt 650){$warnings.Add('Report is unusually concise; this is allowed if the evidence/source, finding, uncertainty, and mission-relevant reasoning are still reviewable.')}

    $wordCount=@([regex]::Matches([string]$Text,'\b[\p{L}\p{N}][\p{L}\p{N}\-''/]*\b')).Count
    if(-not [string]::IsNullOrWhiteSpace($Text)){
        if($Text -match '(?im)^\s*(LLM request failed|LLM request timed out|Provider request failed)'){$errors.Add('Report contains a model/provider failure payload.')}
        $objective=Get-StreetResearchObjectivePack
        $domainPattern=if($null -ne $objective){[string]$objective.DomainRegex}else{'(?i)law[- ]firm|law\s+practice|legal\s+services|legal\s+practice|legal\s+matter|lawyer|attorney'}
        $domainRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern $domainPattern -Name 'domainRegex'}else{New-Object System.Text.RegularExpressions.Regex($domainPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
        $hasDomain=$domainRegex.IsMatch($Text)
        $hasEconomics=Test-StreetDirectPricingEconomicsText -Text $Text
        if(-not($hasDomain -and $hasEconomics)){$objectiveName=if($null -ne $objective){[string]$objective.DisplayName}else{'the active learning objective'};$errors.Add('Report is not directly useful to '+$objectiveName+' through the objective pack''s required concrete mission signals; generic adjacent-topic language is insufficient.')}
        if(-not[string]::IsNullOrWhiteSpace($ResearchQuestion) -and -not(Test-StreetResearchAnswerAlignment -Question $ResearchQuestion -Answer $Text)){$errors.Add('Report drifted from the controller-assigned research question even though it remained inside the broader active objective.')}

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

        if($Text -notmatch '(?i)limit|uncertain|caution|cannot conclude|does not establish|not a benchmark|source quality|context|histor'){$warnings.Add('Report does not explicitly discuss uncertainty/source limits; Louis should verify this before promotion.')}
        if($Text -notmatch '(?i)evidence|source|S[1-9]|according to|reported|found'){$warnings.Add('Report does not explicitly distinguish evidence from inference; Louis should check source fidelity.')}
        if($Text -notmatch '(?i)recommend|should|can|could|use|track|measure|monitor|compare|investigat|decid|action|implication|apply|protect|reduce|increase|adjust|set|budget|scope|staff'){$warnings.Add('Practical usefulness to the active objective is not obvious from the prose; Louis should verify that the finding can inform a real objective-relevant decision or action.')}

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
    param([AllowEmptyString()][string]$Question)
    if([string]::IsNullOrWhiteSpace($Question)){return $false}
    $candidate=$Question.Trim()
    if($candidate.Length -lt 12 -or $candidate.Length -gt 600){return $false}
    if($candidate -match '[\x00-\x08\x0B\x0C\x0E-\x1F]'){return $false}
    $objective=Get-StreetResearchObjectivePack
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

    return [bool](Test-StreetDirectPricingEconomicsText -Text $candidate)
}

function Get-StreetMissionResearchQuestionBank {
    $objective=Get-StreetResearchObjectivePack
    if($null -ne $objective){return @($objective.ResearchQuestionBank)}
    throw 'Active objective pack is unavailable; the controller cannot safely choose a research curriculum.'
}

function Get-StreetResearchQuestionTerms {
    param([AllowEmptyString()][string]$Question)
    if([string]::IsNullOrWhiteSpace($Question)){return @()}
    $stop=@{}
    $objective=Get-StreetResearchObjectivePack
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
    return ($overlapTerms.Count -ge $required)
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
    $bank=@(Get-StreetMissionResearchQuestionBank)
    if($bank.Count -lt 1){throw 'Street mission research-question bank is empty.'}
    if($Cursor -lt 0){$Cursor=0}
    $start=$Cursor % $bank.Count
    $comparison=@($RecentQuestions)+@($CurrentQuestion)
    for($offset=0;$offset -lt $bank.Count;$offset++){
        $index=($start+$offset)%$bank.Count
        $candidate=[string]$bank[$index]
        if(-not(Test-StreetMissionResearchQuestion -Question $candidate)){continue}
        if(-not(Test-StreetResearchQuestionNovelty -Candidate $candidate -RecentQuestions $comparison)){continue}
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

function Get-StreetWebSearchPortfolio {
    param(
        [Parameter(Mandatory=$true)][string]$Question,
        [AllowEmptyString()][string]$CustomQuery=''
    )
    $primary=New-Object 'System.Collections.Generic.List[string]'
    $secondary=New-Object 'System.Collections.Generic.List[string]'
    $sourceClass=New-Object 'System.Collections.Generic.List[string]'
    $final=New-Object 'System.Collections.Generic.List[string]'
    $q=$Question.ToLowerInvariant()

    # A genuinely custom concise query may lead. Automated cycles pass the full
    # research question here, so the long duplicate is intentionally omitted.
    if(-not[string]::IsNullOrWhiteSpace($CustomQuery) -and
       -not([regex]::Replace($CustomQuery.Trim().ToLowerInvariant(),'\s+',' ') -eq [regex]::Replace($Question.Trim().ToLowerInvariant(),'\s+',' '))){
        Add-StreetSearchPortfolioQuery -List $final -Query $CustomQuery
    }

    # Objective-pack search rules keep topic discovery modular while the controller
    # still owns query count, URL rotation, evidence validation, and source quality.
    $objective=Get-StreetResearchObjectivePack
    if($null -eq $objective){throw 'Active objective pack is unavailable; research search rules cannot be selected safely.'}
    $topicAnchor=[string]$objective.DefaultSearchAnchor
    foreach($rule in @($objective.SearchRules)){
        $triggerRegex=if(Get-Command New-StreetAdvisoryBoundedObjectiveRegex -CommandType Function -ErrorAction SilentlyContinue){New-StreetAdvisoryBoundedObjectiveRegex -Pattern ([string]$rule.TriggerRegex) -Name 'searchRules.triggerRegex'}else{New-Object System.Text.RegularExpressions.Regex(([string]$rule.TriggerRegex),[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1))}
        if($triggerRegex.IsMatch($q)){
            foreach($query in @($rule.Primary)){Add-StreetSearchPortfolioQuery -List $primary -Query ([string]$query)}
            foreach($query in @($rule.Secondary)){Add-StreetSearchPortfolioQuery -List $secondary -Query ([string]$query)}
            if(-not [string]::IsNullOrWhiteSpace([string]$rule.Anchor)){$topicAnchor=[string]$rule.Anchor}
        }
    }

    # Different source classes break ranking loops and improve Louis's odds of
    # seeing evidence that is stronger than generic vendor/blog commentary. Keep
    # them topic-scoped so a mature URL ledger does not rediscover the same generic
    # pricing pages on every curriculum question.
    foreach($suffix in @($objective.SourceClassSuffixes)){Add-StreetSearchPortfolioQuery -List $sourceClass -Query ($topicAnchor+' '+[string]$suffix)}

    # Interleave topic and source-class discovery. Six passes is a hard controller
    # cap; if that cannot yield two fresh hosts, rotate to another mission topic.
    foreach($query in @($primary|Select-Object -First 3)){Add-StreetSearchPortfolioQuery -List $final -Query ([string]$query)}
    foreach($query in $sourceClass){Add-StreetSearchPortfolioQuery -List $final -Query ([string]$query)}
    foreach($query in @($primary|Select-Object -Skip 3)){Add-StreetSearchPortfolioQuery -List $final -Query ([string]$query)}
    foreach($query in $secondary){Add-StreetSearchPortfolioQuery -List $final -Query ([string]$query)}

    return @($final|Select-Object -First 6)
}

function Read-StreetWebResultPointer {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$ExpectedWebRoot,
        [switch]$RequireSuccess
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Web child result pointer was not created: '+$Path)}
    try{$value=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}
    catch{throw ('Web child result pointer is unreadable: '+$Path+' | '+$_.Exception.Message)}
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
