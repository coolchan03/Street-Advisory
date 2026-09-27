[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [string]$ExpectedPortableInstanceId='',
    [string]$InitialFailedStage='',
    [switch]$RetestLastFailures,
    [string]$RetestReceiptPath='',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$packageRoot=[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))
$expectedRevision='AUTO-REMEDIATED-F83-PORTABLE'
$script:Records=New-Object 'System.Collections.Generic.List[object]'
$script:UnsafeStop=$false
$script:PortableRoot=''
$script:PortableInstanceId=''
$script:PortableIdentityTrusted=$false
$script:RunRoot=''
$script:ReceiptJson=''
$script:ReceiptText=''
$script:HostLatestJson=''
$script:HostLatestText=''
$script:LastFailedReceipt=''
$script:RetestSourceReceipt=''
$script:RetestSelectionTrusted=$false
[string[]]$script:RetestTargets=@()
[string[]]$script:RetestPrerequisites=@()
$script:RetestNothingToRun=$false
$script:StageCatalog=@(
    'P10-U5-CONTROL-REPAIR',
    'P11-U4-PORTABLE-CERTIFICATION',
    'P12-HOST-PREFLIGHT',
    'P13-HANDOFF-ATTESTATION',
    'P14-PRODUCTION-STARTUP-CERTIFICATION',
    'P20-PORTABLE-SCENARIO-MATRIX',
    'P21-NATIVE-HARDENING',
    'P22-PORTABLE-UPGRADE-REHEARSAL'
)

function Get-PortableDiagnosticBase {
    foreach($candidate in @($env:LOCALAPPDATA,$env:TEMP,[IO.Path]::GetTempPath())){
        if([string]::IsNullOrWhiteSpace([string]$candidate)){continue}
        $probe=''
        try{
            $base=[IO.Path]::GetFullPath((Join-Path $candidate 'StreetAdvisoryAI\dashboard\portable-diagnostic'))
            [IO.Directory]::CreateDirectory($base)|Out-Null
            $probe=Join-Path $base ('.portable-diagnostic-write-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
            [IO.File]::WriteAllText($probe,'probe',(New-Object Text.UTF8Encoding($false)))
            [IO.File]::Delete($probe)
            return $base
        }catch{
            try{if(-not[string]::IsNullOrWhiteSpace($probe) -and (Test-Path -LiteralPath $probe -PathType Leaf)){Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue}}catch{}
            continue
        }
    }
    throw 'PORTABLE_DIAGNOSTIC_NO_WRITABLE_BASE'
}

function Write-PortableUtf8 {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $full=[IO.Path]::GetFullPath($Path)
    $parent=Split-Path -Parent $full
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){[IO.Directory]::CreateDirectory($parent)|Out-Null}
    [IO.File]::WriteAllText($full,$Text,(New-Object Text.UTF8Encoding($false)))
}

function Write-PortableJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Object)
    Write-PortableUtf8 -Path $Path -Text (($Object|ConvertTo-Json -Depth 40)+[Environment]::NewLine)
}

function Redact-PortableDiagnosticText {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    if(Get-Command Redact-StreetDiagnosticText -CommandType Function -ErrorAction SilentlyContinue){return [string](Redact-StreetDiagnosticText -Text $Text)}
    $redacted=[string]$Text
    $secretKeyPattern='(?:api[_-]?key|access[_-]?token|refresh[_-]?token|token|secret|password)'
    $quotedPattern='(?i)([\"]?'+$secretKeyPattern+'[\"]?\s*[:=]\s*)\"(?:\\.|[^\"\\])*\"'
    $redacted=[regex]::Replace($redacted,$quotedPattern,'$1"[REDACTED]"')
    $singleQuotedPattern="(?i)([`"']?${secretKeyPattern}[`"']?\s*[:=]\s*)'(?:''|[^'])*'"
    $redacted=[regex]::Replace($redacted,$singleQuotedPattern,'$1''[REDACTED]''')
    $plainPattern='(?i)([\"]?'+$secretKeyPattern+'[\"]?\s*[:=]\s*)(?!\")[^\s,;}\]]+'
    $redacted=[regex]::Replace($redacted,$plainPattern,'$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'(?i)(Authorization\s*:\s*Bearer\s+)[^\s,;]+','$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'(?i)(Bearer\s+)[A-Za-z0-9._~+/=-]{12,}','$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'\bsk-[A-Za-z0-9_-]{12,}\b','[REDACTED-KEY]')
    $redacted=[regex]::Replace($redacted,'(?i)([?&](?:token|auth|api[_-]?key|key)=)[^&\s]+','$1[REDACTED]')
    return $redacted
}

