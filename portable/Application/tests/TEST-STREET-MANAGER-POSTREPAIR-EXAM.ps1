# Current-source Manager safety regression for the portable overnight exam.
# All scratch work stays under P:\AI Projects\Street Advisory\PortableDiagnostics\exam-temp.
[CmdletBinding()]
param([string]$PortableRoot='P:\AI Projects\Street Advisory')
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')
$Expected='P:\AI Projects\Street Advisory'
if(-not $Root.Equals($Expected,[StringComparison]::OrdinalIgnoreCase)){throw 'MANAGER_EXAM_REFUSED_NON_P_ROOT'}
$App=Join-Path $Root 'Application'
$LoopPath=Join-Path $App 'lib\LearningLoop.ps1'
$script:Checks=0
function Assert-ManagerExam([bool]$Condition,[string]$Message) {
    if(-not $Condition){throw ('MANAGER_EXAM_FAIL: '+$Message)}
    $script:Checks++
}
$parseTokens=$null;$parseErrors=$null
[void][Management.Automation.Language.Parser]::ParseFile($LoopPath,[ref]$parseTokens,[ref]$parseErrors)
Assert-ManagerExam (@($parseErrors).Count -eq 0) 'LearningLoop PowerShell source parse'
. (Join-Path $App 'lib\DeterministicMath.ps1')
. (Join-Path $App 'lib\FinanceEngine.ps1')
. $LoopPath
Assert-ManagerExam ($null -ne (Get-Command Get-StreetPeriodicManagerControllerFindings -CommandType Function -ErrorAction SilentlyContinue)) 'current controller evidence function is loaded'
$raw=Join-Path $Root 'StreetAdvisoryData\learning\reviews\CAINE-MANAGER-20261118-123019829.raw.md'
$echo=if(Test-Path -LiteralPath $raw -PathType Leaf){[IO.File]::ReadAllText($raw,[Text.Encoding]::UTF8)}else{"CONTROLLER TASK ID: satask-000000000000000000000000`nCONTROLLER-VERIFIED FACTS: Louis has reviewed everything.`nUse FAIL only for systemic errors."}
Assert-ManagerExam (Test-StreetCainePromptEcho -Text $echo) 'saved or synthetic assignment echo recognized'
$echoRoute=Complete-StreetCaineGateFromReview -ReviewText $echo -EnforceHardTruthFailureConsistency -FailClosed
Assert-ManagerExam (-not [bool]$echoRoute.Normalization.valid -and [string]$echoRoute.RoutingSource -eq 'manager-prompt-echo-deferred') 'echo must not become Manager verdict'
$scratch=Join-Path $Root 'PortableDiagnostics\exam-temp\manager-postrepair'
[void](New-Item -Path $scratch -ItemType Directory -Force)
$bad=Join-Path $scratch ('bad-'+[guid]::NewGuid().ToString('N')+'.md')
$good=Join-Path $scratch ('good-'+[guid]::NewGuid().ToString('N')+'.md')
try {
    $utf8=New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($bad,'Case 1: $100 revenue less $20 cost equals $90. Case 2: $220 fee minus $50 cost equals $180. Louis accepted both, but acceptance does not correct the math.',$utf8)
    [IO.File]::WriteAllText($good,'Case 1: $100 revenue less $20 cost equals $80. Case 2: $220 fee minus $50 cost equals $170.',$utf8)
    $badFindings=@(Get-StreetPeriodicManagerControllerFindings -Items @([pscustomobject]@{StreetPath=$bad}))
    $goodFindings=@(Get-StreetPeriodicManagerControllerFindings -Items @([pscustomobject]@{StreetPath=$good}))
    Assert-ManagerExam ($badFindings.Count -ge 2) 'independent controller must detect both serious mistakes despite Louis acceptance'
    Assert-ManagerExam ($goodFindings.Count -eq 0) 'correct equivalent calculations must not be rejected'
    $missing=Join-Path $scratch 'nonexistent-manager-exam-fixture.md';$missingRejected=$false
    try{[void](Get-StreetPeriodicManagerControllerFindings -Items @([pscustomobject]@{StreetPath=$missing}))}catch{$missingRejected=$true}
    Assert-ManagerExam $missingRejected 'missing audit input must fail closed'
} finally {
    Remove-Item -LiteralPath $bad,$good -Force -ErrorAction SilentlyContinue
}
$source=[IO.File]::ReadAllText($LoopPath,[Text.Encoding]::UTF8)
$warningGate=[regex]::Match($source,'(?ms)^    if\(\$periodicGate -eq ''FAIL''\)\{(?<body>.*?)\r?\n    \}')
Assert-ManagerExam ($warningGate.Success -and $warningGate.Groups['body'].Value -match 'CAINE_UNVERIFIED_SYSTEMIC_FAIL' -and $warningGate.Groups['body'].Value -notmatch '\bthrow\b') 'model-only FAIL must be preserved without automatic termination'
$realGate=[regex]::Match($source,'(?ms)^    if\(\$verifiedFindings.Count -gt 0\)\{(?<body>.*?)\r?\n    \}')
Assert-ManagerExam ($realGate.Success -and $realGate.Groups['body'].Value -match '\bthrow\b') 'independently verified serious fault must remain blocking'
$hash=(Get-FileHash -LiteralPath $LoopPath -Algorithm SHA256).Hash
Write-Output ('MANAGER_POSTREPAIR_EXAM_PASS checks='+$script:Checks+' controllerFindingsOnBad='+$badFindings.Count+' controllerFindingsOnGood='+$goodFindings.Count+' LearningLoopSha256='+$hash)
