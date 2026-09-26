[CmdletBinding()]
param([switch]$NoPause)

$ErrorActionPreference='Stop'
$PackRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','EvidenceLedger','LearningLoop')){
    $path=Join-Path $PackRoot ('lib\'+$name+'.ps1')
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('QUICK_TRUTH_LIB_MISSING: '+$path)}
    . $path
}
$results=New-Object 'System.Collections.Generic.List[object]'
function Add-TruthResult([string]$Name,[bool]$Ok,[string]$Detail){
    $status=if($Ok){'PASS'}else{'FAIL'}
    $results.Add([pscustomobject]@{name=$Name;status=$status;detail=$Detail})
    Write-Host ('['+$status+'] '+$Name+' :: '+$Detail) -ForegroundColor $(if($Ok){'Green'}else{'Red'})
}

try{
    $accept=Get-LouisReviewVerdict -Text 'The report should be accepted because the arithmetic and evidence are supported.'
    Add-TruthResult 'Louis natural ACCEPTED normalization' ($accept -eq 'ACCEPT') ('decision='+$accept)

    $revise=Get-LouisReviewVerdict -Text 'This work should be revised because it invents cash collections that are not in the evidence.'
    Add-TruthResult 'Louis natural REVISED normalization' ($revise -eq 'REVISE') ('decision='+$revise)

    $caineFailText='After reviewing the evidence, Louis overlooked a material arithmetic error and unsupported cash claim. Therefore, the entire chain must be failed due to unresolved factual inaccuracies.'
    $caineFail=Get-StreetCaineFinalGateDeterministic -Text $caineFailText
    Add-TruthResult 'Caine last-night natural hard-fail normalization' ($caineFail -eq 'FAIL') ('gate='+$caineFail)

    $cainePass=Get-StreetCaineFinalGateDeterministic -Text 'The evidence and review agree, the material arithmetic is correct, and no unsupported claim remains. Overall, the chain can proceed.'
    Add-TruthResult 'Caine natural PASS normalization' ($cainePass -eq 'PASS') ('gate='+$cainePass)

    $evidence='Synthetic controller evidence: 100 pre-write-down billed value; 10 write-down; 90 post-write-down billed value; 50 direct labor cost; 40 before overhead. Cash collections are not provided. This toy example is not an industry benchmark.'
    $good='The supplied scenario shows billed value of 90 after a 10 write-down and 40 before overhead after 50 direct labor. Cash collections are unknown. This toy example is not an industry benchmark.'
    $bad='The source proves 80 cash was collected and establishes an industry benchmark.'
    $goodGuard=Test-StreetEvidenceContradictions -EvidenceText $evidence -Report $good
    $badGuard=Test-StreetEvidenceContradictions -EvidenceText $evidence -Report $bad
    Add-TruthResult 'Street deterministic truth gate accepts supported bounded report' ([bool]$goodGuard.Success) ('errors='+(@($goodGuard.Errors)-join '; '))
    Add-TruthResult 'Street deterministic truth gate rejects invented cash/benchmark' (-not[bool]$badGuard.Success) ('errors='+(@($badGuard.Errors)-join '; '))
}catch{
    Add-TruthResult 'quick truth/routing controller' $false $_.Exception.Message
}

$fail=@($results|Where-Object status -eq 'FAIL').Count
Write-Host ('SUMMARY: PASS='+@($results|Where-Object status -eq 'PASS').Count+' FAIL='+$fail)
if(-not$NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
if($fail -gt 0){exit 1}
exit 0