function Get-PortableBoundedTail {
    param([string]$Text,[int]$MaxChars=5000)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    $value=Redact-PortableDiagnosticText -Text $Text
    $value=($value -replace '[\r\n\t ]+',' ').Trim()
    if($value.Length -gt $MaxChars){return $value.Substring($value.Length-$MaxChars,$MaxChars)}
    return $value
}

function Write-PortableLine {
    param([Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Message)
    $color=switch($Status){'PASS'{'Green'}'FIXED_AUTOMATICALLY'{'Green'}'RECOVERED_ON_RETRY'{'Green'}'FAIL_CONTINUE_SAFE'{'Red'}'UNSAFE_STOP'{'Red'}'BLOCKED_UPSTREAM'{'Yellow'}'NOT_TESTED'{'DarkYellow'}default{'Cyan'}}
    Write-Host ('['+$Status+'] '+$Message) -ForegroundColor $color
}

function Add-PortableDiagnosticRecord {
    param(
        [Parameter(Mandatory=$true)][string]$StageId,
        [Parameter(Mandatory=$true)][ValidateSet('PASS','FIXED_AUTOMATICALLY','RECOVERED_ON_RETRY','FAIL_CONTINUE_SAFE','BLOCKED_UPSTREAM','UNSAFE_STOP','NOT_TESTED')][string]$Status,
        [string]$Detail='',
        [int]$ExitCode=-1,
        [bool]$TimedOut=$false,
        [string]$StdOutPath='',
        [string]$StdErrPath='',
        [string[]]$BlockedBy=@(),
        [bool]$AttemptedAutomaticRepair=$false,
        [bool]$AutomaticRepairSucceeded=$false,
        [string]$SuggestedRetest='',
        [string[]]$Prerequisites=@(),
        [double]$ElapsedSeconds=0,
        [bool]$PrimaryFailure=$false
    )
    $Detail=Redact-PortableDiagnosticText -Text $Detail
    if([string]::IsNullOrWhiteSpace($SuggestedRetest)){$SuggestedRetest=$StageId}
    $row=[pscustomobject][ordered]@{
        stageId=$StageId
        status=$Status
        primaryFailure=$PrimaryFailure
        blockedBy=@($BlockedBy)
        detail=$Detail
        exitCode=$ExitCode
        timedOut=$TimedOut
        stdoutPath=$StdOutPath
        stderrPath=$StdErrPath
        attemptedAutomaticRepair=$AttemptedAutomaticRepair
        automaticRepairSucceeded=$AutomaticRepairSucceeded
        suggestedRetest=$SuggestedRetest
        prerequisites=@($Prerequisites)
        elapsedSeconds=[Math]::Round($ElapsedSeconds,3)
        recordedAt=(Get-Date).ToString('o')
    }
    $script:Records.Add($row)
    Write-PortableLine -Status $Status -Message ($StageId+' :: '+$Detail)
    if($Status -eq 'UNSAFE_STOP'){$script:UnsafeStop=$true}
    return $row
}

function Get-PortableRecord {
    param([Parameter(Mandatory=$true)][string]$StageId)
    return @($script:Records.ToArray()|Where-Object{[string]$_.stageId -eq $StageId}|Select-Object -Last 1)[0]
}

function Test-PortableRecordPassed {
    param([Parameter(Mandatory=$true)][string]$StageId)
    $row=Get-PortableRecord -StageId $StageId
    if($null -eq $row){return $false}
    return [bool]([string]$row.status -in @('PASS','FIXED_AUTOMATICALLY','RECOVERED_ON_RETRY'))
}

function Invoke-PortableBootstrapPowerShell {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $exe=Join-Path $PSHOME 'powershell.exe'
    if(-not(Test-Path -LiteralPath $exe -PathType Leaf)){$exe='powershell.exe'}
    $output=& $exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments 2>&1
    $code=[int]$LASTEXITCODE
    return [pscustomobject]@{ExitCode=$code;Output=(@($output)-join [Environment]::NewLine)}
}

function Initialize-PortableDiagnosticRun {
    $base=Get-PortableDiagnosticBase
    [IO.Directory]::CreateDirectory($base)|Out-Null
    $runId=(Get-Date).ToString('yyyyMMdd-HHmmss-fff')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    $script:RunRoot=Join-Path $base $runId
    [IO.Directory]::CreateDirectory($script:RunRoot)|Out-Null
    $script:ReceiptJson=Join-Path $script:RunRoot 'PORTABLE-FAILURES-LATEST.json'
    $script:ReceiptText=Join-Path $script:RunRoot 'PORTABLE-FAILURES-LATEST.txt'
    $script:HostLatestJson=Join-Path $base 'PORTABLE-FAILURES-LATEST.json'
    $script:HostLatestText=Join-Path $base 'PORTABLE-FAILURES-LATEST.txt'
    $script:LastFailedReceipt=Join-Path $base 'LAST-FAILED-RECEIPT.json'
}

function Resolve-PortableRetestReceipt {
    if(-not[string]::IsNullOrWhiteSpace($RetestReceiptPath)){
        $candidate=[IO.Path]::GetFullPath($RetestReceiptPath)
        if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){throw ('PORTABLE_RETEST_RECEIPT_NOT_FOUND: '+$candidate)}
        return $candidate
    }
    $base=Get-PortableDiagnosticBase
    $candidate=Join-Path $base 'LAST-FAILED-RECEIPT.json'
    if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){throw ('PORTABLE_RETEST_NO_PRIOR_FAILURE_RECEIPT: '+$candidate)}
    return $candidate
}

