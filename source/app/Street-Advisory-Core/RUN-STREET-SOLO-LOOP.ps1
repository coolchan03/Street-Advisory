[CmdletBinding()]
param(
    [ValidateSet('Web','Pdf')][string]$Mode='Web',
    [string]$StreetAgentId='',
    [string]$StartingQuestion='',
    [int]$RetrySeconds=0,
    [int]$MaxConsecutiveFailures=0,
    [switch]$Once,
    [switch]$Compact,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\ArtifactRecord.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\HostAdapter.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\AgentContextProfile.ps1','lib\RoleRunner.ps1','lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1')){
    $path=Join-Path $PackRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing Street-only loop component: '+$relative)};. $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string](Get-StreetAdvisoryLearnerProfile).AgentId}
$learnerName=if(Get-Command Get-StreetAdvisoryRoleDisplayName -CommandType Function -ErrorAction SilentlyContinue){[string](Get-StreetAdvisoryRoleDisplayName -Role street)}else{'Street'}
$WorkflowLock=$null
$runtimeInit=$null
if($RetrySeconds -le 0){$RetrySeconds=[int]$releaseProfile.LearningIdleSeconds};if($RetrySeconds -lt 5){$RetrySeconds=5}
if($MaxConsecutiveFailures -le 0){$MaxConsecutiveFailures=[int]$releaseProfile.LearningMaxConsecutiveFailures};if($MaxConsecutiveFailures -lt 1){$MaxConsecutiveFailures=3}
if(Get-Command Assert-StreetLearningAllowedForModelTier -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetLearningAllowedForModelTier -Activity 'The learner-only loop')}  # F137: no learning on the emergency model tier
$expected=[string]$releaseProfile.CertificationModel
$configured=Get-StreetDirectOllamaModelForAgent -AgentId $StreetAgentId
if([string]$configured -ine $expected){throw ('Learner-only loop refuses a silent model switch. '+$learnerName+' uses '+$configured+'; v'+[string]$releaseProfile.Version+' requires '+$expected+'.')}
$homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
$learnerStateRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$homeRoot}
$root=Join-Path $learnerStateRoot 'street-solo';[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'Street-only state root');New-Item -ItemType Directory -Path $root -Force|Out-Null;[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'Street-only state root')
$statePath=Join-Path $root 'state.json';$stopPath=Join-Path $root 'STOP-STREET-SOLO.txt';$latestPath=Get-StreetOperatorLogPath;[void](Ensure-StreetOperatorLogSession -Workflow ('Learner-only '+$Mode));$lockPath=Join-Path $root 'controller.lock.json'
$webRoot=Join-Path $learnerStateRoot 'dashboard\web-research'
$knowledgeRecordsRoot=Join-Path $learnerStateRoot 'learning\knowledge\records'
function New-State{
    $bank=@(Get-StreetMissionResearchQuestionBank);if($bank.Count -lt 1){throw 'Street mission research-question bank is empty.'}
    $seed=Select-StreetCuriositySeedQuestion -SelectionMode Random
    return [pscustomobject]@{schemaVersion=2;release=[string]$releaseProfile.Version;reportCount=0;nextResearchQuestion=[string]$seed.Question;topicCursor=[int]$seed.NextCursor;recentResearchQuestions=@();sourceLimitedResearchQuestions=@();lastResearchQuestionSelectionMode='seed-bootstrap';updatedAt=''}
}
function Read-State{
    if(-not(Test-Path -LiteralPath $statePath -PathType Leaf)){return (New-State)}
    try{$s=Read-StreetJsonBounded -Path $statePath -MaximumBytes 4194304 -Description 'Street-only loop state'}catch{throw ('Street-only state is corrupt and was left untouched: '+$statePath+' | '+$_.Exception.Message)}
    if($null -eq $s.PSObject.Properties['schemaVersion']){$s|Add-Member -NotePropertyName schemaVersion -NotePropertyValue 1 -Force}
    $loadedSchema=[int]$s.schemaVersion
    if($loadedSchema -gt 2){throw ('Street-only state schema '+[string]$s.schemaVersion+' is newer than this release supports (2). Refusing to mutate it.')}
    foreach($p in @('reportCount','nextResearchQuestion','updatedAt')){if($null -eq $s.PSObject.Properties[$p]){if($p -eq 'reportCount'){$s|Add-Member -NotePropertyName $p -NotePropertyValue 0 -Force}elseif($p -eq 'nextResearchQuestion'){$s|Add-Member -NotePropertyName $p -NotePropertyValue (New-State).nextResearchQuestion -Force}else{$s|Add-Member -NotePropertyName $p -NotePropertyValue '' -Force}}}
    if($null -eq $s.PSObject.Properties['topicCursor']){$s|Add-Member -NotePropertyName topicCursor -NotePropertyValue 0 -Force}
    if($null -eq $s.PSObject.Properties['recentResearchQuestions']){$s|Add-Member -NotePropertyName recentResearchQuestions -NotePropertyValue @() -Force}
    if($null -eq $s.PSObject.Properties['sourceLimitedResearchQuestions']){$s|Add-Member -NotePropertyName sourceLimitedResearchQuestions -NotePropertyValue @() -Force}
    if($null -eq $s.PSObject.Properties['lastResearchQuestionSelectionMode']){$s|Add-Member -NotePropertyName lastResearchQuestionSelectionMode -NotePropertyValue '' -Force}
    if(-not(Test-StreetMissionResearchQuestion -Question ([string]$s.nextResearchQuestion))){$s.nextResearchQuestion=(New-State).nextResearchQuestion}
    if($loadedSchema -lt 2 -and [int]$s.reportCount -gt 0){
        $oldQuestion=[string]$s.nextResearchQuestion
        $s.recentResearchQuestions=@($oldQuestion)
        $migrated=Get-StreetDeterministicNextResearchQuestion -CurrentQuestion $oldQuestion -RecentQuestions @($oldQuestion) -Cursor ([int]$s.topicCursor)
        $s.nextResearchQuestion=[string]$migrated.Question;$s.topicCursor=[int]$migrated.NextCursor
    }elseif($loadedSchema -ge 2){
        $valid=New-Object 'System.Collections.Generic.List[string]';foreach($q in @($s.recentResearchQuestions)){if(Test-StreetMissionResearchQuestion -Question ([string]$q)){$valid.Add(([string]$q).Trim())}};$s.recentResearchQuestions=@($valid|Select-Object -Last 12)
    }
    $s.schemaVersion=2
    return $s
}
function Save-State($s){$s.updatedAt=(Get-Date).ToString('o');$s.release=[string]$releaseProfile.Version;Write-StreetJsonAtomic -Path $statePath -Object $s -Depth 6 -BackupPath ($statePath+'.bak')}
function Get-ActiveSoloSourceLimited($s){
    if($null -eq $s.PSObject.Properties['sourceLimitedResearchQuestions']){$s|Add-Member -NotePropertyName sourceLimitedResearchQuestions -NotePropertyValue @() -Force}
    if($null -eq $s.PSObject.Properties['lastResearchQuestionSelectionMode']){$s|Add-Member -NotePropertyName lastResearchQuestionSelectionMode -NotePropertyValue '' -Force}
    $now=[DateTimeOffset]::Now;$active=New-Object 'System.Collections.Generic.List[object]'
    foreach($entry in @($s.sourceLimitedResearchQuestions)){$q=[string]$entry.question;$u=[DateTimeOffset]::MinValue;if([string]::IsNullOrWhiteSpace($q)){continue};if([DateTimeOffset]::TryParse([string]$entry.until,[ref]$u) -and $u -gt $now){$active.Add([pscustomobject]@{question=$q;until=$u.ToString('o')})}}
    $s.sourceLimitedResearchQuestions=@($active|Select-Object -Last 12);return @($s.sourceLimitedResearchQuestions|ForEach-Object{[string]$_.question})
}
function Add-SoloSourceLimited($s,[string]$Question){
    [void](Get-ActiveSoloSourceLimited $s);$hours=if($null -ne $releaseProfile.PSObject.Properties['WebSourceLimitedCooldownHours']){[int]$releaseProfile.WebSourceLimitedCooldownHours}else{24};if($hours -lt 1){$hours=24}
    $s.sourceLimitedResearchQuestions=@($s.sourceLimitedResearchQuestions|Where-Object{[string]$_.question -ine $Question})+@([pscustomobject]@{question=$Question.Trim();until=(Get-Date).AddHours($hours).ToString('o')})
}
function Advance-SoloQuestion($s,[string]$CurrentQuestion,[switch]$SkipCuriosity){
    $history=New-Object 'System.Collections.Generic.List[string]';foreach($q in @($s.recentResearchQuestions)){if(-not[string]::IsNullOrWhiteSpace([string]$q)){$history.Add(([string]$q).Trim())}};if(-not[string]::IsNullOrWhiteSpace($CurrentQuestion)){$history.Add($CurrentQuestion.Trim())};$s.recentResearchQuestions=@($history|Select-Object -Last 12)
    $limited=@(Get-ActiveSoloSourceLimited $s)
    if($SkipCuriosity){
        try{$seed=Select-StreetCuriositySeedQuestion -RecentQuestions @($s.recentResearchQuestions) -SourceLimitedQuestions @($limited) -SelectionMode Random;$s.nextResearchQuestion=[string]$seed.Question;$s.topicCursor=[int]$seed.NextCursor;$s.lastResearchQuestionSelectionMode='seed-source-recovery';return [string]$s.nextResearchQuestion}catch{}
    }else{
        $mode=Get-StreetLearningQuestionSelectionMode
        if($mode -eq 'followup'){
            $curiosity=Get-StreetCuriosityNextResearchQuestion -StreetAgentId $StreetAgentId -KnowledgeRecordsRoot $knowledgeRecordsRoot -RecentQuestions @($s.recentResearchQuestions) -SourceLimitedQuestions @($limited)
            if([bool]$curiosity.Success){$s.nextResearchQuestion=[string]$curiosity.Question;$s.lastResearchQuestionSelectionMode='followup';return [string]$s.nextResearchQuestion}
            $mode='seed'
        }
        try{$selectionMode=if($mode -eq 'underexplored'){'Underexplored'}else{'Random'};$seed=Select-StreetCuriositySeedQuestion -RecentQuestions @($s.recentResearchQuestions) -SourceLimitedQuestions @($limited) -SelectionMode $selectionMode;$s.nextResearchQuestion=[string]$seed.Question;$s.topicCursor=[int]$seed.NextCursor;$s.lastResearchQuestionSelectionMode=$mode;return [string]$s.nextResearchQuestion}catch{}
    }
    $next=Get-StreetDeterministicNextResearchQuestion -CurrentQuestion $CurrentQuestion -RecentQuestions (@($s.recentResearchQuestions)+@($limited)) -Cursor ([int]$s.topicCursor);$s.nextResearchQuestion=[string]$next.Question;$s.topicCursor=[int]$next.NextCursor;$s.lastResearchQuestionSelectionMode='deterministic-recovery';return [string]$s.nextResearchQuestion
}

