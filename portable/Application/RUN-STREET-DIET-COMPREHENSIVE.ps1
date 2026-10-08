[CmdletBinding()]
param(
    [ValidateRange(1.5,4.5)][double]$Hours=3,
    [ValidateSet('Regular','Portable','Both')][string]$Mode='Both',
    [string]$PortableRoot='',
    [ValidateRange(0,30)][double]$WaitForIdleMinutes=5,
    [switch]$RequestSafeStop,
    [switch]$PreserveActiveWork,
    [switch]$RetestLastFailures,
    [string]$RetestSummaryPath='',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$script:ControllerExitCode=1
$script:LastStage='BOOTSTRAP'
$script:BootstrapCrashLatest=''
$script:BootstrapLatest=''
$script:RunRoot=''
$script:LogRoot=''
$script:SummaryJson=''
$script:SummaryText=''
$script:FailuresText=''
$script:RunLog=''
$script:LatestPath=''
$script:FatalError=''
$script:AdmissionBlocked=$false
$script:AdmissionReason=''
$script:SupportBundle=''
$script:SupportBundleTimeoutMinutes=2.0
$script:SupportBundleMaxInputBytes=268435456
$script:RetestSourceSummary=''
[string[]]$script:RetestTargets=@()
[string[]]$script:RetestPrerequisites=@()
$script:RetestNothingToRun=$false
$script:LatestSummaryPointer=''
$script:LastFailedSummaryPointer=''

function Write-DietEmergencyReceipt {
    param(
        [string]$Phase='UNKNOWN',
        [string]$Message='',
        [int]$ControllerExitCode=1
    )
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY DIET COMPREHENSIVE EMERGENCY RECEIPT')
    $lines.Add('time='+(Get-Date).ToString('o'))
    $lines.Add('phase='+$Phase)
    $lines.Add('lastStage='+[string]$script:LastStage)
    $lines.Add('controllerExitCode='+[string]$ControllerExitCode)
    $lines.Add('message='+[string]$Message)
    $lines.Add('runRoot='+[string]$script:RunRoot)
    $lines.Add('runLog='+[string]$script:RunLog)
    $lines.Add('summaryText='+[string]$script:SummaryText)
    $lines.Add('failuresText='+[string]$script:FailuresText)
    $targets=New-Object 'System.Collections.Generic.List[string]'
    if(-not[string]::IsNullOrWhiteSpace($script:BootstrapCrashLatest)){$targets.Add($script:BootstrapCrashLatest)}
    foreach($base in @($env:LOCALAPPDATA,$env:TEMP,[IO.Path]::GetTempPath())){
        if([string]::IsNullOrWhiteSpace([string]$base)){continue}
        try{$targets.Add((Join-Path ([IO.Path]::GetFullPath([string]$base)) 'StreetAdvisoryAI\dashboard\diet-certification\CRASH-LATEST.txt'))}catch{}
    }
    $written=''
    foreach($target in @($targets.ToArray()|Select-Object -Unique)){
        if([string]::IsNullOrWhiteSpace([string]$target)){continue}
        try{
            $parent=Split-Path -Parent $target
            if(-not[string]::IsNullOrWhiteSpace($parent)){[IO.Directory]::CreateDirectory($parent)|Out-Null}
            [IO.File]::WriteAllLines($target,$lines.ToArray(),(New-Object Text.UTF8Encoding($false)))
            if([string]::IsNullOrWhiteSpace($written)){$written=$target}
        }catch{}
    }
    return $written
}

# BOOTSTRAP receipt exists before source validation so runtime/bootstrap failures survive.
try{
    $bootstrapBase=if(-not[string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)){$env:LOCALAPPDATA}elseif(-not[string]::IsNullOrWhiteSpace($env:TEMP)){$env:TEMP}else{[IO.Path]::GetTempPath()}
    $bootstrapRoot=Join-Path ([IO.Path]::GetFullPath($bootstrapBase)) 'StreetAdvisoryAI\dashboard\diet-certification'
    [IO.Directory]::CreateDirectory($bootstrapRoot)|Out-Null
    $script:BootstrapCrashLatest=Join-Path $bootstrapRoot 'CRASH-LATEST.txt'
    $script:BootstrapLatest=Join-Path $bootstrapRoot 'BOOTSTRAP-LATEST.txt'
    try{if(Test-Path -LiteralPath $script:BootstrapCrashLatest -PathType Leaf){Remove-Item -LiteralPath $script:BootstrapCrashLatest -Force -ErrorAction SilentlyContinue}}catch{}
    [IO.File]::WriteAllText($script:BootstrapLatest,('BOOTSTRAP START '+(Get-Date).ToString('o')+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))

    $script:LastStage='BOOTSTRAP-SOURCE-VALIDATION'
    $PackRoot=[IO.Path]::GetFullPath($PSScriptRoot)
    # A live portable appliance stores the certified controller at <portable>\Application
    # rather than the extracted source-package layout <package>\app\Street-Advisory-Core.
    # In that layout, portable-integrity.json is the authoritative seal; do not reject
    # the real USB application merely because it is not a source ZIP extraction.
    $script:LivePortableApplicationRoot=''
    $portableParent=[IO.Path]::GetFullPath((Join-Path $PackRoot '..'))
    $expectedPortableApplication=[IO.Path]::GetFullPath((Join-Path $portableParent 'Application'))
    if($PackRoot -ceq $expectedPortableApplication -and (Test-Path -LiteralPath (Join-Path $portableParent 'portable-runtime.json') -PathType Leaf)){
        $script:LivePortableApplicationRoot=$portableParent
    }
    $sourceValidationPath=Join-Path $PackRoot 'lib\SourceValidation.ps1'
    if(-not(Test-Path -LiteralPath $sourceValidationPath -PathType Leaf)){throw 'Diet certification source gate missing: lib\SourceValidation.ps1'}
    . $sourceValidationPath
    [void](Assert-StreetPowerShellSourceTree -Root $PackRoot)

    $script:LastStage='BOOTSTRAP-LIBRARIES'
    foreach($lib in @('ReleaseProfile.ps1','AtomicFiles.ps1','PathCompat.ps1','HostAdapter.ps1','ControllerLock.ps1','PortableSession.ps1','RuntimeTelemetry.ps1','ReliabilityGuard.ps1','Certification.ps1')){. (Join-Path $PackRoot ('lib\'+$lib))}

    $script:LastStage='BOOTSTRAP-RUNTIME'
    $PowerShellExe=Get-StreetPowerShellExecutable
    $StateBase=Get-StreetAdvisoryHome
    $CertificationRoot=Join-Path ([IO.Path]::GetFullPath($StateBase)) 'dashboard\diet-certification'
    New-Item -ItemType Directory -Path $CertificationRoot -Force|Out-Null
    $script:BootstrapCrashLatest=Join-Path $CertificationRoot 'CRASH-LATEST.txt'
    $runId=((Get-Date).ToString('yyyyMMdd-HHmmss-fff')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
    $script:RunRoot=Join-Path $CertificationRoot $runId
    $script:LogRoot=Join-Path $script:RunRoot 'stages'
    New-Item -ItemType Directory -Path $script:LogRoot -Force|Out-Null
    $script:SummaryJson=Join-Path $script:RunRoot 'SUMMARY.json'
    $script:SummaryText=Join-Path $script:RunRoot 'SUMMARY.txt'
    $script:FailuresText=Join-Path $script:RunRoot 'FAILURES.txt'
    $script:RunLog=Join-Path $script:RunRoot 'RUN.log'
    $script:LatestPath=Join-Path $CertificationRoot 'LATEST.txt'
    $script:LatestSummaryPointer=Join-Path $CertificationRoot 'LATEST-SUMMARY.json'
    $script:LastFailedSummaryPointer=Join-Path $CertificationRoot 'LAST-FAILED-SUMMARY.json'
    $script:DietStarted=Get-Date
    $script:DietDeadline=$script:DietStarted.AddHours($Hours)
    $script:FinalReserveMinutes=12.0
    $script:DietStages=New-Object 'System.Collections.Generic.List[object]'
    $script:PortableResolvedRoot=''
    $script:PortableInstanceId=''
    $script:PortableManifest=$null
    $script:PortableProductionStartupPassed=$false
    $script:SupportBundle=''
    $script:FatalError=''
    $script:ContainmentSafe=$true
    $script:ContainmentDetail=''
    $script:LastStage='BOOTSTRAP-COMPLETE'
    [IO.File]::WriteAllText($script:BootstrapLatest,('BOOTSTRAP PASS '+(Get-Date).ToString('o')+' runRoot='+$script:RunRoot+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
}catch{
    $script:FatalError='BOOTSTRAP: '+$_.Exception.Message
    $script:ControllerExitCode=1
    $receipt=Write-DietEmergencyReceipt -Phase 'BOOTSTRAP' -Message $script:FatalError -ControllerExitCode 1
    Write-Host ''
    Write-Host 'STREET ADVISORY DIET COMPREHENSIVE - BOOTSTRAP FAILED' -ForegroundColor Red
    Write-Host $script:FatalError -ForegroundColor Red
    if(-not[string]::IsNullOrWhiteSpace($receipt)){Write-Host ('Crash receipt: '+$receipt)}
    exit 1
}

function Write-DietLine {
    param([Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Message)
    $line=((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')+' ['+$Status+'] '+$Message)
    Write-Host $line -ForegroundColor $(switch($Status){'PASS'{'Green'}'FAIL'{'Red'}'WARN'{'Yellow'}'RUNNING'{'Cyan'}default{'Gray'}})
    try{[IO.File]::AppendAllText($script:RunLog,$line+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))}catch{}
}

function Get-DietRemainingMinutes {
    return [Math]::Max(0.0,($script:DietDeadline-(Get-Date)).TotalMinutes)
}

function Get-DietBoundedTail {
    param([string]$Path,[int]$Lines=20,[int]$MaxChars=4000)
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    try{$rows=@(Get-Content -LiteralPath $Path -Tail $Lines -Encoding UTF8 -ErrorAction Stop);$text=($rows -join ' | ')}catch{return ''}
    $text=($text -replace '(?i)(Authorization:\s*Bearer\s+)[^\s]+','$1***')
    $text=($text -replace '(?i)([?&](?:token|auth|api[_-]?key|key)=)[^&\s]+','$1***')
    $text=($text -replace '[\r\n\t ]+',' ').Trim()
    if($text.Length -gt $MaxChars){$text=$text.Substring(0,$MaxChars)+'...'}
    return $text
}

function Get-DietFailureDigest {
    param([string]$Path,[ValidateRange(1,20)][int]$MaxMatches=8,[ValidateRange(200,6000)][int]$MaxChars=2200)
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    try{$rows=@(Select-String -LiteralPath $Path -Pattern '^\[FAIL\]' -ErrorAction Stop|Select-Object -Last $MaxMatches|ForEach-Object{$_.Line})}catch{return ''}
    if($rows.Count -eq 0){return ''}
    $text=(($rows -join ' | ') -replace '(?i)(Authorization:\s*Bearer\s+)[^\s]+','$1***')
    $text=($text -replace '(?i)([?&](?:token|auth|api[_-]?key|key)=)[^&\s]+','$1***')
    $text=($text -replace '[\r\n\t ]+',' ').Trim()
    if($text.Length -gt $MaxChars){$text=$text.Substring(0,$MaxChars)+'...'}
    return $text
}

function Add-DietStageRecord {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Status,
        [bool]$Mandatory=$true,
        [double]$ElapsedSeconds=0,
        [int]$ExitCode=-1,
        [string]$Detail='',
        [string]$StdOutPath='',
        [string]$StdErrPath='',
        [bool]$TimedOut=$false
    )
    $record=[pscustomobject][ordered]@{
        name=$Name;status=$Status;mandatory=$Mandatory;elapsedSeconds=[Math]::Round($ElapsedSeconds,3);exitCode=$ExitCode;timedOut=$TimedOut;detail=[string]$Detail;diagnosticTail=[string]$Detail;stdoutLog=$StdOutPath;stderrLog=$StdErrPath;completedAt=(Get-Date).ToString('o')
    }
    [void]$script:DietStages.Add($record)
    return $record
}

function Add-DietBudgetOmission {
    param([string]$Name,[bool]$Mandatory,[string]$Reason='')
    $detail='NOT_RUN_TIME_BUDGET'
    if(-not[string]::IsNullOrWhiteSpace($Reason)){$detail+=': '+$Reason}
    Write-DietLine WARN ($Name+' | '+$detail)
    return (Add-DietStageRecord -Name $Name -Status 'NOT_RUN_TIME_BUDGET' -Mandatory $Mandatory -Detail $detail)
}

function Add-DietBlockedStage {
    param([string]$Name,[bool]$Mandatory,[string]$Reason)
    Write-DietLine WARN ($Name+' | BLOCKED_UPSTREAM: '+$Reason)
    return (Add-DietStageRecord -Name $Name -Status 'BLOCKED_UPSTREAM' -Mandatory $Mandatory -Detail ('BLOCKED_UPSTREAM: '+$Reason))
}

function Invoke-DietPowerShellStage {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [ValidateRange(1,120)][double]$CeilingMinutes=10,
        [ValidateRange(0,120)][double]$MinimumStartMinutes=1,
        [bool]$Mandatory=$true,
        [hashtable]$Environment=@{},
        [string]$WorkingDirectory='',
        [string]$HeartbeatFile='',
        [switch]$UseFinalReserve
    )
    $script:LastStage=$Name
    if(-not $script:ContainmentSafe -and $Name -ne 'D98-SUPPORT-BUNDLE'){
        return (Add-DietBlockedStage -Name $Name -Mandatory $Mandatory -Reason ('RUNTIME_CONTAINMENT_UNRESOLVED: '+$script:ContainmentDetail+' No further process-sensitive Diet stage will start; evidence packaging remains allowed.'))
    }
    $remaining=Get-DietRemainingMinutes
    $available=if($UseFinalReserve){$remaining}else{$remaining-$script:FinalReserveMinutes}
    if($available -lt $MinimumStartMinutes){return (Add-DietBudgetOmission -Name $Name -Mandatory $Mandatory -Reason ('remaining='+[Math]::Round($remaining,1)+'m; final reserve='+[string]$script:FinalReserveMinutes+'m'))}
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){
        Write-DietLine FAIL ($Name+' | script missing: '+$ScriptPath)
        return (Add-DietStageRecord -Name $Name -Status 'FAIL' -Mandatory $Mandatory -Detail ('Script missing: '+$ScriptPath))
    }
    $effectiveMinutes=[Math]::Max(1.0,[Math]::Min($CeilingMinutes,$available))
    $safeName=($Name -replace '[^A-Za-z0-9._-]','_')
    $stageDir=Join-Path $script:LogRoot $safeName
    New-Item -ItemType Directory -Path $stageDir -Force|Out-Null
    $stdoutPath=Join-Path $stageDir 'stdout.log'
    $stderrPath=Join-Path $stageDir 'stderr.log'
    $processArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',[IO.Path]::GetFullPath($ScriptPath))+@($Arguments)
    $nativeArgs=(@($processArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
    $params=@{FilePath=$PowerShellExe;ArgumentList=$nativeArgs;PassThru=$true;RedirectStandardOutput=$stdoutPath;RedirectStandardError=$stderrPath;ErrorAction='Stop'}
    if([string]::IsNullOrWhiteSpace($WorkingDirectory)){$params.WorkingDirectory=(Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath)))}else{$params.WorkingDirectory=[IO.Path]::GetFullPath($WorkingDirectory)}
    $oldEnv=@{}
    foreach($key in @($Environment.Keys)){$oldEnv[$key]=[Environment]::GetEnvironmentVariable([string]$key,'Process');[Environment]::SetEnvironmentVariable([string]$key,[string]$Environment[$key],'Process')}
    $proc=$null;$clock=[Diagnostics.Stopwatch]::StartNew();$timedOut=$false;$startUtc='';$exitCode=-1;$lastNotice=-30
    try{
        Write-DietLine RUNNING ($Name+' starting | ceiling='+[Math]::Round($effectiveMinutes,1)+'m | remaining='+[Math]::Round($remaining,1)+'m')
        $proc=Start-Process @params
        [void](Register-StreetOwnedChildWithJobObject -Process $proc)
        try{$startUtc=$proc.StartTime.ToUniversalTime().ToString('o')}catch{$startUtc=''}
        while(-not[bool]$proc.HasExited){
            $elapsed=[int][Math]::Floor($clock.Elapsed.TotalSeconds)
            if($elapsed-$lastNotice -ge 30){
                $message=$Name+' still active; elapsed='+[Math]::Round($clock.Elapsed.TotalMinutes,1)+'m'
                Write-DietLine RUNNING $message
                $lastNotice=$elapsed
                # Liveness never synchronously reads the USB/device under test. Activity is host-local stdout only.
                $activity=Get-DietBoundedTail -Path $stdoutPath -Lines 1 -MaxChars 500
                if(-not[string]::IsNullOrWhiteSpace($activity)){Write-DietLine INFO ($Name+' activity='+$activity)}
            }
            if($clock.Elapsed.TotalMinutes -ge $effectiveMinutes -or (Get-Date) -ge $script:DietDeadline){$timedOut=$true;break}
            try{[void]$proc.WaitForExit(500)}catch{Start-Sleep -Milliseconds 500}
        }
        if($timedOut -and $null -ne $proc -and -not[bool]$proc.HasExited){
            Write-DietLine WARN ($Name+' exceeded its bounded time; stopping only its owned process tree.')
            try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $startUtc -GraceMilliseconds 1000)}catch{try{$proc.Kill()}catch{}}
            try{[void]$proc.WaitForExit(3000)}catch{}
            try{
                $proc.Refresh()
                if(-not[bool]$proc.HasExited){
                    $script:ContainmentSafe=$false
                    $script:ContainmentDetail=('Timed-out owned Diet child PID '+[string]$proc.Id+' did not confirm exit after identity-safe cleanup and bounded wait; stage='+$Name)
                    Write-DietLine FAIL ('RUNTIME_CONTAINMENT_UNRESOLVED | '+$script:ContainmentDetail)
                }
            }catch{
                $script:ContainmentSafe=$false
                $script:ContainmentDetail=('Timed-out Diet child exit state could not be proven after cleanup; stage='+$Name+'; '+[string]$_.Exception.Message)
                Write-DietLine FAIL ('RUNTIME_CONTAINMENT_UNRESOLVED | '+$script:ContainmentDetail)
            }
        }
        if($null -ne $proc -and [bool]$proc.HasExited){try{$exitCode=[int]$proc.ExitCode}catch{$exitCode=-1}}
    }catch{
        $detail='Stage launcher failed: '+$_.Exception.Message
        if($null -ne $proc -and -not[bool]$proc.HasExited){
            if(-not[string]::IsNullOrWhiteSpace($startUtc)){
                try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $startUtc -GraceMilliseconds 1000)}catch{try{$proc.Kill()}catch{}}
            }else{
                try{$proc.Kill()}catch{}
            }
            try{[void]$proc.WaitForExit(3000)}catch{}
            try{$proc.Refresh();if(-not[bool]$proc.HasExited){$script:ContainmentSafe=$false;$script:ContainmentDetail=('Diet launcher exception left owned PID '+[string]$proc.Id+' alive; stage='+$Name)}}catch{$script:ContainmentSafe=$false;$script:ContainmentDetail=('Diet launcher exception process state could not be proven; stage='+$Name)}
        }
        if(-not $script:ContainmentSafe){$detail+=' | RUNTIME_CONTAINMENT_UNRESOLVED: '+$script:ContainmentDetail}
        Write-DietLine FAIL ($Name+' | '+$detail)
        return (Add-DietStageRecord -Name $Name -Status 'FAIL' -Mandatory $Mandatory -ElapsedSeconds $clock.Elapsed.TotalSeconds -ExitCode $exitCode -Detail $detail -StdOutPath $stdoutPath -StdErrPath $stderrPath)
    }finally{
        $clock.Stop()
        if($null -ne $proc){$proc.Dispose()}
        foreach($key in @($Environment.Keys)){[Environment]::SetEnvironmentVariable([string]$key,$oldEnv[$key],'Process')}
    }
    $stdoutTail=Get-DietBoundedTail -Path $stdoutPath -Lines 18 -MaxChars 2600
    $stderrTail=Get-DietBoundedTail -Path $stderrPath -Lines 18 -MaxChars 2600
    $detail=(($stderrTail,$stdoutTail|Where-Object{-not[string]::IsNullOrWhiteSpace($_)}) -join ' | ')
    if([string]::IsNullOrWhiteSpace($detail)){$detail='No child diagnostic text was emitted.'}
    if($timedOut){$status='TIMEOUT';$detail=('Bounded timeout after '+[Math]::Round($clock.Elapsed.TotalMinutes,1)+'m. '+$detail)}elseif($exitCode -eq 0){$status='PASS'}else{$status='FAIL';$detail=('Child exit='+[string]$exitCode+'. '+$detail)}
    if($status -in @('FAIL','TIMEOUT')){
        $failureDigest=Get-DietFailureDigest -Path $stdoutPath
        if(-not[string]::IsNullOrWhiteSpace($failureDigest)){$detail+=' | failures='+$failureDigest}
    }
    Write-DietLine $status ($Name+' | '+$detail)
    return (Add-DietStageRecord -Name $Name -Status $status -Mandatory $Mandatory -ElapsedSeconds $clock.Elapsed.TotalSeconds -ExitCode $exitCode -Detail $detail -StdOutPath $stdoutPath -StdErrPath $stderrPath -TimedOut:$timedOut)
}


function Resolve-DietRetestSourceSummary {
    if(-not[string]::IsNullOrWhiteSpace($RetestSummaryPath)){
        $explicit=[IO.Path]::GetFullPath($RetestSummaryPath)
        if(-not(Test-Path -LiteralPath $explicit -PathType Leaf)){throw ('Retest summary does not exist: '+$explicit)}
        return $explicit
    }
    foreach($pointer in @($script:LatestSummaryPointer,$script:LastFailedSummaryPointer)){
        if(-not[string]::IsNullOrWhiteSpace([string]$pointer) -and (Test-Path -LiteralPath $pointer -PathType Leaf)){return [IO.Path]::GetFullPath($pointer)}
    }
    $candidates=@(Get-ChildItem -LiteralPath $CertificationRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object{[IO.Path]::GetFullPath($_.FullName) -ne [IO.Path]::GetFullPath($script:RunRoot)} |
        Sort-Object LastWriteTimeUtc -Descending)
    foreach($dir in $candidates){
        $candidate=Join-Path $dir.FullName 'SUMMARY.json'
        if(Test-Path -LiteralPath $candidate -PathType Leaf){return [IO.Path]::GetFullPath($candidate)}
    }
    return ''
}

function Get-DietRetestSelection {
    param([Parameter(Mandatory=$true)][string]$SummaryPath)
    $summary=Read-StreetJsonBounded -Path $SummaryPath -MaximumBytes 16777216 -Description 'prior Diet certification summary for failed-stage retest'
    $unresolvedStatuses=@('FAIL','TIMEOUT','BLOCKED_UPSTREAM','NOT_RUN_TIME_BUDGET')
    $targets=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach($stage in @($summary.stages)){
        $name=[string]$stage.name
        $status=[string]$stage.status
        if(-not[string]::IsNullOrWhiteSpace($name) -and $status -in $unresolvedStatuses){[void]$targets.Add($name)}
    }
    $prerequisites=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if($targets.Count -gt 0){
        [void]$prerequisites.Add('D00-PACKAGE-VERIFY')
        [void]$prerequisites.Add('D01-SOURCE-GATE')
    }
    $portableRecoverySignals=@(
        'D09-PORTABLE-ROOT-IDENTITY','D10-PORTABLE-U5-CONTROL-LAYER','D11-PORTABLE-U4-CERTIFICATION',
        'D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP',
        'D15-PORTABLE-QUICK-FOLLOWUP','D60-MANAGED-WEBONLY-END-TO-END','D61-OPENCLAW-LIVE-CHAT',
        'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT','D90-FINAL-RUNTIME-READINESS'
    )
    $needsPortableRecovery=$false
    foreach($name in $portableRecoverySignals){if($targets.Contains($name)){$needsPortableRecovery=$true;break}}
    if($needsPortableRecovery){
        foreach($name in @('D09-PORTABLE-ROOT-IDENTITY','D10-PORTABLE-U5-CONTROL-LAYER','D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP')){
            if(-not $targets.Contains($name)){[void]$prerequisites.Add($name)}
        }
    }
    [pscustomobject][ordered]@{
        summaryPath=[IO.Path]::GetFullPath($SummaryPath)
        priorStatus=[string]$summary.status
        targets=@($targets|Sort-Object)
        prerequisites=@($prerequisites|Sort-Object)
        portableRecoveryNeeded=$needsPortableRecovery
    }
}

function Initialize-DietRetestSelection {
    $script:RetestSourceSummary=Resolve-DietRetestSourceSummary
    if([string]::IsNullOrWhiteSpace($script:RetestSourceSummary)){
        $script:RetestNothingToRun=$true
        Write-DietLine INFO 'NO_FAILED_STAGES_TO_RETEST: no prior Diet SUMMARY.json was found. Run the full Diet exam when a new certification is required.'
        return
    }
    $selection=Get-DietRetestSelection -SummaryPath $script:RetestSourceSummary
    [string[]]$script:RetestTargets=@($selection.targets)
    [string[]]$script:RetestPrerequisites=@($selection.prerequisites)
    $supportedRetestStages=@(
        'D00-PACKAGE-VERIFY','D01-SOURCE-GATE','D09-PORTABLE-ROOT-IDENTITY','D10-PORTABLE-U5-CONTROL-LAYER',
        'D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION',
        'D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP','D20-STATIC-SELF-TEST',
        'D21-HIGH-RISK-PYTHON','D22-EVOLUTION-RESUME','D30-FRESH-LIVE-SELF-TEST','D40-RELIABILITY-CHAOS',
        'D50-FULL-PYTHON-REGRESSIONS','D51-RUNTIME-HARDENING','D60-MANAGED-WEBONLY-END-TO-END',
        'D61-OPENCLAW-LIVE-CHAT','D62-LONG-CONTEXT','D70-PORTABLE-PRODUCTION-STARTUP-REPEAT',
        'D90-FINAL-RUNTIME-READINESS','D91-FINAL-SOURCE-GATE','D92-FINAL-PACKAGE-VERIFY','D98-SUPPORT-BUNDLE'
    )
    foreach($target in $script:RetestTargets){
        if($target -notin $supportedRetestStages){throw ('UNSUPPORTED_RETEST_TARGET: '+$target+'. This release does not know how to safely retest that stage in isolation; run the full Diet comprehensive exam.')}
    }
    if($script:RetestTargets.Count -eq 0){
        $script:RetestNothingToRun=$true
        Write-DietLine INFO ('NO_FAILED_STAGES_TO_RETEST: prior summary has no unresolved stage failures | source='+$script:RetestSourceSummary)
        return
    }
    Write-DietLine INFO ('Failed-stage retest source: '+$script:RetestSourceSummary)
    Write-DietLine INFO ('Retest targets: '+($script:RetestTargets -join ', '))
    Write-DietLine INFO ('Retest prerequisites: '+($script:RetestPrerequisites -join ', '))
}

function Test-DietRetestTarget {
    param([Parameter(Mandatory=$true)][string]$Name)
    return ($script:RetestTargets -contains $Name)
}

function Test-DietRetestPrerequisite {
    param([Parameter(Mandatory=$true)][string]$Name)
    return ($script:RetestPrerequisites -contains $Name)
}

function Test-DietRetestPortableRecoveryNeeded {
    foreach($name in @('D09-PORTABLE-ROOT-IDENTITY','D10-PORTABLE-U5-CONTROL-LAYER','D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP')){
        if((Test-DietRetestTarget $name) -or (Test-DietRetestPrerequisite $name)){return $true}
    }
    return $false
}

function Resolve-DietPortableRoot {
    $resolver=Join-Path $PackRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    $argList=@()
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){$argList+=@('-ExplicitRoot',[IO.Path]::GetFullPath($PortableRoot))}
    $result=Invoke-DietPowerShellStage -Name 'D09-PORTABLE-ROOT-IDENTITY' -ScriptPath $resolver -Arguments $argList -CeilingMinutes 2 -MinimumStartMinutes 1 -Mandatory $true
    if([string]$result.status -ne 'PASS'){return $null}
    $rows=@(Get-Content -LiteralPath ([string]$result.stdoutLog) -Encoding UTF8 -ErrorAction SilentlyContinue|ForEach-Object{([string]$_).Trim()}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    if($rows.Count -ne 1){$result.status='FAIL';$result.detail='Portable root resolver did not return exactly one path; rows='+[string]$rows.Count;return $null}
    $root=[IO.Path]::GetFullPath($rows[0])
    try{
        $manifestPath=Join-Path $root 'portable-runtime.json'
        $manifest=Read-StreetPortableJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'diet certification portable identity manifest'
        $id=[string]$manifest.portableInstanceId
        if($id -notmatch '^[0-9a-fA-F]{32}$'){throw 'portableInstanceId is not a 32-hex identity.'}
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId $id)
        $script:PortableResolvedRoot=$root;$script:PortableInstanceId=$id;$script:PortableManifest=$manifest
        Write-DietLine PASS ('Portable identity proven: '+$root+' | instance='+$id)
        return $root
    }catch{
        $result.status='FAIL';$result.detail='Portable identity proof failed: '+$_.Exception.Message;Write-DietLine FAIL $result.detail;return $null
    }
}


function Confirm-DietPortableBoundary {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$PortableInstanceId,
        [Parameter(Mandatory=$true)][string]$Operation,
        [switch]$Mutating
    )
    try{
        $full=[IO.Path]::GetFullPath($Root)
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $full -PortableInstanceId $PortableInstanceId)
        $driveRoot=[IO.Path]::GetPathRoot($full)
        $drive=New-Object IO.DriveInfo($driveRoot)
        if(-not $drive.IsReady){throw ('portable media is not ready: '+$driveRoot)}
        if([int64]$drive.AvailableFreeSpace -lt 2147483648){throw ('portable reserve below 2 GiB: available='+[string]$drive.AvailableFreeSpace)}
        if($Mutating){
            $probe=Join-Path $full ('.street-diet-write-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
            $payload='street-diet-boundary '+$Operation+' '+[guid]::NewGuid().ToString('N')
            try{
                Write-StreetUtf8NoBomDurable -Path $probe -Text ($payload+[Environment]::NewLine)
                $read=[IO.File]::ReadAllText($probe,[Text.Encoding]::UTF8).Trim()
                if($read -cne $payload){throw 'portable write/read boundary probe mismatch'}
            }finally{if(Test-Path -LiteralPath $probe -PathType Leaf){Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue}}
        }
        Write-DietLine PASS ('Portable boundary re-proven before '+$Operation+' | root='+$full+' | instance='+$PortableInstanceId)
        return $true
    }catch{
        Write-DietLine FAIL ('PORTABLE_IDENTITY_BOUNDARY_FAILED before '+$Operation+' | '+[string]$_.Exception.Message)
        return $false
    }
}

