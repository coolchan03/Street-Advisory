[CmdletBinding()]
param([int]$TimeoutSeconds=1800)
$ErrorActionPreference='Stop'
$PackRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_HOME)){throw 'CALIBRATION_REQUIRES_PORTABLE_SESSION'}
foreach($relative in @(
    'lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\LogRetention.ps1',
    'lib\ReliabilityGuard.ps1','lib\ArtifactRecord.ps1','lib\PathCompat.ps1',
    'lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1',
    'lib\EvidenceLedger.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1',
    'lib\HostAdapter.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1',
    'lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1',
    'lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\RunHealth.ps1',
    'lib\ReviewCalibration.ps1'
)){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('CALIBRATION_LIBRARY_MISSING: '+$relative)}
    . $path
}
$result=Invoke-StreetReviewCalibrationIfDue -LouisAgentId 'louis' -ManagerAgentId 'caine' -TimeoutSeconds $TimeoutSeconds -ForceLouis -ForceCaine -Compact
foreach($detail in @($result.Details)){Write-Output ('DETAIL: '+[string]$detail)}
Write-Output ('CALIBRATION_CANDIDATES='+[string]$result.CandidateCount)
Write-Output ('CALIBRATION_LOUIS_RAN='+[string]$result.LouisRan)
Write-Output ('CALIBRATION_CAINE_RAN='+[string]$result.CaineRan)
if([int]$result.CandidateCount -eq 0){Write-Output 'CALIBRATION_ACCEPTANCE: SKIP_NO_ELIGIBLE_KNOWLEDGE';exit 4}
if([bool]$result.LouisRan -and [bool]$result.CaineRan){Write-Output 'CALIBRATION_ACCEPTANCE: PASS';exit 0}
Write-Output 'CALIBRATION_ACCEPTANCE: FAIL_LIVE_AUDIT_INCOMPLETE'
exit 1
