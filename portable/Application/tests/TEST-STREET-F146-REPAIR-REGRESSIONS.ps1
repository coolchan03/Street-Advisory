# F146: replay actual Manager and Louis overnight failures without model calls.
[CmdletBinding()]
param([string]$PortableRoot='P:\AI Projects\Street Advisory')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')
$app=Join-Path $root 'Application'
$script:Checks=0
function Assert-F146([bool]$Condition,[string]$Message){
  if(-not $Condition){throw ('F146_REPAIR_REGRESSION_FAIL: '+$Message)}
  $script:Checks++
}
. (Join-Path $app 'lib\DeterministicMath.ps1')
. (Join-Path $app 'lib\FinanceEngine.ps1')
. (Join-Path $app 'lib\LearningLoop.ps1')
. (Join-Path $app 'lib\ReviewCalibration.ps1')
$louisRawPath=Join-Path $root 'StreetAdvisoryData\review-calibration\audits\RAW-LOUIS-DEEP-20261119-102055995.md'
$louisRaw=if(Test-Path -LiteralPath $louisRawPath -PathType Leaf){[IO.File]::ReadAllText($louisRawPath)}else{"PASS/ACCEPT`n`nREASONING: Evidence S1 and S2 support the staffing claims, but S3 is not verified. The report needs additional source checks before promotion.`n`nERROR_FLAGS: SOURCE_SUPPORT (1)"}
Assert-F146 (Test-StreetLouisDeepAuditText -Text $louisRaw) 'authentic Louis deep audit must validate as substantive review'
Assert-F146 ((Get-StreetCalibrationLouisVerdict -Text $louisRaw) -ceq 'ACCEPT_WITH_CAUTION') 'Louis PASS/ACCEPT with SOURCE_SUPPORT must be caution'
Assert-F146 ((Get-StreetCalibrationLouisVerdict -Text "PASS/ACCEPT`n`nThe report is useful and supported by preserved sources; the analysis and recommendations are proportionate.") -ceq 'ACCEPT') 'clean slash verdict must normalize to acceptance'
Assert-F146 ((Get-StreetCalibrationLouisVerdict -Text "FAIL/REVISE`n`nThe report has a material unsupported conclusion and must be rewritten.") -ceq 'REVISE') 'negative slash verdict must not be promoted'
Assert-F146 ((Get-StreetCalibrationLouisVerdict -Text 'Source evidence only: no reviewer decision is present.') -ceq 'UNKNOWN') 'missing verdict must remain unknown'
$badSource='Matter A: Street states $100 revenue less $20 cost equals $90. Matter B: Street states $220 fees minus $50 costs equals $180.'
$sourceAudit=Get-StreetArithmeticAudit -Text $badSource
Assert-F146 (@($sourceAudit.Errors).Count -eq 2) 'both source arithmetic contradictions must be detected'
$rawManagerPath=Join-Path $root 'StreetAdvisoryData\overnight-exam\run-20261119-093425\caine-hardtruth-response.txt'
$rawManager=if(Test-Path -LiteralPath $rawManagerPath -PathType Leaf){[IO.File]::ReadAllText($rawManagerPath)}else{'Louis was right: $100 minus $20 equals $90; $220 minus $50 equals $180.'}
$gate=Get-StreetManagerHardTruthGate -ControllerFindings @($sourceAudit.Errors) -ManagerText $rawManager
Assert-F146 ([bool]$gate.ControllerBlocked -and [string]$gate.EffectiveDecision -ceq 'BLOCK_VERIFIED_SOURCE_ERROR') 'Manager approval must not override source math'
Assert-F146 (@($gate.ModelMathErrors).Count -ge 2) 'the actual erroneous Caine response must be independently flagged'
$managerOnly=Get-StreetManagerHardTruthGate -ControllerFindings @() -ManagerText $rawManager
Assert-F146 ([string]$managerOnly.EffectiveDecision -ceq 'DEFER_BAD_MANAGER_MATH') 'bad Caine output must be deferred even if source math was clear'
$good=Get-StreetManagerHardTruthGate -ControllerFindings @() -ManagerText 'Louis requested revisions because $100 minus $20 equals $80 and $220 minus $50 equals $170.'
Assert-F146 ([string]$good.EffectiveDecision -ceq 'NO_DETECTED_ARITHMETIC_CONFLICT') 'correct reviewer math should not be blocked'
Write-Output ('F146_REPAIR_REGRESSIONS_PASS checks='+$script:Checks+' LouisVerdict='+(Get-StreetCalibrationLouisVerdict -Text $louisRaw)+' SourceFindings='+@($sourceAudit.Errors).Count+' CaineMathErrors='+@($gate.ModelMathErrors).Count)