function Test-DietStagePassed {param($Stage) return ($null -ne $Stage -and [string]$Stage.status -eq 'PASS')}

function Get-DietStartupDiagnosticRecord {
    if([string]::IsNullOrWhiteSpace($script:PortableResolvedRoot)){return $null}
    $jsonPath=Join-Path $script:PortableResolvedRoot 'PortableDiagnostics\startup\LATEST.json'
    try{return (Read-StreetPortableJsonBounded -Path $jsonPath -MaximumBytes 262144 -Description 'diet production-start diagnostic')}
    catch{return $null}
}

function Get-DietStartupDiagnostic {
    $record=Get-DietStartupDiagnosticRecord
    if($null -eq $record){return 'portable startup diagnostic unavailable'}
    return ('portableStartup status='+[string]$record.status+'; lastPhase='+[string]$record.lastPhase+'; certificationMode='+[string]$record.certificationMode+'; error='+[string]$record.errorDetail)
}

function Confirm-DietPortableStartupEvidence {
    param(
        [Parameter(Mandatory=$true)]$Stage,
        [Parameter(Mandatory=$true)][string]$StageName
    )
    $startupDiagRecord=Get-DietStartupDiagnosticRecord
    $startupDiag=Get-DietStartupDiagnostic
    if(-not[string]::IsNullOrWhiteSpace($startupDiag)){
        $Stage.detail=([string]$Stage.detail+' | '+$startupDiag)
        $Stage.diagnosticTail=$Stage.detail
    }
    if([string]$Stage.status -eq 'PASS'){
        if($null -eq $startupDiagRecord -or -not[bool]$startupDiagRecord.certificationMode -or [string]$startupDiagRecord.status -ne 'PASS'){
            $Stage.status='FAIL'
            $Stage.detail='PORTABLE_STARTUP_CERTIFICATION_EVIDENCE_MISSING: child exited 0 but the USB startup diagnostic did not prove PASS with certificationMode=true. '+$startupDiag
            $Stage.diagnosticTail=$Stage.detail
            Write-DietLine FAIL ($StageName+' | '+$Stage.detail)
        }
    }
    return $Stage
}

