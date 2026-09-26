[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [ValidateSet('Auto','A1','B','A2','Status','Reset')][string]$Phase='Auto',
    [string]$HostLabel='',
    [switch]$AllowSameHostSimulation,
    [switch]$ConfirmReset,
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools'){
    $coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}else{
    $candidate=Join-Path $PSScriptRoot 'Application'
    if(Test-Path -LiteralPath (Join-Path $candidate 'lib\PortableSession.ps1') -PathType Leaf){$coreRoot=[IO.Path]::GetFullPath($candidate)}
    else{throw 'STAGE5_CORE_ROOT_NOT_FOUND'}
}
$packageRoot=if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools'){[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}else{$PSScriptRoot}
$revision='AUTO-REMEDIATED-F83-PORTABLE'
$verifyRelease=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'

function Invoke-Stage5Child {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $powershell=Join-Path $PSHOME 'powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    if($LASTEXITCODE -ne 0){throw ('STAGE5_CHILD_FAILED: '+(Split-Path -Leaf $ScriptPath)+' exit='+[string]$LASTEXITCODE)}
}

function Get-Stage5PortableRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath($PortableRoot)}
    if((Split-Path -Leaf $PSScriptRoot) -ine 'tools' -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'portable-runtime.json') -PathType Leaf)){return [IO.Path]::GetFullPath($PSScriptRoot)}
    $directParent=[IO.Path]::GetFullPath((Join-Path $coreRoot '..'))
    if((Split-Path -Leaf $coreRoot) -eq 'Application' -and (Test-Path -LiteralPath (Join-Path $directParent 'portable-runtime.json') -PathType Leaf)){return $directParent}
    $powershell=Join-Path $PSHOME 'powershell.exe'
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-stage5-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver 2> $stderr|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'STAGE5_PORTABLE_ROOT_FAILED'}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}

function Assert-Stage5CleanBoundary {
    param([Parameter(Mandatory=$true)][string]$Root)
    $safe=Join-Path $Root 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
    if(-not(Test-Path -LiteralPath $safe -PathType Leaf)){throw 'STAGE5_REQUIRES_CLEAN_STREET_SHUTDOWN: run Street on this computer, complete the required accepted learning event, close Street cleanly, and wait for SAFE-TO-REMOVE.txt before recording this phase.'}
    [void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))
    $active=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $Root
    if(Test-Path -LiteralPath $active -PathType Leaf){throw 'STAGE5_OPENCLAW_LOCAL_SESSION_STILL_ACTIVE'}
}

function Write-Stage5Latest {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)]$Transaction,[string]$Message='')
    $stageRoot=Get-StreetPortableStage5Root -PortableRoot $Root
    if(-not(Test-Path -LiteralPath $stageRoot -PathType Container)){New-Item -ItemType Directory -Path $stageRoot -Force -ErrorAction Stop|Out-Null}
    $record=[pscustomobject][ordered]@{schemaVersion=1;stage='Stage5';revision=$revision;status=[string]$Transaction.status;updatedAt=(Get-Date).ToString('o');portableInstanceId=[string]$Transaction.portableInstanceId;initialHostName=[string]$Transaction.initialHostName;computerBHostName=[string]$Transaction.computerBHostName;message=$Message;transactionPath=(Get-StreetPortableStage5TransactionPath -PortableRoot $Root)}
    Write-StreetJsonAtomic -Path (Join-Path $stageRoot 'LATEST.json') -Object $record -Depth 12 -Durable
}

Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY v25.9 - STAGE 5 A -> B -> A PORTABILITY CERTIFICATION' -ForegroundColor Cyan
Write-Host '==============================================================================' -ForegroundColor Cyan

