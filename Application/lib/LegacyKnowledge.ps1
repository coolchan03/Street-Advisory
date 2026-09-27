function New-StreetLegacyKnowledgeUnavailableStatus {
    param([Parameter(Mandatory=$true)][string]$ManifestPath,[Parameter(Mandatory=$true)][string]$Detail,[int]$RecordCount=0)
    return [pscustomobject]@{Available=$false;RecordCount=[int]$RecordCount;SearchableCount=0;QuarantinedCount=0;RetiredCount=0;FinalizedCount=0;ManifestPath=$ManifestPath;Detail=$Detail}
}

function Get-StreetLegacyKnowledgeStatus {
    param([Parameter(Mandatory=$true)][string]$StreetWorkspace)
    $archiveRoot=Join-Path $StreetWorkspace 'knowledge-archive'
    $manifestPath=Join-Path $archiveRoot 'manifest.json'
    if(Test-Path -LiteralPath $archiveRoot -PathType Container){
        try{
            if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $archiveRoot -Path $manifestPath -AllowMissingLeaf -Description 'legacy knowledge manifest')}
            elseif(((Get-Item -LiteralPath $archiveRoot -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail 'knowledge archive root is a reparse point')}
        }catch{return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail $_.Exception.Message)}
    }
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail 'knowledge archive manifest not found')}
    try{$manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop}
    catch{return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail $_.Exception.Message)}
    if($null -eq $manifest.PSObject.Properties['entries']){return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail 'knowledge archive manifest has no entries collection')}
    $entries=@($manifest.entries)
    if(-not(Get-Command Get-StreetLegacyReviewDecisionMap -CommandType Function -ErrorAction SilentlyContinue)){
        return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail 'legacy review decision gate is unavailable; retrieval fails closed' -RecordCount $entries.Count)
    }
    try{$decisionMap=Get-StreetLegacyReviewDecisionMap -StreetWorkspace $StreetWorkspace}
    catch{return (New-StreetLegacyKnowledgeUnavailableStatus -ManifestPath $manifestPath -Detail ('legacy review decisions are unreadable; retrieval fails closed: '+$_.Exception.Message) -RecordCount $entries.Count)}

    $searchableCount=0;$quarantinedCount=0;$retiredCount=0;$finalizedCount=0
    foreach($entry in $entries){
        $active=(($null -eq $entry.PSObject.Properties['searchable'] -or [bool]$entry.searchable) -and ($null -eq $entry.PSObject.Properties['superseded'] -or -not [bool]$entry.superseded))
        if(-not $active){continue}
        $hash=([string]$entry.contentHash).Trim().ToLowerInvariant()
        if($hash -notmatch '^[0-9a-f]{64}$'){continue}
        if(-not $decisionMap.ContainsKey($hash)){$quarantinedCount++;continue}
        $action=([string]$decisionMap[$hash]).Trim().ToUpperInvariant();$finalizedCount++
        if($action -eq 'RETIRE'){$retiredCount++;continue}
        if($action -in @('KEEP','CAUTION')){$searchableCount++;continue}
        # Decision-map construction is already fail-closed, but retain a final guard.
        $quarantinedCount++
    }
    return [pscustomobject]@{Available=$true;RecordCount=$entries.Count;SearchableCount=$searchableCount;QuarantinedCount=$quarantinedCount;RetiredCount=$retiredCount;FinalizedCount=$finalizedCount;ManifestPath=$manifestPath;Detail='ready; only final Caine KEEP/CAUTION records are retrievable'}
}

function Get-StreetLegacyQueryTerms {
    param([Parameter(Mandatory=$true)][string]$Query)
    $stop=@{}
    foreach($word in @('about','after','again','against','also','and','are','because','been','being','between','both','can','could','does','each','for','from','have','how','into','its','law','firm','lawfirm','more','most','not','only','other','our','should','that','the','their','them','then','there','these','they','this','through','use','using','what','when','where','which','while','with','would')){$stop[$word]=$true}
    $terms=@()
    foreach($m in [regex]::Matches($Query.ToLowerInvariant(),'[a-z0-9][a-z0-9\-]{2,}')){
        $term=[string]$m.Value
        if($stop.ContainsKey($term)){continue}
        if($terms -notcontains $term){$terms += $term}
    }
    return $terms
}