$script:RunLogReady=$false
function Log([string]$Status,[string]$Text){$line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text;if($script:RunLogReady){try{[void](Write-StreetOperatorLog -Component $(if($Mode -eq 'Pdf'){'PDF'}else{'WEB'}) -Status $Status -Text $Text)}catch{}};$color=if($Status -eq 'FAIL'){'Red'}elseif($Status -eq 'WARN'){'Yellow'}else{''};[void](Write-StreetConsoleBestEffort -Text $line -ForegroundColor $color)}

function Sync-StreetSoloContextWithRecovery {
    param([AllowEmptyString()][string]$StopFile='',[string]$ContextLabel='learner-only workflow')
    $cleanupAttempt=0
    while($true){
        $cleanupAttempt++
        $sync=$null;$detail='';$recovery=$null
        try{
            $recovery=Invoke-StreetOpenClawCleanupRecovery -AttemptCount $cleanupAttempt
            if([string]$recovery.State -ne 'RECOVERED' -and [int]$recovery.PendingCount -gt 0){
                $detail=[string]$recovery.Detail
            }else{
                $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId 'louis' -ManagerAgentId 'caine'
                if($null -ne $sync -and [bool]$sync.Success){return $sync}
                if($null -ne $sync -and $null -ne $sync.EfficiencyPolicy){$detail=[string]$sync.EfficiencyPolicy.Detail}else{$detail='Managed work-context synchronization returned no usable result.'}
            }
        }catch{$detail=[string]$_.Exception.Message}
        if(-not(Test-StreetTransientHostRuntimeMessage -Message $detail)){throw ('Managed work-context synchronization failed before '+$ContextLabel+'. '+$detail)}
        $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $cleanupAttempt
        $retrySeconds=if($null -ne $recovery -and [int]$recovery.NextRetrySeconds -gt 0){[int]$recovery.NextRetrySeconds}else{[int]$policy.NextRetrySeconds}
        $phase=if($null -ne $recovery){[string]$recovery.Phase}else{[string]$policy.Phase}
        $shouldLog=if($null -ne $recovery){[bool]$recovery.ShouldLog}else{[bool]$policy.ShouldLog}
        if($shouldLog){
            if($phase -eq 'DEGRADED'){Log WARN ('OpenClaw cleanup remains blocked after bounded escalation for '+$ContextLabel+'; staying alive in degraded recovery and retrying in '+[string]$retrySeconds+' seconds without incrementing consecutiveFailures. '+$detail)}
            else{Log WARN ('OpenClaw cleanup/runtime recovery attempt '+[string]$cleanupAttempt+' phase='+$phase+' for '+$ContextLabel+'; retrying in '+[string]$retrySeconds+' seconds without incrementing consecutiveFailures. '+$detail)}
        }
        if(-not [string]::IsNullOrWhiteSpace($StopFile) -and (Test-Path -LiteralPath $StopFile -PathType Leaf)){Remove-Item -LiteralPath $StopFile -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message ('Stop requested during OpenClaw cleanup/runtime recovery for '+$ContextLabel+'.'))}
        $ticks=[Math]::Max(1,$retrySeconds*4)
        for($i=0;$i -lt $ticks;$i++){
            $action=Read-StreetConsoleControlHotkey
            if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator left OpenClaw cleanup recovery for '+$ContextLabel+'.'))}
            if(-not [string]::IsNullOrWhiteSpace($StopFile) -and (Test-Path -LiteralPath $StopFile -PathType Leaf)){Remove-Item -LiteralPath $StopFile -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message ('Stop requested during OpenClaw cleanup/runtime recovery for '+$ContextLabel+'.'))}
            Start-Sleep -Milliseconds 250
        }
    }
}

