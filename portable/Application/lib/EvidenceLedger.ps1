function Limit-StreetEvidenceText {
    param([AllowEmptyString()][string]$Text,[int]$MaximumCharacters=4000)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    if($MaximumCharacters -lt 200){$MaximumCharacters=200}
    $clean=([string]$Text).Trim()
    if($clean.Length -le $MaximumCharacters){return $clean}
    $marker=[Environment]::NewLine+'[controller excerpt bounded]'
    $take=[Math]::Max(1,$MaximumCharacters-$marker.Length)
    return ($clean.Substring(0,$take).TrimEnd()+$marker)
}

function Get-StreetEvidenceGuardProfile {
    param([AllowEmptyString()][string]$EvidenceText)
    $text=[string]$EvidenceText
    if([string]::IsNullOrWhiteSpace($text)){
        return [pscustomobject]@{CashCollectionExplicitlyAbsent=$false;CashCollectionEvidencePresent=$false;OverheadExplicitlyUnknown=$false;OverheadEvidencePresent=$false;BenchmarkExplicitlyNegated=$false;SyntheticOrIllustrative=$false;ExcerptOnly=$false;ScopeEvidencePresent=$false;StaffingEvidencePresent=$false}
    }
    return [pscustomobject]@{
        CashCollectionExplicitlyAbsent=($text -match '(?is)\b(?:no|without)\b[^.\r\n]{0,45}\bcash[ -]?(?:collection|collected)\b|\bcash[ -]?(?:collection|collected)\b[^.\r\n]{0,60}\b(?:not provided|not available|unknown|absent|unavailable|not established)\b|\bdoes not (?:provide|report|establish|show)\b[^.\r\n]{0,45}\bcash[ -]?(?:collection|collected)\b')
        CashCollectionEvidencePresent=($text -match '(?i)\bcash[ -]?(?:collection|collected)\b|\bcollection rate\b|\bcash received\b')
        OverheadExplicitlyUnknown=($text -match '(?is)\b(?:no|without)\b[^.\r\n]{0,40}\boverhead\b|\boverhead(?: amount| cost)?\b[^.\r\n]{0,55}\b(?:not provided|not stated|not quantified|unknown|unavailable|absent)\b|\b(?:not provided|not stated|not quantified|unknown|unavailable|absent)\b[^.\r\n]{0,45}\boverhead\b')
        OverheadEvidencePresent=($text -match '(?i)\boverhead(?:[ \t]+(?:amount|cost))?\b[^.\r\n]{0,35}?(?:is|was|=|:|of)[ \t]*\$?[ \t]*\d' -or $text -match '(?i)\boverhead[ \t]+(?:amount|cost)[^.\r\n]{0,25}\$?[ \t]*\d')
        BenchmarkExplicitlyNegated=($text -match '(?is)\bnot\b[^.\r\n]{0,25}\b(?:industry )?benchmark\b|\bdoes not (?:constitute|represent|establish|provide)\b[^.\r\n]{0,35}\b(?:industry )?benchmark\b')
        SyntheticOrIllustrative=($text -match '(?i)\bsynthetic\b|\btoy (?:example|case|packet)\b|\billustrative (?:example|case)\b|\btraining example\b')
        ExcerptOnly=($text -match '(?i)web_search_excerpt|excerpt[- ]only|search excerpt')
        # URLs/source labels are not evidence that a substantive staffing/scope fact exists.
        ScopeEvidencePresent=(($text -replace '(?im)^\s*(?:URL|Source|Type)\s*:.*$','') -match '(?i)\bscope\b[^.\r\n]{0,55}\b(?:change|changed|drift|expanded|reduced|increase|decrease|adjust|variance|mismatch)\b|\b(?:change|changed|drift|expanded|reduced|adjusted)\b[^.\r\n]{0,40}\bscope\b')
        StaffingEvidencePresent=(($text -replace '(?im)^\s*(?:URL|Source|Type)\s*:.*$','') -match '(?i)\b(?:staffing|staffed|headcount|leverage|associate[- /]partner mix|partner[- /]associate mix)\b[^.\r\n]{0,65}\b(?:change|changed|increase|decrease|mismatch|level|mix|hours|allocation|utilization|variance|overstaff|understaff)\b|\b(?:change|changed|increase|decrease|mismatch)\b[^.\r\n]{0,40}\bstaffing\b')
    }
}

