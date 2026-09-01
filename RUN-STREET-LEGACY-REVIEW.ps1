[CmdletBinding()]
param(
    [ValidateSet('LouisOnly','CaineOnly','Louis3Caine1')][string]$Mode='Louis3Caine1',
    [string]$StreetAgentId='',
    [string]$LouisAgentId='louis',
    [string]$ManagerAgentId='caine',
    [int]$IdleSeconds=0,
    [int]$MaxConsecutiveFailures=0,
    [switch]$Once,
    [switch]$Compact,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\LegacyKnowledge.ps1','lib\LegacyReview.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing legacy-review component: '+$relative)}
    . $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
$activeLearner=Get-StreetAdvisoryLearnerProfile
if(-not(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $activeLearner)){throw 'Legacy archive review is intentionally disabled while a replacement learner is active. The historical Street archive remains preserved and becomes available again after rollback to Street.'}
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string]$activeLearner.AgentId}
$WorkflowLock=$null
$runtimeInit=$null
if($IdleSeconds -le 0){$IdleSeconds=[int]$releaseProfile.LearningIdleSeconds};if($IdleSeconds -lt 5){$IdleSeconds=5}
if($MaxConsecutiveFailures -le 0){$MaxConsecutiveFailures=[int]$releaseProfile.LearningMaxConsecutiveFailures};if($MaxConsecutiveFailures -lt 1){$MaxConsecutiveFailures=3}
$expected=[string]$releaseProfile.CertificationModel
$requiredAgents=if($Mode -eq 'LouisOnly'){@($LouisAgentId)}elseif($Mode -eq 'CaineOnly'){@($ManagerAgentId)}else{@($LouisAgentId,$ManagerAgentId)}
foreach($agentId in @($requiredAgents)){
    $configured=Get-StreetDirectOllamaModelForAgent -AgentId $agentId
    if([string]$configured -ine $expected){throw ('Legacy review refuses a silent model switch. '+$agentId+' uses '+$configured+'; v'+[string]$releaseProfile.Version+' requires '+$expected+'.')}
}
$StreetWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId $StreetAgentId
if([string]::IsNullOrWhiteSpace([string]$StreetWorkspace)){throw ('Could not resolve Street workspace for agent '+$StreetAgentId+'.')}
[void](Assert-StreetNoReparsePointAncestors -Path $StreetWorkspace -Description 'Street workspace')
$paths=Get-StreetLegacyReviewPaths -StreetWorkspace $StreetWorkspace
foreach($legacyFolder in @($paths.Root,$paths.Runs)){[void](Assert-StreetNoReparsePointAncestors -Path $legacyFolder -AllowMissingLeaf -Description 'legacy-review state folder');New-Item -ItemType Directory -Path $legacyFolder -Force|Out-Null;[void](Assert-StreetNoReparsePointAncestors -Path $legacyFolder -Description 'legacy-review state folder')}
$lockPath=Join-Path $paths.Root 'controller.lock.json'
$lockRecord=$null
$state=$null
$runPath=Join-Path $paths.Runs ('Legacy-Review-'+$Mode+'-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.txt')
$script:RunLogReady=$false

function Log([string]$Status,[string]$Text){
    $line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text
    if($Compact){if($Status -eq 'FAIL'){Write-Host $line -ForegroundColor Red}elseif($Status -eq 'WARN'){Write-Host $line -ForegroundColor Yellow}else{Write-Host $line}}
    else{Write-Host $line}
    if($script:RunLogReady){Add-StreetUtf8NoBomLine -Path $runPath -Text $line;Add-StreetUtf8NoBomLine -Path $paths.Latest -Text $line}
}
function Show-Progress {
    $s=Get-StreetLegacyReviewStatus -StreetWorkspace $StreetWorkspace
    if(-not $s.Healthy){Log WARN ('Legacy review status has a problem: '+[string]$s.Detail)}
    Log INFO ('Progress: active='+[string]$s.ActiveCount+' | Louis done='+[string]$s.LouisDone+' | Louis pending='+[string]$s.LouisPending+' | Caine ready='+[string]$s.CaineReady+' | Caine done='+[string]$s.CaineDone+' | retired='+[string]$s.Retired)
}
function Wait-LegacyIdle([string]$Message,[ref]$IdleAnnounced){
    if(-not [bool]$IdleAnnounced.Value){Log INFO ($Message+' Waiting '+[string]$IdleSeconds+' seconds for new backlog work or a stop request.');$IdleAnnounced.Value=$true}
    if($Once){return $false}
    Start-Sleep -Seconds $IdleSeconds
    return $true
}

