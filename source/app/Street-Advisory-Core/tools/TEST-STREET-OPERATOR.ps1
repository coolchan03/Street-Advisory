[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','HostAdapter','OperatorWorkload')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$rows=New-Object 'System.Collections.Generic.List[object]'
function Test-Operator([string]$Name,[scriptblock]$Body){try{& $Body|Out-Null;$status='PASS';$detail=''}catch{$status='FAIL';$detail=$_.Exception.Message};$rows.Add([pscustomobject]@{name=$Name;status=$status;detail=$detail});Write-Host ('['+$status+'] '+$Name+' '+$detail)}
function Assert-Operator([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
# Replace read-only data providers with isolated fixtures. No model, browser, Gateway, web, or user-state call is allowed.
function Get-StreetPendingWebWork {param($Paths);return @([pscustomobject]@{status='learner-complete';peerNoteId=''},[pscustomobject]@{status='judge-complete';peerNoteId='peer-1'})}
function Get-StreetEvolutionSnapshot {return [pscustomobject]@{questions=@([pscustomobject]@{status='awaiting-judge'},[pscustomobject]@{status='awaiting-manager'},[pscustomobject]@{status='approved'});approvedQuestions=@([pscustomobject]@{});peerNotes=@([pscustomobject]@{status='unreviewed'})}}
try{
    $state=[pscustomobject]@{documentSectionCount=2;webCycleCount=5;managerReviewCount=3;lastManagerReviewedWorkCount=7;documents=@([pscustomobject]@{sections=@([pscustomobject]@{status='awaiting-louis'},[pscustomobject]@{status='complete'})})}
    $paths=[pscustomobject]@{LearningRoot=(Join-Path ([IO.Path]::GetTempPath()) 'unused-street-operator')}
    $status=Get-StreetOperatorWorkloadStatus -Paths $paths -State $state
    Test-Operator 'Workload reports committed learner/judge counts' {Assert-Operator ($status.LearnerProduced -eq 7 -and $status.JudgeReviewed -eq 7) 'Committed report/review totals changed.'}
    Test-Operator 'Judge waiting includes saved web, PDF, and governed question work' {Assert-Operator ($status.JudgeWaiting -eq 3) ('JudgeWaiting='+$status.JudgeWaiting)}
    Test-Operator 'Manager waiting counts actual gates, not report subtraction' {Assert-Operator ($status.ManagerWaiting -eq 2) ('ManagerWaiting='+$status.ManagerWaiting)}
    Test-Operator 'Governed question counters are distinct' {Assert-Operator ($status.ProposalPendingJudge -eq 1 -and $status.ProposalPendingManager -eq 1 -and $status.ProposalApproved -eq 1) 'Question governance counters incorrect.'}
    Test-Operator 'OpenClaw helper exists without hard-coded default port' {$hostAdapterText=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/HostAdapter.ps1'));Assert-Operator ($hostAdapterText -match 'function Get-StreetOpenClawDashboardConnection' -and $hostAdapterText -match 'dashboard.+--json' -and $hostAdapterText -notmatch '127\.0\.0\.1:18789') 'OpenClaw dashboard integration contract missing or hard-coded.'}
}catch{$rows.Add([pscustomobject]@{name='Operator harness setup';status='FAIL';detail=$_.Exception.Message})}
$pass=@($rows|Where-Object status -eq PASS).Count;$fail=@($rows|Where-Object status -eq FAIL).Count
if(-not $JsonReportPath){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-operator-native.json'}
$report=[pscustomobject]@{schemaVersion=1;nativeExecuted=$true;liveChecks='NOT_TESTED';passCount=$pass;warnCount=0;failCount=$fail;results=@($rows|ForEach-Object{$_});nativePowerShell=$PSVersionTable.PSVersion.ToString()}
$parent=Split-Path -Parent $JsonReportPath;New-Item -ItemType Directory -Path $parent -Force|Out-Null
[IO.File]::WriteAllText($JsonReportPath,(ConvertTo-Json -InputObject $report -Depth 10),[Text.Encoding]::UTF8)
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail);Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($fail -gt 0){exit 1};exit 0
