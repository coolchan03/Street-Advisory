[CmdletBinding()]
param([string]$PortableRoot='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'

$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$portableApplication=((Split-Path -Leaf $coreRoot) -ieq 'Application' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $coreRoot) 'portable-runtime.json') -PathType Leaf))
$packageRoot=if($portableApplication){[IO.Path]::GetFullPath((Split-Path -Parent $coreRoot))}else{[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$verifyRelease=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'

function Invoke-FinalCertificationChild {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $clock=[Diagnostics.Stopwatch]::StartNew()
    & (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    $code=$LASTEXITCODE;$clock.Stop()
    if($code -ne 0){throw ('FINAL_CERT_COMPONENT_FAILED: '+$Name+' exit='+[string]$code)}
    return [pscustomobject][ordered]@{name=$Name;status='PASS';elapsedMs=[int64]$clock.ElapsedMilliseconds}
}

function Get-FinalCertificationPortableRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath($PortableRoot)}
    if(Test-Path -LiteralPath (Join-Path $packageRoot 'portable-runtime.json') -PathType Leaf){return [IO.Path]::GetFullPath($packageRoot)}
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-final-cert-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver 2> $stderr | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'FINAL_CERT_PORTABLE_ROOT_FAILED'}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}


function Assert-FinalCertificationCleanBoundary {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)]$Manifest,[switch]$PostCheck)
    $safe=Join-Path $Root 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
    if(-not(Test-Path -LiteralPath $safe -PathType Leaf)){throw 'FINAL_CERT_REQUIRES_CLEAN_SHUTDOWN: SAFE-TO-REMOVE.txt is missing.'}
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))}
    catch{if($PostCheck){throw ('FINAL_CERT_POSTCHECK_NOT_QUIESCENT: '+$_.Exception.Message)}else{throw}}
    $active=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $Root
    if(Test-Path -LiteralPath $active -PathType Leaf){throw 'FINAL_CERT_REQUIRES_CLEAN_SHUTDOWN: an OpenClaw local working session is still active.'}
    $hostResidue=@(Get-StreetPortableHostScratchResidue -Manifest $Manifest)
    if($hostResidue.Count -gt 0){throw ('FINAL_CERT_HOST_SCRATCH_REMAINS: Street-owned host cache/temp state remains: '+($hostResidue -join '; '))}
    $directState=Join-Path $Root 'OpenClawState'
    $upstreamLayout=Get-StreetPortableUpstreamOpenClawLayout -PortableRoot $Root -OpenClawStateRoot $directState
    # v25.9 normal startup no longer uses USB OpenClaw TEMP/TMP.  A legacy tree may
    # still exist after upgrade, but it must be empty; absence is the preferred state.
    if(Test-Path -LiteralPath $upstreamLayout.Temp -PathType Container){
        $usbTempResidue=@(Get-ChildItem -LiteralPath $upstreamLayout.Temp -Force -ErrorAction Stop)
        if($usbTempResidue.Count -gt 0){throw ('FINAL_CERT_USB_OPENCLAW_TEMP_REMAINS: legacy upstream portable OpenClaw TEMP/TMP is not empty: '+[string]$upstreamLayout.Temp)}
    }
}

Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY v25.9 - COMPLETE PORTABLE CERTIFICATION' -ForegroundColor Cyan
Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host 'This certification never substitutes a same-host simulation for the Stage 5 physical A -> B -> A proof.' -ForegroundColor DarkCyan

$root='';$manifest=$null;$physical=$null;$components=New-Object 'System.Collections.Generic.List[object]';$primaryError=''
try{
    if(-not $portableApplication){
        & (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $verifyRelease -CoreRoot $coreRoot -ExpectedRevision $revision
        if($LASTEXITCODE -ne 0){throw 'FINAL_CERT_RELEASE_PACKAGE_VERIFY_FAILED'}
    }
    foreach($lib in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableContinuity.ps1','PortableCrossHostCertification.ps1','PortableFailureRecoveryCertification.ps1','PortableFinalCertification.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $root=Get-FinalCertificationPortableRoot
    $portableVerify=Join-Path $root 'VERIFY-STREET-PORTABLE.ps1'
    if(-not(Test-Path -LiteralPath $portableVerify -PathType Leaf)){throw 'FINAL_CERT_PORTABLE_VERIFIER_MISSING'}
    & $portableVerify -Root $root -Quick -NoPause | Out-Host
    if($LASTEXITCODE -ne 0){throw 'FINAL_CERT_PORTABLE_QUICK_VERIFY_FAILED'}
    $manifestPath=Join-Path $root 'portable-runtime.json'
    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    Assert-FinalCertificationCleanBoundary -Root $root -Manifest $manifest
    $physical=Test-StreetPortableFinalPhysicalEvidence -PortableRoot $root -Manifest $manifest
    $components.Add([pscustomobject]@{name='stage5-cross-host-evidence';status='PASS';detail='durable A -> B -> A transaction verified'})

    $components.Add((Invoke-FinalCertificationChild -Name 'stage2-ollama' -ScriptPath (Join-Path $coreRoot 'tools\TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1')))
    $components.Add((Invoke-FinalCertificationChild -Name 'stage3-upstream-usb-openclaw' -ScriptPath (Join-Path $coreRoot 'tools\TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1')))
    $components.Add((Invoke-FinalCertificationChild -Name 'stage4-core-boot' -ScriptPath (Join-Path $coreRoot 'tools\TEST-STREET-STAGE4-CORE-BOOT.ps1')))
    $components.Add((Invoke-FinalCertificationChild -Name 'stage6-failure-recovery' -ScriptPath (Join-Path $coreRoot 'tools\TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1') -Arguments @('-PortableRoot',$root,'-NoPause')))

    $physical=Test-StreetPortableFinalPhysicalEvidence -PortableRoot $root -Manifest $manifest
    Assert-FinalCertificationCleanBoundary -Root $root -Manifest $manifest -PostCheck
    $components.Add([pscustomobject]@{name='final-quiescence';status='PASS';detail='ports 11435/18790 closed; OpenClaw state remained USB-resident; upstream USB TEMP/TMP is empty; no legacy host OpenClaw cache or Street host scratch remains; SAFE-TO-REMOVE present'})
    $report=Write-StreetPortableFinalCertificationReport -PortableRoot $root -SoftwareStatus 'PASS' -PhysicalEvidence $physical -Components @($components.ToArray())
    Write-Host 'PORTABLE CERTIFICATION: PASS' -ForegroundColor Green
    Write-Host ('Evidence: '+$report) -ForegroundColor DarkCyan
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    $primaryError=$_.Exception.Message
    if(-not[string]::IsNullOrWhiteSpace($root)){
        if($null -eq $physical){$physical=[pscustomobject]@{physicalStage5Status='NOT_PROVEN';physicalStage6Status='NOT_PROVEN';stage5InitialHost='';stage5ComputerBHost=''}}
        try{[void](Write-StreetPortableFinalCertificationReport -PortableRoot $root -SoftwareStatus 'FAIL' -PhysicalEvidence $physical -Components @($components.ToArray()) -ErrorMessage $primaryError)}catch{}
    }
    Write-Host ('PORTABLE CERTIFICATION: FAIL - '+$primaryError) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}
