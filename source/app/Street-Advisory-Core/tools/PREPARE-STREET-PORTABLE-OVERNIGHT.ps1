[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [string]$JsonReportPath='',
    [ValidateRange(10,240)][int]$MaxMinutes=180,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$releaseVersion='25.9'
$started=Get-Date
$deadline=$started.AddMinutes($MaxMinutes)
$results=New-Object 'System.Collections.Generic.List[object]'
$attempts=New-Object 'System.Collections.Generic.List[object]'
$requirements=New-Object 'System.Collections.Generic.List[string]'
$root=''
$portableInstanceId=''
$recoveryUsed=$false
$containmentSafe=$true
$script:PrepCurrentRoot=''

foreach($lib in @('AtomicFiles.ps1','PathCompat.ps1','HostAdapter.ps1','PortableSession.ps1')){
    . (Join-Path $coreRoot ('lib\'+$lib))
}
$powerShellExe=Get-StreetPowerShellExecutable

function Add-PrepResult {
    param([string]$Name,[ValidateSet('PASS','WARN','FAIL','SKIP','INFO')][string]$Status,[string]$Detail='')
    $results.Add([pscustomobject][ordered]@{Name=$Name;Status=$Status;Detail=$Detail})
}
function Add-PrepRequirement {
    param([string]$Text)
    if(-not[string]::IsNullOrWhiteSpace($Text) -and -not $requirements.Contains($Text)){$requirements.Add($Text)}
}
function Read-PrepTail {
    param([string]$Path,[int]$MaximumBytes=131072)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    try{
        if($stream.Length -gt $MaximumBytes){[void]$stream.Seek(-[int64]$MaximumBytes,[IO.SeekOrigin]::End)}
        $reader=New-Object IO.StreamReader($stream,[Text.Encoding]::Default,$true)
        try{return $reader.ReadToEnd()}finally{$reader.Dispose()}
    }finally{$stream.Dispose()}
}
function Resolve-PrepTarget {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($PortableRoot))}
    $resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    if(-not(Test-Path -LiteralPath $resolver -PathType Leaf)){throw 'PORTABLE_PREP_RESOLVER_MISSING'}
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-portable-prep-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $powerShellExe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $resolver 2> $stderr | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw ('PORTABLE_PREP_TARGET_NOT_UNAMBIGUOUS: resolverRows='+[string]$rows.Count)}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}
function Get-PrepIdentity {
    param([Parameter(Mandatory=$true)][string]$CandidateRoot)
    $manifestPath=Join-Path $CandidateRoot 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return $null}
    $manifest=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'overnight portable preparation identity'
    $id=[string]$manifest.portableInstanceId
    if($id -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_PREP_INVALID_INSTANCE_ID'}
    [void](Assert-StreetPortableMediaIdentity -PortableRoot $CandidateRoot -PortableInstanceId $id)
    return [pscustomobject]@{Root=[IO.Path]::GetFullPath($CandidateRoot);PortableInstanceId=$id}
}
function Resolve-PrepKnownInstanceRoot {
    param([Parameter(Mandatory=$true)][string]$ExpectedPortableInstanceId,[Parameter(Mandatory=$true)][string]$CurrentRoot)
    try{
        $identity=Get-PrepIdentity -CandidateRoot $CurrentRoot
        if($null -ne $identity -and [string]$identity.PortableInstanceId -ceq $ExpectedPortableInstanceId){return [string]$identity.Root}
    }catch{}
    # F105: drive letters are not identity. If the previously bound root vanished or
    # changed, scan ready fixed/removable volumes for the exact portableInstanceId.
    $resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-portable-rebind-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $powerShellExe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $resolver -ExpectedPortableInstanceId $ExpectedPortableInstanceId 2> $stderr | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw ('PORTABLE_PREP_REBIND_FAILED: expectedInstance='+$ExpectedPortableInstanceId+'; resolverRows='+[string]$rows.Count+'; stderr='+(Read-PrepTail -Path $stderr -MaximumBytes 16384))}
        $rebound=[IO.Path]::GetFullPath($rows[0])
        $identity=Get-PrepIdentity -CandidateRoot $rebound
        if([string]$identity.PortableInstanceId -cne $ExpectedPortableInstanceId){throw 'PORTABLE_PREP_REBIND_IDENTITY_MISMATCH'}
        return $rebound
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}
function Test-PrepWritableProbe {
    param([Parameter(Mandatory=$true)][string]$CandidateRoot)
    $full=[IO.Path]::GetFullPath($CandidateRoot)
    $probeParent=if(Test-Path -LiteralPath $full -PathType Container){$full}else{Split-Path -Parent $full}
    if([string]::IsNullOrWhiteSpace($probeParent) -or -not(Test-Path -LiteralPath $probeParent -PathType Container)){throw ('PORTABLE_PREP_PARENT_NOT_READY: '+$probeParent)}
    $probe=Join-Path $probeParent ('.street-prep-write-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [IO.File]::WriteAllText($probe,'street-portable-preparation-write-probe',(New-Object Text.UTF8Encoding($false)))
        $read=[IO.File]::ReadAllText($probe,[Text.Encoding]::UTF8)
        if($read -cne 'street-portable-preparation-write-probe'){throw 'PORTABLE_PREP_WRITE_PROBE_READBACK_MISMATCH'}
    }finally{if(Test-Path -LiteralPath $probe -PathType Leaf){Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue}}
}
function Confirm-PrepTargetBoundary {
    param([Parameter(Mandatory=$true)][string]$CandidateRoot,[string]$ExpectedPortableInstanceId='',[switch]$Mutating)
    $resolved=[IO.Path]::GetFullPath($CandidateRoot)
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId)){$resolved=Resolve-PrepKnownInstanceRoot -ExpectedPortableInstanceId $ExpectedPortableInstanceId -CurrentRoot $resolved}
    $driveRoot=[IO.Path]::GetPathRoot($resolved)
    if([string]::IsNullOrWhiteSpace($driveRoot)){throw ('PORTABLE_PREP_DRIVE_ROOT_MISSING: '+$resolved)}
    try{$drive=New-Object IO.DriveInfo($driveRoot)}catch{throw ('PORTABLE_PREP_DRIVE_PROBE_FAILED: '+$_.Exception.Message)}
    if(-not $drive.IsReady){throw ('PORTABLE_PREP_MEDIA_NOT_READY: '+$driveRoot)}
    if($Mutating){
        if([int64]$drive.AvailableFreeSpace -lt 2147483648){throw ('PORTABLE_PREP_FREE_SPACE_CRITICAL: available='+[string]$drive.AvailableFreeSpace+'; requiredReserve=2147483648; drive='+$driveRoot)}
        Test-PrepWritableProbe -CandidateRoot $resolved
    }
    return $resolved
}
function Update-PrepRootArguments {
    param([string[]]$Values,[string]$OldRoot,[string]$NewRoot)
    if([string]::IsNullOrWhiteSpace($OldRoot) -or [string]::IsNullOrWhiteSpace($NewRoot) -or $OldRoot -ceq $NewRoot){return @($Values)}
    $updated=New-Object 'System.Collections.Generic.List[string]'
    foreach($value in @($Values)){
        if(([string]$value).Equals($OldRoot,[StringComparison]::OrdinalIgnoreCase)){$updated.Add($NewRoot)}else{$updated.Add([string]$value)}
    }
    return @($updated.ToArray())
}

