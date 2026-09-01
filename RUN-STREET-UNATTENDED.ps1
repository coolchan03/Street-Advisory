[CmdletBinding()]
param(
    [ValidateSet('ManagedAll','DocumentsOnly','WebOnly')][string]$Mode='ManagedAll',
    [string]$StreetAgentId='',
    [string]$LouisAgentId='louis',
    [string]$ManagerAgentId='caine',
    [int]$IdleSeconds=0,
    [int]$CaineEvery=0,
    [int]$MaxConsecutiveFailures=0,
    [switch]$Once,
    [switch]$Compact,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\LearningLoop.ps1','lib\ReviewCalibration.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing unattended-learning component: '+$relative)}
    . $path
}
$ReleaseProfile=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string](Get-StreetAdvisoryLearnerProfile).AgentId}
foreach($requiredControllerFunction in @('Invoke-StreetFinanceCalculation','Get-StreetFinanceEngineReference','Get-StreetFinanceComputedReference','Get-StreetFinanceAudit','New-StreetEvidenceCapsule','New-StreetPdfEvidenceLedger','Test-StreetEvidenceContradictions','Test-StreetValidationErrorsAdditiveOnly')){if(-not(Get-Command $requiredControllerFunction -CommandType Function -ErrorAction SilentlyContinue)){throw ('Required current-release controller function is unavailable: '+$requiredControllerFunction)}}
$WorkflowLock=$null
$runtimeInit=$null
$ExpectedModel=[string]$ReleaseProfile.CertificationModel
foreach($agentId in @($StreetAgentId,$LouisAgentId,$ManagerAgentId)){
    $configured=Get-StreetDirectOllamaModelForAgent -AgentId $agentId
    if([string]$configured -ine $ExpectedModel){
        throw ('Unattended learning refuses a silent model switch. Agent '+$agentId+' uses '+$configured+'; v'+[string]$ReleaseProfile.Version+' requires '+$ExpectedModel+'. Use dashboard option F to diagnose the OpenClaw/Ollama route before learning.')
    }
}
$ManagerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId $ManagerAgentId
if([string]::IsNullOrWhiteSpace([string]$ManagerWorkspace)){throw ('Could not resolve Caine workspace for agent '+$ManagerAgentId+'.')}
[void](Assert-StreetNoReparsePointAncestors -Path $ManagerWorkspace -Description 'Caine workspace')
$CaineDropbox=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $ManagerWorkspace -LearnerProfile (Get-StreetAdvisoryLearnerProfile)
$Paths=Get-StreetLearningPaths -DocumentDropPath $CaineDropbox
$State=$null
$LockRecord=$null
$ReportRoot=Join-Path $Paths.LearningRoot 'runs';[void](Assert-StreetNoReparsePointPath -Root $Paths.LearningRoot -Path $ReportRoot -AllowMissingLeaf -Description 'learning run-log root');New-Item -ItemType Directory -Path $ReportRoot -Force|Out-Null;[void](Assert-StreetNoReparsePointPath -Root $Paths.LearningRoot -Path $ReportRoot -Description 'learning run-log root')
$LatestPath=Join-Path $ReportRoot 'LATEST.txt'
$RunPath=Join-Path $ReportRoot ('Unattended-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.txt')
$script:RunLogReady=$false

function Write-RunLine([string]$Status,[string]$Text){
    $line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text
    if($Compact){
        if($Status -eq 'FAIL'){Write-Host $line -ForegroundColor Red}elseif($Status -eq 'WARN'){Write-Host $line -ForegroundColor Yellow}
    }else{
        if($Status -eq 'PASS'){Write-Host $line -ForegroundColor Green}elseif($Status -eq 'WARN'){Write-Host $line -ForegroundColor Yellow}elseif($Status -eq 'FAIL'){Write-Host $line -ForegroundColor Red}else{Write-Host $line}
    }
    if($script:RunLogReady){Add-StreetUtf8NoBomLine -Path $RunPath -Text $line;Add-StreetUtf8NoBomLine -Path $LatestPath -Text $line}
}