try{
    # The package/core itself is attested before the USB transaction is touched.
    if(Test-Path -LiteralPath $verifyRelease -PathType Leaf){Invoke-Stage5Child -ScriptPath $verifyRelease -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$revision)}
    $root=Get-Stage5PortableRoot
    foreach($lib in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableContinuity.ps1','PortableCrossHostCertification.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $portableVerify=Join-Path $root 'VERIFY-STREET-PORTABLE.ps1'
    if(-not(Test-Path -LiteralPath $portableVerify -PathType Leaf)){throw 'STAGE5_PORTABLE_VERIFIER_MISSING'}
    & $portableVerify -Root $root -Quick -NoPause | Out-Host
    if($LASTEXITCODE -ne 0){throw 'STAGE5_PORTABLE_QUICK_VERIFY_FAILED'}
    $manifestPath=Join-Path $root 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'STAGE5_PORTABLE_MANIFEST_MISSING'}
    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    $hostName=[Environment]::MachineName
    if([string]::IsNullOrWhiteSpace($HostLabel)){$HostLabel=$hostName}
    $transaction=Read-StreetPortableStage5Transaction -PortableRoot $root

    if($Phase -eq 'Auto'){
        if($null -eq $transaction){$Phase='A1'}
        elseif([string]$transaction.status -ceq 'A_RECORDED'){$Phase='B'}
        elseif([string]$transaction.status -ceq 'B_RECORDED'){$Phase='A2'}
        else{$Phase='Status'}
    }

    switch($Phase){
        'A1' {
            Assert-Stage5CleanBoundary -Root $root
            $transaction=Start-StreetPortableStage5Certification -PortableRoot $root -Manifest $manifest -HostName $hostName -HostLabel $HostLabel
            Write-Stage5Latest -Root $root -Transaction $transaction -Message 'Computer A recorded. Safely eject and move the USB to a different Windows computer.'
            Write-Host '[PASS] Stage 5 Computer A evidence recorded.' -ForegroundColor Green
            Write-Host 'NEXT: Safely eject this USB, move it to Computer B, run Street there, complete one NEW accepted learning event, close Street cleanly, then run this same BAT on Computer B.' -ForegroundColor Yellow
        }
        'B' {
            Assert-Stage5CleanBoundary -Root $root
            $transaction=Advance-StreetPortableStage5CertificationOnComputerB -PortableRoot $root -Manifest $manifest -HostName $hostName -HostLabel $HostLabel -AllowSameHostSimulation:$AllowSameHostSimulation
            Write-Stage5Latest -Root $root -Transaction $transaction -Message 'Computer B recorded. Safely eject and return the USB to the original Computer A.'
            Write-Host '[PASS] Stage 5 Computer B evidence recorded.' -ForegroundColor Green
            Write-Host 'NEXT: Safely eject this USB, return it to the ORIGINAL Computer A, and run this same BAT again. No new learning event is required on the return pass.' -ForegroundColor Yellow
        }
        'A2' {
            Assert-Stage5CleanBoundary -Root $root
            $transaction=Complete-StreetPortableStage5CertificationOnComputerA -PortableRoot $root -Manifest $manifest -HostName $hostName -HostLabel $HostLabel -AllowSameHostSimulation:$AllowSameHostSimulation
            Write-Stage5Latest -Root $root -Transaction $transaction -Message 'A -> B -> A continuity verified.'
            Write-Host 'STAGE5 PASS - Computer A -> USB -> Computer B -> USB -> original Computer A continuity verified.' -ForegroundColor Green
            Write-Host ('Computer A drive root was '+[string]$transaction.computerA.driveRoot+'; Computer B drive root was '+[string]$transaction.computerB.driveRoot+'; return drive root is '+[string]$transaction.finalComputerA.driveRoot+'.') -ForegroundColor DarkCyan
        }
        'Status' {
            if($null -eq $transaction){Write-Host 'Stage 5 has not started.' -ForegroundColor Yellow}
            else{[void](Test-StreetPortableStage5Transaction -PortableRoot $root -Manifest $manifest -Transaction $transaction);$transaction|ConvertTo-Json -Depth 12|Write-Host}
        }
        'Reset' {
            if(-not $ConfirmReset){throw 'STAGE5_RESET_REQUIRES_CONFIRMRESET'}
            $transactionPath=Get-StreetPortableStage5TransactionPath -PortableRoot $root
            if(Test-Path -LiteralPath $transactionPath -PathType Leaf){Remove-Item -LiteralPath $transactionPath -Force -ErrorAction Stop}
            $latest=Join-Path (Get-StreetPortableStage5Root -PortableRoot $root) 'LATEST.json'
            if(Test-Path -LiteralPath $latest -PathType Leaf){Remove-Item -LiteralPath $latest -Force -ErrorAction Stop}
            Write-Host 'Stage 5 transaction reset. Accepted-learning continuity history was not deleted.' -ForegroundColor Yellow
        }
    }
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    Write-Host ('STAGE5 FAIL - '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}
