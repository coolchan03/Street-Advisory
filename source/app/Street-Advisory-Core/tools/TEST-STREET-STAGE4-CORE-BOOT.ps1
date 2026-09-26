[CmdletBinding()]
param()

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$portableApplication=((Split-Path -Leaf $coreRoot) -ieq 'Application' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $coreRoot) 'portable-runtime.json') -PathType Leaf))
$packageRoot=if($portableApplication){[IO.Path]::GetFullPath((Split-Path -Parent $coreRoot))}else{[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}
$gatewayRuntimeAcceptance='production-gateway-startupz'
$configValidationTimeout=240
$verifyScript=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$prepareHostScript=Join-Path $coreRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1'
$resolverScript=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
$baseUrl='http://127.0.0.1:11435'
$contextTokens=16384
$componentEvidenceBase=if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)){[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)}elseif(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'StreetAdvisoryAI\dashboard\portable-component-certification'))}else{[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) 'StreetAdvisoryAI\portable-component-certification'))}
$resultsRoot=Join-Path $componentEvidenceBase 'Stage4';$reportPath=Join-Path $resultsRoot 'STAGE4-LATEST.json'

function Invoke-Stage4Child {param([string]$ScriptPath,[string[]]$Arguments=@());& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments;if($LASTEXITCODE -ne 0){throw ('STAGE4_CHILD_FAILED: '+(Split-Path -Leaf $ScriptPath)+' exit='+[string]$LASTEXITCODE)}}
function Get-Stage4PortableRoot {
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-stage4-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{$rows=@(& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolverScript 2> $stderr|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)});if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'STAGE4_PORTABLE_ROOT_RESOLUTION_FAILED'};return [IO.Path]::GetFullPath($rows[0])}finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}
function Write-Stage4Report {param([string]$Status,[string]$ErrorMessage='',[hashtable]$Evidence=@{});if(-not(Test-Path -LiteralPath $resultsRoot)){New-Item -ItemType Directory -Path $resultsRoot -Force|Out-Null};Write-StreetJsonAtomic -Path $reportPath -Object ([pscustomobject][ordered]@{schemaVersion=3;stage='Stage4';releaseVersion='25.9';revision=$revision;status=$Status;timestamp=(Get-Date).ToString('o');evidence=$Evidence;error=$ErrorMessage}) -Depth 12 -Durable}
function Start-Stage4OllamaWithOneRecovery {
    param([string]$Executable,[string]$Model,[string]$PortableRoot,[string]$PortableInstanceId,[string]$ProfileRoot)
    $releaseProfile=Get-StreetAdvisoryBaseReleaseProfile
    $record=Start-StreetPortableOwnedOllama -OllamaExecutable $Executable -WorkingDirectory (Split-Path -Parent $Executable) -ProfileRoot $ProfileRoot -OllamaBaseUrl $baseUrl
    try{
        [void](Wait-StreetPortableOwnedOllamaReady -OllamaBaseUrl $baseUrl -RequiredModel $Model -Record $record -TimeoutSeconds ([int]$releaseProfile.PortableOllamaApiReadyTimeoutSeconds) -ModelsRoot ([string]$env:OLLAMA_MODELS) -ProbeTimeoutSeconds ([int]$releaseProfile.PortableOllamaApiProbeTimeoutSeconds) -ModelListGraceSeconds ([int]$releaseProfile.PortableOllamaModelListGraceSeconds) -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId)
        return [pscustomobject]@{Record=$record;Recovered=$false}
    }catch{
        $first=$_.Exception.Message
        try{[void](Stop-StreetPortableOwnedOllama -Record $record -OllamaBaseUrl $baseUrl -ModelName $Model)}catch{}
        [void](Assert-StreetPortableOwnedOllamaQuiescent -Record $record)
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId)
        $record=Start-StreetPortableOwnedOllama -OllamaExecutable $Executable -WorkingDirectory (Split-Path -Parent $Executable) -ProfileRoot $ProfileRoot -OllamaBaseUrl $baseUrl
        try{[void](Wait-StreetPortableOwnedOllamaReady -OllamaBaseUrl $baseUrl -RequiredModel $Model -Record $record -TimeoutSeconds ([int]$releaseProfile.PortableOllamaApiReadyTimeoutSeconds) -ModelsRoot ([string]$env:OLLAMA_MODELS) -ProbeTimeoutSeconds ([int]$releaseProfile.PortableOllamaApiProbeTimeoutSeconds) -ModelListGraceSeconds ([int]$releaseProfile.PortableOllamaModelListGraceSeconds) -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId)}catch{throw ('STAGE4_OLLAMA_RECOVERY_FAILED: first='+$first+' | second='+$_.Exception.Message)}
        return [pscustomobject]@{Record=$record;Recovered=$true}
    }
}

