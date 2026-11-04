# Offline test: exercise only the optional scheduler function with mocked workers.
$ErrorActionPreference='Stop'
$lib=Join-Path (Split-Path -Parent $PSScriptRoot) 'lib\LearningEvolution.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($lib,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw 'Evolution module has syntax errors'}
$functions=@($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
    $node.Name -eq 'Invoke-StreetLearningEvolutionIfDue'
},$true))
if($functions.Count -ne 1){throw 'Scheduler function missing or ambiguous'}
. ([scriptblock]::Create($functions[0].Extent.Text))
$script:RevisionCalls=0;$script:ProposalCalls=0;$script:ReviewCalls=0;$script:PeerCalls=0
function Get-StreetEvolutionSnapshot {return $script:Snapshot}
function Invoke-StreetEvolutionRequest {
    param($Action,$Arguments)
    if($Action -eq 'claim'){return $true}
    return $null
}
function Write-StreetOperatorLog {param($Component,$Status,$Text)}
function Invoke-StreetQuestionRevision {param($ProposalId)$script:RevisionCalls++;return $true}
function Invoke-StreetQuestionProposalBatch {
    param($Paths,[switch]$Review,[int]$Maximum)
    if($Review -or $Maximum -ne 2){throw 'Unbounded proposal or inline reviewer call'}
    $script:ProposalCalls++
}
function Invoke-StreetQuestionReviewBatch {
    param([int]$Maximum)
    if($Maximum -ne 2){throw 'Unbounded review'}
    $script:ReviewCalls++
}
function Invoke-StreetNextPeerResearch {param($Paths,$State,$PackRoot)$script:PeerCalls++}
function Set-Schedule {
    param([bool]$QuestionsDue,[bool]$ReviewDue,[bool]$PeerDue,[bool]$Revision)
    $later=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()+86400
    $script:Snapshot=[pscustomobject]@{
        schedule=[pscustomobject]@{
            questions=[pscustomobject]@{nextAt=$(if($QuestionsDue){0}else{$later})}
            'question-review'=[pscustomobject]@{nextAt=$(if($ReviewDue){0}else{$later})}
            'peer-review'=[pscustomobject]@{nextAt=$(if($PeerDue){0}else{$later})}
        }
        questions=@($(if($Revision){[pscustomobject]@{id='mock-id';status='revision-needed';version=2}}))
    }
    $script:RevisionCalls=0;$script:ProposalCalls=0;$script:ReviewCalls=0;$script:PeerCalls=0
}
$env:STREET_ADVISORY_GOVERNED_LEARNING='true'
Set-Schedule -QuestionsDue $true -ReviewDue $true -PeerDue $true -Revision $true
Invoke-StreetLearningEvolutionIfDue -Paths @{} -State @{} -PackRoot 'P:\mock'
if($script:RevisionCalls -ne 1 -or ($script:ProposalCalls+$script:ReviewCalls+$script:PeerCalls) -ne 0){throw 'Revision phase did not return after one task'}
Write-Output 'PASS one-revision-only'
Set-Schedule -QuestionsDue $true -ReviewDue $true -PeerDue $true -Revision $false
Invoke-StreetLearningEvolutionIfDue -Paths @{} -State @{} -PackRoot 'P:\mock'
if($script:ProposalCalls -ne 1 -or ($script:RevisionCalls+$script:ReviewCalls+$script:PeerCalls) -ne 0){throw 'Proposal phase did not return after one task'}
Write-Output 'PASS proposals-deferred-review'
Set-Schedule -QuestionsDue $false -ReviewDue $true -PeerDue $true -Revision $false
Invoke-StreetLearningEvolutionIfDue -Paths @{} -State @{} -PackRoot 'P:\mock'
if($script:ReviewCalls -ne 1 -or $script:PeerCalls -ne 0){throw 'Review phase did not defer peer work'}
Write-Output 'PASS review-deferred-peer'
Write-Output 'STREET_EVOLUTION_SCHEDULING_TESTS_PASS'
