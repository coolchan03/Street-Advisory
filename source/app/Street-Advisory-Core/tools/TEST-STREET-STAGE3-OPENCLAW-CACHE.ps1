[CmdletBinding()]
param()

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$portableApplication=((Split-Path -Leaf $coreRoot) -ieq 'Application' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $coreRoot) 'portable-runtime.json') -PathType Leaf))
$packageRoot=if($portableApplication){[IO.Path]::GetFullPath((Split-Path -Parent $coreRoot))}else{[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}
$runtimeAcceptanceAuthority='production-gateway-startupz'
$structuralPolicy='structural-policy'
$heavyCliProbeSkipped=$true
$componentEvidenceBase=if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)){[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)}elseif(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'StreetAdvisoryAI\dashboard\portable-component-certification'))}else{[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) 'StreetAdvisoryAI\portable-component-certification'))}
$resultsRoot=Join-Path $componentEvidenceBase 'Stage3'
$reportPath=Join-Path $resultsRoot 'STAGE3-LATEST.json'
$verifyScript=if($portableApplication){Join-Path $coreRoot 'tools\VERIFY-STREET-PORTABLE.ps1'}else{Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'}
$resolverScript=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'

function Invoke-Stage3Child {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $powershell=Join-Path $PSHOME 'powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    if($LASTEXITCODE -ne 0){throw ('STAGE3_CHILD_FAILED: '+(Split-Path -Leaf $ScriptPath)+' exit='+[string]$LASTEXITCODE)}
}
function Get-Stage3PortableRoot {
    $powershell=Join-Path $PSHOME 'powershell.exe'
    $stderrPath=Join-Path ([IO.Path]::GetTempPath()) ('street-stage3-resolver-stderr-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $lines=@(& $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolverScript 2> $stderrPath)
        $exitCode=$LASTEXITCODE;$stderr=''
        if(Test-Path -LiteralPath $stderrPath -PathType Leaf){$stderr=[IO.File]::ReadAllText($stderrPath,[Text.Encoding]::UTF8).Trim()}
        if($exitCode -ne 0){throw ('STAGE3_PORTABLE_ROOT_FAILED: exit='+[string]$exitCode+'; stdout='+(($lines|ForEach-Object{[string]$_}) -join ' | ')+'; stderr='+$stderr)}
        $rows=@($lines|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($rows.Count -ne 1){throw ('STAGE3_PORTABLE_ROOT_AMBIGUOUS: expected exactly one resolver stdout path; rows='+[string]$rows.Count+'; stderr='+$stderr)}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue}
}
function Write-Stage3Report {
    param([Parameter(Mandatory=$true)][string]$Status,[string]$ErrorMessage='',[hashtable]$Evidence=@{})
    if(-not(Test-Path -LiteralPath $resultsRoot)){[void](New-Item -ItemType Directory -Path $resultsRoot -Force)}
    $obj=[pscustomobject][ordered]@{schemaVersion=3;stage='Stage3';releaseVersion='25.9';revision=$revision;status=$Status;timestamp=(Get-Date).ToString('o');durableStateAuthority='StreetAdvisoryData';disposableOpenClaw=$true;evidence=$Evidence;error=$ErrorMessage}
    $tmp=$reportPath+'.tmp-'+[guid]::NewGuid().ToString('N')
    try{[IO.File]::WriteAllText($tmp,(($obj|ConvertTo-Json -Depth 12)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)));Move-Item -LiteralPath $tmp -Destination $reportPath -Force}
    finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
}

Write-Host '==========================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY v25.9 - STAGE 3: DISPOSABLE OPENCLAW PORTABILITY PROOF' -ForegroundColor Cyan
Write-Host '==========================================================================' -ForegroundColor Cyan

$primaryError='';$cleanupErrors=New-Object 'System.Collections.Generic.List[string]'
$portableRoot='';$manifest=$null;$usbSession=$null;$ephemeral=$null;$upstream=$null;$runtimeQuiescent=$true
$oldEnv=@{OPENCLAW_STATE_DIR=$env:OPENCLAW_STATE_DIR;OPENCLAW_CONFIG_PATH=$env:OPENCLAW_CONFIG_PATH;STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH;STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT=$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT}
try{
    if($portableApplication){Invoke-Stage3Child -ScriptPath $verifyScript -Arguments @('-Root',$packageRoot,'-Quick','-NoPause')}else{Invoke-Stage3Child -ScriptPath $verifyScript -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$revision)}
    $portableRoot=Get-Stage3PortableRoot
    foreach($library in @('ReleaseProfile.ps1','PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','OpenClawConfigMutation.ps1','PortableRuntime.ps1','PortableSync.ps1','PortableSession.ps1','PortableWorker.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableEphemeralOpenClaw.ps1','PortableFinalCertification.ps1')){. (Join-Path $coreRoot ('lib\'+$library))}
    $manifest=Read-StreetPortableJsonBounded -Path (Join-Path $portableRoot 'portable-runtime.json') -MaximumBytes 262144 -Description 'Stage 3 portable runtime manifest'
    [void](Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode -PortableRoot $portableRoot -Manifest $manifest)
    $usbSession=Start-StreetPortableUsbStateSession -PortableRoot $portableRoot -Manifest $manifest
    $ephemeral=Start-StreetPortableEphemeralOpenClawSession -PortableRoot $portableRoot -Manifest $manifest
    $originalOpenClaw=Resolve-StreetPortableRelativePath -Root $portableRoot -RelativePath ([string]$manifest.portableOpenClawCommand)
    if(-not(Test-Path -LiteralPath $originalOpenClaw -PathType Leaf)){throw ('STAGE3_RUNTIME_MISSING: '+$originalOpenClaw)}
    $upstream=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $portableRoot -OpenClawStateRoot ([string]$ephemeral.StateRoot) -RuntimeDirectory ([string]$usbSession.RuntimeRoot) -OriginalOpenClawCommand $originalOpenClaw -EnvironmentRoot ([string]$ephemeral.EnvironmentRoot) -HostLocalRoot ([string]$ephemeral.LocalRoot)
    if([string]$upstream.Mode -cne 'upstream-disposable-host-session'){throw ('STAGE3_UPSTREAM_MODE_INVALID: '+[string]$upstream.Mode)}
    if(-not[bool]$upstream.RuntimeStaged){throw ('STAGE3_RUNTIME_STAGE_NOT_ACTIVE: '+[string]$upstream.RuntimeStageDetail)}
    $stageRoot=[IO.Path]::GetFullPath([string]$upstream.RuntimeStageRoot)
    $executionCommand=[IO.Path]::GetFullPath([string]$upstream.OriginalOpenClawCommand)
    [void](Assert-StreetPathWithinRoot -Root $stageRoot -Path $executionCommand -Description 'Stage 3 persistent OpenClaw runtime execution')
    if($executionCommand.StartsWith(([IO.Path]::GetFullPath($portableRoot).TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)){throw 'STAGE3_RUNTIME_STAGE_USB_FALLBACK: execution still points into the USB portable root.'}
    $reuseClock=[Diagnostics.Stopwatch]::StartNew()
    $reuseStage=Enter-StreetPortableOpenClawRuntimeStage -PortableRoot $portableRoot -HostLocalRoot ([string]$ephemeral.LocalRoot) -TimeoutSeconds 30
    $reuseClock.Stop()
    if(-not[bool]$reuseStage.Staged -or [string]$reuseStage.Detail -cne 'reused host stage'){throw ('STAGE3_RUNTIME_STAGE_REUSE_FAILED: '+[string]$reuseStage.Detail)}
    if([IO.Path]::GetFullPath([string]$reuseStage.StageRoot) -cne $stageRoot){throw 'STAGE3_RUNTIME_STAGE_REUSE_PATH_MISMATCH'}
    if($reuseClock.Elapsed.TotalSeconds -gt 30){throw ('STAGE3_RUNTIME_STAGE_REUSE_TOO_SLOW: '+[math]::Round($reuseClock.Elapsed.TotalSeconds,2)+'s')}
    $env:OPENCLAW_STATE_DIR=[string]$ephemeral.StateRoot
    $env:OPENCLAW_CONFIG_PATH=[string]$ephemeral.ConfigPath
    $env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=[string]$upstream.WrapperPath
    $env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT=[string]$ephemeral.LocalRoot

    $config=Read-StreetOpenClawConfigObject -Path ([string]$ephemeral.ConfigPath)
    $json=ConvertTo-StreetOpenClawConfigJson -Config $config
    if([string]::IsNullOrWhiteSpace($json)){throw 'STAGE3_STRUCTURAL_POLICY_EMPTY'}
    [void]($json|ConvertFrom-Json -ErrorAction Stop)
    $capture=Invoke-StreetPortableCommandCapture -FilePath ([string]$upstream.WrapperPath) -Arguments @('--version') -TimeoutSeconds 90
    if(-not[bool]$capture.Success){throw ('STAGE3_OPENCLAW_BRIDGE_FAILED: exit='+[string]$capture.ExitCode+'; '+[string]$capture.Output)}
    [void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)
    [void](Complete-StreetPortableEphemeralOpenClawSession -Session $ephemeral -Manifest $manifest);$ephemeral=$null
    [void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession);$usbSession=$null
    [void](Remove-StreetPortableAbandonedShortHostTempSessions -Manifest $manifest)
    [void](Remove-StreetPortableAbandonedEphemeralOpenClawSessions -Manifest $manifest)
    $residue=@(Get-StreetPortableHostScratchResidue -Manifest $manifest)
    if($residue.Count -gt 0){throw ('STAGE3_HOST_RESIDUE: '+($residue -join '; '))}
    Write-Stage3Report -Status 'PASS' -Evidence @{streetMemoryAuthority=$true;configOnlySeed=$true;openClawTreeSync=$false;disposableSessionDeleted=$true;bridgeVersionProbe=$true;heavyCliProbeSkipped=$heavyCliProbeSkipped;structuralPolicy=$structuralPolicy;runtimeAcceptanceAuthority=$runtimeAcceptanceAuthority;mode=[string]$upstream.Mode;portableInstanceId=[string]$manifest.portableInstanceId;runtimeStaged=$true;runtimeStageRoot=$stageRoot;runtimeStageReuseSeconds=[math]::Round($reuseClock.Elapsed.TotalSeconds,3);executionOpenClawCommand=$executionCommand}
    Write-Host 'STAGE3 PASS - portable OpenClaw ran from a disposable short host session; only config was seeded and no OpenClaw state tree was synchronized to USB.' -ForegroundColor Green
}catch{$primaryError=[string]$_.Exception.Message}
finally{
    if($null -ne $upstream){try{[void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)}catch{$cleanupErrors.Add('temp='+$_.Exception.Message)}}
    if($null -ne $ephemeral){try{[void](Complete-StreetPortableEphemeralOpenClawSession -Session $ephemeral -Manifest $manifest)}catch{$cleanupErrors.Add('ephemeral='+$_.Exception.Message)}}
    if($null -ne $usbSession -and -not[string]::IsNullOrWhiteSpace($portableRoot)){try{[void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession)}catch{$cleanupErrors.Add('usb='+$_.Exception.Message)}}
    foreach($name in @($oldEnv.Keys)){[Environment]::SetEnvironmentVariable([string]$name,[string]$oldEnv[$name],'Process')}
}
if(-not[string]::IsNullOrWhiteSpace($primaryError)){
    $combined='primary='+$primaryError;if($cleanupErrors.Count -gt 0){$combined+=' | cleanup='+($cleanupErrors.ToArray()-join ' | ')}
    try{Write-Stage3Report -Status 'FAIL' -ErrorMessage $combined -Evidence @{disposableOpenClaw=$true;openClawTreeSync=$false}}catch{}
    Write-Host ('STAGE3 FAIL - '+$combined) -ForegroundColor Red;exit 1
}
if($cleanupErrors.Count -gt 0){Write-Host ('STAGE3 FAIL - cleanup='+($cleanupErrors.ToArray()-join ' | ')) -ForegroundColor Red;exit 1}
exit 0