function Get-StreetEvidenceNumericValuesNearTerm {
    param([AllowEmptyString()][string]$Text,[Parameter(Mandatory=$true)][string]$TermPattern)
    $values=@()
    if([string]::IsNullOrWhiteSpace($Text)){return @()}
    # Keep dynamically concatenated regexes in separate scalar assignments. Windows
    # PowerShell 5.1 can mis-bind unparenthesized concatenation expressions when
    # they are placed directly beside commas inside @(...), silently defeating
    # this evidence extractor on the native runtime.
    $firstPattern=('(?i)\b(?<n>\d+(?:\.\d+)?)\s*(?:units?[ \t]+of[ \t]+)?(?:'+$TermPattern+')\b')
    $secondPattern=('(?i)\b(?:'+$TermPattern+')\b[^.\r\n]{0,45}?\$?(?<n>\d+(?:\.\d+)?)\b')
    foreach($m in [regex]::Matches($Text,$firstPattern)){
        $values+=([string]$m.Groups['n'].Value)
    }
    foreach($m in [regex]::Matches($Text,$secondPattern)){
        $values+=([string]$m.Groups['n'].Value)
    }
    return @($values|Where-Object{$_}|Select-Object -Unique)
}

function Test-StreetEvidenceContradictions {
    param([AllowEmptyString()][string]$Report,[AllowEmptyString()][string]$EvidenceText)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if([string]::IsNullOrWhiteSpace($Report)){return [pscustomobject]@{Success=$true;Errors=@();Profile=(Get-StreetEvidenceGuardProfile -EvidenceText $EvidenceText)}}
    $guardProfile=Get-StreetEvidenceGuardProfile -EvidenceText $EvidenceText
    $fragments=@([regex]::Split([string]$Report,'(?:\r?\n|(?<=[.!?;])\s+)')|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    $directLaborValues=@(Get-StreetEvidenceNumericValuesNearTerm -Text $EvidenceText -TermPattern 'direct[ \t]+labor(?:[ \t]+cost)?')
    $writeDownValues=@(Get-StreetEvidenceNumericValuesNearTerm -Text $EvidenceText -TermPattern 'write[- \t]?down')
    foreach($directValue in $directLaborValues){
        if($writeDownValues -contains [string]$directValue){continue}
        $numberPattern=[regex]::Escape([string]$directValue)
        foreach($fragment in $fragments){
            if($fragment -notmatch '(?i)\bwrite[- ]?down\b'){continue}
            if($fragment -match '(?i)\b(?:not|isn''t|is not|wasn''t|was not|incorrect|wrong)\b[^.!?\r\n]{0,35}\b'+$numberPattern+'\b'){continue}
            if($fragment -match ('(?i)\bwrite[- ]?down(?:[ \t]+(?:amount|value))?[ \t]*(?:of|=|:)[ \t]*\$?[ \t]*'+$numberPattern+'\b|\b\$?[ \t]*'+$numberPattern+'(?:[- \t]+(?:unit|dollar)s?)?[ \t]+write[- ]?down\b')){
                $errors.Add('Report miscasts a source direct-labor amount as a write-down amount.')
                break
            }
        }
        if($errors -contains 'Report miscasts a source direct-labor amount as a write-down amount.'){break}
    }
    if([bool]$guardProfile.CashCollectionExplicitlyAbsent -or -not [bool]$guardProfile.CashCollectionEvidencePresent){
        foreach($fragment in $fragments){
            # Billed value, realization, and contribution are not cash collection.
            # Reject semantic equivalence even when the sentence does not repeat a
            # numeric amount immediately beside the words "cash collected".
            if($fragment -match '(?i)\bbilled[ -]+value\b[^.!?\r\n]{0,55}\b(?:is|was|equals?|represents?|became|becomes)\b[^.!?\r\n]{0,35}\b(?:cash collected|collected cash|collections?)\b|\b(?:cash collected|collected cash|collections?)\b[^.!?\r\n]{0,55}\b(?:is|was|equals?|represents?)\b[^.!?\r\n]{0,35}\bbilled[ -]+value\b'){
                $errors.Add('Report equates billed value with cash collection without supporting evidence.')
                break
            }
            if($fragment -notmatch '(?i)\b(?:cash collected|collected cash|collections?|collection rate|cash conversion)\b'){continue}
            if($fragment -match '(?i)\b(?:unknown|not provided|not available|no evidence|cannot conclude|does not establish|without evidence|unavailable)\b'){continue}
            if($fragment -match '(?i)\b(?:should|could|may|might|monitor|track|measure|investigate|collect data|compare)\b' -and $fragment -notmatch '(?i)\b(?:was|were|is|are|equals|=|amounted to|totaled)\b'){continue}
            if($fragment -match '(?i)(?:\$?\d[\d,]*(?:\.\d+)?\s*(?:(?:was|were)\s*)?(?:cash\s+)?collected|\$?\d[\d,]*(?:\.\d+)?\s+cash\s+(?:was|were)\s+collected|(?:cash collected|collected cash|collections?)\s*(?:was|were|is|are|=|of|totaled|amounted to)\s*\$?\d|(?:collection rate|cash conversion)\s*(?:was|were|is|are|=|:|of)?\s*\d+(?:\.\d+)?\s*%|\d+(?:\.\d+)?\s*%\s*(?:collection rate|cash conversion))'){
                $errors.Add('Report states a positive cash-collection amount/rate even though the supplied evidence does not establish cash collection.')
                break
            }
        }
    }
    if([bool]$guardProfile.OverheadExplicitlyUnknown -or -not [bool]$guardProfile.OverheadEvidencePresent){
        foreach($fragment in $fragments){
            $beforeOverheadLabel=($fragment -match '(?i)\b(?:contribution|profit|result|amount)[ \t]+before(?:[ \t]+considering)?[ \t]+overhead\b')
            if(-not $beforeOverheadLabel -and $fragment -match '(?i)\boverhead(?: amount| cost)?\b\s*(?:is|was|=|:|of)?\s*\$?\d' -and $fragment -notmatch '(?i)\bunknown|not provided|not stated|not quantified\b'){
                $errors.Add('Report invents a numeric overhead amount that the supplied evidence does not establish.')
                break
            }
            $residualOverheadForward=($fragment -match '(?i)\boverhead\b[^.!?\r\n]{0,45}\b(?:accounts?[ \t]+for|represents?|equals?|is|was)\b[^.!?\r\n]{0,24}\b(?:the[ \t]+)?(?:remaining|remainder|residual)\b[^.!?\r\n]{0,12}\$?[ \t]*\d')
            $residualOverheadReverse=($fragment -match '(?i)\b(?:remaining|remainder|residual)\b[^.!?\r\n]{0,12}\$?[ \t]*\d[^.!?\r\n]{0,30}\b(?:is|was|represents?|equals?|becomes?)\b[^.!?\r\n]{0,20}\boverhead\b')
            if(($residualOverheadForward -or $residualOverheadReverse) -and $fragment -notmatch '(?i)\bunknown|not provided|not stated|not quantified|cannot (?:determine|quantify)|does not establish\b'){
                $errors.Add('Report invents a residual overhead amount that the supplied evidence does not establish.')
                break
            }
            if($fragment -match '(?i)\b(?:net profit|profit after overhead)\b\s*(?:is|was|=|:|of)?\s*\$?\d'){
                $errors.Add('Report states numeric net profit/profit after overhead even though the supplied evidence does not establish an overhead amount.')
                break
            }
        }
    }
    if([bool]$guardProfile.BenchmarkExplicitlyNegated -or [bool]$guardProfile.SyntheticOrIllustrative){
        foreach($fragment in $fragments){
            if($fragment -notmatch '(?i)\bindustry benchmark\b'){continue}
            if($fragment -match '(?i)\bnot\b.{0,25}\bindustry benchmark\b|\bnot an? industry benchmark\b|\bdoes not (?:constitute|represent|establish|provide)\b.{0,25}\b(?:industry )?benchmark\b'){continue}
            if($fragment -match '(?i)\bcompare (?:with|against|to) industry benchmarks\b|\bseek|find|use external|verify against\b.{0,25}\bindustry benchmarks?\b'){continue}
            if($fragment -match '(?i)\b(?:is|was|represents?|constitutes?|serves as|provides?|establish(?:es|ed)?|proves?|defines?|sets?)\b.{0,25}\b(?:an?\s+)?industry benchmark\b|\bindustry benchmark\b.{0,25}\b(?:shows?|indicates?|demonstrates?|is|was)\b'){
                $errors.Add('Report promotes synthetic/explicitly non-benchmark evidence into an industry benchmark.')
                break
            }
        }
    }
    # Cross-attribution guards: the same number can mean different things. A
    # correct subtraction does not authorize relabeling billed value as cash,
    # overhead, a write-down, or another revenue concept.
    $preOverheadValues=@()
    foreach($m in [regex]::Matches([string]$EvidenceText,'(?i)\b(?<n>\d+(?:\.\d+)?)\s*(?:units?)?\s+before\s+overhead\b')){$preOverheadValues+=[string]$m.Groups['n'].Value}
    foreach($m in [regex]::Matches([string]$EvidenceText,'(?i)\bbefore\s+overhead\b[^.\r\n]{0,35}?\b(?<n>\d+(?:\.\d+)?)\b')){$preOverheadValues+=[string]$m.Groups['n'].Value}
    $preOverheadValues=@($preOverheadValues|Select-Object -Unique)
    foreach($value in $preOverheadValues){
        $n=[regex]::Escape([string]$value)
        foreach($fragment in $fragments){
            $mislabelsBilled=($fragment -match ('(?i)\b(?:post[ -]?write[ -]?down[ -]+)?billed[ -]+value\b\s*(?:is|was|=|:|of)\s*\$?\s*'+$n+'\b|\b\$?\s*'+$n+'\b[^.!?\r\n]{0,28}\b(?:is|was|represents?|equals?)\b[^.!?\r\n]{0,20}\bbilled[ -]+value\b'))
            if($mislabelsBilled){$errors.Add('Report relabels a source before-overhead contribution/result as billed value.');break}
            $mislabelsLoss=($fragment -match ('(?i)\b(?:loss|lost)\b[^.!?\r\n]{0,24}\b'+$n+'\b|\b'+$n+'\b[^.!?\r\n]{0,24}\b(?:was|were)?\s*lost\b'))
            if($mislabelsLoss){$errors.Add('Report relabels a source before-overhead contribution/result as an amount lost.');break}
        }
    }
    foreach($fragment in $fragments){
        if($fragment -match '(?i)\bdirect[ -]+labor(?:[ -]+cost)?\b[^.!?\r\n]{0,60}\b(?:reduces?|reduced|lowers?|lowered|cuts?|cut)\b[^.!?\r\n]{0,45}\bbilled[ -]+value\b|\bbilled[ -]+value\b[^.!?\r\n]{0,55}\b(?:reduces?|reduced|lowered|cut)\b[^.!?\r\n]{0,35}\b(?:by|from)\b[^.!?\r\n]{0,35}\bdirect[ -]+labor\b'){
            $errors.Add('Report treats direct-labor subtraction as another reduction in billed value rather than a contribution calculation.');break
        }
    }
    if([bool]$guardProfile.OverheadExplicitlyUnknown -or -not [bool]$guardProfile.OverheadEvidencePresent){
        foreach($fragment in $fragments){
            if($fragment -match '(?i)\b(?:direct[ -]+labor[^.!?\r\n]{0,35}\boverhead|overhead[^.!?\r\n]{0,35}\bdirect[ -]+labor)\b[^.!?\r\n]{0,60}\b(?:reduce|reduced|subtract|subtracted|leave|left)\b'){
                $errors.Add('Report attributes a numeric reduction/result to overhead even though the supplied evidence does not quantify overhead.');break
            }
        }
    }
    $evidenceHasRealizedRevenue=([string]$EvidenceText -match '(?i)\brealized[ -]+revenue\b')
    if(-not $evidenceHasRealizedRevenue){
        foreach($fragment in $fragments){
            if($fragment -match '(?i)\bbilled[ -]+value\b[^.!?\r\n]{0,35}\b(?:is|was|equals?|represents?)\b[^.!?\r\n]{0,25}\brealized[ -]+revenue\b|\brealized[ -]+revenue\b[^.!?\r\n]{0,35}\b(?:is|was|equals?|represents?)\b[^.!?\r\n]{0,25}\bbilled[ -]+value\b'){
                $errors.Add('Report equates billed value with realized revenue without supporting evidence.');break
            }
        }
    }
    if($writeDownValues.Count -gt 0){
        foreach($fragment in $fragments){
            $m=[regex]::Match($fragment,'(?i)\b(?<n>\d+(?:\.\d+)?)\s*[- ]*unit\s+reduction\s+in\s+billed[ -]+value\b')
            if(-not $m.Success){continue}
            $n=[string]$m.Groups['n'].Value
            if($writeDownValues -notcontains $n -and $fragment -match '(?i)\b(?:write[ -]?down|direct[ -]+labor)\b'){$errors.Add('Report invents a billed-value reduction amount by combining unlike economic concepts.');break}
        }
    }
    # Evidence-absence causal guard. The learner may identify scope/staffing as
    # hypotheses to investigate, but cannot convert a factor named in the question
    # into an established cause when the supplied evidence never establishes it.
    $hedgePattern='(?i)\b(?:may|might|could|possible|possibly|potential|hypothesi[sz]|investigat(?:e|es|ed|ing|ion|ions)|examine|assess|determine whether|uncertain|unknown|not established|does not establish|no evidence|cannot (?:determine|conclude|confirm|attribute)|requires? further|need(?:s)? further)\b'
    if(-not [bool]$guardProfile.ScopeEvidencePresent){
        foreach($fragment in $fragments){
            if($fragment -notmatch '(?i)\bscope\b'){continue}
            $causal=($fragment -match '(?i)\bscope\b[^.!?\r\n]{0,80}\b(?:caus|contribut|driv|led to|result(?:ed|s)? in|responsib|impact|affect|erod)|\b(?:margin erosion|erosion|profitability|margin|billed value)\b[^.!?\r\n]{0,80}\b(?:because of|due to|from|caused by|attribut(?:ed|able) to)\b[^.!?\r\n]{0,45}\bscope\b')
            if($causal -and $fragment -notmatch $hedgePattern){$errors.Add('UNSUPPORTED_SCOPE_CAUSALITY: Report states or implies scope as an established cause even though the supplied evidence does not establish scope change/drift.');break}
        }
    }
    if(-not [bool]$guardProfile.StaffingEvidencePresent){
        foreach($fragment in $fragments){
            if($fragment -notmatch '(?i)\b(?:staffing|staffed|headcount|leverage|associate[- /]partner mix|partner[- /]associate mix)\b'){continue}
            $causal=($fragment -match '(?i)\b(?:staffing|staffed|headcount|leverage|associate[- /]partner mix|partner[- /]associate mix)\b[^.!?\r\n]{0,80}\b(?:caus|contribut|driv|led to|result(?:ed|s)? in|responsib|impact|affect|erod|inefficien|overstaff|understaff)|\b(?:margin erosion|erosion|profitability|margin|billed value)\b[^.!?\r\n]{0,80}\b(?:because of|due to|from|caused by|attribut(?:ed|able) to)\b[^.!?\r\n]{0,60}\b(?:staffing|staffed|headcount|leverage)\b')
            if($causal -and $fragment -notmatch $hedgePattern){$errors.Add('UNSUPPORTED_STAFFING_CAUSALITY: Report states or implies staffing as an established cause even though the supplied evidence does not establish a staffing change/mismatch.');break}
        }
    }

    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_});Profile=$guardProfile}
}

