# Street Advisory post-fetch evidence rescue.
# Only verified evidence counts toward stopping. A search-result URL or snippet
# is not itself a successful fetched-page validation.
function Invoke-StreetVerifiedEvidenceRescue {
    [CmdletBinding()]
    param(
        [object[]]$ExistingSources=@(),
        [object[]]$PreviouslyTriedCandidates=@(),
        [string[]]$Queries=@(),
        [object[]]$Providers=@(),
        [ValidateRange(2,7)][int]$MinimumSources=2,
        [ValidateRange(2,7)][int]$MaximumSources=3,
        [ValidateRange(1,12)][int]$MaximumSearchCalls=6,
        [ValidateRange(1,16)][int]$MaximumReadCalls=8,
        [Parameter(Mandatory=$true)][scriptblock]$Search,
        [Parameter(Mandatory=$true)][scriptblock]$Read
    )
    $accepted=New-Object 'System.Collections.Generic.List[object]'
    $acceptedHosts=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $triedUrls=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach($source in @($ExistingSources)){
        if($null -eq $source){continue}
        $evidenceHost=[string]$source.Host
        if([string]::IsNullOrWhiteSpace($evidenceHost)){continue}
        if($acceptedHosts.Add($evidenceHost)){[void]$accepted.Add($source)}
        if(-not[string]::IsNullOrWhiteSpace([string]$source.Url)){[void]$triedUrls.Add([string]$source.Url)}
    }
    foreach($source in @($PreviouslyTriedCandidates)){
        if($null -eq $source){continue}
        $url=[string]$source.Url
        if(-not[string]::IsNullOrWhiteSpace($url)){[void]$triedUrls.Add($url)}
    }
    $searchCalls=0
    $readCalls=0
    $searchFailures=0
    $readFailures=0
    $queriesUsed=0
    $newlyAccepted=0
    foreach($query in @($Queries)){
        if($acceptedHosts.Count -ge $MinimumSources -or $searchCalls -ge $MaximumSearchCalls -or $readCalls -ge $MaximumReadCalls){break}
        if([string]::IsNullOrWhiteSpace($query)){continue}
        $queriesUsed++
        foreach($provider in @($Providers)){
            if($acceptedHosts.Count -ge $MinimumSources -or $searchCalls -ge $MaximumSearchCalls -or $readCalls -ge $MaximumReadCalls){break}
            if($null -eq $provider){continue}
            $searchCalls++
            $candidates=@()
            try{$candidates=@(& $Search $provider $query)}catch{$searchFailures++;continue}
            foreach($candidate in $candidates){
                if($acceptedHosts.Count -ge $MinimumSources -or $readCalls -ge $MaximumReadCalls){break}
                if($null -eq $candidate){continue}
                $url=[string]$candidate.Url
                $evidenceHost=[string]$candidate.Host
                if([string]::IsNullOrWhiteSpace($url) -or [string]::IsNullOrWhiteSpace($evidenceHost)){continue}
                if($acceptedHosts.Contains($evidenceHost)){continue}
                # The same URL cannot be fetched repeatedly when a search backend
                # returns duplicates or an already rejected page.
                if(-not $triedUrls.Add($url)){continue}
                $readCalls++
                $verified=$null
                try{$verified=& $Read $candidate}catch{$readFailures++;continue}
                if($null -eq $verified){$readFailures++;continue}
                if($verified -is [array]){
                    $items=@($verified|Where-Object{$null -ne $_})
                    if($items.Count -ne 1){$readFailures++;continue}
                    $verified=$items[0]
                }
                $verifiedHost=[string]$verified.Host
                $verifiedUrl=[string]$verified.Url
                if([string]::IsNullOrWhiteSpace($verifiedHost) -or [string]::IsNullOrWhiteSpace($verifiedUrl)){$readFailures++;continue}
                # The caller must return a passed, fetched page; do not accept
                # unverified search snippets, unrelated pages, or invented URLs.
                if([string]$verified.Acquisition -cne 'page_fetch'){$readFailures++;continue}
                if($acceptedHosts.Add($verifiedHost)){
                    [void]$accepted.Add($verified)
                    $newlyAccepted++
                }
            }
        }
    }
    return [pscustomobject][ordered]@{
        Sources=@($accepted.ToArray())
        MinimumMet=($acceptedHosts.Count -ge $MinimumSources)
        DistinctHostCount=[int]$acceptedHosts.Count
        NewSources=[int]$newlyAccepted
        QueriesUsed=[int]$queriesUsed
        SearchCalls=[int]$searchCalls
        ReadCalls=[int]$readCalls
        SearchFailures=[int]$searchFailures
        ReadFailures=[int]$readFailures
        Exhausted=($acceptedHosts.Count -lt $MinimumSources)
    }
}