function Remove-StaleSoloResultPointers{
    # Per-report web-result-*.json pointers are single-use; prune old ones so a 24h+ run does not accumulate thousands of files.
    try{$cutoff=(Get-Date).AddHours(-6);foreach($f in @(Get-ChildItem -LiteralPath $root -Filter 'web-result-*.json' -File -ErrorAction SilentlyContinue)){if($f.LastWriteTime -lt $cutoff){Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue}}}catch{}
}
$soloCooldownBase=if($null -ne $releaseProfile.PSObject.Properties['LearningFailureCooldownBaseSeconds']){[int]$releaseProfile.LearningFailureCooldownBaseSeconds}else{300};if($soloCooldownBase -lt 30){$soloCooldownBase=30}
$soloCooldownMax=if($null -ne $releaseProfile.PSObject.Properties['LearningFailureCooldownMaxSeconds']){[int]$releaseProfile.LearningFailureCooldownMaxSeconds}else{3600};if($soloCooldownMax -lt $soloCooldownBase){$soloCooldownMax=$soloCooldownBase}
$soloMaxCooldownRounds=if($null -ne $releaseProfile.PSObject.Properties['LearningMaxFailureCooldownRounds']){[int]$releaseProfile.LearningMaxFailureCooldownRounds}else{24};if($soloMaxCooldownRounds -lt 0){$soloMaxCooldownRounds=0}
$soloCooldownRound=0
$lockRecord=$null;$state=$null;$failed=$false