$failed=$false
try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode ('Legacy-'+$Mode) -ControllerName 'Street Advisory legacy-review workflow'
    Initialize-StreetUtf8NoBomLog -Path $runPath;Initialize-StreetUtf8NoBomLog -Path $paths.Latest;$script:RunLogReady=$true
    $runtimeInit=Initialize-StreetWorkflowRuntime
    if($Compact){
        Write-Host ('='*72);Write-Host (' LEGACY KNOWLEDGE REVIEW - '+$Mode);Write-Host ('='*72)
        if($Mode -eq 'LouisOnly'){Write-Host 'Louis uses adaptive old-record batches: 3 substantive records, larger batches only for obvious operational junk. Originals are preserved.'}
        elseif($Mode -eq 'CaineOnly'){Write-Host 'Caine continuously finalizes Louis-reviewed records using the same safe adaptive batching.'}
        else{Write-Host 'Adaptive Louis batch -> Caine finalizes that same batch -> repeat. Substantive batches stay at 3.'}
        Write-Host 'When the backlog is caught up, this controller stays alive and polls until stopped.'
        Write-Host 'RETIRE excludes a record from future legacy retrieval but never deletes the archived file.'
        Write-Host 'Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.';Write-Host ''
    }
    $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId
    if(-not $sync.Success){throw 'Managed work-context synchronization failed.'}
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Log WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}
    $lockRecord=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Street Advisory legacy-review controller' -Mode $Mode
    if(Test-Path -LiteralPath $paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $paths.StopFile -Force -ErrorAction SilentlyContinue;Log WARN 'Cleared a stale legacy-review stop request that existed before this controller started.'}
    $state=Read-StreetLegacyReviewState -Paths $paths
    [void](Sync-StreetLegacyReviewState -StreetWorkspace $StreetWorkspace -Paths $paths -State $state)
    Show-Progress

    $consecutiveIssues=0;$idleAnnounced=$false;$forceLouisSingle=$false;$forceCaineSingle=$false
    do{
        if(Test-Path -LiteralPath $paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $paths.StopFile -Force -ErrorAction SilentlyContinue;Log INFO 'Stop request detected; ending before the next review turn.';break}
        try{
            [void](Sync-StreetLegacyReviewState -StreetWorkspace $StreetWorkspace -Paths $paths -State $state)
            $didWork=$false
            if($Mode -eq 'LouisOnly'){
                $pending=@(Get-StreetLegacyLouisPendingEntries -State $state)
                if($pending.Count -eq 0){if(-not(Wait-LegacyIdle -Message 'Louis backlog is currently caught up.' -IdleAnnounced ([ref]$idleAnnounced))){break};continue}
                $idleAnnounced=$false;if($forceLouisSingle){$batchInfo=[pscustomobject]@{Entries=@($pending|Select-Object -First 1);Mode='single-recovery';RecordMaxChars=[int]$releaseProfile.LegacyStandardRecordMaxChars}}else{$batchInfo=Get-StreetLegacyAdaptiveBatch -Pending $pending -Paths $paths -ReleaseProfile $releaseProfile};$batch=@($batchInfo.Entries)
                Log INFO ('Louis '+[string]$batchInfo.Mode+' batch reviewing '+[string]$batch.Count+' archived record(s): '+(@($batch|ForEach-Object{[string]$_.sourceOrder}) -join ', '))
                $louisResult=Invoke-StreetLegacyLouisBatchReview -Paths $paths -State $state -Entries $batch -LouisAgentId $LouisAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds)
                $forceLouisSingle=$false
                $summary=@($batch|ForEach-Object{([string]$_.contentHash).Substring(0,12)+'='+[string]$_.louisRecommendation}) -join '; '
                Log PASS ('Louis quick batch committed: '+$summary+' | KEEP/CAUTION/RETIRE are review decisions, not workflow failures.')
                if(@($louisResult.Warnings).Count -gt 0){Log WARN ('Louis quality flag(s) preserved for Caine final review: '+(@($louisResult.Warnings) -join '; '))}
                $didWork=$true
            }elseif($Mode -eq 'CaineOnly'){
                $ready=@(Get-StreetLegacyCainePendingEntries -State $state)
                if($ready.Count -eq 0){
                    $louisPending=@(Get-StreetLegacyLouisPendingEntries -State $state).Count
                    $msg=if($louisPending -gt 0){'No Louis-reviewed record is waiting for Caine; '+[string]$louisPending+' still need Louis first.'}else{'Caine backlog is currently caught up.'}
                    if(-not(Wait-LegacyIdle -Message $msg -IdleAnnounced ([ref]$idleAnnounced))){break};continue
                }
                $idleAnnounced=$false;if($forceCaineSingle){$batchInfo=[pscustomobject]@{Entries=@($ready|Select-Object -First 1);Mode='single-recovery';RecordMaxChars=[int]$releaseProfile.LegacyManagerRecordMaxChars}}else{$batchInfo=Get-StreetLegacyAdaptiveBatch -Pending $ready -Paths $paths -ReleaseProfile $releaseProfile};$batch=@($batchInfo.Entries);Log INFO ('Caine '+[string]$batchInfo.Mode+' finalizing '+[string]$batch.Count+' archived record(s).')
                $caineResult=Invoke-StreetLegacyCaineReview -Paths $paths -State $state -Entries $batch -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds)
                $forceCaineSingle=$false
                $summary=@($batch|ForEach-Object{([string]$_.contentHash).Substring(0,12)+'='+[string]$_.archiveAction}) -join '; '
                Log PASS ('Caine finalized: '+$summary+' | KEEP/CAUTION/RETIRE are successful manager decisions.')
                if(@($caineResult.Warnings).Count -gt 0){Log WARN ('Controller hard-gate override(s): '+(@($caineResult.Warnings) -join '; '))};$didWork=$true
            }else{
                $ready=@(Get-StreetLegacyCainePendingEntries -State $state)
                if($ready.Count -gt 0){
                    $idleAnnounced=$false;if($forceCaineSingle){$batchInfo=[pscustomobject]@{Entries=@($ready|Select-Object -First 1);Mode='single-recovery';RecordMaxChars=[int]$releaseProfile.LegacyManagerRecordMaxChars}}else{$batchInfo=Get-StreetLegacyAdaptiveBatch -Pending $ready -Paths $paths -ReleaseProfile $releaseProfile};$batch=@($batchInfo.Entries)
                    Log INFO ('Caine '+[string]$batchInfo.Mode+' finalizing '+[string]$batch.Count+' already-Louis-reviewed record(s) before new Louis work...')
                    $caineResult=Invoke-StreetLegacyCaineReview -Paths $paths -State $state -Entries $batch -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds)
                    $forceCaineSingle=$false
                    $summary=@($batch|ForEach-Object{([string]$_.contentHash).Substring(0,12)+'='+[string]$_.archiveAction}) -join '; '
                    Log PASS ('Caine batch committed: '+$summary+' | KEEP/CAUTION/RETIRE are successful manager decisions.')
                    if(@($caineResult.Warnings).Count -gt 0){Log WARN ('Controller hard-gate override(s): '+(@($caineResult.Warnings) -join '; '))}
                    $didWork=$true
                }else{
                    $pending=@(Get-StreetLegacyLouisPendingEntries -State $state)
                    if($pending.Count -eq 0){if(-not(Wait-LegacyIdle -Message 'Legacy backlog is currently fully reviewed and finalized.' -IdleAnnounced ([ref]$idleAnnounced))){break};continue}
                    $idleAnnounced=$false;if($forceLouisSingle){$batchInfo=[pscustomobject]@{Entries=@($pending|Select-Object -First 1);Mode='single-recovery';RecordMaxChars=[int]$releaseProfile.LegacyStandardRecordMaxChars}}else{$batchInfo=Get-StreetLegacyAdaptiveBatch -Pending $pending -Paths $paths -ReleaseProfile $releaseProfile};$batch=@($batchInfo.Entries)
                    Log INFO ('Louis '+[string]$batchInfo.Mode+' reviewing '+[string]$batch.Count+' archived record(s): '+(@($batch|ForEach-Object{[string]$_.sourceOrder}) -join ', '))
                    $louisResult=Invoke-StreetLegacyLouisBatchReview -Paths $paths -State $state -Entries $batch -LouisAgentId $LouisAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds)
                    $forceLouisSingle=$false
                    $summary=@($batch|ForEach-Object{([string]$_.contentHash).Substring(0,12)+'='+[string]$_.louisRecommendation}) -join '; '
                    Log PASS ('Louis quick batch committed: '+$summary+' | KEEP/CAUTION/RETIRE are review decisions, not workflow failures.')
                    if(@($louisResult.Warnings).Count -gt 0){Log WARN ('Louis quality flag(s) preserved for Caine final review: '+(@($louisResult.Warnings) -join '; '))}
                    # Louis committed durable progress, so a later Caine issue in this
                    # combined cycle starts a fresh failure streak rather than inheriting
                    # a previously recovered Louis timeout.
                    $consecutiveIssues=0
                    if(Test-Path -LiteralPath $paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $paths.StopFile -Force -ErrorAction SilentlyContinue;Log INFO 'Stop request detected; ending before Caine. Completed Louis reviews remain queued for later Caine finalization.';break}
                    Log INFO ('Caine finalizing the same '+[string]$batch.Count+' Louis-reviewed record(s)...')
                    $caineResult=Invoke-StreetLegacyCaineReview -Paths $paths -State $state -Entries $batch -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds)
                    $forceCaineSingle=$false
                    $summary=@($batch|ForEach-Object{([string]$_.contentHash).Substring(0,12)+'='+[string]$_.archiveAction}) -join '; '
                    Log PASS ('Caine batch committed: '+$summary+' | KEEP/CAUTION/RETIRE are successful manager decisions.')
                    if(@($caineResult.Warnings).Count -gt 0){Log WARN ('Controller hard-gate override(s): '+(@($caineResult.Warnings) -join '; '))}
                    $didWork=$true
                }
            }
            $consecutiveIssues=0
            if($didWork){Show-Progress}
            if($Once){break}
        }catch{
            $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
            if($controlAction -in @('DASHBOARD','QUIT')){Log INFO ('User requested '+$controlAction+'. Preserved legacy state will resume next time.');break}
            $consecutiveIssues++
            $issue=[string]$_.Exception.Message
            $louisWatchdog=($issue -match '(?i)Louis routine archive batch.*(?:exited 124|hard active-inference|watchdog)')
            $caineWatchdog=($issue -match '(?i)Caine legacy manager review.*(?:exited 124|hard active-inference|watchdog)')
            if($louisWatchdog){
                if(-not $forceLouisSingle){Log WARN 'Louis archive batch hit the hard inference watchdog; the next retry will automatically shrink to one preserved record instead of repeating the same batch.'}
                $forceLouisSingle=$true
            }
            if($caineWatchdog){
                if(-not $forceCaineSingle){Log WARN 'Caine archive batch hit the hard inference watchdog; the next retry will automatically shrink to one Louis-reviewed record instead of repeating the same batch.'}
                $forceCaineSingle=$true
            }
            if($Once -or $consecutiveIssues -ge $MaxConsecutiveFailures){
                throw ('Legacy review could not complete after '+[string]$consecutiveIssues+' rejected/invalid turn(s). Last issue: '+$issue)
            }
            Log WARN ('Review turn was not accepted; nothing from this turn was committed. quality/transport retry '+[string]$consecutiveIssues+'/'+[string]$MaxConsecutiveFailures+' | '+$issue)
            Log INFO ('Preserved state will retry after '+[string]$IdleSeconds+' seconds unless stopped. Reviewer RETIRE/rejection decisions themselves are normal successful outcomes.')
            Start-Sleep -Seconds $IdleSeconds
        }
    }while($true)
}catch{
    $failed=$true;Log FAIL $_.Exception.Message
}finally{
    if($null -ne $lockRecord){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $lockRecord}
    if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}
}
if($failed){if(-not $NoPause){[void](Read-Host 'Press Enter to close')};exit 1}
Log PASS 'Legacy review controller stopped cleanly.'
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