Write-Host '==========================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY v25.9 - STAGE 4: PORTABLE OLLAMA + CORE OPENCLAW PROOF' -ForegroundColor Cyan
Write-Host '==========================================================================' -ForegroundColor Cyan
$primaryError='';$cleanupErrors=New-Object 'System.Collections.Generic.List[string]';$portableRoot='';$manifest=$null;$usbSession=$null;$ephemeral=$null;$upstream=$null;$ollamaRecord=$null;$runtimeQuiescent=$true
$oldEnv=@{OLLAMA_MODELS=$env:OLLAMA_MODELS;OLLAMA_HOST=$env:OLLAMA_HOST;STREET_ADVISORY_PORTABLE_OLLAMA_PATH=$env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH;STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH;STREET_ADVISORY_PORTABLE_ROOT=$env:STREET_ADVISORY_PORTABLE_ROOT;STREET_ADVISORY_HOME=$env:STREET_ADVISORY_HOME;STREET_ADVISORY_PORTABLE_SESSION=$env:STREET_ADVISORY_PORTABLE_SESSION;OPENCLAW_STATE_DIR=$env:OPENCLAW_STATE_DIR;OPENCLAW_CONFIG_PATH=$env:OPENCLAW_CONFIG_PATH;STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT=$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT}
try{
    Invoke-Stage4Child -ScriptPath $verifyScript -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$revision)
    $portableRoot=Get-Stage4PortableRoot;Invoke-Stage4Child -ScriptPath $prepareHostScript -Arguments @('-PortableRoot',$portableRoot,'-NoPause')
    foreach($lib in @('ReleaseProfile.ps1','PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','ControllerLock.ps1','PortableRuntime.ps1','PortableSync.ps1','PortableSession.ps1','PortableWorker.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableEphemeralOpenClaw.ps1','PortableOllamaLifecycle.ps1','RuntimeTelemetry.ps1','OpenClawConfigMutation.ps1','OpenClawMemory.ps1','PortableFinalCertification.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $manifest=Read-StreetPortableJsonBounded -Path (Join-Path $portableRoot 'portable-runtime.json') -MaximumBytes 262144 -Description 'Stage 4 portable runtime manifest'
    $portableInstanceId=[string]$manifest.portableInstanceId;$model=if($manifest.requiredOllamaTag){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}
    $ollamaExe=Resolve-StreetPortableRelativePath -Root $portableRoot -RelativePath ([string]$manifest.portableOllamaCommand);$originalOpenClaw=Resolve-StreetPortableRelativePath -Root $portableRoot -RelativePath ([string]$manifest.portableOpenClawCommand)
    if(-not(Test-Path -LiteralPath $ollamaExe -PathType Leaf)){throw 'STAGE4_OLLAMA_MISSING'};if(-not(Test-Path -LiteralPath $originalOpenClaw -PathType Leaf)){throw 'STAGE4_OPENCLAW_MISSING'}
    [void](Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode -PortableRoot $portableRoot -Manifest $manifest)
    $usbSession=Start-StreetPortableUsbStateSession -PortableRoot $portableRoot -Manifest $manifest;$ephemeral=Start-StreetPortableEphemeralOpenClawSession -PortableRoot $portableRoot -Manifest $manifest
    $upstream=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $portableRoot -OpenClawStateRoot ([string]$ephemeral.StateRoot) -RuntimeDirectory ([string]$usbSession.RuntimeRoot) -OriginalOpenClawCommand $originalOpenClaw -EnvironmentRoot ([string]$ephemeral.EnvironmentRoot) -HostLocalRoot ([string]$ephemeral.LocalRoot)
    if([string]$upstream.Mode -cne 'upstream-disposable-host-session'){throw ('STAGE4_UPSTREAM_MODE_INVALID: '+[string]$upstream.Mode)}
    $env:STREET_ADVISORY_PORTABLE_ROOT=$portableRoot;$env:STREET_ADVISORY_HOME=[string]$usbSession.StreetRoot;$env:OPENCLAW_STATE_DIR=[string]$ephemeral.StateRoot;$env:OPENCLAW_CONFIG_PATH=[string]$ephemeral.ConfigPath;$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT=[string]$ephemeral.LocalRoot;$env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH=$ollamaExe;$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=[string]$upstream.WrapperPath;$env:OLLAMA_MODELS=Join-Path $portableRoot 'OllamaModels';$env:OLLAMA_HOST='127.0.0.1:11435';$env:STREET_ADVISORY_PORTABLE_SESSION=[string]$usbSession.RuntimeRoot
    $started=Start-Stage4OllamaWithOneRecovery -Executable $ollamaExe -Model $model -PortableRoot $portableRoot -PortableInstanceId $portableInstanceId -ProfileRoot (Join-Path ([string]$ephemeral.LocalRoot) 'ollama-profile');$ollamaRecord=$started.Record
    $proof=Invoke-StreetPortableOllamaGenerationProof -OllamaBaseUrl $baseUrl -RequiredModel $model -RuntimeDirectory $usbSession.RuntimeRoot -WorkerScriptPath (Join-Path $coreRoot 'tools\workers\INVOKE-STREET-PORTABLE-OLLAMA-PROOF-WORKER.ps1') -ContextTokens $contextTokens -TimeoutSeconds 600 -PortableRoot $portableRoot -PortableInstanceId $portableInstanceId
    if([string]::IsNullOrWhiteSpace([string]$proof.Response)){throw 'STAGE4_OLLAMA_EMPTY_RESPONSE'}
    $configValidationTimeout=[Math]::Max(30,[int](Get-StreetAdvisoryBaseReleaseProfile).OpenClawConfigValidationTimeoutSeconds)
    $coreMode=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $portableRoot -RuntimeDirectory $usbSession.RuntimeRoot -OpenClawPath ([string]$upstream.WrapperPath) -Reason 'Stage 4 essential/core policy proof deliberately disables all optional plugins.' -ValidationTimeoutSeconds $configValidationTimeout
    if(-not[bool]$coreMode.Success){throw 'STAGE4_CORE_CONFIG_FAILED'}
    $cfg=Read-StreetOpenClawConfigObject -Path ([string]$coreMode.ConfigPath);if($null -eq $cfg.plugins -or [bool]$cfg.plugins.enabled){throw 'STAGE4_CORE_CONFIG_NOT_DISABLED'}
    [void](Stop-StreetPortableOwnedOllama -Record $ollamaRecord -OllamaBaseUrl $baseUrl -ModelName $model);[void](Assert-StreetPortableOwnedOllamaQuiescent -Record $ollamaRecord);$ollamaRecord=$null;[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))
    [void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream);[void](Complete-StreetPortableEphemeralOpenClawSession -Session $ephemeral -Manifest $manifest);$ephemeral=$null;[void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession);$usbSession=$null
    $residue=@(Get-StreetPortableHostScratchResidue -Manifest $manifest);if($residue.Count -gt 0){throw ('STAGE4_HOST_RESIDUE: '+($residue -join '; '))}
    Write-Stage4Report -Status 'PASS' -Evidence @{ollama16kGeneration=$true;ollamaRecovered=[bool]$started.Recovered;pluginsDisabledForSession=$true;disposableOpenClaw=$true;openClawTreeSync=$false;hostScratchClean=$true;portsQuiescent=$true;gatewayRuntimeAcceptance=$gatewayRuntimeAcceptance}
    Write-Host ('STAGE4 PASS - portable Ollama generated at 16K and disposable core-only OpenClaw policy passed; one-restart recoveryUsed='+[string][bool]$started.Recovered) -ForegroundColor Green
}catch{$primaryError=[string]$_.Exception.Message}
finally{
    if($null -ne $ollamaRecord){try{[void](Stop-StreetPortableOwnedOllama -Record $ollamaRecord -OllamaBaseUrl $baseUrl -ModelName $(if($null -ne $manifest){[string]$manifest.requiredOllamaTag}else{''}))}catch{$cleanupErrors.Add('ollama='+$_.Exception.Message)}}
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790));$runtimeQuiescent=$true}catch{$runtimeQuiescent=$false;$cleanupErrors.Add('quiescence='+$_.Exception.Message)}
    if($null -ne $upstream){try{[void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)}catch{$cleanupErrors.Add('temp='+$_.Exception.Message)}}
    if($null -ne $ephemeral -and $runtimeQuiescent){try{[void](Complete-StreetPortableEphemeralOpenClawSession -Session $ephemeral -Manifest $manifest)}catch{$cleanupErrors.Add('ephemeral='+$_.Exception.Message)}}
    if($null -ne $usbSession -and -not[string]::IsNullOrWhiteSpace($portableRoot)){try{[void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession)}catch{$cleanupErrors.Add('usb='+$_.Exception.Message)}}
    foreach($name in @($oldEnv.Keys)){[Environment]::SetEnvironmentVariable([string]$name,[string]$oldEnv[$name],'Process')}
}
if(-not[string]::IsNullOrWhiteSpace($primaryError)){$combined='primary='+$primaryError;if($cleanupErrors.Count -gt 0){$combined+=' | cleanup='+($cleanupErrors.ToArray()-join ' | ')};try{Write-Stage4Report -Status 'FAIL' -ErrorMessage $combined -Evidence @{disposableOpenClaw=$true}}catch{};Write-Host ('STAGE4 FAIL - '+$combined) -ForegroundColor Red;exit 1}
if($cleanupErrors.Count -gt 0){Write-Host ('STAGE4 FAIL - cleanup='+($cleanupErrors.ToArray()-join ' | ')) -ForegroundColor Red;exit 1}
exit 0
