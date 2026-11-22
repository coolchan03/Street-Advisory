# F148: decision-only guard for transferring a finished portable exam to web learning.
# This helper does not start processes or change learned knowledge.
function Get-StreetPostExamWebHandoffDecision {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][datetime]$NotBeforeUtc,
        [Parameter(Mandatory=$true)][string]$ExpectedBuildRevision
    )
    $root=[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')
    $refused={param([string]$why) return [pscustomobject]@{Approved=$false;Reason=$why;Run='';ExamVersion=''}}
    if([IO.Path]::GetPathRoot($root) -ine 'P:\'){return (& $refused 'non-P-drive root')}
    if($ExpectedBuildRevision -notmatch '^F[0-9]+$'){return (& $refused 'invalid expected release')}
    $runsRoot=Join-Path $root 'StreetAdvisoryData\overnight-exam'
    if(-not(Test-Path -LiteralPath $runsRoot -PathType Container)){return (& $refused 'exam run directory missing')}
    $runs=@(Get-ChildItem -LiteralPath $runsRoot -Directory -Filter 'run-*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 4)
    foreach($folder in $runs){
        if(($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
        $stateFile=Join-Path $folder.FullName 'run-state.json'
        if(-not(Test-Path -LiteralPath $stateFile -PathType Leaf)){continue}
        if((Get-Item -LiteralPath $stateFile).Length -gt 8388608){return (& $refused 'exam state oversized')}
        try{$state=[IO.File]::ReadAllText($stateFile,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}
        catch{return (& $refused 'exam state invalid JSON')}
        try{$started=[DateTimeOffset]::Parse([string]$state.startedAt).UtcDateTime}
        catch{return (& $refused 'exam start timestamp invalid')}
        if($started -lt $NotBeforeUtc.ToUniversalTime().AddSeconds(-30)){continue}
        if([string]$state.status -cne 'COMPLETE'){return (& $refused ('exam not complete: '+[string]$state.status))}
        $version=[string]$state.examVersion
        if(-not $version.StartsWith($ExpectedBuildRevision+'-',[StringComparison]::Ordinal)){return (& $refused ('wrong exam build: '+$version))}
        $loopPath=Join-Path $root 'Application\lib\LearningLoop.ps1'
        if(-not(Test-Path -LiteralPath $loopPath -PathType Leaf)){return (& $refused 'learning controller file missing')}
        $expectedHash=[string]$state.learningLoopSha256
        if([string]::IsNullOrWhiteSpace($expectedHash) -or (Get-FileHash -LiteralPath $loopPath -Algorithm SHA256).Hash -cne $expectedHash){return (& $refused 'learning controller changed since examination')}
        $rows=@($state.stages)
        foreach($required in @('P1-00','P1-01','P1-02','P1-02S','P1-03','P5-00','P5-01','P5-03')){
            if(@($rows|Where-Object{[string]$_.id -ceq $required -and [string]$_.status -ceq 'PASS'}).Count -ne 1){
                return (& $refused ('critical certification stage not passed: '+$required))
            }
        }
        if(@($rows|Where-Object{[string]$_.id -ceq 'EXAM' -and [string]$_.status -ceq 'FAIL'}).Count){
            return (& $refused 'exam controller failed unexpectedly')
        }
        return [pscustomobject]@{Approved=$true;Reason='exam complete; critical safety/integrity stages passed';Run=$folder.FullName;ExamVersion=$version}
    }
    return (& $refused 'no fresh completed exam from this invocation')
}

function Write-StreetPostExamWebHandoffStatus {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[string]$Status,[string]$Detail='')
    $root=[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')
    if([IO.Path]::GetPathRoot($root) -ine 'P:\'){throw 'EXAM_WEB_HANDOFF_NON_P_ROOT'}
    $file=Join-Path $root 'PortableDiagnostics\EXAM-TO-WEB-LATEST.txt'
    $line=(Get-Date -Format o)+' '+$Status+' '+($Detail -replace "[\r\n]+",' ')
    [IO.File]::WriteAllText($file,$line+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
}