function New-StreetEvidenceCapsule {
    param([AllowEmptyString()][string]$Evidence,[AllowEmptyString()][string]$Report='', [int]$MaximumCharacters=8000)
    if([string]::IsNullOrWhiteSpace($Evidence)){return ''}
    if($MaximumCharacters -lt 400){$MaximumCharacters=400}
    $reportPages=@()
    foreach($pageMatch in [regex]::Matches([string]$Report,'(?i)(?:PDF\s+)?page\s+(?<page>\d+)')){$reportPages+=[int]$pageMatch.Groups['page'].Value}
    $reportPages=@($reportPages|Select-Object -Unique)
    $lines=@([regex]::Split([string]$Evidence,'\r?\n'))
    $scored=New-Object 'System.Collections.Generic.List[object]'
    for($i=0;$i -lt $lines.Count;$i++){
        $line=([string]$lines[$i]).TrimEnd()
        if([string]::IsNullOrWhiteSpace($line)){continue}
        $score=0
        if($line -match '^(?:#{1,6}\s+|SOURCE ID:|URL:|HOST:|ACQUISITION:|OPENCLAW PROVIDER:)'){$score+=12}
        if($line -match '(?i)\b(?:pricing|rate|fee|realization|write[ -]?down|write[ -]?off|billed value|contribution|margin|budget|scope|staffing|leverage|direct labor|cost to serve|collection|cash|WIP|accounts receivable|overhead|benchmark)\b'){$score+=7}
        if($line -match '\d'){$score+=5}
        if($line -match '(?i)\b(?:unknown|not provided|not stated|not a benchmark|synthetic|illustrative|excerpt|limitation|cannot conclude|does not establish|caution)\b'){$score+=7}
        foreach($page in $reportPages){if($line -match ('(?i)page\s+'+[regex]::Escape([string]$page)+'\b')){$score+=10;break}}
        if($score -gt 0){$scored.Add([pscustomobject]@{Index=$i;Score=$score;Line=$line})}
    }
    if($scored.Count -eq 0){return (Limit-StreetEvidenceText -Text $Evidence -MaximumCharacters $MaximumCharacters)}
    $selected=New-Object 'System.Collections.Generic.List[object]'
    $used=0
    foreach($row in @($scored|Sort-Object @{Expression='Score';Descending=$true},@{Expression='Index';Descending=$false})){
        $cost=([string]$row.Line).Length+2
        if($used+$cost -gt $MaximumCharacters){continue}
        $selected.Add($row);$used+=$cost
    }
    if($selected.Count -eq 0){return (Limit-StreetEvidenceText -Text $Evidence -MaximumCharacters $MaximumCharacters)}
    $ordered=@($selected|Sort-Object Index|ForEach-Object{[string]$_.Line})
    return (($ordered -join [Environment]::NewLine).Trim())
}

