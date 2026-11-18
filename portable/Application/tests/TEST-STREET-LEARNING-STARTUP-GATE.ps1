[CmdletBinding()]
param([string]$PortableRoot='P:\AI Projects\Street Advisory')

# Source + initialization regression gate, deliberately P: confined.
# Runs with the same Windows PowerShell parser as the portable dashboard,
# then imports LearningLoop from a fresh session with NO ReleaseProfile pre-import.
$ErrorActionPreference='Stop'
$expectedRoot='P:\AI Projects\Street Advisory'
if($PortableRoot.TrimEnd('\') -ine $expectedRoot){
    throw 'REFUSED: Street startup regression must run against the authorized P: portable root.'
}
$app=Join-Path $PortableRoot 'Application'
if(-not(Test-Path -LiteralPath (Join-Path $app 'lib\LearningLoop.ps1') -PathType Leaf)){
    throw 'MISSING_P_DRIVE_LEARNING_LOOP'
}
. (Join-Path $app 'lib\SourceValidation.ps1')
$sourceResult=Test-StreetPowerShellSourceTree -Root $app
if(-not [bool]$sourceResult.Success){
    $issues=@($sourceResult.Issues | ForEach-Object {([string]$_.Code+' '+[string]$_.File+':'+[string]$_.Line+' '+[string]$_.Message)})
    throw ('SOURCE_GATE_FAILED: '+[int]$sourceResult.ErrorCount+' '+($issues -join '; '))
}
Write-Output ('SOURCE_GATE_PASS_FILES='+[int]$sourceResult.FileCount)

# With no explicit ReleaseProfile import, the bridge must still resolve all
# required learner identity functions; the unattended controller imports it
# separately, but isolated entrypoints must not silently fall back to no memory.
. (Join-Path $app 'lib\PathCompat.ps1')
. (Join-Path $app 'lib\LearningLoop.ps1')
foreach($functionName in @(
    'Get-StreetAdvisoryLearnerProfile',
    'Get-StreetAdvisoryLearnerStateScopeKey',
    'Invoke-StreetTwoTierMemoryLookup',
    'Get-StreetTwoTierAssessmentContext',
    'Test-StreetTwoTierMemoryQuestionCovered',
    'Invoke-StreetLearningAssessmentStep'
)){
    if(-not(Get-Command $functionName -CommandType Function -ErrorAction SilentlyContinue)){
        throw ('STARTUP_MISSING_REQUIRED_FUNCTION: '+$functionName)
    }
}
$learnerProfile=Get-StreetAdvisoryLearnerProfile
if([string]::IsNullOrWhiteSpace([string]$learnerProfile.ObjectiveId)){
    throw 'STARTUP_LEARNER_OBJECTIVE_MISSING'
}
$learnerScope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learnerProfile
if([string]::IsNullOrWhiteSpace([string]$learnerScope)){
    throw 'STARTUP_LEARNER_SCOPE_MISSING'
}
$paths=[pscustomobject]@{AppRoot=(Join-Path $PortableRoot 'StreetAdvisoryData')}
$question='How should a law firm handle staffing changes and realization risk in a multiyear fee quote?'
$lookup=Invoke-StreetTwoTierMemoryLookup -Paths $paths -Question $question -Purpose 'planning' -Limit 2
if(-not [bool]$lookup.Success){
    throw ('STARTUP_TWO_TIER_MEMORY_UNAVAILABLE: '+[string]$lookup.Reason)
}
$assessmentContext=Get-StreetTwoTierAssessmentContext -Paths $paths -Question $question -MaximumCharacters 1700
if([string]::IsNullOrWhiteSpace($assessmentContext) -or $assessmentContext.Length -gt 1700){
    throw 'STARTUP_BOUNDED_ASSESSMENT_CONTEXT_INVALID'
}
Write-Output ('MEMORY_BRIDGE_PASS objective='+[string]$learnerProfile.ObjectiveId+
    ' scope='+[string]$learnerScope+' indexCards='+[int]$lookup.CardCount+
    ' selected='+@($lookup.Cards).Count+' contextChars='+$assessmentContext.Length)
Write-Output 'STREET_LEARNING_STARTUP_GATE_PASS'