if($Mode -eq 'Pdf'){
    $pdfLearningLock=$null
    try{
        $WorkflowLock=Enter-StreetWorkflowLock -Mode 'StreetOnlyPdf' -ControllerName 'Street Advisory learner-only PDF workflow'
        $script:RunLogReady=$true
        $runtimeInit=Initialize-StreetWorkflowRuntime
        if($Compact){foreach($consoleLine in @(('='*72),' LEARNER-ONLY PDF LOOP',('='*72),'Street studies untouched PDF sections and checkpoints them as awaiting Louis. No Louis/Caine turn and no accepted-knowledge promotion occurs in this mode.','The normal PDF/managed workflow later reuses each Street checkpoint and begins with Louis.','Live controls: R restart current task | Z stop + dashboard | Q stop + quit.','')){[void](Write-StreetConsoleBestEffort -Text $consoleLine)}}
        $managerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId 'caine'
        if([string]::IsNullOrWhiteSpace([string]$managerWorkspace)){throw 'Could not resolve Caine workspace for the shared learner PDF dropbox.'}
        [void](Assert-StreetNoReparsePointAncestors -Path $managerWorkspace -Description 'Caine workspace')
        $caineDropbox=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $managerWorkspace -LearnerProfile (Get-StreetAdvisoryLearnerProfile)
        $pdfPaths=Get-StreetLearningPaths -DocumentDropPath $caineDropbox
        $sync=Sync-StreetSoloContextWithRecovery -StopFile $pdfPaths.StopFile -ContextLabel 'learner-only PDF study'
        $contract=Test-StreetLearningOrchestrationContract -PackRoot $PackRoot
        if(-not $contract.Success){throw $contract.Detail}
        $pdfLearningLock=Enter-StreetLearningLock -Paths $pdfPaths -Mode 'StreetOnlyPdf'
        if(Test-Path -LiteralPath $pdfPaths.StopFile -PathType Leaf){Remove-Item -LiteralPath $pdfPaths.StopFile -Force -ErrorAction SilentlyContinue;Log WARN 'Cleared a stale managed-learning stop request before learner-only PDF study.'}
        $pdfState=Read-StreetLearningState -Paths $pdfPaths -ReleaseVersion ([string]$releaseProfile.Version)
        $failures=0;$pdfHostRecoveryAttempt=0
        do{
            if(Test-Path -LiteralPath $pdfPaths.StopFile -PathType Leaf){Remove-Item -LiteralPath $pdfPaths.StopFile -Force -ErrorAction SilentlyContinue;Log INFO 'Stop request detected; ending learner-only PDF loop with checkpoints preserved.';break}
            try{
                [void](Add-StreetIncomingDocuments -Paths $pdfPaths -State $pdfState -PackRoot $PackRoot -ManagerAgentId $StreetAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds) -MaxSectionPages ([int]$releaseProfile.MaxStudySectionPages) -MaxSectionTextChars ([int]$releaseProfile.MaxStudySourceChars))
                $nextPdf=Get-NextStreetPendingSection -State $pdfState -LearnerOnly
                if($null -eq $nextPdf){
                    Save-StreetLearningState -Paths $pdfPaths -State $pdfState -ReleaseVersion ([string]$releaseProfile.Version)
                    Log INFO 'No untouched PDF section is ready for Street. Sections already awaiting Louis were left untouched.'
                    if($Once){break}
                    Start-Sleep -Seconds $RetrySeconds
                    continue
                }
                $result=Invoke-StreetSectionStudy -Paths $pdfPaths -State $pdfState -Document $nextPdf.Document -Section $nextPdf.Section -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId 'louis' -ManagerAgentId 'caine' -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds) -MaxSectionTextChars ([int]$releaseProfile.MaxStudySourceChars) -LearnerOnly
                Save-StreetLearningState -Paths $pdfPaths -State $pdfState -ReleaseVersion ([string]$releaseProfile.Version)
                $failures=0;$pdfHostRecoveryAttempt=0
                Log PASS ('Learner-only PDF checkpoint committed: '+[string]$nextPdf.Section.title+' | status='+[string]$nextPdf.Section.status+'.')
                if($Once){break}
            }catch{
                $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
                if($controlAction -in @('DASHBOARD','QUIT','PAUSE')){Log INFO ('User requested '+$controlAction+'. PDF checkpoints remain preserved.');break}
                if(Test-StreetTransientResourcePressureMessage -Message ([string]$_.Exception.Message)){
                    Log WARN ('Resource pressure paused the learner-only PDF cycle without incrementing consecutiveFailures; checkpoints remain preserved and the loop will retry in '+[string]$RetrySeconds+' seconds.')
                    if($Once){throw}
                    Start-Sleep -Seconds $RetrySeconds
                    continue
                }
                if(Test-StreetTransientHostRuntimeMessage -Message ([string]$_.Exception.Message)){
                    $pdfHostRecoveryAttempt++
                    $recovery=Invoke-StreetOpenClawCleanupRecovery -AttemptCount $pdfHostRecoveryAttempt
                    $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $pdfHostRecoveryAttempt
                    $hostRetrySeconds=if([int]$recovery.NextRetrySeconds -gt 0){[int]$recovery.NextRetrySeconds}else{[int]$policy.NextRetrySeconds}
                    if([bool]$recovery.ShouldLog){Log WARN ('Transient OpenClaw/Windows host condition paused the learner-only PDF cycle without incrementing consecutiveFailures; cleanup phase='+[string]$recovery.Phase+'; retryInSeconds='+[string]$hostRetrySeconds+'. '+[string]$_.Exception.Message)}
                    if($Once){throw}
                    $ticks=[Math]::Max(1,$hostRetrySeconds*4);for($i=0;$i -lt $ticks;$i++){
                        $action=Read-StreetConsoleControlHotkey;if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator left PDF cleanup recovery.'))}
                        if(Test-Path -LiteralPath $pdfPaths.StopFile -PathType Leaf){Remove-Item -LiteralPath $pdfPaths.StopFile -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message 'Stop requested during PDF cleanup recovery.')}
                        Start-Sleep -Milliseconds 250
                    }
                    continue
                }
                $pdfHostRecoveryAttempt=0
                $failures++;Log FAIL ($_.Exception.Message+' | consecutiveFailures='+[string]$failures+'/'+[string]$MaxConsecutiveFailures)
                if($Once -or $failures -ge $MaxConsecutiveFailures){throw}
                Log WARN ('Learner-only PDF cycle failed safely; retrying in '+[string]$RetrySeconds+' seconds unless stopped.');Start-Sleep -Seconds $RetrySeconds
            }
        }while($true)
        Log PASS 'Learner-only PDF loop stopped cleanly; no section was promoted without Louis.'
    }catch{$failed=$true;if($script:RunLogReady){Log FAIL $_.Exception.Message}else{[void](Write-StreetConsoleBestEffort -Text ('[FAIL] '+$_.Exception.Message) -ForegroundColor 'Red')}}
    finally{if($null -ne $pdfLearningLock){Exit-StreetLearningLock -Paths $pdfPaths -LockRecord $pdfLearningLock};if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}}
    if($failed){if(-not $NoPause){[void](Read-Host 'Press Enter to close')};exit 1}
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 0
}

