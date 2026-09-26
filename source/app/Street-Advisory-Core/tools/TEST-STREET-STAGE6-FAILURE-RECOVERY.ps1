[CmdletBinding()]
param([string]$PortableRoot='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'

# Support both release-package execution (this file under core\tools) and the
# exported USB copy (this file at the appliance root beside Application\).
if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools'){
    $coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}else{
    $candidate=Join-Path $PSScriptRoot 'Application'
    if(Test-Path -LiteralPath (Join-Path $candidate 'lib\PortableSession.ps1') -PathType Leaf){$coreRoot=[IO.Path]::GetFullPath($candidate)}
    else{throw 'STAGE6_CORE_ROOT_NOT_FOUND'}
}
$packageRoot=if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools'){[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}else{$PSScriptRoot}
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$verifyRelease=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'

function Invoke-Stage6Child {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $powershell=Join-Path $PSHOME 'powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    if($LASTEXITCODE -ne 0){throw ('STAGE6_CHILD_FAILED: '+(Split-Path -Leaf $ScriptPath)+' exit='+[string]$LASTEXITCODE)}
}

function Get-Stage6PortableRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath($PortableRoot)}
    if((Split-Path -Leaf $PSScriptRoot) -ine 'tools' -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'portable-runtime.json') -PathType Leaf)){return [IO.Path]::GetFullPath($PSScriptRoot)}
    $powershell=Join-Path $PSHOME 'powershell.exe'
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-stage6-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver 2> $stderr|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'STAGE6_PORTABLE_ROOT_FAILED'}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}

function Assert-Stage6CleanBoundary {
    param([Parameter(Mandatory=$true)][string]$Root)
    $safe=Join-Path $Root 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
    if(-not(Test-Path -LiteralPath $safe -PathType Leaf)){throw 'STAGE6_REQUIRES_CLEAN_STREET_SHUTDOWN: run Street, close it cleanly, and wait for SAFE-TO-REMOVE.txt before torture certification.'}
    [void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))
    $active=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $Root
    if(Test-Path -LiteralPath $active -PathType Leaf){throw 'STAGE6_OPENCLAW_LOCAL_SESSION_STILL_ACTIVE'}
}

Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY v25.2 AUTO-REMEDIATED F54 - STAGE 6 FAILURE / RECOVERY TORTURE TEST' -ForegroundColor Cyan
Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host 'Stage 6 never deliberately corrupts the authoritative USB. Current F72 USB-direct mode is checked read-only; legacy .ocn/.ocp/cache torture remains migration/recovery compatibility only.' -ForegroundColor DarkCyan

try{
    if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools' -and (Test-Path -LiteralPath $verifyRelease -PathType Leaf)){
        Invoke-Stage6Child -ScriptPath $verifyRelease -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$revision)
    }
    foreach($lib in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableContinuity.ps1','PortableCrossHostCertification.ps1','PortableUpgradeProtection.ps1','PortableFailureRecoveryCertification.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $root=Get-Stage6PortableRoot
    $portableVerify=Join-Path $root 'VERIFY-STREET-PORTABLE.ps1'
    if(-not(Test-Path -LiteralPath $portableVerify -PathType Leaf)){throw 'STAGE6_PORTABLE_VERIFIER_MISSING'}
    & $portableVerify -Root $root -Quick -NoPause | Out-Host
    if($LASTEXITCODE -ne 0){throw 'STAGE6_PORTABLE_QUICK_VERIFY_FAILED'}
    $manifestPath=Join-Path $root 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'STAGE6_PORTABLE_MANIFEST_MISSING'}
    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    $stage5=Read-StreetPortableStage5Transaction -PortableRoot $root
    if($null -eq $stage5 -or [string]$stage5.status -cne 'PASS'){throw 'STAGE6_REQUIRES_STAGE5_PASS: complete the Computer A -> B -> A Stage 5 certification first.'}
    [void](Test-StreetPortableStage5Transaction -PortableRoot $root -Manifest $manifest -Transaction $stage5)
    Assert-Stage6CleanBoundary -Root $root
    $result=Invoke-StreetPortableStage6Certification -PortableRoot $root -Manifest $manifest
    foreach($row in @($result.scenarios)){
        $fg=if([string]$row.status -ceq 'PASS'){'Green'}else{'Red'}
        Write-Host ('['+[string]$row.status+'] '+[string]$row.name+' - '+[string]$row.detail) -ForegroundColor $fg
    }
    if([int]$result.failed -gt 0){throw ('STAGE6_SCENARIOS_FAILED: '+[string]$result.failed+' failure(s). Evidence: '+(Join-Path (Get-StreetPortableStage6Root -PortableRoot $root) 'LATEST.json'))}
    Write-Host ('STAGE6 PASS - '+[string]$result.passed+' controlled failure/recovery scenarios passed; authoritative USB state remained unchanged.') -ForegroundColor Green
    Write-Host ('Evidence: '+(Join-Path (Get-StreetPortableStage6Root -PortableRoot $root) 'LATEST.json')) -ForegroundColor DarkCyan
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    Write-Host ('STAGE6 FAIL - '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}