function Get-StreetLegacyKnowledgeContext {
    param(
        [Parameter(Mandatory=$true)][string]$StreetWorkspace,
        [Parameter(Mandatory=$true)][string]$Query,
        [int]$MaximumRecords=3,
        [int]$MaximumCharacters=5000
    )
    if($MaximumRecords -lt 1 -or $MaximumCharacters -lt 500){return ''}
    $archiveRoot=Join-Path $StreetWorkspace 'knowledge-archive'
    $manifestPath=Join-Path $archiveRoot 'manifest.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return ''}
    try{
        if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $archiveRoot -Path $manifestPath -Description 'legacy knowledge manifest')}
        elseif(((Get-Item -LiteralPath $archiveRoot -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){return ''}
        $archiveFull=[System.IO.Path]::GetFullPath($archiveRoot).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
        $manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
        if($null -eq $manifest.PSObject.Properties['entries']){return ''}
    }catch{return ''}
    $terms=@(Get-StreetLegacyQueryTerms -Query $Query)
    if($terms.Count -eq 0){return ''}

    if(-not(Get-Command Get-StreetLegacyReviewDecisionMap -CommandType Function -ErrorAction SilentlyContinue)){Write-Warning 'Legacy knowledge retrieval is quarantined because the Caine decision gate is unavailable.';return ''}
    try{$decisionMap=Get-StreetLegacyReviewDecisionMap -StreetWorkspace $StreetWorkspace}
    catch{Write-Warning ('Legacy knowledge retrieval is disabled until its review state is repaired: '+$_.Exception.Message);return ''}

    $candidateMatches=@()
    foreach($entry in @($manifest.entries)){
        if($null -ne $entry.PSObject.Properties['searchable'] -and -not [bool]$entry.searchable){continue}
        if($null -ne $entry.PSObject.Properties['superseded'] -and [bool]$entry.superseded){continue}
        $entryHash=([string]$entry.contentHash).Trim().ToLowerInvariant()
        if($entryHash -notmatch '^[0-9a-f]{64}$'){continue}
        # Fail closed: pending/unreviewed records remain preserved but quarantined from Street.
        if(-not $decisionMap.ContainsKey($entryHash)){continue}
        $reviewAction=([string]$decisionMap[$entryHash]).ToUpperInvariant()
        if($reviewAction -notin @('KEEP','CAUTION')){continue}
        $path=[string]$entry.archivePath
        if([string]::IsNullOrWhiteSpace($path)){continue}
        if(-not [System.IO.Path]::IsPathRooted($path)){$path=Join-Path $archiveRoot $path}
        try{$full=[System.IO.Path]::GetFullPath($path)}catch{continue}
        try{
            if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){$full=Assert-StreetNoReparsePointPath -Root $archiveRoot -Path $full -Description 'legacy knowledge record'}
            else{
                if(-not($full+'').StartsWith($archiveFull,[System.StringComparison]::OrdinalIgnoreCase)){continue}
                $item=Get-Item -LiteralPath $full -Force -ErrorAction Stop
                if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            }
            if(-not(Test-Path -LiteralPath $full -PathType Leaf)){continue}
            $text=[System.IO.File]::ReadAllText($full,[System.Text.Encoding]::UTF8)
        }catch{continue}
        if([string]::IsNullOrWhiteSpace($text)){continue}
        $lower=$text.ToLowerInvariant();$score=0;$firstIndex=-1
        foreach($term in $terms){
            $idx=$lower.IndexOf($term,[System.StringComparison]::Ordinal)
            if($idx -ge 0){$score+=2;if($firstIndex -lt 0 -or $idx -lt $firstIndex){$firstIndex=$idx};$next=$lower.IndexOf($term,$idx+$term.Length,[System.StringComparison]::Ordinal);if($next -ge 0){$score+=1}}
        }
        if($score -lt 2 -or $firstIndex -lt 0){continue}
        try{$actual=((Get-FileHash -LiteralPath $full -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()}catch{continue}
        if($actual -ne $entryHash){continue}
        if($reviewAction -eq 'CAUTION'){$score=[Math]::Max(1,$score-1)}
        $start=[Math]::Max(0,$firstIndex-300);$length=[Math]::Min(1600,$text.Length-$start)
        $snippet=($text.Substring($start,$length)-replace '\s+',' ').Trim()
        $candidateMatches+=@([pscustomobject]@{Score=$score;Hash=[string]$entry.contentHash;Class=[string]$entry.knowledgeClass;Path=$full;Snippet=$snippet;ReviewAction=$reviewAction})
    }
    $selected=@($candidateMatches|Sort-Object Score -Descending|Select-Object -First $MaximumRecords)
    if($selected.Count -eq 0){return ''}
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('LEGACY STREET KNOWLEDGE RETRIEVAL - PRIOR CONTEXT ONLY; NOT FRESH WEB EVIDENCE')
    $n=0
    foreach($match in $selected){
        $n++;$lines.Add('');$lines.Add('Legacy record '+[string]$n+' | class='+[string]$match.Class+' | hash='+[string]$match.Hash+' | archiveReview='+[string]$match.ReviewAction)
        if([string]$match.ReviewAction -eq 'CAUTION'){$lines.Add('CAUTION: Caine retained this only as caveated prior context; verify dated/weak/narrow claims before relying on them.')}
        $lines.Add([string]$match.Snippet)
    }
    $textOut=$lines -join [Environment]::NewLine
    if($textOut.Length -gt $MaximumCharacters){$textOut=$textOut.Substring(0,$MaximumCharacters)+[Environment]::NewLine+'[LEGACY CONTEXT TRUNCATED]'}
    return $textOut
}