try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode 'StreetOnlyWeb' -ControllerName 'Street Advisory Street-only web workflow'
    [void](Ensure-StreetOperatorLogSession -Workflow 'Learner-only Web');$script:RunLogReady=$true
    $runtimeInit=Initialize-StreetWorkflowRuntime
    if($Compact){foreach($consoleLine in @(('='*72),' STREET-ONLY WEB LOOP',('='*72),'Only Street runs. Louis and Caine are not called. Every successful report is added to the review backlog for LR/LO and later Caine finalization.','Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.','')){[void](Write-StreetConsoleBestEffort -Text $consoleLine)}}
    $sync=Sync-StreetSoloContextWithRecovery -StopFile $stopPath -ContextLabel 'learner-only Web loop'
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Log WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}
    $lockRecord=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Street Advisory Street-only web controller' -Mode 'StreetOnly'
    if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;Log WARN 'Cleared a stale Street-only stop request that existed before this controller started.'}
    $state=Read-State;if(-not [string]::IsNullOrWhiteSpace($StartingQuestion)){if(-not(Test-StreetMissionResearchQuestion -Question $StartingQuestion)){throw ('StartingQuestion must satisfy the active objective pack: '+[string](Get-StreetAdvisoryObjectivePack).DisplayName+'.')};$state.nextResearchQuestion=$StartingQuestion.Trim();Save-State $state}
    $failures=0;$webHostRecoveryAttempt=0
    do{
        if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;Log INFO 'Stop request detected; ending before the next Street report.';break}
        try{
            $sourceExhaustionSkips=0;$sourceLimitedNoFresh=$false;$semanticRejectedNoAcceptance=$false;$providerCooldownNoReport=$false;$maxSourceExhaustionSkips=if($null -ne $releaseProfile.PSObject.Properties['WebSourceExhaustionTopicSkips']){[int]$releaseProfile.WebSourceExhaustionTopicSkips}else{2};if($maxSourceExhaustionSkips -lt 1){$maxSourceExhaustionSkips=1}
            while($true){
                $question=[string]$state.nextResearchQuestion;Log INFO ($learnerName+' report '+[string]([int]$state.reportCount+1)+' | '+$question)
                Remove-StaleSoloResultPointers
                $pointerPath=Join-Path $root ('web-result-'+[Guid]::NewGuid().ToString('N').Substring(0,10)+'.json')
                $childArgs=@('-PackageRoot',$PackRoot,'-StreetAgentId',$StreetAgentId,'-ResearchQuestion',$question,'-SearchQuery',$question,'-ResultPointerPath',$pointerPath,'-ChildWorkflow','-QueueForReviewBacklog','-NoPause')
                if($Compact){$childArgs+='-Compact'}
                $ec=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1') -Arguments $childArgs
                if($ec -eq 130){
                    $action='DASHBOARD';$detail='Web child stopped by operator.'
                    if(Test-Path -LiteralPath $pointerPath -PathType Leaf){try{$p=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot;$detail=[string]$p.stopReason;if($null -ne $p.PSObject.Properties['controlAction'] -and [string]$p.controlAction -in @('DASHBOARD','QUIT','PAUSE')){$action=[string]$p.controlAction}}catch{}}
                    throw (New-StreetControlException -Action $action -Message $detail)
                }
                if($ec -ne 0){
                    $detail='';$outcomeClass='';if(Test-Path -LiteralPath $pointerPath -PathType Leaf){try{$p=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot;$detail=[string]$p.stopReason;$outcomeClass=[string]$p.outcomeClass}catch{}}
                    if([string]::IsNullOrWhiteSpace($detail)){$detail='See primary log '+$latestPath}
                    if($outcomeClass -eq 'PROVIDER_COOLDOWN' -or $ec -eq 6 -or $detail -match '^SEARCH_PROVIDER_COOLDOWN:'){
                        $retryAt=Get-StreetProviderCooldownRetryAtUtc -Detail $detail
                        $waitSeconds=if($null -ne $retryAt){Get-StreetProviderCooldownWaitSeconds -CooldownUntilUtc $retryAt.ToString('o') -MaxSeconds 1800}else{[Math]::Max(5,$RetrySeconds)}
                        $failures=0;$webHostRecoveryAttempt=0
                        Log INFO ('PROVIDER_COOLDOWN wait: preserving current question until retryAtUtc='+$(if($null -ne $retryAt){$retryAt.ToString('o')}else{'unknown'})+'; waitSeconds='+[string]$waitSeconds+'.')
                        if($Once){$providerCooldownNoReport=$true;break}
                        $ticks=[Math]::Max(1,$waitSeconds*4);for($i=0;$i -lt $ticks;$i++){
                            $action=Read-StreetConsoleControlHotkey;if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator interrupted provider cooldown wait.'))}
                            if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message 'Stop requested during provider cooldown wait.')}
                            Start-Sleep -Milliseconds 250
                        }
                        continue
                    }
                    if($outcomeClass -eq 'SEMANTIC_REJECTED' -or $ec -eq 5 -or $detail -match '^SEMANTIC_REJECTED:'){
                        $nextQuestion=Advance-SoloQuestion $state $question -SkipCuriosity;Save-State $state;$failures=0;$webHostRecoveryAttempt=0;$semanticRejectedNoAcceptance=$true
                        Log WARN ('Semantic rejection preserved but not promoted; rotated topic without consuming the failure budget. next='+$nextQuestion)
                        break
                    }
                    if($detail -match 'SOURCE_POOL_EXHAUSTED:'){
                        $sourceExhaustionSkips++;Add-SoloSourceLimited $state $question;Log INFO ('Selecting replacement question after source exhaustion. exhaustedTopic='+$question);$nextQuestion=Advance-SoloQuestion $state $question -SkipCuriosity;Save-State $state;Log INFO ('Replacement question selected: '+$nextQuestion);Log WARN ('Fresh URL pool exhausted; rotated topic instead of repeating the same search. next='+$nextQuestion)
                        if($sourceExhaustionSkips -ge $maxSourceExhaustionSkips){$sourceLimitedNoFresh=$true;Log INFO ('SOURCE_LIMITED_NO_FRESH_EVIDENCE: no report was forced from exhausted fresh-source topics; state advanced to '+$nextQuestion+'.');break}
                        continue
                    }
                    throw ('Street web report failed with exit code '+[string]$ec+'. '+$detail)
                }
                $pointer=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot -RequireSuccess
                break
            }
            if($providerCooldownNoReport){$failures=0;$webHostRecoveryAttempt=0;Save-State $state;if($Once){break};continue}
            if($sourceLimitedNoFresh){$failures=0;$webHostRecoveryAttempt=0;Save-State $state;if($Once){break};Log INFO ('Source-limited cooldown complete path armed; next search in '+[string]$RetrySeconds+' seconds. Press Z for dashboard or Q to quit.');$ticks=[Math]::Max(1,$RetrySeconds*4);for($i=0;$i -lt $ticks;$i++){$action=Read-StreetConsoleControlHotkey;if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator interrupted source-limited cooldown.'))};Start-Sleep -Milliseconds 250};continue}
            if($semanticRejectedNoAcceptance){$failures=0;$webHostRecoveryAttempt=0;Save-State $state;if($Once){break};Start-Sleep -Seconds $RetrySeconds;continue}
            $state.nextResearchQuestion=Advance-SoloQuestion $state $question
            $state.reportCount=[int]$state.reportCount+1;Save-State $state;$failures=0;$webHostRecoveryAttempt=0;$soloCooldownRound=0
            Log PASS ('Learner-only report '+[string]$state.reportCount+' committed. Next controller topic: '+[string]$state.nextResearchQuestion)
            if($Once){break}
        }catch{
            $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
            if($controlAction -in @('DASHBOARD','QUIT','PAUSE')){Log INFO ('User requested '+$controlAction+'. Preserved Street-only state will resume next time.');break}
            if(Test-StreetTransientResourcePressureMessage -Message ([string]$_.Exception.Message)){
                Log WARN ('Resource pressure paused the Street-only web loop without incrementing consecutiveFailures; state remains preserved and the loop will retry in '+[string]$RetrySeconds+' seconds.')
                if($Once){throw}
                Start-Sleep -Seconds $RetrySeconds
                continue
            }
            if(Test-StreetTransientHostRuntimeMessage -Message ([string]$_.Exception.Message)){
                $webHostRecoveryAttempt++
                $recovery=Invoke-StreetOpenClawCleanupRecovery -AttemptCount $webHostRecoveryAttempt
                $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $webHostRecoveryAttempt
                $hostRetrySeconds=if([int]$recovery.NextRetrySeconds -gt 0){[int]$recovery.NextRetrySeconds}else{[int]$policy.NextRetrySeconds}
                if([bool]$recovery.ShouldLog){Log WARN ('Transient OpenClaw/Windows host condition paused the Street-only web loop without incrementing consecutiveFailures; cleanup phase='+[string]$recovery.Phase+'; retryInSeconds='+[string]$hostRetrySeconds+'. '+[string]$_.Exception.Message)}
                if($Once){throw}
                $ticks=[Math]::Max(1,$hostRetrySeconds*4);for($i=0;$i -lt $ticks;$i++){
                    $action=Read-StreetConsoleControlHotkey;if($action -in @('DASHBOARD','QUIT','PAUSE')){throw (New-StreetControlException -Action $action -Message ('STREET_CONTROL_'+$action+': operator left Web cleanup recovery.'))}
                    if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;throw (New-StreetControlException -Action 'DASHBOARD' -Message 'Stop requested during Web cleanup recovery.')}
                    Start-Sleep -Milliseconds 250
                }
                continue
            }
            $webHostRecoveryAttempt=0
            $failures++;Log FAIL ($_.Exception.Message+' | consecutiveFailures='+[string]$failures+'/'+[string]$MaxConsecutiveFailures)
            if($Once){throw}
            if($failures -ge $MaxConsecutiveFailures){
                if($soloCooldownRound -ge $soloMaxCooldownRounds){throw}
                $soloCooldownRound++;$cooldownSeconds=[int][Math]::Min([double]$soloCooldownMax,[double]$soloCooldownBase*[Math]::Pow(2,[Math]::Min(10,$soloCooldownRound-1)));$failures=0
                Log WARN ('FAILURE_COOLDOWN round='+[string]$soloCooldownRound+'/'+[string]$soloMaxCooldownRounds+': '+[string]$MaxConsecutiveFailures+' consecutive failures; state preserved; staying alive and retrying after '+[string]$cooldownSeconds+' seconds. A committed report resets this escalation.')
                $cooldownStopped=$false;$ticks=[Math]::Max(1,$cooldownSeconds*4);for($i=0;$i -lt $ticks;$i++){
                    $action=Read-StreetConsoleControlHotkey;if($action -in @('DASHBOARD','QUIT','PAUSE')){$cooldownStopped=$true;break}
                    if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;$cooldownStopped=$true;break}
                    Start-Sleep -Milliseconds 250
                }
                if($cooldownStopped){Log INFO 'Operator stop received during failure cooldown; Street-only state is preserved.';break}
                continue
            }
            Log WARN ('Street-only report failed safely; preserved state will retry after '+[string]$RetrySeconds+' seconds unless stopped.');Start-Sleep -Seconds $RetrySeconds
        }
    }while($true)
}catch{$failed=$true;if($script:RunLogReady){Log FAIL $_.Exception.Message}else{[void](Write-StreetConsoleBestEffort -Text ('[FAIL] '+$_.Exception.Message) -ForegroundColor 'Red')}}
finally{if($null -ne $lockRecord){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $lockRecord};if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}}
if($failed){if(-not $NoPause){[void](Read-Host 'Press Enter to close')};exit 1}
if($null -ne $state){Log PASS ('Learner-only loop stopped cleanly. Reports='+[string]$state.reportCount+'.')}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
