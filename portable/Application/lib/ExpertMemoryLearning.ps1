# Street Advisory Expert Memory learning bridge, v1.
# Prior accepted records are historical context, not independent evidence.
# The web synthesis/Judge packets remain source-only and unchanged.
function Get-StreetExpertMemoryPortableRoot {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths)
    try {
        $stateHome=[IO.Path]::GetFullPath([string]$Paths.AppRoot).TrimEnd([char[]]@('\','/'))
        if(-not $stateHome.EndsWith('\StreetAdvisoryData',[StringComparison]::OrdinalIgnoreCase)){return ''}
        $root=Split-Path -Parent $stateHome
        if(-not $root.StartsWith('P:\',[StringComparison]::OrdinalIgnoreCase)){return ''}
        if(-not (Test-Path -LiteralPath (Join-Path $root 'Application\lib\LearningLoop.ps1') -PathType Leaf)){return ''}
        return $root
    } catch { return '' }
}
function Test-StreetExpertMemoryIndexCurrent {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths)
    try {
        $root=Get-StreetExpertMemoryPortableRoot -Paths $Paths
        if([string]::IsNullOrWhiteSpace($root)){return $false}
        $dir=Join-Path $root 'StreetAdvisoryData\learning\expert-memory'
        $idx=Join-Path $dir 'legacy_capsules.sqlite'
        $manifest=Join-Path $dir 'validated-allowlist.json'
        $life=[string]$Paths.KnowledgeLifecycleIndex
        foreach($file in @($idx,$manifest,$life)){
            if(-not(Test-Path -LiteralPath $file -PathType Leaf)){return $false}
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
                [void](Assert-StreetNoReparsePointAncestors -Path $file -Description 'expert memory current-index check')
            }
        }
        $item=Get-Item -LiteralPath $manifest
        if([int64]$item.Length -lt 20 -or [int64]$item.Length -gt 4194304){return $false}
        $stored=[IO.File]::ReadAllText($manifest,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        if([int]$stored.schemaVersion -ne 1){return $false}
        $current=(Get-FileHash -LiteralPath $life -Algorithm SHA256).Hash.ToLowerInvariant()
        if([string]$stored.lifecycleSha256 -cne $current){return $false}
        # An interrupted rebuild can update allowlist first but leave SQLite stale.
        # Confirm SQLite's own sealed lifecycle hash and schema via its read-only stats route.
        $indexer=Join-Path $dir 'expert_memory.py'
        $py=Join-Path $root 'Runtime\Python\python.exe'
        if(-not(Test-Path -LiteralPath $py -PathType Leaf) -or -not(Test-Path -LiteralPath $indexer -PathType Leaf)){return $false}
        if((Get-FileHash -LiteralPath $indexer -Algorithm SHA256).Hash -cne '9E67B56A21C9372704CD645E883D4C5F7AA96DB629F160987BC1677442E6566E'){return $false}
        [void](& $py '-B' $indexer 'stats' '--root' $root 2>$null)
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
}
function Invoke-StreetExpertMemoryRefreshIfStale {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths)
    $root=Get-StreetExpertMemoryPortableRoot -Paths $Paths
    if([string]::IsNullOrWhiteSpace($root)){return $false}
    if(Test-StreetExpertMemoryIndexCurrent -Paths $Paths){return $true}
    $dir=Join-Path $root 'StreetAdvisoryData\learning\expert-memory'
    $refresh=Join-Path $dir 'REFRESH-EXPERT-MEMORY.ps1'
    $validator=Join-Path $dir 'VERIFY-EXPERT-MEMORY.ps1'
    $indexer=Join-Path $dir 'expert_memory.py'
    $pins=@(
        @($refresh,'691CC333F18A1770421EBA4C8D0770F1580CD102826D13DAFA33E3A4E6939BDB'),
        @($validator,'714292A92B44F0D63B79D3B5859269EBDD0D404B06D27591506295BF086BD582'),
        @($indexer,'9E67B56A21C9372704CD645E883D4C5F7AA96DB629F160987BC1677442E6566E')
    )
    foreach($row in $pins){
        $file=[string]$row[0]
        if(-not(Test-Path -LiteralPath $file -PathType Leaf)){Write-Warning ('EXPERT_MEMORY_REFRESH_MISSING: '+$file);return $false}
        try{
            if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -cne [string]$row[1]){
                Write-Warning ('EXPERT_MEMORY_REFRESH_PIN_MISMATCH: '+$file);return $false
            }
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
                [void](Assert-StreetNoReparsePointAncestors -Path $file -Description 'pinned expert-memory refresh')
            }
        }catch{Write-Warning ('EXPERT_MEMORY_REFRESH_PRECHECK: '+$_.Exception.Message);return $false}
    }
    $proc=$null
    try {
        $executable=if(Get-Command Get-StreetPowerShellExecutable -CommandType Function -ErrorAction SilentlyContinue){Get-StreetPowerShellExecutable}else{'powershell.exe'}
        $processArguments=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$refresh+'"'),'-Root',('"'+$root+'"'))
        $proc=Start-Process -FilePath $executable -ArgumentList $processArguments -WorkingDirectory $root -NoNewWindow -PassThru -ErrorAction Stop
        $finished=$proc.WaitForExit(150000)
        if(-not $finished){
            try{Stop-Process -Id ([int]$proc.Id) -Force -ErrorAction Stop}catch{}
            Write-Warning 'EXPERT_MEMORY_REFRESH_TIMEOUT: bounded owned refresh was stopped; canonical learning remains safe.'
            return $false
        }
        if([int]$proc.ExitCode -ne 0){
            Write-Warning ('EXPERT_MEMORY_REFRESH_EXIT='+[string]$proc.ExitCode+'; canonical learning remains safe.')
            return $false
        }
        return [bool](Test-StreetExpertMemoryIndexCurrent -Paths $Paths)
    } catch {
        Write-Warning ('EXPERT_MEMORY_REFRESH_DEFERRED: '+$_.Exception.Message)
        return $false
    } finally {
        if($null -ne $proc){try{$proc.Dispose()}catch{}}
    }
}
function Test-StreetExpertMemoryQuestionPreviouslyAccepted {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Paths,[AllowEmptyString()][string]$Question='')
    if([string]::IsNullOrWhiteSpace($Question) -or $Question.Length -gt 900){return $false}
    if($Question -match '(?i)\b(?:current|today|latest|this year|as of|202[0-9]|effective date|updated|new ruling)\b'){return $false}
    $root=Get-StreetExpertMemoryPortableRoot -Paths $Paths
    if([string]::IsNullOrWhiteSpace($root)){return $false}
    if(-not(Test-StreetExpertMemoryIndexCurrent -Paths $Paths)){return $false}
    $dir=Join-Path $root 'StreetAdvisoryData\learning\expert-memory'
    $py=Join-Path $root 'Runtime\Python\python.exe'
    $indexer=Join-Path $dir 'expert_memory.py'
    if(-not(Test-Path -LiteralPath $py -PathType Leaf) -or -not(Test-Path -LiteralPath $indexer -PathType Leaf)){return $false}
    try {
        if((Get-FileHash -LiteralPath $indexer -Algorithm SHA256).Hash -cne '9E67B56A21C9372704CD645E883D4C5F7AA96DB629F160987BC1677442E6566E'){return $false}
        $learnerProfile=Get-StreetAdvisoryLearnerProfile
        $objective=[string]$learnerProfile.ObjectiveId
        $scope=[string](Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learnerProfile)
        if([string]::IsNullOrWhiteSpace($objective) -or [string]::IsNullOrWhiteSpace($scope)){return $false}
        $stdout=@(& $py '-B' $indexer 'search' '--root' $root '--query' $Question '--objective' $objective '--scope' $scope '--limit' '10' 2>$null)
        if($LASTEXITCODE -ne 0){return $false}
        $result=($stdout -join [Environment]::NewLine)|ConvertFrom-Json -ErrorAction Stop
        $normalized=([regex]::Replace($Question.Trim().ToLowerInvariant(),'\s+',' '))
        foreach($row in @($result.results)){
            if([string]$row.review -cne 'ACCEPT' -or [string]$row.retrieval_state -cne 'ACTIVE' -or [string]$row.trust -cne 'legacy_accepted_unverified'){continue}
            $previous=[regex]::Replace(([string]$row.question).Trim().ToLowerInvariant(),'\s+',' ')
            if($previous -ceq $normalized){return $true}
        }
    }catch{}
    return $false
}