function Get-PortableStagePrerequisites {
    param([Parameter(Mandatory=$true)][string]$StageId)
    switch($StageId){
        'P10-U5-CONTROL-REPAIR' { return @() }
        'P11-U4-PORTABLE-CERTIFICATION' { return @('P10-U5-CONTROL-REPAIR') }
        'P12-HOST-PREFLIGHT' { return @() }
        'P13-HANDOFF-ATTESTATION' { return @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION') }
        'P14-PRODUCTION-STARTUP-CERTIFICATION' { return @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION','P12-HOST-PREFLIGHT','P13-HANDOFF-ATTESTATION') }
        'P20-PORTABLE-SCENARIO-MATRIX' { return @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION') }
        'P21-NATIVE-HARDENING' { return @() }
        'P22-PORTABLE-UPGRADE-REHEARSAL' { return @() }
        default { throw ('SUPPORTED_RETEST_TARGET_NOT_FOUND: '+$StageId) }
    }
}

function Get-PortableRetestSelection {
    param([Parameter(Mandatory=$true)]$Receipt)
    $supportedRetestStages=@($script:StageCatalog)
    $targets=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in @($Receipt.records)){
        if([string]$row.stageId -in @('P00-PACKAGE-VERIFY','P01-PORTABLE-IDENTITY','P02-INSTANCE-IDENTITY','P03-RETEST-SELECTION')){continue}
        $status=[string]$row.status
        if($status -notin @('FAIL_CONTINUE_SAFE','BLOCKED_UPSTREAM','UNSAFE_STOP','NOT_TESTED')){continue}
        $candidate=[string]$row.suggestedRetest
        if([string]::IsNullOrWhiteSpace($candidate)){$candidate=[string]$row.stageId}
        if($candidate -eq 'P15-INTERACTIVE-PORTABLE-LAUNCH'){$candidate='P14-PRODUCTION-STARTUP-CERTIFICATION'}
        if($candidate -notin $supportedRetestStages){throw ('UNSUPPORTED_RETEST_TARGET: '+$candidate)}
        if(-not $targets.Contains($candidate)){$targets.Add($candidate)}
    }
    $prereq=New-Object 'System.Collections.Generic.List[string]'
    foreach($target in @($targets.ToArray())){
        foreach($needed in @(Get-PortableStagePrerequisites -StageId $target)){
            if($needed -notin $targets -and -not $prereq.Contains($needed)){$prereq.Add($needed)}
        }
    }
    return [pscustomobject]@{Targets=@($targets.ToArray());Prerequisites=@($prereq.ToArray())}
}

function Test-PortableStageSelected {
    param([Parameter(Mandatory=$true)][string]$StageId)
    if(-not $RetestLastFailures){return $true}
    return [bool]($StageId -in $script:RetestTargets -or $StageId -in $script:RetestPrerequisites)
}

function Write-PortableDiagnosticReceipt {
    $rows=@($script:Records.ToArray())
    $failureRows=@($rows|Where-Object{[string]$_.status -in @('FAIL_CONTINUE_SAFE','BLOCKED_UPSTREAM','UNSAFE_STOP')})
    $retestRows=@($rows|Where-Object{[string]$_.status -in @('FAIL_CONTINUE_SAFE','BLOCKED_UPSTREAM','UNSAFE_STOP','NOT_TESTED')})
    $failureTargets=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in $retestRows){
        if([string]$row.stageId -in @('P00-PACKAGE-VERIFY','P01-PORTABLE-IDENTITY','P02-INSTANCE-IDENTITY','P03-RETEST-SELECTION')){continue}
        $target=[string]$row.suggestedRetest
        if([string]::IsNullOrWhiteSpace($target)){$target=[string]$row.stageId}
        if($target -eq 'P15-INTERACTIVE-PORTABLE-LAUNCH'){$target='P14-PRODUCTION-STARTUP-CERTIFICATION'}
        if(-not[string]::IsNullOrWhiteSpace($target) -and -not $failureTargets.Contains($target)){$failureTargets.Add($target)}
    }
    $receipt=[pscustomobject][ordered]@{
        schemaVersion=1
        resultType=$(if($RetestLastFailures){'PORTABLE_FAILED_STAGE_RETEST'}else{'PORTABLE_ONECLICK_DIAGNOSTIC'})
        packageRevision=$expectedRevision
        completedAt=(Get-Date).ToString('o')
        portableRoot=$script:PortableRoot
        portableInstanceId=$script:PortableInstanceId
        initialFailedStage=$InitialFailedStage
        unsafeStop=[bool]$script:UnsafeStop
        status=$(if($script:UnsafeStop){'UNSAFE_STOP'}elseif($failureRows.Count -gt 0){'FAIL'}else{'PASS'})
        passCount=@($rows|Where-Object{[string]$_.status -in @('PASS','FIXED_AUTOMATICALLY','RECOVERED_ON_RETRY')}).Count
        failCount=$failureRows.Count
        blockedCount=@($rows|Where-Object{[string]$_.status -eq 'BLOCKED_UPSTREAM'}).Count
        failureTargets=@($failureTargets.ToArray())
        retestSourceReceipt=$script:RetestSourceReceipt
        retestTargets=@($script:RetestTargets)
        retestPrerequisites=@($script:RetestPrerequisites)
        retestNothingToRun=[bool]$script:RetestNothingToRun
        records=$rows
    }
    Write-PortableJson -Path $script:ReceiptJson -Object $receipt
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY PORTABLE DIAGNOSTIC RECEIPT')
    $lines.Add('resultType='+[string]$receipt.resultType)
    $lines.Add('status='+[string]$receipt.status)
    $lines.Add('portableRoot='+[string]$receipt.portableRoot)
    $lines.Add('portableInstanceId='+[string]$receipt.portableInstanceId)
    $lines.Add('passCount='+[string]$receipt.passCount+' failCount='+[string]$receipt.failCount+' blockedCount='+[string]$receipt.blockedCount)
    if($script:RetestNothingToRun){$lines.Add('NO_FAILED_PORTABLE_STAGES_TO_RETEST')}
    $lines.Add('')
    foreach($row in $rows){$lines.Add('['+[string]$row.status+'] '+[string]$row.stageId+' :: '+[string]$row.detail)}
    $lines.Add('')
    $lines.Add('failureTargets='+(@($receipt.failureTargets)-join ','))
    $lines.Add('retestCommand=RETEST-LAST-PORTABLE-FAILURES.bat')
    Write-PortableUtf8 -Path $script:ReceiptText -Text (($lines.ToArray()-join [Environment]::NewLine)+[Environment]::NewLine)
    Copy-Item -LiteralPath $script:ReceiptJson -Destination $script:HostLatestJson -Force
    Copy-Item -LiteralPath $script:ReceiptText -Destination $script:HostLatestText -Force
    $manageLastFailedPointer=(-not $RetestLastFailures -or $script:RetestSelectionTrusted)
    if($manageLastFailedPointer){
        if($failureRows.Count -gt 0){
            Copy-Item -LiteralPath $script:ReceiptJson -Destination $script:LastFailedReceipt -Force
        }else{
            try{if(Test-Path -LiteralPath $script:LastFailedReceipt -PathType Leaf){Remove-Item -LiteralPath $script:LastFailedReceipt -Force -ErrorAction Stop}}catch{Write-Host ('[WARN] Could not clear resolved failed-stage pointer: '+$_.Exception.Message) -ForegroundColor Yellow}
        }
    }elseif($RetestLastFailures){
        Write-Host '[INFO] Retest safety gate failed before prior failures were reconciled; preserving the existing LAST-FAILED-RECEIPT pointer.' -ForegroundColor Yellow
    }
    if($script:PortableIdentityTrusted -and -not[string]::IsNullOrWhiteSpace($script:PortableRoot) -and (Test-Path -LiteralPath $script:PortableRoot -PathType Container)){
        try{
            $usbDir=Join-Path $script:PortableRoot 'PortableDiagnostics\diagnostic'
            [IO.Directory]::CreateDirectory($usbDir)|Out-Null
            Copy-Item -LiteralPath $script:ReceiptJson -Destination (Join-Path $usbDir 'PORTABLE-FAILURES-LATEST.json') -Force
            Copy-Item -LiteralPath $script:ReceiptText -Destination (Join-Path $usbDir 'PORTABLE-FAILURES-LATEST.txt') -Force
        }catch{Write-Host ('[WARN] Could not mirror diagnostic receipt to USB: '+$_.Exception.Message) -ForegroundColor Yellow}
    }
    return $receipt
}

function Invoke-PortableDiagnosticChild {
    param(
        [Parameter(Mandatory=$true)][string]$StageId,
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [ValidateRange(5,14400)][int]$TimeoutSeconds=900,
        [string[]]$Prerequisites=@(),
        [bool]$AutoRepair=$false,
        [hashtable]$Environment=@{}
    )
    if(-not(Test-PortableStageSelected -StageId $StageId)){return $null}
    if($script:UnsafeStop){
        return Add-PortableDiagnosticRecord -StageId $StageId -Status 'NOT_TESTED' -Detail 'Prior UNSAFE_STOP prevents executing additional child stages in this diagnostic run.' -BlockedBy @('UNSAFE_STOP') -Prerequisites $Prerequisites -SuggestedRetest $StageId
    }
    $blocked=New-Object 'System.Collections.Generic.List[string]'
    foreach($needed in @($Prerequisites)){if(-not(Test-PortableRecordPassed -StageId $needed)){$blocked.Add($needed)}}
    if($blocked.Count -gt 0){
        return Add-PortableDiagnosticRecord -StageId $StageId -Status 'BLOCKED_UPSTREAM' -Detail ('Blocked by '+(@($blocked.ToArray()) -join ', ')) -BlockedBy @($blocked.ToArray()) -Prerequisites $Prerequisites -SuggestedRetest $StageId
    }
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){
        return Add-PortableDiagnosticRecord -StageId $StageId -Status 'FAIL_CONTINUE_SAFE' -Detail ('Script missing: '+$ScriptPath) -Prerequisites $Prerequisites -SuggestedRetest $StageId -PrimaryFailure $true
    }
    $stdout=Join-Path $script:RunRoot ($StageId+'.stdout.txt')
    $stderr=Join-Path $script:RunRoot ($StageId+'.stderr.txt')
    $watch=[Diagnostics.Stopwatch]::StartNew()
    Write-PortableLine -Status 'RUNNING' -Message ($StageId+' starting; timeout='+[string]$TimeoutSeconds+'s')
    try{
        $result=Invoke-StreetPortableCommandCapture -FilePath $ScriptPath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -Environment $Environment -ProgressIntervalSeconds 30 -ProgressMessage ($StageId+' still active')
        Write-PortableUtf8 -Path $stdout -Text (Redact-PortableDiagnosticText -Text ([string]$result.StdOut))
        Write-PortableUtf8 -Path $stderr -Text (Redact-PortableDiagnosticText -Text ([string]$result.StdErr))
        $watch.Stop()
        if($null -ne $result.PSObject.Properties['ContainmentUnresolved'] -and [bool]$result.ContainmentUnresolved){
            return Add-PortableDiagnosticRecord -StageId $StageId -Status 'UNSAFE_STOP' -Detail (Get-PortableBoundedTail -Text ([string]$result.Output)) -ExitCode ([int]$result.ExitCode) -TimedOut ([bool]$result.TimedOut) -StdOutPath $stdout -StdErrPath $stderr -AttemptedAutomaticRepair $AutoRepair -AutomaticRepairSucceeded $false -Prerequisites $Prerequisites -ElapsedSeconds $watch.Elapsed.TotalSeconds -PrimaryFailure $true
        }
        if([bool]$result.Success){
            $status='PASS'
            if(-not[string]::IsNullOrWhiteSpace($InitialFailedStage) -and $StageId -eq $InitialFailedStage){
                if($AutoRepair){$status='FIXED_AUTOMATICALLY'}else{$status='RECOVERED_ON_RETRY'}
            }
            return Add-PortableDiagnosticRecord -StageId $StageId -Status $status -Detail ('exit=0; '+(Get-PortableBoundedTail -Text ([string]$result.Output))) -ExitCode 0 -TimedOut $false -StdOutPath $stdout -StdErrPath $stderr -AttemptedAutomaticRepair $AutoRepair -AutomaticRepairSucceeded $AutoRepair -Prerequisites $Prerequisites -ElapsedSeconds $watch.Elapsed.TotalSeconds
        }
        $detail='exit='+[string]$result.ExitCode+'; '+(Get-PortableBoundedTail -Text ([string]$result.Output))
        return Add-PortableDiagnosticRecord -StageId $StageId -Status 'FAIL_CONTINUE_SAFE' -Detail $detail -ExitCode ([int]$result.ExitCode) -TimedOut ([bool]$result.TimedOut) -StdOutPath $stdout -StdErrPath $stderr -AttemptedAutomaticRepair $AutoRepair -AutomaticRepairSucceeded $false -Prerequisites $Prerequisites -ElapsedSeconds $watch.Elapsed.TotalSeconds -PrimaryFailure $true
    }catch{
        $watch.Stop()
        $exceptionText=Redact-PortableDiagnosticText -Text $_.Exception.ToString()
        try{Write-PortableUtf8 -Path $stdout -Text ''}catch{}
        try{Write-PortableUtf8 -Path $stderr -Text $exceptionText}catch{}
        return Add-PortableDiagnosticRecord -StageId $StageId -Status 'FAIL_CONTINUE_SAFE' -Detail $_.Exception.Message -StdOutPath $stdout -StdErrPath $stderr -AttemptedAutomaticRepair $AutoRepair -AutomaticRepairSucceeded $false -Prerequisites $Prerequisites -ElapsedSeconds $watch.Elapsed.TotalSeconds -PrimaryFailure $true
    }
}

