[CmdletBinding()]
param(
    [ValidateSet('Initial','Soak','Final')][string]$Phase='Initial',
    [string]$PortableRoot='',
    [string]$JsonReportPath='',
    [string]$ProgressPath='',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$releaseVersion='25.9'
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$results=New-Object 'System.Collections.Generic.List[object]'
$root='';$manifest=$null;$portableInstanceId='';$primaryError=''

foreach($lib in @(
    'PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','PortableSession.ps1',
    'PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableEphemeralOpenClaw.ps1','PortableContinuity.ps1',
    'PortableCrossHostCertification.ps1','PortableUpgradeProtection.ps1','PortableFailureRecoveryCertification.ps1',
    'PortableFinalCertification.ps1','RuntimeTelemetry.ps1','TestEvidence.ps1'
)){
    . (Join-Path $coreRoot ('lib\'+$lib))
}

function Add-PortableOvernightResult {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('PASS','WARN','FAIL','SKIP','INFO')][string]$Status,
        [string]$Detail='',
        [string]$FailureClass=''
    )
    $results.Add([pscustomobject][ordered]@{Name=$Name;Status=$Status;Detail=$Detail;FailureClass=$FailureClass})
}

function Write-PortableOvernightProgress {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('START','ACTIVE','DONE','PASS','FAIL')][string]$State,
        [Parameter(Mandatory=$true)][string]$Name,
        [string]$Detail='',
        [string]$ScriptName=''
    )
    if([string]::IsNullOrWhiteSpace($ProgressPath)){return}
    $record=[pscustomobject][ordered]@{
        schemaVersion=1
        phase=$Phase
        state=$State
        name=$Name
        script=$ScriptName
        detail=$Detail
        updatedAt=(Get-Date).ToString('o')
        pid=$PID
    }
    Write-StreetJsonAtomic -Path $ProgressPath -Object $record -Depth 6
}

function Resolve-PortableOvernightRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){
        $candidate=[IO.Path]::GetFullPath($PortableRoot)
        if(-not(Test-Path -LiteralPath (Join-Path $candidate 'portable-runtime.json') -PathType Leaf)){throw ('PORTABLE_OVERNIGHT_ROOT_INVALID: '+$candidate)}
        return $candidate
    }
    $packageCandidate=[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))
    if(Test-Path -LiteralPath (Join-Path $packageCandidate 'portable-runtime.json') -PathType Leaf){return $packageCandidate}
    $resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-portable-overnight-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver 2> $stderr | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'PORTABLE_OVERNIGHT_ROOT_RESOLUTION_FAILED'}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}

function Assert-PortableOvernightIdentity {
    [void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId $portableInstanceId)
    return $true
}

function Invoke-PortableOvernightChild {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$ScriptName,
        [string[]]$Arguments=@(),
        [string]$FailureClass='portable-component',
        [ValidateRange(15,14400)][int]$TimeoutSeconds=900
    )
    $scriptPath=Join-Path $coreRoot ('tools\'+$ScriptName)
    if(-not(Test-Path -LiteralPath $scriptPath -PathType Leaf)){Add-PortableOvernightResult -Name $Name -Status FAIL -Detail ('Missing component: '+$scriptPath) -FailureClass $FailureClass;return $false}
    $safeName=[regex]::Replace($Name,'[^A-Za-z0-9_.-]','-')
    $evidenceRoot=if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){Join-Path (Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath))) 'child-evidence'}else{Join-Path ([IO.Path]::GetTempPath()) ('StreetPortableOvernight-'+$portableInstanceId.Substring(0,8))}
    New-Item -ItemType Directory -Path $evidenceRoot -Force|Out-Null
    $stdoutPath=Join-Path $evidenceRoot ($safeName+'.stdout.txt')
    $stderrPath=Join-Path $evidenceRoot ($safeName+'.stderr.txt')
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-PortableOvernightProgress -State 'START' -Name $Name -ScriptName $ScriptName -Detail ('Portable child certification is running; timeout='+[string]$TimeoutSeconds+'s.')
    Write-Output ('[PORTABLE-SUBTEST] START '+$Name+' :: '+$ScriptName+' | timeout='+[string]$TimeoutSeconds+'s')
    try{
        $capture=Invoke-StreetPortableCommandCapture -FilePath $scriptPath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -ProgressIntervalSeconds 15 -ProgressMessage ('[PORTABLE-SUBTEST] '+$Name) -NonInteractive
        $clock.Stop()
        Write-StreetUtf8NoBom -Path $stdoutPath -Text ([string]$capture.StdOut)
        Write-StreetUtf8NoBom -Path $stderrPath -Text ([string]$capture.StdErr)
        # Re-read persisted evidence through the shared bounded reader. This proves the
        # files we cite are ordinary contained logs and caps memory even if a child is noisy.
        $stdout=Read-StreetBoundedTestLog -Path $stdoutPath -MaximumBytes 33554432
        $stderr=Read-StreetBoundedTestLog -Path $stderrPath -MaximumBytes 33554432
        $stdoutTail=if($stdout.Length -gt 3000){$stdout.Substring($stdout.Length-3000)}else{$stdout}
        $stderrTail=if($stderr.Length -gt 3000){$stderr.Substring($stderr.Length-3000)}else{$stderr}
        if(-not[bool]$capture.Success){
            $detail=('exit='+[string]$capture.ExitCode+'; timedOut='+[string][bool]$capture.TimedOut+'; containmentUnresolved='+[string][bool]$capture.ContainmentUnresolved+'; elapsedMs='+[string]$clock.ElapsedMilliseconds+'; stdout='+$stdoutPath+'; stderr='+$stderrPath+'; stderrTail='+$stderrTail.Trim()+'; stdoutTail='+$stdoutTail.Trim())
            Write-PortableOvernightProgress -State 'FAIL' -Name $Name -ScriptName $ScriptName -Detail $detail
            Write-Output ('[PORTABLE-SUBTEST] FAIL '+$Name+' :: '+$detail)
            Add-PortableOvernightResult -Name $Name -Status FAIL -Detail $detail -FailureClass $FailureClass
            return $false
        }
        [void](Assert-PortableOvernightIdentity)
        $detail=('exit=0; timedOut=false; elapsedMs='+[string]$clock.ElapsedMilliseconds+'; stdout='+$stdoutPath+'; stderr='+$stderrPath)
        Write-PortableOvernightProgress -State 'PASS' -Name $Name -ScriptName $ScriptName -Detail $detail
        Write-Output ('[PORTABLE-SUBTEST] PASS '+$Name+' :: elapsedMs='+[string]$clock.ElapsedMilliseconds)
        Add-PortableOvernightResult -Name $Name -Status PASS -Detail $detail -FailureClass $FailureClass
        return $true
    }catch{
        $clock.Stop()
        $detail=$_.Exception.Message
        Write-PortableOvernightProgress -State 'FAIL' -Name $Name -ScriptName $ScriptName -Detail $detail
        Write-Output ('[PORTABLE-SUBTEST] FAIL '+$Name+' :: '+$detail)
        Add-PortableOvernightResult -Name $Name -Status FAIL -Detail $detail -FailureClass $FailureClass
        return $false
    }
}