function Test-PrepRetryableFailure {
    param($Attempt)
    if($null -eq $Attempt){return $false}
    if(-not[bool]$Attempt.containmentResolved){return $false}
    if([int]$Attempt.exitCode -eq 85 -or [bool]$Attempt.timedOut){return $true}
    $text=[string]$Attempt.detail
    if($text -match '(?i)(REFRESH_DESTINATION_NOT_PORTABLE|PORTABLE_INSTANCE_MISMATCH|requires a prior successful U3|missing:|must have a parent|sensitive-state|workflow is active|clean boundary)'){return $false}
    return [bool]($text -match '(?i)(device|I/O|not ready|disconnected|temporar|timeout|timed out|sharing violation|semaphore|stopped responding)')
}
function Invoke-PrepCommand {
    param(
        [Parameter(Mandatory=$true)][string]$Step,
        [Parameter(Mandatory=$true)][string]$ScriptName,
        [string[]]$Arguments=@(),
        [ValidateRange(1,240)][int]$TimeoutMinutes=60,
        [ValidateRange(1,3)][int]$MaxAttempts=1,
        [string]$ExpectedPortableInstanceId='',
        [switch]$Mutating
    )
    $scriptPath=Join-Path $coreRoot ('tools\'+$ScriptName)
    if(-not(Test-Path -LiteralPath $scriptPath -PathType Leaf)){
        $record=[pscustomobject][ordered]@{step=$Step;attempt=1;status='FAIL';exitCode=127;timedOut=$false;containmentResolved=$true;startedAt=(Get-Date).ToString('o');endedAt=(Get-Date).ToString('o');stdoutPath='';stderrPath='';detail=('Required preparation script is missing: '+$scriptPath)}
        $attempts.Add($record);return $record
    }
    $evidenceRoot=if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){Join-Path (Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath))) 'portable-preparation-evidence'}else{Join-Path ([IO.Path]::GetTempPath()) ('StreetPortablePrep-'+[guid]::NewGuid().ToString('N'))}
    New-Item -ItemType Directory -Path $evidenceRoot -Force|Out-Null
    $last=$null
    for($attemptNumber=1;$attemptNumber -le $MaxAttempts;$attemptNumber++){
        $remaining=($deadline-(Get-Date)).TotalMinutes
        if($remaining -lt 1){
            $last=[pscustomobject][ordered]@{step=$Step;attempt=$attemptNumber;status='FAIL';exitCode=124;timedOut=$true;containmentResolved=$true;startedAt=(Get-Date).ToString('o');endedAt=(Get-Date).ToString('o');stdoutPath='';stderrPath='';detail='PORTABLE_PREPARATION_BUDGET_EXHAUSTED before this attempt could start.'}
            $attempts.Add($last);return $last
        }
        $oldRoot=[string]$script:PrepCurrentRoot
        if(-not[string]::IsNullOrWhiteSpace($oldRoot)){
            try{
                $freshRoot=Confirm-PrepTargetBoundary -CandidateRoot $oldRoot -ExpectedPortableInstanceId $ExpectedPortableInstanceId -Mutating:$Mutating
                if(-not $freshRoot.Equals($oldRoot,[StringComparison]::OrdinalIgnoreCase)){
                    Write-Host ('[PORTABLE-PREP] '+$Step+' re-bound portableInstanceId '+$ExpectedPortableInstanceId+' from '+$oldRoot+' to '+$freshRoot) -ForegroundColor Yellow
                    $Arguments=Update-PrepRootArguments -Values $Arguments -OldRoot $oldRoot -NewRoot $freshRoot
                    $script:PrepCurrentRoot=$freshRoot
                }
            }catch{
                $last=[pscustomobject][ordered]@{step=$Step;attempt=$attemptNumber;status='FAIL';exitCode=86;timedOut=$false;containmentResolved=$true;startedAt=(Get-Date).ToString('o');endedAt=(Get-Date).ToString('o');stdoutPath='';stderrPath='';detail=('PORTABLE_PREP_BOUNDARY_FAILED: '+$_.Exception.Message)}
                $attempts.Add($last);return $last
            }
        }
        $effectiveTimeout=[math]::Max(1,[math]::Min($TimeoutMinutes,[int][math]::Floor($remaining)))
        $safe=[regex]::Replace($Step,'[^A-Za-z0-9_.-]','-')
        $stdoutPath=Join-Path $evidenceRoot ($safe+'-attempt-'+$attemptNumber.ToString('00')+'.stdout.txt')
        $stderrPath=Join-Path $evidenceRoot ($safe+'-attempt-'+$attemptNumber.ToString('00')+'.stderr.txt')
        $start=Get-Date;$proc=$null;$procStartUtc='';$timedOut=$false;$launchError='';$containmentResolved=$true
        Write-Host ('[PORTABLE-PREP] '+$Step+' attempt '+[string]$attemptNumber+'/'+[string]$MaxAttempts+' starting; timeout='+[string]$effectiveTimeout+'m') -ForegroundColor Cyan
        try{
            $nativeArgs=New-Object 'System.Collections.Generic.List[string]'
            foreach($part in @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$scriptPath)+$Arguments){$nativeArgs.Add((ConvertTo-StreetNativeArgument -Argument ([string]$part)))}
            $proc=Start-Process -FilePath $powerShellExe -ArgumentList ($nativeArgs -join ' ') -PassThru -NoNewWindow -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
            try{$procStartUtc=$proc.StartTime.ToUniversalTime().ToString('o')}catch{try{$identity=Get-StreetProcessIdentity -ProcessId ([int]$proc.Id);if([bool]$identity.Alive){$procStartUtc=[string]$identity.StartUtc}}catch{}}
            $attemptDeadline=$start.AddMinutes($effectiveTimeout);$lastHeartbeat=$start
            while(-not $proc.HasExited){
                Start-Sleep -Seconds 5;$proc.Refresh();$now=Get-Date
                if($now -ge $attemptDeadline -or $now -ge $deadline){
                    $timedOut=$true
                    try{$cleanup=Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $procStartUtc -GraceMilliseconds 2000;if(-not[bool]$cleanup.Stopped){$launchError='Owned process-tree cleanup did not confirm stop: '+[string]$cleanup.Detail}}catch{$launchError='Owned process-tree cleanup failed safely: '+$_.Exception.Message}
                    try{[void]$proc.WaitForExit(10000)}catch{}
                    try{$proc.Refresh();if(-not $proc.HasExited){$containmentResolved=$false}}catch{$containmentResolved=$false}
                    break
                }
                if(($now-$lastHeartbeat).TotalSeconds -ge 30){Write-Host ('[PORTABLE-PREP] '+$Step+' still active; elapsed='+([math]::Round(($now-$start).TotalMinutes,1)).ToString()+'m') -ForegroundColor DarkCyan;$lastHeartbeat=$now}
            }
            if(-not $timedOut){$proc.WaitForExit()}
        }catch{$launchError=$_.Exception.Message}
        $exitCode=if(-not[string]::IsNullOrWhiteSpace($launchError)){125}elseif($timedOut){124}elseif($null -ne $proc){[int]$proc.ExitCode}else{125}
        if($null -ne $proc){try{$proc.Dispose()}catch{};$proc=$null}
        $stdout=Read-PrepTail -Path $stdoutPath;$stderr=Read-PrepTail -Path $stderrPath
        $detail=('exit='+[string]$exitCode+'; timedOut='+[string]$timedOut+'; stdout='+$stdoutPath+'; stderr='+$stderrPath)
        if(-not[string]::IsNullOrWhiteSpace($launchError)){$detail+='; controller='+$launchError}
        if($exitCode -ne 0){$detail+='; stderrTail='+$stderr.Trim()+'; stdoutTail='+$stdout.Trim()}
        $last=[pscustomobject][ordered]@{step=$Step;attempt=$attemptNumber;status=$(if($exitCode -eq 0 -and $containmentResolved){'PASS'}else{'FAIL'});exitCode=$exitCode;timedOut=$timedOut;containmentResolved=$containmentResolved;startedAt=$start.ToString('o');endedAt=(Get-Date).ToString('o');stdoutPath=$stdoutPath;stderrPath=$stderrPath;detail=$detail}
        $attempts.Add($last)
        if([string]$last.status -eq 'PASS'){Write-Host ('[PORTABLE-PREP] '+$Step+' PASS') -ForegroundColor Green;return $last}
        Write-Host ('[PORTABLE-PREP] '+$Step+' failed: '+$detail) -ForegroundColor Yellow
        if(-not $containmentResolved){$script:containmentSafe=$false;return $last}
        if($attemptNumber -ge $MaxAttempts -or -not(Test-PrepRetryableFailure -Attempt $last)){return $last}
        if(($deadline-(Get-Date)).TotalSeconds -lt 15){return $last}
        Start-Sleep -Seconds 10
    }
    return $last
}