Initialize-PortableDiagnosticRun
Write-Host '===============================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY - PORTABLE DIAGNOSTIC / FAILED-STAGE RETEST F102' -ForegroundColor Cyan
Write-Host '===============================================================================' -ForegroundColor Cyan
Write-Host ('Run root: '+$script:RunRoot)

# P00 package verification is a hard safety gate. No USB writes occur before it passes.
$verifyPath=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
try{
    $verify=Invoke-PortableBootstrapPowerShell -ScriptPath $verifyPath -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$expectedRevision)
    if([int]$verify.ExitCode -ne 0){
        [void](Add-PortableDiagnosticRecord -StageId 'P00-PACKAGE-VERIFY' -Status 'UNSAFE_STOP' -Detail (Get-PortableBoundedTail -Text ([string]$verify.Output)) -ExitCode ([int]$verify.ExitCode) -PrimaryFailure $true -SuggestedRetest 'P00-PACKAGE-VERIFY')
        $receipt=Write-PortableDiagnosticReceipt
        exit 4
    }
    [void](Add-PortableDiagnosticRecord -StageId 'P00-PACKAGE-VERIFY' -Status 'PASS' -Detail (Get-PortableBoundedTail -Text ([string]$verify.Output)) -ExitCode 0)
}catch{
    [void](Add-PortableDiagnosticRecord -StageId 'P00-PACKAGE-VERIFY' -Status 'UNSAFE_STOP' -Detail $_.Exception.Message -PrimaryFailure $true -SuggestedRetest 'P00-PACKAGE-VERIFY')
    $receipt=Write-PortableDiagnosticReceipt
    exit 4
}

