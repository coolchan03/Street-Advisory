[CmdletBinding()]
param(
    [ValidateRange(0.25,72)][double]$Hours=8,
    [ValidateSet('Regular','Portable','Both')][string]$Mode='Both',
    [string]$PortableRoot='',
    [ValidateRange(0,30)][double]$WaitForIdleMinutes=5,
    [switch]$RequestSafeStop,
    [switch]$PreserveActiveWork,
    [switch]$Resume,
    [switch]$NoPause,
    [switch]$NoPostPassWebLearning,
    [switch]$StartLearningAfterPass,
    [switch]$ReportThenLearn,
    [switch]$NoOpenReport,
    [switch]$IncludePiPreview,
    [switch]$HarnessLibraryMode
)

$ErrorActionPreference='Stop'
$effectiveWaitForIdleMinutes=[double]$WaitForIdleMinutes
if($PreserveActiveWork -and -not $PSBoundParameters.ContainsKey('WaitForIdleMinutes')){$effectiveWaitForIdleMinutes=0.0}
$effectiveRequestSafeStop=-not [bool]$PreserveActiveWork
$script:BootstrapPhase='START'
$script:BootstrapReceiptLatest=''
$script:PackRoot=[IO.Path]::GetFullPath($PSScriptRoot)
# A BOTH/PORTABLE exam reserves the portable volume for heavy temporary work,
# clones and logs even when called directly via -File rather than through Exams.
# This does not relocate the regular controller's durable Street state.
$script:ExamWorkVolume=''
if($Mode -in @('Both','Portable')){
    try{
        $examAppliance=if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){[IO.Path]::GetFullPath($PortableRoot)}else{[IO.Path]::GetFullPath((Split-Path -Parent $script:PackRoot))}
        if(Test-Path -LiteralPath (Join-Path $examAppliance 'portable-runtime.json') -PathType Leaf){
            $examDrive=New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($examAppliance))
            if(-not $examDrive.IsReady -or $examDrive.DriveType -notin @([IO.DriveType]::Removable,[IO.DriveType]::Fixed)){throw 'The selected portable exam work volume is not a ready local drive.'}
            $examDiagnostics=Join-Path $examAppliance 'PortableDiagnostics'
            $examTemp=Join-Path $examDiagnostics 'exam-temp'
            $examReports=Join-Path $examDiagnostics 'overnight-certification'
            foreach($dir in @($examDiagnostics,$examTemp,$examReports)){
                if(Test-Path -LiteralPath $dir){
                    $item=Get-Item -LiteralPath $dir -Force -ErrorAction Stop
                    if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('EXAM_WORK_DIR_REPARSE_REFUSED: '+$dir)}
                }else{New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop|Out-Null}
            }
            $env:SA_EXAM_REPORT_ROOT=$examReports
            $env:SA_EXAM_TEMP_ROOT=$examTemp
            $env:SA_UPGRADE_SCRATCH_BASE=Join-Path (Split-Path -Parent $examAppliance) 'SX'
            $env:TEMP=$examTemp;$env:TMP=$examTemp
            $script:ExamWorkVolume=[IO.Path]::GetPathRoot($examAppliance)
        }
    }catch{Write-Host ('OVERNIGHT_WORK_VOLUME_PREFLIGHT_FAILED: '+$_.Exception.Message) -ForegroundColor Red;exit 2}
}
$script:CertificationRoot=''
$script:LatestPath=''
$script:RunRoot=''
$script:StatePath=''
$script:StageRoot=''
$script:LogRoot=''
$script:SnapshotRoot=''
$script:ArtifactRoot=''
$script:SelfTestResultRoot=''
$script:State=$null
$script:RunLog=''
$script:LastStage='BOOTSTRAP'
$script:ExamReportOpenAttempted=$false
$script:SupportBundleCurrent=$false
$script:RequestedMode=$Mode
$script:PortableRoot=''
$script:PortableInstanceId=''
$script:ContainmentQuarantineActive=$false
$script:ContainmentQuarantineDetail=''
$script:ContainmentQuarantineStage=''
$script:ContainmentQuarantineProcessId=0
$script:ContainmentQuarantineProcessStartUtc=''

function Write-OvernightBootstrapReceipt {
    param([string]$Phase='BOOTSTRAP',[string]$Message='',[int]$ExitCode=2)
    $targets=New-Object 'System.Collections.Generic.List[string]'
    if(-not[string]::IsNullOrWhiteSpace([string]$script:BootstrapReceiptLatest)){$targets.Add([string]$script:BootstrapReceiptLatest)}
    foreach($base in @($env:LOCALAPPDATA,$env:TEMP,[IO.Path]::GetTempPath())){
        if([string]::IsNullOrWhiteSpace([string]$base)){continue}
        try{$targets.Add((Join-Path ([IO.Path]::GetFullPath([string]$base)) 'StreetAdvisoryAI\dashboard\overnight-certification\CRASH-LATEST.txt'))}catch{}
    }
    $lines=@(
        'STREET ADVISORY SUPER COMPREHENSIVE EMERGENCY RECEIPT',
        'time='+(Get-Date).ToString('o'),
        'phase='+[string]$Phase,
        'lastStage='+[string]$script:LastStage,
        'controllerExitCode='+[string]$ExitCode,
        'message='+[string]$Message,
        'runRoot='+[string]$script:RunRoot,
        'runLog='+[string]$script:RunLog
    )
    $written=''
    foreach($target in @($targets.ToArray()|Select-Object -Unique)){
        if([string]::IsNullOrWhiteSpace([string]$target)){continue}
        try{
            $parent=Split-Path -Parent $target
            if(-not[string]::IsNullOrWhiteSpace($parent)){[IO.Directory]::CreateDirectory($parent)|Out-Null}
            [IO.File]::WriteAllLines($target,$lines,(New-Object Text.UTF8Encoding($false)))
            if([string]::IsNullOrWhiteSpace($written)){$written=$target}
        }catch{}
    }
    return $written
}

function Invoke-OvernightBootstrap {
    try{
        $script:BootstrapPhase='PARAMETERS'
        if($NoPostPassWebLearning -and $StartLearningAfterPass){throw 'Choose either -NoPostPassWebLearning or -StartLearningAfterPass, not both.'}
        if($ReportThenLearn -and -not $NoPostPassWebLearning){$StartLearningAfterPass=$true}
        $NoPostPassWebLearning = -not [bool]$StartLearningAfterPass
        $script:StartLearningAfterPass=[bool]$StartLearningAfterPass
        $script:NoPostPassWebLearning=[bool]$NoPostPassWebLearning
        $script:OpenExamReport=([bool]$ReportThenLearn -and -not [bool]$NoOpenReport)

        $script:BootstrapPhase='SOURCE-VALIDATION'
        $sourceValidationPath=Join-Path $script:PackRoot 'lib\SourceValidation.ps1'
        if(-not(Test-Path -LiteralPath $sourceValidationPath -PathType Leaf)){throw 'Overnight source gate missing: lib\SourceValidation.ps1'}
        . $sourceValidationPath
        [void](Assert-StreetPowerShellSourceTree -Root $script:PackRoot)
        return $true
    }catch{
        $message='OVERNIGHT_BOOTSTRAP_FAILED: '+[string]$_.Exception.Message
        [void](Write-OvernightBootstrapReceipt -Phase $script:BootstrapPhase -Message $message -ExitCode 2)
        Write-Host ''
        Write-Host 'STREET ADVISORY SUPER COMPREHENSIVE - BOOTSTRAP FAILED' -ForegroundColor Red
        Write-Host $message -ForegroundColor Red
        throw
    }
}

try{[void](Invoke-OvernightBootstrap)}catch{exit 2}

# Shared libraries must be dot-sourced at script scope. Dot-sourcing them inside
# Invoke-OvernightBootstrap would define their functions only in that function's
# local scope, making helpers disappear as soon as bootstrap returns.
$script:BootstrapPhase='LIBRARIES'
try{
    foreach($lib in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\DiagnosticReports.ps1','lib\RuntimeTelemetry.ps1','lib\DirectOllama.ps1','lib\HostAdapter.ps1','lib\PortableSession.ps1','lib\ReliabilityGuard.ps1','lib\WebSourceHistory.ps1','lib\Certification.ps1','lib\ControllerLock.ps1','lib\OvernightHandoff.ps1')){
        . (Join-Path $script:PackRoot $lib)
    }
}catch{
    $message='OVERNIGHT_LIBRARY_LOAD_FAILED: '+[string]$_.Exception.Message
    [void](Write-OvernightBootstrapReceipt -Phase 'LIBRARIES' -Message $message -ExitCode 2)
    Write-Host ''
    Write-Host 'STREET ADVISORY SUPER COMPREHENSIVE - LIBRARY LOAD FAILED' -ForegroundColor Red
    Write-Host $message -ForegroundColor Red
    exit 2
}

$script:BootstrapPhase='RUNTIME'
try{
    $script:ReleaseProfile=Get-StreetAdvisoryReleaseProfile
    $script:ReleaseVersion=[string]$script:ReleaseProfile.Version
    $script:PowerShellExe=Get-StreetPowerShellExecutable
    $script:StateBase=Get-StreetAdvisoryHome
    # Exam-only output override; the regular learner's authoritative state remains unchanged.
    $examReportOverride=([string]$env:SA_EXAM_REPORT_ROOT).Trim()
    $script:CertificationRoot=if([string]::IsNullOrWhiteSpace($examReportOverride)){Join-Path ([System.IO.Path]::GetFullPath($script:StateBase)) 'dashboard\overnight-certification'}else{[IO.Path]::GetFullPath($examReportOverride)}
    New-Item -ItemType Directory -Path $script:CertificationRoot -Force|Out-Null
    $script:LatestPath=Join-Path $script:CertificationRoot 'LATEST.txt'
    $script:BootstrapReceiptLatest=Join-Path $script:CertificationRoot 'CRASH-LATEST.txt'
    try{if(Test-Path -LiteralPath $script:BootstrapReceiptLatest -PathType Leaf){Remove-Item -LiteralPath $script:BootstrapReceiptLatest -Force -ErrorAction SilentlyContinue}}catch{}
    $script:BootstrapPhase='COMPLETE'
}catch{
    $message='OVERNIGHT_BOOTSTRAP_FAILED: '+[string]$_.Exception.Message
    [void](Write-OvernightBootstrapReceipt -Phase $script:BootstrapPhase -Message $message -ExitCode 2)
    Write-Host ''
    Write-Host 'STREET ADVISORY SUPER COMPREHENSIVE - RUNTIME BOOTSTRAP FAILED' -ForegroundColor Red
    Write-Host $message -ForegroundColor Red
    exit 2
}

function Resolve-OvernightPortableRoot {
    param([AllowEmptyString()][string]$ExplicitRoot='',[AllowEmptyString()][string]$ExpectedPortableInstanceId='')
    $resolver=Join-Path $PackRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    if(-not(Test-Path -LiteralPath $resolver -PathType Leaf)){throw 'PORTABLE_ROOT_RESOLVER_MISSING'}
    $arguments=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$resolver)
    if(-not[string]::IsNullOrWhiteSpace($ExplicitRoot)){$arguments+=@('-ExplicitRoot',[IO.Path]::GetFullPath($ExplicitRoot))}
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId)){$arguments+=@('-ExpectedPortableInstanceId',$ExpectedPortableInstanceId)}
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-overnight-portable-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $PowerShellExe @arguments 2> $stderr | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw ('PORTABLE_ROOT_RESOLUTION_FAILED: rows='+[string]$rows.Count)}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}

function Initialize-OvernightPortableIdentity {
    if($script:RequestedMode -notin @('Portable','Both')){return}
    $script:PortableRoot=Resolve-OvernightPortableRoot -ExplicitRoot $PortableRoot
    $manifestPath=Join-Path $script:PortableRoot 'portable-runtime.json'
    $manifest=Read-StreetPortableJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'overnight portable runtime identity manifest'
    $script:PortableInstanceId=[string]$manifest.portableInstanceId
    if($script:PortableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_OVERNIGHT_INVALID_PORTABLE_INSTANCE_ID'}
    [void](Assert-StreetPortableMediaIdentity -PortableRoot $script:PortableRoot -PortableInstanceId $script:PortableInstanceId)
}

function Set-OvernightContainmentQuarantine {
    param([Parameter(Mandatory=$true)][string]$StageName,[Parameter(Mandatory=$true)][string]$Detail,[int]$ProcessId=0,[string]$ProcessStartUtc='')
    $script:ContainmentQuarantineActive=$true
    $script:ContainmentQuarantineStage=$StageName
    $script:ContainmentQuarantineDetail=$Detail
    $script:ContainmentQuarantineProcessId=$ProcessId
    $script:ContainmentQuarantineProcessStartUtc=$ProcessStartUtc
    if($null -ne $script:State){
        $record=[pscustomobject]@{active=$true;stage=$StageName;detail=$Detail;processId=$ProcessId;processStartUtc=$ProcessStartUtc;activatedAt=(Get-Date).ToString('o');clearedAt=''}
        if($null -eq $script:State.PSObject.Properties['containmentQuarantine']){$script:State|Add-Member -NotePropertyName containmentQuarantine -NotePropertyValue $record}else{$script:State.containmentQuarantine=$record}
        try{Save-OvernightState}catch{}
    }
    try{Write-OvernightLine FAIL ('GLOBAL CONTAINMENT QUARANTINE activated by '+$StageName+' :: '+$Detail)}catch{}
}

function Clear-OvernightContainmentQuarantine {
    param([string]$Reason='Quarantined process/inference state is now proven quiescent.')
    $script:ContainmentQuarantineActive=$false
    $script:ContainmentQuarantineDetail=''
    $script:ContainmentQuarantineStage=''
    $script:ContainmentQuarantineProcessId=0
    $script:ContainmentQuarantineProcessStartUtc=''
    if($null -ne $script:State){
        $record=[pscustomobject]@{active=$false;stage='';detail=$Reason;processId=0;processStartUtc='';activatedAt='';clearedAt=(Get-Date).ToString('o')}
        if($null -eq $script:State.PSObject.Properties['containmentQuarantine']){$script:State|Add-Member -NotePropertyName containmentQuarantine -NotePropertyValue $record}else{$script:State.containmentQuarantine=$record}
        try{Save-OvernightState}catch{}
    }
    try{Write-OvernightLine PASS ('GLOBAL CONTAINMENT QUARANTINE cleared :: '+$Reason)}catch{}
}

function Test-OvernightContainmentQuarantineRecovery {
    if(-not $script:ContainmentQuarantineActive){return $true}
    if($script:ContainmentQuarantineProcessId -gt 0){
        try{
            $identity=Get-StreetProcessIdentity -ProcessId ([int]$script:ContainmentQuarantineProcessId)
            if([bool]$identity.Alive){
                $same=$true
                if(-not[string]::IsNullOrWhiteSpace($script:ContainmentQuarantineProcessStartUtc) -and -not[string]::IsNullOrWhiteSpace([string]$identity.StartUtc)){$same=([string]$identity.StartUtc -ceq $script:ContainmentQuarantineProcessStartUtc)}
                if($same){return $false}
            }
        }catch{return $false}
    }
    try{
        $isolation=Test-OvernightInferenceQuiescence -WaitSeconds 3
        if(-not[bool]$isolation.Success){return $false}
    }catch{return $false}
    Clear-OvernightContainmentQuarantine -Reason 'Previously unresolved owned process is gone and Street-owned inference state is quiescent.'
    return $true
}

function Test-OvernightStageSafeDuringContainmentQuarantine {
    param([string]$ScriptRelativePath='')
    $name=[IO.Path]::GetFileName($ScriptRelativePath)
    # These two children are read-only evidence collectors. Everything capable of
    # launching/mutating Street, OpenClaw, Ollama, portable state, or learning is blocked.
    return ($name -in @('TEST-STREET-SOURCE-GATE.ps1','COLLECT-STREET-DIAGNOSTICS.ps1'))
}

function Confirm-OvernightPortableIdentityFresh {
    if($script:RequestedMode -notin @('Portable','Both')){return $true}
    if([string]::IsNullOrWhiteSpace($script:PortableInstanceId)){throw 'PORTABLE_IDENTITY_NOT_BOUND'}
    try{
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $script:PortableRoot -PortableInstanceId $script:PortableInstanceId)
    }catch{
        $old=[string]$script:PortableRoot
        $rebound=Resolve-OvernightPortableRoot -ExpectedPortableInstanceId $script:PortableInstanceId
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $rebound -PortableInstanceId $script:PortableInstanceId)
        $script:PortableRoot=[IO.Path]::GetFullPath($rebound)
        if($null -ne $script:State){
            $script:State.portableRoot=$script:PortableRoot
            if($null -eq $script:State.PSObject.Properties['portableIdentityRebindCount']){$script:State|Add-Member -NotePropertyName portableIdentityRebindCount -NotePropertyValue 1}else{$script:State.portableIdentityRebindCount=[int]$script:State.portableIdentityRebindCount+1}
            Save-OvernightState
        }
        Write-OvernightLine WARN ('Portable drive/path changed but portableInstanceId was re-proven; rebound '+$old+' -> '+$script:PortableRoot+'.')
    }
    $driveRoot=[IO.Path]::GetPathRoot($script:PortableRoot)
    $drive=New-Object IO.DriveInfo($driveRoot)
    if(-not $drive.IsReady){throw ('PORTABLE_MEDIA_NOT_READY: '+$driveRoot)}
    if([int64]$drive.AvailableFreeSpace -lt 2147483648){throw ('PORTABLE_MEDIA_RESERVE_LOW: available='+[string]$drive.AvailableFreeSpace+' required=2147483648 root='+$script:PortableRoot)}
    return $true
}

function Test-OvernightResourceAdmission {
    param([string]$StageName,[switch]$Required)
    try{
        $admission=Wait-StreetModelResourceAdmission -StateBase $StateBase -MaxWaitSeconds 60 -SampleSeconds 5 -HealthySamplesRequired 2
        if([string]$admission.Classification -match 'WARNING|UNKNOWN'){Write-OvernightLine WARN ($StageName+' resource admission='+[string]$admission.Classification+'; '+[string]$admission.Reason)}
        return [pscustomobject]@{Success=$true;Detail=[string]$admission.Reason}
    }catch{
        return [pscustomobject]@{Success=$false;Detail=('RESOURCE_ADMISSION_BLOCKED: '+[string]$_.Exception.Message)}
    }
}

function Get-OvernightSafeCertificationFingerprint {
    try{return [string](Get-StreetCertificationFingerprint -PackRoot $PackRoot)}catch{
        try{Write-OvernightLine WARN ('Certification fingerprint could not be collected; cached stage reuse is disabled for this check: '+$_.Exception.Message)}catch{}
        return ''
    }
}

function Save-OvernightPortableIdentityAdmissionStage {
    param([Parameter(Mandatory=$true)]$Admission)
    $stageName='10Z-PORTABLE-IDENTITY-ADMISSION'
    $script:LastStage=$stageName
    $now=Get-Date
    $passed=[bool]$Admission.Success
    $detail=[string]$Admission.Detail
    $result=[pscustomobject]@{
        stage=$stageName;status=$(if($passed){'PASS'}else{'FAIL'});exitCode=$(if($passed){0}else{1});timedOut=$false
        startedAt=$now.ToString('o');endedAt=$now.ToString('o');durationSeconds=0
        script='<controller:portable-identity-admission>';arguments=@();logPath='';rawStdoutPath='';rawStderrPath='';reportedArtifact='';reportedArtifactCopy='';structuredResultPath=''
        passCount=$(if($passed){1}else{0});warnCount=0;failCount=$(if($passed){0}else{1})
        failureRows=$(if($passed){@()}else{@([pscustomobject]@{name='Portable identity admission';detail=$detail})});warningRows=@()
        summarySource='controller-portable-identity';liveChecks='N/A';classificationReason=$(if($passed){'PORTABLE_IDENTITY_VERIFIED'}else{'PORTABLE_IDENTITY_UNAVAILABLE'});detail=$detail
        fingerprint=(Get-OvernightSafeCertificationFingerprint)
    }
    Save-StageResult -Result $result
    if($stageName -notin @($script:State.completedStages)){$script:State.completedStages=@($script:State.completedStages)+@($stageName);Save-OvernightState}
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed after '+$stageName+': '+$_.Exception.Message)}
    Write-OvernightLine ([string]$result.status) ($stageName+' :: '+$detail)
    return $result
}