function New-StreetWebEvidenceLedger {
    param([Parameter(Mandatory=$true)][object[]]$Sources,[int]$MaximumCharacters=7000)
    if($MaximumCharacters -lt 1500){$MaximumCharacters=1500}
    $parts=New-Object 'System.Collections.Generic.List[string]'
    $sourceRows=@($Sources)
    $sourceCount=[Math]::Max(1,$sourceRows.Count)
    $perSource=[Math]::Max(650,[int][Math]::Floor($MaximumCharacters/$sourceCount))
    $index=0
    foreach($source in $sourceRows){
        $index++
        $evidence=[string]$source.Evidence
        $guardProfile=Get-StreetEvidenceGuardProfile -EvidenceText $evidence
        $constraints=New-Object 'System.Collections.Generic.List[string]'
        if($guardProfile.CashCollectionExplicitlyAbsent){$constraints.Add('cash collection explicitly unavailable/unknown')}elseif(-not [bool]$guardProfile.CashCollectionEvidencePresent){$constraints.Add('no explicit cash-collection evidence detected by controller')}
        if($guardProfile.OverheadExplicitlyUnknown){$constraints.Add('overhead explicitly unquantified')}elseif(-not [bool]$guardProfile.OverheadEvidencePresent){$constraints.Add('no explicit overhead amount/evidence detected by controller')}
        if($guardProfile.BenchmarkExplicitlyNegated){$constraints.Add('explicitly not an industry benchmark')}
        if($guardProfile.SyntheticOrIllustrative){$constraints.Add('synthetic/illustrative evidence')}
        if($guardProfile.ExcerptOnly -or [string]$source.Acquisition -match '(?i)excerpt'){$constraints.Add('excerpt-only evidence')}
        $constraintText=if($constraints.Count -gt 0){@($constraints|ForEach-Object{$_}) -join '; '}else{'none detected deterministically'}
        $capsuleMax=[Math]::Max(400,$perSource-320)
        $capsule=New-StreetEvidenceCapsule -Evidence $evidence -MaximumCharacters $capsuleMax
        $sourceBlock="S$index | host=$([string]$source.Host) | acquisition=$([string]$source.Acquisition) | url=$([string]$source.Url)`r`nExplicit controller constraints: $constraintText`r`nHigh-signal excerpt:`r`n$capsule"
        $parts.Add((Limit-StreetEvidenceText -Text $sourceBlock -MaximumCharacters $perSource))
    }
    return (Limit-StreetEvidenceText -Text ($parts -join "`r`n`r`n") -MaximumCharacters $MaximumCharacters)
}

