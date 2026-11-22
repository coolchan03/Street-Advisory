[CmdletBinding()]param([string]$PortableRoot='P:\AI Projects\Street Advisory')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot)
. (Join-Path $root 'Application\lib\LearningLoop.ps1')
. (Join-Path $root 'Application\lib\ReviewCalibration.ps1')
$script:Count=0
function Assert-F149([bool]$ok,[string]$label){if(-not $ok){throw ('F149_REPAIR_FAIL: '+$label)};$script:Count++}
$raw=Get-Content (Join-Path $root 'StreetAdvisoryData\review-calibration\audits\RAW-LOUIS-DEEP-20261121-182540390.md') -Raw
Assert-F149 ($raw.Trim().Length -gt 1800) 'actual Louis audit length'
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text $raw) -ceq 'REVISE') 'actual Louis negative long audit'
Assert-F149 (Test-StreetLouisDeepAuditText -Text $raw) 'negative substantive audit accepted as valid review'
$longReport=('The preserved evidence requires careful independent review. '*45)
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text ("PASS/ACCEPT"+[Environment]::NewLine+$longReport)) -ceq 'ACCEPT') 'leading positive long-form verdict'
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text ("FAIL/REVISE"+[Environment]::NewLine+$longReport)) -ceq 'REVISE') 'leading negative long-form verdict'
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text ("PASS/ACCEPT"+[Environment]::NewLine+$longReport+[Environment]::NewLine+"REVISE")) -ceq 'REVISE') 'later explicit verdict overrides leading verdict'
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text ("> FAIL/REVISE"+[Environment]::NewLine+$longReport)) -ceq 'UNKNOWN') 'quoted source text is not reviewer verdict'
Assert-F149 ((Get-StreetCalibrationLouisVerdict -Text ("The report quotes a possible FAIL/REVISE outcome."+[Environment]::NewLine+$longReport)) -ceq 'UNKNOWN') 'prose mention is not decision'
$state=[pscustomobject]@{}
Assert-F149 (Test-StreetAssessmentTurnDue -State $state -MinimumMinutes 60) 'legacy learning state is due without schema migration'
$now=[datetime]::UtcNow
$state|Add-Member -NotePropertyName lastAssessmentAttemptUtc -NotePropertyValue $now.ToString('o')
Assert-F149 (-not(Test-StreetAssessmentTurnDue -State $state -NowUtc $now -MinimumMinutes 60)) 'immediate assessment repetition blocked'
Assert-F149 (-not(Test-StreetAssessmentTurnDue -State $state -NowUtc $now.AddMinutes(59) -MinimumMinutes 60)) '59-minute repeat blocked'
Assert-F149 (Test-StreetAssessmentTurnDue -State $state -NowUtc $now.AddMinutes(61) -MinimumMinutes 60) '60-minute budget reopens'
Assert-F149 (Test-StreetAssessmentTurnDue -State $state -NowUtc $now.AddMinutes(26) -MinimumMinutes 25) 'document-mode pacing opens sooner'
$state.lastAssessmentAttemptUtc='bad-timestamp'
Assert-F149 (Test-StreetAssessmentTurnDue -State $state -NowUtc $now -MinimumMinutes 60) 'malformed optional timestamp does not break learning'
Write-Output ('F149_REPAIR_REGRESSION_PASS checks='+$script:Count)