function Get-OvernightPackageDrift {
    $problems=New-Object 'System.Collections.Generic.List[string]'
    $coreManifestPath=Join-Path $PackRoot 'PACKAGE-MANIFEST.json'
    try{
        if(-not(Test-Path -LiteralPath $coreManifestPath -PathType Leaf)){throw 'core manifest is missing'}
        $manifest=Read-StreetJsonBounded -Path $coreManifestPath -MaximumBytes 16777216 -Description 'overnight package manifest'
        foreach($entry in @($manifest.files)){
            $relative=[string]$entry.path
            if([string]::IsNullOrWhiteSpace($relative)){continue}
            $candidate=[IO.Path]::GetFullPath((Join-Path $PackRoot $relative))
            [void](Assert-StreetPathWithinRoot -Root $PackRoot -Path $candidate -Description 'overnight manifest payload')
            if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){$problems.Add('missing core payload: '+$relative);continue}
            $item=Get-Item -LiteralPath $candidate -Force -ErrorAction Stop
            if([int64]$item.Length -ne [int64]$entry.size){$problems.Add('size mismatch: '+$relative+' expected='+[string]$entry.size+' actual='+[string]$item.Length);continue}
            $actual=([string](Get-FileHash -LiteralPath $candidate -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
            $expected=([string]$entry.sha256).ToLowerInvariant()
            if($actual -cne $expected){$problems.Add('sha256 mismatch: '+$relative+' expected='+$expected+' actual='+$actual)}
        }
    }catch{$problems.Add('core manifest check failed: '+$_.Exception.Message)}

    # The human-readable source index is also the authoritative shipped-file inventory.
    # This catches added files as well as modified files, which is important because the
    # package-audit regressions intentionally reject a release tree mutated by a test run.
    try{
        # A sealed release tree carries a FULL-SOURCE inventory two levels above
        # app\Street-Advisory-Core. The installed/portable layout intentionally does
        # not carry that source bundle; its Application tree is attested by
        # PACKAGE-MANIFEST.json instead and runtime/data siblings are mutable.
        $isInstalledLayout=([IO.Path]::GetFileName([IO.Path]::GetFullPath($PackRoot)) -ieq 'Application')
        if($isInstalledLayout){return @($problems.ToArray()|Select-Object -Unique)}
        $packageRoot=[IO.Path]::GetFullPath((Join-Path $PackRoot '..\..'))
        $bundles=@(Get-ChildItem -LiteralPath $packageRoot -File -Filter 'Street-Advisory-*-FULL-SOURCE.txt' -ErrorAction Stop)
        if($bundles.Count -ne 1){throw ('expected exactly one full-source bundle; found '+[string]$bundles.Count)}
        $bundle=$bundles[0]
        if([int64]$bundle.Length -gt 268435456){throw 'full-source bundle exceeds 256 MiB safety limit'}
        $expectedFiles=@{}
        foreach($line in [IO.File]::ReadLines($bundle.FullName,[Text.Encoding]::UTF8)){
            $m=[regex]::Match([string]$line,'^([0-9a-fA-F]{64})  ([0-9]+)  (.+)$')
            if(-not $m.Success){continue}
            $rel=([string]$m.Groups[3].Value).Replace('/',[IO.Path]::DirectorySeparatorChar)
            $expectedFiles[$rel]=[pscustomobject]@{sha256=([string]$m.Groups[1].Value).ToLowerInvariant();size=[int64]$m.Groups[2].Value}
        }
        if($expectedFiles.Count -lt 1){throw 'full-source bundle has no parseable index rows'}
        foreach($rel in @($expectedFiles.Keys)){
            $candidate=[IO.Path]::GetFullPath((Join-Path $packageRoot $rel))
            [void](Assert-StreetPathWithinRoot -Root $packageRoot -Path $candidate -Description 'overnight full-source indexed file')
            if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){$problems.Add('source index missing file: '+$rel);continue}
            $item=Get-Item -LiteralPath $candidate -Force -ErrorAction Stop
            $expected=$expectedFiles[$rel]
            if([int64]$item.Length -ne [int64]$expected.size){$problems.Add('source index size mismatch: '+$rel+' expected='+[string]$expected.size+' actual='+[string]$item.Length);continue}
            $actual=([string](Get-FileHash -LiteralPath $candidate -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
            if($actual -cne [string]$expected.sha256){$problems.Add('source index sha256 mismatch: '+$rel+' expected='+[string]$expected.sha256+' actual='+$actual)}
        }
        foreach($file in @(Get-ChildItem -LiteralPath $packageRoot -Recurse -File -Force -ErrorAction Stop)){
            if($file.FullName -ceq $bundle.FullName){continue}
            $relative=$file.FullName.Substring($packageRoot.Length).TrimStart([char]92,[char]47)
            if($relative -match '(?i)(^|[\\/])__pycache__([\\/]|$)|(^|[\\/])\.pytest_cache([\\/]|$)|\.pyc$'){continue}
            if(-not $expectedFiles.ContainsKey($relative)){$problems.Add('unindexed shipped/runtime file: '+$relative)}
        }
    }catch{$problems.Add('full-source inventory check failed: '+$_.Exception.Message)}
    return @($problems.ToArray()|Select-Object -Unique)
}

function Assert-OvernightPackageImmutability {
    param([string]$Phase='preflight')
    $drift=@(Get-OvernightPackageDrift)
    if($drift.Count -gt 0){throw ('PACKAGE_TREE_DRIFT ['+$Phase+']: '+(($drift|Select-Object -First 20)-join ' | '))}
    Write-OvernightLine PASS ('PACKAGE-IMMUTABILITY ['+$Phase+']: sealed package tree matches manifest and full-source inventory.')
}


function Invoke-OvernightPackageImmutabilityStage {
    param(
        [Parameter(Mandatory=$true)][string]$StageName,
        [Parameter(Mandatory=$true)][string]$Phase
    )
    $script:LastStage=$StageName
    $start=Get-Date
    $drift=@()
    $inspectionError=''
    try{$drift=@(Get-OvernightPackageDrift)}catch{$inspectionError=[string]$_.Exception.Message;$drift=@('package drift inspection failed: '+$inspectionError)}
    $end=Get-Date
    $passed=($drift.Count -eq 0)
    $detail=if($passed){'Sealed package tree matches manifest and full-source inventory.'}else{'PACKAGE_TREE_DRIFT ['+$Phase+']: '+(($drift|Select-Object -First 20)-join ' | ')}
    $result=[pscustomobject]@{
        stage=$StageName;status=$(if($passed){'PASS'}else{'FAIL'});exitCode=$(if($passed){0}else{1});timedOut=$false
        startedAt=$start.ToString('o');endedAt=$end.ToString('o');durationSeconds=[math]::Round(($end-$start).TotalSeconds,3)
        script='<controller:package-immutability>';arguments=@($Phase);logPath='';rawStdoutPath='';rawStderrPath='';reportedArtifact='';reportedArtifactCopy='';structuredResultPath=''
        passCount=$(if($passed){1}else{0});warnCount=0;failCount=$(if($passed){0}else{1})
        failureRows=$(if($passed){@()}else{@([pscustomobject]@{name='Package immutability';detail=$detail})});warningRows=@()
        summarySource='controller-package-immutability';liveChecks='N/A';classificationReason=$(if($passed){'PACKAGE_IMMUTABILITY_PASS'}else{'PACKAGE_TREE_DRIFT'});detail=$detail
        fingerprint=(Get-OvernightSafeCertificationFingerprint)
    }
    Save-StageResult -Result $result
    if($StageName -notin @($script:State.completedStages)){$script:State.completedStages=@($script:State.completedStages)+@($StageName);Save-OvernightState}
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed after '+$StageName+': '+$_.Exception.Message)}
    Write-OvernightLine ([string]$result.status) ($StageName+' :: '+$detail)
    return $result
}

function Assert-OvernightCertificationAdmission {
    # Certification needs exclusive workflow/inference topology. By default it
    # requests Street's coordinated safe stop and waits a bounded interval for
    # workflow + inference idle state. -PreserveActiveWork disables stop requests.
    # Admission never deletes live coordination locks or kills unowned processes.
    if($effectiveRequestSafeStop){
        Write-OvernightLine INFO ('OVERNIGHT-ADMISSION policy: certification automatically requests an orderly Street stop and waits up to '+[string]$effectiveWaitForIdleMinutes+' minute(s) for idle state.')
    }else{
        Write-OvernightLine INFO ('OVERNIGHT-ADMISSION policy: -PreserveActiveWork disabled automatic stop requests; passive idle wait='+[string]$effectiveWaitForIdleMinutes+' minute(s).')
    }
    try{
        $admissionHelperName=('Wait-Street'+'CertificationAdmission')
        $admissionHelper=Get-Command $admissionHelperName -CommandType Function -ErrorAction SilentlyContinue
        if($null -eq $admissionHelper){throw 'OVERNIGHT_ADMISSION_HELPER_MISSING: lib\Certification.ps1 did not export the certification admission helper into script scope.'}
        $admission=Wait-StreetCertificationAdmission -StateBase $script:StateBase -WaitForIdleMinutes $effectiveWaitForIdleMinutes -RequestSafeStop:$effectiveRequestSafeStop -ContextLabel 'SUPER'
    }catch{
        throw ('OVERNIGHT_ADMISSION_ERROR: certification could not safely determine exclusive idle state. '+[string]$_.Exception.Message)
    }
    if([bool]$admission.Ready){
        Write-OvernightLine PASS 'OVERNIGHT-ADMISSION: no live Street workflow owner or inference runner is active.'
        return
    }
    $owner=$admission.Owner
    if($null -ne $owner){
        $pidText=if($null -ne $owner.PSObject.Properties['pid'] -and [int]$owner.pid -gt 0){[string]$owner.pid}else{'unknown'}
        $modeText=if($null -ne $owner.PSObject.Properties['Mode']){[string]$owner.Mode}elseif($null -ne $owner.PSObject.Properties['mode']){[string]$owner.mode}else{'unknown'}
        $started=if($null -ne $owner.PSObject.Properties['startedAt'] -and -not[string]::IsNullOrWhiteSpace([string]$owner.startedAt)){[string]$owner.startedAt}elseif($null -ne $owner.PSObject.Properties['processStartUtc']){[string]$owner.processStartUtc}else{'unknown'}
        $ownershipText=if($null -ne $owner.PSObject.Properties['OwnershipSource']){[string]$owner.OwnershipSource}else{'unknown'}
        $heartbeat=$admission.Heartbeat
        $heartbeatStatus=if($null -ne $heartbeat){[string]$heartbeat.Status}else{'UNKNOWN'}
        $heartbeatAge=if($null -ne $heartbeat){[string]$heartbeat.AgeSeconds}else{'-1'}
        $phase='';$health=''
        if($null -ne $heartbeat -and $null -ne $heartbeat.Record){try{$phase=[string]$heartbeat.Record.phase}catch{};try{$health=[string]$heartbeat.Record.health}catch{}}
        $workflowError=if([string]::IsNullOrWhiteSpace([string]$admission.WorkflowError)){''}else{'; workflowError='+[string]$admission.WorkflowError}
        $safeStopText=if([bool]$admission.SafeStopRequested){'; safeStopRequested=true; safeStopDetail='+[string]$admission.SafeStopDetail}else{'; safeStopRequested=false'}
        $admissionPolicyText=if($PreserveActiveWork){'Automatic safe-stop was disabled by -PreserveActiveWork; certification will not interrupt the active workflow.'}else{'The automatic safe-stop/wait window expired before Street/OpenClaw reached exclusive idle state.'}
        throw ('OVERNIGHT_ACTIVE_WORKFLOW_OWNER: live or ambiguous workflow owner detected; PID='+$pidText+'; mode='+$modeText+'; started='+$started+'; ownershipSource='+$ownershipText+'; heartbeatStatus='+$heartbeatStatus+'; heartbeatAgeSeconds='+$heartbeatAge+'; phase='+$phase+'; health='+$health+'; waitedSeconds='+[string]$admission.WaitedSeconds+$safeStopText+$workflowError+'. '+$admissionPolicyText+' The exam will not delete coordination locks or kill unowned processes. Use -PreserveActiveWork to disable automatic stop requests; -WaitForIdleMinutes <0-30> adjusts the bounded wait. The manual fallback remains STOP-STREET-ADVISORY.bat.')
    }
    $inference=$admission.Inference
    if($null -ne $inference -and [bool]$inference.Busy){
        $parts=New-Object 'System.Collections.Generic.List[string]'
        if([bool]$inference.OwnerAlive -and $null -ne $inference.Owner){$parts.Add('slotOwnerPid='+[string]$inference.Owner.pid+' agent='+[string]$inference.Owner.agentId+' session='+[string]$inference.Owner.sessionLabel)}
        foreach($runner in @($inference.Runners|Select-Object -First 4)){$parts.Add('runnerPid='+[string]$runner.ProcessId+' parent='+[string]$runner.ParentProcessId)}
        foreach($agent in @($inference.DetachedAgentProcesses|Select-Object -First 4)){$parts.Add('detachedPid='+[string]$agent.ProcessId)}
        if(-not[string]::IsNullOrWhiteSpace([string]$admission.InferenceError)){$parts.Add('inferenceError='+[string]$admission.InferenceError)}
        $admissionPolicyText=if($PreserveActiveWork){'Automatic safe-stop was disabled by -PreserveActiveWork; certification will not interrupt the active inference turn.'}else{'The automatic safe-stop/wait window expired before Street/OpenClaw reached exclusive idle state.'}
        throw ('OVERNIGHT_ACTIVE_INFERENCE: '+($parts -join '; ')+'; waitedSeconds='+[string]$admission.WaitedSeconds+'. '+$admissionPolicyText+' The exam will not delete coordination locks or kill unowned processes. Use -PreserveActiveWork to disable automatic stop requests; -WaitForIdleMinutes <0-30> adjusts the bounded wait. The manual fallback remains STOP-STREET-ADVISORY.bat.')
    }
    throw 'OVERNIGHT_ACTIVE_WORKFLOW_OWNER: certification admission is not idle, but no ownership detail was available.'
}

function Test-OvernightRegularSoakPrerequisite {
    if($script:RequestedMode -notin @('Regular','Both')){return $false}
    $schema=Read-StageResult -Name '04C-INSTALLED-SCHEMA-POLICY'
    return [bool]($null -ne $schema -and [string]$schema.status -in @('PASS','WARN'))
}

function Test-OvernightPortableSoakPrerequisite {
    if($script:RequestedMode -notin @('Portable','Both')){return $false}
    # The Soak phase is intentionally lightweight/read-only: media identity,
    # critical integrity, free space, upstream-state, quiescence, and host
    # cleanliness.  A failed production/component proof must remain failed,
    # but it must not discard the remaining overnight window when the exact
    # portable appliance identity is still proven and these independent
    # checkpoints remain meaningful.
    $identity=Read-StageResult -Name '10Z-PORTABLE-IDENTITY-ADMISSION'
    return [bool]($null -ne $identity -and [string]$identity.status -in @('PASS','WARN'))
}

function Write-OvernightLine {
    param([string]$Status,[string]$Text)
    $line=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss')+' ['+$Status+'] '+$Text
    $color=if($Status -eq 'PASS'){'Green'}elseif($Status -eq 'FAIL'){'Red'}elseif($Status -eq 'WARN'){'Yellow'}elseif($Status -eq 'RUNNING'){'Cyan'}else{'Gray'}
    if(-not [string]::IsNullOrWhiteSpace([string]$script:RunLog)){Add-StreetUtf8NoBomLine -Path $script:RunLog -Text $line}
    try{Write-Host $line -ForegroundColor $color -ErrorAction Stop}catch{try{[Console]::Out.WriteLine($line)}catch{}}
}

function Save-OvernightState {
    Write-StreetJsonAtomic -Path $script:StatePath -Object $script:State -Depth 18
}

function Get-StageSafeName {
    param([Parameter(Mandatory=$true)][string]$Name)
    $safe=[regex]::Replace($Name,'[^A-Za-z0-9_.-]','-').Trim('-')
    if([string]::IsNullOrWhiteSpace($safe)){$safe='stage'}
    return $safe
}

function Test-OvernightStageRow {
    param([object]$Row)
    # Stage accounting must only consider real stage-result records. Auxiliary
    # evidence files (for example *-GATEWAY-FAILURE-LATEST.json) live beside the
    # results but carry no stage name; treating them as stages inflates failure
    # counts and crashes consumers that resolve a result path per stage name.
    if($null -eq $Row){return $false}
    if($null -eq $Row.PSObject -or $null -eq $Row.PSObject.Properties['stage']){return $false}
    return (-not [string]::IsNullOrWhiteSpace([string]$Row.stage))
}

function Get-OvernightPresentDetailRows {
    param([object]$Rows)
    # Normalize child detail rows for rendering and persistence. Missing lists,
    # $null entries, empty objects, and entries with neither name nor detail are
    # dropped so reports never print phantom "name :: detail" rows with both blank.
    $clean=@()
    foreach($entry in @($Rows)){
        if($null -eq $entry){continue}
        $name='';$detail=''
        if($null -ne $entry.PSObject -and $null -ne $entry.PSObject.Properties['name']){$name=[string]$entry.name}
        if($null -ne $entry.PSObject -and $null -ne $entry.PSObject.Properties['detail']){$detail=[string]$entry.detail}
        if([string]::IsNullOrWhiteSpace($name) -and [string]::IsNullOrWhiteSpace($detail)){continue}
        $clean+=,[pscustomobject]@{name=$name;detail=$detail}
    }
    return $clean
}

function Copy-OvernightReportedArtifact {
    param([Parameter(Mandatory=$true)][string]$StageName,[AllowEmptyString()][string]$ReportedArtifact='')
    if([string]::IsNullOrWhiteSpace($ReportedArtifact) -or [string]::IsNullOrWhiteSpace($script:ArtifactRoot)){return ''}
    if(-not(Test-Path -LiteralPath $ReportedArtifact -PathType Leaf)){return ''}
    try{
        $extension=[System.IO.Path]::GetExtension($ReportedArtifact)
        if([string]::IsNullOrWhiteSpace($extension) -or $extension.Length -gt 12){$extension='.txt'}
        $destination=Join-Path $script:ArtifactRoot ((Get-StageSafeName -Name $StageName)+'.reported'+$extension)
        Copy-Item -LiteralPath $ReportedArtifact -Destination $destination -Force -ErrorAction Stop
        return $destination
    }catch{
        Write-OvernightLine WARN ($StageName+' could not preserve a private copy of its reported artifact: '+$_.Exception.Message)
        return ''
    }
}

function Get-StageResultPath {
    param([Parameter(Mandatory=$true)][string]$Name)
    return (Join-Path $script:StageRoot ((Get-StageSafeName -Name $Name)+'.json'))
}

function Read-StageResult {
    param([Parameter(Mandatory=$true)][string]$Name)
    $path=Get-StageResultPath -Name $Name
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{return (Read-StreetJsonBounded -Path $path -MaximumBytes 4194304 -Description 'overnight stage result')}catch{return $null}
}

function Save-StageResult {
    param([Parameter(Mandatory=$true)]$Result)
    $path=Get-StageResultPath -Name ([string]$Result.stage)
    Write-StreetJsonAtomic -Path $path -Object $Result -Depth 12
}

function Get-StructuredChildResult {
    param([AllowEmptyString()][string]$Path='')
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    try{
        $record=Read-StreetJsonBounded -Path $Path -MaximumBytes 16777216 -Description 'overnight structured child result'
        foreach($propertyName in @('schemaVersion','releaseVersion','passCount','warnCount','failCount','results')){
            if($null -eq $record.PSObject.Properties[$propertyName]){throw ('Structured child result missing property '+$propertyName+'.')}
        }
        if([int]$record.schemaVersion -lt 1){throw 'Structured child result uses an unsupported schema version.'}
        if([string]$record.releaseVersion -ne [string]$ReleaseVersion){throw ('Structured child result release mismatch: expected '+$ReleaseVersion+'; got '+[string]$record.releaseVersion+'.')}
        $resultRows=@($record.results|Where-Object{$null -ne $_})
        if($resultRows.Count -eq 0){throw 'Structured child result has no executed or explicitly skipped rows.'}
        if(@($resultRows|Where-Object{[string]$_.Status -notin @('PASS','WARN','FAIL','SKIP','INFO')}).Count -gt 0){throw 'Structured child result contains an unknown status.'}
        $actualSkip=@($resultRows|Where-Object{[string]$_.Status -eq 'SKIP'}).Count
        if($null -ne $record.PSObject.Properties['skipCount'] -and $actualSkip -ne [int]$record.skipCount){throw 'Structured child skipped-count mismatch.'}
        $actualPass=@($resultRows|Where-Object{[string]$_.Status -eq 'PASS'}).Count
        $actualWarn=@($resultRows|Where-Object{[string]$_.Status -eq 'WARN'}).Count
        $actualFail=@($resultRows|Where-Object{[string]$_.Status -eq 'FAIL'}).Count
        if($actualPass -ne [int]$record.passCount -or $actualWarn -ne [int]$record.warnCount -or $actualFail -ne [int]$record.failCount){
            throw ('Structured child result count mismatch: declared '+[string]$record.passCount+'/'+[string]$record.warnCount+'/'+[string]$record.failCount+'; rows '+[string]$actualPass+'/'+[string]$actualWarn+'/'+[string]$actualFail+'.')
        }
        $failureRows=@($resultRows|Where-Object{[string]$_.Status -eq 'FAIL'}|ForEach-Object{[pscustomobject]@{name=[string]$_.Name;detail=[string]$_.Detail}})
        $warningRows=@($resultRows|Where-Object{[string]$_.Status -eq 'WARN'}|ForEach-Object{[pscustomobject]@{name=[string]$_.Name;detail=[string]$_.Detail}})
        return [pscustomobject]@{Pass=$actualPass;Warn=$actualWarn;Fail=$actualFail;FailureRows=$failureRows;WarningRows=$warningRows;Record=$record;Path=$Path}
    }catch{
        Write-OvernightLine WARN ('Structured child result could not be trusted: '+$_.Exception.Message+' | path='+$Path)
        return $null
    }
}

function Get-OvernightStageRows {
    $rows=@()
    if([string]::IsNullOrWhiteSpace([string]$script:StageRoot) -or -not(Test-Path -LiteralPath $script:StageRoot -PathType Container)){return @()}
    foreach($file in @(Get-ChildItem -LiteralPath $script:StageRoot -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{$rows+=,(Read-StreetJsonBounded -Path $file.FullName -MaximumBytes 4194304 -Description 'overnight stage result row')}catch{}
    }
    $rows=@($rows|Where-Object{Test-OvernightStageRow -Row $_})
    return @($rows|Sort-Object @{Expression={try{[datetime]$_.startedAt}catch{[datetime]::MaxValue}}},@{Expression={[string]$_.stage}})
}

function Write-OvernightCurrentSummary {
    if($null -eq $script:State -or [string]::IsNullOrWhiteSpace([string]$script:RunRoot)){return}
    $stageRows=@(Get-OvernightStageRows)
    $failed=@($stageRows|Where-Object{[string]$_.status -eq 'FAIL'})
    $warningBearing=@($stageRows|Where-Object{[int]$_.warnCount -gt 0 -or [string]$_.status -eq 'WARN'})
    $skipped=@($stageRows|Where-Object{[string]$_.status -eq 'SKIP'})
    $updated=(Get-Date).ToString('o')
    $currentStatus=if([string]$script:State.status -eq 'COMPLETE'){'COMPLETE'}else{'RUNNING'}
    $json=[pscustomobject]@{
        schemaVersion=1;releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;requestedMode=$script:RequestedMode;portableRoot=$script:PortableRoot;portableInstanceId=$script:PortableInstanceId;status=$currentStatus;finalStatus=[string]$script:State.finalStatus;updatedAt=$updated
        requestedHours=[double]$script:State.hours;startedAt=[string]$script:State.startedAt;targetEndTime=[string]$script:State.endTime
        stageCount=$stageRows.Count;failedStageCount=$failed.Count;warningStageCount=$warningBearing.Count;skippedStageCount=$skipped.Count
        soakCycleCount=[int]$script:State.soakCycleCount;lastStage=[string]$script:LastStage;containmentQuarantine=$script:State.containmentQuarantine;portableIdentityRebindCount=[int]$script:State.portableIdentityRebindCount;stages=@($stageRows);soakCycles=@($script:State.soakCycles)
    }
    $jsonPath=Join-Path $script:RunRoot 'CURRENT-SUMMARY.json';Write-StreetJsonAtomic -Path $jsonPath -Object $json -Depth 20
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY v'+$ReleaseVersion+' OVERNIGHT CERTIFICATION - CURRENT')
    $lines.Add(('='*88));$lines.Add('Status: '+$currentStatus);if($currentStatus -eq 'COMPLETE'){$lines.Add('Final verdict: '+[string]$script:State.finalStatus)};$lines.Add('Updated: '+$updated);$lines.Add('Run: '+[string]$script:State.runId);$lines.Add('Last stage: '+[string]$script:LastStage);$lines.Add('Soak cycles completed: '+[string]$script:State.soakCycleCount);$lines.Add('Stages so far: '+[string]$stageRows.Count+' | failed='+[string]$failed.Count+' | warning-bearing='+[string]$warningBearing.Count+' | skipped='+[string]$skipped.Count);$lines.Add('')
    if($failed.Count -gt 0){
        $lines.Add('FAILURES SO FAR')
        foreach($row in $failed){
            $lines.Add('[FAIL] '+[string]$row.stage+' | '+[string]$row.detail)
            foreach($failureRow in @($row.failureRows)){$lines.Add('  - '+[string]$failureRow.name+' :: '+[string]$failureRow.detail)}
        }
        $lines.Add('')
    }
    if($warningBearing.Count -gt 0){
        $lines.Add('WARNING-BEARING STAGES SO FAR')
        foreach($row in $warningBearing){$lines.Add('[WARN] '+[string]$row.stage+' | child warnings='+[string]$row.warnCount)}
        $lines.Add('')
    }
    $text=($lines -join [Environment]::NewLine)+[Environment]::NewLine
    $txtPath=Join-Path $script:RunRoot 'CURRENT-SUMMARY.txt';Write-StreetUtf8NoBom -Path $txtPath -Text $text
    if(-not [string]::IsNullOrWhiteSpace([string]$LatestPath)){Write-StreetUtf8NoBom -Path $LatestPath -Text $text}
}

function Get-ChildDetailRows {
    param([AllowEmptyString()][string]$Text='',[ValidateSet('FAIL','WARN')][string]$Status='FAIL')
    $rows=@()
    $pattern='(?im)^\['+[regex]::Escape($Status)+'\]\s+(.+?)(?:\s+::\s*|\s+\|\s*)(.*)$'
    foreach($detailMatch in [regex]::Matches([string]$Text,$pattern)){
        $rows+=,[pscustomobject]@{name=$detailMatch.Groups[1].Value.Trim();detail=$detailMatch.Groups[2].Value.Trim()}
    }
    return $rows
}

function Get-ChildSummaryCounts {
    param([AllowEmptyString()][string]$Text='')
    $pass=0;$warn=0;$fail=0;$found=$false
    $summaryMatches=[regex]::Matches([string]$Text,'(?im)SUMMARY\s*:\s*PASS\s*=\s*(\d+)\s*(?:\||\s)+\s*WARN\s*=\s*(\d+)\s*(?:\||\s)+\s*FAIL\s*=\s*(\d+)')
    if($summaryMatches.Count -gt 0){
        $summaryMatch=$summaryMatches[$summaryMatches.Count-1]
        $pass=[int]$summaryMatch.Groups[1].Value;$warn=[int]$summaryMatch.Groups[2].Value;$fail=[int]$summaryMatch.Groups[3].Value;$found=$true
    }else{
        $summaryMatches=[regex]::Matches([string]$Text,'(?im)(?:RETEST|TEST)\s*:\s*PASS\s*=\s*(\d+)(?:\s+WARN\s*=\s*(\d+))?\s+FAIL\s*=\s*(\d+)')
        if($summaryMatches.Count -gt 0){
            $summaryMatch=$summaryMatches[$summaryMatches.Count-1]
            $pass=[int]$summaryMatch.Groups[1].Value
            if($summaryMatch.Groups[2].Success){$warn=[int]$summaryMatch.Groups[2].Value}
            $fail=[int]$summaryMatch.Groups[3].Value;$found=$true
        }
    }
    return [pscustomobject]@{Pass=$pass;Warn=$warn;Fail=$fail;Found=$found}
}

function Get-OvernightChildActivity {
    param([string]$ActivityPath='',[string]$StdoutPath='')
    if(-not[string]::IsNullOrWhiteSpace($ActivityPath) -and (Test-Path -LiteralPath $ActivityPath -PathType Leaf)){
        try{
            $progress=Read-StreetJsonBounded -Path $ActivityPath -MaximumBytes 65536 -Description 'overnight child live progress'
            $name=[string]$progress.name;$state=[string]$progress.state;$detail=[string]$progress.detail
            if(-not[string]::IsNullOrWhiteSpace($name)){
                $value=('[PORTABLE-PROGRESS] '+$state+' '+$name)
                if(-not[string]::IsNullOrWhiteSpace($detail)){$value+=' :: '+$detail}
                if($value.Length -gt 280){$value=$value.Substring(0,280)}
                return $value
            }
        }catch{}
    }
    $tail=Read-OvernightLogTail -Path $StdoutPath -MaxBytes 65536
    if([string]::IsNullOrWhiteSpace($tail)){return ''}
    $activityMatches=[regex]::Matches($tail,'(?im)^\[PORTABLE-SUBTEST\]\s+(?:START|PASS|FAIL)\s+(.+)$')
    if($activityMatches.Count -eq 0){return ''}
    $value=('[PORTABLE-SUBTEST] '+$activityMatches[$activityMatches.Count-1].Groups[1].Value.Trim())
    if($value.Length -gt 240){$value=$value.Substring(0,240)}
    return $value
}

function Get-OvernightStageStatus {
    param(
        [int]$ExitCode=0,
        [bool]$TimedOut=$false,
        [AllowEmptyString()][string]$LaunchError='',
        [int]$FailCount=0
    )
    if(-not [string]::IsNullOrWhiteSpace($LaunchError)){return [pscustomobject]@{Status='FAIL';Reason='LAUNCH_ERROR';Detail=$LaunchError}}
    if($TimedOut){return [pscustomobject]@{Status='FAIL';Reason='OUTER_TIMEOUT';Detail='Owned child process tree exceeded the outer stage ceiling.'}}
    if($FailCount -gt 0){return [pscustomobject]@{Status='FAIL';Reason='CHILD_REPORTED_FAIL';Detail=('Child reported FAIL='+[string]$FailCount+'; fail count is authoritative even if the native exit code is zero.')}}
    if($ExitCode -ne 0){return [pscustomobject]@{Status='FAIL';Reason='CHILD_EXIT_NONZERO';Detail=('Child exit code '+[string]$ExitCode+'.')}}
    return [pscustomobject]@{Status='PASS';Reason='OK';Detail='Child exit code 0 and child-reported FAIL=0.'}
}

function ConvertTo-NativeQuotedArgument {
    param([AllowEmptyString()][string]$Value='')
    return (ConvertTo-StreetNativeArgument -Argument $Value)
}

# Retain raw child logs on disk; load only a bounded tail for display/fallback
# parsing. Structured JSON remains authoritative, never a truncated PASS guess.
function Read-OvernightLogTail {
    param([string]$Path,[int]$MaxBytes=2097152)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    try{
        $truncated=$stream.Length -gt $MaxBytes
        if($truncated){[void]$stream.Seek(-[int64]$MaxBytes,[IO.SeekOrigin]::End)}
        $reader=New-Object IO.StreamReader($stream,[Text.Encoding]::Default,$true)
        try{$tail=$reader.ReadToEnd()}finally{$reader.Dispose()}
        if($truncated){return ('[Bounded log tail; complete raw log: '+$Path+']'+[Environment]::NewLine+$tail)}
        return $tail
    }finally{$stream.Dispose()}
}

function Test-OvernightInferenceQuiescence {
    param([ValidateRange(1,60)][int]$WaitSeconds=12)
    $deadline=(Get-Date).AddSeconds($WaitSeconds)
    $cleanupAttempted=$false
    $last=$null
    do{
        try{$last=Get-StreetInferenceSystemStatus}catch{return [pscustomobject]@{Success=$false;Detail=('Inference isolation status failed: '+$_.Exception.Message);Status=$null}}
        $runnerCount=@($last.Runners).Count
        $detachedCount=@($last.DetachedAgentProcesses).Count
        if(-not [bool]$last.SlotActive -and $runnerCount -eq 0 -and $detachedCount -eq 0){
            return [pscustomobject]@{Success=$true;Detail='Inference slot and owned OpenClaw runner tree are quiescent.';Status=$last}
        }
        if(-not $cleanupAttempted -and @($last.Orphans).Count -gt 0){
            # This cleanup is restricted to Street-owned monitored/detached OpenClaw
            # process trees. It never grants authority to kill an arbitrary Ollama runner.
            try{[void](Clear-StreetOrphanedMonitoredRunners);$cleanupAttempted=$true}catch{}
        }
        Start-Sleep -Milliseconds 500
    }while((Get-Date) -lt $deadline)
    $ownerText=if($null -ne $last -and $null -ne $last.Owner){'ownerPid='+[string]$last.Owner.pid+'; agent='+[string]$last.Owner.agentId+'; session='+[string]$last.Owner.sessionLabel}else{'owner=none'}
    return [pscustomobject]@{Success=$false;Detail=('Post-stage inference isolation did not become quiescent within '+[string]$WaitSeconds+'s; slotActive='+[string]$last.SlotActive+'; runnerPids='+(@($last.Runners|ForEach-Object{[string]$_.ProcessId}) -join ',')+'; detachedAgentPids='+(@($last.DetachedAgentProcesses|ForEach-Object{[string]$_.ProcessId}) -join ',')+'; '+$ownerText+'.');Status=$last}
}

function Invoke-OvernightChildStageCore {
    param(
        [Parameter(Mandatory=$true)][string]$StageName,
        [Parameter(Mandatory=$true)][string]$ScriptRelativePath,
        [string[]]$Arguments=@(),
        [ValidateRange(1,240)][int]$TimeoutMinutes=60,
        [switch]$SoakStage
    )
    $liveRequested=($Arguments -contains '-ForceLiveChecks' -or $ScriptRelativePath -match '(?i)-(LIVE-CHAT|LONG-CONTEXT)-RETEST\.ps1$' -or [IO.Path]::GetFileName($ScriptRelativePath) -ieq 'TEST-STREET-MANAGED-WEB.ps1')
    if($script:ContainmentQuarantineActive -and -not(Test-OvernightStageSafeDuringContainmentQuarantine -ScriptRelativePath $ScriptRelativePath)){
        if(-not(Test-OvernightContainmentQuarantineRecovery)){
            return (Add-OvernightSkippedStage -StageName $StageName -Reason ('GLOBAL_CONTAINMENT_QUARANTINE: '+$script:ContainmentQuarantineDetail+' Trigger='+$script:ContainmentQuarantineStage+'. Only bounded read-only source/diagnostic evidence may continue until the owned process/inference state is proven quiescent.') -ClassificationReason 'CONTAINMENT_QUARANTINE')
        }
    }
    $portableSensitive=($StageName -match '^(?:10A-PORTABLE-PRODUCTION-STARTUP|10P-PORTABLE-INITIAL|SOAK-PORTABLE-PRODUCTION-\d+|SOAK-PORTABLE-\d+|89A-PORTABLE-PRODUCTION-STARTUP-FINAL|89P-PORTABLE-FINAL|09F-POST-DIET-PORTABLE-CHECKPOINT)$' -or ($StageName -eq '09D-DIET-COMPREHENSIVE' -and $script:RequestedMode -in @('Portable','Both')))
    if($portableSensitive){
        try{
            [void](Confirm-OvernightPortableIdentityFresh)
            # Arguments may have been built before a drive-letter relocation was detected.
            # Refresh exact portable-root parameters after the identity-based rebind.
            for($argumentIndex=0;$argumentIndex -lt ($Arguments.Count-1);$argumentIndex++){
                if([string]$Arguments[$argumentIndex] -in @('-PortableRoot','-Root')){$Arguments[$argumentIndex+1]=$script:PortableRoot}
            }
        }catch{
            return (Add-OvernightSkippedStage -StageName $StageName -Reason ('PORTABLE_IDENTITY_RECHECK_FAILED: '+[string]$_.Exception.Message+'. No identity-sensitive portable operation was attempted.') -ClassificationReason 'PORTABLE_IDENTITY_LOST')
        }
    }
    $resourceSensitive=($liveRequested -or $portableSensitive -or $StageName -eq '09D-DIET-COMPREHENSIVE')
    if($resourceSensitive){
        $resourceAdmission=Test-OvernightResourceAdmission -StageName $StageName -Required
        if(-not[bool]$resourceAdmission.Success){return (Add-OvernightSkippedStage -StageName $StageName -Reason ([string]$resourceAdmission.Detail) -ClassificationReason 'RESOURCE_ADMISSION_BLOCKED')}
    }
    if($liveRequested){
        $policyStage=Read-StageResult -Name '04C-INSTALLED-SCHEMA-POLICY'
        if($null -eq $policyStage -or $policyStage.status -notin @('PASS','WARN')){
            return (Add-OvernightSkippedStage -StageName $StageName -Reason 'BLOCKED: installed-schema policy was not verified. No model call attempted.' -ClassificationReason 'UNSAFE_PREREQUISITE')
        }
    }
    $fingerprint=Get-OvernightSafeCertificationFingerprint
    $script:LastStage=$StageName
    $freshSafety = $StageName -in @('00-V25.9-SOURCE-GATE','04C-INSTALLED-SCHEMA-POLICY','04N-V25.9-RELIABILITY-CHAOS','04O-V25.9-ACCELERATED-ENDURANCE','04P-V25.9-RUNTIME-HARDENING','05B-MANAGED-WEBONLY-END-TO-END','08-RUNTIME-READINESS','10Y-PORTABLE-PREPARATION','10A-PORTABLE-PRODUCTION-STARTUP','10P-PORTABLE-INITIAL','89P-PORTABLE-FINAL','90-FINAL-SOURCE-GATE','91-FINAL-RUNTIME-READINESS')
    if(-not $freshSafety -and -not $SoakStage -and @($script:State.completedStages) -contains $StageName){
        $saved=Read-StageResult -Name $StageName
        if($null -ne $saved -and $saved.status -in @('PASS','WARN') -and -not[string]::IsNullOrWhiteSpace([string]$fingerprint) -and (Test-StreetReusableCertificationResult -Result $saved -Fingerprint $fingerprint)){Write-OvernightLine INFO ('Resume: '+$StageName+' already completed as '+[string]$saved.status+'.');return $saved}
    }
    # Bound every child to its phase's absolute deadline. A legacy outer watchdog
    # is an upper limit, not permission to consume time reserved for Diet, the
    # first soak, and final certification. Exhaustion is explicit failing coverage.
    $phaseDeadline=[datetime]$script:PhaseDeadline
    if($phaseDeadline -gt [datetime]::MinValue){
        $availableSeconds=($phaseDeadline-(Get-Date)).TotalSeconds
        if($availableSeconds -lt 60){
            return (Add-OvernightSkippedStage -StageName $StageName -Reason ('DEADLINE_BUDGET: phase deadline '+$phaseDeadline.ToString('o')+' was reached before required stage start.') -ClassificationReason 'DEADLINE_BUDGET')
        }
        $phaseCapMinutes=[int][Math]::Floor($availableSeconds/60)
        if($phaseCapMinutes -lt $TimeoutMinutes){
            Write-OvernightLine WARN ($StageName+' outer watchdog capped from '+[string]$TimeoutMinutes+'m to '+[string]$phaseCapMinutes+'m by protected phase deadline '+$phaseDeadline.ToString('o')+'. A timeout will remain FAIL evidence.')
            $TimeoutMinutes=$phaseCapMinutes
        }
    }
    $scriptPath=Join-Path $PackRoot $ScriptRelativePath
    $start=Get-Date
    $safe=Get-StageSafeName -Name $StageName
    $stdoutPath=Join-Path $script:LogRoot ($safe+'.stdout.txt')
    $stderrPath=Join-Path $script:LogRoot ($safe+'.stderr.txt')
    $combinedPath=Join-Path $script:LogRoot ($safe+'.log.txt')
    $effectiveArguments=@($Arguments)
    $childFileName=[System.IO.Path]::GetFileName($ScriptRelativePath)
    $activityPath=''
    if($childFileName -ieq 'TEST-STREET-PORTABLE-OVERNIGHT.ps1'){
        $activityPath=Join-Path $script:SelfTestResultRoot ($safe+'.activity.json')
        if(Test-Path -LiteralPath $activityPath -PathType Leaf){Remove-Item -LiteralPath $activityPath -Force -ErrorAction Stop}
        $effectiveArguments+=@('-ProgressPath',$activityPath)
    }
    $isSelfTest=($childFileName -ieq 'RUN-STREET-SELF-TEST.ps1')
    $isStructuredRetest=($childFileName -match '(?i)-(?:LIVE-CHAT|LONG-CONTEXT)-RETEST\.ps1$' -or $childFileName -in @('TEST-STREET-HARDENING.ps1','TEST-STREET-POST-EXAM.ps1','TEST-STREET-DISCOVERY.ps1','TEST-STREET-PYTHON.ps1','TEST-STREET-FOCUSED.ps1','TEST-STREET-MANAGED-WEB.ps1','RUN-STREET-UPGRADE-REHEARSAL.ps1','TEST-STREET-SOURCE-GATE.ps1','TEST-STREET-ENDURANCE.ps1','TEST-STREET-V25.0-HARDENING.ps1','TEST-STREET-V25.2-HARDENING.ps1','TEST-STREET-RELIABILITY-CHAOS.ps1','TEST-STREET-PORTABLE-OVERNIGHT.ps1','PREPARE-STREET-PORTABLE-OVERNIGHT.ps1'))
    $structuredResultPath='';$selfTestTextPath=''
    if($isSelfTest){
        $selfTestTextPath=Join-Path $script:SelfTestResultRoot ($safe+'.txt')
        $structuredResultPath=Join-Path $script:SelfTestResultRoot ($safe+'.json')
        $effectiveArguments+=@('-ReportPath',$selfTestTextPath,'-JsonReportPath',$structuredResultPath)
    }elseif($isStructuredRetest){
        $structuredResultPath=Join-Path $script:SelfTestResultRoot ($safe+'.json')
        $effectiveArguments+=@('-JsonReportPath',$structuredResultPath)
    }
    if(-not [string]::IsNullOrWhiteSpace($structuredResultPath) -and (Test-Path -LiteralPath $structuredResultPath -PathType Leaf)){
        Remove-Item -LiteralPath $structuredResultPath -Force -ErrorAction Stop
    }
    if(-not(Test-Path -LiteralPath $scriptPath -PathType Leaf)){
        $missing=[pscustomobject]@{stage=$StageName;status='FAIL';exitCode=127;timedOut=$false;startedAt=$start.ToString('o');endedAt=(Get-Date).ToString('o');durationSeconds=0;script=$ScriptRelativePath;arguments=@($effectiveArguments);logPath=$combinedPath;rawStdoutPath=$stdoutPath;rawStderrPath=$stderrPath;reportedArtifact='';reportedArtifactCopy='';structuredResultPath=$structuredResultPath;passCount=0;warnCount=0;failCount=1;failureRows=@([pscustomobject]@{name='Required certification script';detail='Required certification script is missing.'});warningRows=@();summarySource='none';classificationReason='SCRIPT_MISSING';detail='Required certification script is missing.'}
        Save-StageResult -Result $missing
        if(-not $SoakStage){$script:State.completedStages=@($script:State.completedStages)+@($StageName);Save-OvernightState}
        Write-OvernightLine FAIL ($StageName+' missing: '+$ScriptRelativePath)
        try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed: '+$_.Exception.Message)}
        return $missing
    }
    Write-OvernightLine RUNNING ($StageName+' starting; timeout='+[string]$TimeoutMinutes+'m; script='+$ScriptRelativePath)
    $nativeArgs=New-Object 'System.Collections.Generic.List[string]'
    foreach($part in @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$scriptPath)+$effectiveArguments){$nativeArgs.Add((ConvertTo-NativeQuotedArgument -Value ([string]$part)))}
    $argumentLine=$nativeArgs -join ' '
    $proc=$null;$procStartUtc='';$timedOut=$false;$launchError=''
    try{
        $proc=Start-Process -FilePath $PowerShellExe -ArgumentList $argumentLine -PassThru -NoNewWindow -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
        try{$procStartUtc=$proc.StartTime.ToUniversalTime().ToString('o')}catch{try{$identity=Get-StreetProcessIdentity -ProcessId ([int]$proc.Id);if([bool]$identity.Alive){$procStartUtc=[string]$identity.StartUtc}}catch{}}
        $stageDeadline=$start.AddMinutes($TimeoutMinutes)
        $lastHeartbeat=$start
        while(-not $proc.HasExited){
            Start-Sleep -Seconds 5
            $proc.Refresh()
            $now=Get-Date
            if($now -ge $stageDeadline){
                $timedOut=$true
                Write-OvernightLine WARN ($StageName+' exceeded its outer '+[string]$TimeoutMinutes+' minute ceiling; terminating only the owned child process tree.')
                try{
                    $cleanup=Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $procStartUtc -GraceMilliseconds 1500
                    if(-not[bool]$cleanup.Stopped){$launchError='Timeout cleanup did not stop the owned child process tree: '+[string]$cleanup.Detail}
                }catch{$launchError='Timeout cleanup failed safely: '+$_.Exception.Message}
                try{[void]$proc.WaitForExit(10000)}catch{}
                $containmentUnresolved=$false
                try{
                    $proc.Refresh()
                    if(-not $proc.HasExited){$containmentUnresolved=$true}
                }catch{$containmentUnresolved=$true}
                if($containmentUnresolved){
                    $containmentDetail='RUNTIME_CONTAINMENT_UNRESOLVED: timed-out owned child PID '+[string]$proc.Id+' did not confirm exit after identity-safe cleanup and the bounded wait. Global containment quarantine blocks later process-sensitive/state-mutating stages until quiescence is proven.'
                    if([string]::IsNullOrWhiteSpace($launchError)){$launchError=$containmentDetail}else{$launchError=$launchError+' | '+$containmentDetail}
                    Set-OvernightContainmentQuarantine -StageName $StageName -Detail $containmentDetail -ProcessId ([int]$proc.Id) -ProcessStartUtc $procStartUtc
                }
                break
            }
            if(($now-$lastHeartbeat).TotalSeconds -ge 30){$activity=Get-OvernightChildActivity -ActivityPath $activityPath -StdoutPath $stdoutPath;$activitySuffix=if([string]::IsNullOrWhiteSpace($activity)){''}else{'; activity='+$activity};Write-OvernightLine RUNNING ($StageName+' still active; elapsed='+([math]::Round(($now-$start).TotalMinutes,1)).ToString()+'m'+$activitySuffix+'.');$lastHeartbeat=$now}
        }
        if(-not $timedOut){$proc.WaitForExit()}
    }catch{$launchError=$_.Exception.Message}
    $end=Get-Date
    $stdout=Read-OvernightLogTail -Path $stdoutPath
    $stderr=Read-OvernightLogTail -Path $stderrPath
    $combined='STDOUT'+[Environment]::NewLine+$stdout+[Environment]::NewLine+'STDERR'+[Environment]::NewLine+$stderr
    Write-StreetUtf8NoBom -Path $combinedPath -Text $combined
    $exitCode=if(-not[string]::IsNullOrWhiteSpace($launchError)){125}elseif($timedOut){124}elseif($null -ne $proc){[int]$proc.ExitCode}else{125}
    if($null -ne $proc){try{$proc.Dispose()}catch{};$proc=$null}

    $failureRows=@();$warningRows=@();$summarySource='stdout'
    $structured=if(-not[string]::IsNullOrWhiteSpace($structuredResultPath)){Get-StructuredChildResult -Path $structuredResultPath}else{$null}
    if($null -ne $structured){
        $counts=[pscustomobject]@{Pass=[int]$structured.Pass;Warn=[int]$structured.Warn;Fail=[int]$structured.Fail;Found=$true}
        $failureRows=@($structured.FailureRows);$warningRows=@($structured.WarningRows)
        $summarySource='STRUCTURED_CHILD_JSON'
    }else{
        # The child's stdout owns its certification summary. Stderr is preserved for diagnostics,
        # but an incidental SUMMARY-like line on stderr must never override the child's final stdout result.
        $counts=Get-ChildSummaryCounts -Text $stdout
        if(-not [bool]$counts.Found){
            $counts=Get-ChildSummaryCounts -Text $combined
            $summarySource=$(if([bool]$counts.Found){'combined-fallback'}else{'none'})
        }
        $failureRows=@(Get-ChildDetailRows -Text $stdout -Status FAIL)
        $warningRows=@(Get-ChildDetailRows -Text $stdout -Status WARN)
    }
    if(($isSelfTest -or $isStructuredRetest) -and $null -eq $structured){
        $counts.Fail=[math]::Max(1,[int]$counts.Fail)
        $failureRows+=@([pscustomobject]@{name='Structured test evidence';detail='Required child JSON is missing, malformed, stale or internally inconsistent.'})
    }
    if($exitCode -ne 0 -and @($failureRows).Count -eq 0){
        $stdoutDiagnostic=([string]$stdout).Trim()
        $stderrDiagnostic=([string]$stderr).Trim()
        $failureRows+=@([pscustomobject]@{name='Child process diagnostic tail';detail=('exit='+[string]$exitCode+'; stdoutTail='+$stdoutDiagnostic+'; stderrTail='+$stderrDiagnostic)})
        $counts.Fail=[math]::Max(1,[int]$counts.Fail)
    }
    $classification=Get-OvernightStageStatus -ExitCode $exitCode -TimedOut:$timedOut -LaunchError $launchError -FailCount ([int]$counts.Fail)
    $status=[string]$classification.Status
    if($null -ne $structured -and $null -ne $structured.Record.PSObject.Properties['skipCount'] -and [int]$structured.Record.skipCount -gt 0 -and [string]$structured.Record.scope -eq 'FOCUSED_ONLY' -and [int]$counts.Fail -eq 0){$status='SKIP'}
    elseif($status -eq 'PASS' -and [int]$counts.Warn -gt 0){$status='WARN'}
    $liveChecksState='N/A'
    if($null -ne $structured -and $null -ne $structured.Record.PSObject.Properties['liveChecks']){$liveChecksState=[string]$structured.Record.liveChecks}
    $reportedArtifact=if($isSelfTest -and -not[string]::IsNullOrWhiteSpace($selfTestTextPath) -and (Test-Path -LiteralPath $selfTestTextPath -PathType Leaf)){$selfTestTextPath}else{''}
    if([string]::IsNullOrWhiteSpace($reportedArtifact)){
        $artifactMatch=[regex]::Match($stdout,'(?im)^(?:Latest|Diagnostics written to)\s*:\s*(.+)$')
        if($artifactMatch.Success){$reportedArtifact=$artifactMatch.Groups[1].Value.Trim()}
    }
    $reportedArtifactCopy=Copy-OvernightReportedArtifact -StageName $StageName -ReportedArtifact $reportedArtifact
    if($portableSensitive -and $status -eq 'FAIL' -and -not[string]::IsNullOrWhiteSpace([string]$script:PortableRoot)){
        $gatewayEvidence=Join-Path ([string]$script:PortableRoot) 'PortableDiagnostics\startup\GATEWAY-FAILURE-LATEST.json'
        if(Test-Path -LiteralPath $gatewayEvidence -PathType Leaf){
            $gatewayEvidenceCopy=Join-Path $script:StageRoot ((Get-StageSafeName -Name $StageName)+'-GATEWAY-FAILURE-LATEST.json')
            try{Copy-Item -LiteralPath $gatewayEvidence -Destination $gatewayEvidenceCopy -Force -ErrorAction Stop;$failureRows+=@([pscustomobject]@{name='Portable Gateway failure evidence';detail=('Preserved before disposable cleanup: '+$gatewayEvidenceCopy)})}catch{$warningRows+=@([pscustomobject]@{name='Portable Gateway failure evidence';detail=('Could not copy '+$gatewayEvidence+': '+$_.Exception.Message)})}
        }
    }
    if($liveRequested){
        $isolation=Test-OvernightInferenceQuiescence -WaitSeconds 12
        if(-not [bool]$isolation.Success){
            $failureRows+=@([pscustomobject]@{name='Post-stage inference isolation';detail=[string]$isolation.Detail})
            $counts.Fail=[int]$counts.Fail+1
            $status='FAIL'
            $classification=[pscustomobject]@{Status='FAIL';Reason='POST_STAGE_INFERENCE_NOT_QUIESCENT';Detail='The live child completed but its Street-owned inference/process state did not quiesce. The failure is attributed to this stage and global containment quarantine prevents contamination of later process-sensitive stages.'}
            Set-OvernightContainmentQuarantine -StageName $StageName -Detail ([string]$isolation.Detail)
        }
    }
    $detail=[string]$classification.Detail
    $stageResult=[pscustomobject]@{stage=$StageName;status=$status;exitCode=$exitCode;timedOut=$timedOut;startedAt=$start.ToString('o');endedAt=$end.ToString('o');durationSeconds=[math]::Round(($end-$start).TotalSeconds,3);script=$ScriptRelativePath;arguments=@($effectiveArguments);logPath=$combinedPath;rawStdoutPath=$stdoutPath;rawStderrPath=$stderrPath;reportedArtifact=$reportedArtifact;reportedArtifactCopy=$reportedArtifactCopy;structuredResultPath=$structuredResultPath;passCount=[int]$counts.Pass;warnCount=[int]$counts.Warn;failCount=[int]$counts.Fail;failureRows=@($failureRows);warningRows=@($warningRows);summarySource=$summarySource;liveChecks=$liveChecksState;classificationReason=[string]$classification.Reason;detail=$detail}
    $stageResult|Add-Member -NotePropertyName fingerprint -NotePropertyValue (Get-OvernightSafeCertificationFingerprint) -Force
    Save-StageResult -Result $stageResult
    if(-not $SoakStage){$script:State.completedStages=@($script:State.completedStages)+@($StageName);Save-OvernightState}
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed: '+$_.Exception.Message)}
    Write-OvernightLine $status ($StageName+' completed in '+([math]::Round(($end-$start).TotalMinutes,1)).ToString()+'m; exit='+[string]$exitCode+'; PASS/WARN/FAIL='+[string]$counts.Pass+'/'+[string]$counts.Warn+'/'+[string]$counts.Fail+'.')
    foreach($failureRow in $failureRows){Write-OvernightLine FAIL ($StageName+' child FAIL: '+[string]$failureRow.name+' :: '+[string]$failureRow.detail)}
    if(-not [string]::IsNullOrWhiteSpace($reportedArtifact)){Write-OvernightLine INFO ($StageName+' artifact: '+$reportedArtifact)}
    if(-not [string]::IsNullOrWhiteSpace($structuredResultPath)){Write-OvernightLine INFO ($StageName+' structured result: '+$structuredResultPath)}
    return $stageResult
}


function Invoke-OvernightChildStage {
    param(
        [Parameter(Mandatory=$true)][string]$StageName,
        [Parameter(Mandatory=$true)][string]$ScriptRelativePath,
        [string[]]$Arguments=@(),
        [ValidateRange(1,240)][int]$TimeoutMinutes=60,
        [switch]$SoakStage
    )
    try{
        return (Invoke-OvernightChildStageCore @PSBoundParameters)
    }catch{
        $controllerError=$_.Exception.Message
        $now=Get-Date
        if([string]::IsNullOrWhiteSpace($script:StageRoot) -or -not(Test-Path -LiteralPath $script:StageRoot -PathType Container)){
            throw ('CERTIFICATION_STATE_UNWRITABLE: failed to persist controller-stage failure for '+$StageName+'. original='+$controllerError+' | persistence=stage-results storage is unavailable')
        }
        $result=[pscustomobject]@{
            stage=$StageName;status='FAIL';exitCode=126;timedOut=$false;startedAt=$now.ToString('o');endedAt=$now.ToString('o');durationSeconds=0
            script=$ScriptRelativePath;arguments=@($Arguments);logPath='';rawStdoutPath='';rawStderrPath='';reportedArtifact='';reportedArtifactCopy='';structuredResultPath=''
            passCount=0;warnCount=0;failCount=1
            failureRows=@([pscustomobject]@{name='Overnight controller stage processing';detail=$controllerError})
            warningRows=@();summarySource='controller-wrapper';liveChecks='N/A';classificationReason='CONTROLLER_STAGE_EXCEPTION'
            detail=('The child-stage controller encountered an exception after/beside child execution. Independent later stages may continue. Global containment quarantine still blocks unsafe later work when containment cannot be proven. '+$controllerError)
            fingerprint=(Get-OvernightSafeCertificationFingerprint)
        }
        try{
            Save-StageResult -Result $result
            if(-not $SoakStage -and $StageName -notin @($script:State.completedStages)){$script:State.completedStages=@($script:State.completedStages)+@($StageName);Save-OvernightState}
        }catch{
            throw ('CERTIFICATION_STATE_UNWRITABLE: failed to persist controller-stage failure for '+$StageName+'. original='+$controllerError+' | persistence='+$_.Exception.Message)
        }
        try{Write-OvernightLine FAIL ($StageName+' controller-side exception was contained as stage evidence: '+$controllerError)}catch{}
        try{Write-OvernightCurrentSummary}catch{try{Write-OvernightLine WARN ('Current summary update failed after contained stage error: '+$_.Exception.Message)}catch{}}
        return $result
    }
}

function Add-OvernightSkippedStage {
    param([Parameter(Mandatory=$true)][string]$StageName,[Parameter(Mandatory=$true)][string]$Reason,[ValidateSet('PREREQUISITE_SKIP','UNSAFE_PREREQUISITE','DEADLINE_BUDGET','CONTAINMENT_QUARANTINE','RESOURCE_ADMISSION_BLOCKED','PORTABLE_IDENTITY_LOST')][string]$ClassificationReason='PREREQUISITE_SKIP')
    if(@($script:State.completedStages) -contains $StageName){$saved=Read-StageResult -Name $StageName;if($null -ne $saved){return $saved}}
    $now=Get-Date
    $result=[pscustomobject]@{stage=$StageName;status='SKIP';exitCode=0;timedOut=$false;startedAt=$now.ToString('o');endedAt=$now.ToString('o');durationSeconds=0;script='';arguments=@();logPath='';reportedArtifact='';reportedArtifactCopy='';structuredResultPath='';passCount=0;warnCount=0;failCount=0;failureRows=@();warningRows=@();summarySource='none';classificationReason=$ClassificationReason;detail=$Reason}
    Save-StageResult -Result $result
    $script:State.completedStages=@($script:State.completedStages)+@($StageName);Save-OvernightState
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed: '+$_.Exception.Message)}
    Write-OvernightLine WARN ($StageName+' skipped: '+$Reason)
    return $result
}

function Test-OvernightStageFitsBeforeDeadline {
    param([Parameter(Mandatory=$true)][datetime]$EndTime,[ValidateRange(1,1440)][int]$EstimatedMinutes,[ValidateRange(0,1440)][int]$FinalReserveMinutes=5)
    $remaining=($EndTime-[datetime]::Now).TotalMinutes
    return ($remaining -ge ($EstimatedMinutes+$FinalReserveMinutes))
}

function Write-OvernightRuntimeSnapshot {
    param([Parameter(Mandatory=$true)][int]$Cycle)
    $rows=@()
    foreach($processName in @('ollama','llama-server')){
        $processRows=@()
        try{
            $processRows=@(Get-Process -Name $processName -ErrorAction SilentlyContinue)
            foreach($processRow in $processRows){
                $cpuSeconds=0.0;try{$cpuSeconds=[double]$processRow.CPU}catch{}
                $rows+=,[pscustomobject]@{name=[string]$processRow.ProcessName;id=[int]$processRow.Id;workingSetMB=[math]::Round(([double]$processRow.WorkingSet64/1MB),2);privateMB=[math]::Round(([double]$processRow.PrivateMemorySize64/1MB),2);cpuSeconds=[math]::Round($cpuSeconds,2)}
            }
        }finally{foreach($processRow in $processRows){if($null -ne $processRow){try{$processRow.Dispose()}catch{}}}}
    }
    $processor=$null;$topology=$null
    $probeWarnings=New-Object 'System.Collections.Generic.List[string]'
    try{$processor=Get-StreetDirectOllamaProcessorState -Model ([string]$ReleaseProfile.CertificationModel)}catch{$probeWarnings.Add('processor probe failed: '+[string]$_.Exception.Message)}
    try{$topology=Get-StreetOllamaProcessTopology}catch{$probeWarnings.Add('topology probe failed: '+[string]$_.Exception.Message)}
    $snapshot=[pscustomobject]@{cycle=$Cycle;createdAt=(Get-Date).ToString('o');processes=@($rows);processor=$processor;topology=$topology;probeWarnings=@($probeWarnings.ToArray())}
    $path=Join-Path $script:SnapshotRoot ('cycle-'+$Cycle.ToString('0000')+'.json')
    Write-StreetJsonAtomic -Path $path -Object $snapshot -Depth 12
    $warningRows=@($probeWarnings.ToArray()|ForEach-Object{[pscustomobject]@{name='Runtime snapshot probe';detail=[string]$_}})
    return [pscustomobject]@{Path=$path;warningRows=@($warningRows)}
}

function Invoke-OvernightRuntimeSnapshotStage {
    param([Parameter(Mandatory=$true)][int]$Cycle)
    $stageName='SOAK-'+$Cycle.ToString('0000')+'-RUNTIME-SNAPSHOT'
    $script:LastStage=$stageName
    $start=Get-Date
    $snapshotPath=''
    $errorText=''
    $warningRows=@()
    try{
        $snapshotRecord=Write-OvernightRuntimeSnapshot -Cycle $Cycle
        $snapshotPath=[string]$snapshotRecord.Path
        $warningRows=@($snapshotRecord.WarningRows)
    }catch{$errorText=[string]$_.Exception.Message}
    $end=Get-Date
    $passed=[string]::IsNullOrWhiteSpace($errorText)
    $status=if(-not $passed){'FAIL'}elseif($warningRows.Count -gt 0){'WARN'}else{'PASS'}
    $detail=if(-not $passed){'Runtime snapshot capture failed but the soak controller will continue: '+$errorText}elseif($warningRows.Count -gt 0){'Runtime snapshot captured with '+[string]$warningRows.Count+' probe warning(s): '+$snapshotPath}else{'Runtime snapshot captured: '+$snapshotPath}
    $result=[pscustomobject]@{
        stage=$stageName;status=$status;exitCode=$(if($passed){0}else{1});timedOut=$false
        startedAt=$start.ToString('o');endedAt=$end.ToString('o');durationSeconds=[math]::Round(($end-$start).TotalSeconds,3)
        script='<controller:runtime-snapshot>';arguments=@([string]$Cycle);logPath='';rawStdoutPath='';rawStderrPath='';reportedArtifact=$snapshotPath;reportedArtifactCopy='';structuredResultPath=''
        passCount=$(if($passed){1}else{0});warnCount=$warningRows.Count;failCount=$(if($passed){0}else{1})
        failureRows=$(if($passed){@()}else{@([pscustomobject]@{name='Runtime snapshot';detail=$detail})});warningRows=@($warningRows)
        summarySource='controller-runtime-snapshot';liveChecks='N/A';classificationReason=$(if(-not $passed){'RUNTIME_SNAPSHOT_FAILED'}elseif($warningRows.Count -gt 0){'RUNTIME_SNAPSHOT_PROBE_WARN'}else{'RUNTIME_SNAPSHOT_PASS'});detail=$detail
        fingerprint=(Get-OvernightSafeCertificationFingerprint)
    }
    Save-StageResult -Result $result
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed after '+$stageName+': '+$_.Exception.Message)}
    Write-OvernightLine ([string]$result.status) ($stageName+' :: '+$detail)
    return $result
}

function New-OvernightCycleSummary {
    param(
        [Parameter(Mandatory=$true)][int]$Cycle,
        [Parameter(Mandatory=$true)][datetime]$StartedAt,
        [Parameter(Mandatory=$true)][datetime]$EndedAt,
        [Parameter(Mandatory=$true)][object[]]$Stages,
        [AllowEmptyString()][string]$SnapshotPath=''
    )
    $cycleFail=0;$cycleWarn=0;$stageNames=@()
    foreach($cycleStage in $Stages){
        if([string]$cycleStage.status -notin @('PASS','WARN')){$cycleFail++}
        $cycleWarn+=[int]$cycleStage.warnCount
        $stageNames+=[string]$cycleStage.stage
    }
    return [pscustomobject]@{cycle=$Cycle;startedAt=$StartedAt.ToString('o');endedAt=$EndedAt.ToString('o');durationSeconds=[math]::Round(($EndedAt-$StartedAt).TotalSeconds,3);status=$(if($cycleFail -eq 0){'PASS'}else{'FAIL'});failedStages=$cycleFail;warningRows=$cycleWarn;snapshotPath=$SnapshotPath;stageNames=$stageNames}
}

function Initialize-OvernightRun {
    if($Resume){
        $candidates=@(Get-ChildItem -LiteralPath $CertificationRoot -Directory -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending)
        foreach($candidate in $candidates){
            $candidateStatePath=Join-Path $candidate.FullName 'run-state.json'
            if(-not(Test-Path -LiteralPath $candidateStatePath -PathType Leaf)){continue}
            try{$candidateState=Read-StreetJsonBounded -Path $candidateStatePath -MaximumBytes 4194304 -Description 'overnight resume state'}catch{continue}
            if([string]$candidateState.releaseVersion -eq $ReleaseVersion -and [math]::Abs(([double]$candidateState.hours)-$Hours) -lt 0.0001 -and ([string]$candidateState.status -ne 'COMPLETE' -or [string]$candidateState.finalStatus -ne 'PASS')){
                if($null -eq $candidateState.PSObject.Properties['requestedMode'] -or [string]$candidateState.requestedMode -cne $script:RequestedMode){throw 'RESUME_MODE_MISMATCH: incomplete overnight evidence belongs to another requested mode.'}
                if($script:RequestedMode -in @('Portable','Both')){
                    if($null -eq $candidateState.PSObject.Properties['portableInstanceId']){throw 'RESUME_PORTABLE_INSTANCE_MISMATCH: incomplete overnight evidence does not contain a portable identity field.'}
                    $resumePortableInstanceId=[string]$candidateState.portableInstanceId
                    if(-not[string]::IsNullOrWhiteSpace($resumePortableInstanceId) -and [string]$resumePortableInstanceId -cne $script:PortableInstanceId){throw 'RESUME_PORTABLE_INSTANCE_MISMATCH: incomplete overnight evidence belongs to another portable appliance or the previously bound appliance is not currently identity-proven.'}
                }
                $script:RunRoot=$candidate.FullName;$script:StatePath=$candidateStatePath;$script:State=$candidateState
                break
            }
        }
    }
    if([string]::IsNullOrWhiteSpace($script:RunRoot)){
        $runId=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        $script:RunRoot=Join-Path $CertificationRoot $runId
        New-Item -ItemType Directory -Path $script:RunRoot -Force|Out-Null
        $script:StatePath=Join-Path $script:RunRoot 'run-state.json'
        $started=Get-Date
        $script:State=[pscustomobject]@{schemaVersion=5;releaseVersion=$ReleaseVersion;hours=$Hours;requestedMode=$script:RequestedMode;portableRoot=$script:PortableRoot;portableInstanceId=$script:PortableInstanceId;portableIdentityRebindCount=0;runId=$runId;startedAt=$started.ToString('o');endTime=$started.AddHours($Hours).ToString('o');status='RUNNING';completedStages=@();soakCycleCount=0;soakCycles=@();finalStatus='PENDING';completedAt='';containmentQuarantine=[pscustomobject]@{active=$false;stage='';detail='';processId=0;processStartUtc='';activatedAt='';clearedAt=''};postPassWebLearning=[pscustomobject]@{requested=(-not $NoPostPassWebLearning);status='PENDING';startedAt='';processId=0;detail=''}}
        Save-OvernightState
    }
    if($null -eq $script:State.PSObject.Properties['postPassWebLearning']){$script:State|Add-Member -NotePropertyName postPassWebLearning -NotePropertyValue ([pscustomobject]@{requested=(-not $NoPostPassWebLearning);status='PENDING';startedAt='';processId=0;detail=''})}
    if($null -eq $script:State.PSObject.Properties['portableIdentityRebindCount']){$script:State|Add-Member -NotePropertyName portableIdentityRebindCount -NotePropertyValue 0}
    if($null -eq $script:State.PSObject.Properties['containmentQuarantine']){$script:State|Add-Member -NotePropertyName containmentQuarantine -NotePropertyValue ([pscustomobject]@{active=$false;stage='';detail='';processId=0;processStartUtc='';activatedAt='';clearedAt=''})}
    if([bool]$script:State.containmentQuarantine.active){$script:ContainmentQuarantineActive=$true;$script:ContainmentQuarantineStage=[string]$script:State.containmentQuarantine.stage;$script:ContainmentQuarantineDetail=[string]$script:State.containmentQuarantine.detail;$script:ContainmentQuarantineProcessId=[int]$script:State.containmentQuarantine.processId;$script:ContainmentQuarantineProcessStartUtc=[string]$script:State.containmentQuarantine.processStartUtc;[void](Test-OvernightContainmentQuarantineRecovery)}
    $script:StageRoot=Join-Path $script:RunRoot 'stage-results';New-Item -ItemType Directory -Path $script:StageRoot -Force|Out-Null
    $script:LogRoot=Join-Path $script:RunRoot 'logs';New-Item -ItemType Directory -Path $script:LogRoot -Force|Out-Null
    $script:SnapshotRoot=Join-Path $script:RunRoot 'snapshots';New-Item -ItemType Directory -Path $script:SnapshotRoot -Force|Out-Null
    $script:ArtifactRoot=Join-Path $script:RunRoot 'preserved-artifacts';New-Item -ItemType Directory -Path $script:ArtifactRoot -Force|Out-Null
    $script:SelfTestResultRoot=Join-Path $script:RunRoot 'self-test-results';New-Item -ItemType Directory -Path $script:SelfTestResultRoot -Force|Out-Null
    if($Resume -and $null -ne $script:State){
        $script:State.status='RUNNING'
        $script:State.finalStatus='PENDING'
        $script:State.completedAt=''
        $script:State.requestedMode=$script:RequestedMode
        if($script:RequestedMode -in @('Portable','Both')){
            # A drive-letter relocation is valid only after the exact portableInstanceId was re-proven above.
            $script:State.portableRoot=$script:PortableRoot
            $script:State.portableInstanceId=$script:PortableInstanceId
        }
        Save-OvernightState
    }
    $script:RunLog=Join-Path $script:RunRoot 'overnight.log.txt'
    if(-not(Test-Path -LiteralPath $script:RunLog -PathType Leaf)){Initialize-StreetUtf8NoBomLog -Path $script:RunLog}
    Write-StreetUtf8NoBom -Path $LatestPath -Text ('ACTIVE RUN: '+$script:RunRoot+[Environment]::NewLine+'State: '+$script:StatePath+[Environment]::NewLine)
}


function Get-OvernightRegularCoverageRequirements {
    return @(
        [pscustomobject]@{id='package-release';required=$true;requirePass=$false;patterns=@('^00-V25\.9-SOURCE-GATE$','^01-STATIC-PREFLIGHT$','^04K-RELEASE-AUDIT$','^90-FINAL-SOURCE-GATE$','^90B-FINAL-STATIC-RECHECK$');detail='Package/release integrity and broad static validation'},
        [pscustomobject]@{id='python-runtime';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$');detail='Packaged Python resolver and regression suites'},
        [pscustomobject]@{id='packaged-regression-inventory';required=$true;requirePass=$true;patterns=@('^04G-PYTHON-REGRESSIONS$');detail='Every packaged executable Python regression is classified and executed: test_*.py module suites through the dependency-free runner and v*.py standalone historical suites directly; support files excluded explicitly; no curated subset'},
        [pscustomobject]@{id='sealed-package-immutability';required=$true;requirePass=$true;patterns=@('^00A-PACKAGE-IMMUTABILITY-PREFLIGHT$','^04G0-PACKAGE-IMMUTABILITY-BEFORE-PYTHON$','^04G1-PACKAGE-IMMUTABILITY-AFTER-PYTHON$','^93-FINAL-PACKAGE-IMMUTABILITY$');detail='Sealed payload and human-readable full-source inventory remain byte-stable before, during and after certification'},
        [pscustomobject]@{id='recent-windows-failure-regressions';required=$true;requirePass=$true;patterns=@('^04Q-RECENT-WINDOWS-FAILURE-REGRESSIONS$');detail='Recent Windows/Diet/overnight regressions are re-executed as a named gate in addition to the complete packaged regression inventory'},
        [pscustomobject]@{id='learning-judge-manager-loop';required=$true;requirePass=$true;patterns=@('^05-FULL-LIVE-SELF-TEST$','^05B-MANAGED-WEBONLY-END-TO-END$');detail='Live learner/Judge/Manager/controller integration plus governed web-only artifact chain'},
        [pscustomobject]@{id='dashboard-runtime-handoff';required=$true;requirePass=$true;patterns=@('^05-FULL-LIVE-SELF-TEST$','^04J-POST-EXAM-HANDOFF$','^91-FINAL-RUNTIME-READINESS$');detail='Dashboard/runtime readiness, menu handoff and final runtime availability'},
        [pscustomobject]@{id='host-temp-cleanliness';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^09-DIAGNOSTICS-INITIAL$','^92-DIAGNOSTICS-FINAL$');detail='Runtime temp/log/state hygiene and final host-cleanliness diagnostics'},
        [pscustomobject]@{id='final-regression-rechecks';required=$true;requirePass=$true;patterns=@('^90-FINAL-SOURCE-GATE$','^90B-FINAL-STATIC-RECHECK$','^91-FINAL-RUNTIME-READINESS$','^92-DIAGNOSTICS-FINAL$');detail='Final source/static/runtime/diagnostic rechecks after soak'},
        [pscustomobject]@{id='native-powershell';required=$true;requirePass=$false;patterns=@('^04A-NATIVE-HARDENING$','^04L-EVOLUTION-RESUME$');detail='Native PowerShell behavior and evolution transport'},
        [pscustomobject]@{id='reliability-chaos';required=$true;requirePass=$true;patterns=@('^04N-V25\.9-RELIABILITY-CHAOS$');detail='Isolated native recovery, durability, resource, provider, restart and anti-rollback failure certification'},
        [pscustomobject]@{id='source-parse-gate';required=$true;requirePass=$true;patterns=@('^00-V25\.9-SOURCE-GATE$','^90-FINAL-SOURCE-GATE$');detail='PowerShell parser gate before imports and again after the overnight run'},
        [pscustomobject]@{id='bounded-runtime-artifacts';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^04O-V25\.9-ACCELERATED-ENDURANCE$');detail='Bounded log tails, diagnostic retention and hot mutable state'},
        [pscustomobject]@{id='platform-process-supervision';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^08-RUNTIME-READINESS$','^91-FINAL-RUNTIME-READINESS$');detail='Detached process lifecycle, PID identity and Windows/Linux process-tree ownership'},
        [pscustomobject]@{id='hot-state-bounds';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^04O-V25\.9-ACCELERATED-ENDURANCE$');detail='Accepted work externalization and bounded learning-state hot window'},
        [pscustomobject]@{id='retirement-index';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^04O-V25\.9-ACCELERATED-ENDURANCE$');detail='Incremental retirement-ledger head/index, idempotency and strict URL-once behavior'},
        [pscustomobject]@{id='structured-telemetry';required=$true;requirePass=$true;patterns=@('^04P-V25\.9-RUNTIME-HARDENING$','^09-DIAGNOSTICS-INITIAL$','^92-DIAGNOSTICS-FINAL$');detail='Stable JSON/OpenMetrics telemetry for dashboards and SRE monitoring'},
        [pscustomobject]@{id='accelerated-endurance';required=$true;requirePass=$true;patterns=@('^04O-V25\.9-ACCELERATED-ENDURANCE$');detail='Trend/plateau certification for hot-state size, ledger append latency, runtime file count and process handles'},
        [pscustomobject]@{id='schema-provider';required=$true;requirePass=$false;patterns=@('^04C-INSTALLED-SCHEMA-POLICY$','^05-FULL-LIVE-SELF-TEST$');detail='Installed OpenClaw schema/provider policy'},
        [pscustomobject]@{id='ollama-model-context-topology';required=$true;requirePass=$false;patterns=@('^07-LONG-CONTEXT$','^08-RUNTIME-READINESS$','^91-FINAL-RUNTIME-READINESS$');detail='Ollama model identity, context and process topology'},
        [pscustomobject]@{id='web-search-fetch';required=$true;requirePass=$false;patterns=@('^04H-WEB-SEARCH-DEPENDENCY$','^05-FULL-LIVE-SELF-TEST$','^05B-MANAGED-WEBONLY-END-TO-END$','^SOAK-\d+-MANAGED-WEBONLY$');detail='Real web search/fetch availability plus synthesis path'},
        [pscustomobject]@{id='managed-webonly';required=$true;requirePass=$true;patterns=@('^05B-MANAGED-WEBONLY-END-TO-END$','^SOAK-\d+-MANAGED-WEBONLY$');detail='Exact isolated dashboard-option-2 managed WebOnly controller path'},
        [pscustomobject]@{id='web-report-artifact-chain';required=$true;requirePass=$true;patterns=@('^05B-MANAGED-WEBONLY-END-TO-END$','^SOAK-\d+-MANAGED-WEBONLY$');detail='Accepted Street web report, normalized record, exact preserved evidence and independent Judge artifact all revalidated after the exact WebOnly controller run'},
        [pscustomobject]@{id='web-acceptance-durability';required=$true;requirePass=$true;patterns=@('^05B-MANAGED-WEBONLY-END-TO-END$','^SOAK-\d+-MANAGED-WEBONLY$');detail='Accepted web state, immutable accepted-work record, knowledge capsule, catalog, durable knowledge view and due Manager artifact all agree'},
        [pscustomobject]@{id='source-governance';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^04L-EVOLUTION-RESUME$');detail='Exact-URL retirement, source-limited rotation and evidence minimums'},
        [pscustomobject]@{id='review-routing';required=$true;requirePass=$false;patterns=@('^04L-EVOLUTION-RESUME$','^05B-MANAGED-WEBONLY-END-TO-END$');detail='Learner/Judge/Manager routing, ambiguity fail-closed, correction/rejection'},
        [pscustomobject]@{id='resume-checkpoints';required=$true;requirePass=$false;patterns=@('^04-CONTROLLER-RELIABILITY$','^04L-EVOLUTION-RESUME$');detail='Work journal and controller resume behavior'},
        [pscustomobject]@{id='pdf-learning';required=$true;requirePass=$false;patterns=@('^04B-PORTABLE-SYNC-LEARNER-REHEARSAL$','^04I-V22-OPERATOR-PDF-RUNTIME$');detail='PDF preparation/checkpoint/review pipeline'},
        [pscustomobject]@{id='regular-learning';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^05-FULL-LIVE-SELF-TEST$');detail='Regular learner/reviewer/controller contracts'},
        [pscustomobject]@{id='question-governance';required=$true;requirePass=$false;patterns=@('^04I-DISCOVERY-CURRICULUM$','^04L-EVOLUTION-RESUME$');detail='Question bank novelty and governed approval'},
        [pscustomobject]@{id='structured-finance';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^04K-RELEASE-AUDIT$');detail='Deterministic CSV/finance arithmetic and provenance'},
        [pscustomobject]@{id='feedback-reporting';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^04K-RELEASE-AUDIT$');detail='Methodology, executive report and untrusted feedback loop'},
        [pscustomobject]@{id='diagnostics-privacy';required=$true;requirePass=$false;patterns=@('^09-DIAGNOSTICS-INITIAL$','^92-DIAGNOSTICS-FINAL$');detail='Diagnostics collection, redaction and final snapshot'},
        [pscustomobject]@{id='cleanup-safety';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^04K-RELEASE-AUDIT$');detail='Junk cleanup path safety and bounded failure handling'},
        [pscustomobject]@{id='portable-sync';required=$true;requirePass=$false;patterns=@('^04B-PORTABLE-SYNC-LEARNER-REHEARSAL$');detail='Portable runtime, two-way sync and relocation rehearsal'},
        [pscustomobject]@{id='model-qualification';required=$true;requirePass=$false;patterns=@('^04F-MODEL-METADATA$','^03-MODEL-PROFILE-COMPAT$');detail='Model metadata/profile/qualification boundary'},
        [pscustomobject]@{id='runtime-controls';required=$true;requirePass=$false;patterns=@('^04A-NATIVE-HARDENING$','^08-RUNTIME-READINESS$','^91-FINAL-RUNTIME-READINESS$');detail='Locks, stop/restart ownership and runtime health'},
        [pscustomobject]@{id='long-context';required=$true;requirePass=$false;patterns=@('^07-LONG-CONTEXT$','^SOAK-\d+-LONG-CONTEXT$');detail='Certified extended-context path'},
        [pscustomobject]@{id='live-chat';required=$true;requirePass=$false;patterns=@('^06-OPENCLAW-LIVE-CHAT$','^SOAK-\d+-OPENCLAW-CHAT$');detail='Live OpenClaw chat path'},
        [pscustomobject]@{id='edge-lite-profile';required=$true;requirePass=$false;patterns=@('^04G-PYTHON-REGRESSIONS$','^09P-PI-READ-ONLY-PREVIEW$');detail='EDGE-LITE profile/transport contracts; real Pi write/recall remains external'},
        [pscustomobject]@{id='final-handoff';required=$true;requirePass=$false;patterns=@('^04J-POST-EXAM-HANDOFF$','^90-FINAL-SOURCE-GATE$','^90B-FINAL-STATIC-RECHECK$','^91-FINAL-RUNTIME-READINESS$','^92-DIAGNOSTICS-FINAL$');detail='Morning report and post-exam handoff safety'},
        [pscustomobject]@{id='physical-usb-second-host';required=$false;requirePass=$true;patterns=@();detail='Requires a physical removable drive and second Windows host'},
        [pscustomobject]@{id='real-pi-write-recall';required=$false;requirePass=$true;patterns=@();detail='Requires configured Raspberry Pi hardware and explicit remote write/recall test'},
        [pscustomobject]@{id='power-loss-reboot';required=$false;requirePass=$true;patterns=@();detail='Requires destructive external power/reboot testing'}
    )
}

function Get-OvernightCoverageRequirements {
    param([ValidateSet('Regular','Portable','Both')][string]$Mode='Regular')
    $requirements=New-Object 'System.Collections.Generic.List[object]'
    $requirements.Add([pscustomobject]@{id='diet-comprehensive-controller';required=$true;requirePass=$true;patterns=@('^09D-DIET-COMPREHENSIVE$');detail='The real RUN-STREET-DIET-COMPREHENSIVE.ps1 controller executes under overnight supervision; regression tests alone cannot satisfy this coverage.'})
    if($Mode -in @('Regular','Both')){
        foreach($item in @(Get-OvernightRegularCoverageRequirements)){$requirements.Add($item)}
    }
    if($Mode -in @('Portable','Both')){
        foreach($item in @(
            [pscustomobject]@{id='portable-self-preparation';required=$true;requirePass=$false;patterns=@('^10Y-PORTABLE-PREPARATION$');detail='Bounded portable recovery ladder attempts repair/certification first, then transactional U1 rebuild + U3 verification + U5/U4 recertification when needed'},
            [pscustomobject]@{id='portable-production-startup';required=$true;requirePass=$true;patterns=@('^10A-PORTABLE-PRODUCTION-STARTUP$');detail='Exact operator USB production startup path executes START-STREET-PORTABLE.ps1 -CertificationMode and proves certificationMode=true/status=PASS'},
            [pscustomobject]@{id='portable-production-restart-soak';required=$true;requirePass=$true;patterns=@('^SOAK-PORTABLE-PRODUCTION-\d+$');detail='At least one fresh exact production USB startup is repeated after initial certification during the soak window'},
            [pscustomobject]@{id='portable-final-production-startup';required=$true;requirePass=$true;patterns=@('^89A-PORTABLE-PRODUCTION-STARTUP-FINAL$');detail='Exact production USB startup still passes at the end of the overnight before final cleanup/integrity checks'},
            [pscustomobject]@{id='portable-component-failure-catalog';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$');detail='Broad portable component, recovery and known-failure catalog remains distinct from exact production startup certification'},
            [pscustomobject]@{id='portable-usb-identity';required=$true;requirePass=$true;patterns=@('^10A-PORTABLE-PRODUCTION-STARTUP$','^10P-PORTABLE-INITIAL$','^09F-POST-DIET-PORTABLE-CHECKPOINT$','^SOAK-PORTABLE-\d+$','^89P-PORTABLE-FINAL$');detail='Exact portableInstanceId/media identity throughout the run'},
            [pscustomobject]@{id='portable-upstream-openclaw';required=$true;requirePass=$true;patterns=@('^10A-PORTABLE-PRODUCTION-STARTUP$','^10P-PORTABLE-INITIAL$','^89P-PORTABLE-FINAL$');detail='Vendored OpenClaw-USB-Portable USB-direct environment and provenance'},
            [pscustomobject]@{id='portable-quoted-path-execution';required=$true;requirePass=$true;patterns=@('^10A-PORTABLE-PRODUCTION-STARTUP$','^10P-PORTABLE-INITIAL$');detail='Real OpenClaw PowerShell bridge executes from the Street Advisory path without cmd.exe quoting/splitting'},
            [pscustomobject]@{id='portable-legacy-cache-auto-copy';required=$true;requirePass=$true;patterns=@('^10A-PORTABLE-PRODUCTION-STARTUP$','^10P-PORTABLE-INITIAL$');detail='Normal startup path proves unresolved legacy cache is blocked rather than auto-copied'},
            [pscustomobject]@{id='portable-ollama-lifecycle';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$');detail='Portable private Ollama/API/model lifecycle proof performed once'},
            [pscustomobject]@{id='portable-failure-recovery';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$');detail='Scratch-only failure/recovery matrix with authoritative USB preservation'},
            [pscustomobject]@{id='portable-operational-control-drift';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$','^09F-POST-DIET-PORTABLE-CHECKPOINT$','^SOAK-PORTABLE-\d+$','^89P-PORTABLE-FINAL$');detail='Operational package-to-USB control hashes remain exact throughout portable checkpoints'},
            [pscustomobject]@{id='portable-direct-usb-persistence';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$','^09F-POST-DIET-PORTABLE-CHECKPOINT$','^SOAK-PORTABLE-\d+$','^89P-PORTABLE-FINAL$');detail='Durable direct USB write/read/delete continues to work for Street and OpenClaw state throughout the run'},
            [pscustomobject]@{id='portable-host-cleanliness';required=$true;requirePass=$true;patterns=@('^10P-PORTABLE-INITIAL$','^09F-POST-DIET-PORTABLE-CHECKPOINT$','^SOAK-PORTABLE-\d+$','^89P-PORTABLE-FINAL$');detail='No Street host OpenClaw cache/temp residue and USB OpenClaw temp clean'},
            [pscustomobject]@{id='portable-soak-stability';required=$true;requirePass=$true;patterns=@('^SOAK-PORTABLE-\d+$');detail='Lightweight portable identity/integrity/free-space/quiescence checkpoint per soak cycle'}
        )){$requirements.Add($item)}
        if($Mode -eq 'Portable'){
            foreach($item in @(
                [pscustomobject]@{id='physical-usb-second-host';required=$false;requirePass=$true;patterns=@();detail='Requires a physical removable drive and second Windows host'},
                [pscustomobject]@{id='real-pi-write-recall';required=$false;requirePass=$true;patterns=@();detail='Requires configured Raspberry Pi hardware and explicit remote write/recall test'},
                [pscustomobject]@{id='power-loss-reboot';required=$false;requirePass=$true;patterns=@();detail='Requires destructive external power/reboot testing'}
            )){$requirements.Add($item)}
        }
    }
    return @($requirements.ToArray())
}

function Get-OvernightCoverageLedger {
    param([Parameter(Mandatory=$true)][object[]]$StageRows,[ValidateSet('Regular','Portable','Both')][string]$Mode='Regular')
    $ledger=New-Object 'System.Collections.Generic.List[object]'
    foreach($requirement in @(Get-OvernightCoverageRequirements -Mode $Mode)){
        $coverageMatches=@()
        foreach($row in @($StageRows)){
            $name=[string]$row.stage
            foreach($pattern in @($requirement.patterns)){if($name -match $pattern){$coverageMatches+=,$row;break}}
        }
        $accepted=@($coverageMatches|Where-Object{if([bool]$requirement.requirePass){[string]$_.status -eq 'PASS'}else{[string]$_.status -in @('PASS','WARN')}})
        $failedMatches=@($coverageMatches|Where-Object{[string]$_.status -eq 'FAIL'})
        $status=if($failedMatches.Count -gt 0){'EXERCISED_FAILED'}elseif($accepted.Count -gt 0){'COVERED'}elseif($coverageMatches.Count -gt 0){'INCONCLUSIVE_OR_FAILED'}else{'NOT_TESTED'}
        $ledger.Add([pscustomobject]@{id=[string]$requirement.id;required=[bool]$requirement.required;status=$status;detail=[string]$requirement.detail;evidenceStages=@($coverageMatches|ForEach-Object{[string]$_.stage});acceptedStages=@($accepted|ForEach-Object{[string]$_.stage})})
    }
    return $ledger.ToArray()
}

function Get-OvernightPortableFailureClassLedger {
    param([Parameter(Mandatory=$true)][object[]]$StageRows)
    # Preserve the worst observed status for a failure class across all portable checkpoints.
    # A later PASS must never hide an earlier FAIL/WARN from the same overnight run.
    $severity=@{'INFO'=0;'PASS'=1;'WARN'=2;'FAIL'=3}
    $classes=@{}
    foreach($row in @($StageRows|Where-Object{[string]$_.stage -match '^(?:10P-PORTABLE-INITIAL|SOAK-PORTABLE-\d+|89P-PORTABLE-FINAL)$'})){
        if([string]::IsNullOrWhiteSpace([string]$row.structuredReportPath) -or -not(Test-Path -LiteralPath ([string]$row.structuredReportPath) -PathType Leaf)){continue}
        try{
            $record=Read-StreetJsonBounded -Path ([string]$row.structuredReportPath) -MaximumBytes 16777216 -Description 'overnight structured report'
            foreach($entry in @($record.failureClassLedger)){
                if($null -eq $entry -or [string]::IsNullOrWhiteSpace([string]$entry.failureClass)){continue}
                $key=[string]$entry.failureClass
                $status=([string]$entry.status).ToUpperInvariant()
                if(-not $severity.ContainsKey($status)){$status='FAIL'}
                if(-not $classes.ContainsKey($key)){
                    $classes[$key]=[ordered]@{failureClass=$key;status=$status;evidenceStages=(New-Object 'System.Collections.Generic.List[string]');evidence=(New-Object 'System.Collections.Generic.List[object]')}
                }elseif($severity[$status] -gt $severity[[string]$classes[$key].status]){
                    $classes[$key].status=$status
                }
                if(-not $classes[$key].evidenceStages.Contains([string]$row.stage)){$classes[$key].evidenceStages.Add([string]$row.stage)}
                foreach($evidenceRow in @($entry.evidence)){$classes[$key].evidence.Add($evidenceRow)}
            }
        }catch{
            $key='portable-structured-evidence'
            if(-not $classes.ContainsKey($key)){
                $classes[$key]=[ordered]@{failureClass=$key;status='FAIL';evidenceStages=(New-Object 'System.Collections.Generic.List[string]');evidence=(New-Object 'System.Collections.Generic.List[object]')}
            }
            if(-not $classes[$key].evidenceStages.Contains([string]$row.stage)){$classes[$key].evidenceStages.Add([string]$row.stage)}
            $classes[$key].evidence.Add([pscustomobject]@{name='structured-result';status='FAIL';detail=$_.Exception.Message})
        }
    }
    $result=New-Object 'System.Collections.Generic.List[object]'
    foreach($key in @($classes.Keys|Sort-Object)){
        $item=$classes[$key]
        $result.Add([pscustomobject][ordered]@{failureClass=[string]$item.failureClass;status=[string]$item.status;evidenceStages=@($item.evidenceStages.ToArray());evidence=@($item.evidence.ToArray())})
    }
    return @($result.ToArray())
}

function Get-OvernightLaneStatus {
    param([Parameter(Mandatory=$true)][ValidateSet('Regular','Portable')][string]$Lane,[Parameter(Mandatory=$true)][object[]]$StageRows)
    if($Lane -eq 'Regular' -and $script:RequestedMode -notin @('Regular','Both')){return 'NOT_REQUESTED'}
    if($Lane -eq 'Portable' -and $script:RequestedMode -notin @('Portable','Both')){return 'NOT_REQUESTED'}
    $required=@(Get-StreetOvernightRequiredStages -Mode $Lane)
    $names=@($StageRows|ForEach-Object{[string]$_.stage})
    if(@($required|Where-Object{$_ -notin $names}).Count -gt 0){return 'FAIL'}
    $patterns=if($Lane -eq 'Portable'){'^(?:10Y-PORTABLE-PREPARATION|10Z-PORTABLE-IDENTITY-ADMISSION|10A-PORTABLE-PRODUCTION-STARTUP|10P-PORTABLE-INITIAL|SOAK-PORTABLE-PRODUCTION-\d+|SOAK-PORTABLE-\d+|89A-PORTABLE-PRODUCTION-STARTUP-FINAL|89P-PORTABLE-FINAL)$'}else{'^(?!10Y-PORTABLE-PREPARATION$|10Z-PORTABLE-IDENTITY-ADMISSION$|10A-PORTABLE-PRODUCTION-STARTUP$|10P-PORTABLE-INITIAL$|SOAK-PORTABLE-\d+$|89P-PORTABLE-FINAL$).+'}
    if(@($StageRows|Where-Object{[string]$_.stage -match $patterns -and [string]$_.status -in @('FAIL','SKIP')}).Count -gt 0){return 'FAIL'}
    $ledger=@(Get-OvernightCoverageLedger -StageRows $StageRows -Mode $Lane)
    if(@($ledger|Where-Object{[bool]$_.required -and [string]$_.status -ne 'COVERED'}).Count -gt 0){return 'FAIL'}
    return 'PASS'
}

function Protect-OvernightSupportBundleForSharing {
    param([Parameter(Mandatory=$true)][string]$BundleRoot)
    $root=[IO.Path]::GetFullPath($BundleRoot)
    $allowed=@('.txt','.log','.json','.jsonl','.md','.csv','.yaml','.yml','.xml','.html','.htm')
    $excluded=New-Object 'System.Collections.Generic.List[object]'
    foreach($file in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction Stop)){
        if($file.Name -ieq 'BUNDLE-MANIFEST.json'){continue}
        $relative=$file.FullName.Substring($root.Length).TrimStart([char]92,[char]47).Replace([char]92,'/')
        $extension=[IO.Path]::GetExtension($file.Name).ToLowerInvariant()
        if($extension -notin $allowed){
            $excluded.Add([pscustomobject]@{path=$relative;reason='non-text file excluded from shareable bundle'})
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            continue
        }
        if([int64]$file.Length -gt 33554432){
            $excluded.Add([pscustomobject]@{path=$relative;reason='text file exceeds 32 MiB shareable redaction bound'})
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            continue
        }
        $raw=[IO.File]::ReadAllText($file.FullName,[Text.Encoding]::UTF8)
        $safe=ConvertTo-StreetShareableDiagnosticText -Text $raw
        Write-StreetUtf8NoBom -Path $file.FullName -Text $safe
    }
    $entries=New-Object 'System.Collections.Generic.List[object]'
    foreach($file in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction Stop|Where-Object{$_.Name -ine 'BUNDLE-MANIFEST.json'}|Sort-Object FullName)){
        $relative=$file.FullName.Substring($root.Length).TrimStart([char]92,[char]47).Replace([char]92,'/')
        $entries.Add([pscustomobject]@{path=$relative;size=[int64]$file.Length;sha256=(Get-StreetFileSha256Atomic -Path $file.FullName)})
    }
    $manifest=[pscustomobject]@{schemaVersion=1;kind='street-advisory-shareable-support-bundle';releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;createdAt=(Get-Date).ToString('o');credentialsRedacted=$true;userProfilePathsRedacted=$true;nonTextFilesExcluded=$true;fileCount=$entries.Count;files=@($entries.ToArray());excluded=@($excluded.ToArray())}
    $manifestPath=Join-Path $root 'BUNDLE-MANIFEST.json'
    Write-StreetJsonAtomic -Path $manifestPath -Object $manifest -Depth 10 -Durable
    $check=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 16777216 -Description 'shareable support bundle manifest'
    if([int]$check.fileCount -ne $entries.Count){throw 'SUPPORT_BUNDLE_MANIFEST_COUNT_MISMATCH'}
    foreach($entry in @($check.files)){
        $candidate=[IO.Path]::GetFullPath((Join-Path $root ([string]$entry.path)))
        [void](Assert-StreetPathWithinRoot -Root $root -Path $candidate -Description 'support bundle manifest file')
        if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){throw ('SUPPORT_BUNDLE_MANIFEST_MISSING: '+[string]$entry.path)}
        if([int64](Get-Item -LiteralPath $candidate -Force).Length -ne [int64]$entry.size){throw ('SUPPORT_BUNDLE_MANIFEST_SIZE_MISMATCH: '+[string]$entry.path)}
        if((Get-StreetFileSha256Atomic -Path $candidate) -cne [string]$entry.sha256){throw ('SUPPORT_BUNDLE_MANIFEST_HASH_MISMATCH: '+[string]$entry.path)}
    }
    return $manifestPath
}

function Write-OvernightSupportBundle {
    param([Parameter(Mandatory=$true)][object[]]$StageRows,[Parameter(Mandatory=$true)][object[]]$CoverageLedger,[string[]]$MissingRequiredCoverage=@())
    $bundle=Join-Path $script:RunRoot 'SUPPORT-BUNDLE'
    $zipPath=Join-Path $script:RunRoot 'SUPPORT-BUNDLE.zip'
    if($script:SupportBundleCurrent -and (Test-Path -LiteralPath $bundle -PathType Container)){
        Write-OvernightLine INFO 'Support bundle already represents the final stage evidence; reusing it without rebuilding or recompressing.'
        return $bundle
    }
    # A resumed/previously aborted run may have an older partial convenience bundle.
    # Rebuild it once from authoritative stage results before marking it current.
    if(Test-Path -LiteralPath $bundle){Remove-Item -LiteralPath $bundle -Recurse -Force -ErrorAction Stop}
    if(Test-Path -LiteralPath $zipPath -PathType Leaf){Remove-Item -LiteralPath $zipPath -Force -ErrorAction Stop}
    $stageCopyRoot=Join-Path $bundle 'stage-results';$problemLogRoot=Join-Path $bundle 'problem-logs'
    New-Item -ItemType Directory -Path $stageCopyRoot -Force|Out-Null;New-Item -ItemType Directory -Path $problemLogRoot -Force|Out-Null
    Write-StreetJsonAtomic -Path (Join-Path $bundle 'coverage.json') -Object ([pscustomobject]@{releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;missingRequiredCoverage=@($MissingRequiredCoverage);coverage=@($CoverageLedger)}) -Depth 12
    $problems=@($StageRows|Where-Object{[string]$_.status -in @('FAIL','WARN','SKIP') -or [int]$_.warnCount -gt 0 -or [int]$_.failCount -gt 0})
    Write-StreetJsonAtomic -Path (Join-Path $bundle 'failures-and-warnings.json') -Object ([pscustomobject]@{releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;problemCount=$problems.Count;stages=@($problems)}) -Depth 14
    foreach($row in @($StageRows)){
        if(-not(Test-OvernightStageRow -Row $row)){continue}
        $source=Get-StageResultPath -Name ([string]$row.stage)
        if(Test-Path -LiteralPath $source -PathType Leaf){Copy-Item -LiteralPath $source -Destination (Join-Path $stageCopyRoot ([IO.Path]::GetFileName($source))) -Force -ErrorAction SilentlyContinue}
    }
    foreach($row in $problems){
        if(-not(Test-OvernightStageRow -Row $row)){continue}
        if(-not[string]::IsNullOrWhiteSpace([string]$row.logPath) -and (Test-Path -LiteralPath ([string]$row.logPath) -PathType Leaf)){
            Copy-Item -LiteralPath ([string]$row.logPath) -Destination (Join-Path $problemLogRoot ((Get-StageSafeName -Name ([string]$row.stage))+'.log.txt')) -Force -ErrorAction SilentlyContinue
        }
    }
    $crashPath=Join-Path $script:RunRoot 'CRASH.txt'
    if(Test-Path -LiteralPath $crashPath -PathType Leaf){Copy-Item -LiteralPath $crashPath -Destination (Join-Path $bundle 'CRASH.txt') -Force -ErrorAction SilentlyContinue}
    foreach($summaryName in @('SUMMARY.txt','SUMMARY.json')){
        $summarySource=Join-Path $script:RunRoot $summaryName
        if(Test-Path -LiteralPath $summarySource -PathType Leaf){Copy-Item -LiteralPath $summarySource -Destination (Join-Path $bundle $summaryName) -Force -ErrorAction Stop}
    }
    if(-not[string]::IsNullOrWhiteSpace([string]$script:StatePath) -and (Test-Path -LiteralPath $script:StatePath -PathType Leaf)){Copy-Item -LiteralPath $script:StatePath -Destination (Join-Path $bundle 'overnight-state.json') -Force -ErrorAction SilentlyContinue}
    if(-not[string]::IsNullOrWhiteSpace([string]$script:RunLog) -and (Test-Path -LiteralPath $script:RunLog -PathType Leaf)){Copy-Item -LiteralPath $script:RunLog -Destination (Join-Path $bundle 'overnight.log.txt') -Force -ErrorAction SilentlyContinue}
    # Preserve a machine-readable resource/admission snapshot in the one-file handoff.
    # This is diagnostic evidence only; support-bundle creation must not mutate
    # retirement state or turn a completed certification into a failure.
    $resourceEvidencePath=Join-Path $bundle 'RESOURCE-ADMISSION.json'
    try{
        $memoryEvidence=Get-StreetMemoryHealth
        $storageEvidence=Get-StreetStorageHealth -Path $StateBase
        $processEvidence=Get-StreetProcessScalarSnapshot -ProcessId $PID
        $historyEvidence=$null
        $historyPath=''
        if(Get-Command Get-StreetWebSourceHistoryPath -CommandType Function -ErrorAction SilentlyContinue){$historyPath=Get-StreetWebSourceHistoryPath}
        if(-not[string]::IsNullOrWhiteSpace($historyPath)){$historyEvidence=Get-StreetWebSourceHistoryStatus -Path $historyPath}
        $ollamaBaseUri=''
        $ollamaVersion=''
        $openClawVersion=''
        $activeModelProfile=$null
        try{
            $ollamaBaseUri=Get-StreetOllamaBaseUri
            $ollamaVersionReply=Invoke-RestMethod -Uri ($ollamaBaseUri+'/api/version') -Method Get -TimeoutSec 5 -ErrorAction Stop
            if($null -ne $ollamaVersionReply -and $null -ne $ollamaVersionReply.PSObject.Properties['version']){$ollamaVersion=[string]$ollamaVersionReply.version}
        }catch{$ollamaVersion='unavailable: '+[string]$_.Exception.Message}
        try{
            if(Get-Command openclaw -ErrorAction SilentlyContinue){
                $openClawVersionCapture=Invoke-StreetOpenClawUtilityCaptureMonitored -Arguments @('--version') -TimeoutSeconds 15 -Activity 'OpenClaw version evidence'
                if([bool]$openClawVersionCapture.Success){$openClawVersion=([string]$openClawVersionCapture.Output).Trim()}else{$openClawVersion='unavailable: '+([string]$openClawVersionCapture.Output).Trim()}
            }else{$openClawVersion='command not found'}
        }catch{$openClawVersion='unavailable: '+[string]$_.Exception.Message}
        try{$activeModelProfile=Get-StreetAdvisoryActiveModelProfile}catch{$activeModelProfile=[pscustomobject]@{captureError=[string]$_.Exception.Message}}

        $admissionProfile=[pscustomobject]@{
            waitSeconds=[int]$ReleaseProfile.ReliabilityModelAdmissionWaitSeconds
            sampleSeconds=[int]$ReleaseProfile.ReliabilityModelAdmissionSampleSeconds
            healthySamples=[int]$ReleaseProfile.ReliabilityModelAdmissionHealthySamples
            memoryResumeMarginBytes=[long]$ReleaseProfile.ReliabilityMemoryResumeMarginBytes
            diskResumeMarginBytes=[long]$ReleaseProfile.ReliabilityDiskResumeMarginBytes
            retrySeconds=[int]$ReleaseProfile.ReliabilityResourcePressureRetrySeconds
        }
        $resourceEvidence=[pscustomobject]@{
            schemaVersion=1
            releaseVersion=$ReleaseVersion
            runId=[string]$script:State.runId
            capturedAtUtc=[datetime]::UtcNow.ToString('o')
            powershellVersion=[string]$PSVersionTable.PSVersion
            ollamaBaseUri=$ollamaBaseUri
            ollamaVersion=$ollamaVersion
            openClawVersion=$openClawVersion
            activeModelProfile=$activeModelProfile
            process=$processEvidence
            memory=$memoryEvidence
            storage=$storageEvidence
            admissionPolicy=$admissionProfile
            webRetirement=$historyEvidence
            webHistoryPath=$historyPath
            readOnlyRetirementStatus=$true
        }
        Write-StreetJsonAtomic -Path $resourceEvidencePath -Object $resourceEvidence -Depth 12
    }catch{
        Write-StreetJsonAtomic -Path $resourceEvidencePath -Object ([pscustomobject]@{schemaVersion=1;releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;capturedAtUtc=[datetime]::UtcNow.ToString('o');captureError=[string]$_.Exception.Message;readOnlyRetirementStatus=$true}) -Depth 8
        Write-OvernightLine WARN ('Support-bundle resource/admission snapshot was incomplete: '+$_.Exception.Message)
    }
    # Preserve the exact isolated managed-web evidence chain so one support-bundle
    # upload contains the Street report, source evidence, Louis decision, accepted
    # durability records, and Caine review when that live path was exercised.
    $managedWebCertificationRoot=Join-Path $script:RunRoot 'managed-web-certification'
    if(Test-Path -LiteralPath $managedWebCertificationRoot -PathType Container){
        $managedWebEvidenceRoot=Join-Path $bundle 'managed-web-evidence'
        New-Item -ItemType Directory -Path $managedWebEvidenceRoot -Force|Out-Null
        $candidateList=New-Object 'System.Collections.Generic.List[object]'
        $seenEvidencePaths=@{}
        $certificationRootFull=[IO.Path]::GetFullPath($managedWebCertificationRoot).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))+[IO.Path]::DirectorySeparatorChar
        foreach($managedRow in @($StageRows|Where-Object{[string]$_.stage -match '^(?:05B-MANAGED-WEBONLY-END-TO-END|SOAK-\d+-MANAGED-WEBONLY)$'})){
            $structuredPath=[string]$managedRow.structuredResultPath
            if([string]::IsNullOrWhiteSpace($structuredPath) -or -not(Test-Path -LiteralPath $structuredPath -PathType Leaf)){continue}
            try{
                $managedReport=Read-StreetJsonBounded -Path $structuredPath -MaximumBytes 16777216 -Description 'overnight managed web report'
                $candidatePath=[string]$managedReport.evidenceBundlePath
                if([string]::IsNullOrWhiteSpace($candidatePath) -or -not(Test-Path -LiteralPath $candidatePath -PathType Container)){continue}
                $candidateFull=[IO.Path]::GetFullPath($candidatePath)
                if(-not $candidateFull.StartsWith($certificationRootFull,[StringComparison]::OrdinalIgnoreCase)){continue}
                $key=$candidateFull.ToLowerInvariant()
                if($seenEvidencePaths.ContainsKey($key)){continue}
                $seenEvidencePaths[$key]=$true
                $priority=if([string]$managedRow.status -eq 'PASS'){0}elseif([string]$managedRow.status -eq 'WARN'){1}else{2}
                $candidateList.Add([pscustomobject]@{ManagedWebPriority=$priority;StageName=[string]$managedRow.stage;Path=$candidateFull})
            }catch{
                Write-OvernightLine WARN ('Could not inspect managed-web structured evidence for support bundle: '+$_.Exception.Message)
            }
        }
        # Keep bounded diagnostic fallbacks too, but certifying PASS evidence is always first.
        foreach($fallback in @(Get-ChildItem -LiteralPath $managedWebCertificationRoot -Directory -Recurse -Filter 'EVIDENCE-BUNDLE' -ErrorAction SilentlyContinue|Sort-Object FullName)){
            $fallbackFull=[IO.Path]::GetFullPath($fallback.FullName)
            $key=$fallbackFull.ToLowerInvariant()
            if($seenEvidencePaths.ContainsKey($key)){continue}
            $seenEvidencePaths[$key]=$true
            $candidateList.Add([pscustomobject]@{ManagedWebPriority=3;StageName=(Split-Path -Leaf (Split-Path -Parent $fallbackFull));Path=$fallbackFull})
        }
        [object[]]$candidateArray=$candidateList.ToArray()
        $evidenceBundles=@($candidateArray|Sort-Object ManagedWebPriority,StageName,Path|Select-Object -First 16)
        $bundleIndex=0
        foreach($evidenceBundle in $evidenceBundles){
            $bundleIndex++
            $parentName=[string]$evidenceBundle.StageName
            if([string]::IsNullOrWhiteSpace($parentName)){$parentName='web-'+[string]$bundleIndex}
            $destination=Join-Path $managedWebEvidenceRoot (($bundleIndex.ToString('00'))+'-P'+[string]$evidenceBundle.ManagedWebPriority+'-'+($parentName -replace '[^A-Za-z0-9_.-]','_'))
            Copy-Item -LiteralPath ([string]$evidenceBundle.Path) -Destination $destination -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $readme=@(
        'ONE-FILE CHATGPT HANDOFF',('='*72),
        'Upload only SUPPORT-BUNDLE.zip when it was created successfully. F105 redacts credential-like values and user-profile path names before this shareable ZIP is built.',
        'That ZIP contains SUMMARY.txt, SUMMARY.json, stage results, bounded problem logs, the overnight controller log/state, RESOURCE-ADMISSION.json resource/admission snapshot, and managed-web evidence when exercised.',
        'If SUPPORT-BUNDLE.zip could not be created, upload the SUPPORT-BUNDLE folder plus SUMMARY.txt and SUMMARY.json instead.',
        'managed-web-evidence contains the isolated Street/Louis/Caine web-report chain, exact source evidence, accepted-work durability artifacts, and Caine review when due.',
        '',('Run: '+[string]$script:State.runId),('Release: '+$ReleaseVersion),('Run root: '+$script:RunRoot),
        ('Missing required coverage: '+(@($MissingRequiredCoverage)-join ', ')),
        ('Problem stages: '+(@($problems|ForEach-Object{[string]$_.stage})-join ', '))
    )
    Write-StreetUtf8NoBom -Path (Join-Path $bundle 'README.txt') -Text (($readme-join[Environment]::NewLine)+[Environment]::NewLine)
    # F105: the bundle advertised for upload is always a redacted, manifest-verified
    # derivative. Raw local evidence remains in RunRoot and is never the shareable ZIP.
    $bundleManifestPath=Protect-OvernightSupportBundleForSharing -BundleRoot $bundle
    Write-OvernightLine INFO ('Shareable support bundle redaction/manifest verified: '+$bundleManifestPath)
    # Convenience ZIP is created only from the already-static SUPPORT-BUNDLE folder.
    # Do not depend on Microsoft.PowerShell.Archive; Windows PowerShell hosts may not
    # expose Compress-Archive. The folder remains authoritative if ZIP creation fails.
    try{
        $bundleFiles=@(Get-ChildItem -LiteralPath $bundle -Recurse -File -Force -ErrorAction Stop)
        [int64]$bundleBytes=0
        foreach($bundleFile in $bundleFiles){$bundleBytes += [int64]$bundleFile.Length}
        $maxBundleBytes=[int64]268435456
        if($bundleBytes -gt $maxBundleBytes){throw ('Support bundle ZIP input exceeds '+[string]$maxBundleBytes+' bytes; folder evidence is preserved.')}
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        if(Test-Path -LiteralPath $zipPath -PathType Leaf){Remove-Item -LiteralPath $zipPath -Force -ErrorAction Stop}
        $tempZip=$zipPath+'.partial-'+[guid]::NewGuid().ToString('N')+'.zip'
        try{
            [System.IO.Compression.ZipFile]::CreateFromDirectory($bundle,$tempZip,[System.IO.Compression.CompressionLevel]::Optimal,$false)
            [IO.File]::Move($tempZip,$zipPath)
            $expectedZipEntries=@(Get-ChildItem -LiteralPath $bundle -Recurse -File -Force -ErrorAction Stop|ForEach-Object{$_.FullName.Substring($bundle.Length).TrimStart([char]92,[char]47).Replace([char]92,'/')})
            $zip=[System.IO.Compression.ZipFile]::OpenRead($zipPath)
            try{
                # .NET Framework/PowerShell 5.1 can emit ZIP entry separators differently
                # from Get-ChildItem-derived paths. Normalize both sides before comparing.
                $expectedZipEntries=@($expectedZipEntries|ForEach-Object{([string]$_).Replace([char]92,'/').TrimStart('/')})
                $actualZipEntries=@($zip.Entries|ForEach-Object{([string]$_.FullName).Replace([char]92,'/').TrimStart('/')})
                if($actualZipEntries.Count -ne $expectedZipEntries.Count){throw ('SUPPORT_BUNDLE_ZIP_ENTRY_COUNT_MISMATCH: expected='+[string]$expectedZipEntries.Count+' actual='+[string]$actualZipEntries.Count)}
                if(@($actualZipEntries|Group-Object|Where-Object Count -gt 1).Count -gt 0){throw 'SUPPORT_BUNDLE_ZIP_DUPLICATE_ENTRY'}
                foreach($expectedEntry in $expectedZipEntries){if($expectedEntry -notin $actualZipEntries){throw ('SUPPORT_BUNDLE_ZIP_MISSING_ENTRY: '+$expectedEntry)}}
            }finally{$zip.Dispose()}
        }finally{
            if(Test-Path -LiteralPath $tempZip -PathType Leaf){Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue}
        }
    }catch{
        try{Write-OvernightLine WARN ('Support-bundle ZIP could not be created; folder evidence is intact: '+$_.Exception.Message)}catch{}
    }
    $script:SupportBundleCurrent=$true
    return $bundle
}

function Write-OvernightFinalSummary {
    param([switch]$FinalizeSupportBundle)
    $stageRows=@(Get-OvernightStageRows)
    $requiredStages=@(Get-StreetOvernightRequiredStages -Mode $script:RequestedMode)
    $missingStages=@($requiredStages|Where-Object{$_ -notin @($stageRows|ForEach-Object{[string]$_.stage})})
    $failRows=@($stageRows|Where-Object{[string]$_.status -eq 'FAIL'})
    $warnRows=@($stageRows|Where-Object{[int]$_.warnCount -gt 0 -or [string]$_.status -eq 'WARN'})
    $skipRows=@($stageRows|Where-Object{[string]$_.status -eq 'SKIP'})
    if([int]$script:State.soakCycleCount -lt 1){$missingStages+=@('SOAK-CYCLE - requested window did not include a completed stress cycle')}
    $coverageLedger=@(Get-OvernightCoverageLedger -StageRows $stageRows -Mode $script:RequestedMode)
    $regularCoverageLedger=@(Get-OvernightCoverageLedger -StageRows $stageRows -Mode Regular)
    $portableCoverageLedger=@(Get-OvernightCoverageLedger -StageRows $stageRows -Mode Portable)
    $missingRequiredCoverage=@($coverageLedger|Where-Object{[bool]$_.required -and [string]$_.status -ne 'COVERED'}|ForEach-Object{[string]$_.id})
    $finalStatus=if($failRows.Count -eq 0 -and $skipRows.Count -eq 0 -and @($missingStages).Count -eq 0 -and $missingRequiredCoverage.Count -eq 0){'PASS'}else{'FAIL'}
    $script:State.status='COMPLETE';$script:State.finalStatus=$finalStatus
    if([string]::IsNullOrWhiteSpace([string]$script:State.completedAt)){$script:State.completedAt=(Get-Date).ToString('o')}
    $regularLaneStatus=Get-OvernightLaneStatus -Lane Regular -StageRows $stageRows
    $portableLaneStatus=Get-OvernightLaneStatus -Lane Portable -StageRows $stageRows
    $portableFailureClassLedger=@(Get-OvernightPortableFailureClassLedger -StageRows $stageRows)
    $portablePreparationRequirements=@()
    $portablePreparationStage=@($stageRows|Where-Object{[string]$_.stage -eq '10Y-PORTABLE-PREPARATION'}|Select-Object -Last 1)
    if($portablePreparationStage.Count -gt 0 -and -not[string]::IsNullOrWhiteSpace([string]$portablePreparationStage[0].structuredResultPath) -and (Test-Path -LiteralPath ([string]$portablePreparationStage[0].structuredResultPath) -PathType Leaf)){try{$prepReport=Read-StreetJsonBounded -Path ([string]$portablePreparationStage[0].structuredResultPath) -MaximumBytes 16777216 -Description 'portable preparation report';$portablePreparationRequirements=@($prepReport.actionableRequirements)}catch{$portablePreparationRequirements=@('Portable preparation report could not be read: '+[string]$_.Exception.Message)}}
    $coverage=[ordered]@{
        windowsLocal=$(if($script:RequestedMode -in @('Regular','Both')){'See regular-lane stage results'}else{'NOT_REQUESTED'});learnerRollback='04B';portableRelocation=$(if($script:RequestedMode -in @('Portable','Both')){'See portable lane'}else{'04B'});twoWaySync='04B';piLocalTransport='04B'
        physicalUsbSecondWindowsHost='NOT_TESTED_EXTERNAL';piRealWriteAndRecall='NOT_TESTED_EXTERNAL';powerLossRecovery='NOT_TESTED_EXTERNAL';fullLinuxController='NOT_TESTED_EXTERNAL'
        configuredPiPreview=$(if($IncludePiPreview){'See 09P stage'}else{'NOT_TESTED - not requested'})
    }
    $supportBundlePath=Join-Path $script:RunRoot 'SUPPORT-BUNDLE'
    $summaryJson=[pscustomobject]@{certificationScope=('UNIFIED_OVERNIGHT_'+$script:RequestedMode.ToUpperInvariant());requestedMode=$script:RequestedMode;regularLaneStatus=$regularLaneStatus;portableLaneStatus=$portableLaneStatus;portableRoot=$script:PortableRoot;portableInstanceId=$script:PortableInstanceId;portableIdentityRebindCount=[int]$script:State.portableIdentityRebindCount;containmentQuarantine=$script:State.containmentQuarantine;portablePreparationRequirements=@($portablePreparationRequirements);portableFailureClassLedger=@($portableFailureClassLedger);regularCoverageLedger=@($regularCoverageLedger);portableCoverageLedger=@($portableCoverageLedger);physicalUsbSecondWindowsHost='NOT_TESTED_EXTERNAL';missingRequiredStages=@($missingStages);missingRequiredCoverage=@($missingRequiredCoverage);coverage=$coverage;coverageLedger=@($coverageLedger);supportBundle=$supportBundlePath;supportBundleZip=(Join-Path $script:RunRoot 'SUPPORT-BUNDLE.zip');releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;requestedHours=[double]$script:State.hours;startedAt=[string]$script:State.startedAt;targetEndTime=[string]$script:State.endTime;completedAt=[string]$script:State.completedAt;finalStatus=$finalStatus;stageCount=$stageRows.Count;failedStageCount=$failRows.Count;warningStageCount=$warnRows.Count;skippedStageCount=$skipRows.Count;soakCycleCount=[int]$script:State.soakCycleCount;runRoot=$script:RunRoot;runLog=$script:RunLog;stages=@($stageRows);soakCycles=@($script:State.soakCycles);postPassWebLearning=$script:State.postPassWebLearning}
    $completionGate=Get-StreetOvernightHandoffDecision -Summary $summaryJson -ExpectedRunId ([string]$script:State.runId) -ExpectedRelease $ReleaseVersion
    if(-not $completionGate.Allowed){$finalStatus='FAIL';$script:State.finalStatus='FAIL';$summaryJson.finalStatus='FAIL'}
    $summaryJson|Add-Member -NotePropertyName completionEvidence -NotePropertyValue $completionGate.Reason
    Save-OvernightState
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Final current-summary refresh failed: '+$_.Exception.Message)}
    Write-StreetUtf8NoBom -Path (Join-Path ([IO.Path]::GetTempPath()) 'Street-overnight-report-path.txt') -Text (Join-Path $script:RunRoot 'SUMMARY.txt')
    $jsonPath=Join-Path $script:RunRoot 'SUMMARY.json';Write-StreetJsonAtomic -Path $jsonPath -Object $summaryJson -Depth 20
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY v'+$ReleaseVersion+' SUPER COMPREHENSIVE OVERNIGHT CERTIFICATION')
    $lines.Add(('='*88));$lines.Add('Final status: '+$finalStatus);$lines.Add('Requested mode: '+$script:RequestedMode+' | regular='+$regularLaneStatus+' | portable='+$portableLaneStatus);$lines.Add('Portable instance: '+$(if([string]::IsNullOrWhiteSpace($script:PortableInstanceId)){'N/A'}else{$script:PortableInstanceId}));$lines.Add('Run: '+[string]$script:State.runId);$lines.Add('Requested hours: '+[string]$script:State.hours);$lines.Add('Started: '+[string]$script:State.startedAt);$lines.Add('Target end: '+[string]$script:State.endTime);$lines.Add('Completed: '+[string]$script:State.completedAt);$lines.Add('Soak cycles completed: '+[string]$script:State.soakCycleCount);$lines.Add('Stages: '+[string]$stageRows.Count+' | failed='+[string]$failRows.Count+' | warning-bearing='+[string]$warnRows.Count+' | skipped='+[string]$skipRows.Count);$lines.Add('')
    $lines.Add('EXAM RESULTS ARE SEPARATE FROM SUBSEQUENT LEARNING')
    $lines.Add('Warnings below remain warnings, not independent reviewer approvals. A failed/incomplete exam cannot auto-start learning.')
    $lines.Add('Evidence gate: '+[string]$completionGate.Reason)
    $lines.Add('Learning log: '+(Join-Path (Get-StreetAdvisoryHome) 'logs/LATEST.txt'))
    $lines.Add('The report viewer shows a snapshot. Later learning does not overwrite these exam results.')
    $lines.Add('POST-PASS WEB LEARNING')
    $lines.Add('Requested: '+[string]$script:State.postPassWebLearning.requested+' | status='+[string]$script:State.postPassWebLearning.status+' | pid='+[string]$script:State.postPassWebLearning.processId+' | '+[string]$script:State.postPassWebLearning.detail)
    $lines.Add('')
    $lines.Add('Missing required stages: '+(@($missingStages)-join ', '));$lines.Add('Missing required coverage: '+(@($missingRequiredCoverage)-join ', '));if($script:RequestedMode -in @('Portable','Both')){$lines.Add('Portable preparation requirements: '+$(if($portablePreparationRequirements.Count -eq 0){'none'}else{(@($portablePreparationRequirements)-join ' | ')}))};$lines.Add('Support bundle: '+$supportBundlePath);$lines.Add('STAGE RESULTS')
    foreach($row in $stageRows){$liveText=if($null -ne $row.PSObject.Properties['liveChecks'] -and [string]$row.liveChecks -ne 'N/A'){' | liveChecks='+[string]$row.liveChecks}else{''};$lines.Add('['+[string]$row.status+'] '+[string]$row.stage+' | exit='+[string]$row.exitCode+' | duration='+[string]$row.durationSeconds+'s | child PASS/WARN/FAIL='+[string]$row.passCount+'/'+[string]$row.warnCount+'/'+[string]$row.failCount+$liveText+' | '+[string]$row.detail);if(-not[string]::IsNullOrWhiteSpace([string]$row.logPath)){$lines.Add('    log: '+[string]$row.logPath)};if(-not[string]::IsNullOrWhiteSpace([string]$row.reportedArtifact)){$lines.Add('    artifact: '+[string]$row.reportedArtifact)};if($null -ne $row.PSObject.Properties['reportedArtifactCopy'] -and -not[string]::IsNullOrWhiteSpace([string]$row.reportedArtifactCopy)){$lines.Add('    preserved copy: '+[string]$row.reportedArtifactCopy)};if($null -ne $row.PSObject.Properties['structuredResultPath'] -and -not[string]::IsNullOrWhiteSpace([string]$row.structuredResultPath)){$lines.Add('    structured result: '+[string]$row.structuredResultPath)};if($null -ne $row.PSObject.Properties['failureRows'] -and @($row.failureRows).Count -gt 0){$lines.Add('    child failure rows:');foreach($failureRow in @($row.failureRows)){$lines.Add('      - '+[string]$failureRow.name+' :: '+[string]$failureRow.detail)}}}
    foreach($row in $warnRows){
        $lines.Add('['+[string]$row.status+'] '+[string]$row.stage+' child warning rows:')
        foreach($warningRow in @($row.warningRows)){$lines.Add('  - '+[string]$warningRow.name+' :: '+[string]$warningRow.detail)}
    }
    $lines.Add('');$lines.Add('COVERAGE LEDGER');foreach($item in $coverageLedger){$lines.Add('['+[string]$item.status+'] '+[string]$item.id+' :: '+[string]$item.detail+' | evidence='+(@($item.evidenceStages)-join ', '))};$lines.Add('');$lines.Add('COVERAGE LIMITS');foreach($key in $coverage.Keys){$lines.Add($key+': '+[string]$coverage[$key])};$lines.Add('');$lines.Add('CERTIFICATION INTERPRETATION')
    $lines.Add('PASS means every executed required stage and soak substage had a successful native exit AND reported child FAIL=0, with no required stage skipped. WARN counts remain visible as model-quality or advisory evidence and are not silently promoted away.')
    $lines.Add('FAIL means at least one required stage failed. Evidence-first mode continues independent later stages after ordinary failures so the report can collect multiple problems in one unattended run; a child stage still refuses its own unsafe operation through its fail-closed safety preflight.')
    $lines.Add('This test increases confidence substantially but does not mathematically prove that every future prompt, external service state, or model response will be defect-free.')
    $summaryText=($lines -join [Environment]::NewLine)+[Environment]::NewLine
    $txtPath=Join-Path $script:RunRoot 'SUMMARY.txt';Write-StreetUtf8NoBom -Path $txtPath -Text $summaryText;Write-StreetUtf8NoBom -Path $LatestPath -Text $summaryText
    if($FinalizeSupportBundle){
        $script:SupportBundleCurrent=$false
        [void](Write-OvernightSupportBundle -StageRows $stageRows -CoverageLedger $coverageLedger -MissingRequiredCoverage $missingRequiredCoverage)
    }
    Write-OvernightLine $finalStatus ('Morning report written: '+$txtPath)
    Write-Host ('JSON report: '+$jsonPath)
    return $finalStatus
}


function Show-OvernightExamReport {
    if(-not $script:OpenExamReport -or $script:ExamReportOpenAttempted){return}
    $script:ExamReportOpenAttempted=$true
    $opened=Open-StreetOvernightReport -ReportPath (Join-Path $script:RunRoot 'SUMMARY.txt')
    if(-not $opened.Opened){Write-OvernightLine WARN ('Exam report could not open automatically: '+$opened.Detail+' | '+$opened.Path)}
}

function Start-PostCertificationWebLearning {
    # Re-read THIS run's summary. Never rely on a global LATEST pointer or exit 0 alone.
    $record=$null
    try{$record=Read-StreetJsonBounded -Path (Join-Path $script:RunRoot 'SUMMARY.json') -MaximumBytes 16777216 -Description 'overnight summary'}catch{}
    $decision=Get-StreetOvernightHandoffDecision -Summary $record -ExpectedRunId ([string]$script:State.runId) -ExpectedRelease $ReleaseVersion -Requested:(-not $NoPostPassWebLearning)
    if(-not $decision.Allowed){
        $status=if($NoPostPassWebLearning){'DISABLED'}else{'NOT_STARTED_CERTIFICATION_FAILED'}
        $script:State.postPassWebLearning=[pscustomobject]@{requested=(-not $NoPostPassWebLearning);status=$status;startedAt='';processId=0;exitCode=$null;detail=$decision.Reason}
        Save-OvernightState
        return $script:State.postPassWebLearning
    }
    $owner=Get-StreetWorkflowLockOwner
    if($null -ne $owner){
        $script:State.postPassWebLearning=[pscustomobject]@{requested=$true;status='NOT_STARTED_ACTIVE_WORKFLOW';startedAt='';processId=0;exitCode=$null;detail='Another workflow owns the lock. No second learning worker was started.'}
        Save-OvernightState
        return $script:State.postPassWebLearning
    }
    $proc=$null
    try{
        $proc=Start-StreetOvernightConsoleChild -ScriptPath (Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1') -Arguments @('-Mode','WebOnly','-Compact','-NoPause') -WorkingDirectory ([IO.Path]::GetTempPath())
        $script:State.postPassWebLearning=[pscustomobject]@{requested=$true;status='RUNNING';startedAt=(Get-Date).ToString('o');processId=[int]$proc.Id;exitCode=$null;detail='Option 2 worker launched in this console. It still performs its own runtime and lock checks; launch is not a report-production claim.'}
        Save-OvernightState
        Write-OvernightLine INFO ('Exam complete; Option 2 web learning is starting in this console. PID='+$proc.Id+'. R/Z/Q remain worker controls.')
        # Parent performs no input polling and holds no model/workflow lock.
        $proc.WaitForExit()
        $rawExit=$proc.ExitCode
        if($null -eq $rawExit){throw 'EXIT_CODE_UNAVAILABLE: learning process completed without a numeric exit code.'}
        $script:State.postPassWebLearning.exitCode=[int]$rawExit
        $script:State.postPassWebLearning.status=if([int]$rawExit -eq 0){'STOPPED'}else{'FAILED'}
        $script:State.postPassWebLearning.detail='Learning worker exited '+[string]$rawExit+'. Exam results are unchanged. See the primary operator log for learning outcomes.'
        Save-OvernightState
    }catch{
        $handoffFailureStatus=if($null -eq $proc){'FAILED_TO_START'}else{'OBSERVATION_FAILED'}
        $script:State.postPassWebLearning=[pscustomobject]@{requested=$true;status=$handoffFailureStatus;startedAt=(Get-Date).ToString('o');processId=$(if($null -ne $proc){[int]$proc.Id}else{0});exitCode=$null;detail=$_.Exception.Message}
        Save-OvernightState
        Write-OvernightLine WARN ('Exam passed, but web-learning handoff failed: '+$_.Exception.Message)
    }finally{
        # Disposing our Process handle does not kill the child. Never kill a
        # possibly active worker after an observability error and auto-launch another.
        if($null -ne $proc){$proc.Dispose()}
    }
    return $script:State.postPassWebLearning
}

function Complete-OvernightAbortedRun {
    param([Parameter(Mandatory=$true)]$ErrorRecord)
    if($null -eq $script:State -or [string]::IsNullOrWhiteSpace($script:RunRoot)){return}
    $now=(Get-Date).ToString('o')
    $message=try{[string]$ErrorRecord.Exception.Message}catch{[string]$ErrorRecord}
    $type=try{[string]$ErrorRecord.Exception.GetType().FullName}catch{''}
    $stack=try{[string]$ErrorRecord.ScriptStackTrace}catch{''}
    $position=try{[string]$ErrorRecord.InvocationInfo.PositionMessage}catch{''}
    $script:State.status='ABORTED';$script:State.finalStatus='ABORTED';$script:State.completedAt=$now
    foreach($pair in @(@('lastStage',[string]$script:LastStage),@('abortMessage',$message),@('abortExceptionType',$type))){
        $propertyName=[string]$pair[0];$propertyValue=[string]$pair[1]
        if($null -eq $script:State.PSObject.Properties[$propertyName]){$script:State|Add-Member -NotePropertyName $propertyName -NotePropertyValue $propertyValue}else{$script:State.$propertyName=$propertyValue}
    }
    Save-OvernightState
    $crashPath=Join-Path $script:RunRoot 'CRASH.txt'
    $crashLines=@(
        'STREET ADVISORY OVERNIGHT CERTIFICATION ABORTED',
        ('='*72),
        'Release: '+$ReleaseVersion,
        'Time: '+$now,
        'Last stage: '+[string]$script:LastStage,
        'Exception type: '+$type,
        'Message: '+$message,
        '',
        'SCRIPT STACK TRACE',
        $stack,
        '',
        'INVOCATION',
        $position
    )
    Write-StreetUtf8NoBom -Path $crashPath -Text (($crashLines -join [Environment]::NewLine)+[Environment]::NewLine)
    $stageRows=@()
    if(Test-Path -LiteralPath $script:StageRoot -PathType Container){
        foreach($file in (Get-ChildItem -LiteralPath $script:StageRoot -Filter '*.json' -File -ErrorAction SilentlyContinue|Sort-Object Name)){
            try{$stageRows+=,(Read-StreetJsonBounded -Path $file.FullName -MaximumBytes 4194304 -Description 'overnight stage row')}catch{}
        }
    }
    $requiredStages=@(Get-StreetOvernightRequiredStages -Mode $script:RequestedMode)
    $missingRequiredStages=@($requiredStages|Where-Object{$_ -notin @($stageRows|ForEach-Object{[string]$_.stage})})
    $coverageLedger=@(Get-OvernightCoverageLedger -StageRows $stageRows -Mode $script:RequestedMode)
    $missingRequiredCoverage=@($coverageLedger|Where-Object{[bool]$_.required -and [string]$_.status -ne 'COVERED'}|ForEach-Object{[string]$_.id})
    $supportBundlePath=Join-Path $script:RunRoot 'SUPPORT-BUNDLE'
    $summaryJson=[pscustomobject]@{releaseVersion=$ReleaseVersion;runId=[string]$script:State.runId;requestedMode=$script:RequestedMode;portableRoot=$script:PortableRoot;portableInstanceId=$script:PortableInstanceId;portableIdentityRebindCount=[int]$script:State.portableIdentityRebindCount;containmentQuarantine=$script:State.containmentQuarantine;requestedHours=[double]$script:State.hours;startedAt=[string]$script:State.startedAt;targetEndTime=[string]$script:State.endTime;completedAt=$now;finalStatus='ABORTED';lastStage=[string]$script:LastStage;exceptionType=$type;message=$message;crashPath=$crashPath;runRoot=$script:RunRoot;runLog=$script:RunLog;stages=$stageRows;soakCycleCount=[int]$script:State.soakCycleCount;soakCycles=$script:State.soakCycles;missingRequiredStages=@($missingRequiredStages);missingRequiredCoverage=@($missingRequiredCoverage);coverageLedger=@($coverageLedger);supportBundle=$supportBundlePath;supportBundleZip=(Join-Path $script:RunRoot 'SUPPORT-BUNDLE.zip')}
    Write-StreetUtf8NoBom -Path (Join-Path ([IO.Path]::GetTempPath()) 'Street-overnight-report-path.txt') -Text (Join-Path $script:RunRoot 'SUMMARY.txt')
    $jsonPath=Join-Path $script:RunRoot 'SUMMARY.json';Write-StreetJsonAtomic -Path $jsonPath -Object $summaryJson -Depth 20
    $lines=@(('STREET ADVISORY v'+$ReleaseVersion+' OVERNIGHT CERTIFICATION'),('=' * 88),
        'Final status: ABORTED',('Run: '+[string]$script:State.runId),('Last stage: '+[string]$script:LastStage),
        ('Message: '+$message),('Crash report: '+$crashPath),'',
        'Web learning was NOT started. The exam did not complete.','', 'COMPLETED STAGE RESULTS')
    foreach($row in $stageRows){
        $lines+=('['+[string]$row.status+'] '+[string]$row.stage+' :: '+[string]$row.detail)
        foreach($failureRow in @($row.failureRows)){$lines+=('  FAIL: '+[string]$failureRow.name+' :: '+[string]$failureRow.detail)}
        foreach($warningRow in @($row.warningRows)){$lines+=('  WARN: '+[string]$warningRow.name+' :: '+[string]$warningRow.detail)}
    }
    $lines+=@('',('Missing required coverage: '+(@($missingRequiredCoverage)-join ', ')),('Support bundle: '+$supportBundlePath),('Stage evidence: '+$script:StageRoot),('Resume command: .\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -Hours '+[string]$script:State.hours+' -Mode '+$script:RequestedMode+' -Resume'))

    $txtPath=Join-Path $script:RunRoot 'SUMMARY.txt';$summaryText=($lines -join [Environment]::NewLine)+[Environment]::NewLine;Write-StreetUtf8NoBom -Path $txtPath -Text $summaryText;Write-StreetUtf8NoBom -Path $LatestPath -Text $summaryText
    try{
        $script:SupportBundleCurrent=$false
        [void](Write-OvernightSupportBundle -StageRows $stageRows -CoverageLedger $coverageLedger -MissingRequiredCoverage $missingRequiredCoverage)
    }catch{try{Write-OvernightLine WARN ('Aborted-run support bundle could not be written: '+$_.Exception.Message)}catch{}}
    try{Write-OvernightLine FAIL ('Overnight controller aborted at '+[string]$script:LastStage+'. Crash report: '+$crashPath)}catch{}
}

if($HarnessLibraryMode){return}

try{
Assert-OvernightCertificationAdmission
$portableIdentityAdmission=[pscustomobject]@{Success=$true;Detail='Portable lane not requested.'}
if($script:RequestedMode -in @('Portable','Both')){
    # Opportunistically bind an already-valid appliance before resume selection. Failure here is
    # not terminal: the dedicated preparation ladder below can create/repair an explicitly named root.
    try{Initialize-OvernightPortableIdentity}catch{}
}
Initialize-OvernightRun
# Time-box phases rather than adding all unrelated child watchdog maxima.
# Every child obeys the current phase deadline below; running out of its
# allocation produces explicit FAIL/SKIP evidence, never a synthetic PASS.
$script:DietPhaseBudgetMinutes=if($script:RequestedMode -eq 'Both'){135}elseif($script:RequestedMode -eq 'Portable'){125}else{115}
$script:FirstSoakPhaseBudgetMinutes=100
$script:FinalPhaseBudgetMinutes=if($script:RequestedMode -eq 'Both'){90}elseif($script:RequestedMode -eq 'Portable'){75}else{60}
$script:PhaseDeadline=([datetime]$script:State.endTime).AddMinutes(-($script:DietPhaseBudgetMinutes+$script:FirstSoakPhaseBudgetMinutes+$script:FinalPhaseBudgetMinutes))
Write-OvernightLine INFO ('PHASE-BUDGET: initial deadline='+$script:PhaseDeadline.ToString('o')+'; protected Diet/post='+[string]$script:DietPhaseBudgetMinutes+'m; first soak='+[string]$script:FirstSoakPhaseBudgetMinutes+'m; finals='+[string]$script:FinalPhaseBudgetMinutes+'m. Child overruns fail; no coverage may be fabricated.')
if($script:RequestedMode -in @('Portable','Both')){
    $prepBudgetMinutes=[int][math]::Max(10,[math]::Min(180,[math]::Floor(([double]$Hours*60.0)*0.375)))
    $prepArguments=@('-NoPause','-MaxMinutes',[string]$prepBudgetMinutes)
    if(-not[string]::IsNullOrWhiteSpace([string]$PortableRoot)){$prepArguments+=@('-PortableRoot',[IO.Path]::GetFullPath($PortableRoot))}
    $portablePreparationStage=Invoke-OvernightChildStage -StageName '10Y-PORTABLE-PREPARATION' -ScriptRelativePath 'tools/PREPARE-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments $prepArguments -TimeoutMinutes ([math]::Min(240,$prepBudgetMinutes+5))
    try{
        Initialize-OvernightPortableIdentity
        $portableIdentityAdmission=[pscustomobject]@{Success=$true;Detail=('Portable identity verified after preparation: root='+$script:PortableRoot+'; instance='+$script:PortableInstanceId)}
        if($null -ne $script:State.PSObject.Properties['portableInstanceId'] -and -not[string]::IsNullOrWhiteSpace([string]$script:State.portableInstanceId) -and [string]$script:State.portableInstanceId -cne $script:PortableInstanceId){throw 'RESUME_PORTABLE_INSTANCE_MISMATCH: preparation resolved a different portable appliance than the current run.'}
        $script:State.portableRoot=$script:PortableRoot;$script:State.portableInstanceId=$script:PortableInstanceId;Save-OvernightState
    }catch{
        $portableIdentityAdmission=[pscustomobject]@{Success=$false;Detail=('Portable identity could not be proven after the recovery ladder. Identity-dependent stages will be skipped while independent regular/diagnostic stages continue. '+[string]$_.Exception.Message)}
        Write-OvernightLine WARN ([string]$portableIdentityAdmission.Detail)
    }
    [void](Save-OvernightPortableIdentityAdmissionStage -Admission $portableIdentityAdmission)
}
[void](Invoke-OvernightPackageImmutabilityStage -StageName '00A-PACKAGE-IMMUTABILITY-PREFLIGHT' -Phase 'preflight')
$endTime=[datetime]$script:State.endTime
Write-Host ('='*92) -ForegroundColor Magenta
Write-Host ('STREET ADVISORY v'+$ReleaseVersion+' - SUPER COMPREHENSIVE OVERNIGHT CERTIFICATION') -ForegroundColor Magenta
Write-Host ('='*92) -ForegroundColor Magenta
Write-Host ('Run root : '+$script:RunRoot)
Write-Host ('Duration : '+[string]$Hours+' hour(s) | target end '+$endTime.ToString('yyyy-MM-dd HH:mm:ss'))
Write-Host ('Mode     : '+$script:RequestedMode)
if($script:RequestedMode -in @('Portable','Both')){Write-Host ('Portable : '+$script:PortableRoot+' | instance='+$script:PortableInstanceId)}
Write-Host ('Resume   : '+$(if($Resume){'requested'}else{'new run unless a state was explicitly resumed'}))
Write-Host 'Safety   : no synthetic production knowledge commits, no broad Ollama stop, no learner/model/objective replacement.' -ForegroundColor Yellow
Write-Host ''

# Evidence-first certification policy: an ordinary FAIL is evidence, not a reason to
# discard the rest of the run. Every child stage retains its own fail-closed safety
# preflight, so an unsafe topology, conflicting workflow, invalid registry, or other
# hard blocker is refused inside the affected child stage while independent stages
# continue collecting evidence. The final certification still fails if any required
# stage fails; this policy changes coverage, not the quality bar.
Write-OvernightLine INFO 'Evidence-first mode: ordinary FAIL rows are recorded and independent stages continue; each child stage retains its own fail-closed safety preflight.'
Write-OvernightLine INFO 'COVERAGE: WEB SEARCH/FETCH - full live self-test exercises Parallel Free, DuckDuckGo, direct web_fetch canary/fallback, source rotation, and Street web synthesis.'
Write-OvernightLine INFO 'COVERAGE: PDF READING - full live self-test exercises temporary PDF inspect/plan/split plus a live Street PDF close-read role job.'
Write-OvernightLine INFO 'COVERAGE: AGENT CHAT/ROLES - live self-test + OpenClaw live-chat retest exercise Street, Louis, and Caine including adversarial manager gating.'
Write-OvernightLine INFO 'COVERAGE: STRESS/SOAK - repeated fresh-live self-tests, runtime checks, diagnostics, periodic chat, and periodic long-context checks continue until the requested deadline.'
Write-OvernightLine INFO 'COVERAGE: PORTABLE SOAK - exact USB production startup repeats on cycle 1 and every third portable soak cycle, with operational-control attestation, durable direct-USB persistence, identity, integrity, free-space, quiescence and host-cleanliness checks every portable checkpoint; an exact final USB production startup is mandatory.'

if($script:RequestedMode -in @('Portable','Both')){
    $portablePreparationStage=Read-StageResult -Name '10Y-PORTABLE-PREPARATION'
    $portableIdentityStage=Read-StageResult -Name '10Z-PORTABLE-IDENTITY-ADMISSION'
    $identityReady=($null -ne $portableIdentityStage -and [string]$portableIdentityStage.status -in @('PASS','WARN'))
    $preparationReady=($null -ne $portablePreparationStage -and [string]$portablePreparationStage.status -in @('PASS','WARN'))
    if($identityReady -and $preparationReady){
        [void](Invoke-OvernightChildStage -StageName '10A-PORTABLE-PRODUCTION-STARTUP' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 60)
    }elseif($identityReady){
        [void](Add-OvernightSkippedStage -StageName '10A-PORTABLE-PRODUCTION-STARTUP' -Reason 'BLOCKED_UPSTREAM: portable identity is known, but the automatic preparation/recovery ladder did not reach a certified ready state. Production startup is intentionally skipped; review 10Y preparation attempts/requirements.' -ClassificationReason 'UNSAFE_PREREQUISITE')
    }else{
        [void](Add-OvernightSkippedStage -StageName '10A-PORTABLE-PRODUCTION-STARTUP' -Reason 'BLOCKED_UPSTREAM: portable media identity was not proven after automatic preparation; production startup was not attempted.' -ClassificationReason 'UNSAFE_PREREQUISITE')
    }
    if($identityReady){
        # The broad Initial harness is diagnostic as well as certifying. It remains useful when
        # preparation failed, because its isolated component checks expose the exact remaining blocker.
        [void](Invoke-OvernightChildStage -StageName '10P-PORTABLE-INITIAL' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Initial','-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 240)
    }else{
        [void](Add-OvernightSkippedStage -StageName '10P-PORTABLE-INITIAL' -Reason 'BLOCKED_UPSTREAM: portable media identity was not proven; component tests that require an exact appliance identity were not attempted.' -ClassificationReason 'UNSAFE_PREREQUISITE')
    }
}

if($script:RequestedMode -in @('Regular','Both')){
[void](Invoke-OvernightChildStage -StageName '00-V25.9-SOURCE-GATE' -ScriptRelativePath 'tools/TEST-STREET-SOURCE-GATE.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '02-LEARNER-PROFILE-COMPAT' -ScriptRelativePath 'RUN-STREET-v19.0-R18-LEARNER-PROFILE-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '03-MODEL-PROFILE-COMPAT' -ScriptRelativePath 'RUN-STREET-v19.0-R18-MODEL-PROFILE-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '04-CONTROLLER-RELIABILITY' -ScriptRelativePath 'RUN-STREET-v19.0-R18-CONTROLLER-RELIABILITY-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 15)

[void](Invoke-OvernightChildStage -StageName '04C-INSTALLED-SCHEMA-POLICY' -ScriptRelativePath 'tools/TEST-STREET-FOCUSED.ps1' -Arguments @('-Stage','Schema','-NoPause','-Force','-RepairInstalledPolicy') -TimeoutMinutes 15)
[void](Invoke-OvernightChildStage -StageName '01-STATIC-PREFLIGHT' -ScriptRelativePath 'RUN-STREET-SELF-TEST.ps1' -Arguments @('-NoPause','-SkipLiveChecks') -TimeoutMinutes 75)
[void](Invoke-OvernightChildStage -StageName '04A-NATIVE-HARDENING' -ScriptRelativePath 'tools/TEST-STREET-HARDENING.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '04B-PORTABLE-SYNC-LEARNER-REHEARSAL' -ScriptRelativePath 'tools/RUN-STREET-UPGRADE-REHEARSAL.ps1' -Arguments @('-NonInteractive','-SkipLiveChecks','-SkipBaselineChecks') -TimeoutMinutes 120)
[void](Invoke-OvernightChildStage -StageName '04F-MODEL-METADATA' -ScriptRelativePath 'tools/TEST-STREET-FOCUSED.ps1' -Arguments @('-Stage','ModelPreview','-NoPause','-Force') -TimeoutMinutes 10)
[void](Invoke-OvernightPackageImmutabilityStage -StageName '04G0-PACKAGE-IMMUTABILITY-BEFORE-PYTHON' -Phase 'before-04G')
[void](Invoke-OvernightChildStage -StageName '04G-PYTHON-REGRESSIONS' -ScriptRelativePath 'tools/TEST-STREET-PYTHON.ps1' -Arguments @('-NoPause') -TimeoutMinutes 35)
[void](Invoke-OvernightPackageImmutabilityStage -StageName '04G1-PACKAGE-IMMUTABILITY-AFTER-PYTHON' -Phase 'after-04G')
[void](Invoke-OvernightChildStage -StageName '04H-WEB-SEARCH-DEPENDENCY' -ScriptRelativePath 'tools/TEST-STREET-WEB-DEPENDENCY.ps1' -Arguments @('-NoPause') -TimeoutMinutes 5)
[void](Invoke-OvernightChildStage -StageName '04I-DISCOVERY-CURRICULUM' -ScriptRelativePath 'tools/TEST-STREET-DISCOVERY.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
# V22-OPERATOR-PDF-RUNTIME: fast source regression for unified operator logging, learner-only PDF checkpoints, same-console dashboard execution, and API-aware Ollama topology.
[void](Invoke-OvernightChildStage -StageName '04I-V22-OPERATOR-PDF-RUNTIME' -ScriptRelativePath 'tools/TEST-STREET-PYTHON.ps1' -Arguments @('-FileNamesCsv','test_v22_0_operator_pdf_runtime.py','-NoPause') -TimeoutMinutes 5)
[void](Invoke-OvernightChildStage -StageName '04J-POST-EXAM-HANDOFF' -ScriptRelativePath 'tools/TEST-STREET-POST-EXAM.ps1' -Arguments @('-NoPause') -TimeoutMinutes 5)
[void](Invoke-OvernightChildStage -StageName '04K-RELEASE-AUDIT' -ScriptRelativePath 'tools/TEST-STREET-AUDIT.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '04L-EVOLUTION-RESUME' -ScriptRelativePath 'tools/TEST-STREET-EVOLUTION.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '04M-V24.5-WEB-STABILITY' -ScriptRelativePath 'tools/TEST-STREET-PYTHON.ps1' -Arguments @('-NoPause','-FileNamesCsv','test_v24_5_web_stability.py') -TimeoutMinutes 5)
[void](Invoke-OvernightChildStage -StageName '04N-V25.9-RELIABILITY-CHAOS' -ScriptRelativePath 'tools/TEST-STREET-RELIABILITY-CHAOS.ps1' -Arguments @('-NoPause') -TimeoutMinutes 15)
[void](Invoke-OvernightChildStage -StageName '04O-V25.9-ACCELERATED-ENDURANCE' -ScriptRelativePath 'tools/TEST-STREET-ENDURANCE.ps1' -Arguments @('-NoPause') -TimeoutMinutes 45)
[void](Invoke-OvernightChildStage -StageName '04P-V25.9-RUNTIME-HARDENING' -ScriptRelativePath 'tools/TEST-STREET-V25.2-HARDENING.ps1' -Arguments @('-NoPause') -TimeoutMinutes 20)
$recentWindowsRegressionFiles=@(
    'test_v25_2_f79_overnight_self_consistency.py','test_v25_2_f79_windows_failure_closure.py',
    'test_v25_2_f80_diet_comprehensive_exam.py','test_v25_2_f81_diet_harness_survivability.py',
    'test_v25_2_f82_diet_native_windows_closure.py','test_v25_2_f83_certification_harness_deep_audit.py',
    'test_v25_2_f84_exam_admission_hardening.py','test_v25_2_f85_exam_one_click_self_preparation.py',
    'test_v25_2_f86_diet_runtime_closure.py','test_v25_2_f87_path_depth_self_healing.py',
    'test_v25_2_f88_failed_stage_retest.py','test_v25_2_f89_portable_openclaw_validation_closure.py',
    'test_v25_2_f90_overnight_fault_containment.py','test_v25_2_f91_overnight_deep_audit.py','test_v25_2_f92_physical_diet_closure.py','test_v25_2_f93_overnight_launcher_bootstrap_recovery.py','test_v25_2_f94_overnight_script_scope_imports.py','test_v25_2_f95_overnight_physical_failure_closure.py','test_v25_2_f96_physical_overnight_followup_closure.py','test_v25_2_f97_physical_followup_closure.py',
        'test_v25_2_f98_exfat_sqlite_working_cache.py',
        'test_v25_2_f99_handoff_cache_attestation.py',
        'test_v25_2_f100_portable_diagnostic_retest_loop.py',
        'test_v25_2_f101_f100_deep_audit_closure.py',
        'test_v25_2_f102_f101_reaudit_closure.py',
        'test_legacy_openclaw_cache_compatibility.py',
        'test_v25_2_f104_overnight_portable_self_preparation.py',
        'test_v25_2_f105_overnight_stability_portability_hardening.py','test_v25_3_portable_runtime_simplification.py'
)
[void](Invoke-OvernightChildStage -StageName '04Q-RECENT-WINDOWS-FAILURE-REGRESSIONS' -ScriptRelativePath 'tools/TEST-STREET-PYTHON.ps1' -Arguments @('-NoPause','-FileNamesCsv',($recentWindowsRegressionFiles -join ';')) -TimeoutMinutes 30)
[void](Invoke-OvernightChildStage -StageName '05-FULL-LIVE-SELF-TEST' -ScriptRelativePath 'RUN-STREET-SELF-TEST.ps1' -Arguments @('-NoPause','-ForceLiveChecks') -TimeoutMinutes 120)
$managedWebCertificationRoot=Join-Path $script:RunRoot 'managed-web-certification'
$initialManagedWebHome=Join-Path $managedWebCertificationRoot 'initial'
[void](Invoke-OvernightChildStage -StageName '05B-MANAGED-WEBONLY-END-TO-END' -ScriptRelativePath 'tools/TEST-STREET-MANAGED-WEB.ps1' -Arguments @('-NoPause','-CertificationHome',$initialManagedWebHome) -TimeoutMinutes 90)
if($script:RequestedMode -eq 'Regular'){
    [void](Invoke-OvernightChildStage -StageName '06-OPENCLAW-LIVE-CHAT' -ScriptRelativePath 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 45)
}elseif(-not[string]::IsNullOrWhiteSpace($script:PortableRoot)){
    # v25.9: in Both mode, live-chat certification must exercise the same private
    # portable Gateway/config that the appliance actually uses.  The production
    # certification path proves Street + Louis + Caine and then cleans up fully;
    # it no longer depends on a host-global 127.0.0.1:18789 Gateway.
    [void](Invoke-OvernightChildStage -StageName '06-OPENCLAW-LIVE-CHAT' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 60)
}
[void](Invoke-OvernightChildStage -StageName '07-LONG-CONTEXT' -ScriptRelativePath 'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 30)
[void](Invoke-OvernightChildStage -StageName '08-RUNTIME-READINESS' -ScriptRelativePath 'CHECK-STREET-RUNTIME.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
$initialDiag=Join-Path $script:RunRoot 'diagnostics-initial.txt'
[void](Invoke-OvernightChildStage -StageName '09-DIAGNOSTICS-INITIAL' -ScriptRelativePath 'COLLECT-STREET-DIAGNOSTICS.ps1' -Arguments @('-OutputPath',$initialDiag) -TimeoutMinutes 10)
if($IncludePiPreview){[void](Invoke-OvernightChildStage -StageName '09P-PI-READ-ONLY-PREVIEW' -ScriptRelativePath 'tools/TEST-STREET-FOCUSED.ps1' -Arguments @('-Stage','PiPreview','-NoPause','-Force') -TimeoutMinutes 10)}
}


function Get-OvernightFinalReserveMinutes {
    # The final phase has an absolute deadline enforced by the common child-stage
    # watchdog below. These are dedicated wall-clock allocations, NOT claims that
    # the sum of every individual stage timeout is under this budget. A stage that
    # overruns its allocation fails; it must never be silently counted as covered.
    if($script:RequestedMode -eq 'Both'){return 90}
    if($script:RequestedMode -eq 'Portable'){return 75}
    return 60
}

function Get-OvernightFirstSoakBudgetMinutes {
    # A protected first-cycle wall-clock window. Individual soak children retain
    # their native test obligations but are capped by the shared phase deadline.
    # The previous 235m sum of independent watchdog ceilings made an 8h Both
    # certification mathematically impossible before initial tests even started.
    return 100
}

function Get-OvernightDietAndPostBudgetMinutes {
    $minutes=105
    if($script:RequestedMode -in @('Regular','Both')){$minutes+=10}
    if($script:RequestedMode -in @('Portable','Both')){$minutes+=20}
    return $minutes
}

function Get-OvernightSoakCycleBudgetMinutes {
    param(
        [Parameter(Mandatory=$true)][int]$Cycle,
        [Parameter(Mandatory=$true)][bool]$RegularSoakEligible,
        [Parameter(Mandatory=$true)][bool]$PortableSoakEligible,
        [Parameter(Mandatory=$true)][bool]$PortableProductionRepeatDue
    )
    # Child watchdog ceilings remain independent failure bounds. Admission now
    # uses a protected 100-minute PHASE allocation for each cycle, and the shared
    # child launcher enforces the phase deadline so no child can steal the final
    # certification window. A phase timeout is FAIL, never reduced coverage PASS.
    $minutes=5 # controller/snapshot bookkeeping margin
    if($RegularSoakEligible){
        $minutes+=120 # live self-test
        $minutes+=10  # runtime readiness
        $minutes+=10  # diagnostics
        if(($Cycle % 2) -eq 0){
            if($script:RequestedMode -eq 'Regular'){$minutes+=45}else{$minutes+=60}
        }
        if(($Cycle % 8) -eq 0){$minutes+=30}
        if(($Cycle % 3) -eq 0){$minutes+=90}
    }
    if($PortableSoakEligible){
        if($PortableProductionRepeatDue){$minutes+=60}
        $minutes+=30 # portable checkpoint after any production restart
    }
    return [Math]::Min((Get-OvernightFirstSoakBudgetMinutes),$minutes)
}

# F105: "Super Comprehensive" now executes the real Diet controller rather than
# relying only on Diet source/regression tests. The Diet run has its own hard 1.5h
# budget and remains supervised by the same owned-process/quarantine controller.
$dietStageName='09D-DIET-COMPREHENSIVE'
$dietBlockEstimatedMinutes=Get-OvernightDietAndPostBudgetMinutes
$script:PhaseDeadline=$endTime.AddMinutes(-((Get-OvernightFirstSoakBudgetMinutes)+(Get-OvernightFinalReserveMinutes)))
# Reserve the first real soak BEFORE Diet admission; Diet must not be allowed
# to pass while silently exhausting all soak coverage in an eight-hour run.
$dietBlockAdmitted=Test-OvernightStageFitsBeforeDeadline -EndTime $endTime -EstimatedMinutes ($dietBlockEstimatedMinutes+(Get-OvernightFirstSoakBudgetMinutes)) -FinalReserveMinutes (Get-OvernightFinalReserveMinutes)
if($dietBlockAdmitted){
    $dietArguments=@('-Hours','1.5','-Mode',$script:RequestedMode,'-WaitForIdleMinutes','2','-NoPause')
    if($script:RequestedMode -in @('Portable','Both') -and -not[string]::IsNullOrWhiteSpace($script:PortableRoot)){$dietArguments+=@('-PortableRoot',$script:PortableRoot)}
    [void](Invoke-OvernightChildStage -StageName $dietStageName -ScriptRelativePath 'RUN-STREET-DIET-COMPREHENSIVE.ps1' -Arguments $dietArguments -TimeoutMinutes 105)
    if($script:RequestedMode -in @('Regular','Both')){
        [void](Invoke-OvernightChildStage -StageName '09E-POST-DIET-RUNTIME-READINESS' -ScriptRelativePath 'CHECK-STREET-RUNTIME.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
    }
    if($script:RequestedMode -in @('Portable','Both')){
        [void](Invoke-OvernightChildStage -StageName '09F-POST-DIET-PORTABLE-CHECKPOINT' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Soak','-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 20)
    }
}else{
    [void](Add-OvernightSkippedStage -StageName $dietStageName -Reason ('DEADLINE_BUDGET: remaining window cannot fit Diet/post-Diet '+[string]$dietBlockEstimatedMinutes+'m plus protected first-soak '+[string](Get-OvernightFirstSoakBudgetMinutes)+'m and final-certification '+[string](Get-OvernightFinalReserveMinutes)+'m. A Super Comprehensive PASS requires real Diet and soak coverage.') -ClassificationReason 'DEADLINE_BUDGET')
    if($script:RequestedMode -in @('Regular','Both')){
        [void](Add-OvernightSkippedStage -StageName '09E-POST-DIET-RUNTIME-READINESS' -Reason 'BLOCKED_UPSTREAM: Diet block was not admitted without consuming protected final-certification time.' -ClassificationReason 'DEADLINE_BUDGET')
    }
    if($script:RequestedMode -in @('Portable','Both')){
        [void](Add-OvernightSkippedStage -StageName '09F-POST-DIET-PORTABLE-CHECKPOINT' -Reason 'BLOCKED_UPSTREAM: Diet block was not admitted without consuming protected final-certification time.' -ClassificationReason 'DEADLINE_BUDGET')
    }
}


# Diet/post-Diet has ended. Protect a dedicated final window; every actual
# soak child is capped against this absolute deadline by the shared launcher.
$script:PhaseDeadline=$endTime.AddMinutes(-(Get-OvernightFinalReserveMinutes))

# Deadline admission happens at the complete-cycle boundary. If a cycle cannot
# fit its protected phase allocation, omit the optional repetition; the mandatory
# first cycle remains required for clean certification.
$minimumSoakCycleIntervalMinutes=10
$nextCycleNotBefore=[datetime]::MinValue

while($endTime -gt [datetime]::Now){
    if((Get-Date) -lt $nextCycleNotBefore){
        $remainingSeconds=[Math]::Ceiling(($nextCycleNotBefore-(Get-Date)).TotalSeconds)
        if($remainingSeconds -gt 0){
            Write-OvernightLine INFO ('SOAK cadence: next cycle not before '+$nextCycleNotBefore.ToString('o')+'; sleeping '+[string]$remainingSeconds+'s to avoid hammering unchanged fast failures.')
            while((Get-Date) -lt $nextCycleNotBefore -and (Get-Date) -lt $endTime){Start-Sleep -Seconds ([Math]::Max(1,[Math]::Min(60,[Math]::Ceiling(($nextCycleNotBefore-(Get-Date)).TotalSeconds))))}
        }
    }
    $regularSoakEligible=Test-OvernightRegularSoakPrerequisite
    $portableSoakEligible=Test-OvernightPortableSoakPrerequisite
    if(-not $regularSoakEligible -and -not $portableSoakEligible){
        Write-OvernightLine INFO 'No soak lane remains eligible; preserving initial evidence and proceeding to final checks.'
        break
    }
    $cycle=[int]$script:State.soakCycleCount+1
    $portableProductionRepeatDue=($portableSoakEligible -and ($cycle -eq 1 -or ($cycle % 3) -eq 0))
    $finalReserveMinutes=Get-OvernightFinalReserveMinutes
    $estimatedCycleMinutes=Get-OvernightSoakCycleBudgetMinutes -Cycle $cycle -RegularSoakEligible $regularSoakEligible -PortableSoakEligible $portableSoakEligible -PortableProductionRepeatDue $portableProductionRepeatDue
    if(-not(Test-OvernightStageFitsBeforeDeadline -EndTime $endTime -EstimatedMinutes $estimatedCycleMinutes -FinalReserveMinutes $finalReserveMinutes)){
        Write-OvernightLine INFO ('Stopping soak-cycle starts because the remaining requested window is too short for another bounded cycle plus '+[string]$finalReserveMinutes+' minutes reserved for mandatory final checks.')
        break
    }
    $cycleStart=Get-Date
    Write-OvernightLine RUNNING ('SOAK cycle '+[string]$cycle+' starting. Fresh live role checks are forced; cached PASS rows cannot satisfy this cycle. Prior ordinary FAIL rows do not suppress independent evidence collection.')
    $cycleStages=@()
    if($regularSoakEligible){
    $cycleStages += (Invoke-OvernightChildStage -StageName ('SOAK-'+$cycle.ToString('0000')+'-LIVE-SELF-TEST') -ScriptRelativePath 'RUN-STREET-SELF-TEST.ps1' -Arguments @('-NoPause','-ForceLiveChecks') -TimeoutMinutes 120 -SoakStage)
    $cycleStages += (Invoke-OvernightChildStage -StageName ('SOAK-'+$cycle.ToString('0000')+'-RUNTIME') -ScriptRelativePath 'CHECK-STREET-RUNTIME.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10 -SoakStage)
    if(($cycle % 2) -eq 0){
        $chatStage='SOAK-'+$cycle.ToString('0000')+'-OPENCLAW-CHAT'
        if($script:RequestedMode -eq 'Regular'){$cycleStages += (Invoke-OvernightChildStage -StageName $chatStage -ScriptRelativePath 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 45 -SoakStage)}
        elseif(-not[string]::IsNullOrWhiteSpace($script:PortableRoot)){$cycleStages += (Invoke-OvernightChildStage -StageName $chatStage -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 60 -SoakStage)}
    }
    if(($cycle % 8) -eq 0){
        $longStage='SOAK-'+$cycle.ToString('0000')+'-LONG-CONTEXT'
        $cycleStages += (Invoke-OvernightChildStage -StageName $longStage -ScriptRelativePath 'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1' -Arguments @('-NoPause') -TimeoutMinutes 30 -SoakStage)
    }
    if(($cycle % 3) -eq 0){
        $managedWebStage='SOAK-'+$cycle.ToString('0000')+'-MANAGED-WEBONLY'
        $managedWebHome=Join-Path $managedWebCertificationRoot ('soak-'+$cycle.ToString('0000'))
        $cycleStages += (Invoke-OvernightChildStage -StageName $managedWebStage -ScriptRelativePath 'tools/TEST-STREET-MANAGED-WEB.ps1' -Arguments @('-NoPause','-CertificationHome',$managedWebHome) -TimeoutMinutes 90 -SoakStage)
    }
    $diagPath=Join-Path $script:RunRoot ('diagnostics-soak-'+$cycle.ToString('0000')+'.txt')
    $cycleStages += (Invoke-OvernightChildStage -StageName ('SOAK-'+$cycle.ToString('0000')+'-DIAGNOSTICS') -ScriptRelativePath 'COLLECT-STREET-DIAGNOSTICS.ps1' -Arguments @('-OutputPath',$diagPath) -TimeoutMinutes 10 -SoakStage)
    }
    if($portableSoakEligible){
        if($portableProductionRepeatDue){
            $portableProductionStage='SOAK-PORTABLE-PRODUCTION-'+$cycle.ToString('0000')
            $cycleStages += (Invoke-OvernightChildStage -StageName $portableProductionStage -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 60 -SoakStage)
        }
        # Run the lightweight checkpoint after any exact production startup so cleanup,
        # control hashes, USB durability and quiescence are verified after the real launch.
        $cycleStages += (Invoke-OvernightChildStage -StageName ('SOAK-PORTABLE-'+$cycle.ToString('0000')) -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Soak','-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 30 -SoakStage)
    }
    $snapshotStage=Invoke-OvernightRuntimeSnapshotStage -Cycle $cycle
    $cycleStages += $snapshotStage
    $snapshotPath=if([string]$snapshotStage.status -in @('PASS','WARN')){[string]$snapshotStage.reportedArtifact}else{''}
    $cycleEnd=Get-Date
    $cycleSummary=New-OvernightCycleSummary -Cycle $cycle -StartedAt $cycleStart -EndedAt $cycleEnd -Stages $cycleStages -SnapshotPath $snapshotPath
    $script:State.soakCycles=@($script:State.soakCycles)+@($cycleSummary);$script:State.soakCycleCount=$cycle;Save-OvernightState
    try{Write-OvernightCurrentSummary}catch{Write-OvernightLine WARN ('Current summary update failed: '+$_.Exception.Message)}
    Write-OvernightLine ([string]$cycleSummary.status) ('SOAK cycle '+[string]$cycle+' complete; failedStages='+[string]$cycleSummary.failedStages+'; warningRows='+[string]$cycleSummary.warningRows+'; snapshot='+$snapshotPath)
    if([string]$cycleSummary.status -eq 'FAIL'){Write-OvernightLine WARN 'SOAK cycle contained FAIL evidence; evidence-first mode continues to later independent cycles until the requested end time.'}
    $nextCycleNotBefore=$cycleStart.AddMinutes($minimumSoakCycleIntervalMinutes)
}

# Final-phase children may use only the remaining requested window. This is
# a real wall-clock cap; a timeout or omitted mandatory stage fails certification.
$script:PhaseDeadline=$endTime
if($script:RequestedMode -in @('Portable','Both')){
    $portableIdentityStage=Read-StageResult -Name '10Z-PORTABLE-IDENTITY-ADMISSION'
    if($null -ne $portableIdentityStage -and [string]$portableIdentityStage.status -in @('PASS','WARN')){
        [void](Invoke-OvernightChildStage -StageName '89A-PORTABLE-PRODUCTION-STARTUP-FINAL' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 60)
        [void](Invoke-OvernightChildStage -StageName '89P-PORTABLE-FINAL' -ScriptRelativePath 'tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Final','-PortableRoot',$script:PortableRoot,'-NoPause') -TimeoutMinutes 45)
    }else{
        [void](Add-OvernightSkippedStage -StageName '89A-PORTABLE-PRODUCTION-STARTUP-FINAL' -Reason 'BLOCKED_UPSTREAM: portable media identity was not proven; final production startup was not attempted.' -ClassificationReason 'UNSAFE_PREREQUISITE')
        [void](Add-OvernightSkippedStage -StageName '89P-PORTABLE-FINAL' -Reason 'BLOCKED_UPSTREAM: portable media identity was not proven; final portable checkpoint was not attempted.' -ClassificationReason 'UNSAFE_PREREQUISITE')
    }
}
if($script:RequestedMode -in @('Regular','Both')){
[void](Invoke-OvernightChildStage -StageName '90-FINAL-SOURCE-GATE' -ScriptRelativePath 'tools/TEST-STREET-SOURCE-GATE.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
[void](Invoke-OvernightChildStage -StageName '90B-FINAL-STATIC-RECHECK' -ScriptRelativePath 'RUN-STREET-SELF-TEST.ps1' -Arguments @('-NoPause','-SkipLiveChecks') -TimeoutMinutes 45)
[void](Invoke-OvernightChildStage -StageName '91-FINAL-RUNTIME-READINESS' -ScriptRelativePath 'CHECK-STREET-RUNTIME.ps1' -Arguments @('-NoPause') -TimeoutMinutes 10)
$finalDiag=Join-Path $script:RunRoot 'diagnostics-final.txt'
[void](Invoke-OvernightChildStage -StageName '92-DIAGNOSTICS-FINAL' -ScriptRelativePath 'COLLECT-STREET-DIAGNOSTICS.ps1' -Arguments @('-OutputPath',$finalDiag) -TimeoutMinutes 10)
}
[void](Invoke-OvernightPackageImmutabilityStage -StageName '93-FINAL-PACKAGE-IMMUTABILITY' -Phase 'final')

$final=Write-OvernightFinalSummary
# Save the decision that the operator will see BEFORE opening the viewer or learning.
$pendingDecision=Get-StreetOvernightHandoffDecision -Summary (Read-StreetJsonBounded -Path (Join-Path $script:RunRoot 'SUMMARY.json') -MaximumBytes 16777216 -Description 'overnight final summary') -ExpectedRunId ([string]$script:State.runId) -ExpectedRelease $ReleaseVersion -Requested:(-not $NoPostPassWebLearning)
$pendingStatus=if($NoPostPassWebLearning){'DISABLED'}elseif($pendingDecision.Allowed){'SCHEDULED_AFTER_REPORT'}else{'NOT_STARTED_CERTIFICATION_FAILED'}
$script:State.postPassWebLearning=[pscustomobject]@{requested=(-not $NoPostPassWebLearning);status=$pendingStatus;startedAt='';processId=0;exitCode=$null;detail=$pendingDecision.Reason}
Save-OvernightState
$final=Write-OvernightFinalSummary -FinalizeSupportBundle
Write-OvernightLine INFO 'Support bundle finalized before post-pass learning handoff; a long-running learning worker cannot delay preservation of the completed exam evidence.'
Show-OvernightExamReport
$postPass=Start-PostCertificationWebLearning
$final=Write-OvernightFinalSummary -FinalizeSupportBundle
if(-not $NoPause){[void](Read-Host 'Finished. Press Enter to close')}
if($final -ne 'PASS'){exit 1}
if([string]$postPass.status -notin @('DISABLED','STOPPED')){exit 3}
exit 0
}catch{
    $caught=$_
    $caughtMessage=[string]$caught.Exception.Message
    if($caughtMessage -match '^(?:OVERNIGHT_ACTIVE_(?:WORKFLOW_OWNER|INFERENCE)|OVERNIGHT_ADMISSION_ERROR):'){
        [void](Write-OvernightBootstrapReceipt -Phase 'ADMISSION-BLOCKED' -Message $caughtMessage -ExitCode 4)
        Write-Host ('[BLOCKED] '+$caughtMessage) -ForegroundColor Yellow
        exit 4
    }
    # A failure after a completed exam belongs to the handoff, not the exam.
    if($null -ne $script:State -and $script:State.status -eq 'COMPLETE' -and $script:State.finalStatus -eq 'PASS'){
        Write-Host ('[FAIL] Post-exam handoff error; completed exam preserved: '+$caught.Exception.Message) -ForegroundColor Red
        try{Show-OvernightExamReport}catch{}
        exit 3
    }
    $resumeReady=$false
    if($null -ne $script:State -and -not[string]::IsNullOrWhiteSpace([string]$script:RunRoot)){
        try{
            Complete-OvernightAbortedRun -ErrorRecord $caught
            $resumeReady=(-not[string]::IsNullOrWhiteSpace([string]$script:StatePath) -and (Test-Path -LiteralPath $script:StatePath -PathType Leaf))
        }catch{Write-Host ('[FAIL] Overnight crash reporter also failed: '+$_.Exception.Message) -ForegroundColor Red}
        try{Show-OvernightExamReport}catch{}
    }else{
        [void](Write-OvernightBootstrapReceipt -Phase 'PRE-RUN-ABORT' -Message ('OVERNIGHT_PRE_RUN_ABORT: '+$caughtMessage) -ExitCode 2)
        Write-Host ('[FAIL] Overnight controller aborted before a resumable run was established: '+$caughtMessage) -ForegroundColor Red
    }
    if(-not $NoPause){[void](Read-Host 'Overnight exam aborted; partial results are saved. Press Enter to close')}
    if($resumeReady){exit 5}
    exit 2
}
