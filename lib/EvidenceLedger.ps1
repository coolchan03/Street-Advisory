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
        return [pscustomobject]@{CashCollectionExplicitlyAbsent=$false;CashCollectionEvidencePresent=$false;OverheadExplicitlyUnknown=$false;OverheadEvidencePresent=$false;BenchmarkExplicitlyNegated=$false;SyntheticOrIllustrative=$false;ExcerptOnly=$false}
    }
    return [pscustomobject]@{
        CashCollectionExplicitlyAbsent=($text -match '(?is)\b(?:no|without)\b[^.\r\n]{0,45}\bcash[ -]?(?:collection|collected)\b|\bcash[ -]?(?:collection|collected)\b[^.\r\n]{0,60}\b(?:not provided|not available|unknown|absent|unavailable|not established)\b|\bdoes not (?:provide|report|establish|show)\b[^.\r\n]{0,45}\bcash[ -]?(?:collection|collected)\b')
        CashCollectionEvidencePresent=($text -match '(?i)\bcash[ -]?(?:collection|collected)\b|\bcollection rate\b|\bcash received\b')
        OverheadExplicitlyUnknown=($text -match '(?is)\b(?:no|without)\b[^.\r\n]{0,40}\boverhead\b|\boverhead(?: amount| cost)?\b[^.\r\n]{0,55}\b(?:not provided|not stated|not quantified|unknown|unavailable|absent)\b|\b(?:not provided|not stated|not quantified|unknown|unavailable|absent)\b[^.\r\n]{0,45}\boverhead\b')
        OverheadEvidencePresent=($text -match '(?i)\boverhead\b')
        BenchmarkExplicitlyNegated=($text -match '(?is)\bnot\b[^.\r\n]{0,25}\b(?:industry )?benchmark\b|\bdoes not (?:constitute|represent|establish)\b[^.\r\n]{0,35}\bbenchmark\b')
        SyntheticOrIllustrative=($text -match '(?i)\bsynthetic\b|\btoy (?:example|case|packet)\b|\billustrative (?:example|case)\b|\btraining example\b')
        ExcerptOnly=($text -match '(?i)web_search_excerpt|excerpt[- ]only|search excerpt')
    }
}

function Test-StreetEvidenceContradictions {
    param([AllowEmptyString()][string]$Report,[AllowEmptyString()][string]$EvidenceText)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if([string]::IsNullOrWhiteSpace($Report)){return [pscustomobject]@{Success=$true;Errors=@();Profile=(Get-StreetEvidenceGuardProfile -EvidenceText $EvidenceText)}}
    $guardProfile=Get-StreetEvidenceGuardProfile -EvidenceText $EvidenceText
    $fragments=@([regex]::Split([string]$Report,'(?:\r?\n|(?<=[.!?;])\s+)')|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    if([bool]$guardProfile.CashCollectionExplicitlyAbsent -or -not [bool]$guardProfile.CashCollectionEvidencePresent){
        foreach($fragment in $fragments){
            if($fragment -notmatch '(?i)\b(?:cash collected|collected cash|collections?|collection rate|cash conversion)\b'){continue}
            if($fragment -match '(?i)\b(?:unknown|not provided|not available|no evidence|cannot conclude|does not establish|without evidence|unavailable)\b'){continue}
            if($fragment -match '(?i)\b(?:should|could|may|might|monitor|track|measure|investigate|collect data|compare)\b' -and $fragment -notmatch '(?i)\b(?:was|were|is|are|equals|=|amounted to|totaled)\b'){continue}
            if($fragment -match '(?i)(?:\$?\d[\d,]*(?:\.\d+)?\s*(?:was|were)?\s*(?:cash )?collected|(?:cash collected|collected cash|collections?)\s*(?:was|were|is|are|=|of|totaled|amounted to)\s*\$?\d|(?:collection rate|cash conversion)\s*(?:was|were|is|are|=|:|of)?\s*\d+(?:\.\d+)?\s*%|\d+(?:\.\d+)?\s*%\s*(?:collection rate|cash conversion))'){
                $errors.Add('Report states a positive cash-collection amount/rate even though the supplied evidence does not establish cash collection.')
                break
            }
        }
    }
    if([bool]$guardProfile.OverheadExplicitlyUnknown -or -not [bool]$guardProfile.OverheadEvidencePresent){
        foreach($fragment in $fragments){
            if($fragment -match '(?i)\boverhead(?: amount| cost)?\b\s*(?:is|was|=|:|of)?\s*\$?\d' -and $fragment -notmatch '(?i)\bunknown|not provided|not stated|not quantified\b'){
                $errors.Add('Report invents a numeric overhead amount that the supplied evidence does not establish.')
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
            if($fragment -match '(?i)\bnot\b.{0,25}\bindustry benchmark\b|\bnot an? industry benchmark\b|\bdoes not (?:constitute|represent|establish)\b.{0,25}\bbenchmark\b'){continue}
            if($fragment -match '(?i)\bcompare (?:with|against|to) industry benchmarks\b|\bseek|find|use external|verify against\b.{0,25}\bindustry benchmarks?\b'){continue}
            if($fragment -match '(?i)\b(?:is|was|represents?|constitutes?|serves as|provides?)\b.{0,25}\bindustry benchmark\b|\bindustry benchmark\b.{0,25}\b(?:shows?|indicates?|demonstrates?|is|was)\b'){
                $errors.Add('Report promotes synthetic/explicitly non-benchmark evidence into an industry benchmark.')
                break
            }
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
