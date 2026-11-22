[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$src=Join-Path $root 'Application\lib\ReviewCalibration.ps1'
$tokens=$null;$errs=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($src,[ref]$tokens,[ref]$errs)
if(@($errs).Count){throw 'LOUIS_REPAIR_PARSER_FAILED'}
foreach($name in @('Get-StreetReviewErrorFlags','Get-StreetCalibrationLouisVerdict','Test-StreetLouisDeepAuditText')){
    $fn=@($ast.FindAll({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true))
    if($fn.Count -ne 1){throw ('LOUIS_FUNC_NOT_FOUND '+$name)}
    Invoke-Expression ([string]$fn[0].Extent.Text)
}
$loopPath=Join-Path $root 'Application\lib\LearningLoop.ps1'
$loopTokens=$null;$loopErrors=$null
$loopAst=[Management.Automation.Language.Parser]::ParseFile($loopPath,[ref]$loopTokens,[ref]$loopErrors)
if(@($loopErrors).Count){throw 'R5_LOUIS_ROUTING_HELPER_PARSER_FAILED'}
foreach($name in @('ConvertTo-StreetReviewRoutingText','Get-StreetStructuredLabelValue')){
    $fn=@($loopAst.FindAll({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true))
    if($fn.Count -ne 1){throw ('R5_LOUIS_ROUTING_HELPER_NOT_FOUND '+$name)}
    Invoke-Expression ([string]$fn[0].Extent.Text)
}
$rawPath=Join-Path $root 'StreetAdvisoryData\review-calibration\audits\RAW-LOUIS-DEEP-20261023-224503494.md'
$raw=if(Test-Path -LiteralPath $rawPath){[IO.File]::ReadAllText($rawPath)}else{'A substantive audit.'+[Environment]::NewLine+'**Judgment:**'+[Environment]::NewLine+'- **ACCEPT_WITH_CAUTION**'}
if((Get-StreetCalibrationLouisVerdict -Text $raw) -ne 'ACCEPT_WITH_CAUTION' -or -not(Test-StreetLouisDeepAuditText -Text $raw)){throw 'R4_LOUIS_VERDICT_REPLAY_FAILED'}
if((Get-StreetCalibrationLouisVerdict -Text 'An untrusted source quoted "- **ACCEPT_WITH_CAUTION**", but the Judge made no decision.') -ne 'UNKNOWN'){throw 'LOUIS_QUOTATION_FALSE_POSITIVE'}
Write-Output 'R5_LOUIS_R4_REPLAY_PASS'

$dash=Join-Path $root 'Application\Street-Advisory-Dashboard.ps1'
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($dash,[ref]$t,[ref]$e)
if(@($e).Count){throw 'DASHBOARD_SYNTAX_FAILED'}
$fn=@($ast.FindAll({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-StreetDashboardShouldExitAfterExam'},$true))
if($fn.Count -ne 1){throw 'AUTORUN_CLEAN_EXIT_DECISION_MISSING'}
Invoke-Expression ([string]$fn[0].Extent.Text)
if(-not(Test-StreetDashboardShouldExitAfterExam -Choice OX -WasAutorun $true)){throw 'AUTO_EXAM_WOULD_LOOP'}
if(Test-StreetDashboardShouldExitAfterExam -Choice OX -WasAutorun $false){throw 'MANUAL_EXAM_EXITS_INCORRECTLY'}
if(Test-StreetDashboardShouldExitAfterExam -Choice S -WasAutorun $true){throw 'OTHER_OPTION_EXITS_INCORRECTLY'}
if(-not([IO.File]::ReadAllText($dash)).Contains('DASHBOARD_AUTORUN_EXAM_CLEAN_RETURN')){throw 'AUTORUN_EXIT_NOT_WIRED'}
Write-Output 'R5_DASHBOARD_AUTORUN_RETURN_PASS'

$exam=Join-Path $root 'Application\RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1'
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($exam,[ref]$t,[ref]$e)
if(@($e).Count){throw 'EXAM_SCRIPT_SYNTAX_FAILED'}
foreach($name in @('Write-ExamLine','ConvertTo-ExamArgument','Invoke-ExamChild','Get-ExamJsonStdout','Invoke-ExamOpenClawRegistry','Invoke-ExamAgentsList','Invoke-ExamPluginCheck')){
    $fn=@($ast.FindAll({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true))
    if($fn.Count -ne 1){throw ('EXAM_CLI_FUNC_NOT_UNIQUE '+$name)}
    Invoke-Expression ([string]$fn[0].Extent.Text)
}
$script:RunRoot=Join-Path $root ('PortableDiagnostics\repairs\20261024-R5-overnight\cli-fixture-'+[guid]::NewGuid().ToString('N'))
$DriveRoot=$root
$PackRoot=Join-Path $root 'Application'
[void][IO.Directory]::CreateDirectory($script:RunRoot)
try{
    $stub=Join-Path $script:RunRoot 'openclaw-fixture.ps1'
    $code=@'
param([string]$Kind,[string]$Verb,[string]$Format)
if($Kind -eq 'agents'){
    [Console]::Out.WriteLine('[{"id":"street"},{"id":"louis"},{"id":"caine"}]')
}else{
    [Console]::Out.WriteLine('{"plugins":[{"id":"browser","status":"loaded","enabled":true},{"id":"web-readability","status":"loaded","enabled":true},{"id":"memory-wiki","status":"loaded","enabled":true}]}')
}
[Console]::Out.Flush()
Start-Sleep -Seconds 40
'@
    [IO.File]::WriteAllText($stub,$code,(New-Object Text.UTF8Encoding($false)))
    $OpenClawPath=$stub
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $agents=Invoke-ExamAgentsList
    if($agents.Status -ne 'WARN'){throw ('BOUNDED_AGENTS_STATUS_INVALID '+$agents.Status+' '+$agents.Detail)}
    Write-Output ('R5_CLI_AGENTS_JSON_VERIFIED_LIFECYCLE_WARN secs='+[Math]::Round($clock.Elapsed.TotalSeconds,1))
    $clock.Restart()
    $plugins=Invoke-ExamPluginCheck
    if($plugins.Status -ne 'WARN'){throw ('BOUNDED_PLUGINS_STATUS_INVALID '+$plugins.Status+' '+$plugins.Detail)}
    if($clock.Elapsed.TotalSeconds -gt 25){throw 'BOUNDED_PLUGIN_NOT_FAST_ENOUGH'}
    Write-Output ('R5_CLI_PLUGINS_JSON_VERIFIED_LIFECYCLE_WARN secs='+[Math]::Round($clock.Elapsed.TotalSeconds,1))
}finally{
    if(Test-Path -LiteralPath $script:RunRoot){Remove-Item -LiteralPath $script:RunRoot -Recurse -Force -ErrorAction Stop}
}
Write-Output 'R5_TARGETED_REPAIR_TEST_PASS'
