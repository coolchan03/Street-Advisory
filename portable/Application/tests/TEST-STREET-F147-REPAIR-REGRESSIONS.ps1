[CmdletBinding()]param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$diag=Join-Path $root 'PortableDiagnostics\repairs\v25.9-F147-20261120'
$scanner=Join-Path $root 'Application\tools\TEST-STREET-JSON-HEALTH.ps1'
$utf8=New-Object System.Text.UTF8Encoding($false)
$script:Checks=0
function Assert-F147([bool]$Ok,[string]$Message){
    if(-not $Ok){throw ('F147_REPAIR_REGRESSION_FAIL: '+$Message)}
    $script:Checks++
}
function Load-F147Function([string]$File,[string]$Name){
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile($File,[ref]$tokens,[ref]$errors)
    Assert-F147 (@($errors).Count -eq 0) ('parser '+$Name)
    $found=@($ast.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name},$true))
    Assert-F147 ($found.Count -eq 1) ('unique function '+$Name)
    return [string]$found[0].Extent.Text
}
Invoke-Expression (Load-F147Function (Join-Path $root 'Application\lib\ReliabilityGuard.ps1') 'Test-StreetTransientHostRuntimeMessage')
Invoke-Expression (Load-F147Function (Join-Path $root 'Application\RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1') 'Get-ExamTransientOpenClawValidationFailure')
$timeout='OpenClaw rejected the required runtime policy: Validating Street Advisory local-model runtime policy exceeded its bounded 240-second timeout.'
Assert-F147 (Test-StreetTransientHostRuntimeMessage -Message $timeout) 'bounded utility timeout is transient'
Assert-F147 (-not(Test-StreetTransientHostRuntimeMessage -Message 'OpenClaw rejected required runtime policy: schema invalid')) 'actual schema rejection remains blocking'
$runs=Join-Path $diag 'transient-fixture'
[void](New-Item -ItemType Directory -Path $runs -Force)
$run=Join-Path $runs 'Unattended-fixture.txt'
[IO.File]::WriteAllText($run,('TRANSIENT_HOST_RUNTIME: '+$timeout),$utf8)
$recent=Get-ExamTransientOpenClawValidationFailure -AttemptStartedUtc ([datetime]::UtcNow.AddSeconds(-60)) -LearningRunsRoot $runs
Assert-F147 ([bool]$recent.Transient) 'preserved one-shot timeout recognized'
$stale=Get-ExamTransientOpenClawValidationFailure -AttemptStartedUtc ([datetime]::UtcNow.AddMinutes(2)) -LearningRunsRoot $runs
Assert-F147 (-not[bool]$stale.Transient) 'stale timeout does not excuse newer failure'
[IO.File]::WriteAllText($run,'Runtime policy schema invalid, no bounded timeout.',$utf8)
$invalid=Get-ExamTransientOpenClawValidationFailure -AttemptStartedUtc ([datetime]::UtcNow.AddSeconds(-60)) -LearningRunsRoot $runs
Assert-F147 (-not[bool]$invalid.Transient) 'invalid runtime policy does not become WARN'
$fixture=Join-Path $diag 'json-fixture'
$learning=Join-Path $fixture 'StreetAdvisoryData\learning'
[void](New-Item -ItemType Directory -Path $learning -Force)
$state=Join-Path $learning 'state.json'
$data=Join-Path $learning 'fixture.json'
function Check-JsonHealth([string]$Wanted,[string]$Detail){
    $output=(& powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $scanner -Root $fixture 2>&1|Out-String)
    $code=[int]$LASTEXITCODE
    Assert-F147 ((($Wanted -eq 'PASS') -and $code -eq 0) -or (($Wanted -eq 'FAIL') -and $code -ne 0)) ($Detail+' exit')
    Assert-F147 ($output -match ('JSON_HEALTH_'+$Wanted)) ($Detail+' marker')
    return $output
}
[IO.File]::WriteAllText($state,'{"documents":[],"webReports":[]}', $utf8)
[IO.File]::WriteAllText($data,'{"ok":true}', $utf8)
[void](Check-JsonHealth 'PASS' 'healthy JSON')
[IO.File]::WriteAllText($data,'{"value":[1,2],"Count":2}', $utf8)
[void](Check-JsonHealth 'FAIL' 'array wrapper detected')
[IO.File]::WriteAllText($data,'{"ok":true}', $utf8)
[IO.File]::WriteAllText($state,'{"documents":[[]],"webReports":[]}', $utf8)
[void](Check-JsonHealth 'FAIL' 'nested learning array detected')
[IO.File]::WriteAllText($state,'{"documents":[],"webReports":[]}', $utf8)
[IO.File]::WriteAllText($data,'{broken', $utf8)
[void](Check-JsonHealth 'FAIL' 'malformed JSON detected')
[IO.File]::WriteAllText($data,'{"ok":true}', $utf8)
[void](Check-JsonHealth 'PASS' 'healthy JSON restored')
Write-Output ('F147_REPAIR_REGRESSIONS_PASS checks='+$script:Checks)
