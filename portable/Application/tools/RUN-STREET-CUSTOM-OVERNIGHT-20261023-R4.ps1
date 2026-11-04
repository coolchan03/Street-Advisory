[CmdletBinding()]
param([ValidateRange(1,24)][int]$Hours=8)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$diag=Join-Path $root 'PortableDiagnostics\overnight-certification'
$runBase=Join-Path $root 'StreetAdvisoryData\overnight-exam'
$script:Started=Get-Date
$script:Launcher=$null
$script:LauncherError=''
$script:FinalStatus='STARTING'
$reportPath=Join-Path $diag 'CUSTOM-OVERNIGHT-20261023-R4-HANDOFF.txt'
$eventsPath=Join-Path $diag 'CUSTOM-OVERNIGHT-20261023-R4-events.txt'
$out=Join-Path $diag 'CUSTOM-OVERNIGHT-20261023-R4-console.stdout.txt'
$err=Join-Path $diag 'CUSTOM-OVERNIGHT-20261023-R4-console.stderr.txt'
$enc=New-Object Text.UTF8Encoding($false)
if(-not(Test-Path $diag)){[void][IO.Directory]::CreateDirectory($diag)}
function Add-CustomEvent([string]$Text){
    [IO.File]::AppendAllText($eventsPath,((Get-Date).ToString('o')+' '+$Text+[Environment]::NewLine),$enc)
}
function Get-CustomExamEvidence {
    $dirs=@(Get-ChildItem -LiteralPath $runBase -Directory -Filter 'run-*' -ErrorAction SilentlyContinue |
        Where-Object{$_.CreationTime -ge $script:Started.AddMinutes(-3)} | Sort-Object Name -Descending)
    if($dirs.Count -eq 0){return [pscustomobject]@{Path='';Source='none';State=$null}}
    $dir=$dirs[0].FullName
    $snapshots=@(Get-ChildItem -LiteralPath $dir -File -Filter 'run-state.snapshot-*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    $paths=@($snapshots|ForEach-Object{$_.FullName})+@((Join-Path $dir 'run-state.json'),(Join-Path $dir 'run-state.json.tmp'))
    foreach($p in $paths){
        try{
            $s=[IO.File]::ReadAllText($p,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$s.runId -eq (Split-Path -Leaf $dir).Substring(4)){
                $name=Split-Path -Leaf $p
                return [pscustomobject]@{Path=$dir;Source=$name;State=$s}
            }
        }catch{}
    }
    return [pscustomobject]@{Path=$dir;Source='unreadable';State=$null}
}
function Write-CustomHandoff {
    $ev=Get-CustomExamEvidence
    $state=$ev.State
    $rows=if($null -ne $state){@($state.stages|Where-Object{$null -ne $_})}else{@()}
    $pass=@($rows|Where-Object{$_.status -eq 'PASS'})
    $warn=@($rows|Where-Object{$_.status -eq 'WARN'})
    $fail=@($rows|Where-Object{$_.status -eq 'FAIL'})
    $skip=@($rows|Where-Object{$_.status -eq 'SKIP'})
    $expected=@('P2-03','P2-07S','P2-08S','P2-09S','P3-01','P3-04','P5-01','P5-02','P5-03')
    $seen=@($rows|ForEach-Object{[string]$_.id})
    $unrun=@($expected|Where-Object{$seen -notcontains $_})
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY CUSTOM OVERNIGHT OCTOBER 23-24, 2026')
    $lines.Add('Supervisor='+$script:FinalStatus+' | updated='+(Get-Date).ToString('o'))
    $lines.Add('Started='+$script:Started.ToString('o')+' | requestedHours='+$Hours)
    $lines.Add('P_ONLY_ROOT='+$root)
    $lines.Add('EXAM_RUN='+[string]$ev.Path)
    $lines.Add('CHECKPOINT_SOURCE='+[string]$ev.Source+' (snapshots preferred; historical .tmp is recovery-only)')
    $lines.Add('EXAM_STATE='+$(if($null -ne $state){[string]$state.status}else{'NOT_STARTED_OR_UNREADABLE'}))
    $lines.Add('RECORDED='+$rows.Count+' PASS='+$pass.Count+' WARN='+$warn.Count+' FAIL='+$fail.Count+' SKIP='+$skip.Count)
    $lines.Add('NOT_EXECUTED_REQUIRED='+$(if($unrun.Count){$unrun -join ', '}else{'none'}))
    $lines.Add('LAUNCH_ERROR='+$script:LauncherError)
    foreach($r in @($fail)+@($warn)){
        $detail=([string]$r.detail);if($detail.Length -gt 400){$detail=$detail.Substring(0,400)}
        $lines.Add(('{0} {1}: {2}' -f [string]$r.status,[string]$r.id,$detail))
    }
    $lines.Add('STARTUP_DIAGNOSTIC='+ (Join-Path $root 'PortableDiagnostics\startup\LATEST.txt'))
    $lines.Add('EXAM_REPORT='+$(if($ev.Path){Join-Path $ev.Path 'REPORT.txt'}else{'not generated'}))
    $lines.Add('CONSOLE_STDOUT='+$out)
    $lines.Add('CONSOLE_STDERR='+$err)
    $lines.Add('EVENTS='+$eventsPath)
    [IO.File]::WriteAllText($reportPath,($lines -join [Environment]::NewLine)+[Environment]::NewLine,$enc)
}
$env:STREET_ADVISORY_OVERNIGHT_ACCEPTANCE='1'
$env:STREET_ADVISORY_EXAM_HOURS=[string]$Hours
$env:STREET_ADVISORY_EXAM_RESUME='0'
$env:STREET_ADVISORY_AUTORUN='OVERNIGHT_EXAM'
$runner=Join-Path $root 'RUN-STREET-OVERNIGHT-EXAM.bat'
try{
    Write-CustomHandoff
    if(-not(Test-Path -LiteralPath $runner -PathType Leaf)){throw 'Overnight launcher BAT missing'}
    Add-CustomEvent ('LAUNCHING '+$runner)
    $script:Launcher=Start-Process -FilePath $env:ComSpec -ArgumentList @('/d','/c',('"'+$runner+'"')) -WorkingDirectory $root -RedirectStandardOutput $out -RedirectStandardError $err -WindowStyle Hidden -PassThru -ErrorAction Stop
    $null=$script:Launcher.Handle
    Add-CustomEvent ('LAUNCHER_PID='+$script:Launcher.Id)
    $script:FinalStatus='RUNNING'
    Write-CustomHandoff
    $deadline=$script:Started.AddHours($Hours+4)
    $nextCheckpoint=(Get-Date).AddMinutes(3)
    while(-not $script:Launcher.WaitForExit(10000)){
        if((Get-Date) -ge $deadline){
            $script:FinalStatus='DEADLINE_EXCEEDED_PROCESS_NOT_KILLED'
            Add-CustomEvent 'DEADLINE_EXCEEDED; preserving exam processes for manual review'
            break
        }
        if((Get-Date) -ge $nextCheckpoint){Write-CustomHandoff;$nextCheckpoint=(Get-Date).AddMinutes(3)}
    }
    if($script:Launcher.HasExited){
        $script:Launcher.Refresh()
        $exit=[int]$script:Launcher.ExitCode
        $script:FinalStatus=if($exit -eq 0){'PROCESS_EXIT_ZERO_CHECK_EXAM_STATE'}else{'PROCESS_EXIT_NONZERO_CHECK_FAILURES'}
        Add-CustomEvent ('LAUNCHER_EXIT='+$exit)
    }
}catch{
    $script:LauncherError=$_.Exception.Message
    $script:FinalStatus='SUPERVISOR_ERROR'
    Add-CustomEvent ('ERROR='+$script:LauncherError)
}finally{
    Write-CustomHandoff
    Add-CustomEvent ('SUPERVISOR_END='+$script:FinalStatus)
}