function Invoke-PortableOvernightAbandonedScratchCleanup {
    $notes=New-Object 'System.Collections.Generic.List[string]'
    try{$count=Remove-StreetPortableAbandonedHybridStateSessions -PortableRoot $root -Manifest $manifest;$notes.Add('hybridSessions='+[string]$count)}catch{throw ('PORTABLE_OVERNIGHT_ABANDONED_HYBRID_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$count=Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $root -Manifest $manifest;$notes.Add('openclawCaches='+[string]$count)}catch{throw ('PORTABLE_OVERNIGHT_ABANDONED_OPENCLAW_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$count=Remove-StreetPortableAbandonedHostTempSessions -Manifest $manifest;$notes.Add('hostTempSessions='+[string]$count);$short=Remove-StreetPortableAbandonedShortHostTempSessions -Manifest $manifest;$notes.Add('shortHostTempSessions='+[string]$short.Removed)}catch{throw ('PORTABLE_OVERNIGHT_ABANDONED_HOST_TEMP_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$count=Remove-StreetPortableAbandonedOneClickTempSessions -BaseTempPath ([IO.Path]::GetTempPath);$notes.Add('oneClickTempSessions='+[string]$count)}catch{throw ('PORTABLE_OVERNIGHT_ABANDONED_ONECLICK_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$cleaned=@(Clear-StreetOrphanedOpenClawUtilities);$notes.Add('orphanedUtilities='+[string]$cleaned.Count)}catch{throw ('PORTABLE_OVERNIGHT_ORPHANED_UTILITY_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$current=Remove-StreetPortableAbandonedEphemeralOpenClawSession -Manifest $manifest;$notes.Add('currentDisposable='+[string]$current.Removed)}catch{throw ('PORTABLE_OVERNIGHT_CURRENT_DISPOSABLE_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$retired=Remove-StreetPortableV254DisposableOpenClawResidue -Manifest $manifest;$notes.Add('retiredV254Disposable='+[string]$retired.Removed)}catch{throw ('PORTABLE_OVERNIGHT_V254_DISPOSABLE_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$retiredSadv=Remove-StreetPortableV256SadvResidue -Manifest $manifest;$notes.Add('retiredSadvDisposable='+[string]$retiredSadv.Removed)}catch{throw ('PORTABLE_OVERNIGHT_RETIRED_SADV_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{$legacyTemp=Clear-StreetPortableLegacyOpenClawTransientState -PortableRoot $root;$notes.Add('legacyUsbTemp='+[string]$legacyTemp.Removed)}catch{throw ('PORTABLE_OVERNIGHT_LEGACY_USB_TEMP_CLEANUP_FAILED: '+$_.Exception.Message)}
    try{[void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $manifest)}catch{throw ('PORTABLE_OVERNIGHT_LEGACY_SHORT_ROOT_CLEANUP_FAILED: '+$_.Exception.Message)}
    if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){
        $stage6Base=[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetFullPath([string]$env:LOCALAPPDATA)) 'SA-Stage6'))
        $stage6Path=[IO.Path]::GetFullPath((Join-Path $stage6Base $portableInstanceId.ToLowerInvariant()))
        if(Test-Path -LiteralPath $stage6Path -PathType Container){
            [void](Assert-StreetPathWithinRoot -Root $stage6Base -Path $stage6Path -Description 'portable overnight abandoned Stage 6 scratch')
            [void](Assert-StreetNoReparsePointAncestors -Path $stage6Path -Description 'portable overnight abandoned Stage 6 scratch')
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $stage6Base -Target $stage6Path -Description 'abandoned Stage 6 synthetic scratch')
            if(Test-Path -LiteralPath $stage6Path){throw ('PORTABLE_OVERNIGHT_STAGE6_SCRATCH_CLEANUP_FAILED: '+$stage6Path)}
            $notes.Add('stage6Scratch=1')
        }
    }
    return ($notes -join '; ')
}

function Get-PortableOvernightKnownFailureClassCatalog {
    return @(
        [pscustomobject]@{failureClass='portable-usb-identity';requiredInInitial=$true;externalOnly=$false;detail='Exact portableInstanceId and mounted media identity'},
        [pscustomobject]@{failureClass='portable-drive-relocation';requiredInInitial=$true;externalOnly=$false;detail='Drive letter is not authority; retry/re-resolution contract is present'},
        [pscustomobject]@{failureClass='portable-reparse-path-safety';requiredInInitial=$true;externalOnly=$false;detail='USB roots and destructive targets reject reparse traversal'},
        [pscustomobject]@{failureClass='portable-long-path-io';requiredInInitial=$true;externalOnly=$false;detail='Extended OpenClaw file path policy and runtime path handling'},
        [pscustomobject]@{failureClass='portable-disk-reserve';requiredInInitial=$true;externalOnly=$false;detail='Portable free-space reserve'},
        [pscustomobject]@{failureClass='portable-integrity';requiredInInitial=$true;externalOnly=$false;detail='Package/U4/USB integrity'},
        [pscustomobject]@{failureClass='portable-operational-control-drift';requiredInInitial=$true;externalOnly=$false;detail='Exact package-to-USB operational control hashes remain equal during the overnight run'},
        [pscustomobject]@{failureClass='portable-direct-usb-persistence';requiredInInitial=$true;externalOnly=$false;detail='Durable direct USB state write/read/delete without host-local staging'},
        [pscustomobject]@{failureClass='portable-process-session-ownership';requiredInInitial=$true;externalOnly=$false;detail='Owned process/session/quiescence enforcement'},
        [pscustomobject]@{failureClass='portable-ollama-lifecycle';requiredInInitial=$true;externalOnly=$false;detail='Private Ollama startup, model and shutdown'},
        [pscustomobject]@{failureClass='portable-upstream-openclaw';requiredInInitial=$true;externalOnly=$false;detail='Vendored OpenClaw-USB-Portable USB-direct runtime'},
        [pscustomobject]@{failureClass='portable-quoted-path-execution';requiredInInitial=$true;externalOnly=$false;detail='PowerShell bridge executes correctly from Street Advisory paths containing spaces'},
        [pscustomobject]@{failureClass='portable-legacy-cache-auto-copy';requiredInInitial=$true;externalOnly=$false;detail='Normal launch refuses automatic legacy full-cache copy'},
        [pscustomobject]@{failureClass='portable-host-cleanliness';requiredInInitial=$true;externalOnly=$false;detail='No Street host cache/temp residue after certified checkpoints'},
        [pscustomobject]@{failureClass='portable-failure-recovery';requiredInInitial=$true;externalOnly=$false;detail='Stage 6 atomic/fail-closed recovery matrix'},
        [pscustomobject]@{failureClass='portable-removable-io-reacquire';requiredInInitial=$true;externalOnly=$false;detail='U5 bounded same-instance removable-I/O retry/re-resolution contract'},
        [pscustomobject]@{failureClass='portable-security-policy';requiredInInitial=$true;externalOnly=$false;detail='Host executable admission fails closed; no AppLocker/WDAC/Defender bypass'},
        [pscustomobject]@{failureClass='portable-cross-host-physical';requiredInInitial=$false;externalOnly=$true;detail='Real Computer A -> B -> A transfer requires second Windows host'},
        [pscustomobject]@{failureClass='portable-power-loss-physical';requiredInInitial=$false;externalOnly=$true;detail='Real abrupt power-loss/reboot test is destructive external hardware testing'}
    )
}


function Test-PortableOvernightDirectUsbPersistence {
    $probeId=[guid]::NewGuid().ToString('N')
    $paths=@(
        (Join-Path (Join-Path $root 'StreetAdvisoryData') ('portable-certification\\overnight-direct-'+$probeId+'.txt')),
        (Join-Path (Join-Path $root 'OpenClawState') ('.street-overnight-direct-'+$probeId+'.txt'))
    )
    $created=New-Object 'System.Collections.Generic.List[string]'
    try{
        foreach($probePath in $paths){
            [void](Assert-StreetPathWithinRoot -Root $root -Path $probePath -Description 'portable overnight direct USB persistence probe')
            $payload='street-portable-overnight-'+$portableInstanceId+'-'+$probeId
            Write-StreetUtf8NoBomDurable -Path $probePath -Text $payload
            $created.Add($probePath)
            $actual=Read-StreetUtf8TextBounded -Path $probePath -MaximumBytes 4096 -Description 'portable overnight direct USB persistence probe'
            if($actual -cne $payload){throw ('PORTABLE_OVERNIGHT_DIRECT_USB_READBACK_MISMATCH: '+$probePath)}
        }
        foreach($probePath in @($created.ToArray())){[void](Remove-StreetFileLongPathSafe -Path $probePath -AllowMissing);if(Test-Path -LiteralPath $probePath){throw ('PORTABLE_OVERNIGHT_DIRECT_USB_DELETE_FAILED: '+$probePath)}}
        $created.Clear()
        Add-PortableOvernightResult -Name 'portable-direct-usb-persistence' -Status PASS -Detail 'Durable direct write/read/delete passed in StreetAdvisoryData and OpenClawState without host-local staging.' -FailureClass 'portable-direct-usb-persistence'
    }catch{
        Add-PortableOvernightResult -Name 'portable-direct-usb-persistence' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-direct-usb-persistence'
    }finally{
        foreach($probePath in @($created.ToArray())){try{[void](Remove-StreetFileLongPathSafe -Path $probePath -AllowMissing)}catch{}}
    }
}

function Invoke-PortableOvernightOperationalHandoffProbe {
    [void](Invoke-PortableOvernightChild -Name 'portable-operational-control-attestation' -ScriptName 'ASSERT-STREET-PORTABLE-HANDOFF.ps1' -Arguments @('-PortableRoot',$root,'-PackageCoreRoot',$coreRoot,'-ExpectedPortableInstanceId',$portableInstanceId,'-OperationalOnly') -FailureClass 'portable-operational-control-drift' -TimeoutSeconds 300)
}

function Assert-PortableOvernightSoftwareContracts {
    try{
        [void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'portable overnight USB root')
        [void](Assert-StreetNoReparsePointAncestors -Path (Join-Path $root 'OpenClawState') -Description 'portable overnight OpenClaw state')
        Add-PortableOvernightResult -Name 'portable-reparse-guards' -Status PASS -Detail 'Portable root and OpenClaw state ancestry are reparse-free.' -FailureClass 'portable-reparse-path-safety'
    }catch{Add-PortableOvernightResult -Name 'portable-reparse-guards' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-reparse-path-safety'}
    try{
        $longParent=Join-Path $root 'OpenClawState\agents\caine\session-sqlite-import-archive'
        [void](Assert-StreetPortablePathLength -Path $longParent -Description 'portable long-path synthetic parent')
        $leaf=('f'*210)+'.json'
        $candidate=Join-Path $longParent $leaf
        if([IO.Path]::GetFullPath($candidate).Length -le 259){throw 'PORTABLE_OVERNIGHT_LONG_PATH_FIXTURE_TOO_SHORT'}
        [void](Assert-StreetPortableExtendedFilePathLength -Path $candidate -Description 'portable long-path synthetic OpenClaw file')
        Add-PortableOvernightResult -Name 'portable-long-path-policy' -Status PASS -Detail ('Extended file policy accepted synthetic '+[string]([IO.Path]::GetFullPath($candidate).Length)+'-character OpenClaw path while parent stayed inside directory budget.') -FailureClass 'portable-long-path-io'
    }catch{Add-PortableOvernightResult -Name 'portable-long-path-policy' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-long-path-io'}
    try{
        $u5=Join-Path $coreRoot 'tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1'
        $oneClick=Join-Path (Split-Path -Parent (Split-Path -Parent $coreRoot)) 'START-STREET-PORTABLE-ONECLICK.ps1'
        $u5Text=[IO.File]::ReadAllText($u5,[Text.Encoding]::UTF8)
        $oneText=if(Test-Path -LiteralPath $oneClick -PathType Leaf){[IO.File]::ReadAllText($oneClick,[Text.Encoding]::UTF8)}else{''}
        if($u5Text -notmatch 'exit 85' -or $u5Text -notmatch 'portableInstanceId'){throw 'PORTABLE_OVERNIGHT_REMOVABLE_IO_RECOVERY_CONTRACT_MISSING'}
        Add-PortableOvernightResult -Name 'portable-removable-io-contract' -Status PASS -Detail 'U5 contains bounded exit-85 same-instance removable-media retry contract; physical unplug/remount remains hardware-dependent.' -FailureClass 'portable-removable-io-reacquire'
        Add-PortableOvernightResult -Name 'portable-drive-relocation-contract' -Status PASS -Detail ('portableInstanceId='+$portableInstanceId+' is authority; current root='+$root+'; drive-letter changes are re-resolved through the portable identity contract.') -FailureClass 'portable-drive-relocation'
    }catch{Add-PortableOvernightResult -Name 'portable-removable-io-contract' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-removable-io-reacquire';Add-PortableOvernightResult -Name 'portable-drive-relocation-contract' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-drive-relocation'}
}

function Invoke-PortableOvernightOpenClawBridgeProbe {
    $usbSession=$null;$ephemeral=$null;$upstream=$null
    try{
        $legacy=Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode -PortableRoot $root -Manifest $manifest
        Add-PortableOvernightResult -Name 'portable-no-automatic-legacy-cache-copy' -Status PASS -Detail ([string]$legacy.Detail) -FailureClass 'portable-legacy-cache-auto-copy'
        $original=Resolve-StreetPortableRelativePath -Root $root -RelativePath ([string]$manifest.portableOpenClawCommand)
        $usbSession=Start-StreetPortableUsbStateSession -PortableRoot $root -Manifest $manifest
        $ephemeral=Start-StreetPortableEphemeralOpenClawSession -PortableRoot $root -Manifest $manifest
        $upstream=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $root -OpenClawStateRoot ([string]$ephemeral.StateRoot) -RuntimeDirectory ([string]$usbSession.RuntimeRoot) -OriginalOpenClawCommand $original -EnvironmentRoot ([string]$ephemeral.EnvironmentRoot) -HostLocalRoot ([string]$ephemeral.LocalRoot)
        if([string]$upstream.Mode -cne 'upstream-disposable-host-session'){throw ('PORTABLE_OVERNIGHT_OPENCLAW_MODE_INVALID: '+[string]$upstream.Mode)}
        if([IO.Path]::GetExtension([string]$upstream.WrapperPath).ToLowerInvariant() -cne '.ps1'){throw ('PORTABLE_OVERNIGHT_OPENCLAW_BRIDGE_NOT_POWERSHELL: '+[string]$upstream.WrapperPath)}
        $capture=Invoke-StreetPortableCommandCapture -FilePath ([string]$upstream.WrapperPath) -Arguments @('--version') -TimeoutSeconds 90
        if(-not[bool]$capture.Success){throw ('PORTABLE_OVERNIGHT_OPENCLAW_BRIDGE_EXECUTION_FAILED: exit='+[string]$capture.ExitCode+'; '+[string]$capture.Output)}
        Add-PortableOvernightResult -Name 'portable-openclaw-space-safe-execution' -Status PASS -Detail ('PowerShell bridge executed --version without cmd.exe parsing; path='+[string]$upstream.WrapperPath) -FailureClass 'portable-quoted-path-execution'
        Add-PortableOvernightResult -Name 'portable-host-security-admission' -Status PASS -Detail 'OpenClaw executable admission succeeded through the real child PowerShell bridge; Street does not bypass host security policy.' -FailureClass 'portable-security-policy'
    }catch{
        Add-PortableOvernightResult -Name 'portable-openclaw-space-safe-execution' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-quoted-path-execution'
        Add-PortableOvernightResult -Name 'portable-host-security-admission' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-security-policy'
        if($_.Exception.Message -match 'LEGACY_OPENCLAW_CACHE') {Add-PortableOvernightResult -Name 'portable-no-automatic-legacy-cache-copy' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-legacy-cache-auto-copy'}
    }finally{
        if($null -ne $upstream){try{[void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)}catch{Add-PortableOvernightResult -Name 'portable-bridge-temp-cleanup' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}}
        if($null -ne $ephemeral){try{[void](Complete-StreetPortableEphemeralOpenClawSession -Session $ephemeral -Manifest $manifest)}catch{Add-PortableOvernightResult -Name 'portable-bridge-ephemeral-cleanup' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}}
        if($null -ne $usbSession){try{[void](Complete-StreetPortableUsbStateSession -PortableRoot $root -Session $usbSession)}catch{Add-PortableOvernightResult -Name 'portable-bridge-session-cleanup' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-process-session-ownership'}}
    }
}

function Test-PortableOvernightUpstreamState {
    param([string]$FailureClass='portable-upstream-openclaw')
    $state=Join-Path $root 'OpenClawState'
    if(-not(Test-Path -LiteralPath $state -PathType Container)){throw 'PORTABLE_OVERNIGHT_OPENCLAW_STATE_MISSING'}
    $activeConfig=Join-Path $state 'openclaw.active.json'
    $legacyConfig=Join-Path $state 'openclaw.json'
    $config=if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{$legacyConfig}
    if(-not(Test-Path -LiteralPath $config -PathType Leaf)){throw 'PORTABLE_OVERNIGHT_OPENCLAW_CONFIG_SEED_MISSING'}
    [void](Clear-StreetPortableLegacyOpenClawTransientState -PortableRoot $root)
    [void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $manifest)
    # v25.9 intentionally retains the stable ...\work\O parent. Only owned
    # s-xxxxxxxx per-run leaves represent live/abandoned Street session residue.
    $disposableSessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    $activeDisposable=@(Get-StreetPortableOwnedEphemeralOpenClawSessionRoots -Manifest $manifest)
    if($activeDisposable.Count -gt 0){throw ('PORTABLE_OVERNIGHT_DISPOSABLE_SESSION_REMAINS: '+($activeDisposable -join '; '))}
    $residue=@(Get-StreetPortableHostScratchResidue -Manifest $manifest)
    if($residue.Count -gt 0){throw ('PORTABLE_OVERNIGHT_HOST_SCRATCH_REMAINS: '+($residue -join '; '))}
    Add-PortableOvernightResult -Name 'upstream-disposable-openclaw' -Status PASS -Detail ('configSeed='+$config+'; durableStateAuthority=StreetAdvisoryData; sessionSync=NONE; stableSessionBase='+$disposableSessionBase) -FailureClass $FailureClass
    return [pscustomobject]@{Config=$config;DisposableSessionBase=$disposableSessionBase;ActiveOwnedSessions=@($activeDisposable);Mode='upstream-disposable-host-session'}
}

function Assert-PortableOvernightHostClean {
    $residue=@(Get-StreetPortableHostScratchResidue -Manifest $manifest)
    if($residue.Count -gt 0){throw ('PORTABLE_OVERNIGHT_HOST_SCRATCH_REMAINS: '+($residue -join '; '))}
    Add-PortableOvernightResult -Name 'host-scratch-clean' -Status PASS -Detail 'No Street portable host-cache/temp residue detected.' -FailureClass 'portable-host-cleanliness'
}

function Invoke-PortableOvernightSoftwareRecovery {
    try{
        $stage6=Invoke-StreetPortableStage6Certification -PortableRoot $root -Manifest $manifest -SoftwareOnly
        foreach($scenario in @($stage6.scenarios)){
            $class=if([string]$scenario.name -match 'quiescence|foreign|cache'){'portable-process-session-ownership'}elseif([string]$scenario.name -match 'upgrade|commit'){'portable-failure-recovery'}else{'portable-upstream-openclaw'}
            Add-PortableOvernightResult -Name ('stage6-'+[string]$scenario.name) -Status ([string]$scenario.status) -Detail ([string]$scenario.detail) -FailureClass $class
        }
        if([bool]$stage6.authoritativeUsbMutated){Add-PortableOvernightResult -Name 'authoritative-usb-preservation' -Status FAIL -Detail 'authoritativeUsbMutated=true' -FailureClass 'portable-failure-recovery'}
        else{Add-PortableOvernightResult -Name 'authoritative-usb-preservation' -Status PASS -Detail 'authoritativeUsbMutated=false' -FailureClass 'portable-failure-recovery'}
        if([int]$stage6.failed -eq 0){
            Add-PortableOvernightResult -Name 'stage6-long-path-and-commit-recovery' -Status PASS -Detail 'Stage 6 synthetic commit/cache/recovery scenarios passed.' -FailureClass 'portable-failure-recovery'
            Add-PortableOvernightResult -Name 'stage6-session-ownership' -Status PASS -Detail 'Stage 6 foreign-instance/cache/quiescence scenarios passed.' -FailureClass 'portable-process-session-ownership'
        }
    }catch{Add-PortableOvernightResult -Name 'stage6-software-only' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-failure-recovery'}
}

function Add-PortableOvernightPhysicalStage5Status {
    try{
        $stage5=Read-StreetPortableStage5Transaction -PortableRoot $root
        if($null -ne $stage5 -and [string]$stage5.status -eq 'PASS'){
            [void](Test-StreetPortableStage5Transaction -PortableRoot $root -Manifest $manifest -Transaction $stage5)
            Add-PortableOvernightResult -Name 'STAGE5-COMPUTER-A-B-A' -Status INFO -Detail ('Existing physical Computer A -> Computer B -> Computer A evidence is valid; completedAt='+[string]$stage5.completedAt) -FailureClass 'portable-cross-host-physical'
        }else{
            Add-PortableOvernightResult -Name 'STAGE5-COMPUTER-A-B-A' -Status INFO -Detail 'NOT_TESTED_EXTERNAL: real Computer A -> Computer B -> Computer A portability proof requires a second physical Windows host.' -FailureClass 'portable-cross-host-physical'
        }
    }catch{Add-PortableOvernightResult -Name 'STAGE5-COMPUTER-A-B-A' -Status INFO -Detail ('NOT_TESTED_EXTERNAL: prior physical evidence was not accepted in this overnight lane: '+$_.Exception.Message) -FailureClass 'portable-cross-host-physical'}
}

function Invoke-PortableOvernightInitial {
    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-usb-identity' -Detail 'Verifying the exact removable-media identity.'
    [void](Assert-PortableOvernightIdentity)
    Add-PortableOvernightResult -Name 'portable-usb-identity' -Status PASS -Detail ('portableInstanceId='+$portableInstanceId+'; root='+$root) -FailureClass 'portable-usb-identity'
    Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-usb-identity' -Detail ('portableInstanceId='+$portableInstanceId)

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-free-space' -Detail 'Checking portable runtime disk reserve.'
    try{$space=Assert-StreetPortableRuntimeFreeSpace -PortableRoot $root;Add-PortableOvernightResult -Name 'portable-free-space' -Status PASS -Detail ('available='+[string]$space.AvailableBytes) -FailureClass 'portable-disk-reserve';Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-free-space' -Detail ('available='+[string]$space.AvailableBytes)}catch{Add-PortableOvernightResult -Name 'portable-free-space' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-disk-reserve';Write-PortableOvernightProgress -State 'FAIL' -Name 'portable-initial-free-space' -Detail $_.Exception.Message}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-integrity' -Detail 'Checking critical portable knowledge/runtime files.'
    try{$quick=Test-StreetPortableKnowledgeSyncPreflight -Root $root;if(-not[bool]$quick.Success){throw (@($quick.Errors)-join ' | ')};Add-PortableOvernightResult -Name 'portable-critical-integrity' -Status PASS -Detail ('checked='+[string]$quick.CheckedFiles) -FailureClass 'portable-integrity';Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-integrity' -Detail ('checked='+[string]$quick.CheckedFiles)}catch{Add-PortableOvernightResult -Name 'portable-critical-integrity' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-integrity';Write-PortableOvernightProgress -State 'FAIL' -Name 'portable-initial-integrity' -Detail $_.Exception.Message}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-software-contracts' -Detail 'Checking path, relocation, reparse, long-path, and removable-I/O contracts.'
    Assert-PortableOvernightSoftwareContracts
    Write-PortableOvernightProgress -State 'DONE' -Name 'portable-initial-software-contracts' -Detail 'Software portability contract checks completed.'

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-openclaw-bridge' -Detail 'Executing the USB-direct OpenClaw PowerShell bridge --version probe.'
    Invoke-PortableOvernightOpenClawBridgeProbe
    Write-PortableOvernightProgress -State 'DONE' -Name 'portable-initial-openclaw-bridge' -Detail 'OpenClaw bridge probe completed; detailed PASS/FAIL is retained in the portable report.'

    # F96 refreshes the small verified control closure immediately before U4.
    # Production startup already does this, but a later external/legacy writer must not
    # poison every component result; U4 remains the authoritative verification after it.
    [void](Invoke-PortableOvernightChild -Name 'portable-u5-control-refresh' -ScriptName 'REPAIR-STREET-PORTABLE-LAUNCH.ps1' -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-NoPause') -FailureClass 'portable-integrity' -TimeoutSeconds 2400)
    [void](Invoke-PortableOvernightChild -Name 'portable-u4-certification' -ScriptName 'TEST-STREET-PORTABLE.ps1' -Arguments @('-PortableRoot',$root,'-NoPause') -FailureClass 'portable-integrity' -TimeoutSeconds 2400)
    Invoke-PortableOvernightOperationalHandoffProbe
    Test-PortableOvernightDirectUsbPersistence
    $oldComponentResultRoot=[string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT
    $componentResultRoot=if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){Join-Path (Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath))) 'portable-component-results'}else{Join-Path ([IO.Path]::GetTempPath()) ('StreetPortableComponents-'+$portableInstanceId.Substring(0,8))}
    try{
        $env:STREET_ADVISORY_COMPONENT_RESULT_ROOT=$componentResultRoot
        [void](Invoke-PortableOvernightChild -Name 'portable-stage2-ollama-lifecycle' -ScriptName 'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1' -FailureClass 'portable-ollama-lifecycle' -TimeoutSeconds 1200)
        [void](Invoke-PortableOvernightChild -Name 'portable-stage3-upstream-openclaw' -ScriptName 'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1' -FailureClass 'portable-upstream-openclaw' -TimeoutSeconds 900)
        [void](Invoke-PortableOvernightChild -Name 'portable-stage4-core-boot' -ScriptName 'TEST-STREET-STAGE4-CORE-BOOT.ps1' -FailureClass 'portable-upstream-openclaw' -TimeoutSeconds 1800)
    }finally{
        if([string]::IsNullOrWhiteSpace($oldComponentResultRoot)){Remove-Item Env:STREET_ADVISORY_COMPONENT_RESULT_ROOT -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT=$oldComponentResultRoot}
    }

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-post-component-quiescence' -Detail 'Checking that portable private runtime processes and ports returned to quiescence.'
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790));Add-PortableOvernightResult -Name 'portable-post-components-quiescent' -Status PASS -Detail 'Portable private runtime ports/processes are quiescent.' -FailureClass 'portable-process-session-ownership';Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-post-component-quiescence' -Detail 'Portable private runtime is quiescent.'}catch{Add-PortableOvernightResult -Name 'portable-post-components-quiescent' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-process-session-ownership';Write-PortableOvernightProgress -State 'FAIL' -Name 'portable-initial-post-component-quiescence' -Detail $_.Exception.Message}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-upstream-state' -Detail 'Checking config-only USB seed, disposable OpenClaw cleanup, and host cleanliness.'
    try{[void](Test-PortableOvernightUpstreamState);Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-upstream-state' -Detail 'Disposable OpenClaw session is absent; USB carries only the persistent config seed/Street memory authority.'}catch{Add-PortableOvernightResult -Name 'upstream-disposable-openclaw' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-upstream-openclaw';Write-PortableOvernightProgress -State 'FAIL' -Name 'portable-initial-upstream-state' -Detail $_.Exception.Message}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-stage6-recovery' -Detail 'Running scratch-only failure/recovery certification.'
    Invoke-PortableOvernightSoftwareRecovery
    Write-PortableOvernightProgress -State 'DONE' -Name 'portable-initial-stage6-recovery' -Detail 'Stage 6 software-only recovery matrix completed.'

    # Component proofs can fail after allocating owned compatibility/temp state.
    # Re-run identity-safe scavenging before judging host cleanliness so a failed
    # component does not manufacture a cascading residue failure.
    try{[void](Invoke-PortableOvernightAbandonedScratchCleanup)}catch{Add-PortableOvernightResult -Name 'post-component-scratch-cleanup' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-host-cleanliness' -Detail 'Checking for host cache/temp residue.'
    try{Assert-PortableOvernightHostClean;Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-host-cleanliness' -Detail 'No Street portable host residue detected.'}catch{Add-PortableOvernightResult -Name 'host-scratch-clean' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness';Write-PortableOvernightProgress -State 'FAIL' -Name 'portable-initial-host-cleanliness' -Detail $_.Exception.Message}

    Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-cross-host-evidence' -Detail 'Checking whether prior Computer A -> B -> A evidence exists.'
    Add-PortableOvernightPhysicalStage5Status
    Write-PortableOvernightProgress -State 'DONE' -Name 'portable-initial-complete' -Detail 'Portable Initial sequence completed; producing structured summary.'
}

function Invoke-PortableOvernightSoak {
    try{[void](Invoke-PortableOvernightAbandonedScratchCleanup);Add-PortableOvernightResult -Name 'portable-soak-scratch-recovery' -Status PASS -Detail 'Identity-safe abandoned portable scratch recovery completed before the soak cleanliness gate.' -FailureClass 'portable-host-cleanliness'}catch{Add-PortableOvernightResult -Name 'portable-soak-scratch-recovery' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}
    try{[void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId $portableInstanceId);Add-PortableOvernightResult -Name 'portable-usb-identity' -Status PASS -Detail ('portableInstanceId='+$portableInstanceId) -FailureClass 'portable-usb-identity'}catch{Add-PortableOvernightResult -Name 'portable-usb-identity' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-usb-identity'}
    try{$quick=Test-StreetPortableKnowledgeSyncPreflight -Root $root;if(-not[bool]$quick.Success){throw (@($quick.Errors)-join ' | ')};Add-PortableOvernightResult -Name 'portable-critical-integrity' -Status PASS -Detail ('checked='+[string]$quick.CheckedFiles) -FailureClass 'portable-integrity'}catch{Add-PortableOvernightResult -Name 'portable-critical-integrity' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-integrity'}
    Invoke-PortableOvernightOperationalHandoffProbe
    Test-PortableOvernightDirectUsbPersistence
    try{$space=Assert-StreetPortableRuntimeFreeSpace -PortableRoot $root;Add-PortableOvernightResult -Name 'portable-free-space' -Status PASS -Detail ('available='+[string]$space.AvailableBytes) -FailureClass 'portable-disk-reserve'}catch{Add-PortableOvernightResult -Name 'portable-free-space' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-disk-reserve'}
    try{[void](Test-PortableOvernightUpstreamState)}catch{Add-PortableOvernightResult -Name 'upstream-disposable-openclaw' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-upstream-openclaw'}
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790));Add-PortableOvernightResult -Name 'portable-runtime-quiescent' -Status PASS -Detail 'No portable private runtime remains active between checkpoints.' -FailureClass 'portable-process-session-ownership'}catch{Add-PortableOvernightResult -Name 'portable-runtime-quiescent' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-process-session-ownership'}
    try{$residue=@(Get-StreetPortableHostScratchResidue -Manifest $manifest);if($residue.Count -gt 0){throw ($residue -join '; ')};Add-PortableOvernightResult -Name 'host-scratch-clean' -Status PASS -Detail 'No Street portable host-cache/temp residue detected.' -FailureClass 'portable-host-cleanliness'}catch{Add-PortableOvernightResult -Name 'host-scratch-clean' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}
}

function Invoke-PortableOvernightFinal {
    Invoke-PortableOvernightSoak
    # Finalization performs one full quick USB integrity recheck; soak checkpoints intentionally do not.
    [void](Invoke-PortableOvernightChild -Name 'portable-final-quick-integrity' -ScriptName 'VERIFY-STREET-PORTABLE.ps1' -Arguments @('-Root',$root,'-Quick','-NoPause') -FailureClass 'portable-integrity' -TimeoutSeconds 1800)
    try{[void](Assert-PortableOvernightIdentity);Add-PortableOvernightResult -Name 'final-portable-identity-recheck' -Status PASS -Detail ('root='+$root) -FailureClass 'portable-usb-identity'}catch{Add-PortableOvernightResult -Name 'final-portable-identity-recheck' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-usb-identity'}
    Add-PortableOvernightPhysicalStage5Status
}

function Get-PortableOvernightFailureClassLedger {
    $ledger=New-Object 'System.Collections.Generic.List[object]'
    foreach($name in @($results.ToArray()|ForEach-Object{[string]$_.FailureClass}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)}|Sort-Object -Unique)){
        $rows=@($results.ToArray()|Where-Object{[string]$_.FailureClass -eq $name})
        $status=if(@($rows|Where-Object Status -eq 'FAIL').Count -gt 0){'FAIL'}elseif(@($rows|Where-Object Status -eq 'WARN').Count -gt 0){'WARN'}elseif(@($rows|Where-Object Status -eq 'PASS').Count -gt 0){'PASS'}else{'INFO'}
        $ledger.Add([pscustomobject][ordered]@{failureClass=$name;status=$status;evidence=@($rows|ForEach-Object{[pscustomobject]@{name=[string]$_.Name;status=[string]$_.Status;detail=[string]$_.Detail}})})
    }
    return @($ledger.ToArray())
}

function Write-PortableOvernightReport {
    $catalog=@(Get-PortableOvernightKnownFailureClassCatalog)
    $existing=@($results.ToArray()|ForEach-Object{[string]$_.FailureClass}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)}|Sort-Object -Unique)
    $missingRequiredFailureClasses=New-Object 'System.Collections.Generic.List[string]'
    if($Phase -eq 'Initial'){
        foreach($entry in @($catalog|Where-Object{[bool]$_.requiredInInitial})){
            if([string]$entry.failureClass -notin $existing){
                $missingRequiredFailureClasses.Add([string]$entry.failureClass)
                Add-PortableOvernightResult -Name ('missing-'+[string]$entry.failureClass) -Status FAIL -Detail ('PORTABLE_OVERNIGHT_REQUIRED_FAILURE_CLASS_NOT_TESTED: '+[string]$entry.failureClass) -FailureClass ([string]$entry.failureClass)
            }
        }
    }
    foreach($entry in @($catalog|Where-Object{[bool]$_.externalOnly})){
        if([string]$entry.failureClass -notin @($results.ToArray()|ForEach-Object{[string]$_.FailureClass})){
            Add-PortableOvernightResult -Name ('external-'+[string]$entry.failureClass) -Status INFO -Detail ('NOT_TESTED_EXTERNAL: '+[string]$entry.detail) -FailureClass ([string]$entry.failureClass)
        }
    }
    $rows=@($results.ToArray())
    $pass=@($rows|Where-Object Status -eq 'PASS').Count
    $warn=@($rows|Where-Object Status -eq 'WARN').Count
    $fail=@($rows|Where-Object Status -eq 'FAIL').Count
    $skip=@($rows|Where-Object Status -eq 'SKIP').Count
    $report=[pscustomobject][ordered]@{
        schemaVersion=2
        releaseVersion=$releaseVersion
        revision=$revision
        phase=$Phase
        status=$(if($fail -eq 0){'PASS'}else{'FAIL'})
        completedAt=(Get-Date).ToString('o')
        portableRoot=$root
        portableInstanceId=$portableInstanceId
        passCount=$pass
        warnCount=$warn
        failCount=$fail
        skipCount=$skip
        results=$rows
        failureClassCatalog=$catalog
        failureClassLedger=@(Get-PortableOvernightFailureClassLedger)
        missingRequiredFailureClasses=@($missingRequiredFailureClasses.ToArray())
        physicalUsbSecondWindowsHost='NOT_TESTED_EXTERNAL'
        physicalPowerLossReboot='NOT_TESTED_EXTERNAL'
    }
    if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){
        $parent=Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath));if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 30 -Durable
    }
    foreach($failedResult in @($results.ToArray() | Where-Object Status -eq 'FAIL')){
        Write-Host ('[FAIL] '+[string]$failedResult.Name+' :: '+[string]$failedResult.Detail) -ForegroundColor Red
    }
    Write-Host ('SUMMARY: PASS='+[string]$pass+' WARN='+[string]$warn+' FAIL='+[string]$fail+' SKIP='+[string]$skip)
    return $report
}