# Only verified package code is loaded after P00.
foreach($lib in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','DiagnosticReports.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}

# P01/P02 portable identity are hard safety gates. Wrong/ambiguous media never enter repair mode.
$resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
try{
    if([string]::IsNullOrWhiteSpace($PortableRoot)){
        $resolved=Invoke-StreetPortableCommandCapture -FilePath $resolver -Arguments @() -TimeoutSeconds 60
        if(-not[bool]$resolved.Success){throw ('PORTABLE_IDENTITY_RESOLUTION_FAILED: '+(Get-PortableBoundedTail -Text ([string]$resolved.Output)))}
        $PortableRoot=([string]$resolved.StdOut).Trim()
    }else{
        $resolved=Invoke-StreetPortableCommandCapture -FilePath $resolver -Arguments @('-ExplicitRoot',$PortableRoot) -TimeoutSeconds 60
        if(-not[bool]$resolved.Success){throw ('PORTABLE_IDENTITY_RESOLUTION_FAILED: '+(Get-PortableBoundedTail -Text ([string]$resolved.Output)))}
        $PortableRoot=([string]$resolved.StdOut).Trim()
    }
    $script:PortableRoot=[IO.Path]::GetFullPath($PortableRoot)
    [void](Add-PortableDiagnosticRecord -StageId 'P01-PORTABLE-IDENTITY' -Status 'PASS' -Detail ('root='+$script:PortableRoot))
}catch{
    [void](Add-PortableDiagnosticRecord -StageId 'P01-PORTABLE-IDENTITY' -Status 'UNSAFE_STOP' -Detail $_.Exception.Message -PrimaryFailure $true -SuggestedRetest 'P01-PORTABLE-IDENTITY')
    $receipt=Write-PortableDiagnosticReceipt
    exit 4
}

