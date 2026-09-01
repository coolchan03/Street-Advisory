[CmdletBinding()]
param(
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
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\AgentContextProfile.ps1')){
    $path=Join-Path $PackRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing Street-only loop component: '+$relative)};. $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string](Get-StreetAdvisoryLearnerProfile).AgentId}
$learnerName=if(Get-Command Get-StreetAdvisoryRoleDisplayName -CommandType Function -ErrorAction SilentlyContinue){[string](Get-StreetAdvisoryRoleDisplayName -Role street)}else{'Street'}
$WorkflowLock=$null
$runtimeInit=$null
if($RetrySeconds -le 0){$RetrySeconds=[int]$releaseProfile.LearningIdleSeconds};if($RetrySeconds -lt 5){$RetrySeconds=5}
if($MaxConsecutiveFailures -le 0){$MaxConsecutiveFailures=[int]$releaseProfile.LearningMaxConsecutiveFailures};if($MaxConsecutiveFailures -lt 1){$MaxConsecutiveFailures=3}
$expected=[string]$releaseProfile.CertificationModel
$configured=Get-StreetDirectOllamaModelForAgent -AgentId $StreetAgentId
if([string]$configured -ine $expected){throw ('Learner-only loop refuses a silent model switch. '+$learnerName+' uses '+$configured+'; v'+[string]$releaseProfile.Version+' requires '+$expected+'.')}
$stateBase=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
$learnerStateRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot -BasePath $stateBase}else{Join-Path $stateBase 'StreetAdvisoryAI'}
$root=Join-Path $learnerStateRoot 'street-solo';[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'Street-only state root');New-Item -ItemType Directory -Path $root -Force|Out-Null;[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'Street-only state root')
$statePath=Join-Path $root 'state.json';$stopPath=Join-Path $root 'STOP-STREET-SOLO.txt';$latestPath=Join-Path $root 'LATEST.txt';$lockPath=Join-Path $root 'controller.lock.json'
$webRoot=Join-Path $learnerStateRoot 'dashboard\web-research'
function New-State{
    $bank=@(Get-StreetMissionResearchQuestionBank);if($bank.Count -lt 1){throw 'Street mission research-question bank is empty.'}
    return [pscustomobject]@{schemaVersion=2;release=[string]$releaseProfile.Version;reportCount=0;nextResearchQuestion=[string]$bank[0];topicCursor=1;recentResearchQuestions=@();updatedAt=''}
}
function Read-State{
    if(-not(Test-Path -LiteralPath $statePath -PathType Leaf)){return (New-State)}
    try{$s=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Street-only state is corrupt and was left untouched: '+$statePath+' | '+$_.Exception.Message)}
    if($null -eq $s.PSObject.Properties['schemaVersion']){$s|Add-Member -NotePropertyName schemaVersion -NotePropertyValue 1 -Force}
    $loadedSchema=[int]$s.schemaVersion
    if($loadedSchema -gt 2){throw ('Street-only state schema '+[string]$s.schemaVersion+' is newer than this release supports (2). Refusing to mutate it.')}
    foreach($p in @('reportCount','nextResearchQuestion','updatedAt')){if($null -eq $s.PSObject.Properties[$p]){if($p -eq 'reportCount'){$s|Add-Member -NotePropertyName $p -NotePropertyValue 0 -Force}elseif($p -eq 'nextResearchQuestion'){$s|Add-Member -NotePropertyName $p -NotePropertyValue (New-State).nextResearchQuestion -Force}else{$s|Add-Member -NotePropertyName $p -NotePropertyValue '' -Force}}}
    if($null -eq $s.PSObject.Properties['topicCursor']){$s|Add-Member -NotePropertyName topicCursor -NotePropertyValue 0 -Force}
    if($null -eq $s.PSObject.Properties['recentResearchQuestions']){$s|Add-Member -NotePropertyName recentResearchQuestions -NotePropertyValue @() -Force}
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
function Advance-SoloQuestion($s,[string]$CurrentQuestion){
    $history=New-Object 'System.Collections.Generic.List[string]';foreach($q in @($s.recentResearchQuestions)){if(-not[string]::IsNullOrWhiteSpace([string]$q)){$history.Add(([string]$q).Trim())}};if(-not[string]::IsNullOrWhiteSpace($CurrentQuestion)){$history.Add($CurrentQuestion.Trim())};$s.recentResearchQuestions=@($history|Select-Object -Last 12)
    $next=Get-StreetDeterministicNextResearchQuestion -CurrentQuestion $CurrentQuestion -RecentQuestions @($s.recentResearchQuestions) -Cursor ([int]$s.topicCursor);$s.nextResearchQuestion=[string]$next.Question;$s.topicCursor=[int]$next.NextCursor;return [string]$s.nextResearchQuestion
}
$script:RunLogReady=$false
function Log([string]$Status,[string]$Text){$line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text;if($Status -eq 'FAIL'){Write-Host $line -ForegroundColor Red}elseif($Status -eq 'WARN'){Write-Host $line -ForegroundColor Yellow}else{Write-Host $line};if($script:RunLogReady){Add-StreetUtf8NoBomLine -Path $latestPath -Text $line}}

$lockRecord=$null;$state=$null;$failed=$false
try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode 'StreetOnlyWeb' -ControllerName 'Street Advisory Street-only web workflow'
    Initialize-StreetUtf8NoBomLog -Path $latestPath;$script:RunLogReady=$true
    $runtimeInit=Initialize-StreetWorkflowRuntime
    if($Compact){Write-Host ('='*72);Write-Host ' STREET-ONLY WEB LOOP';Write-Host ('='*72);Write-Host 'Only Street runs. Louis and Caine are not called. Use LR later if you want Louis to review a report.';Write-Host 'Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.';Write-Host ''}
    $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId 'louis' -ManagerAgentId 'caine';if(-not $sync.Success){throw 'Managed work-context synchronization failed.'}
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Log WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}
    $lockRecord=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Street Advisory Street-only web controller' -Mode 'StreetOnly'
    if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;Log WARN 'Cleared a stale Street-only stop request that existed before this controller started.'}
    $state=Read-State;if(-not [string]::IsNullOrWhiteSpace($StartingQuestion)){if(-not(Test-StreetMissionResearchQuestion -Question $StartingQuestion)){throw ('StartingQuestion must satisfy the active objective pack: '+[string](Get-StreetAdvisoryObjectivePack).DisplayName+'.')};$state.nextResearchQuestion=$StartingQuestion.Trim();Save-State $state}
    $failures=0
    do{
        if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;Log INFO 'Stop request detected; ending before the next Street report.';break}
        try{
            $sourceExhaustionSkips=0;$maxSourceExhaustionSkips=if($null -ne $releaseProfile.PSObject.Properties['WebSourceExhaustionTopicSkips']){[int]$releaseProfile.WebSourceExhaustionTopicSkips}else{2};if($maxSourceExhaustionSkips -lt 1){$maxSourceExhaustionSkips=1}
            while($true){
                $question=[string]$state.nextResearchQuestion;Log INFO ($learnerName+' report '+[string]([int]$state.reportCount+1)+' | '+$question)
                $pointerPath=Join-Path $root ('web-result-'+[Guid]::NewGuid().ToString('N').Substring(0,10)+'.json')
                $childArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),'-PackageRoot',$PackRoot,'-StreetAgentId',$StreetAgentId,'-ResearchQuestion',$question,'-SearchQuery',$question,'-ResultPointerPath',$pointerPath,'-ChildWorkflow','-NoPause')
                if($Compact){$childArgs+='-Compact'}
                & powershell.exe @childArgs
                $ec=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
                if($ec -eq 130){
                    $action='DASHBOARD';$detail='Web child stopped by operator.'
                    if(Test-Path -LiteralPath $pointerPath -PathType Leaf){try{$p=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot;$detail=[string]$p.stopReason;if($null -ne $p.PSObject.Properties['controlAction'] -and [string]$p.controlAction -in @('DASHBOARD','QUIT')){$action=[string]$p.controlAction}}catch{}}
                    throw (New-StreetControlException -Action $action -Message $detail)
                }
                if($ec -ne 0){
                    $detail='';if(Test-Path -LiteralPath $pointerPath -PathType Leaf){try{$p=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot;$detail=[string]$p.stopReason}catch{}}
                    if([string]::IsNullOrWhiteSpace($detail)){$detail='See '+(Join-Path $webRoot 'LATEST.txt')}
                    if($detail -match 'SOURCE_POOL_EXHAUSTED:'){
                        $sourceExhaustionSkips++;$nextQuestion=Advance-SoloQuestion $state $question;Save-State $state;Log WARN ('Fresh URL pool exhausted; rotated topic instead of repeating the same search. next='+$nextQuestion)
                        if($sourceExhaustionSkips -ge $maxSourceExhaustionSkips){throw ('Fresh-source exhaustion persisted across '+[string]$sourceExhaustionSkips+' Street-only topics. State advanced for the next retry. Last error: '+$detail)}
                        continue
                    }
                    throw ('Street web report failed with exit code '+[string]$ec+'. '+$detail)
                }
                $pointer=Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot -RequireSuccess
                break
            }
            $state.nextResearchQuestion=Advance-SoloQuestion $state $question
            $state.reportCount=[int]$state.reportCount+1;Save-State $state;$failures=0
            Log PASS ('Learner-only report '+[string]$state.reportCount+' committed. Next controller topic: '+[string]$state.nextResearchQuestion)
            if($Once){break}
        }catch{
            $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
            if($controlAction -in @('DASHBOARD','QUIT')){Log INFO ('User requested '+$controlAction+'. Preserved Street-only state will resume next time.');break}
            $failures++;Log FAIL ($_.Exception.Message+' | consecutiveFailures='+[string]$failures+'/'+[string]$MaxConsecutiveFailures)
            if($Once -or $failures -ge $MaxConsecutiveFailures){throw}
            Log WARN ('Street-only report failed safely; preserved state will retry after '+[string]$RetrySeconds+' seconds unless stopped.');Start-Sleep -Seconds $RetrySeconds
        }
    }while($true)
}catch{$failed=$true;if($script:RunLogReady){Log FAIL $_.Exception.Message}else{Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red}}
finally{if($null -ne $lockRecord){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $lockRecord};if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}}
if($failed){if(-not $NoPause){[void](Read-Host 'Press Enter to close')};exit 1}
if($null -ne $state){Log PASS ('Learner-only loop stopped cleanly. Reports='+[string]$state.reportCount+'.')}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
