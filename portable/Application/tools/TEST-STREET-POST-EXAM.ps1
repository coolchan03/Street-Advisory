[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','AtomicFiles','HostAdapter','OvernightHandoff')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$releaseVersion=[string](Get-StreetAdvisoryBaseReleaseProfile).Version
$results=New-Object 'System.Collections.Generic.List[object]'
function Assert-PostExam([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Test-PostExamCase([string]$Name,[scriptblock]$Body){
    try{& $Body | Out-Null;$results.Add([pscustomobject]@{Name=$Name;Status='PASS';Detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    catch{$results.Add([pscustomobject]@{Name=$Name;Status='FAIL';Detail=$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}
}
function New-PostExamFixture {
    $rows=@();$soakNames=@('SOAK-0001-LIVE-SELF-TEST','SOAK-0001-RUNTIME','SOAK-0001-DIAGNOSTICS')
    foreach($name in @((Get-StreetOvernightRequiredStages))+$soakNames){
        $rows+=,[pscustomobject]@{stage=$name;status='PASS';exitCode=0;timedOut=$false;failCount=0;warnCount=0;failureRows=@();warningRows=@()}
    }
    return [pscustomobject]@{runId='isolated-fixture';releaseVersion=$releaseVersion;requestedMode='Regular';finalStatus='PASS';completedAt=(Get-Date).ToString('o');stageCount=$rows.Count;failedStageCount=0;warningStageCount=0;skippedStageCount=0;missingRequiredStages=@();missingRequiredCoverage=@();soakCycleCount=1;soakCycles=@([pscustomobject]@{status='PASS';stageNames=$soakNames});stages=$rows}
}
function Get-FixtureDecision($Summary,[bool]$Requested=$true){
    Get-StreetOvernightHandoffDecision -Summary $Summary -ExpectedRunId 'isolated-fixture' -ExpectedRelease $releaseVersion -Requested:$Requested
}
Write-Host ('Street Advisory v'+$releaseVersion+' - post-exam handoff regressions')
Write-Host 'OFFLINE: fake exam records and harmless child processes only. No models, web, Notepad windows, or shared knowledge writes.'
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetPostExam-'+[guid]::NewGuid().ToString('N'))
try{
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    Test-PostExamCase 'Changed PowerShell scripts parse' {
        foreach($rel in @('lib/OvernightHandoff.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','tools/TEST-STREET-POST-EXAM.ps1','tools/TEST-STREET-FOCUSED.ps1')){
            $tokens=$null;$errors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PackRoot $rel),[ref]$tokens,[ref]$errors)
            Assert-PostExam (@($errors).Count -eq 0) ($rel+': '+(@($errors|ForEach-Object Message)-join '; '))
        }
    }
    Test-PostExamCase 'Complete PASS allows handoff' {Assert-PostExam ((Get-FixtureDecision (New-PostExamFixture)).Allowed) 'Valid exam was blocked.'}
    Test-PostExamCase 'Nonblocking model warnings remain visible and allow handoff' {
        $s=New-PostExamFixture;$s.stages[0].status='WARN';$s.stages[0].warnCount=1;$s.warningStageCount=1
        Assert-PostExam ((Get-FixtureDecision $s).Allowed) 'Advisory warning became a failure.'
    }
    Test-PostExamCase 'Failed or aborted exam never starts learning' {
        foreach($status in @('FAIL','ABORTED','RUNNING','PENDING')){$s=New-PostExamFixture;$s.finalStatus=$status;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) ('Allowed '+$status)}
    }
    Test-PostExamCase 'Opt-out remains disabled even after PASS' {Assert-PostExam ((Get-FixtureDecision (New-PostExamFixture) $false).Reason -eq 'NOT_REQUESTED') 'Opt-out ignored.'}
    Test-PostExamCase 'Missing or malformed report is refused' {
        foreach($s in @($null,[pscustomobject]@{finalStatus='PASS'},'not JSON')){Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Incomplete evidence was trusted.'}
    }
    Test-PostExamCase 'Wrong run or release cannot reuse an old PASS' {
        $s=New-PostExamFixture;$s.runId='old';Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Old run trusted.'
        $s=New-PostExamFixture;$s.releaseVersion='0.0';Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Old release trusted.'
    }
    Test-PostExamCase 'Missing required stage is refused despite claimed total' {
        $s=New-PostExamFixture;$s.stages=@($s.stages|Where-Object stage -ne '91-FINAL-RUNTIME-READINESS');$s.stageCount=$s.stages.Count
        Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Missing final runtime stage accepted.'
    }
    Test-PostExamCase 'Missing required capability coverage blocks handoff' {
        $s=New-PostExamFixture;$s.missingRequiredCoverage=@('managed-webonly')
        Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Missing capability coverage was accepted.'
    }
    Test-PostExamCase 'Skipped or unknown stages are refused' {
        foreach($status in @('SKIP','UNKNOWN','RUNNING','')){$s=New-PostExamFixture;$s.stages[0].status=$status;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) ('Allowed stage '+$status)}
    }
    Test-PostExamCase 'Duplicate stages cannot pad evidence' {$s=New-PostExamFixture;$s.stages+=@($s.stages[0]);$s.stageCount=$s.stages.Count;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Duplicate stage accepted.'}
    Test-PostExamCase 'Nonzero or unavailable process exit blocks handoff' {
        foreach($code in @($null,1,124)){$s=New-PostExamFixture;$s.stages[0].exitCode=$code;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Bad exit accepted.'}
    }
    Test-PostExamCase 'Timed-out or failed child cannot hide behind PASS status' {
        $s=New-PostExamFixture;$s.stages[0].timedOut=$true;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Timeout accepted.'
        $s=New-PostExamFixture;$s.stages[0].failCount=1;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Failed assertion accepted.'
        $s=New-PostExamFixture;$s.stages[0].failureRows=@('hidden failure');Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Hidden failure accepted.'
    }
    Test-PostExamCase 'Counts and completion timestamp must agree with evidence' {
        $s=New-PostExamFixture;$s.stageCount=0;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Zero stage count accepted.'
        $s=New-PostExamFixture;$s.completedAt='';Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Unfinished report accepted.'
        $s=New-PostExamFixture;$s.failedStageCount=1;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Declared failure ignored.'
    }
    Test-PostExamCase 'A real complete soak group is required' {
        $s=New-PostExamFixture;$s.soakCycleCount=0;Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'No soak accepted.'
        $s=New-PostExamFixture;$s.soakCycles[0].stageNames=@('made-up');Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Fake soak accepted.'
        $s=New-PostExamFixture;$s.soakCycles[0].status='FAIL';Assert-PostExam (-not (Get-FixtureDecision $s).Allowed) 'Failed soak accepted.'
    }
    Test-PostExamCase 'Missing report path does not open another file' {
        $r=Open-StreetOvernightReport -ReportPath (Join-Path $scratch 'missing.txt')
        Assert-PostExam (-not $r.Opened) 'Missing report marked opened.'
    }
    Test-PostExamCase 'Real child inherits console and preserves numeric exit 3' {
        $childPath=Join-Path $scratch "child's script with spaces.ps1";[IO.File]::WriteAllText($childPath,'exit 3',[Text.Encoding]::UTF8)
        $child=Start-StreetOvernightConsoleChild -ScriptPath $childPath -Arguments @() -WorkingDirectory $scratch
        try{
            Assert-PostExam (-not $child.StartInfo.UseShellExecute -and -not $child.StartInfo.CreateNoWindow -and -not $child.StartInfo.RedirectStandardInput -and -not $child.StartInfo.RedirectStandardOutput) 'Child console ownership was altered.'
            if(-not $child.WaitForExit(15000)){try{$child.Kill()}catch{};throw 'Harmless test child timed out.'}
            Assert-PostExam ($null -ne $child.ExitCode -and $child.ExitCode -eq 3) 'Exact child exit 3 was lost.'
        }finally{$child.Dispose()}
    }
    Test-PostExamCase 'Real child preserves a path argument with spaces and punctuation' {
        $marker=Join-Path $scratch 'marker [1] !.txt';$childPath=Join-Path $scratch 'argument child.ps1'
        [IO.File]::WriteAllText($childPath,'param([string]$Marker);[IO.File]::WriteAllText($Marker,"ok");exit 0',[Text.Encoding]::UTF8)
        $child=Start-StreetOvernightConsoleChild -ScriptPath $childPath -Arguments @('-Marker',$marker) -WorkingDirectory $scratch
        try{
            if(-not $child.WaitForExit(15000)){try{$child.Kill()}catch{};throw 'Harmless test child timed out.'}
            Assert-PostExam ($child.ExitCode -eq 0 -and (Test-Path -LiteralPath $marker -PathType Leaf)) 'Argument did not round trip.'
        }finally{$child.Dispose()}
    }
    Test-PostExamCase 'Missing worker script is refused before launch' {
        $threw=$false;try{$p=Start-StreetOvernightConsoleChild -ScriptPath (Join-Path $scratch 'missing.ps1') -Arguments @() -WorkingDirectory $scratch;if($null -ne $p){$p.Dispose()}}catch{$threw=$true}
        Assert-PostExam $threw 'Missing script launched.'
    }
}finally{if(Test-Path -LiteralPath $scratch){Remove-Item -LiteralPath $scratch -Recurse -Force}}
$rows=@($results|ForEach-Object{$_});$pass=@($rows|Where-Object Status -eq 'PASS').Count;$fail=@($rows|Where-Object Status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-post-exam-tests.json'}
$record=[pscustomobject]@{schemaVersion=1;releaseVersion=$releaseVersion;passCount=$pass;warnCount=0;failCount=$fail;skipCount=0;results=$rows;liveChecks='NOT_TESTED';scope='OFFLINE_POST_EXAM_HANDOFF';powerShell=[string]$PSVersionTable.PSVersion}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $record -Depth 10
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail);Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($fail -gt 0){exit 1};exit 0
