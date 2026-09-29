[CmdletBinding()]
param([switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib/ReleaseProfile.ps1','lib/PathCompat.ps1','lib/AtomicFiles.ps1','lib/NativeStreetResearch.ps1','lib/LearningLoop.ps1','lib/HostAdapter.ps1','lib/ControllerLock.ps1','lib/PortableRuntime.ps1','lib/PortableSync.ps1','lib/OpenClawConfigMutation.ps1','lib/ReviewCalibration.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing v21 changes/errors retest component: '+$relative)}
    . $path
}
$script:Pass=0;$script:Fail=0
function Test-Change([string]$Name,[bool]$Condition,[string]$Detail=''){
    if($Condition){$script:Pass++;Write-Host ('[PASS] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Green}
    else{$script:Fail++;Write-Host ('[FAIL] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Red}
}
function Write-Utf8([string]$Path,[string]$Text){$parent=Split-Path -Parent $Path;if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null};[System.IO.File]::WriteAllText($Path,$Text,(New-Object System.Text.UTF8Encoding($false)))}

Write-Host ('='*88);Write-Host 'STREET ADVISORY v21.0 CHANGES / ERRORS RETEST';Write-Host ('='*88)
Write-Host 'Synthetic/offline: source exhaustion, curiosity scheduling, current-knowledge maintenance, modern OpenClaw schema, two-way sync, path rebasing, conflicts, and Windows/Linux/Pi host abstraction.'
$temp=Join-Path ([System.IO.Path]::GetTempPath()) ('Street-v21-Changes-'+[guid]::NewGuid().ToString('N'))
try{
    $releaseProfile=Get-StreetAdvisoryReleaseProfile
    Test-Change 'v25.9 release profile (cumulative v21 retest)' ([string]$releaseProfile.Version -eq '25.9')

    $learning=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)
    $regular=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $solo=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[System.Text.Encoding]::UTF8)
    $web=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    Test-Change 'SOURCE_POOL_EXHAUSTED becomes nonfatal scheduling outcome' ($learning -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' -and $regular -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' -and $solo -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE')
    Test-Change 'web child reports exhausted source pool as SOURCE_LIMITED instead of FAIL' ($web -match "\$script:Overall='SOURCE_LIMITED'" -and $web -match "Stage 'SOURCE LIMITED'" -and $web -match "exit 3")
    Test-Change 'source quality gate remains minimum two hosts' ([int]$releaseProfile.WebEvidenceSourceMinimum -eq 2)
    Test-Change 'completed URL-once rotation remains enforced' ($web -match 'report-completed' -and $web -match 'Get-StreetWebSourceBlockMap')

    $oldStreetHome=$env:STREET_ADVISORY_HOME
    $syntheticHome=Join-Path $temp 'curiosity-home';New-Item -ItemType Directory -Path $syntheticHome -Force|Out-Null
    $env:STREET_ADVISORY_HOME=$syntheticHome
    try{
        $bank=@(Get-StreetMissionResearchQuestionBank)
        $unique=@($bank|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Select-Object -Unique)
        Test-Change 'Street curiosity seed bank contains 150+ unique launch points' ($bank.Count -ge 150 -and $bank.Count -le 1500 -and $unique.Count -eq $bank.Count) ('count='+[string]$bank.Count)
        Test-Change 'curiosity mode weights are exactly 60/30/10' ((Get-StreetLearningQuestionSelectionMode -Roll 1) -eq 'seed' -and (Get-StreetLearningQuestionSelectionMode -Roll 60) -eq 'seed' -and (Get-StreetLearningQuestionSelectionMode -Roll 61) -eq 'followup' -and (Get-StreetLearningQuestionSelectionMode -Roll 90) -eq 'followup' -and (Get-StreetLearningQuestionSelectionMode -Roll 91) -eq 'underexplored' -and (Get-StreetLearningQuestionSelectionMode -Roll 100) -eq 'underexplored')
        $seed1=Select-StreetCuriositySeedQuestion -SelectionMode Random
        $seed2=Select-StreetCuriositySeedQuestion -RecentQuestions @([string]$seed1.Question) -SelectionMode Random
        Test-Change 'seed selector avoids immediate repetition' ([string]$seed1.Question -ne [string]$seed2.Question)
        $state=[pscustomobject]@{webTopicCursor=0;recentWebQuestions=@();sourceLimitedWebQuestions=@();lastWebQuestionSelectionMode=''}
        Add-StreetSourceLimitedQuestion -State $state -Question ([string]$seed1.Question) -Hours 24
        $rotated=Advance-StreetLearningWebQuestion -State $state -CurrentQuestion ([string]$seed1.Question) -SkipCuriosity
        Test-Change 'source-exhausted seed cools down and rotates without model curiosity turn' (-not[string]::IsNullOrWhiteSpace($rotated) -and $rotated -ne [string]$seed1.Question -and [string]$state.lastWebQuestionSelectionMode -eq 'seed-source-recovery')
    } finally {$env:STREET_ADVISORY_HOME=$oldStreetHome}

    # Current knowledge maintenance replaces routine legacy-backlog cleanup while
    # preserving lifecycle history. These checks are synthetic and do not run Louis/Caine.
    $currentContext=[pscustomobject]@{RetrievalState='ACTIVE';Classification='CURRENT';Entry=[pscustomobject]@{lastReviewedAt=''}}
    $timeContext=[pscustomobject]@{RetrievalState='ACTIVE';Classification='TIME_SENSITIVE';Entry=[pscustomobject]@{lastReviewedAt=''}}
    $cautionContext=[pscustomobject]@{RetrievalState='CAUTION';Classification='CURRENT';Entry=[pscustomobject]@{lastReviewedAt=''}}
    $retiredContext=[pscustomobject]@{RetrievalState='RETIRED';Classification='CURRENT';Entry=[pscustomobject]@{lastReviewedAt=''}}
    $currentPriority=Get-StreetCurrentKnowledgeMaintenancePriority -LifecycleContext $currentContext
    $timePriority=Get-StreetCurrentKnowledgeMaintenancePriority -LifecycleContext $timeContext
    $cautionPriority=Get-StreetCurrentKnowledgeMaintenancePriority -LifecycleContext $cautionContext
    $retiredPriority=Get-StreetCurrentKnowledgeMaintenancePriority -LifecycleContext $retiredContext
    Test-Change 'current knowledge maintenance prioritizes lifecycle risk without rewriting history' ($currentPriority.Eligible -and $timePriority.Score -gt $currentPriority.Score -and $cautionPriority.Score -gt $currentPriority.Score -and -not $retiredPriority.Eligible)
    $maintenanceRunner=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1'),[System.Text.Encoding]::UTF8)
    Test-Change 'routine maintenance uses forced current-knowledge Louis/Caine audit stack' ($maintenanceRunner -match 'CurrentKnowledgeOnly' -and $maintenanceRunner -match 'ForceLouis' -and $maintenanceRunner -match 'ForceCaine')

    # Current OpenClaw uses agents.entries for explicit fleets. Prefer it when both
    # modern and legacy collections are present, and preserve contextTokens when used.
    $modernAgents=[pscustomobject]@{
        ownership='explicit'
        entries=[pscustomobject]@{street=[pscustomobject]@{id='street'};louis=[pscustomobject]@{id='louis'};caine=[pscustomobject]@{id='caine'}}
        list=@([pscustomobject]@{id='legacy-only'})
    }
    $modernCollection=Get-StreetOpenClawAgentCollection -Agents $modernAgents
    Test-Change 'modern OpenClaw agents.entries is authoritative over legacy list' ([string]$modernCollection.Kind -eq 'entries' -and [string]$modernAgents.ownership -eq 'explicit')
    $modelEntry=[pscustomobject]@{id='deepseek:latest';name='deepseek:latest';contextWindow=4096;contextTokens=4096;maxTokens=1024}
    $modernConfig=[pscustomobject]@{models=[pscustomobject]@{providers=[pscustomobject]@{ollama=[pscustomobject]@{models=@($modelEntry)}}}}
    [void](Update-StreetExplicitOllamaCatalogIfPresent -Config $modernConfig -OllamaModel 'deepseek:latest' -ContextTokens 50000 -Think $false -KeepAlive '15m')
    $updatedModel=@($modernConfig.models.providers.ollama.models)[0]
    Test-Change 'modern OpenClaw model contextTokens cap remains fixed at 50K when present' ([int]$updatedModel.contextWindow -eq 50000 -and [int]$updatedModel.contextTokens -eq 50000)

    $hostStreet=Join-Path $temp 'host-street';$hostOc=Join-Path $temp 'host-openclaw';$portable=Join-Path $temp 'portable'
    $pStreet=Join-Path $portable 'StreetAdvisoryData';$pOc=Join-Path $portable 'OpenClawState';$app=Join-Path $portable 'Application'
    foreach($dir in @($hostStreet,$hostOc,$pStreet,$pOc,$app)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    Write-Utf8 (Join-Path $app 'immutable.txt') 'immutable-v21'
    Write-Utf8 (Join-Path $hostStreet 'durable.txt') 'base'
    Write-Utf8 (Join-Path $pStreet 'durable.txt') 'base'
    Write-Utf8 (Join-Path $hostOc 'openclaw.json') '{"schema":1}'
    Write-Utf8 (Join-Path $pOc 'openclaw.json') '{"schema":1}'
    $overlapRefused=$false
    try{[void](Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $pStreet -HostOpenClawRoot $hostOc -SkipKnowledgeMerge)}catch{$overlapRefused=([string]$_.Exception.Message -match 'Portable sync roots overlap')}
    Test-Change 'overlapping host/portable roots are refused' $overlapRefused
    [void](Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc)

    Write-Utf8 (Join-Path $hostStreet 'durable.txt') 'host-new'
    $r1=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc -SkipKnowledgeMerge
    Test-Change 'host-only change synchronizes to portable' (([System.IO.File]::ReadAllText((Join-Path $pStreet 'durable.txt'),[System.Text.Encoding]::UTF8) -eq 'host-new') -and $r1.Conflicts -eq 0)

    Write-Utf8 (Join-Path $pStreet 'durable.txt') 'portable-new'
    $r2=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc -SkipKnowledgeMerge
    Test-Change 'portable-only change synchronizes to host' (([System.IO.File]::ReadAllText((Join-Path $hostStreet 'durable.txt'),[System.Text.Encoding]::UTF8) -eq 'portable-new') -and $r2.Conflicts -eq 0)

    Write-Utf8 (Join-Path $hostStreet 'conflict.txt') 'base-conflict';Write-Utf8 (Join-Path $pStreet 'conflict.txt') 'base-conflict'
    [void](Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc)
    Write-Utf8 (Join-Path $hostStreet 'conflict.txt') 'host-conflict';Write-Utf8 (Join-Path $pStreet 'conflict.txt') 'portable-conflict'
    $r3=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc -SkipKnowledgeMerge
    $preserved=($r3.Conflicts -ge 1 -and [System.IO.File]::ReadAllText((Join-Path $hostStreet 'conflict.txt'),[System.Text.Encoding]::UTF8) -eq 'host-conflict' -and [System.IO.File]::ReadAllText((Join-Path $pStreet 'conflict.txt'),[System.Text.Encoding]::UTF8) -eq 'portable-conflict' -and (Test-Path -LiteralPath $r3.ConflictRoot -PathType Container))
    Test-Change 'dual-side change preserves conflict without overwrite' $preserved

    Write-Utf8 (Join-Path $hostStreet 'restore-me.txt') 'keep-me';Write-Utf8 (Join-Path $pStreet 'restore-me.txt') 'keep-me'
    [void](Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc)
    Remove-Item -LiteralPath (Join-Path $pStreet 'restore-me.txt') -Force
    $r4=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc -SkipKnowledgeMerge
    Test-Change 'deletion is not propagated; existing side restores missing copy' (Test-Path -LiteralPath (Join-Path $pStreet 'restore-me.txt') -PathType Leaf)

    $runtimeDir=Join-Path $hostStreet 'runtime';New-Item -ItemType Directory -Path $runtimeDir -Force|Out-Null;Write-Utf8 (Join-Path $runtimeDir 'active.lock') 'transient'
    $inv=Get-StreetPortableSyncInventory -Root $hostStreet -Scope street
    Test-Change 'runtime/PID/lock transient state is excluded' (@($inv.Entries|Where-Object{[string]$_.relativePath -match '(?i)runtime|\.lock$'}).Count -eq 0)

    $stateSource=Join-Path $hostStreet 'state.json';$stateDest=Join-Path $pStreet 'state.json'
    $rooted=Join-Path (Join-Path $hostStreet 'learning') 'documents';Write-Utf8 $stateSource (([pscustomobject]@{documentRoot=$rooted;counter=3}|ConvertTo-Json)+[Environment]::NewLine)
    Copy-StreetPortableSyncFileAtomic -SourceRoot $hostStreet -DestinationRoot $pStreet -RelativePath 'state.json'
    $stateObj=[System.IO.File]::ReadAllText($stateDest,[System.Text.Encoding]::UTF8)|ConvertFrom-Json
    Test-Change 'JSON state paths rebase to destination root' (([string]$stateObj.documentRoot).StartsWith([System.IO.Path]::GetFullPath($pStreet),[System.StringComparison]::OrdinalIgnoreCase))

    $baseline=Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOc
    $stateRow=@($baseline.entries|Where-Object{$_.scope -eq 'street' -and $_.relativePath -eq 'state.json'}|Select-Object -First 1)
    Test-Change 'sync baseline stores independent host/portable hashes' ($stateRow.Count -eq 1 -and -not[string]::IsNullOrWhiteSpace([string]$stateRow[0].hostSha256) -and -not[string]::IsNullOrWhiteSpace([string]$stateRow[0].portableSha256))

    $integrityPath=Join-Path $portable 'portable-integrity.json';$integrity=New-StreetPortableIntegrityInventory -Root $portable -OutputPath $integrityPath
    $mutableIncluded=@($integrity.files|Where-Object{[string]$_.relativePath -match '^(?i)(StreetAdvisoryData|OpenClawState)/'}).Count
    Test-Change 'immutable integrity excludes synchronized mutable state' ($mutableIncluded -eq 0 -and [string]$integrity.scope -eq 'immutable-runtime-payload')

    $platform=Get-StreetHostPlatform;$psExe=Get-StreetPowerShellExecutable
    Test-Change 'host adapter resolves current platform and PowerShell' ($platform -in @('windows','linux','macos') -and -not[string]::IsNullOrWhiteSpace($psExe)) ($platform+' | '+$psExe)
} catch {
    $script:Fail++;Write-Host ('[FAIL] v21 changes/errors retest exception :: '+$_.Exception.Message) -ForegroundColor Red
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ('='*88);Write-Host ('v21 CHANGES / ERRORS SUMMARY: PASS='+[string]$script:Pass+' | FAIL='+[string]$script:Fail);Write-Host ('='*88)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($script:Fail -gt 0){exit 1};exit 0