try{
    $resolverArgs=@('-ExplicitRoot',$script:PortableRoot,'-PortableInstanceIdOnly')
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId)){$resolverArgs+=@('-ExpectedPortableInstanceId',$ExpectedPortableInstanceId)}
    $instance=Invoke-StreetPortableCommandCapture -FilePath $resolver -Arguments $resolverArgs -TimeoutSeconds 60
    if(-not[bool]$instance.Success){throw ('PORTABLE_INSTANCE_IDENTITY_FAILED: '+(Get-PortableBoundedTail -Text ([string]$instance.Output)))}
    $script:PortableInstanceId=([string]$instance.StdOut).Trim()
    if($script:PortableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw ('PORTABLE_INSTANCE_IDENTITY_INVALID: '+$script:PortableInstanceId)}
    if(-not $RetestLastFailures){$script:PortableIdentityTrusted=$true}
    [void](Add-PortableDiagnosticRecord -StageId 'P02-INSTANCE-IDENTITY' -Status 'PASS' -Detail ('portableInstanceId='+$script:PortableInstanceId))
}catch{
    [void](Add-PortableDiagnosticRecord -StageId 'P02-INSTANCE-IDENTITY' -Status 'UNSAFE_STOP' -Detail $_.Exception.Message -PrimaryFailure $true -SuggestedRetest 'P02-INSTANCE-IDENTITY')
    $receipt=Write-PortableDiagnosticReceipt
    exit 4
}

