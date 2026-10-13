[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $PackRoot 'lib/ReleaseProfile.ps1')
$releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
$results=New-Object 'System.Collections.Generic.List[object]'
function Assert-Discovery([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Test-DiscoveryCase([string]$Name,[scriptblock]$Body){
    try{& $Body | Out-Null;$results.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    catch{$results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}
}
Write-Host ('Street Advisory v'+$releaseVersion+' - focused discovery/curriculum checks')
Write-Host 'OFFLINE: no OpenClaw, Ollama, web requests, shared knowledge writes, or live certification.'
$originalHome=$env:STREET_ADVISORY_HOME
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetDiscovery-'+[guid]::NewGuid().ToString('N'))
try{
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    $env:STREET_ADVISORY_HOME=$scratch
    foreach($name in @('ReleaseProfile','NativeStreetResearch')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
    $objective=Get-StreetAdvisoryObjectivePack -ObjectiveId 'law-firm-pricing-profitability'
    Test-DiscoveryCase 'Changed PowerShell scripts parse natively' {
        foreach($rel in @('lib/ReleaseProfile.ps1','lib/NativeStreetResearch.ps1','RUN-STREET-WEB-RESEARCH.ps1','RUN-STREET-UNATTENDED.ps1','tools/TEST-STREET-FOCUSED.ps1','tools/TEST-STREET-DISCOVERY.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')){
            $tokens=$null;$parseErrors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PackRoot $rel),[ref]$tokens,[ref]$parseErrors)
            Assert-Discovery (@($parseErrors).Count -eq 0) ($rel+': '+(@($parseErrors|ForEach-Object{$_.Message}) -join '; '))
        }
    }
    Test-DiscoveryCase '1080 unique, bounded, mission-scoped questions load through the real validator' {
        $questions=@($objective.ResearchQuestionBank)
        Assert-Discovery ($questions.Count -eq 1080) ('Question count='+$questions.Count)
        Assert-Discovery (@($questions|Sort-Object -Unique).Count -eq 1080) 'Duplicate questions.'
        foreach($question in $questions){
            Assert-Discovery (Test-StreetMissionResearchQuestion -Question $question -ObjectivePack $objective) ('Off-mission question: '+$question)
            Assert-Discovery (@(Get-StreetResearchQuestionTopicAreaNames -Question $question -ObjectivePack $objective).Count -gt 0) ('No topic area: '+$question)
        }
    }
    Test-DiscoveryCase 'Real selector reads one objective snapshot and preserves cooldown exclusion' {
        $script:DiscoveryObjectiveReads=0
        $originalGetter=(Get-Item Function:\Get-StreetResearchObjectivePack).ScriptBlock
        try{
            Set-Item Function:\Get-StreetResearchObjectivePack -Value {
                $script:DiscoveryObjectiveReads++
                Get-StreetAdvisoryObjectivePack -ObjectiveId 'law-firm-pricing-profitability'
            }
            $blocked=@($objective.ResearchQuestionBank[0],$objective.ResearchQuestionBank[181])
            $watch=[Diagnostics.Stopwatch]::StartNew()
            $pick=Select-StreetCuriositySeedQuestion -RecentQuestions @($objective.ResearchQuestionBank[182]) -SourceLimitedQuestions $blocked
            $watch.Stop()
            Assert-Discovery ($script:DiscoveryObjectiveReads -eq 1) ('Objective reads='+$script:DiscoveryObjectiveReads+'; expected one.')
            Assert-Discovery ($pick.Question -notin $blocked) 'Selected a source-limited question.'
            Assert-Discovery ($pick.BankCount -eq 1080) 'Selector did not see the expanded bank.'
            Write-Host ('  Selection elapsed: '+[Math]::Round($watch.Elapsed.TotalSeconds,3)+' seconds')
        }finally{Set-Item Function:\Get-StreetResearchObjectivePack -Value $originalGetter}
    }
    Test-DiscoveryCase 'Novelty references retain exact and 82-percent overlap exclusions' {
        $refs=@(New-StreetQuestionNoveltyReference -Questions @('How should law firms compare fixed fees and scope risk?') -ObjectivePack $objective)
        $same=@(New-StreetQuestionNoveltyReference -Questions @('How should law firms compare fixed fees and scope risk?') -ObjectivePack $objective)[0]
        $different=@(New-StreetQuestionNoveltyReference -Questions @('How should law firms age accounts receivable for collection decisions?') -ObjectivePack $objective)[0]
        Assert-Discovery (-not(Test-StreetQuestionNoveltyReference -Candidate $same -Reference $refs)) 'Exact duplicate allowed.'
        Assert-Discovery (Test-StreetQuestionNoveltyReference -Candidate $different -Reference $refs) 'Different topic rejected.'
        $near=[pscustomobject]@{Normalized='different wording';Terms=@($same.Terms)+@('extra')}
        Assert-Discovery (-not(Test-StreetQuestionNoveltyReference -Candidate $near -Reference $refs)) 'High-overlap duplicate allowed.'
    }
    Test-DiscoveryCase 'Underexplored mode and 60/30/10 selection weights remain available' {
        $pick=Select-StreetCuriositySeedQuestion -SelectionMode Underexplored -RecentQuestions @($objective.ResearchQuestionBank[0])
        Assert-Discovery ($pick.SelectionMode -eq 'underexplored') 'Underexplored mode changed.'
        $modes=@(1..100|ForEach-Object{Get-StreetLearningQuestionSelectionMode -Roll $_})
        Assert-Discovery (@($modes|Where-Object{$_ -eq 'seed'}).Count -eq 60) 'Seed weight changed.'
        Assert-Discovery (@($modes|Where-Object{$_ -eq 'followup'}).Count -eq 30) 'Follow-up weight changed.'
        Assert-Discovery (@($modes|Where-Object{$_ -eq 'underexplored'}).Count -eq 10) 'Underexplored weight changed.'
    }
    Test-DiscoveryCase 'Queries remain unique and capped at six with topic-focused alternatives' {
        foreach($question in @(
            'How should law firms price fixed-fee contract review with additional revision rounds?',
            'How should law firms analyze matter budgeting and phase variance?',
            'How should law firms manage collections and payment terms for slow-paying clients?'
        )){
            $queries=@(Get-StreetWebSearchPortfolio -Question $question -CustomQuery $question)
            Assert-Discovery ($queries.Count -ge 4 -and $queries.Count -le 6) ('Unexpected query count='+$queries.Count)
            Assert-Discovery (@($queries|Sort-Object -Unique).Count -eq $queries.Count) 'Duplicate query.'
            Assert-Discovery (@($queries|Where-Object{$_.Length -lt 8 -or $_.Length -gt 220}).Count -eq 0) 'Unbounded query.'
        }
    }
    Test-DiscoveryCase 'Rescue counts distinct fresh hosts and stops at the minimum or query cap' {
        $sameHost=@([pscustomobject]@{Host='a.example'},[pscustomobject]@{Host='A.EXAMPLE'},[pscustomobject]@{Host='a.example'})
        Assert-Discovery ((Get-StreetFreshDiscoveryHostCount -Sources $sameHost) -eq 1) 'Multiple URLs mistaken for host breadth.'
        Assert-Discovery (Test-StreetWebSearchRescueNeeded -CompletedQueries 3 -DistinctHostCount 1) 'Rescue not offered below minimum.'
        Assert-Discovery (-not(Test-StreetWebSearchRescueNeeded -CompletedQueries 3 -DistinctHostCount 3)) 'Unnecessary rescue after minimum.'
        Assert-Discovery (-not(Test-StreetWebSearchRescueNeeded -CompletedQueries 6 -DistinctHostCount 0)) 'Rescue exceeded query cap.'
        Assert-Discovery (-not(Test-StreetWebSearchRescueNeeded -CompletedQueries 2 -DistinctHostCount 0)) 'Rescue started before initial wave.'
    }
    Test-DiscoveryCase 'Source screening recognizes budget word forms without accepting generic or off-domain material' {
        $question='Which matter segments should law firms examine when analyzing budgeting and phase variance?'
        $source=[pscustomobject]@{Url='https://fixture.example/law-firm-budget-vs-actual';Host='fixture.example';Evidence='Law firm budget versus actual analysis measures cost variance by phase.'}
        Assert-Discovery (Test-StreetSearchCandidateRelevance -Source $source -Question $question -ObjectivePack $objective) 'Budget/variance source rejected.'
        $offDomain=[pscustomobject]@{Url='https://fixture.example/factory';Host='fixture.example';Evidence='Manufacturing budget variance and phase cost analysis.'}
        Assert-Discovery (-not(Test-StreetSearchCandidateRelevance -Source $offDomain -Question $question -ObjectivePack $objective)) 'Off-domain source accepted.'
        $generic=[pscustomobject]@{Url='https://fixture.example/law-firm';Host='fixture.example';Evidence='Law firm culture and office design news.'}
        Assert-Discovery (-not(Test-StreetSearchCandidateRelevance -Source $generic -Question $question -ObjectivePack $objective)) 'Generic legal material accepted.'
    }
    Test-DiscoveryCase 'Fresh second page on the same host survives extraction before history filtering' {
        # Load ONLY pure production functions from the web script; never execute its workflow.
        $tokens=$null;$parseErrors=$null
        $ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[ref]$tokens,[ref]$parseErrors)
        foreach($name in @('Limit-Text','Get-HttpUrlsFromValue','Get-SearchResultRecords','Get-WebSearchEvidenceSources')){
            $nodes=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true)|Where-Object{$_.Name -eq $name})
            Assert-Discovery ($nodes.Count -eq 1) ('Missing/ambiguous fixture function '+$name)
            . ([scriptblock]::Create($nodes[0].Extent.Text))
        }
        # Network/DNS is intentionally replaced for this synthetic extraction test only.
        function Test-PageLikeWebUri {param([uri]$Uri) return ($Uri.Scheme -eq 'https' -and $Uri.Host -in @('a.example','b.example'))}
        $outputs=@(
            [pscustomobject]@{url='https://a.example/old';text=('Law firm budget evidence. '*12)},
            [pscustomobject]@{url='https://a.example/fresh';text=('Law firm phase variance evidence. '*12)},
            [pscustomobject]@{url='https://b.example/new';text=('Law firm costing evidence. '*12)}
        )
        $sources=@(Get-WebSearchEvidenceSources -Outputs $outputs -Provider 'fixture' -Limit 12)
        Assert-Discovery ($sources.Count -eq 3) 'Host was deduplicated before freshness could be checked.'
        $history=@{'https://a.example/old'=$true}
        $fresh=@($sources|Where-Object{-not $history.ContainsKey([string]$_.Url)})
        Assert-Discovery ((Get-StreetFreshDiscoveryHostCount -Sources $fresh) -eq 2) 'Fresh second page was lost.'
        $wrapped=('Law firm budget variance evidence. '*12)+' https://a.example/old https://a.example/fresh https://b.example/new'
        $fallback=@(Get-WebSearchEvidenceSources -Outputs $wrapped -Provider 'fixture' -Limit 12)
        Assert-Discovery ($fallback.Count -eq 3) 'Text-wrapped results still deduplicate hosts too early.'
    }
    Test-DiscoveryCase 'Three-source, URL-once and model/review safeguards remain present' {
        $release=Get-StreetAdvisoryReleaseProfile
        Assert-Discovery ($release.WebEvidenceSourceMinimum -eq 2 -and $release.WebEvidenceSourceTarget -eq 3 -and $release.WebEvidenceSourceMaximum -eq 3) 'Two-source floor / three-source target contract changed.'
        Assert-Discovery ($release.AdaptiveStandardContextTokens -eq 32000 -and $release.AdaptiveExtendedContextTokens -eq 50000) 'Context tiers changed.'
        $web=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[Text.Encoding]::UTF8)
        Assert-Discovery ($web.Contains('$currentSourceBlockMap.ContainsKey($canonicalUrl)') -and $web.Contains('Test-StreetWebRetirementIndexed')) 'Current hot-history + durable retirement-index URL guards are missing.'
        Assert-Discovery ($web.Contains('WEB_SEARCH_INFRASTRUCTURE') -and $web.Contains('SOURCE_POOL_EXHAUSTED')) 'Infrastructure/exhaustion distinction lost.'
    }
}catch{
    $results.Add([pscustomobject]@{name='Focused test setup';status='FAIL';detail=$_.Exception.Message})
    Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red
}finally{
    $env:STREET_ADVISORY_HOME=$originalHome
    try{if(Test-Path -LiteralPath $scratch){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}}catch{
        $results.Add([pscustomobject]@{name='Scratch cleanup';status='FAIL';detail=$_.Exception.Message})
    }
}
$pass=@($results|Where-Object status -eq 'PASS').Count
$fail=@($results|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) ('Street-v'+$releaseVersion+'-discovery.json')}
$parent=Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath));[IO.Directory]::CreateDirectory($parent)|Out-Null
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=$releaseVersion;scope='OFFLINE_DISCOVERY_AND_CURRICULUM';passCount=$pass;warnCount=0;failCount=$fail;results=@($results|ForEach-Object{$_});liveChecks='NOT_TESTED';powerShellVersion=[string]$PSVersionTable.PSVersion}
[IO.File]::WriteAllText($JsonReportPath,($report|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($false)))
$textPath=[IO.Path]::ChangeExtension($JsonReportPath,'.txt')
$lines=@(('STREET v'+$releaseVersion+' - OFFLINE DISCOVERY CHECKS'),('PASS='+$pass+' WARN=0 FAIL='+$fail),'')+@($results|ForEach-Object{'['+$_.status+'] '+$_.name+' :: '+$_.detail})
[IO.File]::WriteAllText($textPath,($lines -join [Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail)
Write-Host ('Report: '+$textPath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($fail -gt 0){exit 1};exit 0