function Invoke-DietPortableLane {
    $root=Resolve-DietPortableRoot
    if([string]::IsNullOrWhiteSpace($root)){
        foreach($name in @('D10-PORTABLE-U5-CONTROL-LAYER','D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'portable root/identity was not proven')}
        return
    }
    $id=$script:PortableInstanceId
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D10 U5 control-layer repair' -Mutating)){
        foreach($name in @('D10-PORTABLE-U5-CONTROL-LAYER','D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'portable identity/media boundary failed before U5')};return
    }
    $u5=Invoke-DietPowerShellStage -Name 'D10-PORTABLE-U5-CONTROL-LAYER' -ScriptPath (Join-Path $PackRoot 'tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1') -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$id,'-NoPause') -CeilingMinutes 10 -MinimumStartMinutes 4 -Mandatory $true
    if(-not(Test-DietStagePassed $u5)){
        foreach($name in @('D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'U5 control-layer repair did not pass')}
        return
    }
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D11 U4 certification' -Mutating)){
        foreach($name in @('D11-PORTABLE-U4-CERTIFICATION','D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'portable identity/media boundary failed before U4')};return
    }
    $u4=Invoke-DietPowerShellStage -Name 'D11-PORTABLE-U4-CERTIFICATION' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PORTABLE.ps1') -Arguments @('-PortableRoot',$root,'-NoPause') -CeilingMinutes 8 -MinimumStartMinutes 3 -Mandatory $true
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D12 host preflight' -Mutating)){
        foreach($name in @('D12-PORTABLE-HOST-PREFLIGHT','D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'portable identity/media boundary failed before host preflight')};return
    }
    $hostPreflight=Invoke-DietPowerShellStage -Name 'D12-PORTABLE-HOST-PREFLIGHT' -ScriptPath (Join-Path $PackRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1') -Arguments @('-PortableRoot',$root,'-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true
    if(-not(Test-DietStagePassed $u4) -or -not(Test-DietStagePassed $hostPreflight)){
        [void](Add-DietBlockedStage -Name 'D13-PORTABLE-HANDOFF-ATTESTATION' -Mandatory $true -Reason 'U4 or host/process preflight did not pass')
        [void](Add-DietBlockedStage -Name 'D14-PORTABLE-PRODUCTION-STARTUP' -Mandatory $true -Reason 'portable preflight did not pass')
        [void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'portable production startup was not attempted')
        return
    }
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D13 handoff attestation' -Mutating)){
        foreach($name in @('D13-PORTABLE-HANDOFF-ATTESTATION','D14-PORTABLE-PRODUCTION-STARTUP','D15-PORTABLE-QUICK-FOLLOWUP')){[void](Add-DietBlockedStage -Name $name -Mandatory $true -Reason 'portable identity/media boundary failed before handoff')};return
    }
    $handoff=Invoke-DietPowerShellStage -Name 'D13-PORTABLE-HANDOFF-ATTESTATION' -ScriptPath (Join-Path $PackRoot 'tools\ASSERT-STREET-PORTABLE-HANDOFF.ps1') -Arguments @('-PortableRoot',$root,'-PackageCoreRoot',$PackRoot,'-ExpectedPortableInstanceId',$id) -CeilingMinutes 3 -MinimumStartMinutes 1 -Mandatory $true
    if(-not(Test-DietStagePassed $handoff)){
        [void](Add-DietBlockedStage -Name 'D14-PORTABLE-PRODUCTION-STARTUP' -Mandatory $true -Reason 'exact USB handoff attestation did not pass')
        [void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'portable production startup was not attempted')
        return
    }
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D14 production startup' -Mutating)){
        [void](Add-DietBlockedStage -Name 'D14-PORTABLE-PRODUCTION-STARTUP' -Mandatory $true -Reason 'portable identity/media boundary failed immediately before production startup')
        [void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'portable production startup was not attempted');return
    }
    $usbStartup=Join-Path $root 'START-STREET-PORTABLE.ps1'
    $handoffReceipt=Join-Path $root 'PortableDiagnostics\startup\handoff-attestation-latest.json'
    $heartbeat=Join-Path $root 'PortableDiagnostics\startup\LATEST.txt'
    $startup=Invoke-DietPowerShellStage -Name 'D14-PORTABLE-PRODUCTION-STARTUP' -ScriptPath $usbStartup -Arguments @('-CertificationMode') -CeilingMinutes 35 -MinimumStartMinutes 12 -Mandatory $true -Environment @{STREET_ADVISORY_HANDOFF_ATTESTATION=$handoffReceipt} -HeartbeatFile $heartbeat
    $startup=Confirm-DietPortableStartupEvidence -Stage $startup -StageName 'D14-PORTABLE-PRODUCTION-STARTUP'
    if(Test-DietStagePassed $startup){
        $script:PortableProductionStartupPassed=$true
        if(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'D15 quick portable follow-up' -Mutating){
            [void](Invoke-DietPowerShellStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PORTABLE-OVERNIGHT.ps1') -Arguments @('-Phase','Soak','-PortableRoot',$root,'-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true)
        }else{[void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'portable identity/media boundary failed before quick follow-up')}
    }else{
        [void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'portable production startup did not pass')
    }
}

function Invoke-DietRegularLane {
    [void](Invoke-DietPowerShellStage -Name 'D20-STATIC-SELF-TEST' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-SkipLiveChecks') -CeilingMinutes 25 -MinimumStartMinutes 8 -Mandatory $true)
    $highRiskFiles=@(
        'test_v25_2_f66_openclaw_validation_budget.py','test_v25_2_f71_fast_iteration_core_only_retry_cache.py','test_v25_2_f72_upstream_portable_openclaw_integration.py','test_v25_2_f74_portability_execution_and_overnight_coverage.py','test_v25_2_f75_comprehensive_audit_hardening.py','test_v25_2_f78_live_portable_progress.py','test_v25_2_f79_overnight_self_consistency.py','test_v25_2_f79_windows_failure_closure.py','test_v25_2_f80_diet_comprehensive_exam.py','test_v25_2_f81_diet_harness_survivability.py','test_v25_2_f82_diet_native_windows_closure.py','test_v25_2_f83_certification_harness_deep_audit.py','test_v25_2_f84_exam_admission_hardening.py','test_v25_2_f85_exam_one_click_self_preparation.py','test_v25_2_f86_diet_runtime_closure.py','test_v25_2_f87_path_depth_self_healing.py','test_v25_2_f88_failed_stage_retest.py','test_v25_2_f89_portable_openclaw_validation_closure.py','test_v25_2_f92_physical_diet_closure.py','test_v25_2_f95_overnight_physical_failure_closure.py','test_v25_2_f96_physical_overnight_followup_closure.py','test_v25_2_f97_physical_followup_closure.py',
        'test_v25_2_f98_exfat_sqlite_working_cache.py',
        'test_v25_2_f99_handoff_cache_attestation.py',
        'test_v25_2_f100_portable_diagnostic_retest_loop.py',
        'test_v25_2_f101_f100_deep_audit_closure.py',
        'test_v25_2_f102_f101_reaudit_closure.py',
        'test_legacy_openclaw_cache_compatibility.py',
        'test_v25_2_f104_overnight_portable_self_preparation.py',
        'test_v25_2_f105_overnight_stability_portability_hardening.py','test_v25_3_portable_runtime_simplification.py'
    ) -join ';'
    [void](Invoke-DietPowerShellStage -Name 'D21-HIGH-RISK-PYTHON' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',$highRiskFiles) -CeilingMinutes 10 -MinimumStartMinutes 5 -Mandatory $true)
    [void](Invoke-DietPowerShellStage -Name 'D22-EVOLUTION-RESUME' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-EVOLUTION.ps1') -Arguments @('-NoPause') -CeilingMinutes 8 -MinimumStartMinutes 4 -Mandatory $true)
    if($Mode -eq 'Regular' -or $script:PortableProductionStartupPassed){
        [void](Invoke-DietPowerShellStage -Name 'D30-FRESH-LIVE-SELF-TEST' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-ForceLiveChecks') -CeilingMinutes 50 -MinimumStartMinutes 20 -Mandatory $true)
    }else{
        [void](Add-DietBlockedStage -Name 'D30-FRESH-LIVE-SELF-TEST' -Mandatory $true -Reason 'portable production startup did not pass; live self-test would only cascade the same runtime failure')
    }
    [void](Invoke-DietPowerShellStage -Name 'D40-RELIABILITY-CHAOS' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause') -CeilingMinutes 10 -MinimumStartMinutes 5 -Mandatory $true)
}

function Invoke-DietOptionalExtras {
    if($Mode -in @('Regular','Both')){
        [void](Invoke-DietPowerShellStage -Name 'D50-FULL-PYTHON-REGRESSIONS' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause') -CeilingMinutes 25 -MinimumStartMinutes 20 -Mandatory $false)
        [void](Invoke-DietPowerShellStage -Name 'D51-RUNTIME-HARDENING' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-V25.2-HARDENING.ps1') -Arguments @('-NoPause') -CeilingMinutes 15 -MinimumStartMinutes 10 -Mandatory $false)
        $managedHome=Join-Path $script:RunRoot 'managed-web-certification'
        if($Mode -eq 'Regular' -or $script:PortableProductionStartupPassed){
            [void](Invoke-DietPowerShellStage -Name 'D60-MANAGED-WEBONLY-END-TO-END' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-MANAGED-WEB.ps1') -Arguments @('-NoPause','-CertificationHome',$managedHome) -CeilingMinutes 35 -MinimumStartMinutes 25 -Mandatory $false)
            [void](Invoke-DietPowerShellStage -Name 'D61-OPENCLAW-LIVE-CHAT' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1') -Arguments @('-NoPause') -CeilingMinutes 20 -MinimumStartMinutes 15 -Mandatory $false)
        }else{
            [void](Add-DietBlockedStage -Name 'D60-MANAGED-WEBONLY-END-TO-END' -Mandatory $false -Reason 'portable production startup did not pass; managed OpenClaw transport would only cascade the same failure')
            [void](Add-DietBlockedStage -Name 'D61-OPENCLAW-LIVE-CHAT' -Mandatory $false -Reason 'portable production startup did not pass; private Gateway readiness was not established')
        }
        if($Mode -eq 'Regular' -or $script:PortableProductionStartupPassed){
            [void](Invoke-DietPowerShellStage -Name 'D62-LONG-CONTEXT' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1') -Arguments @('-NoPause') -CeilingMinutes 20 -MinimumStartMinutes 15 -Mandatory $false)
        }else{
            [void](Add-DietBlockedStage -Name 'D62-LONG-CONTEXT' -Mandatory $false -Reason 'portable production startup did not pass; long-context evidence would only cascade the same runtime failure')
        }
    }
    if($Mode -in @('Portable','Both') -and -not[string]::IsNullOrWhiteSpace($script:PortableResolvedRoot)){
        if($script:PortableProductionStartupPassed -and (Confirm-DietPortableBoundary -Root $script:PortableResolvedRoot -PortableInstanceId $script:PortableInstanceId -Operation 'D70 repeat production startup' -Mutating)){
            $handoffReceipt=Join-Path $script:PortableResolvedRoot 'PortableDiagnostics\startup\handoff-attestation-latest.json'
            $heartbeat=Join-Path $script:PortableResolvedRoot 'PortableDiagnostics\startup\LATEST.txt'
            $repeatStartup=Invoke-DietPowerShellStage -Name 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT' -ScriptPath (Join-Path $script:PortableResolvedRoot 'START-STREET-PORTABLE.ps1') -Arguments @('-CertificationMode') -CeilingMinutes 30 -MinimumStartMinutes 20 -Mandatory $false -Environment @{STREET_ADVISORY_HANDOFF_ATTESTATION=$handoffReceipt} -HeartbeatFile $heartbeat
            $repeatStartup=Confirm-DietPortableStartupEvidence -Stage $repeatStartup -StageName 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT'
        }else{[void](Add-DietBlockedStage -Name 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT' -Mandatory $false -Reason 'portable identity/media boundary failed before repeat production startup')}
    }
}


function Invoke-DietRetestPortableRecovery {
    $root=Resolve-DietPortableRoot
    if($null -eq $root){return $false}
    $id=$script:PortableInstanceId
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'retest D10 U5 control-layer repair' -Mutating)){return $false}
    $u5=Invoke-DietPowerShellStage -Name 'D10-PORTABLE-U5-CONTROL-LAYER' -ScriptPath (Join-Path $PackRoot 'tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1') -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$id,'-NoPause') -CeilingMinutes 10 -MinimumStartMinutes 4 -Mandatory $true
    if(-not(Test-DietStagePassed $u5)){return $false}
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'retest D11 U4 certification' -Mutating)){return $false}
    $u4=Invoke-DietPowerShellStage -Name 'D11-PORTABLE-U4-CERTIFICATION' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PORTABLE.ps1') -Arguments @('-PortableRoot',$root,'-NoPause') -CeilingMinutes 8 -MinimumStartMinutes 3 -Mandatory $true
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'retest D12 host preflight' -Mutating)){return $false}
    $hostPreflight=Invoke-DietPowerShellStage -Name 'D12-PORTABLE-HOST-PREFLIGHT' -ScriptPath (Join-Path $PackRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1') -Arguments @('-PortableRoot',$root,'-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true
    if(-not(Test-DietStagePassed $u4) -or -not(Test-DietStagePassed $hostPreflight)){return $false}
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'retest D13 handoff attestation' -Mutating)){return $false}
    $handoff=Invoke-DietPowerShellStage -Name 'D13-PORTABLE-HANDOFF-ATTESTATION' -ScriptPath (Join-Path $PackRoot 'tools\ASSERT-STREET-PORTABLE-HANDOFF.ps1') -Arguments @('-PortableRoot',$root,'-PackageCoreRoot',$PackRoot,'-ExpectedPortableInstanceId',$id) -CeilingMinutes 3 -MinimumStartMinutes 1 -Mandatory $true
    if(-not(Test-DietStagePassed $handoff)){return $false}
    if(-not(Confirm-DietPortableBoundary -Root $root -PortableInstanceId $id -Operation 'retest D14 production startup' -Mutating)){return $false}
    $handoffReceipt=Join-Path $root 'PortableDiagnostics\startup\handoff-attestation-latest.json'
    $heartbeat=Join-Path $root 'PortableDiagnostics\startup\LATEST.txt'
    $startup=Invoke-DietPowerShellStage -Name 'D14-PORTABLE-PRODUCTION-STARTUP' -ScriptPath (Join-Path $root 'START-STREET-PORTABLE.ps1') -Arguments @('-CertificationMode') -CeilingMinutes 35 -MinimumStartMinutes 12 -Mandatory $true -Environment @{STREET_ADVISORY_HANDOFF_ATTESTATION=$handoffReceipt} -HeartbeatFile $heartbeat
    $startup=Confirm-DietPortableStartupEvidence -Stage $startup -StageName 'D14-PORTABLE-PRODUCTION-STARTUP'
    if(Test-DietStagePassed $startup){$script:PortableProductionStartupPassed=$true;return $true}
    return $false
}

function Invoke-DietFailedStageRetest {
    if($script:RetestNothingToRun){return}
    $portableRecoveryNeeded=Test-DietRetestPortableRecoveryNeeded
    $portableReady=$true
    if($portableRecoveryNeeded){$portableReady=Invoke-DietRetestPortableRecovery}

    if(Test-DietRetestTarget 'D15-PORTABLE-QUICK-FOLLOWUP'){
        if($portableReady -and -not[string]::IsNullOrWhiteSpace($script:PortableResolvedRoot) -and (Confirm-DietPortableBoundary -Root $script:PortableResolvedRoot -PortableInstanceId $script:PortableInstanceId -Operation 'retest D15 quick portable follow-up' -Mutating)){
            [void](Invoke-DietPowerShellStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PORTABLE-OVERNIGHT.ps1') -Arguments @('-Phase','Soak','-PortableRoot',$script:PortableResolvedRoot,'-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true)
        }else{[void](Add-DietBlockedStage -Name 'D15-PORTABLE-QUICK-FOLLOWUP' -Mandatory $true -Reason 'focused portable recovery or portable identity/media boundary did not pass')}
    }
    if(Test-DietRetestTarget 'D20-STATIC-SELF-TEST'){
        [void](Invoke-DietPowerShellStage -Name 'D20-STATIC-SELF-TEST' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-SkipLiveChecks') -CeilingMinutes 25 -MinimumStartMinutes 8 -Mandatory $true)
    }
    if(Test-DietRetestTarget 'D21-HIGH-RISK-PYTHON'){
        $highRiskFiles=@('test_v25_2_f66_openclaw_validation_budget.py','test_v25_2_f71_fast_iteration_core_only_retry_cache.py','test_v25_2_f72_upstream_portable_openclaw_integration.py','test_v25_2_f74_portability_execution_and_overnight_coverage.py','test_v25_2_f75_comprehensive_audit_hardening.py','test_v25_2_f78_live_portable_progress.py','test_v25_2_f79_overnight_self_consistency.py','test_v25_2_f79_windows_failure_closure.py','test_v25_2_f80_diet_comprehensive_exam.py','test_v25_2_f81_diet_harness_survivability.py','test_v25_2_f82_diet_native_windows_closure.py','test_v25_2_f83_certification_harness_deep_audit.py','test_v25_2_f84_exam_admission_hardening.py','test_v25_2_f85_exam_one_click_self_preparation.py','test_v25_2_f86_diet_runtime_closure.py','test_v25_2_f87_path_depth_self_healing.py','test_v25_2_f88_failed_stage_retest.py','test_v25_2_f89_portable_openclaw_validation_closure.py','test_v25_2_f92_physical_diet_closure.py','test_v25_2_f95_overnight_physical_failure_closure.py','test_v25_2_f96_physical_overnight_followup_closure.py','test_v25_2_f97_physical_followup_closure.py',
        'test_v25_2_f98_exfat_sqlite_working_cache.py',
        'test_v25_2_f99_handoff_cache_attestation.py',
        'test_v25_2_f100_portable_diagnostic_retest_loop.py',
        'test_v25_2_f101_f100_deep_audit_closure.py',
        'test_v25_2_f102_f101_reaudit_closure.py',
        'test_legacy_openclaw_cache_compatibility.py',
        'test_v25_2_f104_overnight_portable_self_preparation.py') -join ';'
        [void](Invoke-DietPowerShellStage -Name 'D21-HIGH-RISK-PYTHON' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',$highRiskFiles) -CeilingMinutes 10 -MinimumStartMinutes 5 -Mandatory $true)
    }
    if(Test-DietRetestTarget 'D22-EVOLUTION-RESUME'){
        [void](Invoke-DietPowerShellStage -Name 'D22-EVOLUTION-RESUME' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-EVOLUTION.ps1') -Arguments @('-NoPause') -CeilingMinutes 8 -MinimumStartMinutes 4 -Mandatory $true)
    }
    if(Test-DietRetestTarget 'D30-FRESH-LIVE-SELF-TEST'){
        if(-not $portableRecoveryNeeded -or $portableReady){
            [void](Invoke-DietPowerShellStage -Name 'D30-FRESH-LIVE-SELF-TEST' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-ForceLiveChecks') -CeilingMinutes 50 -MinimumStartMinutes 20 -Mandatory $true)
        }else{[void](Add-DietBlockedStage -Name 'D30-FRESH-LIVE-SELF-TEST' -Mandatory $true -Reason 'portable production recovery did not pass; live self-test would only repeat the same runtime failure')}
    }
    if(Test-DietRetestTarget 'D40-RELIABILITY-CHAOS'){
        [void](Invoke-DietPowerShellStage -Name 'D40-RELIABILITY-CHAOS' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause') -CeilingMinutes 10 -MinimumStartMinutes 5 -Mandatory $true)
    }
    if(Test-DietRetestTarget 'D50-FULL-PYTHON-REGRESSIONS'){
        [void](Invoke-DietPowerShellStage -Name 'D50-FULL-PYTHON-REGRESSIONS' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause') -CeilingMinutes 25 -MinimumStartMinutes 20 -Mandatory $false)
    }
    if(Test-DietRetestTarget 'D51-RUNTIME-HARDENING'){
        [void](Invoke-DietPowerShellStage -Name 'D51-RUNTIME-HARDENING' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-V25.2-HARDENING.ps1') -Arguments @('-NoPause') -CeilingMinutes 15 -MinimumStartMinutes 10 -Mandatory $false)
    }
    if(Test-DietRetestTarget 'D60-MANAGED-WEBONLY-END-TO-END'){
        if(-not $portableRecoveryNeeded -or $portableReady){
            $managedHome=Join-Path $script:RunRoot 'managed-web-certification'
            [void](Invoke-DietPowerShellStage -Name 'D60-MANAGED-WEBONLY-END-TO-END' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-MANAGED-WEB.ps1') -Arguments @('-NoPause','-CertificationHome',$managedHome) -CeilingMinutes 35 -MinimumStartMinutes 25 -Mandatory $false)
        }else{[void](Add-DietBlockedStage -Name 'D60-MANAGED-WEBONLY-END-TO-END' -Mandatory $false -Reason 'portable production recovery did not establish Gateway readiness')}
    }
    if(Test-DietRetestTarget 'D61-OPENCLAW-LIVE-CHAT'){
        if(-not $portableRecoveryNeeded -or $portableReady){
            [void](Invoke-DietPowerShellStage -Name 'D61-OPENCLAW-LIVE-CHAT' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1') -Arguments @('-NoPause') -CeilingMinutes 20 -MinimumStartMinutes 15 -Mandatory $false)
        }else{[void](Add-DietBlockedStage -Name 'D61-OPENCLAW-LIVE-CHAT' -Mandatory $false -Reason 'portable production recovery did not establish Gateway readiness')}
    }
    if(Test-DietRetestTarget 'D62-LONG-CONTEXT'){
        if(-not $portableRecoveryNeeded -or $portableReady){
            [void](Invoke-DietPowerShellStage -Name 'D62-LONG-CONTEXT' -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1') -Arguments @('-NoPause') -CeilingMinutes 20 -MinimumStartMinutes 15 -Mandatory $false)
        }else{[void](Add-DietBlockedStage -Name 'D62-LONG-CONTEXT' -Mandatory $false -Reason 'portable production recovery did not pass; long-context model evidence would be cascading noise')}
    }
    if(Test-DietRetestTarget 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT'){
        if($portableReady -and -not[string]::IsNullOrWhiteSpace($script:PortableResolvedRoot)){
            $handoffReceipt=Join-Path $script:PortableResolvedRoot 'PortableDiagnostics\startup\handoff-attestation-latest.json'
            $heartbeat=Join-Path $script:PortableResolvedRoot 'PortableDiagnostics\startup\LATEST.txt'
            $repeatStartup=Invoke-DietPowerShellStage -Name 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT' -ScriptPath (Join-Path $script:PortableResolvedRoot 'START-STREET-PORTABLE.ps1') -Arguments @('-CertificationMode') -CeilingMinutes 30 -MinimumStartMinutes 20 -Mandatory $false -Environment @{STREET_ADVISORY_HANDOFF_ATTESTATION=$handoffReceipt} -HeartbeatFile $heartbeat
            [void](Confirm-DietPortableStartupEvidence -Stage $repeatStartup -StageName 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT')
        }else{[void](Add-DietBlockedStage -Name 'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT' -Mandatory $false -Reason 'initial portable production recovery did not pass')}
    }
    if(Test-DietRetestTarget 'D90-FINAL-RUNTIME-READINESS'){
        if(-not $portableRecoveryNeeded -or $portableReady){
            [void](Invoke-DietPowerShellStage -Name 'D90-FINAL-RUNTIME-READINESS' -ScriptPath (Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1') -Arguments @('-NoPause') -CeilingMinutes 3 -MinimumStartMinutes 1 -Mandatory $true -UseFinalReserve)
        }else{[void](Add-DietBlockedStage -Name 'D90-FINAL-RUNTIME-READINESS' -Mandatory $true -Reason 'portable production recovery did not pass')}
    }
}

function Write-DietSummary {
    $ended=Get-Date
    # Windows PowerShell 5.1 can throw PSEnumerableBinder/MaybeDebase
    # 'Argument types do not match' when a Generic List crosses directly
    # into @(...)/pipeline binding. Snapshot it as a strict CLR array first.
    [object[]]$stageRows=$script:DietStages.ToArray()
    $mandatoryBad=@($stageRows|Where-Object{[bool]$_.mandatory -and [string]$_.status -ne 'PASS'})
    $executedBad=@($stageRows|Where-Object{[string]$_.status -in @('FAIL','TIMEOUT')})
    $allBad=@($stageRows|Where-Object{[string]$_.status -in @('FAIL','TIMEOUT','BLOCKED_UPSTREAM','NOT_RUN_TIME_BUDGET')})
    $overall=if([bool]$script:AdmissionBlocked){'BLOCKED'}elseif([string]::IsNullOrWhiteSpace($script:FatalError) -and $mandatoryBad.Count -eq 0 -and $executedBad.Count -eq 0){'PASS'}else{'FAIL'}
    $external=@(
        'NOT_TESTED_EXTERNAL: real Computer A -> Computer B -> Computer A continuity requires a second physical Windows host.',
        'NOT_TESTED_EXTERNAL: destructive power-loss/reboot recovery requires a real hardware interruption.'
    )
    $summaryResultType=if($RetestLastFailures){'DIET_FAILED_STAGE_RETEST'}else{'DIET_COMPREHENSIVE_CERTIFICATION'}
    $summary=[pscustomobject][ordered]@{
        schemaVersion=1;resultType=$summaryResultType;releaseVersion='25.9';mode=$Mode;requestedHours=$Hours;started=$script:DietStarted.ToString('o');ended=$ended.ToString('o');elapsedMinutes=[Math]::Round(($ended-$script:DietStarted).TotalMinutes,2);deadline=$script:DietDeadline.ToString('o');status=$overall;portableRoot=$script:PortableResolvedRoot;portableInstanceId=$script:PortableInstanceId;fatalError=$script:FatalError;admissionBlocked=[bool]$script:AdmissionBlocked;admissionReason=[string]$script:AdmissionReason;passCount=@($stageRows|Where-Object{$_.status -eq 'PASS'}).Count;failureCount=$allBad.Count;mandatoryFailureCount=$mandatoryBad.Count;stages=@($stageRows);externalBoundaries=$external;supportBundle=$script:SupportBundle;retestMode=[bool]$RetestLastFailures;retestSourceSummary=[string]$script:RetestSourceSummary;retestTargets=@($script:RetestTargets);retestPrerequisites=@($script:RetestPrerequisites);retestNothingToRun=[bool]$script:RetestNothingToRun
    }
    # F105: certification evidence is durable state, not a streaming log. Use the
    # atomic write-through/read-back path so a USB interruption or host crash cannot
    # leave a truncated JSON summary or latest pointer that looks authoritative.
    Write-StreetJsonAtomic -Path $script:SummaryJson -Object $summary -Depth 12 -Durable
    if(-not[string]::IsNullOrWhiteSpace($script:LatestSummaryPointer)){Write-StreetJsonAtomic -Path $script:LatestSummaryPointer -Object $summary -Depth 12 -Durable}
    if($overall -eq 'FAIL' -and -not[string]::IsNullOrWhiteSpace($script:LastFailedSummaryPointer)){Write-StreetJsonAtomic -Path $script:LastFailedSummaryPointer -Object $summary -Depth 12 -Durable}
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add($(if($RetestLastFailures){'STREET ADVISORY DIET FAILED-STAGE RETEST'}else{'STREET ADVISORY DIET COMPREHENSIVE CERTIFICATION'}))
    $lines.Add('Status: '+$overall)
    $lines.Add('Mode: '+$Mode+' | requested='+[string]$Hours+'h | elapsed='+[string]$summary.elapsedMinutes+'m')
    if($RetestLastFailures){
        $lines.Add('Retest source: '+[string]$script:RetestSourceSummary)
        $lines.Add('Retest targets: '+($script:RetestTargets -join ', '))
        $lines.Add('Retest prerequisites: '+($script:RetestPrerequisites -join ', '))
        if($script:RetestNothingToRun){$lines.Add('NO_FAILED_STAGES_TO_RETEST')}
    }
    if(-not[string]::IsNullOrWhiteSpace($script:PortableResolvedRoot)){$lines.Add('Portable: '+$script:PortableResolvedRoot+' | instance='+$script:PortableInstanceId)}
    $lines.Add('')
    foreach($stage in $stageRows){$lines.Add(('['+[string]$stage.status+'] '+[string]$stage.name+' | '+[string]$stage.elapsedSeconds+'s | '+[string]$stage.detail))}
    $lines.Add('');$lines.Add('External boundaries:');foreach($row in $external){$lines.Add('- '+$row)}
    Write-StreetUtf8NoBomDurable -Path $script:SummaryText -Text (($lines.ToArray() -join [Environment]::NewLine)+[Environment]::NewLine)
    $failureLines=New-Object 'System.Collections.Generic.List[string]'
    foreach($stage in $allBad){$failureLines.Add(('['+[string]$stage.status+'] '+[string]$stage.name));$failureLines.Add('  '+[string]$stage.detail);if(-not[string]::IsNullOrWhiteSpace([string]$stage.stdoutLog)){$failureLines.Add('  stdout: '+[string]$stage.stdoutLog)};if(-not[string]::IsNullOrWhiteSpace([string]$stage.stderrLog)){$failureLines.Add('  stderr: '+[string]$stage.stderrLog)}}
    if(-not[string]::IsNullOrWhiteSpace($script:FatalError)){$failureLines.Add('[FATAL] '+$script:FatalError)}
    if($failureLines.Count -eq 0){$failureLines.Add('No software-test failure was recorded in this run.')}
    Write-StreetUtf8NoBomDurable -Path $script:FailuresText -Text (($failureLines.ToArray() -join [Environment]::NewLine)+[Environment]::NewLine)
    Write-StreetUtf8NoBomDurable -Path $script:LatestPath -Text ($script:SummaryText+[Environment]::NewLine)
    return $overall
}

function New-DietSupportBundle {
    $helper=Join-Path $PackRoot 'tools\CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1'
    $bundle=Join-Path $CertificationRoot ($runId+'-support.zip')
    Write-DietLine INFO ('Support bundle: preparing bounded archive | timeout='+[string]$script:SupportBundleTimeoutMinutes+'m | maxInputBytes='+[string]$script:SupportBundleMaxInputBytes)
    if(-not(Test-Path -LiteralPath $helper -PathType Leaf)){
        Write-DietLine WARN ('Support bundle helper is missing: '+$helper)
        return ''
    }
    $stage=Invoke-DietPowerShellStage -Name 'D98-SUPPORT-BUNDLE' -ScriptPath $helper -Arguments @('-RunRoot',$script:RunRoot,'-DestinationPath',$bundle,'-MaxInputBytes',[string]$script:SupportBundleMaxInputBytes) -CeilingMinutes $script:SupportBundleTimeoutMinutes -MinimumStartMinutes 0 -Mandatory $false -UseFinalReserve
    if((Test-DietStagePassed $stage) -and (Test-Path -LiteralPath $bundle -PathType Leaf)){
        Write-DietLine PASS ('Support bundle created: '+$bundle)
        return $bundle
    }
    Write-DietLine WARN ('Support bundle was not created; certification results remain available in '+$script:RunRoot)
    return ''
}

$effectiveWaitForIdleMinutes=[double]$WaitForIdleMinutes
if($PreserveActiveWork -and -not $PSBoundParameters.ContainsKey('WaitForIdleMinutes')){$effectiveWaitForIdleMinutes=0.0}
$effectiveRequestSafeStop=-not [bool]$PreserveActiveWork

try{
    if($RetestLastFailures){
        Write-DietLine INFO ('Diet failed-stage repair retest started | mode='+$Mode+' | target='+[string]$Hours+'h | deadline='+$script:DietDeadline.ToString('yyyy-MM-dd HH:mm:ss'))
        Write-DietLine INFO 'Design: rerun only unresolved stages from the latest Diet summary plus the minimum prerequisites needed to make those stage results meaningful.'
    }else{
        Write-DietLine INFO ('Diet comprehensive certification started | mode='+$Mode+' | target='+[string]$Hours+'h | deadline='+$script:DietDeadline.ToString('yyyy-MM-dd HH:mm:ss'))
        Write-DietLine INFO 'Design: production-path portable startup first; broad regular static/live/reliability checks once; optional extras consume only remaining budget.'
    }
    if($effectiveRequestSafeStop){
        Write-DietLine INFO ('Admission policy: certification automatically requests an orderly Street stop and waits up to '+[string]$effectiveWaitForIdleMinutes+' minute(s) for workflow and inference idle state.')
    }else{
        Write-DietLine INFO ('Admission policy: -PreserveActiveWork disabled automatic stop requests; passive idle wait='+[string]$effectiveWaitForIdleMinutes+' minute(s).')
    }
    $admission=Wait-StreetCertificationAdmission -StateBase $StateBase -WaitForIdleMinutes $effectiveWaitForIdleMinutes -RequestSafeStop:$effectiveRequestSafeStop -ContextLabel 'DIET'
    if(-not[bool]$admission.Ready){
        $owner=$admission.Owner
        if($null -ne $owner){
            $pidText=if($null -ne $owner.PSObject.Properties['pid'] -and [int]$owner.pid -gt 0){[string]$owner.pid}else{'unknown'}
            $modeText=if($null -ne $owner.PSObject.Properties['Mode']){[string]$owner.Mode}elseif($null -ne $owner.PSObject.Properties['mode']){[string]$owner.mode}else{'unknown'}
            $startedText=if($null -ne $owner.PSObject.Properties['startedAt'] -and -not[string]::IsNullOrWhiteSpace([string]$owner.startedAt)){[string]$owner.startedAt}elseif($null -ne $owner.PSObject.Properties['processStartUtc']){[string]$owner.processStartUtc}else{'unknown'}
            $ownershipText=if($null -ne $owner.PSObject.Properties['OwnershipSource']){[string]$owner.OwnershipSource}else{'unknown'}
            $heartbeat=$admission.Heartbeat
            $heartbeatStatus=if($null -ne $heartbeat){[string]$heartbeat.Status}else{'UNKNOWN'}
            $heartbeatAge=if($null -ne $heartbeat){[string]$heartbeat.AgeSeconds}else{'-1'}
            $phase='';$health=''
            if($null -ne $heartbeat -and $null -ne $heartbeat.Record){try{$phase=[string]$heartbeat.Record.phase}catch{};try{$health=[string]$heartbeat.Record.health}catch{}}
            $workflowError=if([string]::IsNullOrWhiteSpace([string]$admission.WorkflowError)){''}else{'; workflowError='+[string]$admission.WorkflowError}
            $safeStopText=if([bool]$admission.SafeStopRequested){'; safeStopRequested=true; safeStopDetail='+[string]$admission.SafeStopDetail}else{'; safeStopRequested=false'}
            $admissionPolicyText=if($PreserveActiveWork){'Automatic safe-stop was disabled by -PreserveActiveWork; certification will not interrupt the active workflow.'}else{'The automatic safe-stop/wait window expired before Street/OpenClaw reached exclusive idle state.'}
            throw ('DIET_CERTIFICATION_ACTIVE_WORKFLOW_OWNER: live or ambiguous workflow owner detected; pid='+$pidText+' mode='+$modeText+' started='+$startedText+' ownershipSource='+$ownershipText+' heartbeatStatus='+$heartbeatStatus+' heartbeatAgeSeconds='+$heartbeatAge+' phase='+$phase+' health='+$health+' waitedSeconds='+[string]$admission.WaitedSeconds+$safeStopText+$workflowError+'. '+$admissionPolicyText+' The exam will not delete coordination locks or kill unowned processes. Use -PreserveActiveWork to disable automatic stop requests; -WaitForIdleMinutes <0-30> adjusts the bounded wait. The manual fallback remains STOP-STREET-ADVISORY.bat.')
        }
        $inference=$admission.Inference
        if($null -ne $inference -and [bool]$inference.Busy){
            $parts=New-Object 'System.Collections.Generic.List[string]'
            if([bool]$inference.OwnerAlive -and $null -ne $inference.Owner){$parts.Add('slotOwnerPid='+[string]$inference.Owner.pid+' agent='+[string]$inference.Owner.agentId+' session='+[string]$inference.Owner.sessionLabel)}
            foreach($runner in @($inference.Runners|Select-Object -First 4)){$parts.Add('runnerPid='+[string]$runner.ProcessId+' parent='+[string]$runner.ParentProcessId)}
            foreach($agent in @($inference.DetachedAgentProcesses|Select-Object -First 4)){$parts.Add('detachedPid='+[string]$agent.ProcessId)}
            if(-not[string]::IsNullOrWhiteSpace([string]$admission.InferenceError)){$parts.Add('inferenceError='+[string]$admission.InferenceError)}
            $admissionPolicyText=if($PreserveActiveWork){'Automatic safe-stop was disabled by -PreserveActiveWork; certification will not interrupt the active inference turn.'}else{'The automatic safe-stop/wait window expired before Street/OpenClaw reached exclusive idle state.'}
            throw ('DIET_CERTIFICATION_ACTIVE_INFERENCE: '+($parts -join '; ')+'; waitedSeconds='+[string]$admission.WaitedSeconds+'. '+$admissionPolicyText+' The exam will not delete coordination locks or kill unowned processes. Use -PreserveActiveWork to disable automatic stop requests; -WaitForIdleMinutes <0-30> adjusts the bounded wait. The manual fallback remains STOP-STREET-ADVISORY.bat.')
        }
        throw 'DIET_CERTIFICATION_ACTIVE_WORKFLOW_OWNER: certification admission is not idle, but no ownership detail was available.'
    }
    if($RetestLastFailures){Initialize-DietRetestSelection}
    if(-not $script:RetestNothingToRun){
        $expectedRevision=''
        if(-not[string]::IsNullOrWhiteSpace([string]$script:LivePortableApplicationRoot)){
            $verify=Invoke-DietPowerShellStage -Name 'D00-PACKAGE-VERIFY' -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-PORTABLE.ps1') -Arguments @('-Root',$script:LivePortableApplicationRoot,'-Quick','-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true
            if(-not(Test-DietStagePassed $verify)){throw 'Portable integrity verification failed; later evidence would not describe the sealed live USB application.'}
        }else{
            $manifestPath=Join-Path $PackRoot 'PACKAGE-MANIFEST.json'
            $packageManifest=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 16777216 -Description 'diet package manifest'
            $expectedRevision=[string]$packageManifest.certificationPackageRevision
            $verify=Invoke-DietPowerShellStage -Name 'D00-PACKAGE-VERIFY' -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1') -Arguments @('-CoreRoot',$PackRoot,'-ExpectedRevision',$expectedRevision) -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true
            if(-not(Test-DietStagePassed $verify)){throw 'Package verification failed; later evidence would not describe a sealed release.'}
        }
        $source=Invoke-DietPowerShellStage -Name 'D01-SOURCE-GATE' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 2 -Mandatory $true
        if(-not(Test-DietStagePassed $source)){throw 'PowerShell/source gate failed; later evidence would not be trustworthy.'}

        if($RetestLastFailures){Invoke-DietFailedStageRetest}else{
            if($Mode -in @('Portable','Both')){Invoke-DietPortableLane}
            if($Mode -in @('Regular','Both')){Invoke-DietRegularLane}
            Invoke-DietOptionalExtras
            if($Mode -in @('Regular','Both')){
                if($Mode -eq 'Regular' -or $script:PortableProductionStartupPassed){
                    [void](Invoke-DietPowerShellStage -Name 'D90-FINAL-RUNTIME-READINESS' -ScriptPath (Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1') -Arguments @('-NoPause') -CeilingMinutes 3 -MinimumStartMinutes 1 -Mandatory $true -UseFinalReserve)
                }else{
                    [void](Add-DietBlockedStage -Name 'D90-FINAL-RUNTIME-READINESS' -Mandatory $true -Reason 'portable production startup did not pass; final runtime readiness would only report downstream idle state')
                }
            }
        }
        [void](Invoke-DietPowerShellStage -Name 'D91-FINAL-SOURCE-GATE' -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause') -CeilingMinutes 4 -MinimumStartMinutes 1 -Mandatory $true -UseFinalReserve)
        if(-not[string]::IsNullOrWhiteSpace([string]$script:LivePortableApplicationRoot)){
            [void](Invoke-DietPowerShellStage -Name 'D92-FINAL-PACKAGE-VERIFY' -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-PORTABLE.ps1') -Arguments @('-Root',$script:LivePortableApplicationRoot,'-Quick','-NoPause') -CeilingMinutes 5 -MinimumStartMinutes 1 -Mandatory $true -UseFinalReserve)
        }else{
            [void](Invoke-DietPowerShellStage -Name 'D92-FINAL-PACKAGE-VERIFY' -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1') -Arguments @('-CoreRoot',$PackRoot,'-ExpectedRevision',$expectedRevision) -CeilingMinutes 5 -MinimumStartMinutes 1 -Mandatory $true -UseFinalReserve)
        }
    }
}catch{
    $caughtMessage=[string]$_.Exception.Message
    if($caughtMessage -match '^DIET_CERTIFICATION_ACTIVE_(?:WORKFLOW_OWNER|INFERENCE):'){
        $script:AdmissionBlocked=$true
        $script:AdmissionReason=$caughtMessage
        $script:FatalError=''
        Write-DietLine WARN ('DIET_CERTIFICATION_BLOCKED: '+$caughtMessage)
    }else{
        $script:FatalError=$caughtMessage
        Write-DietLine FAIL $script:FatalError
    }
}finally{
    $script:LastStage='FINALIZATION'
    $status='FAIL'
    try{
        try{
            $status=Write-DietSummary
        }catch{
            $script:FatalError=('FINALIZATION summary failure: '+$_.Exception.Message)
            $status='FAIL'
            [void](Write-DietEmergencyReceipt -Phase 'FINALIZATION-SUMMARY' -Message $script:FatalError -ControllerExitCode 1)
            Write-Host ('[FAIL] '+$script:FatalError) -ForegroundColor Red
        }
        try{
            $script:SupportBundle=New-DietSupportBundle
        }catch{
            Write-DietLine WARN ('Support bundle finalization failed: '+$_.Exception.Message)
            $script:SupportBundle=''
        }
        try{
            [void](Write-DietSummary)
        }catch{
            $script:FatalError=('FINALIZATION summary refresh failure: '+$_.Exception.Message)
            $status='FAIL'
            [void](Write-DietEmergencyReceipt -Phase 'FINALIZATION-REFRESH' -Message $script:FatalError -ControllerExitCode 1)
            Write-Host ('[FAIL] '+$script:FatalError) -ForegroundColor Red
        }
    }catch{
        $script:FatalError=('FINALIZATION emergency failure: '+$_.Exception.Message)
        $status='FAIL'
        [void](Write-DietEmergencyReceipt -Phase 'FINALIZATION' -Message $script:FatalError -ControllerExitCode 1)
        Write-Host ('[FAIL] '+$script:FatalError) -ForegroundColor Red
    }
    Write-Host ''
    if(-not[string]::IsNullOrWhiteSpace($script:SummaryText)){Write-Host ('Summary : '+$script:SummaryText)}
    if(-not[string]::IsNullOrWhiteSpace($script:FailuresText)){Write-Host ('Failures: '+$script:FailuresText)}
    if(-not[string]::IsNullOrWhiteSpace($script:SupportBundle)){Write-Host ('Bundle  : '+$script:SupportBundle)}
    Write-Host ('Result  : '+$status) -ForegroundColor $(if($status -eq 'PASS'){'Green'}elseif($status -eq 'BLOCKED'){'Yellow'}else{'Red'})
}
if([bool]$script:AdmissionBlocked){
    $script:ControllerExitCode=4
    [void](Write-DietEmergencyReceipt -Phase 'ADMISSION-BLOCKED' -Message ([string]$script:AdmissionReason) -ControllerExitCode 4)
}elseif($status -eq 'PASS'){
    $script:ControllerExitCode=0
}else{
    $script:ControllerExitCode=1
    [void](Write-DietEmergencyReceipt -Phase 'CONTROLLER-FAILURE' -Message ([string]$script:FatalError) -ControllerExitCode 1)
}
exit $script:ControllerExitCode