if($RetestLastFailures){
    try{
        $script:RetestSourceReceipt=Resolve-PortableRetestReceipt
        $item=Get-Item -LiteralPath $script:RetestSourceReceipt -Force -ErrorAction Stop
        if([int64]$item.Length -gt 8388608){throw 'PORTABLE_RETEST_RECEIPT_TOO_LARGE'}
        $prior=[IO.File]::ReadAllText($script:RetestSourceReceipt,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        if(-not[string]::IsNullOrWhiteSpace([string]$prior.portableInstanceId) -and [string]$prior.portableInstanceId -cne $script:PortableInstanceId){throw 'PORTABLE_RETEST_INSTANCE_MISMATCH'}
        $selection=Get-PortableRetestSelection -Receipt $prior
        $script:RetestSelectionTrusted=$true
        $script:PortableIdentityTrusted=$true
        $script:RetestTargets=@($selection.Targets)
        $script:RetestPrerequisites=@($selection.Prerequisites)
        if($script:RetestTargets.Count -eq 0){$script:RetestNothingToRun=$true}
        Write-Host ('Retest targets: '+$(if($script:RetestTargets.Count -gt 0){$script:RetestTargets -join ', '}else{'none'})) -ForegroundColor Cyan
        Write-Host ('Retest prerequisites: '+$(if($script:RetestPrerequisites.Count -gt 0){$script:RetestPrerequisites -join ', '}else{'none'})) -ForegroundColor Cyan
    }catch{
        [void](Add-PortableDiagnosticRecord -StageId 'P03-RETEST-SELECTION' -Status 'UNSAFE_STOP' -Detail $_.Exception.Message -PrimaryFailure $true)
        $receipt=Write-PortableDiagnosticReceipt
        exit 4
    }
}

if($script:RetestNothingToRun){
    [void](Add-PortableDiagnosticRecord -StageId 'P03-RETEST-SELECTION' -Status 'NOT_TESTED' -Detail 'NO_FAILED_PORTABLE_STAGES_TO_RETEST')
    $receipt=Write-PortableDiagnosticReceipt
    if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'No failed portable stages remain. Press Enter to close')}
    exit 0
}

$u5=Join-Path $coreRoot 'tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1'
$u4=Join-Path $coreRoot 'tools\TEST-STREET-PORTABLE.ps1'
$hostPreflightScript=Join-Path $coreRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1'
$handoff=Join-Path $coreRoot 'tools\ASSERT-STREET-PORTABLE-HANDOFF.ps1'
$production=Join-Path $coreRoot 'tools\TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1'
$portableMatrix=Join-Path $coreRoot 'tools\TEST-STREET-PORTABLE-OVERNIGHT.ps1'
$hardening=Join-Path $coreRoot 'tools\TEST-STREET-HARDENING.ps1'
$upgrade=Join-Path $coreRoot 'tools\RUN-STREET-UPGRADE-REHEARSAL.ps1'

