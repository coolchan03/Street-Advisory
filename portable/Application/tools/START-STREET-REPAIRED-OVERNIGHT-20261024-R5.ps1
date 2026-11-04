[CmdletBinding()]
param([ValidateRange(1,24)][int]$Hours=8)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if(-not $root.StartsWith('P:\',[StringComparison]::OrdinalIgnoreCase)){throw 'RETEST_REQUIRES_P_DRIVE'}
$diag=Join-Path $root 'PortableDiagnostics\overnight-certification'
if(-not(Test-Path $diag)){[void][IO.Directory]::CreateDirectory($diag)}
$statusPath=Join-Path $diag 'RETEST-20261024-R5-SETUP.txt'
$sealLog=Join-Path $diag 'RETEST-20261024-R5-SEAL.txt'
$verifyLog=Join-Path $diag 'RETEST-20261024-R5-U3.txt'
$supervisorOut=Join-Path $diag 'RETEST-20261024-R5-supervisor.stdout.txt'
$supervisorErr=Join-Path $diag 'RETEST-20261024-R5-supervisor.stderr.txt'
$ps=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$enc=New-Object Text.UTF8Encoding($false)
function Note([string]$text) {
    $line=(Get-Date).ToString('o')+' '+$text
    [IO.File]::AppendAllText($statusPath,$line+[Environment]::NewLine,$enc)
    Write-Output $line
}
try {
    Note 'RETEST_ORCHESTRATOR_STARTED'
    foreach($rel in @('Application\lib\PortablePOnlyEnvironment.ps1',
                      'Application\lib\PortableSession.ps1',
                      'Application\tools\REPAIR-STREET-OPENCLAW-PONLY-FSSAFE.ps1',
                      'Application\tools\REPAIR-STREET-OPENCLAW-PONLY-ATOMIC.ps1',
                      'Application\tools\RUN-STREET-CUSTOM-OVERNIGHT-20261024-R5.ps1')) {
        $file=Join-Path $root $rel
        $tokens=$null;$errors=$null
        [Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)|Out-Null
        if(@($errors).Count){throw ('POWERSHELL_SOURCE_PARSE_FAIL '+$rel+': '+@($errors)[0].Message)}
    }
    Note 'SOURCE_PARSE_PASS'
    . (Join-Path $root 'Application\lib\SourceValidation.ps1')
    $gate=Test-StreetPowerShellSourceTree -Root (Join-Path $root 'Application')
    if(-not [bool]$gate.Success){
        $firstError=@($gate.Issues|Select-Object -First 1)
        throw ('FULL_SOURCE_GATE_FAILED: '+[string]$gate.ErrorCount+' problem(s); '+$(if($firstError.Count){[string]$firstError[0].Code+' '+[string]$firstError[0].File+':'+[string]$firstError[0].Line}else{'details unavailable'}))
    }
    Note ('FULL_SOURCE_GATE_PASS files='+$gate.FileCount)
    $repair=Join-Path $root 'Application\tools\REPAIR-STREET-OPENCLAW-PONLY-FSSAFE.ps1'
    & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File $repair -PortableRoot $root
    if($LASTEXITCODE -ne 0){throw 'FSSAFE_PATCH_VERIFICATION_FAILED'}
    & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'Application\tools\REPAIR-STREET-OPENCLAW-PONLY-ATOMIC.ps1') -PortableRoot $root
    if($LASTEXITCODE -ne 0){throw 'FSSAFE_ATOMIC_PATCH_VERIFICATION_FAILED'}
    $node=Join-Path $root 'Runtime\Node\node.exe'
    & $node --check (Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe\dist\root-impl.js')
    if($LASTEXITCODE -ne 0){throw 'FSSAFE_NODE_SYNTAX_FAILED'}
    & $node --check (Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe\dist\replace-file.js')
    if($LASTEXITCODE -ne 0){throw 'FSSAFE_ATOMIC_NODE_SYNTAX_FAILED'}
    $boundedCliProbe=Join-Path $root 'Application\tools\OPENCLAW-CLI-BOUNDED-PROBE.cjs'
    & $node --check $boundedCliProbe
    if($LASTEXITCODE -ne 0){throw 'OPENCLAW_BOUNDED_CLI_NODE_SYNTAX_FAILED'}
    Note 'BOUNDED_CLI_NODE_SYNTAX_PASS'
    Note 'FSSAFE_PONLY_PATCH_VERIFIED'
    Note 'SEAL_STARTED'
    & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'Maintenance\SEAL-STREET-DRIVE.ps1') -NoTidy -NoPause *> $sealLog
    if($LASTEXITCODE -ne 0){throw ('SEAL_FAILED; inspect '+$sealLog)}
    Note 'SEAL_PASS'
    Note 'FULL_U3_STARTED'
    & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'VERIFY-STREET-PORTABLE.ps1') -NoPause -ShowProgress *> $verifyLog
    if($LASTEXITCODE -ne 0){throw ('FULL_U3_FAILED; inspect '+$verifyLog)}
    Note 'FULL_U3_PASS'
    $supervisor=Join-Path $root 'Application\tools\RUN-STREET-CUSTOM-OVERNIGHT-20261024-R5.ps1'
    $launchArguments='-NoLogo -NoProfile -ExecutionPolicy Bypass -File "'+$supervisor+'" -Hours '+$Hours
    $child=Start-Process -FilePath $ps -ArgumentList $launchArguments -WorkingDirectory $root -WindowStyle Hidden -RedirectStandardOutput $supervisorOut -RedirectStandardError $supervisorErr -PassThru -ErrorAction Stop
    $null=$child.Handle
    Start-Sleep -Seconds 4
    $child.Refresh()
    if($child.HasExited){throw ('SUPERVISOR_EXITED_IMMEDIATELY code='+$child.ExitCode)}
    Note ('CUSTOM_EXAM_SUPERVISOR_LAUNCHED PID='+$child.Id+' hours='+$Hours)
    Note ('EXAM_HANDOFF='+ (Join-Path $diag 'CUSTOM-OVERNIGHT-20261024-R5-HANDOFF.txt'))
    exit 0
} catch {
    Note ('RETEST_SETUP_FAILED: '+$_.Exception.Message)
    throw
}