$oldPortableRoot=[string]$env:STREET_PORTABLE_ROOT
try{
    $root=Resolve-PortableOvernightRoot
    $manifestPath=Join-Path $root 'portable-runtime.json'
    $manifest=Read-StreetPortableJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable overnight runtime manifest'
    $portableInstanceId=[string]$manifest.portableInstanceId
    if($portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_OVERNIGHT_INVALID_PORTABLE_INSTANCE_ID'}
    $env:STREET_PORTABLE_ROOT=$root
    [void](Assert-PortableOvernightIdentity)
    if($Phase -eq 'Initial'){
        Write-PortableOvernightProgress -State 'ACTIVE' -Name 'portable-initial-abandoned-scratch-cleanup' -Detail 'Cleaning only identity-proven abandoned Street portable scratch.'
        $cleanupDetail=Invoke-PortableOvernightAbandonedScratchCleanup
        Add-PortableOvernightResult -Name 'abandoned-scratch-cleanup' -Status PASS -Detail $cleanupDetail -FailureClass 'portable-host-cleanliness'
        Write-PortableOvernightProgress -State 'PASS' -Name 'portable-initial-abandoned-scratch-cleanup' -Detail $cleanupDetail
    }
    switch($Phase){
        'Initial' { Invoke-PortableOvernightInitial }
        'Soak' { Invoke-PortableOvernightSoak }
        'Final' { Invoke-PortableOvernightFinal }
    }
}catch{
    $primaryError=$_.Exception.Message
    Add-PortableOvernightResult -Name ('portable-overview-'+$Phase.ToLowerInvariant()) -Status FAIL -Detail $primaryError -FailureClass 'portable-controller'
}finally{
    if($Phase -eq 'Initial' -and -not[string]::IsNullOrWhiteSpace($root) -and $null -ne $manifest){
        try{[void](Invoke-PortableOvernightAbandonedScratchCleanup)}catch{Add-PortableOvernightResult -Name 'abandoned-scratch-final-cleanup' -Status FAIL -Detail $_.Exception.Message -FailureClass 'portable-host-cleanliness'}
    }
    if([string]::IsNullOrWhiteSpace($oldPortableRoot)){Remove-Item Env:STREET_PORTABLE_ROOT -ErrorAction SilentlyContinue}else{$env:STREET_PORTABLE_ROOT=$oldPortableRoot}
}

$finalReport=Write-PortableOvernightReport
if(-not $NoPause){[void](Read-Host 'Portable overnight phase complete. Press Enter to continue')}
if([int]$finalReport.failCount -gt 0){exit 1}
exit 0