try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode ('Unattended-'+$Mode) -ControllerName 'Street Advisory unattended workflow'
    Initialize-StreetUtf8NoBomLog -Path $RunPath;Initialize-StreetUtf8NoBomLog -Path $LatestPath;$script:RunLogReady=$true
    $runtimeInit=Initialize-StreetWorkflowRuntime
    if($IdleSeconds -le 0){$IdleSeconds=[int]$ReleaseProfile.LearningIdleSeconds};if($IdleSeconds -lt 5){$IdleSeconds=5}
    if($CaineEvery -le 0){$CaineEvery=[int]$ReleaseProfile.LearningManagerReviewEvery};if($CaineEvery -lt 1){$CaineEvery=3}
    if($MaxConsecutiveFailures -le 0){$MaxConsecutiveFailures=[int]$ReleaseProfile.LearningMaxConsecutiveFailures};if($MaxConsecutiveFailures -lt 1){$MaxConsecutiveFailures=3}
    if($Compact){
        Write-Host ('='*72);Write-Host (' STREET ADVISORY LEARNING - '+$Mode);Write-Host ('='*72)
        Write-Host 'Full diagnostics are saved automatically.'
        Write-Host 'Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.'
        Write-Host ''
    }else{
        Write-Host ('='*96);Write-Host ('STREET ADVISORY v'+[string]$ReleaseProfile.Version+' - UNATTENDED LEARNING');Write-Host ('='*96)
        Write-Host ('Mode      : '+$Mode)
        Write-Host ('Dropbox   : '+$Paths.Incoming)
        Write-Host ('Learning  : '+$Paths.LearningRoot)
        Write-Host ('Run log   : '+$RunPath)
        Write-Host ('Latest log: '+$LatestPath)
        Write-Host 'Priority: queued PDFs first; web research only when document work is exhausted (ManagedAll).'
        Write-Host 'Live controls: R restart current task | Z stop + dashboard | Q stop + quit. STOP-STREET-ADVISORY.bat is an alternate stop-to-dashboard path.'
        Write-Host ''
    }

    $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId
    if(-not $sync.Success){throw 'Learner/Louis/Caine managed work-context synchronization failed.'}
    Write-RunLine PASS ('Managed work context verified; AGENTS changed='+[string]$sync.AgentsChanged+'; IDENTITY changed='+[string]$sync.IdentityChanged+'.')
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Write-RunLine WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}
    $contract=Test-StreetLearningOrchestrationContract -PackRoot $PackRoot
    if(-not $contract.Success){throw $contract.Detail};Write-RunLine PASS $contract.Detail
    $LockRecord=Enter-StreetLearningLock -Paths $Paths -Mode $Mode
    if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;Write-RunLine WARN 'Cleared a stale managed-learning stop request that existed before this controller started.'}
    $State=Read-StreetLearningState -Paths $Paths -ReleaseVersion ([string]$ReleaseProfile.Version)
    $priorStateRelease=if($null -ne $State.PSObject.Properties['release']){[string]$State.release}else{''}
    if(-not [string]::IsNullOrWhiteSpace($priorStateRelease) -and $priorStateRelease -ne [string]$ReleaseProfile.Version -and [int]$State.consecutiveFailureCount -gt 0){
        Write-RunLine INFO ('Resetting prior consecutive-failure streak '+[string]$State.consecutiveFailureCount+' because controller release changed from '+$priorStateRelease+' to '+[string]$ReleaseProfile.Version+'. Historical failure details remain in logs.')
        $State.consecutiveFailureCount=0;$State.lastFailureAt='';$State.lastFailureMessage=''
        Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
    }
    Write-RunLine PASS ('Controller lock acquired at PID '+$PID+'.')

    do{
        if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Write-RunLine INFO 'Stop file detected; ending after the last committed cycle.';Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;break}
        try{
            $result=Invoke-StreetLearningCycle -Paths $Paths -State $State -PackRoot $PackRoot -Mode $Mode -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$ReleaseProfile.AgentTimeoutSeconds) -CaineEvery $CaineEvery -MaxSectionPages ([int]$ReleaseProfile.MaxStudySectionPages) -MaxSectionTextChars ([int]$ReleaseProfile.MaxStudySourceChars) -Compact:$Compact
            $State.consecutiveFailureCount=0;$State.lastFailureAt='';$State.lastFailureMessage=''
            Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
            Write-RunLine PASS ('Committed cycle: '+$result+'. documentSections='+[string]$State.documentSectionCount+'; webCycles='+[string]$State.webCycleCount+'; managerReviews='+[string]$State.managerReviewCount+'.')
            if($Compact){Write-Host ((Get-Date).ToString('HH:mm:ss')+'  Completed: '+$result+' | PDF sections '+[string]$State.documentSectionCount+' | web '+[string]$State.webCycleCount+' | Caine '+[string]$State.managerReviewCount) -ForegroundColor Green}
            try{
                $audit=Invoke-StreetReviewCalibrationIfDue -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$ReleaseProfile.AgentTimeoutSeconds) -Profile $ReleaseProfile -Compact:$Compact
                if([bool]$audit.LouisRan -or [bool]$audit.CaineRan){foreach($detail in @($audit.Details)){Write-RunLine INFO ('Calibration audit: '+[string]$detail)}}
            }catch{
                $auditControl=Get-StreetControlActionFromException -Exception $_.Exception
                if($auditControl -in @('DASHBOARD','QUIT')){throw}
                Write-RunLine WARN ('Scheduled calibration audit failed safely; routine learning state remains valid. '+$_.Exception.Message)
            }
            if($Once){break}
            if($result -eq 'idle-no-documents'){
                Write-RunLine INFO ('No queued documents. DocumentsOnly mode will check again in '+$IdleSeconds+' seconds.')
            }
        }catch{
            $controlAction=Get-StreetControlActionFromException -Exception $_.Exception
            # Z/Q writes the managed-learning stop file before terminating an owned model
            # request. Treat that durable stop marker as authoritative even if an intervening
            # wrapper stripped Exception.Data from the control exception.
            $stopMarkerPresent=Test-Path -LiteralPath $Paths.StopFile -PathType Leaf
            if($controlAction -in @('DASHBOARD','QUIT') -or $stopMarkerPresent){
                if($stopMarkerPresent){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue}
                $resolvedAction=if($controlAction -in @('DASHBOARD','QUIT')){$controlAction}elseif(Test-StreetDashboardQuitRequested){'QUIT'}else{'DASHBOARD'}
                Write-RunLine INFO ('Control request '+$resolvedAction+' was received. Preserved state will resume on the next run; no failure retry was scheduled.')
                break
            }
            $failureMessage=$_.Exception.Message
            $terminalCaineSemanticFailure=($failureMessage -match '^PERIODIC_CAINE_(?:ROUTING_EXHAUSTED|PRECONDITION_DRIFT_EXHAUSTED):' -or $failureMessage -match '^Periodic Caine coaching gate identified a systemic problem\.')
            $State.consecutiveFailureCount=[int]$State.consecutiveFailureCount+1
            $State.lastFailureAt=(Get-Date).ToString('o');$State.lastFailureMessage=$failureMessage
            Write-RunLine FAIL ($failureMessage+' | consecutiveFailures='+[string]$State.consecutiveFailureCount+'/'+[string]$MaxConsecutiveFailures)
            Save-StreetLearningState -Paths $Paths -State $State -ReleaseVersion ([string]$ReleaseProfile.Version)
            if($Once){throw}
            if($terminalCaineSemanticFailure){throw ('Periodic Caine semantic manager result is terminal for this cycle after its bounded internal safeguards. The controller stopped immediately instead of burning three identical cycle retries. Inspect '+$LatestPath)}
            if([int]$State.consecutiveFailureCount -ge $MaxConsecutiveFailures){throw ('Maximum consecutive cycle failures reached ('+$MaxConsecutiveFailures+'). The controller stopped rather than retrying indefinitely. Inspect '+$LatestPath)}
            Write-RunLine WARN ('Cycle failed safely; state was preserved. Retrying in '+$IdleSeconds+' seconds unless stopped.')
        }
        if(Test-Path -LiteralPath $Paths.StopFile -PathType Leaf){Remove-Item -LiteralPath $Paths.StopFile -Force -ErrorAction SilentlyContinue;Write-RunLine INFO 'Stop request detected before retry wait; ending now with pending work preserved.';break}
        Start-Sleep -Seconds $IdleSeconds
    }while($true)
}catch{
    Write-RunLine FAIL $_.Exception.Message
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 1
}finally{
    if($null -ne $LockRecord){Exit-StreetLearningLock -Paths $Paths -LockRecord $LockRecord}
    if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}
}
Write-RunLine PASS 'Unattended controller stopped cleanly.'
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
