[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$repair=Join-Path $root 'PortableDiagnostics\repairs\20261025-R7-live-learning'
$mod=Join-Path $root 'Application\lib\RoleRunner.ps1'
$direct=Join-Path $root 'Application\lib\DirectOllama.ps1'
$dash=Join-Path $root 'Application\Street-Advisory-Dashboard.ps1'
foreach($file in @($mod,$direct,$dash,(Join-Path $root 'WATCH-STREET-LEARNING.ps1'))){
    $t=$null;$err=$null
    [Management.Automation.Language.Parser]::ParseFile($file,[ref]$t,[ref]$err)|Out-Null
    if(@($err).Count){throw ('R7_SYNTAX '+$file+' '+$err[0].Message)}
}
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($mod,[ref]$t,[ref]$e)
$fn=@($ast.FindAll({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-StreetSafeOllamaHttp500RecoveryContext'},$true))
if($fn.Count -ne 1){throw 'RECOVERY_SELECTOR_MISSING'}
Invoke-Expression ([string]$fn[0].Extent.Text)
if((Get-StreetSafeOllamaHttp500RecoveryContext -CurrentContextTokens 16384 -EstimatedRequiredTokens 10200) -ne 12288){throw 'SERVER_500_SAFE_CONTEXT_NOT_REDUCED'}
if((Get-StreetSafeOllamaHttp500RecoveryContext -CurrentContextTokens 16384 -EstimatedRequiredTokens 12900) -ne 16384){throw 'SERVER_500_PACKET_UNSAFE_DOWNSHIFT'}
if((Get-StreetSafeOllamaHttp500RecoveryContext -CurrentContextTokens 12288 -EstimatedRequiredTokens 9000) -ne 12288){throw 'SERVER_500_BELOW_MINIMUM'}
Write-Output 'R7_HTTP500_BOUNDED_CONTEXT_SELECTOR_PASS'
$src=[IO.File]::ReadAllText($direct)
if(-not $src.Contains('Get-StreetDirectOllamaHttpFailureDetail -Exception $_.Exception')){throw 'R7_OLLAMA_HTTP_ERROR_BODY_NOT_WIRED'}
$dashSrc=[IO.File]::ReadAllText($dash)
if(-not $dashSrc.Contains("SUPERVISED_LEARNING") -or -not $dashSrc.Contains("DASHBOARD_SUPERVISED_LOOP_CLEAN_RETURN")){throw 'R7_SUPERVISED_DASHBOARD_AUTORUN_NOT_WIRED'}
Write-Output 'R7_LIVE_DASHBOARD_AUTORUN_PASS'
$node=Join-Path $root 'Runtime\Node\node.exe'
$wrapper=Join-Path $root 'Application\tools\OPENCLAW-CLI-BOUNDED-PROBE.cjs'
$hook=Join-Path $root 'Application\tools\OPENCLAW-ONESHOT-IPC-EXIT.cjs'
& $node --check $wrapper
if($LASTEXITCODE -ne 0){throw 'R7_NODE_WRAPPER_PARSE'}
& $node --check $hook
if($LASTEXITCODE -ne 0){throw 'R7_NODE_HOOK_PARSE'}
$fake=Join-Path $repair ('exit1-fixture-'+[guid]::NewGuid().ToString('N'))
$pkg=Join-Path $fake 'node_modules\openclaw'
[void][IO.Directory]::CreateDirectory($pkg)
[IO.File]::WriteAllText((Join-Path $fake 'openclaw.cmd'),'@echo off'+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
$entry=@'
import fs from 'node:fs';
const bad=fs.existsSync(new URL('./invalid.flag',import.meta.url));
const kind=process.argv[2];
const payload=bad ? '{invalid' : kind==='agents'
    ? '[{"id":"street"},{"id":"louis"},{"id":"caine"}]'
    : '{"plugins":[{"id":"browser","status":"loaded","enabled":true},{"id":"web-readability","status":"loaded","enabled":true},{"id":"memory-wiki","status":"loaded","enabled":true}]}';
process.stdout.write(payload+'\n',()=>process.exit(1));
'@
[IO.File]::WriteAllText((Join-Path $pkg 'openclaw.mjs'),$entry,(New-Object Text.UTF8Encoding($false)))
try{
  foreach($kind in @('agents','plugins')){
    $out=Join-Path $fake ($kind+'.json')
    $stderr=Join-Path $fake ($kind+'.err.txt')
    $cliArgs='"'+$wrapper+'" '+$kind+' "'+(Join-Path $fake 'openclaw.cmd')+'"'
    $proc=Start-Process -FilePath $node -ArgumentList $cliArgs -WorkingDirectory $fake -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $stderr -PassThru -ErrorAction Stop
    $null=$proc.Handle
    if(-not $proc.WaitForExit(85000)){throw ('R7_EXIT1_HANG '+$kind)}
    if($proc.ExitCode -ne 0){throw ('R7_EXIT1_NOT_RECOVERED '+$kind+' '+[IO.File]::ReadAllText($stderr))}
    $parsed=[IO.File]::ReadAllText($out)|ConvertFrom-Json
    if($kind -eq 'agents' -and @($parsed).Count -ne 3){throw 'R7_AGENTS_INCOMPLETE'}
    if($kind -eq 'plugins' -and @($parsed.plugins).Count -ne 3){throw 'R7_PLUGINS_INCOMPLETE'}
    $info=[IO.File]::ReadAllText($stderr)
    if(-not $info.Contains('BOUNDED_OPENCLAW_COMPLETE_AND_EXITED')){throw 'R7_NO_CLEAN_EXIT_MARKER'}
    $m=[regex]::Match($info,'childPid=(\d+)')
    if(-not $m.Success){throw 'R7_MISSING_CHILD_PID'}
    if(Get-Process -Id ([int]$m.Groups[1].Value) -ErrorAction SilentlyContinue){throw 'R7_IPC_ORPHAN'}
    Write-Output ('R7_OPENCLAW_VALID_JSON_EXIT1_RECOVERED '+$kind)
  }
  [IO.File]::WriteAllText((Join-Path $pkg 'invalid.flag'),'1')
  $badOut=Join-Path $fake 'invalid.out'
  $badErr=Join-Path $fake 'invalid.err'
  $badArgs='"'+$wrapper+'" agents "'+(Join-Path $fake 'openclaw.cmd')+'"'
  $bad=Start-Process -FilePath $node -ArgumentList $badArgs -WorkingDirectory $fake -NoNewWindow -RedirectStandardOutput $badOut -RedirectStandardError $badErr -PassThru -ErrorAction Stop
  $null=$bad.Handle
  if(-not $bad.WaitForExit(85000)){throw 'R7_INVALID_CHILD_HANG'}
  if($bad.ExitCode -eq 0){throw 'R7_INVALID_JSON_WRONGLY_ACCEPTED'}
  Write-Output 'R7_OPENCLAW_INVALID_JSON_FAIL_CLOSED'
}finally{
  if(Test-Path -LiteralPath $fake){Remove-Item -LiteralPath $fake -Recurse -Force -ErrorAction SilentlyContinue}
}
Write-Output 'R7_FOCUSED_REPAIRS_PASS'
