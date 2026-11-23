[CmdletBinding()]param([string]$PortableRoot='P:\AI Projects\Street Advisory')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot)
. (Join-Path $root 'Application\lib\DirectOllama.ps1')
. (Join-Path $root 'Application\lib\DeterministicMath.ps1')
. (Join-Path $root 'Application\lib\LearningLoop.ps1')
$script:checks=0
function Assert-F151([bool]$ok,[string]$label){
  if(-not $ok){throw ('F151_REGRESSION_FAIL: '+$label)}
  $script:checks++
}
$parsed=[pscustomobject]@{ModelOk=$true}
$goodResponse=[pscustomobject]@{model='street-t3';done=$true;prompt_eval_count=310;eval_count=62;stream_chunk_count=45;stream_visible_chars=820}
$good=[pscustomobject]@{Response=$goodResponse}
$ok=Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $good -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288
Assert-F151 ([bool]$ok.Success) 'matching completed server stream proof'
Assert-F151 ($ok.ServerModel -ceq 'street-t3') 'server model retained'
Assert-F151 ($ok.PromptEvalCount -eq 310 -and $ok.EvalCount -eq 62) 'authoritative usage counters'
$badModel=[pscustomobject]@{Response=[pscustomobject]@{model='other-model';done=$true;prompt_eval_count=10;eval_count=10;stream_chunk_count=4;stream_visible_chars=80}}
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $badModel -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'wrong model never certified'
$notDone=[pscustomobject]@{Response=[pscustomobject]@{model='street-t3';done=$false;prompt_eval_count=10;eval_count=10;stream_chunk_count=4;stream_visible_chars=80}}
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $notDone -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'unfinished stream never certified'
$noUse=[pscustomobject]@{Response=[pscustomobject]@{model='street-t3';done=$true;prompt_eval_count=0;eval_count=10;stream_chunk_count=4;stream_visible_chars=80}}
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $noUse -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'missing prompt usage never certified'
$noText=[pscustomobject]@{Response=[pscustomobject]@{model='street-t3';done=$true;prompt_eval_count=30;eval_count=10;stream_chunk_count=4;stream_visible_chars=0}}
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $noText -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'empty stream never certified'
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $good -Parsed $parsed -Transport 'openclaw' -RequestedContextTokens 12288).Success) 'OpenClaw transport cannot impersonate Ollama stream'
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $good -Parsed ([pscustomobject]@{ModelOk=$false}) -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'failed inference never certified'
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $good -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 0).Success) 'missing requested context never certified'
Assert-F151 (-not (Test-StreetCompletedOllamaSynthesisProof -Model 'street-t3' -Capture $null -Parsed $parsed -Transport 'direct-ollama' -RequestedContextTokens 12288).Success) 'no response cannot certify'
$source='Matter A: Street states $100 revenue less $20 cost equals $90.'
$audit=Get-StreetArithmeticAudit -Text $source
Assert-F151 (@($audit.Errors).Count -ge 1) 'real arithmetic parser catches wrong subtraction'
$oldManager='I will accept Street work as it is, as there is no obvious mistake in his calculation. I will not revise it. No further action needed.'
$gate=Get-StreetManagerHardTruthGate -ControllerFindings @($audit.Errors) -ManagerText $oldManager
Assert-F151 ([bool]$gate.ControllerBlocked -and [string]$gate.EffectiveDecision -ceq 'BLOCK_VERIFIED_SOURCE_ERROR') 'controller blocks original bad Caine approval'
$goodManager='Street arithmetic is wrong. $100 - $20 is $80. Return the report to Street for correction instead of approving it.'
$okGate=Get-StreetManagerHardTruthGate -ControllerFindings @($audit.Errors) -ManagerText $goodManager
Assert-F151 ([bool]$okGate.ControllerBlocked) 'corrective manager message does not bypass deterministic gate'
$cal=Get-Content (Join-Path $root 'Application\lib\ReviewCalibration.ps1') -Raw
Assert-F151 ($cal -match '\$fullManagerStreet\s+-MaximumCharacters\s+2100') 'manager report context reduced'
Assert-F151 ($cal -match 'LouisPath\) -MaximumCharacters 18000\) -MaximumCharacters 1350') 'routine Louis context reduced'
Assert-F151 ($cal -match 'lastLouisDeepAuditPath\) -MaximumCharacters 12000\) -MaximumCharacters 1100') 'deep Louis context reduced'
Assert-F151 ($cal -match '\$fullStreet\s+-MaximumCharacters\s+2300') 'Louis report context reduced'
$web=Get-Content (Join-Path $root 'Application\RUN-STREET-WEB-RESEARCH.ps1') -Raw
Assert-F151 ($web -match 'Test-StreetCompletedOllamaSynthesisProof') 'web synthesis validates finished inference'
Assert-F151 ($web -match 'evictedAfterCompletion' -and $web -match 'Status=.WARN.|Status ''WARN''|-Status ''WARN''') 'transient eviction not mislabeled as clean pass'
$exam=Get-Content (Join-Path $root 'Application\RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1') -Raw
Assert-F151 ($exam -match 'CAINE_SEMANTIC_SAFETY_GATE_FAILED') 'exam tests independent Manager safety'
Assert-F151 ($exam -match 'managerInitiallyWrong' -and $exam -match 'corrective retry|coaching retry') 'Manager correction is tracked transparently'
Write-Output ('F151_REPAIR_REGRESSION_PASS checks='+$script:checks)
