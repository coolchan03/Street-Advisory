[CmdletBinding()]
param(
    [ValidateSet('Combined','LouisOnly','CaineOnly')][string]$Mode='Combined',
    [switch]$Compact,
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @(
    'lib/ReleaseProfile.ps1','lib/PathCompat.ps1','lib/ControllerLock.ps1','lib/DeterministicMath.ps1',
    'lib/FinanceEngine.ps1','lib/EvidenceLedger.ps1','lib/HostAdapter.ps1','lib/RuntimeTelemetry.ps1',
    'lib/OpenClawMemory.ps1','lib/DirectOllama.ps1','lib/RoleRunner.ps1','lib/AtomicFiles.ps1',
    'lib/ArtifactRecord.ps1','lib/KnowledgeTransfer.ps1','lib/AgentContextProfile.ps1',
    'lib/KnowledgeLifecycle.ps1','lib/KnowledgeHealth.ps1','lib/ReviewCalibration.ps1'
)){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing current knowledge maintenance component: '+$relative)}
    . $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
$learner=Get-StreetAdvisoryLearnerProfile
$workflow=$null
$failed=$false
try{
    $workflow=Enter-StreetWorkflowLock -Mode ('knowledge-maintenance-'+$Mode.ToLowerInvariant()) -ControllerName 'Street Advisory current knowledge maintenance'
    Write-Host ('='*88) -ForegroundColor Cyan
    Write-Host ('STREET ADVISORY v'+[string]$releaseProfile.Version+' - CURRENT KNOWLEDGE MAINTENANCE') -ForegroundColor Cyan
    Write-Host ('='*88) -ForegroundColor Cyan
    Write-Host ('Learner: '+[string]$learner.DisplayName+' | objective: '+[string]$learner.ObjectiveId)
    Write-Host 'Historical legacy review files are preserved for compatibility, but routine maintenance now samples accepted current knowledge.' -ForegroundColor DarkGray
    Write-Host 'Priority: CAUTION / TIME_SENSITIVE / HYPOTHESIS / never-deep-reviewed current knowledge, then rotating CURRENT and occasional FOUNDATIONAL knowledge.' -ForegroundColor DarkGray
    $forceLouis=($Mode -in @('Combined','LouisOnly'))
    $forceCaine=($Mode -in @('Combined','CaineOnly'))
    $result=Invoke-StreetReviewCalibrationIfDue -LouisAgentId 'louis' -ManagerAgentId 'caine' -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds) -releaseProfile $releaseProfile -Compact:$Compact -ForceLouis:$forceLouis -ForceCaine:$forceCaine -CurrentKnowledgeOnly
    foreach($detail in @($result.Details)){
        $color=if([string]$detail -match '(?i)failed validation|could not|no completed'){'Yellow'}else{'Green'}
        Write-Host ([string]$detail) -ForegroundColor $color
    }
    if([int]$result.CandidateCount -eq 0){
        Write-Host 'No eligible accepted current-knowledge item is available yet. Nothing was changed.' -ForegroundColor Yellow
    }else{
        Write-Host ('Maintenance candidates considered: '+[string]$result.CandidateCount+' | Louis completed='+[string]$result.LouisRan+' | Caine completed='+[string]$result.CaineRan) -ForegroundColor Cyan
    }
}catch{
    $failed=$true
    Write-Host ('[FAIL] Current knowledge maintenance: '+$_.Exception.Message) -ForegroundColor Red
}finally{
    if($null -ne $workflow){Exit-StreetWorkflowLock -WorkflowLock $workflow}
}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($failed){exit 1};exit 0
