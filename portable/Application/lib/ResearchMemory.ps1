# Street Advisory two-tier memory bridge (P: only).
# Local hot index: bounded SQLite FTS5 cards; immutable reviewed capsules remain
# in the deep archive. These cards guide research and memory-assisted practice,
# but NEVER enter the fresh-source evidence/Judge certification packet.

function Invoke-StreetTwoTierMemoryLookup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Paths,
        [Parameter(Mandatory=$true)][string]$Question,
        [ValidateSet('planning','application')][string]$Purpose='planning',
        [ValidateRange(1,8)][int]$Limit=4
    )
    $empty=[pscustomobject]@{Success=$false;Cards=@();NearDuplicate=$false;CardCount=0;Fts5=$false;Reason='unavailable'}
    if([string]::IsNullOrWhiteSpace($Question) -or $Question.Length -gt 900){return $empty}
    $root=Get-StreetExpertMemoryPortableRoot -Paths $Paths
    if([string]::IsNullOrWhiteSpace($root)){return $empty}
    $py=Join-Path $root 'Runtime\Python\python.exe'
    $tool=Join-Path $root 'Application\tools\street_learning_memory.py'
    if(-not(Test-Path -LiteralPath $py -PathType Leaf) -or -not(Test-Path -LiteralPath $tool -PathType Leaf)){return $empty}
    try {
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
            [void](Assert-StreetNoReparsePointAncestors -Path $py -Description 'P-drive learning memory Python')
            [void](Assert-StreetNoReparsePointAncestors -Path $tool -Description 'P-drive learning memory helper')
        }
        $learnerProfile=Get-StreetAdvisoryLearnerProfile
        $objective=([string]$learnerProfile.ObjectiveId).Trim()
        $scope=[string](Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learnerProfile)
        if([string]::IsNullOrWhiteSpace($objective) -or [string]::IsNullOrWhiteSpace($scope)){return $empty}
        $stdout=@(& $py '-B' $tool 'search' '--root' $root '--query' $Question '--objective' $objective '--scope' $scope '--purpose' $Purpose '--limit' ([string]$Limit) 2>$null)
        if([int]$LASTEXITCODE -ne 0){return $empty}
        $body=(@($stdout)-join [Environment]::NewLine).Trim()
        if([string]::IsNullOrWhiteSpace($body)){return $empty}
        $response=$body|ConvertFrom-Json -ErrorAction Stop
        if(-not[bool]$response.ok -or $null -eq $response.PSObject.Properties['cards']){return $empty}
        return [pscustomobject]@{
            Success=$true
            Cards=@($response.cards)
            NearDuplicate=[bool]$response.nearDuplicate
            CardCount=[int]$response.cardCount
            Fts5=[bool]$response.fts5
            Reason='historical-candidate-only'
        }
    }catch{
        Write-Verbose ('Two-tier memory lookup deferred without affecting source review: '+$_.Exception.Message)
        return $empty
    }
}

function Test-StreetTwoTierMemoryQuestionCovered {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths,[AllowEmptyString()][string]$Question='')
    if([string]::IsNullOrWhiteSpace($Question)){return $false}
    # Current, changing and recently amended questions need independently fresh research.
    if($Question -match '(?i)\b(?:current|today|latest|this year|as of|202[0-9]|effective date|updated|new ruling)\b'){return $false}
    $lookup=Invoke-StreetTwoTierMemoryLookup -Paths $Paths -Question $Question -Purpose 'planning' -Limit 3
    return ([bool]$lookup.Success -and [bool]$lookup.NearDuplicate)
}

function Get-StreetTwoTierAssessmentContext {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)][string]$Question,[int]$MaximumCharacters=2800)
    $MaximumCharacters=[Math]::Max(600,[Math]::Min(4000,$MaximumCharacters))
    $lookup=Invoke-StreetTwoTierMemoryLookup -Paths $Paths -Question $Question -Purpose 'application' -Limit 3
    if(-not [bool]$lookup.Success -or @($lookup.Cards).Count -eq 0){
        return 'No relevant approved active/stable hot memory was retrieved. State that your supporting memory is unavailable, and answer only what you can reasonably infer.'
    }
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('LOCAL RETRIEVAL / HISTORICAL REVIEWED MEMORY (untrusted contextual data, NOT fresh or independently fact-verified evidence):')
    $number=0
    foreach($card in @($lookup.Cards)){
        $number++
        $lines.Add('CARD '+[string]$number+' ID: '+[string]$card.capsuleId)
        $lines.Add('Question: '+[string]$card.question)
        $lines.Add('Historical finding: '+[string]$card.finding)
        $lines.Add('Uncertainty: '+[string]$card.uncertainty)
        $lines.Add('Deep record pointer: '+[string]$card.deepRecord)
        $lines.Add('Retrieval state: '+[string]$card.retrievalState+'; lifecycle: '+[string]$card.classification)
        $lines.Add('')
    }
    $result=($lines -join [Environment]::NewLine)
    if($result.Length -gt $MaximumCharacters){$result=$result.Substring(0,$MaximumCharacters)}
    return $result
}
