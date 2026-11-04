[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$temp=Join-Path $root 'PortableDiagnostics\repairs\20261024-P3-01-openclaw\test-temp'
[void][IO.Directory]::CreateDirectory($temp)
$env:TEMP=$temp
$env:TMP=$temp
if([IO.Path]::GetPathRoot([IO.Path]::GetTempPath()).ToUpperInvariant() -ne 'P:\'){throw 'P_ONLY_PREFLIGHT_TEST_TEMP_REQUIRED'}
$script:StreetEvolutionPython=[pscustomobject]@{Path=(Join-Path $root 'Runtime\Python\python.exe');Version='TEST';Prefix=@()}
$source=Join-Path $root 'Application\lib\LearningEvolution.ps1'
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$t,[ref]$e)
if(@($e).Count){throw 'LEARNING_EVOLUTION_SYNTAX_FAILED'}
$fn=@($ast.FindAll({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-StreetEvolutionTransport'},$true))
if($fn.Count -ne 1){throw 'TRANSPORT_FUNCTION_NOT_FOUND'}
Invoke-Expression ([string]$fn[0].Extent.Text)
function Remove-StreetEvolutionOwnedTempTree {param([string]$Path,[string]$Kind)throw 'Should not create scratch in mock'}
$script:CallCount=0
$script:Calls=New-Object System.Collections.Generic.List[object]
$script:FailureMode='one-timeout'
function Invoke-StreetEvolutionRequest {
    param([string]$Action,[string]$Root,[string]$Scope,[int]$TimeoutSeconds)
    $script:CallCount++
    [void]$script:Calls.Add([pscustomobject]@{Action=$Action;Root=$Root;Scope=$Scope;TimeoutSeconds=$TimeoutSeconds})
    if($script:FailureMode -eq 'one-timeout' -and $script:CallCount -eq 1){throw 'Governed-learning helper timed out; no model process was touched.'}
    if($script:FailureMode -eq 'always-timeout'){throw 'Governed-learning helper timed out; no model process was touched.'}
    if($script:FailureMode -eq 'invalid-response'){throw 'Stale or malformed governed-learning response.'}
    return [pscustomobject]@{counts=[pscustomobject]@{questions=0}}
}
$result=Test-StreetEvolutionTransport -TimeoutSeconds 20 -WarningAction Continue
if(-not $result.Success -or $result.RetryCount -ne 1 -or $script:CallCount -ne 2){throw 'P3_RETRY_NOT_VERIFIED'}
if($script:Calls[0].Root -ceq $script:Calls[1].Root){throw 'P3_RETRY_REUSED_STATE'}
if($script:Calls[0].TimeoutSeconds -lt 45 -or $script:Calls[1].TimeoutSeconds -lt 90){throw 'P3_RETRY_TOO_SHORT'}
Write-Output ('P3_TRANSIENT_TIMEOUT_RECOVERED first='+$script:Calls[0].TimeoutSeconds+'s retry='+$script:Calls[1].TimeoutSeconds+'s')
$script:CallCount=0;$script:FailureMode='invalid-response'
$rejected=$false
try{[void](Test-StreetEvolutionTransport -TimeoutSeconds 20)}catch{
    if($_.Exception.Message -match 'GOVERNED_LEARNING_TRANSPORT' -and $_.Exception.Message -match 'attempts=1'){$rejected=$true}
}
if(-not $rejected -or $script:CallCount -ne 1){throw 'P3_NON_TRANSIENT_FAILURE_MUST_FAIL_CLOSED'}
Write-Output 'P3_MALFORMED_RESPONSE_FAIL_CLOSED'
$script:CallCount=0;$script:FailureMode='always-timeout'
$rejected=$false
try{[void](Test-StreetEvolutionTransport -TimeoutSeconds 20 -WarningAction SilentlyContinue)}catch{
    if($_.Exception.Message -match 'GOVERNED_LEARNING_TRANSPORT' -and $_.Exception.Message -match 'attempts=2'){$rejected=$true}
}
if(-not $rejected -or $script:CallCount -ne 2){throw 'P3_RETRY_BUDGET_NOT_HONORED'}
Write-Output 'P3_TIMEOUT_BUDGET_ENFORCED_TWO_ATTEMPTS'
Write-Output 'P3_PREFLIGHT_REGRESSION_PASS'