function New-StreetPdfEvidenceLedger {
    param([AllowEmptyString()][string]$Source,[int]$StartPage=0,[int]$EndPage=0,[int]$MaximumCharacters=7000)
    if([string]::IsNullOrWhiteSpace($Source)){return ''}
    $guardProfile=Get-StreetEvidenceGuardProfile -EvidenceText $Source
    $constraints=New-Object 'System.Collections.Generic.List[string]'
    if($guardProfile.CashCollectionExplicitlyAbsent){$constraints.Add('cash collection explicitly unavailable/unknown')}elseif(-not [bool]$guardProfile.CashCollectionEvidencePresent){$constraints.Add('no explicit cash-collection evidence detected by controller')}
    if($guardProfile.OverheadExplicitlyUnknown){$constraints.Add('overhead explicitly unquantified')}elseif(-not [bool]$guardProfile.OverheadEvidencePresent){$constraints.Add('no explicit overhead amount/evidence detected by controller')}
    if($guardProfile.BenchmarkExplicitlyNegated){$constraints.Add('explicitly not an industry benchmark')}
    if($guardProfile.SyntheticOrIllustrative){$constraints.Add('synthetic/illustrative evidence')}
    $range=if($StartPage -gt 0 -and $EndPage -ge $StartPage){[string]$StartPage+'-'+[string]$EndPage}else{'unspecified'}
    $constraintText=if($constraints.Count -gt 0){@($constraints|ForEach-Object{$_}) -join '; '}else{'none detected deterministically'}
    $capsule=New-StreetEvidenceCapsule -Evidence $Source -MaximumCharacters ([Math]::Max(1000,$MaximumCharacters-300))
    return ("PDF assigned pages: $range`r`nExplicit controller constraints: $constraintText`r`nHigh-signal source lines:`r`n$capsule")
}

function Test-StreetValidationErrorsAdditiveOnly {
    param([string[]]$Errors,[ValidateSet('web')][string]$Mode='web')
    # v16.4: no formatting-only model repair is allowed. Missing printed source IDs,
    # URLs, headings, or provenance labels are controller/reviewer concerns, not a
    # reason to spend another Street inference. Return false for backward-compatible
    # callers; substantive validation errors still use the ordinary bounded repair.
    return $false
}
