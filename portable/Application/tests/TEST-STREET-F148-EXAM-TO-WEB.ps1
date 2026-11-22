# Offline regression. Uses only a temporary P: fixture, never invokes a real model.
[CmdletBinding()]param()
$ErrorActionPreference='Stop'
$portableRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
. (Join-Path $portableRoot 'Application\lib\ExamLearningHandoff.ps1')
$fixture=Join-Path $portableRoot 'PortableDiagnostics\repairs\v26.0-F148-20261121\handoff-fixture'
$run=Join-Path $fixture 'StreetAdvisoryData\overnight-exam\run-20261121-150000'
$loop=Join-Path $fixture 'Application\lib\LearningLoop.ps1'
foreach($folder in @($run,(Split-Path -Parent $loop),(Join-Path $fixture 'PortableDiagnostics'))){[void](New-Item -ItemType Directory -Path $folder -Force)}
$utf8=New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText($loop,'# fixture learning loop',$utf8)
$hash=(Get-FileHash -LiteralPath $loop -Algorithm SHA256).Hash
$ids=@('P1-00','P1-01','P1-02','P1-02S','P1-03','P5-00','P5-01','P5-03')
$script:checks=0
function Require-F148([bool]$condition,[string]$label){if(-not $condition){throw ('F148_EXAM_WEB_FAIL: '+$label)};$script:checks++}
$start=[DateTime]::UtcNow.AddSeconds(-10)
$state=[pscustomobject]@{
    startedAt=([DateTimeOffset]::Now.ToString('o'))
    status='COMPLETE'
    examVersion='F148-20261121-POSTEXAM-WEB'
    learningLoopSha256=$hash
    stages=@($ids|ForEach-Object{[pscustomobject]@{id=$_;status='PASS'}})
}
function Write-F148FixtureState {[IO.File]::WriteAllText((Join-Path $run 'run-state.json'),($state|ConvertTo-Json -Depth 6),$utf8)}
function Decide {return (Get-StreetPostExamWebHandoffDecision -PortableRoot $fixture -NotBeforeUtc $start -ExpectedBuildRevision 'F148')}
Write-F148FixtureState
Require-F148 ([bool](Decide).Approved) 'fresh complete F148 with all critical checks'
$state.stages=@($state.stages|Where-Object{$_.id -ne 'P5-01'})+@([pscustomobject]@{id='P5-01';status='FAIL'})
Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'final JSON health failure must block learning'
$state.stages=@($ids|ForEach-Object{[pscustomobject]@{id=$_;status='PASS'}})
$state.status='STOPPED';Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'operator-stopped exam must block learning'
$state.status='COMPLETE';$state.examVersion='F147-OLD';Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'old exam version must block learning'
$state.examVersion='F148-20261121-POSTEXAM-WEB';$state.startedAt=[DateTimeOffset]::Now.AddDays(-1).ToString('o');Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'stale completed exam must block learning'
$state.startedAt=[DateTimeOffset]::Now.ToString('o');$state.learningLoopSha256=('0'*64);Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'changed learning code must block handoff'
$state.learningLoopSha256=$hash;$state.stages=@($ids|ForEach-Object{[pscustomobject]@{id=$_;status='PASS'}})+@([pscustomobject]@{id='EXAM';status='FAIL'});Write-F148FixtureState
Require-F148 (-not [bool](Decide).Approved) 'unexpected controller failure must block learning'
$state.stages=@($ids|ForEach-Object{[pscustomobject]@{id=$_;status='PASS'}});Write-F148FixtureState
Require-F148 ([bool](Decide).Approved) 'recovered valid completed run must hand off'
Write-StreetPostExamWebHandoffStatus -PortableRoot $fixture -Status 'TEST' -Detail 'handoff fixture'
Require-F148 ((Get-Content (Join-Path $fixture 'PortableDiagnostics\EXAM-TO-WEB-LATEST.txt') -Raw) -match 'TEST handoff fixture') 'visible status breadcrumb'
Write-Output ('F148_EXAM_TO_WEB_PASS checks='+$script:checks)