try{
    try{$root=Resolve-PrepTarget;$script:PrepCurrentRoot=$root;Add-PrepResult -Name 'portable-preparation-target' -Status PASS -Detail ('Target='+$root)}catch{
        Add-PrepRequirement 'Specify the intended flash-drive root explicitly, for example: RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat -Mode Both -PortableRoot "E:\Street Advisory". The exam will not guess a new drive when no existing portable identity can be resolved.'
        Add-PrepResult -Name 'portable-preparation-target' -Status FAIL -Detail $_.Exception.Message
        throw
    }

    $identity=$null
    try{$identity=Get-PrepIdentity -CandidateRoot $root}catch{Add-PrepResult -Name 'portable-existing-identity' -Status INFO -Detail ('Existing portable identity is not currently certifiable; full rebuild path will be attempted. '+$_.Exception.Message)}
    $fastReady=$false
    if($null -ne $identity){
        $portableInstanceId=[string]$identity.PortableInstanceId
        Add-PrepResult -Name 'portable-existing-identity' -Status PASS -Detail ('portableInstanceId='+$portableInstanceId)
        $u5=Invoke-PrepCommand -Step 'U5-fast-control-repair' -ScriptName 'REPAIR-STREET-PORTABLE-LAUNCH.ps1' -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-NoPause') -TimeoutMinutes 45 -MaxAttempts 2 -ExpectedPortableInstanceId $portableInstanceId -Mutating
        $root=[string]$script:PrepCurrentRoot
        $u4=$null
        if([string]$u5.status -eq 'PASS'){$u4=Invoke-PrepCommand -Step 'U4-fast-certification' -ScriptName 'TEST-STREET-PORTABLE.ps1' -Arguments @('-PortableRoot',$root,'-NoPause') -TimeoutMinutes 60 -MaxAttempts 1 -ExpectedPortableInstanceId $portableInstanceId;$root=[string]$script:PrepCurrentRoot}
        if([string]$u5.status -eq 'PASS' -and $null -ne $u4 -and [string]$u4.status -eq 'PASS'){
            $fastReady=$true
            Add-PrepResult -Name 'portable-fast-repair-and-certification' -Status PASS -Detail 'Existing appliance was repaired and certified without a full recopy.'
        }else{
            $recoveryUsed=$true
            Add-PrepResult -Name 'portable-fast-repair-and-certification' -Status INFO -Detail 'Fast repair/certification was not sufficient; escalating transactionally to U1 full refresh/rebuild.'
        }
    }else{
        $recoveryUsed=$true
        Add-PrepResult -Name 'portable-existing-identity' -Status INFO -Detail 'No certifiable existing portable identity was found at the target; the transactional U1 create/refresh path will be attempted.'
    }

    if(-not $fastReady){
        if(-not $containmentSafe){throw 'PORTABLE_PREPARATION_CONTAINMENT_UNRESOLVED: a timed-out preparation child did not confirm exit; no further portable mutation is safe.'}
        $u1Args=@('-Destination',$root,'-RefreshExisting','-AutoBundleHostRuntimes','-IncludeOllamaModels','-ActiveModelsOnly','-IncludeOpenClawState','-IncludeVerifiedOpenClawBackup','-AcknowledgeSensitiveState')
        $u1=Invoke-PrepCommand -Step 'U1-full-refresh-or-create' -ScriptName 'EXPORT-STREET-PORTABLE-RUNTIME.ps1' -Arguments $u1Args -TimeoutMinutes 120 -MaxAttempts 2 -ExpectedPortableInstanceId $portableInstanceId -Mutating
        if([string]$u1.status -ne 'PASS'){
            Add-PrepRequirement 'U1 could not create/refresh the portable appliance. Review its preserved stdout/stderr for the exact blocker; fix the named host-runtime, storage, media-I/O, active-workflow, or destination-safety prerequisite, then rerun the overnight exam.'
            Add-PrepResult -Name 'portable-full-refresh-or-create' -Status FAIL -Detail ([string]$u1.detail)
            throw 'PORTABLE_PREPARATION_U1_FAILED'
        }
        Add-PrepResult -Name 'portable-full-refresh-or-create' -Status PASS -Detail 'U1 transactionally created/refreshed the portable appliance while preserving authoritative USB state when an existing ready appliance was present.'
        $root=[string]$script:PrepCurrentRoot
        try{$identity=Get-PrepIdentity -CandidateRoot $root;$portableInstanceId=[string]$identity.PortableInstanceId}catch{
            Add-PrepRequirement 'U1 returned success but the resulting portable identity could not be proved. Do not trust the copy until portable-runtime.json and media identity are valid.'
            throw ('PORTABLE_PREPARATION_POST_U1_IDENTITY_FAILED: '+$_.Exception.Message)
        }

        $u3=Invoke-PrepCommand -Step 'U3-full-verification' -ScriptName 'VERIFY-STREET-PORTABLE.ps1' -Arguments @('-Root',$root,'-NoPause','-ShowProgress') -TimeoutMinutes 90 -MaxAttempts 2 -ExpectedPortableInstanceId $portableInstanceId
        $root=[string]$script:PrepCurrentRoot
        if([string]$u3.status -ne 'PASS'){
            Add-PrepRequirement 'The rebuilt portable copy did not pass U3 full byte/inventory verification. Repair the flash-media I/O or integrity problem shown in the U3 evidence, then rerun; U5/U4/production startup are intentionally not trusted after an unverified rebuild.'
            Add-PrepResult -Name 'portable-full-verification' -Status FAIL -Detail ([string]$u3.detail)
            throw 'PORTABLE_PREPARATION_U3_FAILED'
        }
        Add-PrepResult -Name 'portable-full-verification' -Status PASS -Detail 'U3 full portable verification passed.'
        $root=[string]$script:PrepCurrentRoot
        $identity=Get-PrepIdentity -CandidateRoot $root;$portableInstanceId=[string]$identity.PortableInstanceId

        $u5b=Invoke-PrepCommand -Step 'U5-post-rebuild-control-repair' -ScriptName 'REPAIR-STREET-PORTABLE-LAUNCH.ps1' -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-NoPause') -TimeoutMinutes 45 -MaxAttempts 2 -ExpectedPortableInstanceId $portableInstanceId -Mutating
        $root=[string]$script:PrepCurrentRoot
        if([string]$u5b.status -ne 'PASS'){
            Add-PrepRequirement 'The verified copy could not complete U5 control-layer repair. Preserve the U5 log, correct the named same-instance/media/control prerequisite, then rerun U3/U5 before production startup.'
            Add-PrepResult -Name 'portable-post-rebuild-control-repair' -Status FAIL -Detail ([string]$u5b.detail)
            throw 'PORTABLE_PREPARATION_U5_FAILED'
        }
        Add-PrepResult -Name 'portable-post-rebuild-control-repair' -Status PASS -Detail 'U5 control-layer repair passed after full verification.'
        $u4b=Invoke-PrepCommand -Step 'U4-post-rebuild-certification' -ScriptName 'TEST-STREET-PORTABLE.ps1' -Arguments @('-PortableRoot',$root,'-NoPause') -TimeoutMinutes 60 -MaxAttempts 1 -ExpectedPortableInstanceId $portableInstanceId
        $root=[string]$script:PrepCurrentRoot
        if([string]$u4b.status -ne 'PASS'){
            Add-PrepRequirement 'The verified/repaired appliance still failed U4 portability certification. Use the U4 failure rows to repair the named runtime/model/OpenClaw/state prerequisite; the overnight exam will skip exact production startup but can continue independent diagnostics.'
            Add-PrepResult -Name 'portable-post-rebuild-certification' -Status FAIL -Detail ([string]$u4b.detail)
            throw 'PORTABLE_PREPARATION_U4_FAILED'
        }
        Add-PrepResult -Name 'portable-post-rebuild-certification' -Status PASS -Detail 'U4 portability certification passed after rebuild.'
    }

    $root=[string]$script:PrepCurrentRoot
    $identity=Get-PrepIdentity -CandidateRoot $root;$portableInstanceId=[string]$identity.PortableInstanceId
    if($recoveryUsed){
        Add-PrepResult -Name 'portable-preparation-overall' -Status WARN -Detail ('Portable appliance is ready after escalation/recovery; root='+$root+'; portableInstanceId='+$portableInstanceId)
    }else{
        Add-PrepResult -Name 'portable-preparation-overall' -Status PASS -Detail ('Portable appliance was already recoverable through bounded repair/certification; root='+$root+'; portableInstanceId='+$portableInstanceId)
    }
}catch{
    if($requirements.Count -eq 0){Add-PrepRequirement ('Portable preparation stopped at the recorded failing step. Repair that prerequisite and rerun the exam. Controller detail: '+$_.Exception.Message)}
    if(@($results.ToArray()|Where-Object{[string]$_.Status -eq 'FAIL'}).Count -eq 0){Add-PrepResult -Name 'portable-preparation-overall' -Status FAIL -Detail $_.Exception.Message}
}

