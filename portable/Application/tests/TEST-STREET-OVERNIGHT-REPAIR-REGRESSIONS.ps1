[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$web=Join-Path $root 'Application\RUN-STREET-WEB-RESEARCH.ps1'
$tokens=$null;$errors=$null
$tree=[Management.Automation.Language.Parser]::ParseFile($web,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw 'WEB_SOURCE_PARSE_ERROR'}
foreach($name in @('New-StreetResearchPrompt','New-StreetBudgetedWebSynthesisPacket')){
    $found=@($tree.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true))
    if($found.Count -ne 1){throw ('WEB_FUNCTION_NOT_UNIQUE '+$name)}
    Invoke-Expression ([string]$found[0].Extent.Text)
}
. (Join-Path $root 'Application\lib\AdaptiveContext.ps1')
function Get-StreetAdvisoryReleaseProfile {return [pscustomobject]@{
    PreferredContextTokens=16384
    AdaptiveStandardContextTokens=16384
    AdaptiveExtendedContextTokens=16384
    AdaptiveContextSafetyReserveTokens=4096
    AdaptiveContextExtendedTriggerTokens=8192
    AdaptiveContextMaximumRequiredTokens=12288
}}
function Get-StreetAdvisoryControllerOutputBudget {param([string]$AgentId,[string]$SessionLabel,$ReleaseProfile) return 3072}
function Get-StreetAdvisoryControllerRoleSystemPrompt {param([string]$Role) return ('Evidence-based learner role. '+('Safety; evidence; source checks. ' * 34))}
function Get-StreetAdvisoryTurnPolicy {param([string]$AgentId,[string]$SessionLabel) return $null}
function Add-StreetAdvisoryTurnPolicyToPrompt {param([string]$Prompt,$Policy) return $Prompt}
function Get-StreetAdvisoryObjectivePack {return [pscustomobject]@{ok=$true}}
function Get-StreetAdvisoryObjectiveMissionInstruction {param([string]$Audience,$ObjectivePack) return 'Explain implications for law firm decisions.'}
function Limit-StreetEvidenceText {param([string]$Text,[int]$MaximumCharacters) if($Text.Length -gt $MaximumCharacters){return $Text.Substring(0,$MaximumCharacters)};return $Text}
$script:StreetAgentId='street'
$script:ResearchQuestion='Compare a law-firm pricing decision using three independent evidence sources.'
$evidence='A report found 12023 examples and 5500 references. Several factual limits apply. '+('2026 0423 874 005 118.' * 1000)
$sources=@(
    [pscustomobject]@{Evidence=$evidence;Url='https://example.com/a';Host='example.com';Acquisition='controller';Provider='synthetic-test'},
    [pscustomobject]@{Evidence=$evidence;Url='https://example.org/b';Host='example.org';Acquisition='controller';Provider='synthetic-test'},
    [pscustomobject]@{Evidence=$evidence;Url='https://example.net/c';Host='example.net';Acquisition='controller';Provider='synthetic-test'}
)
$ledger='S1 S2 S3 source ledger: '+('2026 1023 1400 metadata. '*400)
$first=New-StreetBudgetedWebSynthesisPacket -FetchedSources $sources -EvidenceLedger $ledger -EvidenceCharsPerSource 4500 -TargetWords 900 -AttemptLabel street-synthesis-1 -ContextHint standard
$retry=New-StreetBudgetedWebSynthesisPacket -FetchedSources $sources -EvidenceLedger $ledger -EvidenceCharsPerSource ([int]$first.EvidenceCharsPerSource) -TargetWords 900 -PriorValidationErrors @('unsupported estimate','missing source support') -PriorMemo ('Prior report. '+('2026 9000 12345 examples. '*150)) -AttemptLabel street-synthesis-2 -ContextHint standard
foreach($packet in @($first,$retry)){
    if([int]$packet.EstimatedRequiredTokens -gt ([int]$packet.MaximumRequiredTokens-512)){throw 'CONTEXT_REGRESSION'}
    foreach($sourceHost in @('example.com','example.org','example.net')){if(-not $packet.Prompt.Contains($sourceHost)){throw ('SOURCE_MANIFEST_LOST '+$sourceHost)}}
}
Write-Output ('WEB_CONTEXT_REGRESSION_PASS cap='+$first.EvidenceCharsPerSource+'/'+$retry.EvidenceCharsPerSource)
. (Join-Path $root 'Application\lib\ReviewCalibration.ps1')
$good='### Overall Judgment:'+[Environment]::NewLine+'**ACCEPT_WITH_CAUTION**'+[Environment]::NewLine+('The report accurately cites the sources but has uncertainty about numeric relationships. ' * 3)
$bad='The source text includes "ACCEPT_WITH_CAUTION" in a quotation, but the judge issued no final decision. '+('Not a verdict. '*10)
if(-not(Test-StreetLouisDeepAuditText -Text $good)){throw 'LOUIS_VALID_VERDICT_REJECTED'}
if((Get-StreetCalibrationLouisVerdict -Text $good) -ne 'ACCEPT_WITH_CAUTION'){throw 'LOUIS_CAUTION_MISPARSED'}
if((Get-StreetCalibrationLouisVerdict -Text $bad) -ne 'UNKNOWN'){throw 'LOUIS_UNTRUSTED_VERDICT_ACCEPTED'}
Write-Output 'LOUIS_VERDICT_REGRESSION_PASS'
# Replay the real R3 revision overflow from preserved source files. Nothing is
# rewritten and the on-disk evidence is deliberately larger than T3 can ingest.
$pendingPath=Join-Path $root 'Application\lib\PendingWeb.ps1'
$pendingTokens=$null;$pendingErrors=$null
$pendingAst=[Management.Automation.Language.Parser]::ParseFile($pendingPath,[ref]$pendingTokens,[ref]$pendingErrors)
$revisionFns=@($pendingAst.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'New-StreetBudgetedWebRevisionPrompt'},$true))
if(@($pendingErrors).Count -gt 0 -or $revisionFns.Count -ne 1){throw 'REVISION_PACKET_SOURCE_MISSING'}
Invoke-Expression ([string]$revisionFns[0].Extent.Text)
# Replace only the coverage-aware excerpt selector with a conservative text
# bound in this offline unit test; production uses its full source selection.
function Get-StreetRoutineWebEvidenceExcerpt {
    param([string]$Evidence,[string]$Report,[int]$MaximumCharacters=14000)
    return $Evidence.Substring(0,[Math]::Min($MaximumCharacters,$Evidence.Length))
}
$case=Join-Path $root 'StreetAdvisoryData\learning\web\Web-cd91c7a5d25c4853b850456e8a57d175'
if(Test-Path -LiteralPath $case -PathType Container){
    $originalEvidence=[IO.File]::ReadAllText((Join-Path $case 'review-evidence.md'))
    $originalReport=[IO.File]::ReadAllText((Join-Path $case 'street-report.md'))
    $originalJudge=[IO.File]::ReadAllText((Join-Path $case 'louis-review.md'))
    $allowedUrls=@([IO.File]::ReadAllLines((Join-Path $case 'source-urls.txt'))|Where-Object{$_ -match '^https?://'})
    $q='For law-firm pricing, how should a long-paying client be priced differently when its credit quality is strong?'
    $packet=New-StreetBudgetedWebRevisionPrompt -Question $q -EvidenceText $originalEvidence -PreviousReport $originalReport -JudgeObjections $originalJudge -SourceUrls $allowedUrls -LearnerAgentId street
    if([int]$packet.EstimatedRequiredTokens -gt [int]$packet.MaximumRequiredTokens-512){throw 'WEB_REVISION_BUDGET_OVERFLOW'}
    if(-not([string]$packet.Prompt).Contains('REVISE')){throw 'WEB_REVISION_JUDGE_LOST'}
    foreach($sourceUrl in $allowedUrls){if(-not([string]$packet.Prompt).Contains($sourceUrl)){throw 'WEB_REVISION_URL_LOST'}}
    if([IO.File]::ReadAllText((Join-Path $case 'review-evidence.md')) -cne $originalEvidence){throw 'WEB_REVISION_SOURCE_MUTATED'}
    Write-Output ('WEB_REVISION_REAL_R3_REPLAY_PASS required='+$packet.EstimatedRequiredTokens+' / limit='+$packet.MaximumRequiredTokens+'; evidenceView='+$packet.EvidenceChars+'; attempts='+$packet.Attempts)
}else{
    # Fresh installs have no failed R3 run; still validate an oversized revision.
    $packet=New-StreetBudgetedWebRevisionPrompt -Question $script:ResearchQuestion -EvidenceText ($evidence*2) -PreviousReport ($evidence.Substring(0,6000)) -JudgeObjections ('REVISE: unsupported arithmetic and missing support.'*24) -SourceUrls @('https://example.com/a') -LearnerAgentId street
    if([int]$packet.EstimatedRequiredTokens -gt [int]$packet.MaximumRequiredTokens-512){throw 'WEB_REVISION_SYNTHETIC_OVERFLOW'}
    Write-Output 'WEB_REVISION_SYNTHETIC_REGRESSION_PASS'
}
# Exercise checkpoint fallback on disposable, isolated program-owned data.
$scratch=Join-Path $root ('PortableDiagnostics\test-overnight-repair-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($scratch)
try{
    $valid=Join-Path $scratch 'checkpoint.snapshot.json'
    $broken=Join-Path $scratch 'checkpoint.primary.json'
    $testState=[pscustomobject]@{runId='isolated';status='RUNNING';stages=@([pscustomobject]@{id='source';status='PASS'})}
    [IO.File]::WriteAllText($valid,($testState|ConvertTo-Json -Depth 4),(New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($broken,'{"broken":',(New-Object Text.UTF8Encoding($false)))
    $loaded=$null
    foreach($candidate in @($valid,$broken)){try{$loaded=[IO.File]::ReadAllText($candidate)|ConvertFrom-Json -ErrorAction Stop;break}catch{}}
    if($null -eq $loaded -or $loaded.runId -ne 'isolated' -or $loaded.stages[0].status -ne 'PASS'){throw 'CHECKPOINT_SNAPSHOT_FALLBACK_FAILED'}
    Write-Output 'CHECKPOINT_RECOVERY_REGRESSION_PASS'
}finally{Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}
# Reproduce R3's timed-out CLI cases from the preserved, complete JSON
# stdout. Complete agent/plugin output is WARN for unexited CLI, never a FAIL.
$examSource=Join-Path $root 'Application\RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1'
$et=$null;$ee=$null;$examAst=[Management.Automation.Language.Parser]::ParseFile($examSource,[ref]$et,[ref]$ee)
foreach($name in @('Get-ExamJsonStdout','Invoke-ExamAgentsList','Invoke-ExamPluginCheck')){
    $fn=@($examAst.FindAll({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true))
    if($fn.Count -ne 1){throw ('EXAM_JSON_CAPTURE_HELPER_MISSING: '+$name)}
    Invoke-Expression ([string]$fn[0].Extent.Text)
}
$script:RunRoot=Join-Path $root 'StreetAdvisoryData\overnight-exam\run-20261023-193817'
if((Test-Path -LiteralPath (Join-Path $script:RunRoot 'openclaw-plugins.out.log')) -and (Test-Path -LiteralPath (Join-Path $script:RunRoot 'openclaw-agents.out.log'))){
    function Invoke-ExamOpenClawRegistry {
        param([string]$Kind)
        return [pscustomobject]@{
            TimedOut=$false
            Output=''
            ExitCode=3
            Log=(Join-Path $script:RunRoot ('openclaw-'+$Kind+'.out.log'))
            Tail='complete validated JSON; legacy CLI did not exit voluntarily'
        }
    }
    $agentList=Invoke-ExamAgentsList
    $pluginList=Invoke-ExamPluginCheck
    if([string]$agentList.Status -ne 'WARN' -or [string]$pluginList.Status -ne 'WARN'){
        throw ('REAL_R3_JSON_CLI_REPLAY_FAILED: agents='+$agentList.Status+' | '+$agentList.Detail+' plugins='+$pluginList.Status+' | '+$pluginList.Detail)
    }
    Write-Output 'EXAM_CLI_JSON_R3_REPLAY_PASS: complete JSON classified WARN for lifecycle hang'
}
$r5=Join-Path $root 'Application\tests\TEST-STREET-R5-OVERNIGHT-REPAIRS.ps1'
& powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $r5
if($LASTEXITCODE -ne 0){throw 'R5_OVERNIGHT_REPAIR_REGRESSION_FAILED'}
Write-Output 'R5_EXTENDED_REPAIR_REGRESSION_PASS'
foreach($repairTest in @('TEST-STREET-P3-01-PREFLIGHT.ps1','TEST-STREET-OPENCLAW-CLI-SHUTDOWN.ps1')){
    $fullTest=Join-Path (Join-Path $root 'Application\tests') $repairTest
    & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $fullTest
    if($LASTEXITCODE -ne 0){throw ('P3_OR_OPENCLAW_REPAIR_REGRESSION_FAILED: '+$repairTest)}
}
Write-Output 'P3_AND_OPENCLAW_CLEAN_SHUTDOWN_REGRESSION_PASS'
Write-Output 'EXAM_REPAIR_REGRESSION_PASS'