[void](Invoke-PortableDiagnosticChild -StageId 'P10-U5-CONTROL-REPAIR' -ScriptPath $u5 -Arguments @('-PortableRoot',$script:PortableRoot,'-ExpectedPortableInstanceId',$script:PortableInstanceId,'-NoPause') -TimeoutSeconds 1200 -AutoRepair $true)
[void](Invoke-PortableDiagnosticChild -StageId 'P11-U4-PORTABLE-CERTIFICATION' -ScriptPath $u4 -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutSeconds 900 -Prerequisites @('P10-U5-CONTROL-REPAIR'))
[void](Invoke-PortableDiagnosticChild -StageId 'P12-HOST-PREFLIGHT' -ScriptPath $hostPreflightScript -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutSeconds 600)
[void](Invoke-PortableDiagnosticChild -StageId 'P13-HANDOFF-ATTESTATION' -ScriptPath $handoff -Arguments @('-PortableRoot',$script:PortableRoot,'-PackageCoreRoot',$coreRoot,'-ExpectedPortableInstanceId',$script:PortableInstanceId) -TimeoutSeconds 300 -Prerequisites @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION'))
[void](Invoke-PortableDiagnosticChild -StageId 'P14-PRODUCTION-STARTUP-CERTIFICATION' -ScriptPath $production -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutSeconds 4200 -Prerequisites @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION','P12-HOST-PREFLIGHT','P13-HANDOFF-ATTESTATION'))
$matrixJson=Join-Path $script:RunRoot 'portable-scenario-matrix.json'
[void](Invoke-PortableDiagnosticChild -StageId 'P20-PORTABLE-SCENARIO-MATRIX' -ScriptPath $portableMatrix -Arguments @('-Phase','Initial','-PortableRoot',$script:PortableRoot,'-JsonReportPath',$matrixJson,'-NoPause') -TimeoutSeconds 7200 -Prerequisites @('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION'))
$hardeningJson=Join-Path $script:RunRoot 'native-hardening.json'
[void](Invoke-PortableDiagnosticChild -StageId 'P21-NATIVE-HARDENING' -ScriptPath $hardening -Arguments @('-JsonReportPath',$hardeningJson,'-NoPause') -TimeoutSeconds 1200)
$upgradeJson=Join-Path $script:RunRoot 'portable-upgrade-rehearsal.json'
[void](Invoke-PortableDiagnosticChild -StageId 'P22-PORTABLE-UPGRADE-REHEARSAL' -ScriptPath $upgrade -Arguments @('-PackRoot',$coreRoot,'-NonInteractive','-SkipLiveChecks','-JsonReportPath',$upgradeJson) -TimeoutSeconds 5400)

# The interactive launch itself is recorded by the BAT wrapper; a failed interactive launch retests through P14.
if(-not[string]::IsNullOrWhiteSpace($InitialFailedStage) -and $InitialFailedStage -eq 'P15-INTERACTIVE-PORTABLE-LAUNCH'){
    if(Test-PortableRecordPassed -StageId 'P14-PRODUCTION-STARTUP-CERTIFICATION'){
        [void](Add-PortableDiagnosticRecord -StageId 'P15-INTERACTIVE-PORTABLE-LAUNCH' -Status 'FAIL_CONTINUE_SAFE' -Detail 'Interactive launch failed, while certification startup now passes. Retest the production startup first, then rerun one-click.' -SuggestedRetest 'P14-PRODUCTION-STARTUP-CERTIFICATION' -PrimaryFailure $true)
    }else{
        [void](Add-PortableDiagnosticRecord -StageId 'P15-INTERACTIVE-PORTABLE-LAUNCH' -Status 'BLOCKED_UPSTREAM' -Detail 'Interactive launch failure is represented by the failed production startup certification.' -BlockedBy @('P14-PRODUCTION-STARTUP-CERTIFICATION') -SuggestedRetest 'P14-PRODUCTION-STARTUP-CERTIFICATION')
    }
}

$receipt=Write-PortableDiagnosticReceipt
Write-Host ''
Write-Host ('Portable diagnostic receipt: '+$script:ReceiptText) -ForegroundColor Cyan
Write-Host ('Machine-readable receipt: '+$script:ReceiptJson) -ForegroundColor Cyan
if(Test-Path -LiteralPath $script:LastFailedReceipt -PathType Leaf){Write-Host ('Failed-only retest source: '+$script:LastFailedReceipt) -ForegroundColor Cyan}

$launchCritical=@('P10-U5-CONTROL-REPAIR','P11-U4-PORTABLE-CERTIFICATION','P12-HOST-PREFLIGHT','P13-HANDOFF-ATTESTATION','P14-PRODUCTION-STARTUP-CERTIFICATION')
$launchReady=$true
foreach($stage in $launchCritical){if(Test-PortableStageSelected -StageId $stage){if(-not(Test-PortableRecordPassed -StageId $stage)){$launchReady=$false}}}
$canRetryOneClick=(-not $RetestLastFailures -and -not[string]::IsNullOrWhiteSpace($InitialFailedStage) -and $InitialFailedStage -ne 'P15-INTERACTIVE-PORTABLE-LAUNCH' -and $launchReady -and -not $script:UnsafeStop)
if($canRetryOneClick){
    if([string]$receipt.status -eq 'PASS'){
        Write-Host '[RECOVERED_ON_RETRY] Launch-critical portable prerequisites now pass with no remaining diagnostic failures; returning recovery code 10 so one-click can retry the normal launch path once.' -ForegroundColor Green
        exit 10
    }
    Write-Host '[RECOVERED_ON_RETRY] Launch-critical portable prerequisites now pass, but non-critical portable diagnostic failures remain; returning recovery code 11 so one-click may launch once while preserving the failure bank.' -ForegroundColor Yellow
    exit 11
}
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Portable diagnostic/retest complete. Press Enter to close')}
if([string]$receipt.status -eq 'PASS'){exit 0}
exit 1
