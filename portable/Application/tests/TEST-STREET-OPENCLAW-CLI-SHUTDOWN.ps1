$ErrorActionPreference='Stop'
$r=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$base=Join-Path $r ('PortableDiagnostics\test-openclaw-ipc-'+[guid]::NewGuid().ToString('N'))
$fake=Join-Path $base 'fake-cli'
$package=Join-Path $fake 'node_modules\openclaw'
[void][IO.Directory]::CreateDirectory($package)
[IO.File]::WriteAllText((Join-Path $fake 'openclaw.cmd'),('@echo off'+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
$entry=@'
const kind=process.argv[2];
process.stderr.write('FAKE_OPENCLAW_CHILD_PID='+process.pid+'\n');
if(kind==='agents'){
  process.stdout.write('[{"id":"street"},{"id":"louis"},{"id":"caine"}]\n');
}else if(kind==='plugins'){
  process.stdout.write('{"plugins":[{"id":"browser","status":"loaded","enabled":true},{"id":"web-readability","status":"loaded","enabled":true},{"id":"memory-wiki","status":"loaded","enabled":true}]}\n');
}
setInterval(()=>{},1000);
'@
[IO.File]::WriteAllText((Join-Path $package 'openclaw.mjs'),$entry,(New-Object Text.UTF8Encoding($false)))
$node=Join-Path $r 'Runtime\Node\node.exe'
$wrapper=Join-Path $r 'Application\tools\OPENCLAW-CLI-BOUNDED-PROBE.cjs'
$hook=Join-Path $r 'Application\tools\OPENCLAW-ONESHOT-IPC-EXIT.cjs'
& $node --check $wrapper
if($LASTEXITCODE -ne 0){throw 'WRAPPER_SYNTAX_FAILED'}
& $node --check $hook
if($LASTEXITCODE -ne 0){throw 'HOOK_SYNTAX_FAILED'}
foreach($kind in @('agents','plugins')){
  $out=Join-Path $base ('IPC-'+$kind+'.out.json')
  $err=Join-Path $base ('IPC-'+$kind+'.err.txt')
  $cliArgs='"'+$wrapper+'" '+$kind+' "'+(Join-Path $fake 'openclaw.cmd')+'"'
  $clock=[Diagnostics.Stopwatch]::StartNew()
  $p=Start-Process -FilePath $node -ArgumentList $cliArgs -NoNewWindow -WorkingDirectory $base -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -ErrorAction Stop
  $null=$p.Handle
  if(-not $p.WaitForExit(17000)){try{$p.Kill()}catch{};throw ('IPC_PROBE_HUNG '+$kind)}
  $clock.Stop()
  $text=[IO.File]::ReadAllText($out)
  $result=$text|ConvertFrom-Json -ErrorAction Stop
  $stderr=[IO.File]::ReadAllText($err)
  $id=[regex]::Match($stderr,'childPid=(\d+) ipc=true')
  if($p.ExitCode -ne 0 -or -not $id.Success -or -not $stderr.Contains('BOUNDED_OPENCLAW_COMPLETE_AND_EXITED')){throw ('IPC_CLEAN_EXIT_FAILED '+$kind+' code='+$p.ExitCode+' '+$stderr)}
  $childStillRunning=[bool](Get-Process -Id ([int]$id.Groups[1].Value) -ErrorAction SilentlyContinue)
  if($childStillRunning){throw ('IPC_CHILD_ORPHANED '+$kind+' PID='+$id.Groups[1].Value)}
  Write-Output ('IPC_CLEAN_EXIT_PASS '+$kind+' secs='+[math]::Round($clock.Elapsed.TotalSeconds,2)+' orphan=false bytes='+$text.Length)
}
Write-Output 'OPENCLAW_IPC_ONE_SHOT_TEST_PASS'
Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction Stop
