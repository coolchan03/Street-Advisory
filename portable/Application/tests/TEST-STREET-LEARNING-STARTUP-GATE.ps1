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
# Keep the actual Manager output budget large enough for a judgment and
# separate improvement coaching, without widening the routing-only helper.
$runnerPath=Join-Path $app 'lib\RoleRunner.ps1'
$runnerTokens=$null;$runnerErrors=$null
$runnerAst=[System.Management.Automation.Language.Parser]::ParseFile(
    $runnerPath,[ref]$runnerTokens,[ref]$runnerErrors)
if(@($runnerErrors).Count -ne 0){throw 'MANAGER_ROLE_RUNNER_SOURCE_PARSE_FAILED'}
$policyFunction=$runnerAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
    $node.Name -eq 'Get-StreetAdvisoryControllerOutputBudget'
},$true)
if($null -eq $policyFunction){throw 'MANAGER_OUTPUT_BUDGET_FUNCTION_MISSING'}
. ([scriptblock]::Create($policyFunction.Extent.Text))
function Get-StreetAdvisoryRoleForAgentId {param([string]$AgentId);return $AgentId.ToLowerInvariant()}
$budgetRelease=[pscustomobject]@{CaineMaxOutputTokens=4096;LouisMaxOutputTokens=2048}
foreach($case in @(
    @{AgentId='caine';Label='periodic-caine';Expected=3072},
    @{AgentId='caine';Label='periodic-caine-precondition-correction';Expected=3072},
    @{AgentId='caine';Label='periodic-caine-gate-only';Expected=1024},
    @{AgentId='caine';Label='regular-caine-gate';Expected=1536},
    @{AgentId='louis';Label='unattended-web-louis';Expected=1536}
)){
    $actual=[int](Get-StreetAdvisoryControllerOutputBudget -AgentId $case.AgentId -SessionLabel $case.Label -ReleaseProfile $budgetRelease)
    if($actual -ne [int]$case.Expected){throw ('MANAGER_OUTPUT_BUDGET_REGRESSION '+$case.Label+': '+$actual)}
}
$learningSource=Get-Content -LiteralPath (Join-Path $app 'lib\LearningLoop.ps1') -Raw
if(-not $learningSource.Contains('HISTORICAL DEEP AUDIT (for coaching, NOT a new current failure):')){
    throw 'HISTORICAL_MANAGER_AUDIT_ISOLATION_MISSING'
}
# A saved assignment echo is not an independent Manager decision, even though
# it contains the literal word FAIL. Do not call the model on this fixture.
$promptEcho=@'
CONTROLLER TASK ID: satask-000000000000000000000000
CONTROLLER-VERIFIED FACTS: every supplied item has a Louis review.
CONTROLLER-VERIFIED PRECONDITION: verified Louis review count 2/2.
Use FAIL only for serious recurrent errors. Do not copy this instruction.
'@
if(-not (Test-StreetCainePromptEcho -Text $promptEcho)){
    throw 'MANAGER_ECHO_DETECTION_MISSED'
}
$echoNorm=Get-StreetCaineReviewNormalization -Text $promptEcho
if([bool]$echoNorm.valid -or [string]$echoNorm.finalGate -ne 'UNKNOWN'){
    throw 'MANAGER_PROMPT_ECHO_WAS_ROUTED'
}
$echoCompleted=Complete-StreetCaineGateFromReview -ReviewText $promptEcho -EnforceHardTruthFailureConsistency -FailClosed
if([bool]$echoCompleted.Normalization.valid -or [string]$echoCompleted.RoutingSource -ne 'manager-prompt-echo-deferred'){
    throw 'MANAGER_ECHO_MISCLASSIFIED_AS_SUBSTANTIVE'
}
$validCaution=Get-StreetCaineReviewNormalization -Text 'I would pass with caution because the two reviewed cases have uncertain economic assumptions. Verify them on the next cycle.'
if(-not[bool]$validCaution.valid -or [string]$validCaution.finalGate -ne 'PASS WITH CAUTION'){
    throw 'NATURAL_MANAGER_CAUTION_REJECTED'
}
$validFailure=Get-StreetCaineReviewNormalization -Text 'My final decision is FAIL. Two separate current reviewed items independently show the same critical unsupported claim.'
if(-not[bool]$validFailure.valid -or [string]$validFailure.finalGate -ne 'FAIL'){
    throw 'GENUINE_MANAGER_FAILURE_REJECTED'
}
# A compact retry prompt echo has no legacy CONTROLLER TASK markers.
# Literal-prefix matching must still identify it as non-substantive.
$compactPrompt='Caine: give YOUR brief independent decision about reviewed work. Louis has already reviewed every item. Give one evidence-based conclusion and a small coaching action; do not repeat this assignment.'
$compactEcho=$compactPrompt.Substring(0,142)
if(-not(Test-StreetCainePromptEcho -Text $compactEcho -OriginalPrompt $compactPrompt)){
    throw 'COMPACT_MANAGER_RETRY_ECHO_NOT_RECOGNIZED'
}
$dueState=[pscustomobject]@{documentSectionCount=3;webCycleCount=0;lastManagerReviewedWorkCount=0;managerReviewDeferredUntilUtc=''}
Defer-StreetPeriodicManagerReview -State $dueState -Reason 'isolated test of invalid model output'
if([string]::IsNullOrWhiteSpace([string]$dueState.managerReviewDeferredUntilUtc)){
    throw 'MANAGER_DEFER_STATE_NOT_WRITTEN'
}
if(Test-StreetPeriodicManagerReviewDue -State $dueState -Every 3){
    throw 'DEFERRED_MANAGER_REVIEW_REPEATED_TOO_EARLY'
}
$dueState.managerReviewDeferredUntilUtc=(Get-Date).ToUniversalTime().AddMinutes(-1).ToString('o')
if(-not(Test-StreetPeriodicManagerReviewDue -State $dueState -Every 3)){
    throw 'DEFERRED_MANAGER_REVIEW_NEVER_RESUMES'
}
# Check the actual Nov 18 incident if its private diagnostic is available.
# Private raw material is never bundled into the source repository.
$incident=Join-Path $PortableRoot 'StreetAdvisoryData\learning\reviews\CAINE-MANAGER-20261118-123019829.raw.md'
if(Test-Path -LiteralPath $incident -PathType Leaf){
    $savedEcho=Get-Content -LiteralPath $incident -Raw
    if(-not(Test-StreetCainePromptEcho -Text $savedEcho)){throw 'REAL_MANAGER_ECHO_NOT_RECOGNIZED'}
    $savedGate=Complete-StreetCaineGateFromReview -ReviewText $savedEcho -EnforceHardTruthFailureConsistency -FailClosed
    if([bool]$savedGate.Normalization.valid -or [string]$savedGate.RoutingSource -ne 'manager-prompt-echo-deferred'){
        throw 'REAL_MANAGER_ECHO_FALSELY_ACCEPTED_AS_VERDICT'
    }
    Write-Output 'SAVED_20261118_ECHO_REJECTED_CORRECTLY'
}
Write-Output 'MANAGER_ECHO_AND_NATURAL_VERDICT_TESTS_PASS'
if(-not $learningSource.Contains('if($periodicGate -eq '+"'FAIL'"+')')){
    throw 'MANAGER_FAIL_CLOSED_GUARD_MISSING'
}
Write-Output 'MANAGER_BUDGET_AND_REVIEW_GATES_PASS'
# Regression: small local models can miss wrong arithmetic phrased with "less".
# The controller must catch explicit numeric contradictions before Judge/Manager.
. (Join-Path $app 'lib\DeterministicMath.ps1')
$badLess=Get-StreetArithmeticAudit -Text 'Street asserted $100 revenue less $20 cost equals $90.'
$badMinus=Get-StreetArithmeticAudit -Text 'Street asserted $220 revenue minus $50 cost equals $180.'
$goodLess=Get-StreetArithmeticAudit -Text 'Street asserted $100 revenue less $20 cost equals $80.'
$comparison=Get-StreetArithmeticAudit -Text 'The $100 fee is less than the $120 benchmark.'
if([bool]$badLess.Success -or @($badLess.Errors).Count -ne 1){throw 'NATURAL_LANGUAGE_LESS_ARITHMETIC_NOT_REJECTED'}
if([bool]$badMinus.Success -or @($badMinus.Errors).Count -ne 1){throw 'NATURAL_LANGUAGE_MINUS_ARITHMETIC_NOT_REJECTED'}
if(-not [bool]$goodLess.Success -or @($goodLess.Claims).Count -ne 1){throw 'CORRECT_LESS_ARITHMETIC_REJECTED'}
if(-not [bool]$comparison.Success -or @($comparison.Claims).Count -ne 0){throw 'LESS_THAN_COMPARISON_FALSE_POSITIVE'}
Write-Output 'DETERMINISTIC_MANAGER_ARITHMETIC_GUARDS_PASS'
Write-Output 'STREET_LEARNING_STARTUP_GATE_PASS'