$rows=@($results.ToArray())
$pass=@($rows|Where-Object Status -eq 'PASS').Count
$warn=@($rows|Where-Object Status -eq 'WARN').Count
$fail=@($rows|Where-Object Status -eq 'FAIL').Count
$skip=@($rows|Where-Object Status -eq 'SKIP').Count
$report=[pscustomobject][ordered]@{
    schemaVersion=1;releaseVersion=$releaseVersion;scope='PORTABLE_PREPARATION';startedAt=$started.ToString('o');completedAt=(Get-Date).ToString('o');maxMinutes=$MaxMinutes
    portableRoot=$root;portableInstanceId=$portableInstanceId;recoveryUsed=[bool]$recoveryUsed;containmentSafe=[bool]$containmentSafe
    passCount=$pass;warnCount=$warn;failCount=$fail;skipCount=$skip;results=$rows;attempts=@($attempts.ToArray());actionableRequirements=@($requirements.ToArray())
}
if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){Write-StreetJsonAtomic -Path ([IO.Path]::GetFullPath($JsonReportPath)) -Object $report -Depth 14}
Write-Host ('SUMMARY: PASS='+[string]$pass+' WARN='+[string]$warn+' FAIL='+[string]$fail+' SKIP='+[string]$skip)
if(-not[string]::IsNullOrWhiteSpace($root)){Write-Host ('Portable root: '+$root)}
if(-not[string]::IsNullOrWhiteSpace($portableInstanceId)){Write-Host ('Portable instance: '+$portableInstanceId)}
foreach($requirement in @($requirements.ToArray())){Write-Host ('[REQUIREMENT] '+$requirement) -ForegroundColor Yellow}
if(-not $NoPause){[void](Read-Host 'Portable preparation finished. Press Enter to close')}
if($fail -gt 0){exit 1}
exit 0
